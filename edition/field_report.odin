package game

// Reading the ground after a clash needs the position before the march.
// Zero is an older save with no observation, not an unoccupied objective.
Ground_Start_Byte :: 174
Mill_Claim_Byte :: 176
Arch_Shove_Byte :: 177

begin_ground :: proc() {
    g.reserve[Mill_Claim_Byte]=0
    for t,i in g.goals {
        value:=control(t)
        if g.s.mission==1 {value=g.land[t].flag+1}
        g.reserve[Ground_Start_Byte+i]=u8(value+1)
    }
}

record_claim :: proc(t,id:int) {
    if g.s.mission==1 && id<=4 && g.land[t].flag<=0 {g.reserve[Mill_Claim_Byte]=u8(id)}
    g.land[t].flag=faction(id)
}

goal_shift :: proc(t:int)->bool {
    if g.s.mission==2 {return g.bell_loss>0}
    old:=int(g.reserve[Ground_Start_Byte+int(t!=g.goals[0])])
    if old==0 {return false}
    if g.s.mission==1 {return old-2!=g.land[t].flag}
    return old-1!=control(t)
}

mill_owner :: proc(t:int)->string {
    id:=control(t)
    if id>0 {return officer_name(id)}
    flag:=g.land[t].flag
    if flag==0 {return "open"}
    return flag>0 ? "ours" : "enemy"
}

// The objective and the melee are independent results.
report_goal :: proc()->string {
    t:=g.goals[0]
    id:=control(t)
    state:="Arch open"
    switch g.s.mission {
    case 0:
        if id>0 {state=join(officer_name(id)," holds the arch")}
    case 1:
        state=join("North: ",mill_owner(t)," · South: ",mill_owner(g.goals[1]))
    case 2:
        hp:=num(g.bell)
        if g.bell_loss>0 {hp=join(num(g.bell+g.bell_loss),"→",hp)}
        state=join("Bell ",hp," HP")
        if id>0 {state=join(officer_name(id)," at bell · ",hp," HP")}
    }
    if g.previous.chapter==g.s.chapter {
        if g.previous.reason==3 {return join(state," · No defenders")}
        if g.s.turn>=g.s.limit {return join(state," · Time up")}
        return state
    }
    left:=g.s.limit-g.s.turn
    return join(state," · ",num(left),left==1 ? " turn left" : " turns left")
}

report_change :: proc()->string {
    t:=g.goals[0]
    switch g.s.mission {
    case 0:
        id:=occupant(t)
        if id!=0 && g.c[id].pushed>0 {return join(officer_name(id)," pushed back")}
        old:=int(g.reserve[Ground_Start_Byte])-1
        if old>0 && old!=id {return join(officer_name(old)," lost the arch")}
        if id!=0 && goal_shift(t) {return "Arch claimed"}
    case 1:
        flags,old:=0,0
        for goal,i in g.goals {
            flags+=int(g.land[goal].flag>0)
            old+=int(g.reserve[Ground_Start_Byte+i]==3)
        }
        if g.reserve[Ground_Start_Byte]!=0 && old!=flags {return join("Our flags ",num(old),"→",num(flags))}
        if goal_shift(t) || goal_shift(g.goals[1]) {return "Flags changed hands"}
        return flags==1 ? "We hold 1 flag" : (flags==2 ? "Both flags ours" : "No flags held")
    case 2:
        if g.siege>0 && g.bell_loss>0 {return join(officer_name(g.siege)," hit the bell")}
        return "Bell took no damage"
    }
    return ""
}

field_xp :: proc()->string {
    if count_side(1)==0 {return "No officers left on the field"}
    bonus:=g.previous.chapter==g.s.chapter && g.previous.outcome>0
    return bonus ? "Officers on the field: +2 XP" : "Officers on the field: +1 XP"
}
