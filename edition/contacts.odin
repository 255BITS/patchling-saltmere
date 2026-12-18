package game

// One transaction per physical tick. Wards and damage read the same living
// roster; neither death nor a heal can cancel the opposing committed shot.
Contact_Total :: struct {
    hp,damage,heal,shield,ward,used,absorbed,killer,strongest:int,
    recoil_x,recoil_y,impulse:f32,
}
// Per-lane receipts. Keep actual protection separate from excess damage
// discarded at zero HP, and actual healing separate from guard granted.
// A zero receipt denotes an impact from a save predating these readings.
Hit_Share_Byte :: 16
Ward_Share_Byte :: 80

// Keep the most recent named loss through the verdict and the next council.
// The deployment command starts the next chapter's record.
Last_Fall_Byte :: 173

on_surface :: proc(l:^Lane)->bool {
    return l.done && !l.miss && l.impact==g.b.age

}
armor :: proc(l:^Lane)->int {
    id:=captain(l.target)
    target:=&g.b.f[l.target]
    value:=l.block
    if l.kind==0 && !l.flank && in_cover(id) {value+=2}
    attacker:=captain(l.source)
    if l.kind==2 && id==6 && mounted(attacker) && g.c[attacker].walked>0 {value+=3}
    if l.target==1 && !l.flank && l.block==0 && target.exposed==0 {
        value+=1+int(target.intent[1]>.28)
    }
    if l.target==6 && !l.flank && target.exposed==0 && l.kind!=1 {value+=1}

    return value
}
raw_damage :: proc(l:^Lane)->int {
    power:=l.power
    source:=&g.b.f[l.source]
    target:=&g.b.f[l.target]
    if faction(l.source)<0 {
        strength:=scale_rule(0)/scale_rule(2)
        force:=f32(power)*(strength-1)+.38*source.intent[0]-.28*target.intent[1]
        if force>.58 {power+=1}
        if force<-.58 {power=max(1,power-1)}

    }
    return power
}
resolve_contacts :: proc() {
    b:=&g.b
    totals:[46]Contact_Total
    for id in 1..<len(b.f) {
        f:=&b.f[id]
        totals[id]=Contact_Total{hp=f.hp,shield=f.guard,ward=f.ward}
    }
    for i in 0..<b.n {

        l:=&b.lanes[i]
        if !on_surface(l) || l.kind!=3 {continue}
        v:=&totals[l.target]
        if v.hp<=0 {continue}
        capacity:=max(0,5-v.shield)
        credit:=min(capacity,l.shield)
        v.shield+=credit
        l.amount=credit
        v.heal+=l.heal
    }
    for i in 0..<b.n {

        l:=&b.lanes[i]
        if !on_surface(l) || l.kind==3 {continue}
        v:=&totals[l.target]
        if v.hp<=0 {continue}
        power:=raw_damage(l)
        harm:=max(0,power-armor(l))
        if !l.flank {
            stopped:=min(v.shield,harm)
            harm-=stopped
            v.shield-=stopped
        }

        glass:=min(v.ward,harm)
        v.ward-=glass
        v.absorbed+=glass
        harm-=glass
        l.prevented=power-harm
        g.reserve[Hit_Share_Byte+i]=u8(1+l.prevented)
        g.reserve[Ward_Share_Byte+i]=u8(glass)
        l.amount=harm
        v.damage+=harm
        if harm>v.strongest {
            v.strongest=harm
            v.killer=l.source
        }

        // Impulse and normal survive recovery, including a zero-damage catch.
        impulse:=l.hit.j
        v.impulse+=impulse
        v.recoil_x-=l.hit.nx*impulse*.54
        v.recoil_y-=l.hit.ny*impulse*.32
    }
    for id in 1..<len(b.f) {
        v:=&totals[id]
        if v.hp<=0 {continue}
        limit:=id<10 ? full_hp(id) : 2
        v.heal=min(v.heal,max(0,limit-v.hp+v.damage))

        if v.damage>=v.hp+v.heal {
            if id>=10 && captain(id)==4 && accessory(4)==3 && b.censer==0 {
                v.damage=max(0,v.hp+v.heal-1)
                b.censer=1
                b.f[4].item_at=g.s.frame
            } else if id<=4 && live(4) && class_of(4)==4 && b.mercy==0 &&
                      distance(hex_of(4),hex_of(id))<=3 {
                v.damage=max(0,v.hp+v.heal-1)
                b.mercy=id
                b.f[4].protecting=id
                g.c[4].rescues+=1

            }
        }
        v.damage=min(v.damage,v.hp+v.heal)
        f:=&b.f[id]
        f.hp=v.hp+v.heal-v.damage
        f.guard,f.ward=v.shield,v.ward
        f.healing+=v.heal
        f.damage+=v.damage
        b.absorbed+=v.absorbed
        if v.impulse>0 {
            f.impulse=v.impulse

            weight:=v.damage>0 ? f32(1.45) : f32(.32)
            if f.protecting!=0 {weight=min(weight,.84)}
            f.recoil_x=clamp(v.recoil_x*weight,-39,39)
            f.recoil_y=clamp(v.recoil_y*weight,-17,17)
            f.last_hit=g.s.frame
        }
        if id<10 {g.c[id].hp=f.hp}
    }
    // Allocate actual capped magnitudes to the contributing lanes in order.
    healing:[46]int
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if !on_surface(l) {continue}

        v:=&totals[l.target]
        if l.kind==3 {
            restored:=min(l.heal,max(0,v.heal-healing[l.target]))
            healing[l.target]+=restored
            g.reserve[Hit_Share_Byte+i]=u8(1+restored)
            l.amount+=restored
            if restored>0 && l.source==4 {
                if l.job==2 {g.c[l.target].boost=1}
                if l.job==5 {b.f[l.target].rally=true}
            }
        } else {
            applied:=min(l.amount,max(0,v.damage-v.used))

            l.prevented+=l.amount-applied
            l.amount=applied
            v.used+=applied
            b.f[l.target].blocked+=l.prevented
            if applied>0 {apply_strike(l)}
        }
        if l.item>0 {b.f[captain(l.source)].item_at=g.s.frame}
        contact(l.source,l.target,l.kind,l.amount)
    }
    for id in 1..<len(b.f) {
        if totals[id].hp>0 && b.f[id].hp<=0 {remove_body(id,&totals[id])}

    }
}
apply_strike :: proc(l:^Lane) {
    b:=&g.b
    id:=captain(l.target)
    t:=g.c[id].tile
    if t<0 {return}
    if l.burn && g.land[t].kind==Reeds {
        set_ground(t,Road)
        g.land[t].scar=2

    }
    // An afterburn is a real swept lane, but not a fresh cast. Otherwise
    // the residual hit renews its own two-wave duration indefinitely.
    if l.source==3 && l.job==1 && l.burn {b.f[id].fire=2}
    if l.strip {b.f[id].exposed=3}
    if l.slow {g.c[id].slow=1}
    // Four actual wounds in one volley break an enemy's objective position.
    if l.target==id && id>4 && pressing_goal(t) && b.f[id].damage>=4 && g.c[id].pushed==0 {
        l.shove=true
    }
    if l.shove && l.target<10 {
        // A screened, glancing pike hit hurts without breaking the parapet.
        if l.source==6 && g.s.mission!=1 && t==g.goals[0] && l.prevented>=2 && l.amount==1 {return}
        if id==1 && accessory(1)==2 && b.boots==0 {
            b.boots=1
            b.f[1].item_at=g.s.frame
        } else if !b.f[id].rally {
            g.c[id].pushed=1
            g.c[id].retreat=1

            if g.land[t].flag==faction(id) {g.land[t].flag=0}
        }
    }
}
remove_body :: proc(id:int,v:^Contact_Total) {
    b:=&g.b
    f:=&b.f[id]
    f.down_at=g.s.frame
    f.killer=v.killer
    f.pose=5
    if id>=10 {
        owner:=captain(id)

        g.c[owner].troops[(id-10)%4]=false
        if owner<=4 {g.s.casualties+=1}
        return
    }
    u:=&g.c[id]
    if v.killer>0 {
        killer:=captain(v.killer)
        g.c[killer].kills+=1
        g.c[killer].credit+=1
    }
    u.tile=-1
    u.withdrew=true

    if id<=4 {
        // Heart Shot must be lethal on its own through simultaneous healing.
        // Other committed hits can still turn a survivable shot into a rout.
        needed:=v.hp+v.heal
        heart:=v.killer==5 && v.strongest>=max(6,needed) && f.protected_by==0
        // Staying in the field badly hurt risks a fatal finishing blow once
        // the last file falls. Losing fresh ranks alone does not condemn a hero.
        exposed:=f.initial<=Withdrawal_HP && men(id)==0 && !f.rally
        finisher:=exposed && v.killer>4 && v.killer<10 && v.strongest>=needed+2
        if heart || finisher {
            g.s.hero[id-1].dead=1
            g.reserve[Last_Fall_Byte]=u8(id)
            g.selected=id-1
            u.withdrew=false
            b.fallen[b.deaths]=id
            b.deaths+=1

        }
    }
    if b.next==id {
        b.next=choose_lead(-faction(g.s.source),id)
        if b.next==0 {b.next=choose_lead(0,id)}
        g.next=b.next
        if b.wave<3 {b.queue[b.wave+1]=b.next}
    }
}
