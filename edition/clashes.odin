package game

// Coordinates are in a 1000 by 500 stage. Feet and label rails are registered
// once per encounter. Motion is relative to those anchors, not the camera.
Fighter :: struct {
    present,rally,mercy:bool,
    hp,initial,rank_start,rank,acted,guard,ward,fire,exposed:int,
    before,damage,healing,blocked,killer,down_at,last_hit,item_at:int,
    x,y,old_x,old_y,home_x,home_y,dx,dy:f32,
    recoil_x,recoil_y,impulse:f32,

    intent:[4]f32,
    lane,pose,protecting,protected_by:int,
}
Lane :: struct {
    source,target,intended,kind,signature,job,key:int,
    power,shield,heal,item,block,amount,prevented:int,
    launch,duration,impact,expiry:int,
    active,done,miss,flank,shove,burn,strip,slow:bool,
    a,b,old_a,old_b:KBody,
    hit:KHit,

    ax,ay,e,mu,sx,sy,tx,ty,size,strength:f32,
    guide:Flight,
}
Battle :: struct {
    f:[46]Fighter,
    lanes:[64]Lane,
    n,lead,wave,age,meet,finish,impact,cut:int,
    queue:[4]int,
    next,announced,replaced,interceptor,protected:int,
    deaths,shown,mourning,hold:int,

    fallen:[4]int,
    frozen,freeze_next,ward_target,spell,spell_at,spell_target,absorbed:int,
    catches,boots,censer,mask,heart,quiver,mercy:int,
    loss_ally,loss_enemy:int,
    won:bool,
    key,mood:int,
    anchor_a,anchor_b:[2]f32,
}
live :: proc(id:int)->bool {
    return id>0 && id<len(g.b.f) && g.b.f[id].present && g.b.f[id].hp>0

}
active_lane :: proc(i:int)->^Lane {
    if i<0 || i>=g.b.n {return nil}
    return &g.b.lanes[i]
}
lead_lane :: proc()->^Lane {return active_lane(g.b.lead)}
body_position :: proc(id:int,alpha:f32)->(f32,f32) {
    f:=&g.b.f[id]
    a:=clamp(alpha,0,1)
    return f.old_x+(f.x-f.old_x)*a,f.old_y+(f.y-f.old_y)*a

}
register_company :: proc(id,rank,total:int) {
    b:=&g.b
    side:=f32(faction(id))
    spread:=f32(rank)-.5*f32(total-1)
    x:=500-side*(240+abs(spread)*48)
    y:=330+spread*78
    hp:=g.c[id].hp
    b.f[id]=Fighter{present=true,hp=hp,initial=hp,rank=rank,rank_start=men(id),
        x=x,y=y,old_x=x,old_y=y,home_x=x,home_y=y,lane=-1}

    for alive,j in g.c[id].troops {
        if !alive {continue}
        q:=soldier(id,j)
        sx:=x-side*(62+f32(j%2)*66)
        sy:=y-40+f32(j/2)*56+f32(j%2)*9
        b.f[q]=Fighter{present=true,hp=2,initial=2,rank=rank,
            x=sx,y=sy,old_x=sx,old_y=sy,home_x=sx,home_y=sy,lane=-1}
    }
}
join_front :: proc(side,main,enemy:int) {

    ids:[4]int
    scores:[4]f32
    ids[0]=main
    n:=1
    for id in 1..<9 {
        if faction(id)!=side || id==main || hex_of(id)<0 {continue}
        d:=distance(hex_of(id),hex_of(main))
        supporting:=(id==1 && guard_link(main)) || ((id==4 || id==8) && d<=reach(id))
        if !supporting && !can_reach(id,enemy) && !can_reach(enemy,id) {continue}
        if d>3 && !can_reach(id,enemy) {continue}
        if n>=len(ids) {break}

        // Keep the contact pair. Compete for the two supporting ranks by
        // proximity, commitment and actual reach, not permanent officer ID.
        u:=&g.c[id]
        v:=u.plan[0]+.55*u.plan[1]-.35*u.plan[3]-.35*f32(d)
        if can_reach(id,enemy) {v+=.85}
        if class_of(id)>0 {v+=.85}
        if pressing_goal(u.tile) {v+=.9}
        if supporting {
            if id==1 {v+=1}
            if id==1 && accessory(1)==1 && d==guard_range() {
                v+=.9+.5*u.plan[1]
            }
            if (id==4 || id==8) && g.c[main].hp<full_hp(main) {v+=1.6}
            if id==4 && kit_ready(4,false) && g.c[main].hp<full_hp(main) {
                v+=.65+.45*u.plan[1]
            }
        }
        at:=n
        for at>1 && scores[at-1]<v {
            ids[at],scores[at]=ids[at-1],scores[at-1]
            at-=1
        }
        ids[at],scores[at]=id,v
        n+=1
    }
    n=min(n,3)
    for i in 1..<n {
        j:=i
        for j>0 && hex_of(ids[j])<hex_of(ids[j-1]) {
            ids[j],ids[j-1]=ids[j-1],ids[j]
            j-=1
        }
    }
    for i in 0..<n {register_company(ids[i],i,n)}

}
// Rank by current threat and commitment. Queue entries are physical IDs.
initiative_value :: proc(id:int)->f32 {
    f:=&g.b.f[id]
    u:=&g.c[id]
    v:=u.plan[0]+.8*u.plan[2]-.5*u.plan[3]
    v+=.6*f.intent[0]+.95*f32(int(class_of(id)>0))
    if id==g.ally || id==g.foe {v+=1}
    if id==5 && live(2) && can_reach(5,2) {v+=1.8}
    if id==4 && f.hp==f.initial {v-=.6}
    if id<=4 && kit_ready(id,true) {
        v+=.36+.22*f.intent[0]+.2*f.intent[1]
    }
    if id==8 && patient(8,0,true)!=0 {v+=.45+.4*f.intent[1]}

    return v
}
choose_lead :: proc(side,exclude:int)->int {
    best:=0
    rating:=f32(-1000)
    for id in 1..<9 {
        if !live(id) || id==g.b.frozen || id==exclude {continue}
        if side!=0 && faction(id)!=side {continue}
        score:=initiative_value(id)-f32(g.b.f[id].acted)*1.6
        if score>rating {best,rating=id,score}

    }
    return best
}
make_queue :: proc() {
    b:=&g.b
    used:[10]int
    for wave in 0..<4 {
        best:=0
        value:=f32(-1000)
        for id in 1..<9 {
            if !live(id) {continue}

            score:=initiative_value(id)-f32(used[id])*4
            if wave>0 && faction(id)!=faction(b.queue[wave-1]) {score+=1.7}
            if score>value {value,best=score,id}
        }
        // The two highest-ranked opponents commit together. If the
        // answering hunter has actually picked a Heart Shot, feature its
        // warning rather than the reply. The same pair still fires.
        if wave==0 && best>0 && best<=4 && live(5) && choose_lead(-1,0)==5 {
            prey:=pick_enemy(5,0)
            if prey>0 && distance(hex_of(5),hex_of(prey))<=2 {
                best=5
            }
        }
        b.queue[wave]=best
        used[best]+=1
    }
}
// Use the published reserve, not new fields in Game or Battle.
Approach_Byte :: 2
Report_Turn_Byte :: 3
Site_Byte :: 4

front_tile :: proc(id:int)->int {
    j:=Site_Byte+2*(id-1)
    return int(g.reserve[j])+256*int(g.reserve[j+1])-1
}

stage_front :: proc(number:int) {
    g.b={}
    for id in 1..<5 {
        j:=Site_Byte+2*(id-1)
        site:=hex_of(id)+1
        g.reserve[j],g.reserve[j+1]=u8(site%256),u8(site/256)
    }
    join_front(1,g.ally,g.foe)
    join_front(-1,g.foe,g.ally)
    read_intents(number)
    make_queue()
}

enter_clash :: proc() {
    change_phase(3)
    g.s.clash+=1
    // A campaign saved during the former approach has no prepared queue.
    if g.reserve[Approach_Byte]==0 {stage_front(g.s.clash)}
    g.reserve[Approach_Byte]=0
    open_wave()
}
wave_possible :: proc()->bool {
    for a in 1..<5 {
        if !live(a) {continue}

        for e in 5..<9 {
            if live(e) && (can_reach(a,e) || can_reach(e,a)) {return true}
        }
    }
    return false
}
open_wave :: proc() {
    b:=&g.b
    b.age,b.n,b.lead,b.impact=0,0,0,-1
    b.interceptor,b.protected,b.replaced=0,0,0
    g.reserve[Ward_Start_Byte]=0
    b.frozen,b.freeze_next=b.freeze_next,0

    if b.wave>0 {read_intents(g.s.clash)}
    for id in 1..<len(b.f) {
        f:=&b.f[id]
        if !f.present {continue}
        f.before=f.hp
        f.damage,f.healing,f.blocked=0,0,0
        f.dx,f.dy=0,0
        f.protecting,f.protected_by,f.lane=0,0,-1
        f.guard=0
        if f.exposed>0 {f.exposed-=1}

    }
    first:=b.queue[b.wave]
    if !live(first) || first==b.frozen {
        b.replaced=first
        first=choose_lead(0,0)
    }
    if first==0 {end_clash(); return}
    b.queue[b.wave]=first
    b.next=0
    if b.announced!=0 && b.announced!=first {b.replaced=b.announced}
    if b.wave<3 {
        b.next=b.queue[b.wave+1]

        if !live(b.next) {
            b.next=choose_lead(-faction(first),0)
            if b.next==0 {b.next=choose_lead(0,first)}
            b.queue[b.wave+1]=b.next
        }
    }
    b.announced=b.next
    g.leader,g.next=first,b.next
    second:=choose_lead(-faction(first),0)
    commit_officer(first)
    if second!=0 {commit_officer(second)}
    // The defending guard may leave its own line even as another pair acts.
    commit_escorts(first)
    if second!=0 {commit_escorts(second)}
    intercept()
    brace_post()

    if b.n==0 {end_clash(); return}
    place_charges()
    for i in 0..<b.n {prepare_lane(i)}
    main:=&b.lanes[b.lead]
    // Reserve the opening dissolve, then time the tell from the actual
    // lead's flight. Other committed weapons leave on their own beats.
    b.cut=b.wave==0 ? 15 : 0
    tell:=max(23,7+int(19/scale_rule(1))+int(b.f[main.source].intent[3]*2))
    b.meet=b.cut+tell+main.duration-1
    b.finish=b.meet+38
    for i in 0..<b.n {
        l:=&b.lanes[i]
        l.launch=b.meet-l.duration+1
        l.expiry=b.meet+5
    }
    g.s.source,g.s.target,g.s.signature=main.source,main.target,main.signature
    g.s.beat=b.cut>0 ? 0 : 1
    b.key=g.seed+g.s.clash*10007+b.wave*379
    b.mood=main.kind==1 ? 2 : 1

    if main.kind==2 {b.mood=0}
    if b.interceptor!=0 || main.power>=5 {b.mood=3}
    s,t:=&b.f[main.source],&b.f[main.target]
    b.anchor_a=[2]f32{s.home_x,s.home_y}
    b.anchor_b=[2]f32{t.home_x,t.home_y}
}
spell_target :: proc(code:int)->int {
    b:=&g.b
    if g.s.phase!=3 || g.s.cp<1 || b.mourning!=0 {return 0}
    another:=b.wave<3 && (b.age<b.meet || wave_possible())
    if code==6 {
        if !another || b.freeze_next!=0 {return 0}

        if live(5) {return 5}
        if b.next>4 && b.next<10 && live(b.next) {return b.next}
        for id in 5..<9 {if live(id) {return id}}
        return 0
    }
    if code!=5 || b.age>=b.finish-3 {return 0}
    best,risk:=0,-1000
    for id in 1..<5 {
        if !live(id) || b.f[id].ward>0 {continue}
        danger:=full_hp(id)-b.f[id].hp+int(id==2)*3
        incoming:=false
        for i in 0..<b.n {

            l:=&b.lanes[i]
            if !l.done && l.target==id && l.kind!=3 {
                danger+=l.power*2
                incoming=true
            }
        }
        // Glass cannot undo a settled hit or carry into another clash.
        if !another && !incoming {continue}
        if danger>risk {best,risk=id,danger}
    }
    return best
}
can_intervene :: proc()->bool {return spell_target(5)!=0 || spell_target(6)!=0}
miracle :: proc(code:int)->bool {
    id:=spell_target(code)
    if id==0 {return false}

    b:=&g.b
    g.s.cp-=1
    g.s.casts+=1
    g.s.panel=0
    g.requested=false
    b.spell,b.spell_at,b.spell_target=code,g.s.frame,id
    if code==5 {
        b.f[id].ward=4
        b.ward_target=id
        // Command input follows this tick's contacts. A second Ward on
        // the same tick must not inherit the first one's spent glass.
        g.reserve[Ward_Start_Byte]=u8(b.age+1)
    } else {
        b.freeze_next=id
    }
    score_spell(code,id)
    return true
}
shot_progress :: proc(alpha:f32)->f32 {
    b:=&g.b
    if b.mourning!=0 {return clamp((f32(b.hold)+alpha)/78,0,1)}
    span:=f32(max(1,b.finish))
    t:=clamp((f32(b.age)+alpha)/span,0,1)
    split:=clamp(f32(b.meet)/span,.25,.8)
    // Slow the lens through contact without stopping either ballistic clock.
    if t<split {
        u:=t/split
        return t+.56*split*u*u*(1-u)
    }
    u:=(t-split)/(1-split)
    return t-.56*(1-split)*u*(1-u)*(1-u)
}
