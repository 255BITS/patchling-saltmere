package game

import "core:math"

// The map holds its last composition across the approach cut, then
// releases the same patch of light only after the return dissolve.
contact_blend :: proc(a:Atlas)->f32 {
    t:=f32(g.age)+a.sub
    if g.s.phase==2 {return smooth_step((t-6)/32)}
    if g.s.phase==4 {return 1-smooth_step((t-17)/29)}
    return 0
}

// The two field colours share their hem, wind and location across the cut.
// A missing company leaves an empty side on the return.
front_colours :: proc(w,h,clock,amount:f32) {
    rail:=clamp(w*.116,76,123)
    pair:=[2]int{g.ally,g.foe}
    for id in pair {
        if id<1 || hex_of(id)<0 {continue}
        side:=f32(faction(id))
        x:=w*.5-side*(w*.5-rail*.85)
        wave:=math.sin(clock*3+f32(id)*.68)
        mast:=min(h*.212,w*.105)
        y:=h*.53+mast*.23*(1-amount)
        standard(x,y,mast,side,wave,livery(id),.68*amount)
    }
}

// A range warning, not a prediction of who will intercept the first hit.
approach_pair :: proc()->(int,int) {
    if can_reach(g.foe,g.ally) && (g.b.queue[0]!=g.ally || !can_reach(g.ally,g.foe)) {
        return g.foe,g.ally
    }
    return g.ally,g.foe
}

// Bend the field annotation away from the nearest intervening company.
// The actual line of sight and the two occupied endpoints never change.
threat_ribbon :: proc(a:Atlas,source,target:int,c:int) {
    x,y:=chart(a,hex_of(source))
    u,v:=chart(a,hex_of(target))
    s:=a.s
    if !field_rect(a,min(x,u)-s,min(y,v)-s,max(x,u)+s,max(y,v)+s) {return}
    dx,dy:=u-x,v-y
    length:=max(1,math.sqrt(dx*dx+dy*dy))
    nx,ny:=-dy/length,dx/length
    bend:=ny>0 ? f32(-1) : f32(1)
    clearance:=s
    for id in 1..<9 {
        if id==source || id==target || hex_of(id)<0 {continue}
        p,q:=chart(a,hex_of(id))
        k:=((p-x)*dx+(q-y)*dy)/(length*length)
        if k<=.12 || k>=.88 {continue}
        h:=(p-x)*nx+(q-y-s*.18)*ny
        if abs(h)>=clearance {continue}
        if abs(h)>.01 {bend=h>0 ? -1 : 1}
        clearance=abs(h)
    }
    bend*=min(length*.36,s*(.27+.47*clamp(1-clearance/s,0,1)))
    width:=max(1.6,s*.039)
    p,q:=x,y-s*.12
    for j in 1..<9 {
        k:=f32(j)*.125
        lift:=4*k*(1-k)*bend
        xx,yy:=x+dx*k+nx*lift,y+dy*k+ny*lift-s*.12
        field_stroke(a,p,q,xx,yy,width*2.13,Ink,.76)
        field_stroke(a,p,q,xx,yy,width,c,.98)
        p,q=xx,yy
    }
    mx,my:=(x+u)*.5+nx*bend,(y+v)*.5+ny*bend-s*.12
    r:=min(length*.14,max(4,s*.107))
    bx,by:=mx-ny*r*.73,my+nx*r*.73
    tri(mx+ny*r,my-nx*r,bx+nx*r*.66,by+ny*r*.66,
        bx-nx*r*.66,by-ny*r*.66,c,1)
    line(bx,by,mx+ny*r*.57,my-nx*r*.57,max(.7,width*.36),Ivory,.98)
}

meeting_marks :: proc(a:Atlas) {
    source,target:=approach_pair()
    x,y:=chart(a,hex_of(source))
    u,v:=chart(a,hex_of(target))
    s:=a.s
    for id in 1..<9 {
        if !g.b.f[id].present || id==source || id==target || hex_of(id)<0 {continue}
        p,q:=chart(a,hex_of(id))
        if field_rect(a,p-s*.42,q,p+s*.42,q+s*.30) {oval(p,q+s*.15,s*.42,s*.143,side_color(faction(id)),.57)}
        if id>4 {continue}
        guard:=id==1 && guard_link(g.ally)
        heal:=id==4 && distance(hex_of(id),hex_of(g.ally))<=reach(id)
        if !guard && !heal {continue}
        tx,ty:=chart(a,hex_of(g.ally))
        pin:=guard && accessory(1)==1 && distance(hex_of(1),hex_of(g.ally))==guard_range()
        c:=pin ? Honey : (guard ? Ivory : 0xa6edb8)
        trail_arrow(a,p,q,tx,ty,max(1.1,s*.025),c,.76,0)
    }
    visible:=field_rect(a,u-s,v-s,u+s,v+s)
    if visible {glow(u,v,s*.95,s*.78,Honey,.27)}
    threat_ribbon(a,source,target,Honey)
    if field_rect(a,x-s,y-s,x+s,y+s) {
        hex_border(a,x,y,s,max(1.6,s*.034),side_color(faction(source)),1)
    }
    if visible {
        hex_border(a,u,v,s,max(1.7,s*.043),side_color(faction(target)),1)
        hex_border(a,u,v,s*.91,max(.8,s*.014),Honey,.91)
    }
}
