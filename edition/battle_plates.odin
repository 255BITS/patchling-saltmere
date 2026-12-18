package game

// Keep the two commands independent. A Ward receipt belongs to the physical
// receiver and the weapon that spent it, not to the clash-wide running sum.
Ward_Start_Byte :: 178

spell_cues :: proc()->(string,string) {
    b:=&g.b
    ward,ice:="",""
    id:=b.ward_target
    start:=int(g.reserve[Ward_Start_Byte])
    pick:=-1
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if !l.done || l.miss || l.kind==3 || g.reserve[Ward_Share_Byte+i]==0 {continue}
        if l.impact<start {continue}
        if pick<0 || l.impact>b.lanes[pick].impact || (l.impact==b.lanes[pick].impact && i==b.lead) {pick=i}
    }
    if pick>=0 {
        l:=&b.lanes[pick]
        n:=int(g.reserve[Ward_Share_Byte+pick])
        ward=join("Ward: ",unit_name(l.source)," → ",unit_name(l.target)," · ",num(n)," blocked")
    } else if live(id) && b.f[id].ward>0 {
        ward=join(officer_name(id)," · Ward blocks up to ",num(b.f[id].ward)," damage")
    }
    if ward!="" && start>0 {ward=join(ward," · −1 Gold")}
    if b.freeze_next!=0 {
        target:=officer_name(b.freeze_next)
        if live(b.freeze_next) {
            ice=join("Freeze · ",target," skips next wave · −1 Gold")
            if live(b.frozen) {ice=join(officer_name(b.frozen)," frozen · Freeze ",target," next · −1 Gold")}
        } else {ice=join("Freeze · ",target," withdrew")}
    } else if b.frozen!=0 && live(b.frozen) {
        ice=join("Freeze · ",officer_name(b.frozen)," stopped this wave")
    }
    return ward,ice
}

// Label rails are registered to the original ranks, never to a moving lunge.
battle_plates :: proc(v:Stage,headline:string) {
    b:=&g.b
    counts:=[5]string{"0 troops","1 troop","2 troops","3 troops","4 troops"}
    spacing:=min(max(61,v.h*.26676),(v.h-4)/3)
    mid:=clamp(v.h*.545,spacing+30,v.h-spacing-30)
    if v.w<490 && v.h>=260 {mid=min(v.h-spacing-30,max(mid,spacing+85))}
    r:=v.rail*.5-2
    size:=clamp(v.rail*.15,14,17)
    at:[10][2]f32
    // Lay down every meter first. Text is the final layer, including at
    // full recoil and in the three closely spaced rows of a short phone.
    for id in 1..<9 {
        f:=&b.f[id]
        if !f.present || (f.before<=0 && id!=b.mourning) {continue}
        if b.mourning!=0 && b.mourning!=id {continue}
        side:=faction(id)
        x:=side>0 ? v.rail*.5+2 : v.w-v.rail*.5-2
        y:=mid+(f.home_y-330)*spacing/78
        at[id]=[2]f32{x,y}
        c:=side_color(side)
        box(x-r,y-29,r*2,58,0x081a32,.89)
        line(x-r,y-29,x+r,y-29,1.5,c,.97)
        if b.mourning==0 && (id==captain(g.s.source) || id==captain(b.interceptor)) {
            line(x-r,y+29,x+r,y+29,1.6,Honey,.96)
        }
        if b.mourning==0 && id==captain(g.s.target) {
            edge:=x+f32(side)*r
            tint:=f.ward>0 ? 0xa0edff : Honey
            line(edge,y-27,edge,y+27,2,tint,.98)
        }
        width:=(r*2-6)/f32(full_hp(id))
        box(x-r+3,y+8,r*2-6,3,0x030b17)
        if f.hp>0 {box(x-r+3,y+8,width*f32(f.hp),3,c)}
        if f.before>f.hp {
            box(x-r+3+width*f32(f.hp),y+8,width*f32(f.before-f.hp),3,0xffdf9e,.65)
        }
    }
    for id in 1..<9 {
        x,y:=at[id][0],at[id][1]
        if x==0 {continue}
        f:=&b.f[id]
        c:=side_color(faction(id))
        label(officer_name(id),x,y-18,size,c,0,1,r*2-4)
        hp:string
        if f.before!=f.hp || f.damage>0 || f.healing>0 {
            hp=join(num(f.before),"→",num(f.hp)," HP")
        } else {
            hp=join(num(f.hp)," HP")
        }
        label(hp,x,y-2,14,Ivory,0,1,r*2-2)
        if b.mourning!=0 {continue}
        before,left:=wave_men(id),men(id)
        detail:=counts[left]
        if f.hp<=0 {
            detail=id<=4 && g.s.hero[id-1].dead!=0 ? "Fallen" : "Withdrew"
        } else if before!=left {
            detail=join(num(before),"→",num(left),v.rail<91 ? " men" : " troops")
        }
        label(detail,x,y+20,14,before>left ? Honey : 0xe3eef1,0,1,r*2-2)
    }
    if b.mourning!=0 || b.shown<b.deaths {return}
    ward,ice:=spell_cues()
    px:=clamp(min(v.h*.038,v.w*.043),14,18)
    y:=px*.5+4
    // A short landscape field has side rails beside the title. On a
    // portrait field use the full sky until a line actually reaches them.
    gutter:=mid-spacing-30
    width:=max(1,min(v.w-10,456))
    safe:=max(1,min(width,v.w-v.rail*2-12))
    if y+px*.5+1>=gutter {width=safe}
    if headline!="" && lead_lane()!=nil {
        lead:=join(headline," → ",unit_name(b.lanes[b.lead].target))
        label(lead,v.w*.5,y,px,Ivory,0,1,width)
    }
    y+=px+3
    if y+8>=gutter {width=safe}
    if ward!="" {
        label(ward,v.w*.5,y,14,0xb3f6ff,0,1,width)
        y+=17
    }
    if ice!="" {
        if y+8>=gutter {width=safe}
        label(ice,v.w*.5,y,14,0xb3f6ff,0,1,width)
    }
    if ward=="" && ice=="" {
        cue:=exchange_cue()
        if cue!="" {label(cue,v.w*.5,y,14,0xffdf9e,0,1,width)}
    }
}
