package game

import "core:math"

army_point :: proc(a:Atlas,id:int,alpha:f32)->(f32,f32) {
    u,v:=a.grid.position[id][0],a.grid.position[id][1]
    // A shove breaks control, not occupancy. Recoil stays inside the hex.
    if (g.s.phase==4 || g.s.phase==5) && g.c[id].pushed>0 {
        k:=f32(1)
        if g.s.phase==4 && !a.reduced {
            k=smooth_step((f32(g.age)+alpha)/12)
            if g.previous.chapter!=g.s.chapter {k*=1-smooth_step((f32(g.age)+alpha-90)/29)}
        }
        u-=f32(faction(id))*.32*k
    }
    return a.ox+a.s*u,a.oy+a.s*(v+.18)
}

// A broken standard occupies no hex and is never registered as a fighter.
vacant_standard :: proc(a:Atlas,id,t:int) {
    if t<0 || occupant(t)!=0 {return}
    x,y:=chart(a,t)
    s:=a.s
    if x< -s || x>a.w+s || y< -s || y>a.h+s {return}
    oval(x,y+s*.14,s*.31,s*.105,Ink,.38)
    line(x-s*.12,y+s*.13,x-s*.08,y-s*.17,max(1,s*.037),0x583c30,.9)
    line(x-s*.08,y-s*.17,x-s*.025,y-s*.10,max(1,s*.025),Ivory,.85)
    line(x-s*.025,y+s*.13,x+s*.26,y-s*.01,max(1,s*.034),0x583c30,.9)
    tri(x+s*.26,y-s*.01,x+s*.10,y+s*.17,x+s*.32,y+s*.15,livery(id),.62)
}

map_tracks :: proc(a:Atlas,alpha:f32) {
    s:=a.s
    pick:=scout_hex()
    if g.s.phase==1 {
        for i in 0..<g.orders {march_tracks(a,g.order[i],alpha)}
    } else if g.s.phase==2 || (g.s.phase==4 && g.age<55) {
        if g.ally>0 {march_tracks(a,g.ally,alpha)}
        if g.foe>0 {march_tracks(a,g.foe,alpha)}
    }
    if g.s.phase==0 || pick>=0 {field_links(a,pick)}
    if g.s.phase==0 || g.s.phase==4 {
        for id in 1..<5 {
            if g.s.hero[id-1].dead==0 {continue}
            if g.s.phase==0 {vacant_standard(a,id,g.c[id].home)} else if g.b.f[id].present {
                vacant_standard(a,id,front_tile(id))
            }
        }
    }
    if !g.cam.manual && (g.s.phase==2 || (g.s.phase==4 && g.age<46)) {
        front_colours(a.w,a.h,a.clock,contact_blend(a))
    }
    if g.s.phase==2 {meeting_marks(a)}
    if g.s.phase==4 && g.age<48 {
        x,y:=chart(a,g.s.location)
        strength:=1-smooth_step(f32(g.age-15)/33)
        hex_border(a,x,y,s,max(1.5,s*.035),Honey,.85*strength)
    }
    if pick>=0 {
        x,y:=chart(a,pick)
        hex_border(a,x,y,s,max(2,s*.038),Ivory,1)
    }
}

map_officer :: proc(a:Atlas,id,dir:int,x,y,z:f32,travel,rush,salute:bool,fade:f32) {
    hurt:=g.s.phase==4 && (g.c[id].pushed>0 || (g.b.f[id].present && g.b.f[id].damage>0 && g.age<24))
    defeated:=g.s.phase==5 && g.s.outcome<0 && id<=4
    // Plant the same ready drawing used by the opening battle rank.
    ready:=id<=8 && g.b.f[id].present && ((g.s.phase==2 && g.age>=18) || (g.s.phase==4 && g.age<26))
    if safe_menu() && g.notice_owner==id && (g.notice==14 || g.notice==15) && g.s.frame-g.notice_at<70 {ready=true}
    gait:=f32(0)
    if travel && !a.reduced {gait=(f32(g.age-g.c[id].start)+a.sub)/30}
    if id==9 || mounted(id) || salute || hurt || defeated || ready {
        pose:=salute ? 10 : 0
        if hurt || defeated {pose=5}
        if travel {
            pace:=rush ? f32(10.28) : f32(7.20)
            pose=6+int(gait*pace+f32(id))%3
        }
        facing:=travel ? (dir>=2 && dir<=4 ? f32(-1) : f32(1)) : f32(faction(id))
        officer_cel(id,pose,x,y,z,facing,fade)
    } else {
        // These atlases already contain all six facings, including west.
        art,period:=200+id,f32(2.542)
        if travel {art,period=100+id,1.667}
        if rush {art,period=300+id,1.167}
        clock:=travel ? gait : a.clock
        frame:=int(clock*12/period+f32(id)*1.7)%12
        pic(art,x-z*.5,y-z*.94,z,z,fade,frame,dir)
    }
    mark(id,faction(id),x,y,z*.84,fade)
}

map_company :: proc(a:Atlas,id:int,x,y,alpha:f32,pick:int) {
    u:=&g.c[id]
    team:=faction(id)
    s,side:=a.s,f32(team)
    moving:=g.s.phase==1 && u.arrive>u.depart && u.step<u.length
    queued:=g.s.phase==1 && g.age<u.start
    engaged:=g.s.phase==2 && g.b.f[id].present
    hot:=g.leader==id || (engaged && (id==g.foe || id==g.ally)) || pick==u.tile
    spent:=g.s.phase==1 && !queued && u.step>=u.length && !hot
    fade:=spent ? f32(.83) : f32(1)
    if g.s.phase==2 && !engaged {fade=.64}
    z:=s*(hot ? .97 : .88)
    dir:=id<=4 ? 0 : 3
    if g.s.phase==1 && u.step<u.length && g.age+6>=u.start {
        for d in 0..<6 {if neighbor(u.tile,d)==u.route[u.step] {dir=d; break}}
    } else if g.s.phase==1 && u.length>0 && u.step==u.length && u.direction>=0 {
        since:=g.age-u.depart-19-4*walk_cost(id,u.tile)
        turns:=clamp((since-2)/3,0,3)
        delta:=(dir-u.direction+6)%6
        if delta>3 {delta-=6}
        dir=(u.direction+clamp(delta,-turns,turns)+6)%6
    }
    promoted:=g.notice_owner==id && (g.notice==14 || g.notice==15) && g.s.frame-g.notice_at<70 && safe_menu()
    victory:=g.s.phase==5 && g.s.outcome>0 && id<=4
    responsible:=victory && id==g.previous.hero
    delay:=0
    if victory && g.reserve[Last_Fall_Byte]!=0 {delay=12}
    salute:=victory && g.age>=delay+(responsible ? 13 : 26+id*3)
    if responsible {z*=1+.15*smooth_step((f32(g.age-delay)+alpha)/18)}
    if promoted {
        span:=g.s.phase==0 || a.reduced ? f32(1) : smooth_step((f32(g.s.frame-g.notice_at)+alpha)/11)
        z*=1+.14*span
    }
    color:=side_color(team)
    oval(x+s*.061,y+s*.015,s*.44,s*.13,0x112c35,.43*fade)
    oval(x,y,s*.25,s*.074,0x132335,.68*fade)
    if hot || salute || moving || promoted {
        glow(x,y-s*.22,s*.61,s*.56,salute || promoted ? Honey : color,hot || salute || promoted ? .44 : .23)
        iris(x,y,s*.40,s*.119,.05,3.04,max(1,s*.027),salute || promoted ? Honey : color,.96)
    }
    if promoted {
        wing(x-s*.08,y-s*.48,s*.51,-1,.53,Honey,.91)
        wing(x+s*.08,y-s*.48,s*.51,1,.53,Ivory,.86)
        iris(x,y-s*.27,s*.56,s*.39,-2.83,2.48,max(1.1,s*.032),Honey,.87)
    }
    if responsible && g.age>=13+delay {
        q:=smooth_step((f32(g.age-delay)+alpha-13)/19)
        wing(x-s*.04,y-s*.62,s*.56*q,-1,.52,Honey,q*.86)
        wing(x+s*.04,y-s*.62,s*.56*q,1,.52,Ivory,q*.81)
    }
    dx,dy:=f32(0),f32(0)
    stride:=f32(0)
    if moving {
        to:=u.route[u.step]
        k:=smooth_step(clamp((f32(g.age-u.depart)+alpha)/f32(u.arrive-u.depart),0,1))
        dx,dy=tile_x(to)-tile_x(u.tile),tile_y(to)-tile_y(u.tile)
        stride=4*k*(1-k)
        if s>=28 {
            wet:=water_kind(u.tile)!=Road || g.land[to].kind==Shoal
            oval(x-dx*s*.23,y+s*(.024-dy*.23),s*(.10+k*.13),s*.042,
                wet ? 0xbce9d8 : 0xe7c584,.45*(1-k))
        }
    }
    mast:=s*(queued ? .37 : (hot ? .66 : .55))
    if engaged && (id==g.ally || id==g.foe) {mast+=s*.14*contact_blend(a)}
    if (g.s.phase==4 || g.s.phase==5) && u.pushed>0 {mast=s*.24}
    mx,my:=x-side*s*.30,y-s*.10
    post:=(g.s.phase==4 || g.s.phase==5) && (u.tile==g.goals[0] || u.tile==g.goals[1])
    if !post && field_rect(a,mx-mast,my-mast*1.12,mx+mast,my+mast*.07) {
        wave:=math.sin(a.clock*3+f32(id)*.68)
        strength:=fade
        if !g.cam.manual && (id==g.ally || id==g.foe) {strength*=1-.68*contact_blend(a)}
        standard(mx,my,mast,-side,wave,livery(id),strength)
    }
    sheet:=company_sheet(id)
    facing:=moving ? (dir>=2 && dir<=4 ? f32(-1) : f32(1)) : side
    for alive,j in u.troops {
        if !alive {continue}
        q:=soldier(id,j)
        p:=s*.345
        pose:=0
        if moving && !a.reduced {pose=6+(int((f32(g.age-u.start)+alpha)*.267)+j)%3}
        if salute && g.age>=delay+28+j*4+int(!responsible)*10 {pose=10} else if spent {pose=5}
        if promoted && sheet!=502 {pose=2}
        if g.s.phase==5 && g.s.outcome<0 && id<=4 {pose=5}
        file:=f32(j%2)
        rank:=f32(j/2)
        wide:=id==1 || id==6 || id==7
        xx:=x-side*s*(.29+file*.181+(wide ? rank*.045 : 0))
        yy:=y+s*(rank*.213-.19+file*(wide ? -.048 : .035))
        if sheet==502 {xx-=side*s*.034*(1-rank); yy-=s*file*.07}
        if moving {
            drag:=stride*s*(.046+.027*file+.019*rank)
            xx-=dx*drag
            yy-=dy*drag
        }
        if !field_rect(a,xx-p*.5,yy-p*.94,xx+p*.5,yy+p*.08) {continue}
        oval(xx,yy,p*.26,p*.073,Ink,.43*fade)
        pic(sheet,xx-p*.5,yy-p*.94,p*facing,p,fade,pose)
        mark(q,team,xx,yy,p*.84,fade)
    }
    if id<=4 && class_of(id)>0 {class_train(id,x,y,z,a.clock,moving ? stride : 0,fade,facing)}
    rush:=moving && (u.walked>0 || march_retreat(id))
    if moving && u.step+1==u.length && pressing_goal(u.route[u.step]) {rush=true}
    if moving && id==7 && u.plan[2]>0 {rush=true}
    map_officer(a,id,dir,x,y,z,moving,rush,salute,fade)
    if id<=4 && (s>=23 || promoted) {
        skis:=id==3 && accessory(3)==3 && moving && g.land[u.route[u.step]].kind==Reeds && !flying(id)
        fitted:=g.notice_owner==id && (g.notice==18 || g.notice==19 || g.notice==38 || g.notice==40) && safe_menu()
        relic_flash(id,x+side*s*.26,y-s*.25,max(41,z),skis || fitted || pick==u.tile)
    }
}

map_forces :: proc(a:Atlas,alpha:f32) {
    ids:[9]int
    points:[10][2]f32
    pick:=scout_hex()
    n:=0
    for id in 1..<10 {
        if hex_of(id)<0 {continue}
        x,y:=army_point(a,id,alpha)
        if !field_rect(a,x-a.s*1.12,y-a.s*1.14,x+a.s*1.12,y+a.s) {continue}
        points[id]=[2]f32{x,y}
        at:=n
        for at>0 && points[ids[at-1]][1]>y {
            ids[at]=ids[at-1]; at-=1
        }
        ids[at]=id
        n+=1
    }
    for i in 0..<n {
        id:=ids[i]
        map_company(a,id,points[id][0],points[id][1],alpha,pick)
    }
    // No later body, pennant or weather stroke can paint over a meter.
    // Reserve all moving bars and their pips before admitting any names.
    ink:Field_Ink
    for i in 0..<n {
        id:=ids[i]
        field_meter(&ink,a,id,points[id][0],points[id][1])
    }
    if a.s<20 && g.s.panel!=26 {return}
    for priority in 0..<2 {
        for i in 0..<n {
            id:=ids[i]
            focus:=id==g.leader || id==g.next || g.c[id].tile==pick
            if g.s.phase==2 && (id==g.ally || id==g.foe) {focus=true}
            if focus!=(priority==0) {continue}
            if a.s<26 && !focus && g.s.phase!=0 {continue}
            c:=focus ? Honey : (faction(id)>0 ? 0xd0fff4 : 0xffddba)
            if g.s.phase==2 && !g.b.f[id].present {c=0xd3d2bd}
            field_name(&ink,a,id,points[id][0],points[id][1],c)
        }
    }
    if (a.s<32 && g.s.panel!=26) || (g.s.phase!=0 && g.s.phase!=4) {return}
    for id in 1..<5 {
        if g.s.hero[id-1].dead==0 || (g.s.phase==4 && !g.b.f[id].present) {continue}
        t:=g.s.phase==0 ? g.c[id].home : front_tile(id)
        if t<0 || occupant(t)!=0 {continue}
        x,y:=chart(a,t)
        field_name(&ink,a,id,x,y,0xffd3b5,true)
    }
}
