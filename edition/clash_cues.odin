package game

// These are the ranks at the beginning of this wave, not at deployment.
wave_men :: proc(id:int)->int {
    n:=0
    for j in 0..<4 {n+=int(g.b.f[soldier(id,j)].before>0)}
    return n
}

// Never headline an answering bow above the initiative leader's attack.
// Share the formatted move with the caption for this exposure only.
lead_title :: proc()->string {
    l:=lead_lane()
    if l==nil || g.b.mourning!=0 {return ""}
    return join(unit_name(l.source)," · ",maneuver(l))
}

// Read the commitments, not a predicted target from an officer's policy.
// A screen has already changed l.target. Settled weapons are not threats.
pending_strike :: proc(target:int,skip:int=-1)->int {
    pick,power:=-1,-1
    for i in 0..<g.b.n {
        l:=&g.b.lanes[i]
        if i==skip || l.done || l.kind==3 || l.target>4 {continue}
        if (target!=0 && l.target!=target) || !live(l.target) {continue}
        harm:=max(0,raw_damage(l)-armor(l)-g.b.f[l.target].ward)
        if harm<=0 {continue}
        score:=harm+8*int(l.source<10)+12*int(harm>=g.b.f[l.target].hp)
        if score>power {pick,power=i,score}
    }
    return pick
}

// One supporting fact, subordinate to the lead and the two net meters.
exchange_cue :: proc()->string {
    b:=&g.b
    main:=lead_lane()
    if main==nil {return ""}
    if main.done && b.announced>0 && b.announced!=b.next && !live(b.announced) &&
       live(b.next) && b.next!=b.freeze_next && wave_possible() {
        return join(officer_name(b.announced)," withdrew · ",officer_name(b.next)," takes over")
    }
    if !main.done && faction(main.source)>0 {
        i:=pending_strike(0,b.lead)
        if i>=0 {
            l:=&b.lanes[i]
            if l.source<10 && l.intended==l.target {
                return join("Also: ",unit_name(l.source)," → ",unit_name(l.target)," · Up to ",num(raw_damage(l))," damage")
            }
        }
    }
    if b.mercy!=0 && b.f[4].protecting==b.mercy {
        return join("Mercy · Maud saved ",officer_name(b.mercy)," at 1 HP")
    }
    if b.censer!=0 && b.f[4].item_at>0 && g.s.frame-b.f[4].item_at<=38 {
        return "Censer · Maud saved 1 troop at 1 HP"
    }
    if b.boots!=0 && b.f[1].item_at>0 && g.s.frame-b.f[1].item_at<=38 {
        return "Lead Boots · Bram stopped a shove"
    }
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if l.target!=1 || l.intended==1 || l.kind==3 || l.miss {continue}
        gap:=distance(front_tile(1),front_tile(l.intended))
        move:=skill_name(1)
        if accessory(1)==1 && gap==guard_range() {move=join("Gull Pin · ",num(gap)," hexes")}
        if accessory(1)==3 {move="Arm Brace"}
        if l.done && i!=b.lead {
            stopped:=int(g.reserve[Hit_Share_Byte+i])-1
            if stopped>0 {return join("Bram blocked ",num(stopped)," for ",unit_name(l.intended))}
        }
        return join(move," · Bram covers ",unit_name(l.intended))
    }
    if b.interceptor>=10 {return join(unit_name(b.interceptor)," covers ",officer_name(b.protected))}
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if l.item<=0 || l.miss || l.source<1 || l.source>4 {continue}
        return join(kit_name(l.source-1)," · ",officer_name(l.source)," → ",unit_name(l.target))
    }
    if main.done {
        best,priority:=-1,0
        for i in 0..<b.n {
            l:=&b.lanes[i]
            if !l.done || l.miss {continue}
            if i==b.lead || l.amount<=0 {continue}
            weight:=int(l.source<10)
            if l.target==main.source {weight=2}
            if l.target==main.target || l.target==main.intended {weight=6}
            if l.target>=10 {
                f:=&b.f[l.target]
                if f.hp>0 || f.killer!=l.source || f.down_at!=g.s.frame-(b.age-l.impact) {continue}
                weight=captain(l.target)==captain(main.source) || captain(l.target)==captain(main.target) ? 3 : 1
                if l.source<10 {weight+=2}
            }
            if l.kind==3 {
                if g.reserve[Hit_Share_Byte+i]<=1 {continue}
                if weight>0 {weight+=1}
            }
            if weight>priority {best,priority=i,weight}
        }
        if best>=0 {
            l:=&b.lanes[best]
            actor:=unit_name(l.source)
            if l.target>=10 {
                owner:=officer_name(captain(l.target))
                if l.source<10 {return join(actor," · ",maneuver(l)," cost ",owner," 1 troop")}
                return join(actor," → ",owner," · 1 troop lost")
            }
            if l.kind==3 {
                return join(actor," healed ",unit_name(l.target)," ",num(int(g.reserve[Hit_Share_Byte+best])-1)," HP")
            }
            return join("Also: ",actor," → ",unit_name(l.target)," · ",num(l.amount)," damage")
        }
    }
    return ""
}

