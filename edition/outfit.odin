package game

// The alternative to buying gear is saving for this officer's next fork.
class_budget :: proc(p:int)->string {
    h:=g.s.hero[p]
    if h.dead!=0 {return "Revive in Party to equip."}
    if g.c[p+1].withdrew {return "Returns next muster."}
    if g.s.phase==4 && hex_of(p+1)<0 {return "Rejoins at the next muster."}
    if h.star!=0 {return "One accessory · Free swaps"}
    price:=fork_price(p)
    goal:=h.line==0 ? "Class" : "Specialty"
    if eligible_fork(p) {return join(goal," ready · ",gold(price)," in Party")}
    level:=h.line==0 ? 2 : 3
    if g.s.cp<price {return join(goal,": ",gold(price-g.s.cp)," short")}
    return join("Save ",gold(price)," for Lv ",num(level)," ",h.line==0 ? "class" : "specialty")
}

// Quote a delay only when this particular payment crosses the threshold.
class_trade :: proc(p,price:int)->string {
    h:=g.s.hero[p]
    if h.dead!=0 || h.star!=0 || price>g.s.cp {return ""}
    need:=fork_price(p)
    left:=g.s.cp-price
    if g.s.cp<need || left>=need {return ""}
    return join(h.line==0 ? " · Class: " : " · Specialty: ",gold(need-left)," short")
}

kit_effect :: proc(p,k:int)->string {
    detail:=item_text(p,k,1)
    if p==0 {
        if k==1 {
            base:=guard_range()-int(gear(p,0)==1)
            return join("Bram can take hits for allies ",num(base),"→",num(base+1)," hexes away.")
        }
        if k==2 && hex_of(6)<0 {return "Stops Bram's first shove. Holt is absent."}
        if k==3 {return "Bram blocks 4→6 for allies, not himself."}
    }
    if p==1 {
        if k==1 {
            base:=reach_from(2,g.c[2].tile,0)-int(gear(p,0)==1)
            return join("Linn shoots ",num(base),"→",num(base+1)," hexes if still.")
        }
        if k==3 && class_of(2)==5 {return "Piercing Shot already fires the extra arrow."}
    }
    if p==2 {
        if k==1 && hex_of(6)<0 {return "Odo gains 2 damage vs Holt. Holt is absent."}
        if k==3 && flying(3) {return "Odo already flies over reeds for 1 step."}
    }
    if p==3 && k==1 && class_of(4)==6 {return "Echo already heals a second ally."}
    if p==3 && k==3 && men(4)==0 {return "Saves 1 troop per clash. Hire a troop in Party."}
    return detail
}

shop_rows :: proc(p:int) {
    id:=p+1
    worn:=gear(p,0)
    alive:=g.s.hero[p].dead==0
    for k in 1..<4 {
        title:=item_text(p,k,0)
        detail:=kit_effect(p,k)
        code:=k==3 ? 38 : 17+k
        enabled:=alive && worn!=k
        if gear(p,k)!=0 {
            title=join(title,worn==k ? " · Equipped" : (alive ? " · Equip free" : " · Stored"))
        } else {
            price:=shop_price(p,k)
            title=join(title," · ",gold(price))
            enabled=enabled && price<=g.s.cp
            if alive {detail=join(detail,shortfall(price),class_trade(p,price))}
        }
        if !alive {detail=join("Revive first · ",detail)}
        card(code,title,detail,enabled)
    }
    store:=join(weapon(id)," only · No refund")
    if worn!=0 {store=join("Store ",kit_name(p)," free · No refund")}
    card(39,"Remove accessory",store,alive && worn!=0)
}
