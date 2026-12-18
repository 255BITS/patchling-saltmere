package game

import "core:math"

// The same affine projection is shared by bodies, receivers and swept tips.
Stage :: struct {
    w,h,ox,oy,sx,sy,cel,rail,alpha,now,wind:f32,
    reduced:bool,
    feet:^[9][2]f32,
}
project :: proc(v:Stage,x,y:f32)->(f32,f32) {
    return v.ox+v.sx*x,v.oy+v.sy*y
}

clash_scene :: proc(w,h,alpha,time:f32,reduced:bool,headline:string) {
    b:=&g.b
    rail:=clamp(w*.116,76,123)
    margin:=rail*.80
    sy:=min(h*.00256,h*.00210+w*.00049)
    feet:[9][2]f32
    v:=Stage{w=w,h=h,ox=margin,oy=h*.665-330*sy,
        sx=(w-2*margin)/1000,sy=sy,cel=min(h*.414,w*.368),rail=rail,
        alpha=alpha,now=f32(b.age)+alpha,wind=time,reduced=reduced,feet=&feet,
    }
    if reduced || b.mourning!=0 {v.wind=0}
    key,mood:=b.key,b.mood
    ax,ay:=project(v,b.anchor_a[0],b.anchor_a[1])
    bx,by:=project(v,b.anchor_b[0],b.anchor_b[1])
    if b.mourning!=0 {
        f:=&b.f[b.mourning]
        ax,ay=project(v,f.x,f.y)
        bx,by=project(v,500,330); key,mood=b.key+8191+b.mourning,4
    }
    direct(key,mood,shot_progress(alpha),ax,ay,bx,by,v.cel*.91,w,h,reduced)
    battle_vista(v)
    battle_ranks(v)
    if b.mourning==0 {
        for i in 0..<b.n {if i!=b.lead {paint_stream(v,i)}}
        if b.n>0 {paint_stream(v,b.lead)}
    }
    end_shot()
    battle_plates(v,headline)
}

battle_vista :: proc(v:Stage) {
    pictures:=[3]int{0,602,603}
    b:=&g.b
    w,h:=v.w,v.h
    ph:=max(h,w/1.5)
    top:=clamp(h*.47-ph*.46,h-ph,0)
    if g.s.mission==0 {top=clamp(h*.285-ph*.245,h-ph,0)}
    pic(pictures[g.s.mission],(w-ph*1.5)*.5,top,ph*1.5,ph)
    // Keep the two field pennants on the same sides of the crossing.
    // These are scenery behind the ranks, never additional body marks.
    if b.mourning==0 {front_colours(w,h,v.wind,1)}
    if b.mourning!=0 {
        box(0,0,w,h,0x251f1c,.39)
        f:=&b.f[b.mourning]
        x,y:=project(v,f.x,f.y)
        glow(x,y-v.cel*.16,v.cel*1.15,v.cel*.63,0xffce8f,.44)
        return
    }
    l:=lead_lane()
    shade:=smooth_step((v.now-f32(l.launch)+17)/17)*(1-smooth_step((v.now-f32(b.meet)-3)/19))
    box(0,0,w,h,0x20252b,.07+shade*.20)
    // A moving notch of daylight in the bell's shadow, behind the actors.
    if g.s.mission==0 && shade>0 && !v.reduced {
        edge:=w*(.46+.045*math.sin(v.wind*1.47))
        apex:=edge+f32(faction(l.source))*w*.12
        tri(edge,h*.26,apex-w*.32,h,apex+w*.29,h,0x362b22,shade*.16)
        tri(edge,h*.26,apex-w*.06,h,apex+w*.085,h,0xffdf94,shade*.16)
    }
    if b.interceptor!=0 && shade>0 && v.now<f32(b.meet)+11 {
        f:=&b.f[b.interceptor]
        x,y:=project(v,f.home_x+f.dx,f.home_y+f.dy)
        beam:=shade*(1-smooth_step((v.now-f32(b.meet)-2)/9))
        tri(w*.47,0,x-v.cel*.63,y,x+v.cel*.36,y,0xffdfa0,beam*.24)
        glow(x,y-v.cel*.38,v.cel*.49,v.cel*.71,0xffdf99,beam*.34)
    }
    sea_wind(w,h,v.wind,v.reduced)
}

action_pose :: proc(id:int)->int {
    f:=&g.b.f[id]
    if g.b.mourning!=0 && f.hp>0 {return faction(id)>0 ? 5 : 0}
    return f.pose
}

rank_alpha :: proc(id:int)->f32 {
    f:=&g.b.f[id]
    if !f.present {return 0}
    if g.b.mourning!=0 {return id==g.b.mourning ? 1 : 0}
    if id<=4 && g.s.hero[id-1].dead!=0 {
        for j in g.b.shown..<g.b.deaths {
            if g.b.fallen[j]==id {return 1}
        }
        return 0
    }
    if f.hp<=0 {return 1-smooth_step(f32(g.s.frame-f.down_at-17)/17)}
    if id>=10 && !live(captain(id)) {return 1-smooth_step(f32(g.s.frame-g.b.f[captain(id)].down_at-18)/18)}
    shade:=id>=10 && f.lane<0 && f.acted>0 ? f32(.72) : f32(1)
    if g.b.deaths>g.b.shown {
        down:=g.b.f[g.b.fallen[g.b.shown]].down_at
        shade*=1-smooth_step(f32(g.s.frame-down-12)/25)
    }
    return shade
}

stage_fighter :: proc(v:Stage,id:int,x,y,a:f32) {
    b:=&g.b
    f:=&b.f[id]
    owner:=captain(id)
    team:=faction(id)
    side:=f32(team)
    focus:=id==g.s.source || id==g.s.target || id==b.interceptor || id==b.mourning
    z:=stage_size(v,id,v.now)
    pose:=action_pose(id)
    if pose==0 && !v.reduced && b.mourning==0 && f.hp>0 {
        z*=1+.009*math.sin(v.wind*2.83+f32(id)*1.71)
    }
    footwork(v,id,x,y,z,a)
    if f.hp>0 && id<=4 && b.mourning==0 {
        class_train(id,x,y,z,v.wind,clamp(abs(f.x-f.old_x)/17,0,1),a)
    }
    if focus && f.hp>0 {glow(x,y-z*.42,z*.54,z*.59,0xffcb81,.18*a)}
    if f.protecting!=0 && f.hp>0 && b.mourning==0 {
        q:=smooth_step((v.now-f32(b.meet)+24)/13)*(1-smooth_step((v.now-f32(b.meet)-2)/13))
        wing(x+side*z*.10,y-z*.40,z*.64,-side,.32+.36*q,Ivory,q*.92)
    }
    if id>=10 {
        pic(company_sheet(owner),x-z*.5,y-z*.94,z*side,z,a,pose)
    } else {
        officer_cel(id,pose,x,y,z,side,a)
    }
    mark(id,team,x,y,z*(pose==11 ? .30 : (pose==5 ? .63 : .85)),a)
    if f.hp<=0 || b.mourning!=0 {return}
    if id<=4 {
        lit:=f.item_at>0 && g.s.frame-f.item_at<25
        if id==1 && f.protecting!=0 && (accessory(1)==1 || accessory(1)==3) {lit=b.age>=b.meet-23 && b.age<=b.meet+14}
        relic_flash(id,x-side*z*.29,y-z*.31,z,lit)
        if id==1 && f.protecting!=0 {catch_crescent(v,x,y,z,f)}
    }
    if f.last_hit>0 && g.s.frame-f.last_hit<12 {
        q:=1-f32(g.s.frame-f.last_hit)/12
        glow(x,y-z*.32,z*.35,z*.32,0xffc17c,q*(f.damage>0 ? .28 : .09))
    }
    if f.ward>0 || f.guard>0 {
        c:=f.ward>0 ? 0x9afcff : 0xffeb9b
        iris(x,y-z*.39,z*.39,z*.38,-1.26,2.52,max(1,z*.018),c,.79)
        if f.ward>0 {iris(x,y-z*.37,z*.39,z*.16,2.85,3.42,max(1,z*.012),Ivory,.81)}
    }
    if id==b.frozen || id==b.freeze_next {
        // A queued freeze catches the weapon hand, not the face. Close
        // the crystal around the grip only when the lost wave begins.
        u,q:=x+side*z*.23,y-z*.39
        lock:=id==b.frozen ? f32(1) : f32(.68)
        glow(u,q,z*.23,z*.13,0x91ecff,.59*lock)
        for j in 0..<3 {
            offset:=f32(j-1)*z*.064
            tri(u+offset-z*.054,q+z*.054,u+offset+z*.050,q+z*.028,
                u+offset+side*z*.08,q-z*(.09+.03*f32(j%2))*lock,0x91ecff,.88*lock)
            line(u+offset,q+z*.034,u+offset+side*z*.08,q-z*.09,max(1,z*.012),Ivory,.92)
        }
    }
    if b.ward_target==id && f.ward>0 {iris(x,y-z*.32,z*.48,z*.15,0,6.283,max(1,z*.012),0xd0fbff,.72)}
}

catch_crescent :: proc(v:Stage,x,y,z:f32,f:^Fighter) {
    dt:=v.now-f32(g.b.meet)
    if dt< -18 || dt>17 {return}
    rise:=smooth_step((dt+18)/14)
    a:=rise*(1-smooth_step((dt-3)/14))
    if a<=0 {return}
    iris(x+z*.08,y-z*.44,z*.34,z*.39,-1.38,2.58*rise,max(1,z*.029),0x71c9e0,a*.8)
    iris(x+z*.08,y-z*.44,z*.33,z*.38,-1.38,2.58*rise,max(1,z*.012),Ivory,a)
    if v.reduced || f.last_hit==0 {return}
    since:=g.s.frame-f.last_hit
    if since<0 || since>12 {return}
    skid:=f32(since)/12
    line(x-z*.15,y,x-z*(.15+.23*skid),y+z*.015,max(1,z*.018),Honey,1-skid)
}

battle_ranks :: proc(v:Stage) {
    ids:[46]int
    ys:[46]f32
    xs:[46]f32
    opacity:[46]f32
    n:=0
    for id in 1..<len(g.b.f) {
        a:=rank_alpha(id)
        if a<=0 && (id>=9 || !live(id) || g.b.mourning!=0) {continue}
        u,q:=body_position(id,v.alpha)
        x,y:=stage_foot(v,id,u,q)
        if id<9 {v.feet[id]=[2]f32{x,y}}
        if a<=0 {continue}
        xs[id],ys[id],opacity[id]=x,y,a
        at:=n
        for at>0 && ys[ids[at-1]]>y {ids[at]=ids[at-1]; at-=1}
        ids[at]=id
        n+=1
        r:=v.cel*(id>=10 ? .147 : .293)
        lift:=guard_lift(id,v.now-f32(g.b.meet)-1)
        ground:=y+lift*v.sy
        contact_ink:=1-clamp(lift/35,0,.65)
        oval(x+r*.08,ground+r*.035,r*1.13,r*.255,0x221d20,.34*a)
        oval(x,ground+r*.015,r*.84,r*.174,0x19191d,.49*a*contact_ink)
        if g.b.mourning==0 && live(id) && (id==g.s.source || id==g.b.interceptor) {
            iris(x,ground,r,r*.26,0,6.283,max(1,r*.045),livery(id),.79*a)
        }
        if id>=10 && g.b.f[id].lane>=0 {glow(x,y,r*1.3,r*.46,livery(id),.16*a)}
    }
    for i in 0..<n {
        id:=ids[i]
        stage_fighter(v,id,xs[id],ys[id],opacity[id])
    }
}
