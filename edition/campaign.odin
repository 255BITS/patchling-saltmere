package game

earn_xp :: proc(id,amount:int) {
    if id<1 || id>4 || g.s.hero[id-1].dead!=0 {return}
    h:=&g.s.hero[id-1]
    h.xp+=amount
    h.level=1+min(5,h.xp/2)
}
// A shove breaks possession immediately; movement resumes on a real edge.

control :: proc(t:int)->int {
    id:=occupant(t)
    if id==0 || g.c[id].pushed>0 {return 0}
    return id
}

// The abbey can be struck from its outer steps as well as from the bell.
pressing_goal :: proc(t:int)->bool {
    return t==g.goals[0] || t==g.goals[1] ||
           (g.s.mission==2 && distance(t,g.goals[0])==1)
}

Withdrawal_HP :: 2

end_clash :: proc() {
    b:=&g.b
    allied,enemy:=0,0
    for id in 1..<9 {
        f:=&b.f[id]

        if !f.present {continue}
        u:=&g.c[id]
        loss:=f.initial-max(0,u.hp)+2*(f.rank_start-men(id))
        if u.hp<=0 {loss+=4}
        if id<=4 {allied+=loss} else {enemy+=loss}
        if u.hp<=0 {continue}
        // A badly hurt captain can break rather than risk the next meeting.
        risk:=f.intent[3]-f.intent[0]+.35*f32(2-men(id))
        if u.hp<=Withdrawal_HP && risk>.5 && !f.rally {
            u.withdrew=true

            u.tile=-1
            u.hp=0
        } else if f.rally {
            u.pushed,u.retreat=0,0
        }
    }
    b.loss_ally,b.loss_enemy=allied,enemy
    b.won=enemy>allied || (enemy==allied && count_side(1)>count_side(-1))
    if b.won {g.s.won+=1} else {g.s.lost+=1}
    for id in 1..<5 {
        if hex_of(id)>=0 {earn_xp(id,1)}

    }
    g.last_ally,g.last_foe=g.ally,g.foe
    if g.land[g.s.location].scar==0 {g.land[g.s.location].scar=1}
    g.requested=false
    g.invited=false
    g.notice=0
    g.reserve[Report_Turn_Byte]=u8(g.s.turn)
    g.leader,g.next=0,0
    change_phase(4)
    settle_turn()
}
// Enemy companies must occupy a firing position to damage the abbey bell.

siege_tick :: proc() {
    g.bell_loss,g.siege=0,0
    for id in 5..<9 {
        t:=hex_of(id)
        if t<0 || g.c[id].pushed>0 {continue}
        d:=distance(t,g.goals[0])
        u:=&g.c[id]
        damage:=0
        // Moving onto the steps costs the heavy blow. A surviving pike or
        // axe file can deliver it next turn if the defenders cannot dislodge it.
        if d==0 {
            damage=3+int(u.walked==0)
        } else if d==1 {
            damage=1+int((id==6 || id==7) && u.walked==0 && men(id)>0)
        } else if id==5 && d<=3 && (u.walked==0 || g.land[t].kind==Ridge) && clear_ray(t,g.goals[0]) {
            damage=1
        }
        if damage==0 {continue}

        if d>0 {
            for guard in 1..<5 {
                if hex_of(guard)<0 || g.c[guard].pushed>0 {continue}
                if distance(hex_of(guard),g.goals[0])>1 {continue}
                if distance(hex_of(guard),t)<=1 && men(guard)>0 {
                    damage=max(0,damage-1)
                    break
                }
            }
        }

        if damage>0 {
            g.siege=id
            g.bell_loss+=damage
        }
    }
    g.bell_loss=min(g.bell,g.bell_loss)
    g.bell-=g.bell_loss
    if g.bell_loss>0 {
        pan:=field_pan(g.goals[0])
        tone(1,196,g.bell>0 ? 196 : 73,.43,.045,0,pan)
    }
}
credit_hero :: proc(t:int)->int {
    best,score:=0,-1000
    for id in 1..<5 {

        if hex_of(id)<0 {continue}
        value:=men(id)-3*distance(t,hex_of(id))+g.c[id].credit
        if value>score {score,best=value,id}
    }
    return best
}
settle_turn :: proc() {
    t:=g.goals[0]
    holder:=control(t)
    deadline:=g.s.turn>=g.s.limit
    victory,done:=false,false

    reason:=g.s.mission
    switch g.s.mission {
    case 0:
        done=deadline
        victory=holder>0 && holder<=4
        g.land[t].flag=holder==0 ? 0 : faction(holder)
    case 1:
        for goal in g.goals {
            id:=control(goal)
            if id>0 {record_claim(goal,id)}
        }

        victory=g.land[t].flag==1 && g.land[g.goals[1]].flag==1
        done=deadline || victory
    case 2:
        siege_tick()
        victory=g.bell>0
        done=deadline || !victory
    }
    if count_side(1)==0 {
        victory,done=false,true
        reason=3
    }

    if !done {return}
    hero:=credit_hero(t)
    if g.s.mission==0 && victory {hero=holder}
    // Credit the surviving flag bearer, not simply the nearest officer
    // to the north mill. A claim can outlast its bearer.
    if g.s.mission==1 && victory {
        claimant:=int(g.reserve[Mill_Claim_Byte])
        if claimant>=1 && claimant<=4 && hex_of(claimant)>=0 {hero=claimant}
    }
    g.reserve[Arch_Shove_Byte]=0
    if reason==0 && holder==0 && occupant(t)!=0 {
        g.reserve[Arch_Shove_Byte]=u8(occupant(t))
    }
    enemy:=g.foe
    if hex_of(enemy)<0 {enemy=0}
    // An unopposed advance has a real initiative leader but no clash pairing.
    if reason==3 && enemy==0 {
        for i in 0..<g.orders {
            id:=g.order[i]
            if id>4 && hex_of(id)>=0 {enemy=id; break}
        }
    }
    // A distant opponent did not hold an empty arch. Keep the officer
    // who lost control in the record instead of crediting the last duel.
    if reason==0 && holder==0 {enemy=0}
    if holder>4 {enemy=holder}
    if g.s.mission==1 && !victory {
        for goal in g.goals {
            keeper:=control(goal)
            if keeper>4 {
                enemy=keeper
                break
            }
        }
    }
    if g.siege>0 {enemy=g.siege}
    if hero==0 && g.ally>0 {hero=g.ally}
    result:=Verdict{
        chapter=g.s.chapter,mission=g.s.mission,tile=t,hero=hero,
        enemy=enemy,reason=reason,outcome=victory ? 1 : -1,
    }

    if victory {
        result.paid=min(4,g.debt)
        result.gold=4-result.paid
        g.debt-=result.paid
        g.s.cp+=result.gold
        for id in 1..<5 {
            if hex_of(id)>=0 {earn_xp(id,1)}
        }
        g.land[t].flag=1
    }

    g.previous=result
}
after_report :: proc() {
    if g.previous.chapter!=g.s.chapter {
        start_turn()
        return
    }
    g.s.outcome=g.previous.outcome
    g.s.location=g.previous.tile
    g.leader,g.next=0,0
    change_phase(5)

    if g.s.outcome>0 {
        g.leader=g.previous.hero
    } else {
        g.leader=g.previous.enemy
    }
}
