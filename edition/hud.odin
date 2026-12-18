package game

verdict_text :: proc()->(string,string,int) {
    v:=g.previous
    won:=v.outcome>0
    actor:=won ? v.hero : v.enemy
    title:=join(won ? "Victory · " : "Defeat · ",place_name(v.mission))
    reason:=""
    if v.reason==3 {
        if actor==0 {actor=v.hero}
        reason=" · No defenders left."
    } else if v.mission==0 {
        reason=" held the arch."
        if !won && actor==0 {
            pushed:=int(g.reserve[Arch_Shove_Byte])
            actor=pushed>0 ? pushed : v.hero
            reason=pushed>0 ? " pushed back. Arch open." : " · Arch unclaimed."
        }
    } else if v.mission==1 {
        if actor==0 {actor=v.hero}
        reason=won ? " · Both flags won." : " · Flags not secured."
    } else {
        reason=won ? " saved the bell." : " broke the bell."
    }
    detail:=join(officer_name(actor),reason)
    if actor==0 {detail="No defenders remained."}
    detail=join(detail," +",gold(v.gold))
    if v.paid>0 {
        detail=join(detail," · ",gold(v.paid)," repaid")
    }
    detail=join(detail," · Next: ",place_name((v.mission+1)%3))
    return title,detail,portrait(actor)
}

verdict_goal :: proc()->string {
    n:=living_roster()
    if n==0 {return "No survivors. Revive in Party before Deploy."}
    id:=int(g.reserve[Last_Fall_Byte])
    if id>=1 && id<=4 && g.s.hero[id-1].dead!=0 {return join(officer_name(id)," fell · ",num(n)," return · Revival: ",gold(Revival_Cost))}
    if n==1 {return "One officer returns at full HP with gear."}
    return join(num(n)," return at full HP · Gear and XP carry over")
}

front_state :: proc()->string {
    switch g.s.mission {
    case 1:
        flags:=int(g.land[g.goals[0]].flag>0)+int(g.land[g.goals[1]].flag>0)
        return join("Mill flags ",num(flags),"/2")
    case 2: return join("Bell ",num(g.bell),"/10 HP")
    }
    holder:=control(g.goals[0])
    if holder==0 {
        id:=occupant(g.goals[0])
        if id!=0 {return join(officer_name(id)," pushed back · Arch open")}
        return "Arch unclaimed"
    }
    return join(officer_name(holder)," holds the arch")
}

terrain_name :: proc(t:int)->string {
    names:=[9]string{"Sea","Road","Reeds","Ridge","Grove","Shoal","Bridge","Mill","Abbey"}
    return names[g.land[t].kind]
}

scout_info :: proc(t:int) {
    p:=g.land[t]
    title:=terrain_name(t)
    cost:=p.cost==0 ? "Blocked" : join("Cost ",num(p.cost))
    id:=occupant(t)
    if t==g.goals[0] || t==g.goals[1] {
        if g.s.mission==0 {title="Bell Bridge"}
        if g.s.mission==1 {title=t==g.goals[0] ? "North mill" : "South mill"}
        if g.s.mission==2 {title="Gull Abbey"}
    }
    if id==0 {
        facts:=[9]string{"No crossing","Open ground","Arrows lose 2 damage","Blocks low shots","Arrows lose 2 damage","Horses cannot cross","Dry crossing","Occupy to claim the flag","Guard the bell and its steps"}
        detail:=facts[p.kind]
        for q in 1..<5 {
            if hex_of(q)<0 {continue}
            step:=walk_cost(q,t)
            if step==p.cost {continue}
            detail=join(detail," · ",officer_name(q),step==0 ? " cannot cross" : join(" pays ",num(step)))
            break
        }
        if t==g.goals[0] || t==g.goals[1] {
            detail=front_state()
            if g.s.mission==1 {detail=join(detail,p.flag>0 ? " · Yours" : (p.flag<0 ? " · Enemy flag" : " · Unclaimed"))}
        }
        if p.scar==3 {detail="Ice Bridge · Dry crossing"}
        if p.cost>0 && t!=g.goals[0] && t!=g.goals[1] {
            for q in 5..<9 {
                if !can_reach_tile(q,t) {continue}
                detail=join(detail," · ",officer_name(q)," in range")
                break
            }
        }
        caption(join(title," · ",cost),detail)
        return
    }
    foe:=0
    threat:=0
    for q in 1..<9 {
        if faction(q)==faction(id) || hex_of(q)<0 {continue}
        if can_reach(id,q) && (foe==0 || distance(t,hex_of(q))<distance(t,hex_of(foe))) {foe=q}
        if can_reach(q,id) && (threat==0 || distance(t,hex_of(q))<distance(t,hex_of(threat))) {threat=q}
    }
    sight:="No foe in reach"
    if foe!=0 {sight=join("Can hit ",officer_name(foe))}
    if threat!=0 {sight=join(officer_name(threat)," threatens from ",num(distance(t,hex_of(threat)))," hexes")}
    if id==4 {
        sight=join("Heal within ",num(reach(4))," hexes")
        for q in 1..<4 {
            if hex_of(q)<0 || distance(t,hex_of(q))<=reach(4) {continue}
            sight=join(officer_name(q)," outside healing range")
            break
        }
    } else if guard_link(id) {
        pin:=accessory(1)==1 && distance(hex_of(1),t)==guard_range()
        guard:=pin ? "Gull Pin guard" : "Bram can guard"
        sight=threat==0 ? guard : join(officer_name(threat)," in range · ",guard)
    } else if id==1 {
        sight=join(accessory(1)==1 ? "Gull Pin · Guard " : "Guard ",num(guard_range()),guard_range()==1 ? " hex" : " hexes")
        if accessory(1)!=1 && safe_menu() {sight=join("Guard ",num(guard_range()),"→",num(guard_range()+1)," hexes with Gull Pin")}
    } else if id==6 {
        sight="Pike Drive shoves · Stops riders"
    } else if id==7 {
        sight="Hook Cut bypasses shields · Ward works"
    } else if id==8 {
        sight="Toll of Life heals 3 HP or strikes"
    }
    step:=walk_cost(id,t)
    if step!=p.cost {cost=step==0 ? "No entry" : join("Cost ",num(step))}
    caption(join(officer_name(id)," · ",title," · ",cost),
        join(num(g.c[id].hp)," HP · ",num(men(id))," troops · Reach ",num(reach(id))," · ",sight),portrait(id))
}

purchase_caption :: proc() {
    id:=g.notice_owner
    switch g.notice {
    case 14,15:
        price:=g.s.hero[id-1].star==0 ? First_Class_Cost : Specialty_Cost
        prior:=g.s.hero[id-1].star==0 ? 0 : g.s.hero[id-1].line
        troops:=join(description(id-1,prior,3)," → ",description(id-1,class_of(id),3))
        caption(join(officer_name(id)," → ",description(id-1,class_of(id),0)),
            join(skill_name(id)," · ",troops," · +1 HP · −",gold(price)),id)
    case 16: caption(join(officer_name(id)," · Reinforced"),join(num(men(id))," troops · −1 Gold"),id)
    case 17: caption(join(officer_name(id)," · Revived"),join(g.s.phase==0 ? "Back at full HP · −" : "Full HP next muster · −",gold(Revival_Cost)),id)
    case 18,19,38:
        k:=g.notice==38 ? 3 : g.notice-17
        caption(join(officer_name(id)," · ",item_text(id-1,k,0)),join("−",gold(shop_price(id-1,k))," · ",kit_effect(id-1,k)),id)
    case 40:
        k:=gear(id-1,0)
        if k!=0 {caption(join(officer_name(id)," · ",kit_name(id-1)),kit_effect(id-1,k),id)} else {
            caption(join(officer_name(id)," · ",weapon(id)),"Accessory stored · No Gold spent",id)
        }
    }
}

clash_summary :: proc()->(string,int) {
    id:=g.last_ally
    summary:=""
    if g.b.deaths>0 {
        id=g.b.fallen[0]
        killer:=g.b.f[id].killer
        summary=join(officer_name(id)," fell · Revive: ",gold(Revival_Cost))
        if killer>0 {summary=join(unit_name(killer)," killed ",officer_name(id)," · Revive: ",gold(Revival_Cost))}
        if g.s.hero[id-1].dead==0 {summary=join(officer_name(id)," revived · Back next muster")}
    } else {
        worst:=0
        for q in 1..<5 {
            f:=&g.b.f[q]
            if !f.present {continue}
            left:=0
            for j in 0..<4 {left+=int(live(soldier(q,j)))}
            loss:=f.rank_start-left
            score:=100*int(g.c[q].withdrew)+16*loss+max(0,f.initial-f.hp)
            if score<=worst {continue}
            id,worst=q,score
            if g.c[q].withdrew {
                summary=join(officer_name(q)," withdrew · Back next muster")
            } else if loss>0 {
                summary=join(officer_name(q)," lost ",num(loss),loss==1 ? " troop" : " troops")
            } else {
                summary=join(officer_name(q)," · ",num(f.initial)," → ",num(f.hp)," HP")
            }
        }
    }
    return summary,id
}

report_caption :: proc() {
    summary,id:=clash_summary()
    change:=report_change()
    if summary=="" {summary=field_xp()}
    if change!="" {summary=join(summary," · ",change)}
    caption(g.b.won ? "Clash won" : "Clash lost",summary,portrait(id))
}

march_place :: proc(t:int)->string {
    if g.s.mission==0 && t==g.goals[0] {return "arch"}
    if g.s.mission==1 && t==g.goals[0] {return "north mill"}
    if g.s.mission==1 && t==g.goals[1] {return "south mill"}
    if g.s.mission==2 && t==g.goals[0] {return "bell"}
    return terrain_name(t)
}

march_path :: proc(id:int)->string {
    if id==0 {return ""}
    u:=&g.c[id]
    name:=officer_name(id)
    if u.length==0 {return join(name," holds ",march_place(u.tile))}
    t:=u.route[u.length-1]
    dest:=march_place(t)
    origin:=march_origin(id)
    if origin<0 || march_place(origin)==dest {
        steps:=u.length==1 ? " step" : " steps"
        return join(name," · ",num(u.length),steps," → ",dest)
    }
    return join(name,": ",march_place(origin)," → ",dest)
}

march_caption :: proc() {
    aims:=[3]string{"Race to the arch","Take both flags","Defend the bell"}
    a,e:=0,0
    for i in 0..<g.orders {
        id:=g.order[i]
        if id<=4 && a==0 {a=id}
        if id>4 && e==0 {e=id}
    }
    story:=march_path(a)
    if story!="" && e!=0 {story=join(story," · ")}
    if e!=0 {story=join(story,march_path(e))}
    caption(join("Turn ",num(g.s.turn)," · ",aims[g.s.mission]),story,portrait(a==0 ? e : a))
}

contact_detail :: proc(source,target,gap:int)->string {
    text:=join(officer_name(source)," can hit ",officer_name(target)," at ",num(gap),gap==1 ? " hex" : " hexes")
    if source==5 && target==2 && gap<=2 {
        if in_cover(2) {return join(text," · Cover blocks 2 damage")}
        if g.b.f[1].present && line_screen() {return join(text," · A guard can screen Linn")}
        if guard_link(2) && g.b.f[1].present {
            if accessory(1)==1 && distance(hex_of(1),hex_of(2))==guard_range() {return join(text," · Gull Pin lets Bram guard")}
            return join(text," · Bram can cover Linn")
        }
        return join(text," · Heart Shot risks 6 damage")
    }
    if source==6 {
        if target==1 && accessory(1)==2 {return join(text," · Lead Boots stop 1 shove")}
        if mounted(target) {return join(text," · Pikes stop riders")}
        if pressing_goal(hex_of(target)) {return join(text," · A shove breaks control")}
        return join(text," · Pike Drive can shove")
    }
    if source==7 {return join(text," · Hook Cut bypasses shields")}
    if source==8 {return join(text," · Ansel can heal instead")}
    if target==6 && source==3 && accessory(3)==1 {
        return join(text," · Coal Ring adds 2 damage")
    }
    if target==8 && source==2 {return join(text," · Stop Ansel's healing")}
    for id in 1..<5 {
        if hex_of(id)<0 || g.b.f[id].present {continue}
        d:=distance(hex_of(id),hex_of(g.foe))
        if d>reach(id) {
            return join(text," · ",officer_name(id)," ",num(d)," hexes away, reach ",num(reach(id)))
        }
        if !can_reach(id,g.foe) {
            return join(text," · Ridge blocks ",officer_name(id))
        }
        return join(text," · ",officer_name(id)," in reserve")
    }
    if g.s.mission==2 && pressing_goal(g.s.location) {return join(text," · Bell under threat")}
    if g.s.mission==1 {return join(text," · ",front_state())}
    return join(text," · ",terrain_name(g.s.location))
}

map_caption :: proc() {
    if g.notice!=0 && (safe_menu() || (g.s.phase==1 && g.s.frame-g.notice_at<48)) {purchase_caption(); return}
    pick:=scout_hex()
    if pick>=0 {scout_info(pick); return}
    switch g.s.phase {
    case 0:
        title:=road_name(g.road)
        detail:="Select a hex to see movement cost and threats."
        if g.s.mission==0 && hex_of(2)>=0 {
            if can_reach(5,2) {
                detail=in_cover(2) ? "Reeds cut Vey's arrow damage to Linn by 2." : "Vey can shoot Linn. Reeds cut arrow damage by 2."
                if distance(hex_of(5),hex_of(2))<=2 && !in_cover(2) && g.c[2].hp<=6 {detail="Vey can kill Linn at 2 hexes. Reeds cut arrow damage by 2."}
            }
            if line_screen() {detail="Bram's guard can take Linn's hit. Her reply loses 2 damage."}
        }
        if living_roster()==0 {detail=join("No defenders · Revival costs ",gold(Revival_Cost))}
        caption(title,detail,portrait(proposer(g.road)))
    case 1: march_caption()
    case 2:
        gap:=distance(hex_of(g.ally),hex_of(g.foe))
        source,target:=approach_pair()
        text:=contact_detail(source,target,gap)
        if g.requested {text="Intervene queued · Pause before the first shot. No Gold spent."}
        caption(join(officer_name(source)," against ",officer_name(target)),text,portrait(source))
    case 4: report_caption()
    }
}

draw_queue :: proc() {
    actor,next:=initiative()
    now,after:="",""
    switch g.s.phase {
    case 0: now,after="Muster","Deploy"
    case 1: now,after="March","Check range"
    case 2:
        now,after="Contact","Clash"
        if g.reserve[Approach_Byte]!=0 {actor,next=0,g.b.queue[0]}
    case 3:
        now,after="Clash","Report"
        actor,next=g.s.source,g.b.next
        if next>0 && (g.b.wave>=3 || (g.b.age>=g.b.meet && !wave_possible())) {next=0}
        if next>0 && !live(next) {next,after=0,"Regroup"}
        if next>0 && next==g.b.freeze_next {next,after=0,join(officer_name(next)," frozen")}
        if g.b.shown<g.b.deaths {next,after=0,"Loss"}
        if g.b.mourning!=0 {
            actor,now=0,"Loss"
            if next!=0 || (after!="Report" && after!="Loss") {after="Regroup"}
            next=0
        }
    case 4: now,after="Report",g.previous.chapter==g.s.chapter ? "Verdict" : "March"
    case 5:
        now,after=g.s.outcome>0 ? "Victory" : "Defeat",place_name((g.s.mission+1)%3)
        if actor!=0 && hex_of(actor)<0 {actor=0}
    }
    if actor>0 {now=unit_name(actor)}
    if next>0 {after=unit_name(next)}
    initiative_bar(now,after,actor,next)
}

paint :: proc(w,h,alpha,time:f32,reduced:bool) {
    view_width,view_height=w,h
    a:=clamp(alpha,0,1)
    headline:=""
    if g.s.phase==3 {
        headline=lead_title()
        clash_scene(w,h,a,time,reduced,headline)
    } else {
        field_scene(w,h,a,time,reduced)
    }
    goal:=objective_text()
    if g.s.phase==4 {goal=report_goal()}
    if g.s.phase==5 {goal=verdict_goal()}
    header(join(num(g.s.chapter)," · ",place_name(g.s.mission)),goal)
    purse:=gold(g.s.cp)
    badge(purse,join("Turn ",num(g.s.turn),"/",num(g.s.limit)))
    draw_queue()
    tabs:=safe_menu() && menu_tab(g.s.panel)
    button(0,26,"Deploy","Compare free plans and formations.",tabs && g.s.phase==0)
    button(1,7,"Party","Classes, troops, equipment and revival.",tabs)
    button(2,8,"Shop",join("Equip an accessory · ",purse),tabs)
    request:=g.s.phase==2 && !g.requested && g.s.cp>=1
    help:=request ? "Pause before the first shot. Casting costs 1 Gold." : "Pause for Ward or Freeze · 1 Gold"
    if g.s.cp<1 {help="Each spell costs 1 Gold."}
    button(3,27,"Intervene",g.requested ? "Pause queued" : help,g.s.panel==0 && (request || can_intervene()))
    button(4,20,"Follow","Return to the contested ground.",g.s.panel==0 && g.s.phase!=3)
    if g.s.phase==5 {
        title,detail,face:=verdict_text()
        caption(title,detail,face)
        if g.previous.chapter>0 {chapter_banner(title,detail,face)}
    } else if g.s.phase==3 {fight_words(headline)} else {map_caption()}
    if g.previous.chapter>0 && g.s.phase==0 {
        title,detail,face:=verdict_text()
        chapter_banner(title,detail,face)
    }
    if g.s.panel!=0 {draw_menu()}
}
