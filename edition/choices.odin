package game

First_Class_Cost :: 4
Specialty_Cost :: 6
fork_price :: proc(p:int)->int {return g.s.hero[p].line==0 ? First_Class_Cost : Specialty_Cost}

fork_cost :: proc(p:int)->int {
    if p<0 || p>=4 {return 0}
    h:=g.s.hero[p]
    if h.dead!=0 || h.star!=0 {return 0}
    if h.line==0 && h.level>=2 {return fork_price(p)}
    if h.line!=0 && h.level>=3 {return fork_price(p)}
    return 0

}
fork_job :: proc(p,branch:int)->int {
    h:=g.s.hero[p]
    if h.line==0 {return branch}
    return 2+(h.line-1)*2+branch
}
eligible_fork :: proc(p:int)->bool {
    price:=fork_cost(p)
    return price>0 && price<=g.s.cp && g.c[p+1].hp>0
}

opportunity :: proc()->int {
    if g.s.panel!=0 {return 0}
    if g.s.phase==0 && !g.invited {return 26}
    if g.s.phase==3 && g.requested && can_intervene() {return 27}
    if g.s.phase!=4 || g.age<36 || g.invited {return 0}
    best,score:=-1,-1
    for p in 0..<4 {
        if !eligible_fork(p) {continue}
        value:=g.s.hero[p].xp+3*int(g.b.f[p+1].present)+2*int(g.s.hero[p].line!=0)

        if value>score {best,score=p,value}
    }
    if best>=0 {return 30+best}
    return 0
}
safe_menu :: proc()->bool {return g.s.phase==0 || g.s.phase==4}
menu_tab :: proc(p:int)->bool {
    return p==0 || p==7 || p==8 || p==28 || (p==26 && g.s.phase==0)
}

purchase :: proc(price,code,id:int) {
    g.s.cp-=price
    g.s.decisions+=1
    g.notice,g.notice_owner,g.notice_at=code,id,g.s.frame
    score_purchase(code,id)
}
promote :: proc(p,branch:int)->bool {
    if !eligible_fork(p) {return false}

    price:=fork_cost(p)
    h:=&g.s.hero[p]
    if h.line==0 {h.line=branch} else {h.star=branch}
    purchase(price,13+branch,p+1)
    g.c[p+1].hp+=1
    g.s.panel=0
    g.invited=true
    return true
}

shop_action :: proc(code:int)->bool {
    p:=g.selected
    if g.s.panel!=8 || g.s.hero[p].dead!=0 {return false}
    if code==39 {
        if g.equipped[p]==0 {return false}
        g.equipped[p]=0
        g.notice,g.notice_owner,g.notice_at=40,p+1,g.s.frame
        kit_click(false)
        return true
    }
    k:=code==38 ? 3 : code-17
    if k<1 || k>3 || g.equipped[p]==k {return false}

    if !g.owned[p][k-1] {
        price:=shop_price(p,k)
        if g.s.cp<price {return false}
        g.owned[p][k-1]=true
        purchase(price,code,p+1)
    } else {
        g.notice,g.notice_owner,g.notice_at=40,p+1,g.s.frame
        kit_click(true)
    }
    g.equipped[p]=k
    return true
}
inventory_action :: proc(code:int)->bool {

    if g.s.panel!=28 || code<40 || code>51 {return false}
    p,k:=(code-40)/3,(code-40)%3+1
    if !g.owned[p][k-1] || g.s.hero[p].dead!=0 {return false}
    g.equipped[p]=g.equipped[p]==k ? 0 : k
    g.notice,g.notice_owner,g.notice_at=40,p+1,g.s.frame
    kit_click(g.equipped[p]!=0)
    return true
}
living_roster :: proc()->int {
    n:=0
    for h in g.s.hero {n+=int(h.dead==0)}
    return n

}

Revival_Cost :: 8
Revival_Offer_Byte :: 0

// Only a wiped roster needs an emergency advance at muster. With no
// living buyer it can fund only a revival. Keep the offer across saves
// and skipped deployments; charge future conquests only on acceptance.
revival_loan :: proc()->int {return int(g.reserve[Revival_Offer_Byte])}
offer_recovery :: proc() {
    if living_roster()!=0 || g.s.cp>=Revival_Cost {return}
    advance:=Revival_Cost-g.s.cp
    g.reserve[Revival_Offer_Byte]=u8(advance)
    g.s.cp+=advance
}
revive :: proc(p:int)->bool {
    if p<0 || p>=len(g.s.hero) {return false}
    if g.s.hero[p].dead==0 || g.s.cp<Revival_Cost {return false}
    id:=p+1

    u:=&g.c[id]
    purchase(Revival_Cost,17,id)
    g.debt+=revival_loan()
    g.reserve[Revival_Offer_Byte]=0
    g.s.hero[p].dead=0
    u.hp=full_hp(id)
    u.withdrew=false
    u.tile=-1
    if g.s.phase==0 {
        local_levy(id)
        u.tile=u.home
    }
    return true

}
command :: proc(code:int,x,y:f32)->bool {
    panel_code:=g.s.panel
    if code==9 {
        if panel_code==0 {return false}
        g.s.panel=0
        return true
    }
    if code>=20 && code<=23 {return map_command(code,x,y)}
    if code==27 {

        if panel_code!=0 {return false}
        if g.s.phase==2 && g.s.cp>=1 && !g.requested {
            g.requested=true
            return true
        }
        if !can_intervene() {return false}
        g.requested=false
        g.s.panel=27
        return true
    }

    if code==5 || code==6 {
        if panel_code!=0 && panel_code!=27 {return false}
        return miracle(code)
    }
    if !safe_menu() {return false}
    if code==7 || code==8 || code==26 || code==28 {
        if !menu_tab(panel_code) || !menu_tab(code) {return false}
        if code==8 && (panel_code==0 || panel_code==26) {g.selected=0}
        if code==26 {g.invited=true}
        g.s.panel=code

        return true
    }
    if code>=30 && code<=33 {
        if panel_code!=0 || !eligible_fork(code-30) {return false}
        g.selected=code-30
        g.s.panel=code
        g.invited=true
        return true
    }
    if code>=40 && code<=51 {return inventory_action(code)}

    if code>=10 && code<=13 {
        if panel_code!=7 && panel_code!=8 {return false}
        g.selected=code-10
        return true
    }
    p:=g.selected
    if code==14 || code==15 {
        if panel_code!=7 && panel_code!=30+p {return false}
        return promote(p,code-13)
    }

    if code==16 {
        if panel_code!=7 || g.s.hero[p].dead!=0 || g.s.cp<1 {return false}
        if !recruit(p+1) {return false}
        purchase(1,16,p+1)
        return true
    }
    if code==17 {
        if panel_code!=7 {return false}
        return revive(p)
    }

    if code==18 || code==19 || code==38 || code==39 {return shop_action(code)}
    if g.s.phase!=0 || (panel_code!=0 && panel_code!=26) {return false}
    switch code {
    case 1:
        // Revival is a separate Party decision, never an expense on Deploy.
        // Without a defender the enemy marches unopposed and settles the turn.
        g.s.panel=0
        g.invited=true
        g.notice=0
        g.reserve[Last_Fall_Byte]=0
        start_turn()

    case 2:
        g.s.setup=(g.s.setup+1)%3
        arrange()
    case 3,4:
        if g.road!=code-3 {
            g.road=code-3
            generate_coast()
        }
    case: return false
    }

    return true
}
// The same two living officers propose the alternatives regardless of selection.
proposer :: proc(plan:int)->int {
    preferred:=[3][2]int{{1,2},{1,4},{2,3}}
    a:=preferred[g.s.mission][0]
    if hex_of(a)<0 {
        for id in 1..<5 {
            if hex_of(id)>=0 {a=id; break}
        }

    }
    if hex_of(a)<0 {return 0}
    if plan==0 {return a}
    b:=preferred[g.s.mission][1]
    if b!=a && hex_of(b)>=0 {return b}
    for id in 1..<5 {
        if id!=a && hex_of(id)>=0 {return id}
    }
    return a
}
