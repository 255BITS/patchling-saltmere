package game

import "core:math"

// Only the perimeter is drawn. The interior stays clear for the terrain,
// companies and the actual incoming lines of fire.
sight_edge :: proc(a:Atlas,t:int) {
    id:=occupant(t)
    if id==0 {return}
    pin:=id==1 && accessory(1)!=1 && safe_menu()
    span:=id==1 ? guard_range() : reach(id)
    r:=span+int(pin)+1
    cx,cy:=chart(a,t)
    pad:=a.s*f32(r+1)
    if !field_rect(a,cx-pad,cy-pad,cx+pad,cy+pad) {return}
    row,col:=t/40,t%40
    left,right:=max(0,col-r),min(40,col+r+1)
    top,bottom:=max(0,row-r),min(28,row+r+1)
    footprint:[1120]u8
    for j in top..<bottom {
        for i in left..<right {
            q:=j*40+i
            if q==t {footprint[q]=1; continue}
            if id==1 {
                d:=distance(t,q)
                if d>=r || terrain_cost(q)==0 || !guard_path(t,q,d) {continue}
                footprint[q]=d>span ? 2 : 1
            } else if id==4 || id==8 {
                if distance(t,q)<r {footprint[q]=1}
            } else if can_reach_tile(id,q) {footprint[q]=1}
        }
    }
    c:=side_color(faction(id))
    if id==1 && accessory(1)==1 {c=Honey}
    corners:=[6][2]f32{
        {.5,-.2886751},{.5,.2886751},{0,.5773503},
        {-.5,.2886751},{-.5,-.2886751},{0,-.5773503},
    }
    for j in top..<bottom {
        for i in left..<right {
            q:=j*40+i
            kind:=footprint[q]
            if kind==0 {continue}
            x,y:=chart(a,q)
            if !field_rect(a,x-a.s*.54,y-a.s*.61,x+a.s*.54,y+a.s*.61) {continue}
            for d in 0..<6 {
                u:=neighbor(q,d)
                if u>=0 && footprint[u]!=0 && (kind==2 || footprint[u]==1) {continue}
                m,n:=corners[d]*a.s,corners[(d+1)%6]*a.s
                if kind==2 {
                    m,n=m*.78+n*.22,n*.78+m*.22
                    field_stroke(a,x+m[0],y+m[1],x+n[0],y+n[1],max(1.1,a.s*.022),Honey,.84)
                } else {
                    field_stroke(a,x+m[0],y+m[1],x+n[0],y+n[1],max(1.2,a.s*.026),c,.79)
                }
            }
        }
    }
}

line_screen :: proc()->bool {
    return g.s.setup==1 && hex_of(1)>=0 && hex_of(2)>=0 &&
           men(1)>0 && distance(hex_of(1),hex_of(2))<=2
}

// A ride must have a dry shortest approach. A dry destination on the
// opposite bank alone is not enough. Only mounted guards need this search.
dry_ride :: proc(a,b:int)->bool {
    if a<0 || b<0 || walk_cost(1,a)==0 || walk_cost(1,b)==0 {return false}
    d:=distance(a,b)
    if d<=1 {return true}
    for dir in 0..<6 {
        q:=neighbor(a,dir)
        if q>=0 && distance(q,b)==d-1 && dry_ride(q,b) {return true}
    }
    return false
}

guard_from :: proc(a,b:int)->bool {
    if a<0 || b<0 {return false}
    d:=distance(a,b)
    return d<=guard_range() && guard_path(a,b,d)
}

guard_path :: proc(a,b,d:int)->bool {
    if !mounted(1) {return true}
    if d>1 && can_reach_tile(6,b) {return false}
    return dry_ride(a,b)
}

// A prospective catch, not a promise that Bram will spend it.
guard_link :: proc(id:int)->bool {
    return id>=2 && id<=4 && guard_from(hex_of(1),hex_of(id))
}

trail_arrow :: proc(a:Atlas,x,y,u,v,width:f32,c:int,strength,head:f32) {
    // Both ends can be outside the viewport while the shaft crosses it.
    pad:=max(5,width*3)
    if !field_rect(a,min(x,u)-pad,min(y,v)-pad,max(x,u)+pad,max(y,v)+pad) {return}
    line(x,y,u,v,width*2.15,Ink,strength*.72)
    line(x,y,u,v,width,c,strength)
    if head<=0 {return}
    dx,dy:=u-x,v-y
    span:=max(.01,math.sqrt(dx*dx+dy*dy))
    dx,dy=dx/span,dy/span
    p,q:=x+(u-x)*head,y+(v-y)*head
    z:=min(span*.24,max(3.5,width*2.4))
    if !field_rect(a,p-z*1.3,q-z*1.3,p+z*1.3,q+z*1.3) {return}
    tri(p+dx*z,q+dy*z,p-dx*z-dy*z*.72,q-dy*z+dx*z*.72,p-dx*z+dy*z*.72,q-dy*z-dx*z*.72,c,strength)
    line(p-dx*z*.6,q-dy*z*.6,p+dx*z*.6,q+dy*z*.6,max(.7,width*.4),Ivory,strength)
}

field_links :: proc(a:Atlas,pick:int) {
    s:=a.s
    id:=occupant(pick)
    if id!=0 {sight_edge(a,pick)}
    if pick>=0 && id==0 {
        x,y:=chart(a,pick)
        for q in 5..<9 {
            if terrain_cost(pick)==0 || !can_reach_tile(q,pick) {continue}
            u,v:=chart(a,hex_of(q))
            trail_arrow(a,u,v,x,y,max(1.3,s*.032),side_color(-1),.91,.69)
        }
        return
    }
    for source in 1..<9 {
        t:=hex_of(source)
        if t<0 {continue}
        x,y:=chart(a,t)
        for target in 1..<9 {
            q:=hex_of(target)
            if q<0 || target==source {continue}
            if id!=0 && source!=id && target!=id {continue}
            u,v:=chart(a,q)
            pad:=s*.60+5
            if !field_rect(a,min(x,u)-pad,min(y,v)-pad,max(x,u)+pad,max(y,v)+pad) {continue}
            same:=faction(source)==faction(target)
            if same {
                guard:=source==1 && guard_link(target)
                show_heal:=id!=0 || (source==4 && g.s.mission==1 && g.s.phase==0)
                heal:=show_heal && (source==4 || source==8) && distance(t,q)<=reach(source)
                if !guard && !heal {continue}
                extended:=guard && accessory(1)==1 && distance(t,q)==guard_range()
                if id==0 && target!=2 && !extended && !heal {continue}
                if extended {
                    hex_border(a,u,v,s,max(1.4,s*.038),Honey,.94)
                    glow(u,v,s*.55,s*.36,Honey,.20)
                }
                trail_arrow(a,x,y,u,v,max(1.2,s*.035),extended ? Honey : (guard ? Ivory : 0x9ff3a8),.88,0)
                continue
            }
            if id==0 && source<=4 {continue}
            if !can_reach(source,target) {continue}
            c:=side_color(faction(source))
            danger:=source==5 && target==2 && distance(t,q)<=2
            if danger || id!=0 {hex_border(a,u,v,s,max(1.5,s*.031),c,.85)}
            if danger && g.s.phase==0 {
                threat_ribbon(a,source,target,c)
            } else {
                trail_arrow(a,x,y,u,v,max(1.15,s*.029),c,id!=0 ? .95 : .37,.63)
            }
        }
    }
}

march_tracks :: proc(a:Atlas,id:int,alpha:f32) {
    u:=&g.c[id]
    s:=a.s
    marching:=g.s.phase==1
    lead:=id==g.leader
    delay:=u.start-g.age
    if marching && delay>13 && !lead && id!=g.next {return}
    c:=side_color(faction(id))
    width:=max(1.3,s*(lead ? .045 : .031))
    origin:=march_origin(id)
    if u.length==0 {
        if marching && lead && hex_of(id)>=0 {
            x,y:=chart(a,hex_of(id))
            hex_border(a,x,y,s,width*.72,c,.87)
        }
        return
    }
    // The bootprints remain in the shot when the head of the file stops.
    strength:=marching ? f32(.43) : f32(.58)
    if g.s.phase==4 {strength*=1-smooth_step(f32(g.age)/55)}
    pending:=marching && u.step<u.length
    head_x,head_y:f32
    if pending {
        p,q:=a.grid.position[id][0],a.grid.position[id][1]
        head_x,head_y=a.ox+s*p,a.oy+s*q
    }
    if origin>=0 && strength>0 {
        x,y:=chart(a,origin)
        if field_rect(a,x-s*.21,y-s*.21,x+s*.21,y+s*.21) {
            r:=max(width*1.87,s*.071)
            oval(x,y,r,r,Ink,min(1,strength*1.5))
            oval(x,y,r*.75,r*.75,livery(id),min(1,strength*1.65))
            oval(x,y,r*.35,r*.35,Ink,strength)
        }
        for j in 0..<u.step {
            p,q:=chart(a,u.route[j])
            trail_arrow(a,x,y,p,q,width*.58,c,strength,0)
            x,y=p,q
        }
        if pending && u.arrive>u.depart {
            trail_arrow(a,x,y,head_x,head_y,width*.58,c,strength,0)
        }
    }
    if !pending {
        if marching && (lead || scout_hex()==u.tile) {
            x,y:=chart(a,u.route[u.length-1])
            hex_border(a,x,y,s,max(1.3,width*.72),c,.88)
        }
        return
    }
    x,y:=head_x,head_y
    light:=delay>0 ? f32(.49) : f32(.82)
    if id==g.next {light=.69}
    if lead {light=1}
    for j in u.step..<u.length {
        u1,v1:=chart(a,u.route[j])
        trail_arrow(a,x,y,u1,v1,width,c,light,.61)
        x,y=u1,v1
    }
    if !field_rect(a,x-s,y-s,x+s,y+s) {return}
    if lead {glow(x,y,s*.63,s*.49,Honey,.32)}
    hex_border(a,x,y,s,max(1.2,width*.73),c,light)
    oval(x,y,width*1.31,width*1.31,lead ? Ivory : c,light)
}
