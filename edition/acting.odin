package game

// Feet can advance across the stage, but an officer never trades vertical
// places with a neighbour whose name remains on the original rail.
bound_rank :: proc(id:int) {
    f:=&g.b.f[id]
    edge:=id<10 ? f32(166) : f32(66)
    f.dx=clamp(f.dx,edge-f.home_x,1000-edge-f.home_x)
    f.dy=clamp(f.dy,209-f.home_y,437-f.home_y)
    if id>=10 {return}
    for q in 1..<9 {
        if q==id || !live(q) || faction(q)!=faction(id) {continue}
        gap:=g.b.f[q].home_y-f.home_y
        if gap>0 {f.dy=min(f.dy,gap*.43)}
        if gap<0 {f.dy=max(f.dy,gap*.43)}
    }
}

// A short acceleration and braking step with a sustained running section.
stride_curve :: proc(t:f32)->f32 {
    x:=clamp(t,0,1)
    if x<.18 {return x*x/.2952}
    if x>.82 {return 1-(1-x)*(1-x)/.2952}
    return (x-.09)/.82
}

// The drawn bow belongs exclusively to a committed arrow. The other
// archer cels are not interchangeable with a shield or casting windup.
fighting_pose :: proc(id:int)->int {
    b:=&g.b
    f:=&b.f[id]
    if f.hp<=0 {
        since:=g.s.frame-f.down_at
        if since<7 {return 4}
        if since<19 || (id<10 && g.c[id].withdrew) {return 5}
        return 11
    }
    l:=active_lane(f.lane)
    dt:=b.age-b.meet
    if l!=nil && l.done && !l.miss && l.kind==2 {dt=b.age-l.impact}
    bow:=captain(id)==2 || captain(id)==5
    since:=g.s.frame-f.last_hit
    if f.last_hit>0 && since<16 {
        // Keep a catch closed through the impulse. A wound opens the guard.
        if f.damage==0 || (f.protecting!=0 && since<3) {
            if bow || since>=10 {return 0}
            return mounted(id) ? 3 : 2
        }
        if l==nil || l.kind!=2 || !l.done || l.miss || since>=2 {
            if since<10 {return 4}
            if id>=10 || f.hp*3<=f.before {return 5}
            return 0
        }
    }
    if id==b.frozen {return 5}
    stride:=id>=10 ? f32(47) : f32(65)
    if mounted(id) {stride=88}
    travel:=abs(f.x-f.home_x)+abs(f.y-f.home_y)*.6
    run:=6+int(travel/stride)%3
    if (abs(f.dx)>50 || abs(f.dy)>26) && dt>=11 && dt<33 {return run}
    if b.deaths>b.shown && id<=4 && dt>12 {return 5}
    if f.protecting!=0 && dt>= -23 && dt<=9 {
        if dt< -4 {return run}
        if bow {return 0}
        return mounted(id) ? 3 : 2
    }
    if l==nil {
        if f.protected_by!=0 && dt> -16 && dt<5 && !bow {return 2}
        if id>=10 && !bow && dt> -14 && dt<6 && b.f[captain(id)].protecting!=0 {return 2}
        return id>=10 && f.acted>0 ? 5 : 0
    }
    loose:=b.age-l.launch
    if loose< -17 || dt>12 {return 0}
    if bow {
        if l.kind!=0 {return dt> -8 ? 5 : 0}
        if loose<0 {return 2}
        if l.source==2 {
            for j in f.lane+1..<b.n {
                q:=&b.lanes[j]
                if q.source==id && q.kind==0 && b.age>=q.launch-2 && b.age<q.launch {return 2}
            }
        }
        return dt<=4 ? 9 : 0
    }
    if loose<0 {return 2}
    if l.kind==2 {
        if dt< -4 {return loose<2 ? 1 : run}
        if id==6 {
            if dt< -2 {return 2}
            if dt<=3 {return 3}
            return dt<=7 ? 9 : 2
        }
        if id==7 {
            if dt< -1 {return 2}
            return dt<=3 ? 3 : (dt<=8 ? 9 : 0)
        }
        // The rider's rearward sword is the backswing, never the contact.
        if id==1 && mounted(1) {return dt< -1 ? 9 : 3}
        if dt<=4 {return dt< -2 ? 2 : 3}
        return 2
    }
    if dt>6 {return 0}
    if id==8 {return loose<6 || dt>3 ? 3 : 9}
    return loose<6 ? 3 : 9
}

collapse_step :: proc(t:f32)->f32 {
    return smooth_step((t-2)/6)-.22*smooth_step((t-10)/8)
}

move_fighter :: proc(id:int) {
    b:=&g.b
    f:=&b.f[id]
    f.pose=fighting_pose(id)
    if f.hp<=0 {
        // Integrate the last kick from the actual place of the fall.
        dt:=f32(g.s.frame-f.down_at)
        k:=collapse_step(dt)-collapse_step(dt-1)
        f.x+=k*f.recoil_x
        f.y+=k*f.recoil_y
        return
    }

    side:=f32(faction(id))
    l:=active_lane(f.lane)
    // Arrest only the bodies exchanging force. Other flights keep stepping.
    if f.last_hit>0 && g.s.frame>f.last_hit && g.s.frame-f.last_hit<=2 {return}
    if l!=nil && l.kind==2 && l.done && !l.miss && b.age>l.impact && b.age-l.impact<=2 {return}
    dt:=f32(b.age-b.meet)
    start:=b.meet-20
    if l!=nil {start=l.launch-2}
    if f.protecting!=0 {start=b.meet-23}
    u:=f32(b.age-start)/f32(max(1,b.meet-start))
    run:=abs(f.dx)>50 || abs(f.dy)>26
    step:=run ? stride_curve(u) : smooth_step(u)
    if dt>9 {step=1-stride_curve((dt-9)/26)}
    x,y:=f.home_x+step*f.dx,f.home_y+step*f.dy

    // Load the rear foot and return to the registered grip at release.
    if l!=nil && f.protecting==0 {
        t:=f32(b.age-l.launch)
        load:=smooth_step((t+19)/11)*(1-smooth_step((t+8)/8))
        x-=side*load*(id>=10 ? 6 : (l.kind==2 ? 16 : 11))
        y+=load*(l.kind==2 ? 7 : 3)
        if l.kind==0 {
            if id==2 {
                for j in f.lane+1..<b.n {
                    q:=&b.lanes[j]
                    if q.source!=id || q.kind!=0 {continue}
                    if b.age>=q.launch {t=f32(b.age-q.launch)} else {t=min(t,f32(q.launch-1-b.age))}
                }
            }
            kick:=smooth_step(t/3)*(1-smooth_step((t-3)/9))
            x-=side*kick*(id>=10 ? 5 : (id==5 ? 15 : 11))
            if id==2 && mounted(2) {
                y-=kick*5
                x-=side*kick*6
            }
            if id==2 && l.job==1 {x-=24*smooth_step((t-6)/9)*(1-smooth_step((dt-8)/20))}
        }
        if id==6 && l.kind==2 {
            plant:=smooth_step((dt+7)/5)*(1-smooth_step((dt-3)/9))
            y+=plant*5
        }
        if id==7 && l.kind==2 {
            hook:=smooth_step((dt+16)/8)*(1-smooth_step((dt+8)/8))
            y+=hook*(12+5*f.intent[2])
        }
        if l.kind==1 || l.kind==3 {
            lean:=smooth_step((t+6)/6)*(1-smooth_step((t-2)/12))
            x+=side*lean*(id>=10 ? 4 : (id==8 ? 9 : 12))
            y+=lean*(id==4 ? 4 : -3)
        }
        if l.kind==2 && l.done && !l.miss {
            recoil_age:=f32(b.age-l.impact)
            counter:=min(26,l.hit.j*.49)*smooth_step((recoil_age-2)/5)*(1-smooth_step((recoil_age-8)/13))
            x+=l.hit.nx*counter
            y+=l.hit.ny*counter*.45
        }
    }

    if f.protecting!=0 {
        y-=guard_lift(id,dt)
    } else if f.protected_by!=0 && l==nil {
        x-=side*step*13
    }
    if l==nil && f.protecting==0 {
        sx,sy:=file_motion(id,dt)
        x+=sx
        y+=sy
    }
    if f.last_hit>0 {
        t:=f32(g.s.frame-f.last_hit)
        // The sole slides, catches, and then works back under the shoulder.
        kick:=smooth_step((t-2)/5)
        sink:=smooth_step((t-6)/4)
        rest:=1-smooth_step((t-11)/17)
        gain:=f.damage==0 ? f32(1.18) : f32(1)
        x+=gain*(kick-.15*sink)*rest*f.recoil_x
        y+=kick*rest*f.recoil_y
        if f.damage>0 {y+=min(7,f.impulse*.22)*sink*rest}
    }
    f.x,f.y=x,y
}
