package game

// A worn item is an opportunity, not three progressively higher ranks.
// In particular the third slot must not look like six promotions to a
// policy. A field decision may anticipate a target; a clash needs it here.
kit_ready :: proc(id:int,clash:bool)->bool {
    k:=accessory(id)
    if k==0 {return false}
    if id==1 {
        if k==2 {return hex_of(6)>=0 && (!clash || (live(6) && g.b.boots==0))}
        for q in 2..<5 {
            if (!clash || live(q)) && guard_link(q) {return true}
        }
        return false
    }
    if id==4 {
        if k==3 {return men(4)>0 && (!clash || g.b.censer==0)}
        if k==1 && class_of(4)==6 {return false}
        needed:=k==1 ? 2 : 1
        for q in 1..<5 {
            if hex_of(q)<0 || (clash && !live(q)) {continue}
            if g.c[q].hp>=full_hp(q) {continue}
            if distance(hex_of(4),hex_of(q))<=reach(4)+int(!clash) {needed-=1}
        }
        return needed<=0
    }
    if id==3 && k==3 {return !clash && !flying(id)}
    if id==2 && k==3 && (class_of(2)==5 || (clash && g.b.quiver!=0)) {return false}
    for q in 5..<9 {
        t:=hex_of(q)
        if t<0 || (clash && (!live(q) || !can_reach(id,q))) {continue}
        if id==3 {
            if k==1 && q==6 {return true}
            if k==2 && men(q)>0 {return true}
        } else if id==2 {
            if k==1 && (!clash || g.c[2].walked==0) {return true}
            if k==2 && g.land[t].kind==Reeds {return true}
            if k==3 {return true}
        }
    }
    return false
}

equipment_input :: proc(id:int,clash:bool)->f32 {
    if id<=4 {
        return norm(.2*f32(class_of(id)+int(kit_ready(id,clash)))-1)
    }
    // The opposition reads the armed companies in its own vicinity, not
    // the player's purse or the contents of an unequipped inventory.
    strength:=f32(-1)
    for q in 1..<5 {
        if hex_of(q)<0 || (clash && !live(q)) {continue}
        if distance(hex_of(id),hex_of(q))>reach(id)+1 {continue}
        strength+=.12*f32(int(class_of(q)>0)+int(accessory(q)!=0))
        if clash && g.b.f[q].ward>0 {strength+=.25}
    }
    return norm(strength)
}

// A monk without a committed lane can step into a dangerous frontal
// attack. The censer is spent only if the actual hit would kill the monk.
monk_screen :: proc(power:int)->int {
    if !live(4) || accessory(4)!=3 || g.b.censer!=0 || power<2 {return 0}
    if g.b.f[4].protected_by!=0 {return 0}
    best:=0
    score:=f32(.48)
    for j in 0..<4 {
        q:=soldier(4,j)
        f:=&g.b.f[q]
        if !live(q) || f.lane>=0 || f.acted!=0 {continue}
        a:=f.intent
        v:=a[1]-.55*a[0]+.3*a[3]+.1*a[2]+f32(power)/f32(max(1,g.b.f[4].hp))
        if v>score {best,score=q,v}
    }
    return best
}
