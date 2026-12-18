package game

import "core:math"

Ivory :: 0xfff2cf
Honey :: 0xffce66
Ink :: 0x14213a

livery :: proc(id:int)->int {
    colors:=[9]int{0xef6044,0xffbe3e,0x54e4d5,0xbae68e,0xff9842,0x82b7ff,0xf16b68,0xffdf9d,0xc5b9a4}
    return colors[clamp(captain(id)-1,0,8)]
}

// The commissioned duels and mounts all face east. A mount replaces the
// whole drawing, never the officer's physical identity or company sheet.
officer_cel :: proc(id,pose:int,x,y,z,facing,a:f32) {
    if id==9 {
        rival(id,pose,x,y,z,a)
        return
    }
    if id<1 || id>8 {return}
    art:=400+id
    if id==1 && mounted(id) {art=451}
    if id==2 && mounted(id) {art=452}
    pic(art,x-z*.5,y-z*.94,z*facing,z,a,pose)
}

side_color :: proc(side:int)->int {return side>0 ? 0x67eddf : 0xff936f}

iris :: proc(x,y,rx,ry,start,sweep,width:f32,rgb:int,a:f32=1) {
    if a<=0 || sweep==0 {return}
    dx,dy:=math.cos(start),math.sin(start)
    cs,sn:=math.cos(sweep/16),math.sin(sweep/16)
    u,v:=x+rx*dx,y+ry*dy
    // Join adjacent chords only when their midpoint deviation is subpixel.
    // Retain the original samples along the curved ends of a narrow ellipse.
    tolerance:=min(.16,width*.16)
    for j in 0..<8 {
        dx,dy=dx*cs-dy*sn,dx*sn+dy*cs
        p,q:=x+rx*dx,y+ry*dy
        dx,dy=dx*cs-dy*sn,dx*sn+dy*cs
        m,n:=x+rx*dx,y+ry*dy
        ex,ey:=p-(u+m)*.5,q-(v+n)*.5
        if ex*ex+ey*ey>tolerance*tolerance {
            line(u,v,p,q,width,rgb,a)
            u,v=p,q
        }
        line(u,v,m,n,width,rgb,a)
        u,v=m,n
    }
}

wing :: proc(x,y,length,side,fold:f32,rgb:int,a:f32) {
    if a<=0 {return}
    for i in 0..<5 {
        d:=f32(i)*.18
        reach:=length*(1-d*.75)
        tri(x,y,x+side*reach,y-reach*(fold+d*.34),x+side*reach*.65,y-reach*(fold+d*.25)+length*.12,rgb,a)
        tri(x,y,x+side*reach*.8,y-reach*(fold+d*.34),x+side*reach*.63,y-reach*(fold+d*.25)+length*.05,Ivory,a*.7)
    }
}

standard :: proc(x,y,z,side,wave:f32,rgb:int,a:f32=1) {
    line(x,y,x,y-z,max(1,z*.065),0x382e32,a)
    line(x-z*.025,y,x-z*.025,y-z,max(.7,z*.018),Ivory,a)
    u,v:=x,y-z
    low:=v+z*.4
    for j in 1..<5 {
        f:=f32(j)*.25
        p:=x+side*z*.74*f
        q:=y-z+z*(.073*f+wave*f*.069+.035*math.sin(f*5+wave))
        hem:=q+z*(.4-f*.12)
        tri(u,v,p,q,u,low,rgb,a)
        tri(u,low,p,q,p,hem,rgb,a)
        if j==2 {tri(u,v,p,q,p,hem,Ink,a*.24)}
        line(u,v,p,q,max(.65,z*.025),Ivory,a*.9)
        u,v,low=p,q,hem
    }
    tri(u,v,u+side*z*.15,v-z*.035,u,low-z*.12,rgb,a)
    tri(u,low,u+side*z*.15,low+z*.045,u,v+z*.12,rgb,a)
    oval(x,y-z,z*.065,z*.065,Honey,a)
}

relic_flash :: proc(id:int,x,y,z:f32,lit:bool) {
    k:=accessory(id)
    if id>4 || k==0 {return}
    cell:=((id-1)%2)*3+k-1
    r:=z*(lit ? .145 : .093)
    if lit {glow(x,y,r*2.7,r*2.7,Honey,.84)}
    oval(x,y,r,r,Ink,.78)
    pic(551+(id-1)/2,x-r,y-r,r*2,r*2,1,cell)
}

company_sheet :: proc(owner:int)->int {
    if owner==2 || owner==5 {return 502}
    if owner==3 || owner==6 || owner==7 {return 503}
    return 501
}

sea_wind :: proc(w,h,clock:f32,reduced:bool) {
    if reduced {return}
    count:=g.s.mission==1 ? 24 : 9
    for i in 0..<count {
        k:=f32(i)
        speed:=.06+f32(i%4)*.022
        u:=k*.371+clock*speed
        v:=k*.239+clock*(g.s.mission==1 ? .65 : .046)
        x:=w*(1-(u-math.floor(u)))
        y:=h*(v-math.floor(v))
        if g.s.mission==1 {
            line(x,y,x-3,y+11,1,0xc2edff,.26)
        } else {
            r:=f32(2+i%4)
            lift:=math.sin(clock*2+k)*r
            tri(x-r,y,x+r,y+lift,x,y+2,0xffc15c,.72)
            line(x-r,y,x+r,y+lift,.7,0xffed9a,.65)
        }
    }
}
