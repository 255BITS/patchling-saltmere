package game

import "core:math"

// Register the receiving feet before aiming any of the simultaneous lanes.
// Opposing lunges meet between ranks instead of passing through one another.
place_charges :: proc() {
    b:=&g.b
    pending:[46]bool
    for id in 1..<len(b.f) {
        f:=&b.f[id]
        if !live(id) {continue}
        if f.protecting!=0 {
            // Get the shield between the incoming weapon and its patient.
            friend:=&b.f[f.protecting]
            f.dx=max(f32(72),friend.home_x-f.home_x+105)
            f.dy=(friend.home_y-f.home_y)*.81
        } else if f.lane>=0 {
            pending[id]=b.lanes[f.lane].kind==2
            if id>=10 && b.lanes[f.lane].kind==3 {
                f.dx=f32(faction(id))*(24+f32((id-10)%2)*13)
                f.dy=(b.f[b.lanes[f.lane].target].home_y-f.home_y)*.19
            }
        }
        if !pending[id] {bound_rank(id)}
    }
    for pass in 0..<len(b.f) {
        retry:=false
        for i in 0..<b.n {
            l:=&b.lanes[i]
            if !pending[l.source] || l.kind!=2 {continue}
            s,t:=&b.f[l.source],&b.f[l.target]
            side:=f32(faction(l.source))
            gap:=l.source>=10 ? f32(79) : f32(113)
            if l.source==1 && mounted(1) {gap+=24}
            if pending[l.target] {
                if b.lanes[t.lane].target!=l.source && pass<8 {retry=true; continue}
                s.dx=(t.home_x-s.home_x-side*gap)*.5
                s.dy=(t.home_y-s.home_y)*.5
            } else {
                s.dx=t.home_x+t.dx-s.home_x-side*gap
                s.dy=t.home_y+t.dy-s.home_y
            }
            // Four files arriving at one shield still have four sets of feet.
            if l.source>=10 {
                slot:=(l.source-10)%4
                s.dx-=side*f32(slot%2)*42
                s.dy+=f32(2*(slot/2)-1)*22
            }
            bound_rank(l.source)
            pending[l.source]=false
        }
        if !retry {break}
    }
}

// Launch and reception share one ballistic plane. The learned mid-flight
// displacement supplies lift and lateral acceleration, not a painted offset.
prepare_lane :: proc(i:int) {
    b:=&g.b
    l:=&b.lanes[i]
    s,t:=&b.f[l.source],&b.f[l.target]

    direction:=f32(faction(l.source))
    l.size=132
    if l.source>=10 {l.size=82}
    l.strength=clamp(f32(l.power)/6,.15,1)
    l.sx=s.home_x+direction*l.size*.24
    l.sy=s.home_y-l.size*.58
    if l.kind==0 {l.sx+=direction*l.size*.14; l.sy-=l.size*.04}
    if l.kind==2 {l.sx+=s.dx*.023; l.sy+=s.dy*.023}
    if l.kind==3 {l.sy+=l.size*.12}
    // Registered release points on the commissioned cels. The pike starts
    // extended, the hook descends from overhead, and the hand chime opens
    // away from the body. The mounted bow clears the horse's ears.
    if l.source==6 && l.kind==2 {
        l.sx=s.home_x+direction*l.size*.44+s.dx*.023
        l.sy=s.home_y-l.size*.62+s.dy*.023
    }
    if l.source==7 && l.kind==2 {
        l.sx=s.home_x+direction*l.size*.11+s.dx*.023
        l.sy=s.home_y-l.size*.76+s.dy*.023
    }
    if l.source==8 {
        l.sx=s.home_x+direction*l.size*.29
        l.sy=s.home_y-l.size*.54
    }
    if l.source==2 && mounted(2) && l.kind==0 {
        l.sx=s.home_x+direction*l.size*.30
        l.sy=s.home_y-l.size*.57
    }
    height:=f32(132)
    if l.target>=10 {height=82}

    l.tx=t.home_x+t.dx
    l.ty=t.home_y+t.dy-height*.48
    l.guide=flight(l.kind,l.key,l.sx,l.sy,l.tx,l.ty,.5,l.strength,l.size)
    a:=s.intent
    timing:=a[0]*2.4-a[3]*1.9+l.guide.spin*1.7
    base:=[4]int{19,20,20,17}
    l.duration=clamp(base[l.kind]+int(timing),15,23)
    if l.kind==2 {
        run:=abs(s.dx)+abs(s.dy)*.5
        l.duration=clamp(18+int(run/90+timing*.45),19,27)
    }
    if l.kind==0 && s.lane!=i {
        first:=&b.lanes[s.lane]
        first.duration=max(19,first.duration)
        l.duration=max(14,first.duration-5)
    }
    l.e=.16
    l.mu=.26

    if l.kind==2 {l.e=.34; l.mu=.68}
    if l.block>0 {l.e=.72; l.mu=.9}
    l.hit.t=-1
}
launch_lane :: proc(l:^Lane) {
    b:=&g.b
    source,target:=&b.f[l.source],&b.f[l.target]
    dx,dy:=l.tx-l.sx,l.ty-l.sy
    length:=max(1,math.sqrt(dx*dx+dy*dy))
    nx,ny:=dx/length,dy/length
    duration:=f32(l.duration)

    radius:=clamp(l.guide.radius,3,13)
    body_radius:=f32(17)
    if l.target>=10 {body_radius=11}
    if l.block>0 {body_radius+=7}
    if l.kind==3 {body_radius=10}
    // The receiver's brace is a real moving contact volume.
    brace:=.12+.21*target.intent[1]
    vx,vy:=-nx*brace,-ny*brace
    if l.kind==3 {vx,vy=0,0}
    inset:=min(length*.45,radius+body_radius-1.1)
    aim_x:=dx-nx*inset+vx*duration

    aim_y:=dy-ny*inset+vy*duration
    mid_x:=(l.sx+l.tx)*.5
    mid_y:=(l.sy+l.ty)*.5
    bend_x:=clamp(l.guide.x-mid_x,-l.size*.45,l.size*.45)
    bend_y:=clamp(l.guide.y-mid_y,-l.size*.85,l.size*.55)
    if l.kind==1 {bend_x-=dx*.065; bend_y-=dy*.065}
    if l.kind==2 {bend_x*=.15; bend_y*=.18}
    if l.kind==2 && l.source==6 {bend_y*=.4}
    if l.kind==2 && l.source==7 {
        bend_x+=f32(faction(l.source))*l.size*.06
        bend_y-=l.size*(.13+.06*source.intent[2])
    }
    if l.kind==3 {bend_x*=.45; bend_y*=.45}
    l.ax=-8*bend_x/(duration*duration)
    l.ay=-8*bend_y/(duration*duration)
    // A committed sidestep can evade a poorly led shot. No timeout hit.
    evade:=target.intent[3]+.65*target.intent[2]-source.intent[0]-.35*source.intent[2]

    if l.kind!=3 && l.block==0 && evade>1.42 {
        sign:=target.intent[2]<0 ? f32(-1) : f32(1)
        vx-=ny*sign*(radius+body_radius+9)/duration
        vy+=nx*sign*(radius+body_radius+9)/duration
    }
    inv:=f32(1)
    if l.kind==2 {inv=.45}
    l.a=KBody{x=l.sx,y=l.sy,r=radius,inv=inv,
        vx=aim_x/duration-l.ax*duration*.5,vy=aim_y/duration-l.ay*duration*.5}
    l.b=KBody{x=l.tx,y=l.ty,vx=vx,vy=vy,r=body_radius,inv=.16}
    if l.block>0 {l.b.inv=.055}

    l.old_a,l.old_b=l.a,l.b
    l.active=true
}
step_volley :: proc() {
    b:=&g.b
    contacts:=false
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if l.done || b.age<l.launch {continue}
        if !l.active {launch_lane(l)}
        l.old_a,l.old_b=l.a,l.b
        l.hit=motion_step(l.source,l.target,l.kind,&l.a,&l.b,l.ax,l.ay,1,l.e,l.mu)
        if l.hit.t>=0 {

            l.impact=b.age
            l.active,l.done=false,true
            contacts=true
            if i==b.lead {b.impact=b.age}
        } else if b.age>=l.expiry {
            l.active,l.done,l.miss=false,true,true
        }
    }
    if contacts {resolve_contacts()}
    score_wave(contacts)
}
smooth_step :: proc(x:f32)->f32 {

    a:=clamp(x,0,1)
    return a*a*(3-2*a)
}
move_fighters :: proc() {
    b:=&g.b
    for id in 1..<len(b.f) {
        f:=&b.f[id]
        if !f.present {continue}
        f.old_x,f.old_y=f.x,f.y
        move_fighter(id)
    }
}

battle_tick :: proc() {
    b:=&g.b
    if b.mourning!=0 {
        b.hold+=1
        if b.hold<78 {return}
        b.mourning,b.hold=0,0
        finish_wave()
        return
    }
    b.age+=1

    step_volley()
    move_fighters()
    main:=lead_lane()
    if b.age<b.cut {
        g.s.beat=0
    } else if b.impact>=0 && b.age-b.impact<4 {
        g.s.beat=3
    } else if main.done {
        g.s.beat=4
    } else if b.age>=main.launch {
        g.s.beat=2

    } else {
        g.s.beat=1
    }
    if b.age>=b.finish {finish_wave()}
}
finish_wave :: proc() {
    b:=&g.b
    if b.shown<b.deaths {
        b.mourning=b.fallen[b.shown]
        b.shown+=1
        b.hold=0

        g.s.beat=4
        g.leader=b.mourning
        g.next=b.next
        return
    }
    if b.wave>=3 || !wave_possible() {
        end_clash()
        return
    }
    b.wave+=1
    open_wave()

}
// Passive presentation accessors: no decisions or stepping from rendering.
lane_tip :: proc(i:int,alpha:f32)->(x,y,dx,dy:f32) {
    l:=active_lane(i)
    if l==nil {return}
    a:=clamp(alpha,0,1)
    x=l.old_a.x+(l.a.x-l.old_a.x)*a
    y=l.old_a.y+(l.a.y-l.old_a.y)*a
    dx=l.a.x-l.old_a.x
    dy=l.a.y-l.old_a.y
    return
}
