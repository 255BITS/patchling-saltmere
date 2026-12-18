package game

// The illustrator caches only the most recent CSS dimensions here.
view_width,view_height:f32

// The lens travels in world units. Its two consecutive exposures occupy
// eight previously unused save bytes; a zero span reads as the opening shot.
Span_Byte :: 164
Scout_Byte :: 172
scout_hex :: proc()->int {
    if g.s.panel==26 || g.s.phase==2 || g.s.phase==5 {return -1}
    if g.s.phase!=0 && g.reserve[Scout_Byte]==0 {return -1}
    return g.cam.selected
}

field_span :: proc()->(f32,f32) {
    if g.s.mission==1 {return 9.7,7.65}
    if g.s.mission==2 {return 10.2,6.9}
    return 6.65,4.85
}

read_span :: proc(slot:int,base:f32)->f32 {
    j:=Span_Byte+2*slot
    n:=int(g.reserve[j])+256*int(g.reserve[j+1])
    return n==0 ? base : f32(n)/512
}
write_span :: proc(slot:int,value:f32) {
    j:=Span_Byte+2*slot
    n:=clamp(int(value*512+.5),1,65535)
    g.reserve[j],g.reserve[j+1]=u8(n%256),u8(n/256)
}

map_scale :: proc(w,h:f32,alpha:f32=1)->f32 {
    x,y:=field_span()
    if g.s.panel==26 {
        if g.s.mission==1 {y=8.4}
        if g.s.mission==2 {y=8.8}
        return max(1,min(w/x,min(h,w*.54)/y))
    }
    a:=clamp(alpha,0,1)
    sx:=read_span(2,x)*(1-a)+read_span(0,x)*a
    sy:=read_span(3,y)*(1-a)+read_span(1,y)*a
    return max(1,min(w/sx,h/sy))*g.cam.zoom
}
map_center :: proc(alpha:f32)->(f32,f32) {
    // Compose the council's strip independently of a retained Scout pan.
    if g.s.panel==26 {
        a,b:=g.goals[0],g.goals[1]
        x,y:=(tile_x(a)+tile_x(b))*.5,(tile_y(a)+tile_y(b))*.5
        if g.s.mission==1 {y+=.53}
        if g.s.mission==2 {y+=1}
        return x,y
    }

    a:=clamp(alpha,0,1)
    x:=g.cam.old_x+(g.cam.x-g.cam.old_x)*a
    y:=g.cam.old_y+(g.cam.y-g.cam.old_y)*a
    return x+g.cam.pan_x,y+g.cam.pan_y
}
map_position :: proc(id:int,alpha:f32)->(f32,f32) {
    t:=hex_of(id)
    if t<0 {return -1,-1}
    u:=&g.c[id]

    if g.s.phase!=1 || u.step>=u.length || u.arrive<=u.depart {
        return tile_x(t),tile_y(t)
    }
    q:=u.route[u.step]
    a:=clamp((f32(g.age-u.depart)+alpha)/f32(u.arrive-u.depart),0,1)
    // Plant at either end of a march, carrying speed through a clear file.
    entry:=u.step==0 ? f32(0) : f32(.72)
    exit:=u.step+1==u.length ? f32(0) : f32(.72)
    a=a*a*(3-2*a)+a*(1-a)*(entry*(1-a)-exit*a)
    return tile_x(t)+(tile_x(q)-tile_x(t))*a,tile_y(t)+(tile_y(q)-tile_y(t))*a
}

front_focus :: proc()->(f32,f32) {
    a,b:=g.goals[0],g.goals[1]
    if g.s.phase==5 {return tile_x(g.s.location),tile_y(g.s.location)}
    if g.s.phase==2 {
        t,q:=hex_of(g.ally),g.s.location
        if distance(b,q)<distance(a,q) {a=b}
        x,y:=tile_x(t)*.46+tile_x(q)*.54,tile_y(t)*.46+tile_y(q)*.54
        // Keep the nearby landmark in the composition without losing a flank.
        pull:=clamp(.39-.065*f32(distance(a,q)),0,.30)
        return x+(tile_x(a)-x)*pull,y+(tile_y(a)-y)*pull-.13
    }
    x,y:=(tile_x(a)+tile_x(b))*1.5,(tile_y(a)+tile_y(b))*1.5
    total:=f32(3)
    for id in 1..<9 {
        t:=hex_of(id)
        if t<0 || min(distance(t,a),distance(t,b))>6 {continue}
        u,v:=map_position(id,1)
        x+=u
        y+=v
        total+=1
    }
    return x/total,y/total
}

follow_tick :: proc() {
    c:=&g.cam
    c.old_x,c.old_y=c.x,c.y
    bx,by:=field_span()
    sx,sy:=read_span(0,bx),read_span(1,by)
    write_span(2,sx)
    write_span(3,sy)
    if c.manual || (g.s.phase==2 && g.age>=43) || (g.s.phase==4 && g.age<17) {return}
    x,y:=front_focus()
    rate:=f32(1)
    if g.s.phase==2 {rate=smooth_step(f32(43-g.age)/11)}
    if g.s.phase==4 {rate=smooth_step(f32(g.age-16)/14)}
    c.x+=rate*clamp((x-c.x)*.084,-.067,.067)
    c.y+=rate*clamp((y-c.y)*.084,-.062,.062)

    // Frame the front, not the current initiative portrait. Widen before
    // losing a nearby detachment; hold the same lens across both dissolves.
    tight:=g.s.phase==2
    dx,dy:=bx,by
    if tight {dx*=.82; dy*=.84}
    for id in 1..<9 {
        t:=hex_of(id)
        if t<0 || (tight && !g.b.f[id].present && distance(t,g.s.location)>3) {continue}
        u,v:=map_position(id,1)
        dx=max(dx,abs(u-c.x)*2+1.65)
        dy=max(dy,abs(v-c.y)*2+1.86)
        if g.s.phase==1 {
            company:=&g.c[id]
            if company.step>=company.length {continue}
            dest:=company.route[company.length-1]
            look:=.62*smooth_step(1-f32(company.start-g.age)/32)
            dx=max(dx,abs(u+(tile_x(dest)-u)*look-c.x)*2+1.65)
            dy=max(dy,abs(v+(tile_y(dest)-v)*look-c.y)*2+1.86)
        }
    }
    dx=min(dx,bx*1.32)
    dy=min(dy,by*1.32)
    write_span(0,sx+rate*clamp((dx-sx)*.073,-.044,.065))
    write_span(1,sy+rate*clamp((dy-sy)*.073,-.038,.058))
}
map_command :: proc(code:int,x,y:f32)->bool {
    if g.s.panel!=0 || g.s.phase==3 {return false}
    c:=&g.cam
    w,h:=view_width>0 ? view_width : f32(360),view_height>0 ? view_height : f32(215)
    scale:=map_scale(w,h)
    switch code {

    case 20:
        c.x+=c.pan_x
        c.y+=c.pan_y
        if g.s.phase==0 {
            c.x=(tile_x(g.goals[0])+tile_x(g.goals[1]))*.5
            c.y=(tile_y(g.goals[0])+tile_y(g.goals[1]))*.5
        }
        c.old_x,c.old_y=c.x,c.y
        c.pan_x,c.pan_y=0,0
        c.manual=false
        c.selected=-1
    case 21:
        c.manual=true
        c.pan_x=clamp(c.pan_x-x/scale,-c.x,39.5-c.x)

        c.pan_y=clamp(c.pan_y-y/scale,-c.y,23.4-c.y)
    case 22:
        cx,cy:=map_center(1)
        tx,ty:=cx+(x-w*.5)/scale,cy+(y-h*.5)/scale
        row:=int(ty/.8660254+.5)
        best:=f32(.40)
        selected:=-1
        for j in max(0,row-1)..<min(28,row+2) {
            col:=int(tx-.5*f32(j&1)+.5)

            if col<0 || col>=40 {continue}
            t:=40*j+col
            dx,dy:=tile_x(t)-tx,tile_y(t)-ty
            if dx*dx+dy*dy<best {
                best=dx*dx+dy*dy
                selected=t
            }
        }
        if selected<0 {return false}
        c.selected=selected
        g.reserve[Scout_Byte]=1
        g.notice=0

    case 23:
        if x==0 {return false}
        c.zoom=clamp(c.zoom*(x>0 ? 1.16 : .862069),.45,3.5)
    case: return false
    }
    return true
}
initiative :: proc()->(int,int) {
    return g.leader,g.next
}
