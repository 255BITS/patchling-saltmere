package game

unit_name :: proc(id:int)->string {
    if id<10 {return officer_name(id)}
    return join(officer_name(captain(id)),"'s troop")
}

maneuver :: proc(l:^Lane)->string {
    if l.kind==3 && l.heal==0 {return "Guard"}
    if l.source==1 && l.kind==2 {
        return l.job==4 && g.c[1].straight>=3 ? "Charge" : "Shield strike"
    }
    if l.source==5 && l.kind==0 && l.power<6 {return "Hawk bow"}
    if l.kind==1 && l.source==4 {return "Bell strike"}
    if l.kind==1 && l.source==8 {return "Toll of Life"}
    if l.kind==3 && l.source==4 && l.job==4 {return "Mend"}
    return skill_name(l.source)
}

loss_effect :: proc(id:int)->string {
    if id==1 && g.s.hero[1].dead==0 {return "Linn lost her guard."}
    if id==1 {return "No shield to catch allied hits."}
    if id==2 && class_of(2)==6 {return "No Gale Shot over ridges."}
    if id==2 {return "Her bow and archers are gone."}
    if id==3 && class_of(3)==0 {return "No Fireball to burn reeds."}
    if id==3 && (class_of(3)==2 || class_of(3)==5) {return "No ice crossing for the ranks."}
    if id==3 && class_of(3)==6 {return "No Hail to strike two foes."}
    if id==3 {return join("No ",skill_name(3)," against the enemy.")}
    if class_of(4)==4 {return "Mercy can no longer save an ally."}
    return "No healer for the company."
}

lost_role :: proc(id:int)->string {return join(officer_name(id)," fell. ",loss_effect(id))}

intention :: proc(l:^Lane)->string {
    b:=&g.b
    whom:=unit_name(l.target)
    verb:=" strikes "
    switch l.kind {
    case 0: verb=" aims at "
    case 1: verb=" casts at "
    case 3: verb=l.heal>0 ? " heals " : " guards "
    }
    move:=join(unit_name(l.source),verb,whom,".")
    if b.replaced!=0 && b.replaced!=l.source {
        id:=b.replaced
        reason:=" lost the lead. "
        if id==b.frozen {reason=" frozen this wave. "}
        if !live(id) && b.f[id].before<=0 {reason=" withdrew. "}
        if id<=4 && g.s.hero[id-1].dead!=0 && b.f[id].before<=0 {reason=" fell. "}
        return join(officer_name(id),reason,move)
    }
    if l.target!=l.intended {
        if l.target==1 {return join(skill_name(1)," · Bram can block ",num(l.block)," for ",unit_name(l.intended),".")}
        return join(whom," takes the hit for ",unit_name(l.intended),".")
    }
    if l.kind==3 {
        if l.heal>0 && l.shield>0 {return join(whom,": up to ",num(l.heal)," HP healed and ",num(l.shield)," guard.")}
        if l.heal>0 {return join("Restore up to ",num(l.heal)," HP to ",whom,".")}
        return join("Guard ",whom," against up to ",num(l.shield)," frontal damage.")
    }
    if l.source==5 && l.power>=6 {
        risk:=raw_damage(l)
        exposed:=max(0,risk-armor(l)-b.f[l.target].ward)
        if exposed>=max(6,b.f[l.target].hp) && l.target<=4 && b.f[l.target].protected_by==0 {
            return join(whom," risks ",num(exposed)," damage. A direct hit can kill.")
        }
        return join("Vey aims at ",whom," · ",num(risk)," damage before protection.")
    }
    if l.source==6 && l.target<=4 {
        if l.target==1 && accessory(1)==2 && b.boots==0 {
            return "Holt drives at Bram. Lead Boots can stop the shove."
        }
        if pressing_goal(hex_of(l.target)) {
            return join("Holt can shove ",whom," off the objective · Up to ",num(raw_damage(l))," damage.")
        }
        return join("Holt thrusts at ",whom," · Up to ",num(raw_damage(l))," damage and a shove.")
    }
    power:=num(raw_damage(l))
    if l.source==7 {return join("Kitt bypasses shields · ",whom," risks ",power," damage.")}
    if l.source==8 {return join("Ansel strikes ",whom," instead of healing · Up to ",power," damage.")}
    if l.flank {return join(move," The attack bypasses shields.")}
    return join(move," Up to ",power," damage.")
}

// This receipt belongs to the featured weapon. The fixed plate records
// the net HP and surviving ranks across every weapon in the exchange.
lane_result :: proc(l:^Lane)->string {
    id:=l.target
    whom:=unit_name(id)
    share:=int(g.reserve[Hit_Share_Byte+g.b.lead])-1
    if l.intended!=id {whom=join(whom," for ",unit_name(l.intended))}
    if l.miss {return join(whom," · This attack missed.")}
    if l.kind==3 {
        healed:=share
        if healed<0 {healed=min(l.amount,l.heal)}
        shield:=l.amount-healed
        if healed>0 && shield>0 {return join(whom,": ",num(healed)," HP healed, ",num(shield)," guard added")}
        if healed>0 {return join(whom,": ",num(healed)," HP healed")}
        if shield>0 {return join(whom,": ",num(shield)," guard added")}
        return join(whom," · No healing or guard needed")
    }
    blocked:=share<0 ? l.prevented : share
    ward:=int(g.reserve[Ward_Share_Byte+g.b.lead])
    f:=&g.b.f[id]
    if share<0 && f.hp<=0 {blocked=0}
    if id>=10 && l.amount>0 && f.hp<=0 && f.killer==l.source && f.down_at==g.s.frame-(g.b.age-l.impact) {
        return join(whom," · ",num(l.amount)," damage · 1 troop lost")
    }
    if id==1 && l.intended!=id && blocked>0 && ward==0 && !l.shove {
        receipt:=join("Bram blocked ",num(blocked)," for ",unit_name(l.intended))
        if l.amount>0 {receipt=join(receipt," · Took ",num(l.amount)," damage this hit")}
        return receipt
    }
    hit:=""
    if ward>0 {hit=join("Ward blocked ",num(ward))}
    if blocked>ward {
        if hit!="" {hit=join(hit,", ")}
        hit=join(hit,num(blocked-ward)," blocked")
    }
    if l.amount>0 {
        if hit!="" {hit=join(hit,", ")}
        hit=join(hit,num(l.amount)," damage")
    }
    if hit=="" {return join(whom,": no damage from this hit")}
    // The named weapon's receipt is not the total on the fixed rail.
    if f.damage!=l.amount || f.healing>0 {
        hit=join(hit," this hit")
    }
    if l.amount>0 && l.shove && id==1 && g.b.boots!=0 && f.item_at==g.s.frame-(g.b.age-l.impact) {
        hit=join(hit," · Boots stopped shove")
    } else if l.amount>0 && l.shove && id<10 && g.c[id].pushed>0 {
        hit=join(hit," · Pushed back")
    }
    return join(whom,": ",hit)
}

fight_words :: proc(title:string) {
    b:=&g.b
    if b.mourning!=0 {
        id:=b.mourning
        farewell(id,officer_name(id),lost_role(id),portrait(id))
        return
    }
    l:=lead_lane()
    if l==nil {caption("Clash","The companies regroup."); return}
    if b.shown<b.deaths {
        id:=b.fallen[b.shown]
        killer:=b.f[id].killer
        if killer>0 {
            f:=&b.f[id]
            result:=join(officer_name(id)," fell · ",num(f.before),"→0 HP")
            // The killer may be an answering officer or a follower. Match
            // the actual contact, not the featured weapon's intended target.
            for i in 0..<b.n {
                blow:=&b.lanes[i]
                if !blow.done || blow.miss || blow.source!=killer || blow.target!=id {continue}
                if blow.impact!=b.age-(g.s.frame-f.down_at) {continue}
                if killer<10 {result=join(maneuver(blow)," · ",result)}
                break
            }
            caption(join(unit_name(killer)," struck ",officer_name(id)),result,killer<10 ? portrait(killer) : portrait(id))
            return
        }
    }
    face:=portrait(l.source)
    if l.done {
        caption(title,lane_result(l),face)
    } else {
        caption(title,intention(l),face)
    }
}
