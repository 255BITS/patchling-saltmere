package game

scale_rule :: proc(i:int)->f32 {
    v:=balance(i)
    if v<=0 {return 1}
    return clamp(v,.78,1.22)
}
norm :: proc(x:f32)->f32 {return clamp(x,-1,1)}
reach :: proc(id:int)->int {
    if id<1 || id>8 {return 1}
    return reach_from(id,g.c[id].tile,g.c[id].walked)
}
reach_from :: proc(id,t,steps:int)->int {

    job:=class_of(id)
    switch id {
    case 1: return (job==4 || job==6) ? 2 : 1
    case 2:
        r:=3+int(job==6 || (job==2 && steps==0))
        return r+int(accessory(id)==1 && steps==0)
    case 3: return job==5 ? 2 : 3
    case 4: return job==4 ? 3 : 2
    case 5: return 3+int(t>=0 && g.land[t].kind==Ridge)

    case 6: return 2
    case 7: return 1+int(steps>=2)
    case 8: return 2
    }
    return 1
}
guard_range :: proc()->int {
    k:=class_of(1)
    return 1+int(k==1 || k==4 || k==6)+2*int(k==3)+int(accessory(1)==1)
}

can_reach :: proc(id,target:int)->bool {
    return can_reach_tile(id,hex_of(target))
}
can_reach_tile :: proc(id,b:int)->bool {
    a:=hex_of(id)
    if a<0 || b<0 {return false}
    d:=distance(a,b)
    if d>reach(id) {return false}
    if d<=1 || flying(id) || (id==2 && class_of(id)==6) {return true}
    return clear_ray(a,b)
}
nearest_enemy :: proc(id:int)->int {
    best:=0

    value:=f32(-1000)
    u:=&g.c[id]
    for q in 1..<9 {
        if hex_of(q)<0 || faction(id)==faction(q) {continue}
        d:=distance(u.tile,g.c[q].tile)
        vulnerable:=1-f32(g.c[q].hp)/f32(full_hp(q))
        v:=-f32(d)+vulnerable*(1.4+u.plan[0])+u.plan[2]*f32(g.c[q].tile/40-u.tile/40)
        if id==5 && q==2 {v+=1.6}
        if id==7 && q==4 {v+=1.5}
        if v>value {best,value=q,v}

    }
    return best
}
march_intent :: proc(id:int)->f32 {
    u:=&g.c[id]
    near,protection:=12,0
    for q in 1..<9 {
        if q==id || hex_of(q)<0 {continue}
        d:=distance(u.tile,g.c[q].tile)
        if faction(id)!=faction(q) {near=min(near,d)} else if d<=2 {protection+=1}

    }
    clock:=f32(g.s.turn)/f32(g.s.limit)
    pressure:=scale_rule(0)
    readiness:=f32(u.hp)/f32(full_hp(id))
    gap:=distance(u.tile,g.goals[0])
    if g.s.mission==1 {
        gap=min(gap,distance(u.tile,g.goals[1]))
        flags:=g.land[g.goals[0]].flag+g.land[g.goals[1]].flag
        clock-=.07*f32(faction(id)*flags)
    }
    features:=[6]f32{
        norm(2*readiness-1),norm(1-f32(near)*.32+(pressure-1)*2),
        norm(f32(protection+men(id))*.3-1),equipment_input(id,false),
        norm(2*clock-1),norm(f32(gap)*.28-1+f32(g.bell_loss)*.1),
    }
    key:=g.seed+g.s.chapter*8191+g.s.turn*1013+id*733

    u.plan=policy(0,faction(id),key,features,specialty(id),false)
    u.foe=nearest_enemy(id)
    u.objective=g.goals[0]
    if g.s.mission==1 {
        a,b:=g.goals[0],g.goals[1]
        bias:=u.plan[2]*2.5+f32(int(id==4 || id==8 || id==3))*.8
        if g.s.setup==2 && id<=4 && g.land[a].flag<=0 && g.land[b].flag<=0 {
            wing:=id==2 || id==3 ? f32(-1) : f32(1)
            bias+=wing*(1.25+.55*u.plan[0])
        }
        if g.land[a].flag==faction(id) {bias+=2}
        if g.land[b].flag==faction(id) {bias-=2}
        if f32(distance(u.tile,b)-distance(u.tile,a))<bias {u.objective=b}
    }

    priority:=u.plan[0]*1.8+u.plan[2]*.9-u.plan[3]+readiness
    if id>4 {priority+=3*(pressure-1)}
    if id==1 && g.s.setup==1 {priority+=.85}
    if id==2 && g.s.setup==0 {priority+=.7}
    if id==6 && g.road==1 {priority+=.65}
    if id==1 && accessory(1)==2 && hex_of(6)>=0 {
        priority+=.55+.45*u.plan[1]
    }
    // A nearby vanguard can contest a crossing before a distant column.
    // At the mills, a lost flag calls the scattered companies back instead.
    if g.s.mission!=1 {
        priority-=.6*f32(min(4,distance(u.tile,u.objective)))
        if id==1 {priority+=.9+.5*u.plan[1]+.45*f32(int(g.road==0))}
    } else if id<=4 && g.land[u.objective].flag<0 {
        priority+=.5+.4*u.plan[0]
    }
    if u.pushed>0 {priority+=2}
    return priority
}
// Up to four movement points: Dijkstra over a bounded hex disk.
Route_Search :: struct {
    tile,prev,cost,hops:[64]int,

    n:int,
}
route_value :: proc(id,t,cost,steps:int)->f32 {
    u:=&g.c[id]
    a:=u.plan
    d:=distance(t,u.objective)
    enemy:=hex_of(u.foe)
    range_to:=distance(t,enemy)
    if enemy<0 {range_to=0}
    pressure:=scale_rule(0)

    urgency:=f32(g.s.turn)/f32(g.s.limit)
    goal_weight:=1.08+urgency*1.8+a[0]*.64
    if id>4 {goal_weight*=pressure}
    if id==1 || id==6 || id==7 {goal_weight+=.8}
    if id==2 || id==5 || id==8 {goal_weight*=.6}
    v:=-f32(d)*goal_weight-f32(cost)*(.16+.11*a[3])
    if d==0 {v+=1.3+urgency*2}
    if d==0 && id==2 && g.s.mission!=1 && distance(t,hex_of(1))<=2 {
        v-=3+a[3]
    }
    in_range:=false
    if enemy>=0 {
        span:=reach_from(id,t,steps)
        desired:=f32(span)-.6-.8*a[0]+.65*a[3]
        if id==1 || id==6 || id==7 {desired=1}

        v-=abs(f32(range_to)-desired)*(.92+.55*a[0])
        in_range=range_to<=span && (flying(id) || (id==2 && class_of(2)==6) || clear_ray(t,enemy))
        if in_range {
            v+=1+a[0]
            if id==2 && steps==0 && (class_of(2)==2 || accessory(2)==1) {v+=1.8+a[1]}
        }
        if range_to==1 && (id==2 || id==5 || id==8) {v-=1.4+a[3]}
        if u.retreat>0 {v+=f32(range_to)*2.4}
    }
    cover:=g.land[t].kind==Reeds || g.land[t].kind==Grove
    if cover {v+=.8+a[1]+.8*a[3]}
    if id==5 && g.land[t].kind==Ridge {v+=2.5}
    if id==6 && d==0 && men(6)>0 {v+=.35+.35*a[1]}
    if id==7 {v+=f32(abs(t/40-u.objective/40))*(.4+a[2]*.45)}
    v+=f32(t/40-u.tile/40)*a[2]*1.6

    if id==1 && hex_of(2)>=0 {
        if guard_from(t,hex_of(2)) {
            v+=.6+1.8*a[1]+f32(int(g.s.setup==1))*1.6
            if accessory(1)==1 && pressing_goal(t) {v+=1.15+.65*a[0]}
        }
        if g.s.setup==2 && g.s.mission==0 {v+=f32(t/40-u.tile/40)*.8}
    }
    if id==3 && accessory(3)==3 && !flying(3) && g.land[t].kind==Reeds {
        // A faster reed crossing permits a covered firing stop. It need
        // not put the mage in front of the very company he is supporting.
        if in_range {
            v+=.75+.55*a[1]+.4*a[3]
            if guard_from(hex_of(1),t) {v+=.55+.4*a[1]}
        }
    }
    if id==4 || id==8 {
        for q in 1..<9 {
            if q==id || faction(q)!=faction(id) || hex_of(q)<0 {continue}
            if distance(t,hex_of(q))>reach(id) {continue}
            v+=.7+a[1]*.6
            if g.c[q].hp<full_hp(q) {v+=.38+.38*a[1]}
        }

    }
    if g.s.setup==2 && id<=4 {
        wing:=id==2 || id==3 ? -1 : 1
        gain:=wing*(t/40-u.tile/40)
        // Take a wing, not an endless detour beyond the defended bank.
        if g.s.mission!=0 {gain-=max(0,wing*(t/40-u.objective/40)-1)}
        v+=f32(gain)*.85
    }
    if u.pushed>0 && t==u.tile {v-=9}
    return v
}
// Preserve the origin independently of the occupied hex and the remaining
// route. Zero means an older save without a recorded departure.
Turn_Base_Byte :: 144
march_origin :: proc(id:int)->int {
    j:=Turn_Base_Byte+2*(id-1)
    return int(g.reserve[j])+256*int(g.reserve[j+1]&127)-1
}
march_retreat :: proc(id:int)->bool {
    return (g.reserve[Turn_Base_Byte+2*(id-1)+1]&128)!=0
}

plan_route :: proc(id:int,reserved:^[1120]u8) {
    u:=&g.c[id]
    slot:=Turn_Base_Byte+2*(id-1)
    origin:=u.tile+1
    g.reserve[slot],g.reserve[slot+1]=u8(origin%256),u8(origin/256)
    if u.retreat>0 {g.reserve[slot+1]|=128}

    budget:=clamp(3+u.boost-u.slow-int(id==1 && class_of(id)==6),1,4)
    if u.hold>0 {budget=1}
    u.boost,u.slow,u.hold=0,0,0
    search:=Route_Search{n=1}
    search.tile[0]=u.tile
    search.prev[0]=-1
    // Every positive-cost edge changes either grid coordinate by at most
    // one. Four points fit a 9x9 index; slot zero is the excluded origin.
    lookup:[81]u8
    origin_x,origin_y:=u.tile%40,u.tile/40
    best:=0
    score:=route_value(id,u.tile,0,0)
    planted:=id==2 && (in_cover(2) || ((accessory(2)==1 || class_of(2)==2) &&
                u.foe!=0 && can_reach(2,u.foe)))
    if g.s.turn==1 && !planted {score-=12}
    for spent in 0..<budget {

        for j in 0..<search.n {
            if search.cost[j]!=spent {continue}
            for dir in 0..<6 {
                t:=neighbor(search.tile[j],dir)
                if t<0 || reserved[t]!=0 || t==u.tile {continue}
                bucket:=(t/40-origin_y+4)*9+(t%40-origin_x+4)
                // Entry cost depends on the company and destination, not
                // the incoming edge. Spent is nondecreasing, so a previously
                // admitted tile cannot receive a cheaper or earlier parent.
                if lookup[bucket]!=0 {continue}
                step:=walk_cost(id,t)
                if step<=0 || spent+step>budget {
                    lookup[bucket]=255
                    continue
                }
                if search.n==len(search.tile) {continue}
                at:=search.n
                lookup[bucket]=u8(at)
                search.n+=1
                search.tile[at],search.cost[at],search.prev[at]=t,spent+step,j
                search.hops[at]=search.hops[j]+1
                value:=route_value(id,t,spent+step,search.hops[at])
                if id==1 && class_of(1)==4 && search.hops[at]>=3 && u.foe!=0 {
                    back:=search.prev[j]
                    prior:=search.prev[back]
                    if neighbor(search.tile[prior],dir)==search.tile[back] &&
                       neighbor(search.tile[back],dir)==search.tile[j] &&
                       distance(t,hex_of(u.foe))<=2 {value+=2.2+1.6*u.plan[0]}
                }
                if value>score {best,score=at,value}
            }

        }
    }
    u.length,u.step=0,0
    for best>0 {
        u.route[u.length]=search.tile[best]
        reserved[search.tile[best]]=u8(id)
        u.length+=1
        best=search.prev[best]
    }
    for i in 0..<u.length/2 {

        j:=u.length-1-i
        u.route[i],u.route[j]=u.route[j],u.route[i]
    }
    u.retreat,u.pushed=0,0
    u.walked,u.straight,u.direction=0,0,-1
    u.depart,u.arrive=0,0
}
start_turn :: proc() {
    begin_ground()
    change_phase(1)
    g.s.turn+=1

    g.orders,g.now=0,0
    priorities:[10]f32
    reserved:[1120]u8
    for id in 1..<9 {
        if hex_of(id)<0 {continue}
        reserved[g.c[id].tile]=u8(id)
        priority:=march_intent(id)
        at:=g.orders
        for at>0 && priorities[at-1]<priority {
            g.order[at]=g.order[at-1]

            priorities[at]=priorities[at-1]
            at-=1
        }
        g.order[at],priorities[at]=id,priority
        g.orders+=1
    }
    for i in 0..<g.orders {
        id:=g.order[i]
        plan_route(id,&reserved)
        g.c[id].start=10+i*13
        // Starts are 13 ticks apart; even the slowest first edge takes only
        // eight ticks longer than the fastest. A following file can fill the gap.
        if g.c[id].length>0 {reserved[g.c[id].tile]=0}

    }
    g.leader,g.next=0,0
    if g.orders>0 {g.leader=g.order[0]}
    if g.orders>1 {g.next=g.order[1]}
    g.s.location=g.goals[0]
    score_turn()
}
march_tick :: proc() {
    active:=false
    for i in 0..<g.orders {
        id:=g.order[i]

        u:=&g.c[id]
        if g.age<u.start {active=true; continue}
        if g.age==u.start {
            g.now=i
            g.leader,g.next=id,0
            if i+1<g.orders {g.next=g.order[i+1]}
        }
        if u.step>=u.length {continue}
        active=true
        if u.arrive>0 && g.age>=u.arrive {

            t:=u.route[u.step]
            for dir in 0..<6 {
                if neighbor(u.tile,dir)!=t {continue}
                u.straight=dir==u.direction ? u.straight+1 : 1
                u.direction=dir
            }
            u.tile=t
            u.walked+=1
            u.step+=1
            u.arrive=0

            if g.land[t].kind==Shoal && id==3 && (class_of(id)==2 || class_of(id)==5) {
                set_ground(t,Bridge)
                g.land[t].scar=3
            }
            if t==g.goals[0] || t==g.goals[1] {record_claim(t,id)}
            score_step(id,t)
        }
        if u.arrive==0 && u.step<u.length {
            u.depart=g.age
            u.arrive=g.age+19+4*walk_cost(id,u.route[u.step])
        }

    }
    if active || g.age<104 {return}
    if find_clash() {
        change_phase(2)
        // Announce the actual first lead, not the other half of the contact.
        stage_front(g.s.clash+1)
        g.reserve[Approach_Byte]=1
        g.leader,g.next=0,g.b.queue[0]
        g.s.location=g.c[g.foe].tile
        g.requested=false
    } else {
        settle_turn()

        after_report()
    }
}
find_clash :: proc()->bool {
    best:=f32(-1000)
    g.ally,g.foe=0,0
    for a in 1..<5 {
        if hex_of(a)<0 {continue}
        for e in 5..<9 {
            if hex_of(e)<0 || (!can_reach(a,e) && !can_reach(e,a)) {continue}

            d:=distance(hex_of(a),hex_of(e))
            v:=g.c[a].plan[0]+g.c[e].plan[0]*scale_rule(0)-f32(d)*.42
            v+=f32(int(g.c[a].foe==e)+int(g.c[e].foe==a))*.85
            if a==g.last_ally && e==g.last_foe {v-=2.2}
            if a==2 && e==5 && g.s.turn==1 {v+=2.2}
            if pressing_goal(hex_of(e)) {v+=1.25}
            if v>best {best,g.ally,g.foe=v,a,e}
        }
    }
    return g.ally!=0
}
