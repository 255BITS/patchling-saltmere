package game

Plot :: struct {kind,cost,flag,scar:int}
Verdict :: struct {chapter,mission,tile,hero,enemy,reason,outcome,gold,paid:int}
Map_View :: struct {
    x,y,old_x,old_y,pan_x,pan_y,zoom:f32,
    selected:int,
    manual:bool,
}

Company :: struct {
    tile,home,hp,objective,foe:int,
    troops:[4]bool,
    plan:[4]f32,
    route:[5]int,
    length,step,start,depart,arrive,walked,direction,straight:int,
    boost,slow,pushed,retreat,hold,credit,kills,rescues:int,
    withdrew:bool,
}

Game :: struct {
    s:Snapshot,
    seed,soil,road,age:int,
    c:[10]Company,
    land:[1120]Plot,
    goals:[2]int,
    bell,bell_loss,siege:int,
    order:[10]int,
    orders,now,leader,next,ally,foe,last_ally,last_foe:int,

    cam:Map_View,
    b:Battle,
    previous:Verdict,
    selected,debt,notice,notice_owner,notice_at:int,
    equipped:[4]int,
    owned:[4][3]bool,
    invited,requested:bool,
    reserve:[2048]u8,
}

g:Game
hex_of :: proc(id:int)->int {
    if id<1 || id>9 || g.c[id].hp<=0 {return -1}
    return g.c[id].tile
}
men :: proc(id:int)->int {
    n:=0
    for alive in g.c[id].troops {n+=int(alive)}
    return n

}
count_side :: proc(side:int)->int {
    n:=0
    for id in 1..<10 {
        if faction(id)==side && hex_of(id)>=0 {n+=1}
    }
    return n
}
inspect :: proc()->Snapshot {

    s:=g.s
    s.allies,s.enemies=count_side(1),count_side(-1)
    for p in 0..<4 {
        s.hero[p].hp=g.c[p+1].hp
        s.hero[p].men=men(p+1)
    }
    return s
}
change_phase :: proc(phase:int) {

    g.s.phase=phase
    g.reserve[Scout_Byte]=0
    g.age=0
    if phase!=3 {
        g.s.beat,g.s.source,g.s.target,g.s.signature=0,0,0,0
    }
}
reset :: proc(seed,mission:int) {
    g={}
    g.seed=seed

    g.s.mission=((mission%3)+3)%3
    g.s.chapter=1
    g.s.cp=5
    for p in 0..<4 {
        g.s.hero[p].level=1
        for j in 0..<3 {g.c[p+1].troops[j]=true}
    }
    prepare_province()
}

// One local levy per depleted company per province. A captain revived
// during deployment missed muster; a report revival joins the next muster.
// Rebuild toward the starting line of three, never the fourth paid file.
local_levy :: proc(id:int) {
    if g.s.chapter>1 && men(id)<3 {recruit(id)}
}

prepare_province :: proc() {
    change_phase(0)
    g.s.panel,g.s.turn,g.s.outcome=0,0,0
    offer_recovery()
    g.invited,g.requested=false,false
    g.road,g.notice,g.ally,g.foe,g.last_ally,g.last_foe=0,0,0,0,0,0
    g.orders,g.now,g.leader,g.next=0,0,0,0
    g.b={}
    g.bell,g.bell_loss,g.siege=10,0,0
    g.soil=int(u32(g.seed)*7919+u32(g.s.chapter)*104729+u32(g.s.mission)*307)

    if g.soil==-1 {g.soil=1}
    limits:=[3]int{4,6,5}
    g.s.limit=limits[g.s.mission]
    centers:=[3]int{14*40+20,8*40+9,19*40+30}
    g.goals[0]=centers[g.s.mission]
    g.goals[1]=g.goals[0]+4*40+1
    if g.s.mission!=1 {g.goals[1]=g.goals[0]}
    g.s.location=g.goals[0]
    g.cam=Map_View{zoom=1,selected=-1}

    for j in Turn_Base_Byte..<Scout_Byte+1 {
        g.reserve[j]=0
    }
    g.cam.x=(tile_x(g.goals[0])+tile_x(g.goals[1]))*.5
    g.cam.y=(tile_y(g.goals[0])+tile_y(g.goals[1]))*.5
    g.cam.old_x,g.cam.old_y=g.cam.x,g.cam.y
    for id in 1..<10 {
        old:=g.c[id]
        g.c[id]=Company{tile=-1,home=-1,direction=-1}
        u:=&g.c[id]
        if id<=4 {
            u.troops,u.credit,u.kills,u.rescues=old.troops,old.credit,old.kills,old.rescues

            if g.s.hero[id-1].dead!=0 {continue}
            local_levy(id)
        } else {
            if g.s.mission==0 && id>6 {continue}
            if g.s.mission==1 && (id<7 || id>8) {continue}
            if id>8 {continue}
            for j in 0..<4 {u.troops[j]=true}
        }

        u.hp=full_hp(id)
    }
    arrange()
    generate_coast()
}
arrange :: proc() {
    starts:=[3][8][2]int{
        {{19,14},{19,13},{18,14},{18,15},{21,13},{21,15},{0,0},{0,0}},
        {{6,9},{7,7},{6,11},{7,13},{0,0},{0,0},{12,8},{13,12}},

        {{29,19},{28,17},{27,19},{28,21},{34,17},{33,20},{32,22},{34,19}},
    }
    for id in 1..<9 {
        index:=id-1
        if g.s.setup==1 && id<=2 {index=2-id}
        if g.s.setup==2 && (id==1 || id==3) {index=3-id}
        point:=starts[g.s.mission][index]
        u:=&g.c[id]
        u.home=point[1]*40+point[0]

        if u.hp>0 {u.tile=u.home} else {u.tile=-1}
    }
}
recruit :: proc(id:int)->bool {
    for alive,j in g.c[id].troops {
        if !alive {g.c[id].troops[j]=true; return true}
    }
    return false
}

tick :: proc() {
    if g.s.phase==0 || g.s.panel!=0 {return}
    g.s.frame+=1
    g.age+=1
    switch g.s.phase {
    case 1: march_tick()
    case 2: if g.age>=54 {enter_clash()}
    case 3: battle_tick()
    case 4: if g.age>=120 {after_report()}

    case 5:
        if g.age>=120 {
            g.s.chapter+=1
            g.s.mission=(g.s.mission+1)%3
            prepare_province()
        }
    }
    if g.s.phase!=3 && g.s.phase!=0 {
        follow_tick()
        score_field()
    }
}
