package game

// The shadow stays on the deck while a real defending body clears the file.
guard_lift :: proc(id:int,dt:f32)->f32 {
    f:=&g.b.f[id]
    if f.protecting==0 || abs(f.dx)<1 {return 0}
    up:=smooth_step((dt+22)/8)*(1-smooth_step((dt+14)/11))
    return up*(mounted(id) ? 5 : (id==1 && class_of(id)==3 ? 26 : 14))
}

// Uncommitted ranks make room, then close behind the returning weapon.
file_motion :: proc(id:int,dt:f32)->(f32,f32) {
    b:=&g.b
    side:=f32(faction(id))
    if id<10 {
        if id==b.frozen {return 0,0}
        brace:=smooth_step((dt+22)/13)*(1-smooth_step((dt+9)/8))
        ready:=f32(0)
        if b.next==id && b.deaths==b.shown && b.freeze_next!=id {
            ready=smooth_step((dt-14)/11)*(1-smooth_step((dt-25)/12))
        }
        return side*(ready*10-brace*5),brace*3+ready*2
    }
    slot:=(id-10)%4
    owner:=&b.f[captain(id)]
    at:=dt-f32(slot)*1.3
    part:=smooth_step((at+24)/12)*(1-smooth_step((at-5)/19))
    if owner.protecting!=0 && abs(owner.dx)>1 {
        spread:=f32(2*(slot/2)-1)
        return -side*part*(8+f32(slot%2)*5),spread*part*14
    }
    draw:=smooth_step((at+18)/8)*(1-smooth_step((at+10)/7))
    return side*(draw*7-part*3),draw*2
}

// On narrow screens the planted gap must accommodate the painted weapon.
stage_foot :: proc(v:Stage,id:int,u,q:f32)->(f32,f32) {
    x,y:=project(v,u,q)
    f:=&g.b.f[id]
    l:=active_lane(f.lane)
    if l==nil || l.kind!=2 || f.protecting!=0 || abs(f.dx)<50 {return x,y}
    side:=f32(faction(id))
    room:=(l.tx-f.home_x-f.dx)*side*v.sx
    need:=v.cel*(id>=10 ? .30 : .49)
    if mounted(id) {need=v.cel*.58}
    trim:=min(max(0,need-room),abs(f.dx)*v.sx*.44)
    other:=active_lane(g.b.f[l.target].lane)
    if other!=nil && other.kind==2 && other.target==id {trim*=.5}
    x-=side*trim*clamp((u-f.home_x)/f.dx,0,1)
    return x,y
}

stage_size :: proc(v:Stage,id:int,at:f32)->f32 {
    if id>=10 {return v.cel*.47}
    z:=v.cel*.93
    if id==g.s.source || id==g.s.target || id==g.b.interceptor || id==g.b.mourning {
        z*=1+.085*smooth_step(at/17)*(1-smooth_step((at-f32(g.b.finish)+16)/16))
    }
    return z
}

// Fixed registrations on the extended cel, not the breathing ready pose.
stage_release :: proc(v:Stage,l:^Lane,z:f32)->(f32,f32) {
    s:=&g.b.f[l.source]
    side:=f32(faction(l.source))
    x,y:=project(v,s.home_x,s.home_y)
    if l.kind==0 {
        if l.source==5 {return x+side*z*.426,y-z*.626}
        if l.source>=10 {return x+side*z*.408,y-z*.606}
        if mounted(l.source) {return x+side*z*.302,y-z*.626}
        return x+side*z*.385,y-z*.62
    }
    if l.source==8 {return x+side*(9*v.sx+z*.417),y-z*.615}
    if l.source==3 {return x+12*v.sx+z*.42,y-z*.64}
    if l.source==4 {return x+12*v.sx+z*.36,y-z*.50}
    return x+(l.sx-s.home_x)*z/l.size,y+(l.sy-s.home_y)*z/l.size
}
