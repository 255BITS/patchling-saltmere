package game

import "core:math"

chime_lane :: proc(l:^Lane)->bool {
    id:=captain(l.source)
    return id==4 || id==8
}

// The coil starts at the waist and winds into the same point as the core.
coil_cast :: proc(v:Stage,l:^Lane,x,y,r,q:f32,c:int) {
    if q<=0 {return}
    side:=f32(faction(l.source))
    if !v.reduced {
        px,py:=x,y
        for j in 0..<10 {
            f:=f32(j)/9
            angle:=f*5.1+q*3.8
            d:=r*(1-f)*(1.97-1.36*q)
            u:=x+side*d*(math.cos(angle)-.94)
            p:=y+d*(.49+math.sin(angle)*.61)
            if j>0 {
                line(px,py,u,p,max(.8,r*(.025+.11*f)),c,q*(.27+.57*f))
                if j>5 {line(px,py,u,p,max(.6,r*.039),Ivory,q*.83)}
            }
            px,py=u,p
        }
    }
    if !chime_lane(l) && l.kind==1 {
        glow(x,y,r*(1.46-.58*q),r*(1.24-.43*q),c,.56*q)
        oval(x,y,r*.36*q,r*.32*q,l.slow ? 0xd2fcff : 0xffbc4a,.92*q)
    }
}

// Ornament follows the actual velocity and tail of the one simulated core.
burning_core :: proc(v:Stage,l:^Lane,f:Flight,dx,dy,tail,t,a:f32,c:int,major:bool) {
    x,y:=f.x,f.y
    r:=f.radius*(.98+.32*f.energy)
    cold:=l.slow || (captain(l.source)==3 && l.job==6)
    bell:=chime_lane(l)
    if major {spill(v,x,y,v.cel,c,f.energy*.84)}
    glow(x,y,r*4.1,r*3.65,c,a*f.energy*.82)
    u,p:=x-dx*tail,y-dy*tail
    tri(u,p,x-dy*r,y+dx*r,x+dy*r,y-dx*r,c,a*.78)
    tri(u+dx*tail*.28,p+dy*tail*.28,x-dy*r*.57,y+dx*r*.57,x+dy*r*.57,y-dx*r*.57,Ivory,a*.67)
    if bell {
        steel_arc(x,y,dx,dy,r*1.72,r*.94,max(.9,r*.31),c,a)
        if major {steel_arc(x-dx*r,y-dy*r,dx,dy,r*1.23,r*.68,max(.8,r*.14),Ivory,a*.8)}
    } else if cold {
        tri(x+dx*r*1.42,y+dy*r*1.42,x-dy*r,y+dx*r,x-dx*r*1.59,y-dy*r*1.59,0x8fd5e7,a)
        tri(x+dx*r*1.42,y+dy*r*1.42,x+dy*r,y-dx*r,x-dx*r*1.59,y-dy*r*1.59,0xd5fcff,a)
    } else {
        oval(x-dx*r*.31,y-dy*r*.31,r*1.28,r*1.12,0xf78132,a)
        oval(x,y,r*1.06,r*.97,0xffdb68,a)
    }
    oval(x+dx*r*.16,y+dy*r*.16,r*.65,r*.59,Ivory,a)
    if !major || v.reduced {return}
    for j in 1..<5 {
        k:=f32(j)
        along:=tail*(.14+.18*k)
        across:=r*(.55+.14*k)*math.sin(k*2.78+t*8+f.spin)
        hx,hy:=x-dx*along-dy*across,y-dy*along+dx*across
        z:=max(.67,r*(.45-.073*k))
        line(hx-dx*z*2.4,hy-dy*z*2.4,hx,hy,z,c,a*.76)
        oval(hx,hy,z,z*.79,j%2==0 ? Ivory : c,a*.87)
    }
}

// A bolt drives a narrow chip forward. A parry opens a fan back at the bow.
ink_shock :: proc(x,y,nx,ny,r:f32,c:int,a:f32,parry:bool) {
    count:=parry ? 5 : 3
    for j in 0..<count {
        slot:=j-count/2
        k:=f32(slot)
        bend:=parry ? .48*k : .34*k
        span:=r*((slot==0 ? 1.35 : .88)-.09*abs(k))
        vx,vy:=(-nx-ny*bend)*span,(-ny+nx*bend)*span
        vy=max(vy,-r*.61)
        wide:=slot==0 ? f32(.095) : f32(.057)
        dx,dy:=-vy*wide,vx*wide
        u,p:=x+vx,y+vy
        mx,my:=x+vx*.44,y+vy*.44
        tri(x+nx*r*.20,y+ny*r*.20,mx+dx*1.6,my+dy*1.6,u,p,0x432d24,a*.93)
        tri(x+nx*r*.14,y+ny*r*.14,mx-dx,my-dy,u,p,c,a)
        line(mx+dx*.51,my+dy*.51,x+nx*r*.18,y+ny*r*.18,max(.8,r*.049),Ivory,a)
    }
    glow(x,y,r*.51,r*.44,c,a*.9)
    oval(x,y,r*.106,r*.092,Ivory,a)
}

healing_bells :: proc(v:Stage,l:^Lane,x,y,r,dt,a:f32,c:int) {
    if v.reduced {return}
    for j in 0..<3 {
        t:=clamp(dt/(10+f32(j)*2),0,1)
        if t>=1 {continue}
        k:=f32(j-1)
        ex:=x+k*r*1.34
        ey:=y-r*(.55+.42*abs(k))
        pearl:=flight(3,l.key+137+j*47,x,y,ex,ey,t,l.strength,r)
        size:=max(.8,pearl.radius*.88)
        glow(pearl.x,pearl.y,size*3,size*2.6,c,a*(1-t)*.9)
        oval(pearl.x,pearl.y,size,size*.84,Ivory,a*(1-t))
    }
}
