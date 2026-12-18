package game

// Geometry, cover and readiness are shared by a captain and its files.
// Only the action count varies within the company at this decision point.
company_features :: proc(owner:int)->[6]f32 {
    near,threat,protection:=8,0,0
    for q in 1..<9 {
        if !live(q) || q==owner {continue}
        d:=distance(hex_of(owner),hex_of(q))
        if faction(q)==faction(owner) {
            if d<=2 {protection+=1}
        } else {
            near=min(near,d)
            if can_reach(q,owner) {threat+=1}
        }
    }
    hp:=f32(g.b.f[owner].hp)/f32(full_hp(owner))
    pressure:=scale_rule(0)
    resilience:=scale_rule(2)
    cover:=int(in_cover(owner))+protection+int(g.b.f[owner].ward>0)
    urgency:=2*f32(g.s.turn)/f32(g.s.limit)-1+.1*f32(g.bell_loss)
    if g.s.mission==1 {
        flags:=g.land[g.goals[0]].flag+g.land[g.goals[1]].flag
        urgency-=.14*f32(faction(owner)*flags)
    }
    if g.s.mission==2 {urgency+=.025*f32(10-g.bell)}
    return [6]f32{
        norm(2*hp-1+(resilience-1)*f32(faction(owner))),
        norm(f32(threat)*.55-f32(near)*.22+(pressure-1)*2),
        norm(f32(cover)*.5-1),f32(men(owner))*.5-1,
        equipment_input(owner,true),norm(urgency),
    }
}

read_intents :: proc(number:int) {
    b:=&g.b
    shared:[10][6]f32
    for id in 1..<len(b.f) {
        if !live(id) {continue}
        owner:=captain(id)
        if !live(owner) {continue}
        f:=&b.f[id]
        if id==owner {shared[owner]=company_features(owner)}
        features:=shared[owner]
        features[3]=norm(features[3]-.12*f32(f.acted))

        key:=g.seed+g.s.chapter*7919+g.s.turn*6553+number*313+id*137+b.wave*1009
        f.intent=policy(1,faction(id),key,features,specialty(id),id>=10)
    }
}
add_lane :: proc(source,target,kind,power,signature:int)->int {
    b:=&g.b
    if b.n>=len(b.lanes) || !live(source) || !live(target) {return -1}
    i:=b.n
    b.n+=1
    l:=&b.lanes[i]
    // A new commitment has no receipt. In particular, a miss or a late
    // arrival at an empty place must not inherit last wave's Ward.
    g.reserve[Hit_Share_Byte+i]=0
    g.reserve[Ward_Share_Byte+i]=0
    l^=Lane{source=source,target=target,intended=target,kind=kind,power=power,

        signature=signature,job=class_of(source),impact=-1,
        key=g.seed+g.s.clash*3301+b.wave*439+source*103+i*53}
    if b.f[source].lane<0 {b.f[source].lane=i}
    return i
}
first_rank :: proc(id,skip:int,avoid_source:int=0)->int {
    best:=0
    rating:=f32(-100)
    for j in 0..<4 {
        q:=soldier(id,j)
        if !live(q) || q==skip {continue}

        // A second arrow or an additional fire lane needs a different
        // file. Remember every commitment, not only the preceding one.
        if avoid_source!=0 {
            taken:=false
            for i in 0..<g.b.n {
                l:=&g.b.lanes[i]
                if l.source==avoid_source && l.target==q && l.kind!=3 {
                    taken=true
                    break
                }
            }
            if taken {continue}
        }
        a:=g.b.f[q].intent
        v:=a[1]-.65*a[3]+.35*a[2]
        if v>rating {best,rating=q,v}
    }
    return best
}
pick_enemy :: proc(source,skip:int)->int {
    owner:=captain(source)
    a:=g.b.f[source].intent
    best:=0
    value:=f32(-1000)

    for id in 1..<9 {
        if !live(id) || faction(id)==faction(source) || id==skip {continue}
        if !can_reach(owner,id) {continue}
        d:=distance(hex_of(owner),hex_of(id))
        f:=&g.b.f[id]
        wound:=1-f32(f.hp)/f32(full_hp(id))
        v:=wound*(1.7+1.6*a[0])-f32(d)*(.42+.45*a[3])
        v+=a[2]*f32(f.rank-g.b.f[owner].rank)*1.5
        v-=f32(f.ward)*(.3+.25*a[1])
        v+=f32(int(g.c[owner].foe==id))*.9
        if owner==5 && id==2 {v+=1.8}

        if owner<=4 && pressing_goal(hex_of(id)) {v+=1.45+.6*a[0]}
        if owner<=4 && id==6 && g.s.mission==0 && distance(hex_of(id),g.goals[0])<=2 {v+=.35+.6*a[1]}
        if owner==6 && hex_of(id)==g.goals[0] {v+=2.5}
        if owner==6 && mounted(id) {v+=.85+.65*a[0]}
        if owner==7 && (id==4 || id==2) {v+=1.6}
        if owner==7 && guard_link(id) {v+=.8+.7*a[2]}
        if owner==8 && pressing_goal(hex_of(id)) {v+=.7+.65*a[0]}
        if owner==2 && (id==5 || id==8) {v+=.85}
        if owner==2 && accessory(2)==2 && g.land[hex_of(id)].kind==Reeds {
            v+=1.25+.6*a[0]
        }
        if owner==3 && id==6 && accessory(3)==1 {v+=1.4}
        if owner==3 && accessory(3)==2 && men(id)>0 {
            v+=.35+.16*f32(men(id))+.3*a[2]
        }
        if owner==2 && class_of(2)==3 && id==8 {v+=3}
        if v>value {best,value=id,v}
    }
    return best
}
patient :: proc(source,skip:int,wounded:bool)->int {
    owner:=captain(source)

    best:=0
    value:=f32(-1000)
    a:=g.b.f[source].intent
    for id in 1..<9 {
        if !live(id) || id==skip || faction(id)!=faction(owner) {continue}
        d:=distance(hex_of(owner),hex_of(id))
        if d>reach(owner) {continue}
        lost:=full_hp(id)-g.b.f[id].hp
        if wounded && lost<=0 {continue}
        v:=f32(lost)*(1+.5*a[1])-f32(d)*(.3+.3*a[3])
        v+=a[2]*f32(g.b.f[id].rank)+f32(int(id==owner))*a[0]

        if v>value {best,value=id,v}
    }
    return best
}
support_lane :: proc(id,target,hp,shield:int)->int {
    sig:=id<=4 ? 1 : 2
    if id>=10 {sig=faction(id)>0 ? 3 : 4}
    ix:=add_lane(id,target,3,hp+shield,sig)
    if ix>=0 {
        g.b.lanes[ix].heal=hp
        g.b.lanes[ix].shield=shield

    }
    return ix
}
heal_officer :: proc(id:int)->bool {
    job:=class_of(id)
    kit:=accessory(id)
    a:=g.b.f[id].intent
    target:=patient(id,0,true)
    if target==0 {return false}
    lost:=full_hp(target)-g.b.f[target].hp
    if lost<=1 && a[0]-a[1]>.65 && !(id==4 && kit==1 && patient(id,target,true)!=0) {return false}
    if id==8 && target!=8 && lost<3 && a[0]+.45*a[2]-a[1]>.8 {
        if pick_enemy(8,0)!=0 {return false}
    }

    hp:=3+int(job==3 || job==5 || job==6)+2*int(kit==2)
    shield:=2*int(job==1)+4*int(job==3)
    ix:=support_lane(id,target,hp,shield)
    if ix>=0 && kit==2 {g.b.lanes[ix].item=2}
    if kit==1 || job==6 {
        second:=patient(id,target,true)
        if second!=0 {
            other:=support_lane(id,second,hp,shield)
            if other>=0 && kit==1 {g.b.lanes[other].item=1}
        }
    }

    return true
}
commit_officer :: proc(id:int) {
    f:=&g.b.f[id]
    a:=f.intent
    job,kit:=class_of(id),accessory(id)
    target:=pick_enemy(id,0)
    f.acted+=1
    if (id==4 || id==8) && heal_officer(id) {return}
    if target==0 || ((id==4 || id==8) && a[1]-a[0]>.35) {
        friend:=patient(id,0,false)

        if friend==0 {friend=id}
        support_lane(id,friend,0,2+int(job>0))
        return
    }
    sig:=id<=4 ? 1 : 2
    kind,power:=2,3
    switch id {
    case 1:
        power=3+int(job>0)+int(job>=3)
        if job==4 && g.c[id].straight>=3 {power+=4}
    case 2:

        kind,power=0,3+int(job>0)+int(job>=3)
        if job==2 && g.c[id].walked==0 {power=5}
        if kit==2 && g.land[hex_of(target)].kind==Reeds {power+=2}
    case 3:
        kind,power=1,4+int(job>0)
        if kit==1 && target==6 {power+=2}
        if job==5 && g.c[id].walked>0 {power+=3}
    case 4: kind,power=1,2+int(job>0)
    case 5:
        kind,power=0,4
        if g.b.heart==0 && distance(hex_of(id),hex_of(target))<=2 {

            power=6
            g.b.heart=1
        }
    case 6: power=4
    case 7: power=4+int(a[2]>.2)
    case 8: kind,power=1,3
    }
    if f.acted>1 {power=max(2,power-1)}
    // An exposed file may be a better target than the armored officer.
    victim:=target
    rank:=first_rank(target,0)

    file_bias:=a[3]-a[0]
    if id==2 && kit==2 && g.land[hex_of(target)].kind==Reeds {file_bias-=.75}
    if id==3 && ((kit==1 && target==6) || kit==2) {file_bias-=.75}
    if rank!=0 && file_bias>.82 && !(id==5 && power==6) {victim=rank}
    ix:=add_lane(id,victim,kind,power,sig)
    if ix<0 {return}
    l:=&g.b.lanes[ix]
    l.flank=id==7 || (id==2 && (job==3 || job==4 || job==6))
    l.shove=id==6 || (id==2 && job==3) || (id==1 && job==4 && g.c[id].straight>=3)
    l.burn=(id==2 && job!=6) || (id==3 && job!=2 && job!=5 && job!=6)
    l.strip=id==3 && job==4
    l.slow=id==3 && (job==2 || job==5 || job==6)
    if id==2 {
        if kit==2 && g.land[hex_of(target)].kind==Reeds {l.item=2}

        if kit==1 && g.c[id].walked==0 && distance(hex_of(id),hex_of(target))==reach(id) {
            l.item=1
        }
        if job==1 {g.c[id].retreat=1}
        if job==5 || (kit==3 && g.b.quiver==0) {
            extra:=first_rank(target,victim,id)
            if extra==0 {extra=target}
            other:=add_lane(id,extra,0,2,sig)
            if other>=0 && kit==3 && job!=5 {g.b.lanes[other].item=3}
            g.b.quiver=1
        }
    }
    if id==3 {

        if kit==1 && target==6 {l.item=1}
        extra:=int(kit==2)+2*int(job==3)
        for j in 0..<extra {
            q:=first_rank(target,victim,id)
            if q==0 {break}
            more:=add_lane(id,q,1,2,sig)
            if more>=0 {
                g.b.lanes[more].burn=true
                if kit==2 && j==extra-1 {g.b.lanes[more].item=2}
            }

        }
        if job==6 {
            other:=pick_enemy(id,target)
            if other!=0 && distance(hex_of(other),hex_of(target))<=1 {
                add_lane(id,other,1,3,sig)
            }
        }
    }
}
commit_escorts :: proc(id:int) {
    if !live(id) || id==g.b.frozen {return}

    for j in 0..<4 {
        source:=soldier(id,j)
        if !live(source) {continue}
        f:=&g.b.f[source]
        a:=f.intent
        owner:=&g.b.f[id]
        target:=pick_enemy(source,0)
        threat:=1-f32(owner.hp)/f32(full_hp(id))
        guard:=a[1]+.6*a[3]+threat-.45*a[0]
        if id==1 || id==4 || id==8 {guard+=.3}
        if id==1 && g.s.setup==1 {guard+=.55}

        if id==1 && class_of(1)==2 {guard+=.35+.25*a[1]}
        if id==1 && mounted(1) && g.c[1].walked>0 {guard-=.25+.2*a[0]}
        if id==6 && target!=0 && mounted(target) {guard+=.5*a[1]-.3*a[0]}
        if id==7 && target!=0 && guard_link(target) {guard-=.4+.3*a[2]}
        if id==8 && owner.lane>=0 {
            action:=&g.b.lanes[owner.lane]
            if action.kind==3 && action.heal>0 {guard+=.25+.3*a[1]}
        }
        if id==4 && accessory(4)==3 && g.b.censer==0 {guard+=.2*a[1]}

        if class_of(id)>0 {guard+=.12}
        if target==0 || guard>.63 {
            friend:=id
            if a[2]>.2 {
                q:=patient(source,0,false)
                if q!=0 {friend=q}
            }
            support_lane(source,friend,0,1+int(class_of(id)>=3))
            f.acted+=1
            continue
        }

        // One spent file can still screen its leader, but cannot fire forever.
        if f.acted>0 && a[0]-.6*a[3]<.5 {continue}
        avoid:=0
        if id==2 && (accessory(2)==3 || class_of(2)==5) {avoid=id}
        if id==3 && (accessory(3)==2 || class_of(3)==3) {avoid=id}
        rank:=first_rank(target,0,avoid)
        victim:=target
        focus:=a[0]+.65*a[2]+.28*f32(int(class_of(id)>0))
        if rank!=0 && focus<.72 {victim=rank}
        kind:=2
        if id==2 || id==5 {kind=0}
        if id==3 || id==4 || id==8 {kind=1}
        power:=1+int(victim>=10 && a[0]>-.36)
        if class_of(id)>0 && a[0]+.4*a[2]>.1 {power+=1}
        ix:=add_lane(source,victim,kind,power,id<=4 ? 3 : 4)

        if ix>=0 {
            g.b.lanes[ix].flank=id==7 || (id==2 && class_of(id)==4)
            g.b.lanes[ix].burn=id==3 && class_of(id)==1
            f.acted+=1
        }
    }
}

// An unspent file can leave a nearby rank to brace the arch or bell.
// The shield has to arrive on its own lane; axes can still flank it.
brace_post :: proc() {
    if g.s.mission==1 {return}
    id:=control(g.goals[0])
    if id<1 || id>4 || !live(id) {return}
    b:=&g.b
    power:=0
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if l.target!=id || l.kind==3 || l.flank {continue}
        power=max(power,l.power-l.block)
    }
    if power<2 {return}

    best:=0
    score:=f32(.45)
    for owner in 1..<5 {
        if !live(owner) || distance(hex_of(owner),hex_of(id))>1 {continue}
        for j in 0..<4 {
            q:=soldier(owner,j)
            f:=&b.f[q]
            if !live(q) || f.lane>=0 || f.acted!=0 {continue}
            a:=f.intent
            v:=a[1]-.55*a[0]+.3*a[3]+.12*f32(power)
            if owner!=id {v+=.4*a[2]-.25}
            if v>score {best,score=q,v}
        }
    }
    if best>0 {
        ix:=support_lane(best,id,0,2+int(class_of(best)>0))
        if ix>=0 {b.f[best].acted+=1}
    }
}

// Persist the first shield facing through the remaining waves of a clash.
Wall_Flank_Byte :: 1
wall_flank :: proc(friend:int)->u8 {
    return g.b.f[friend].rank<g.b.f[1].rank ? 1 : 2
}
can_catch :: proc(friend:int)->bool {
    if !live(1) || friend==1 || friend>4 || !live(friend) {return false}
    if !guard_link(friend) {return false}

    k:=class_of(1)
    if k==2 && g.b.catches>0 && g.reserve[Wall_Flank_Byte]!=wall_flank(friend) {return false}
    return true
}
intercept :: proc() {
    b:=&g.b
    k:=class_of(1)

    for i in 0..<b.n {
        l:=&b.lanes[i]
        if faction(l.source)>0 || l.kind==3 || l.flank || l.target>4 {continue}
        friend:=l.target
        if b.f[friend].ward>=raw_damage(l) {continue}
        if friend==2 && line_screen() && b.mask==0 && live(1) {
            file:=first_rank(1,0)
            if file!=0 {
                l.target=file
                b.mask=1
                b.interceptor,b.protected=file,2
                b.f[file].protecting=2

                b.f[2].protected_by=file
                for j in 0..<b.n {
                    if b.lanes[j].source==2 && b.lanes[j].kind==0 {
                        b.lanes[j].power=max(1,b.lanes[j].power-2)
                        break
                    }
                }
                continue
            }
        }
        if friend==4 {
            monk:=monk_screen(l.power)
            if monk!=0 {
                l.target=monk
                b.f[monk].acted+=1
                b.f[monk].protecting=friend
                b.f[friend].protected_by=monk
                b.interceptor,b.protected=monk,friend
                continue
            }
        }
        if !can_catch(friend) {continue}

        if b.catches>=1+int(k==2 || k==6) {continue}
        a:=b.f[1].intent
        incoming:=max(0,raw_damage(l)-armor(l)-b.f[friend].ward)
        if incoming==0 {continue}
        danger:=f32(incoming)/f32(max(1,b.f[friend].hp))
        willingness:=a[1]-.55*a[0]+.3*a[3]+danger
        if accessory(1)==1 || k!=0 {willingness+=.45}
        if accessory(1)==3 && incoming>=3 {willingness+=.4}
        // An objective keeper weighs losing the post against losing a
        // companion. Boots protect the position, not the captain's HP.
        if l.shove && pressing_goal(hex_of(1)) && (accessory(1)!=2 || b.boots!=0) {
            willingness-=.55+.35*a[0]
        }
        if incoming>=b.f[friend].hp {willingness+=.45}
        if willingness<.36 {continue}
        l.target=1
        l.block=4+2*int(accessory(1)==3)
        if k==2 && b.catches==0 {g.reserve[Wall_Flank_Byte]=wall_flank(friend)}
        b.catches+=1
        b.interceptor,b.protected=1,friend
        b.f[1].protecting=friend

        b.f[friend].protected_by=1
        g.c[1].rescues+=1
        if accessory(1)==1 || accessory(1)==3 {b.f[1].item_at=g.s.frame}
        if k==5 {support_lane(1,friend,2,0)}
    }
    for id in 1..<9 {
        if !live(id) || b.f[id].fire<=0 {continue}
        b.f[id].fire-=1
        if live(3) && id>4 && can_reach(3,id) {add_lane(3,id,1,2,1)}
    }
}
