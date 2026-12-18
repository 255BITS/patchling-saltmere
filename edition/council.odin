package game

place_name :: proc(mission:int)->string {
    names:=[3]string{"Bell Bridge","Twin Mills","Gull Abbey"}
    return names[mission]
}
portrait :: proc(id:int)->int {return id>=1 && id<=8 ? id : 0}
gold :: proc(n:int)->string {return join(num(n)," Gold")}
shortfall :: proc(price:int)->string {
    if price<=g.s.cp {return ""}
    return join(" · Need ",gold(price-g.s.cp)," more")
}

road_name :: proc(plan:int)->string {
    names:=[3][2]string{{"High Road","Reed Ford"},{"Stone Dam","Orchard Paths"},{"Choir Steps","Cloister Pools"}}
    return names[g.s.mission][plan]
}
objective_text :: proc()->string {
    if g.s.mission==0 {return "Hold Bell Bridge as turn 4 ends or lose."}
    if g.s.mission==1 {return "Own both mill flags by turn 6 or lose."}
    return "The bell must survive turn 5 or you lose."
}

panel_tabs :: proc() {
    if g.s.phase==0 && g.s.panel!=26 {card(26,"Deploy","Compare two free plans and three formations.")}
    if g.s.panel!=7 {card(7,"Party","Promote, hire troops or revive a fallen officer.")}
    if g.s.panel!=28 {card(28,"Inventory","Equip or store owned gear for free.")}
    if g.s.panel!=8 {card(8,"Shop",join("Equip one accessory per officer · ",gold(g.s.cp)))}
}

plan_trade :: proc(plan,north,south:int)->string {
    if north==0 {return "No defenders. Revive an officer in Party."}
    if g.s.mission==0 {
        if plan==0 {
            if hex_of(2)<0 {return "The ridge slows Holt. The road has no cover."}
            if line_screen() {return "Bram screens Linn. Her reply loses 2 damage."}
            if full_hp(2)>6 || g.s.setup==1 {return "The ridge slows Holt. Linn faces Vey's bow."}
            if g.s.setup==2 && hex_of(3)>=0 {return "Odo starts by the arch. Vey can kill Linn."}
            if hex_of(1)<0 {return "The ridge slows Holt. Vey can kill Linn."}
            return "Bram races to the arch. Vey can kill Linn."
        }
        if hex_of(2)<0 {return "Reeds cut arrow damage by 2. Holt crosses faster."}
        if hex_of(4)<0 {return "Reeds protect Linn. Holt crosses faster."}
        return "Reeds shield Linn. Holt reaches Maud sooner."
    }
    if g.s.mission==1 {
        if plan==0 {
            if hex_of(1)>=0 {return "Bram crosses fast. Kitt's axe bypasses his shield."}
            return "A fast road to both flags, for Kitt too."
        }
        wing_id:=north==4 ? south : north
        if hex_of(4)>=0 && wing_id!=0 && distance(hex_of(4),hex_of(wing_id))>reach(4) {
            return join("Orchard cover. Maud can't heal ",officer_name(wing_id)," yet.")
        }
        return "Dry west path. Shoals split the two flags."
    }
    if plan==0 {return "Steps slow Holt. Vey shoots 4 hexes from ridges."}
    riders:=(hex_of(1)>=0 && mounted(1)) || (hex_of(2)>=0 && mounted(2))
    if riders {return "Reeds blunt Vey's shots. Horses can't ford pools."}
    return "Reeds cut arrow damage by 2. Pools split allies."
}

deployment_panel :: proc() {
    lead:=proposer(g.road)
    lines:=[3]string{"Open Line","Shield Line","Split Wings"}
    north,south:=0,0
    for id in 1..<5 {
        t:=hex_of(id)
        if t<0 {continue}
        if north==0 || t<hex_of(north) {north=id}
        if south==0 || t>hex_of(south) {south=id}
    }
    flanks:="No defenders"
    if north!=0 {flanks=join("North: ",officer_name(north))}
    if south!=north {flanks=join(flanks," · South: ",officer_name(south))}
    brief:="Plans and formations are free."
    if g.s.chapter==1 {brief=join("Free plans · Class: 2 XP and ",gold(First_Class_Cost))}
    summary:=flanks
    screened:=line_screen()
    if screened {brief="Screening Linn costs her shot 2 damage."}
    if g.s.mission==0 && north!=0 && north!=south {
        summary=join("North: ",officer_name(north)," vs Vey · South: ",officer_name(south)," vs Holt")
    } else if g.s.mission==1 && north!=0 && north!=south {
        summary=join("North: ",officer_name(north)," vs Kitt · South: ",officer_name(south)," vs Ansel")
    }
    if g.s.chapter>1 {
        for p in 0..<4 {
            price:=fork_cost(p)
            if price==0 || g.c[p+1].hp<=0 {continue}
            what:=g.s.hero[p].line==0 ? "class" : "specialty"
            brief=join("Party: ",officer_name(p+1)," · ",what," for ",gold(price))
            if eligible_fork(p) {break}
        }
    }
    fallen:=int(g.reserve[Last_Fall_Byte])
    if fallen<1 || fallen>4 || g.s.hero[fallen-1].dead==0 {
        fallen=0
        for h,p in g.s.hero {
            if h.dead!=0 {fallen=p+1; break}
        }
    }
    if fallen!=0 {
        brief=join(officer_name(fallen)," fell · Revive in Party: ",gold(Revival_Cost))
    }
    if lead==0 {
        brief=join("Party: revive for ",gold(Revival_Cost))
        if revival_loan()>0 {brief=join("Party: borrow ",gold(revival_loan())," to revive.")}
    }
    goal:=objective_text()
    if g.previous.chapter>0 {goal=join("New goal: ",goal)}
    panel(place_name(g.s.mission),join(goal,"\n",brief),portrait(lead))
    for plan in 0..<2 {
        id:=proposer(plan)
        name:=id==0 ? "" : join(officer_name(id)," · ")
        title:=join(plan==g.road ? "✓ " : "",name,road_name(plan))
        card(3+plan,title,plan_trade(plan,north,south),true,portrait(id))
    }
    card(2,join("Formation · ",lines[g.s.setup]),summary)
    commitment:=join(officer_name(lead)," · ",road_name(g.road)," · Auto battle")
    if lead==0 {commitment="No defenders. Deploying concedes this field."}
    card(1,"Deploy",commitment)
}

fork_rows :: proc(p:int) {
    h:=g.s.hero[p]
    if h.dead!=0 || h.star!=0 {return}
    price:=fork_price(p)
    ready:=eligible_fork(p)
    note:=""
    if g.c[p+1].hp<=0 {
        note=" · Next muster"
    } else if fork_cost(p)==0 {
        level:=h.line==0 ? 2 : 3
        note=join(" · Need ",num(2*(level-1)-h.xp)," XP for Lv ",num(level))
    } else if !ready {
        note=shortfall(price)
    } else if g.s.panel==7 {
        note=" · Ready · +1 HP"
    }
    for branch in 1..<3 {
        k:=fork_job(p,branch)
        details:=join(description(p,k,1)," · ",description(p,k,2),"\n",description(p,k,3))
        if k<=2 {
            j:=3+(k-1)*2
            details=join(details," → ",description(p,j,0)," / ",description(p,j+1,0))
        }
        card(13+branch,join(description(p,k,0)," · ",gold(price)),join(details,note),ready)
    }
}

owner_rows :: proc() {
    for p in 0..<4 {
        id:=p+1
        status:=weapon(id)
        if eligible_fork(p) {status=g.s.hero[p].line==0 ? "Class ready" : "Specialty ready"}
        if g.s.hero[p].dead!=0 {status="Fallen"} else if g.c[id].withdrew {status="Withdrew"}
        card(10+p,officer_name(id),status,true,id)
    }
}

kit_name :: proc(p:int)->string {
    k:=gear(p,0)
    if k==0 {return "Empty slot"}
    return item_text(p,k,0)
}

company_panel :: proc(p:int,shop:bool) {
    id:=p+1
    h:=g.s.hero[p]
    prompt:=join(weapon(id)," · ",skill_name(id),"\n",description(p,class_of(id),2))
    if shop {
        slot:=gear(p,0)==0 ? "Empty slot" : join("Wearing ",kit_name(p))
        prompt=join(weapon(id)," · ",slot,"\n",class_budget(p))
    } else if h.dead!=0 {
        prompt=join(weapon(id)," · ",skill_name(id),"\n",loss_effect(id))
    } else if g.c[id].withdrew {
        prompt=join(weapon(id)," · ",skill_name(id),"\nWithdrew · Full HP next muster")
    } else if g.s.phase==4 && hex_of(id)<0 {
        prompt=join(weapon(id)," · ",skill_name(id),"\nRevived · Rejoins next muster")
    }
    panel(officer_name(id),prompt,id)
    owner_rows()
    if shop {
        shop_rows(p)
        return
    }
    if h.dead!=0 {
        detail:=join(g.s.phase==0 ? "Rejoin now at full HP" : "Full HP next muster",shortfall(Revival_Cost))
        if revival_loan()>0 {
            detail=join("Borrow ",gold(revival_loan())," from future wins. Rejoin now at full HP.")
        }
        card(17,join("Revive ",officer_name(id)," · ",gold(Revival_Cost)),detail,g.s.cp>=Revival_Cost)
        return
    }
    fork_rows(p)
    troop:=description(p,class_of(id),3)
    full:=men(id)>=4
    detail:=full ? "All 4 places filled." : join(num(men(id))," → ",num(men(id)+1)," troops",shortfall(1),class_trade(p,1))
    card(16,join("Hire · ",troop," · 1 Gold"),detail,!full && g.s.cp>=1)
}

inventory_panel :: proc() {
    count:=0
    for p in 0..<4 {for k in 1..<4 {count+=gear(p,k)}}
    panel("Inventory",count==0 ? "Issued weapons are ready. Find accessories in Shop." : "Equip or store for free · One slot each")
    for p in 0..<4 {
        for k in 1..<4 {
            if gear(p,k)==0 {continue}
            state:=gear(p,0)==k ? "Equipped" : "Stored"
            alive:=g.s.hero[p].dead==0
            if !alive {state=join(state," · Fallen")}
            card(40+p*3+k-1,join(item_text(p,k,0)," · ",officer_name(p+1)),
                join(state," · ",kit_effect(p,k)),alive,p+1)
        }
    }
}

intervention_panel :: proc() {
    a,b:=spell_target(5),spell_target(6)
    panel("Intervene","Paused · Cast to resume or return for free.")
    ward:="Block up to 4 damage before this clash ends."
    if a!=0 {
        ix:=pending_strike(a)
        if ix>=0 {ward=join(unit_name(g.b.lanes[ix].source)," is attacking. Block up to 4 damage this clash.")}
        if ix<0 {ward="Block up to 4 damage from later hits, not past hits."}
    }
    ice:="Stop this enemy next wave. Shots in flight still land."
    if g.b.freeze_next!=0 {ice=join(officer_name(g.b.freeze_next)," is already frozen for next wave.")}
    card(5,join("Ward · 1 Gold",a==0 ? "" : join(" · ",officer_name(a))),
        a==0 ? "No ally can use a ward now." : ward,a!=0,portrait(a))
    card(6,join("Freeze · 1 Gold",b==0 ? "" : join(" · ",officer_name(b))),
        b==0 && g.b.freeze_next==0 ? "No enemy can be frozen next wave." : ice,b!=0,portrait(b))
}

draw_menu :: proc() {
    p:=g.selected
    switch g.s.panel {
    case 26: deployment_panel()
    case 7: company_panel(p,false)
    case 8: company_panel(p,true)
    case 28: inventory_panel()
    case 27: intervention_panel()
    case 30,31,32,33:
        h:=g.s.hero[p]
        why:=join(num(h.xp)," XP earned")
        price:=fork_cost(p)
        reason:=join(why," · +1 HP for ",gold(price),"\n",gold(g.s.cp-price)," left · Later in Party")
        panel(join(officer_name(p+1)," · Level ",num(h.level)),reason,p+1)
        fork_rows(p)
    }
    if menu_tab(g.s.panel) {panel_tabs()}
}
