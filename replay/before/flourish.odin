package game

import "core:math"

// The two branches keep different hems even when their wearer is at rest.
class_train :: proc(id:int,x,y,z,wind,drive,a:f32) {
    if id<1 || id>4 {return}
    job:=class_of(id)
    if job==0 {return}
    first:=job==1 || job==3 || job==4
    c:=livery(id)
    if id==3 {c=first ? 0xf78638 : 0x85d8ea}
    if id==4 {c=first ? 0xf7e7ba : 0x80c4a1}
    rim:=first ? Honey : Ivory
    u,v:=x-z*.09,y-z*.53
    lift:=.09*math.sin(wind*3.6+f32(id))+.19*drive
    if job==3 && (id==1 || id==2 || id==3) || (id==4 && (job==4 || job==6)) {
        wing(u,v,z*.49,-1,.36+lift,c,a*.87)
        return
    }
    if id==1 && !first {
        for j in 0..<2+int(job==6) {
            span:=z*(.18+.082*f32(j))
            q:=u-span
            tri(u,v,q,v-z*.18,q-z*.04,v+z*.25,0x462e28,a)
            tri(u,v,q,v-z*.15,q-z*.027,v+z*.21,c,a)
            line(q,v-z*.15,q-z*.027,v+z*.21,max(.8,z*.013),rim,a)
        }
        return
    }
    // Long narrow streamers for the mobile branch, a split stole for the other.
    count:=1+int(!first)+int(job>=3)
    for j in 0..<count {
        dx:=z*((first ? .50 : .34)+.04*f32(j))
        dy:=z*((first ? .06 : .29)+.088*f32(j)-lift)
        tri(u,v,u-dx,v+dy,u-z*.14,v+z*.18,0x352824,a)
        tri(u,v,u-dx*.96,v+dy,u-z*.13,v+z*.15,c,a*.92)
        line(u,v,u-dx*.96,v+dy,max(.7,z*.009),rim,a*.91)
    }
}

// A footprint is tied to displacement rather than to an idle time oscillator.
footwork :: proc(v:Stage,id:int,x,y,z,a:f32) {
    f:=&g.b.f[id]
    if v.reduced || g.b.mourning!=0 {return}
    dx,dy:=(f.x-f.old_x)*v.sx,(f.y-f.old_y)*v.sy
    speed:=math.sqrt(dx*dx+dy*dy)
    if speed<1.45 {return}
    side:=dx<0 ? f32(-1) : f32(1)
    wet:=g.s.mission==1
    tint:=wet ? 0xc6e9e8 : 0xe7bf82
    length:=min(z*.33,speed*1.4)
    k:=clamp(speed/12,.14,.82)*a
    for j in 0..<2 {
        t:=f32(j)*.49+.35
        u:=x-side*(z*.09+length*t)
        w:=y-z*(.015+.027*f32(j))
        oval(u,w,z*(.073+.046*t),z*.022,tint,k*(1-t*.45))
        if wet {line(u,w,u-side*z*.07,w-z*.055,max(.65,z*.009),Ivory,k)}
    }
}

// A tapered metal edge. The centre is the actual contact, the two tips
// retreat along the incoming tangent instead of orbiting the victim.
steel_arc :: proc(x,y,nx,ny,r,depth,width:f32,c:int,a:f32) {
    if a<=0 {return}
    px,py:=x-nx*depth+ny*r,y-ny*depth-nx*r
    for j in 1..<11 {
        t:=f32(j)*.2-1
        bend:=depth*t*t
        u,v:=x-nx*bend-ny*r*t,y-ny*bend+nx*r*t
        k:=max(.12,1-abs(t-.1))
        line(px,py,u,v,max(.7,width*k),c,a)
        line(px,py,u,v,max(.55,width*k*.31),Ivory,a*.96)
        px,py=u,v
    }
}

// Warm reflected light on the ground and armour, never a face wash.
spill :: proc(v:Stage,x,y,z:f32,c:int,a:f32) {
    if a<=.015 {return}
    feet:=min(v.h-z*.042,y+z*.47)
    glow(x,feet,z*.69,z*.118,c,a*.29)
    for id in 1..<9 {
        f:=&g.b.f[id]
        if !f.present || f.hp<=0 {continue}
        bx,by:=v.feet[id][0],v.feet[id][1]
        gap:=abs(bx-x)+abs(by-z*.37-y)
        if gap>z*1.15 {continue}
        t:=(1-gap/(z*1.15))*a
        glow(bx,by-z*.31,z*.30,z*.29,0xffbd68,t*.34)
        line(bx-z*.19,by-z*.16,bx-z*.09,by-z*.25,max(.8,z*.012),Ivory,t*.47)
    }
}

// The core splits into lifted tongues or angular hail, then exposes the pose.
blossom :: proc(x,y,r,dt,a:f32,c:int,ice:bool) {
    if dt>=13 {return}
    heat:=1-smooth_step((dt-2)/11)
    for j in 0..<5 {
        t:=f32(j-2)*.5
        u:=x+t*r*(.31+dt*.038)
        v:=y+r*(.14+.08*abs(t))
        extent:=r*(.72+.27*f32(j%2))*(.6+.47*heat)
        tx:=u+t*r*.26+r*.10*math.sin(dt*.34+f32(j))
        tri(u-r*.20,v,tx,v-extent,u+r*.21,v,c,a*heat*.88)
        tri(u-r*.10,v,tx,v-extent*(ice ? .87 : .61),u+r*.11,v,ice ? Ivory : 0xffd566,a*heat)
    }
    glow(x,y,r*.89,r*.73,c,a*heat*.60)
    oval(x,y,r*.30*heat,r*.23*heat,Ivory,a*heat*.94)
}
