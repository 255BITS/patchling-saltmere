package game

import "core:math"

force_tint :: proc(l:^Lane)->int {
    switch l.kind {
    case 0:
        if captain(l.source)==5 {return 0xffda63}
        if l.source==2 && l.job==6 {return 0xb9fff1}
        if l.source==2 && l.job==5 {return 0xffb44a}
        return l.burn ? 0xff8139 : 0xa5f4ed
    case 1:
        if l.slow || (captain(l.source)==3 && l.job==6) {return 0x9ceaff}
        if captain(l.source)==4 || captain(l.source)==8 {return 0xffdf86}
        return 0xff752d
    case 2:
        if captain(l.source)==6 {return 0x9bd9ff}
        if captain(l.source)==7 {return 0xffa653}
        return faction(l.source)>0 ? 0xa7edff : 0xffbe8e
    }
    return l.heal>0 ? 0x92ffd0 : 0xffdf84
}

// Each lane has one affine registration from the physics plane to the
// painted grip and breastplate. The same transform applies to both samples.
Stream_Frame :: struct {
    ax,ay,bx,by,size:f32,
    du,dv,wx,wy:f32,
}

stream_frame :: proc(v:Stage,l:^Lane)->Stream_Frame {
    z:=stage_size(v,l.source,f32(l.launch))
    target_size:=stage_size(v,l.target,f32(g.b.meet))
    height:=l.target>=10 ? f32(82) : f32(132)
    ax,ay:=stage_release(v,l,z)
    bx,feet:=stage_foot(v,l.target,l.tx,l.ty+height*.48)
    chest:=f32(.455)
    if l.kind==0 && l.ty>l.sy {chest-=.035}
    by:=feet-target_size*chest
    if l.block>0 || l.intended!=l.target {bx+=f32(faction(l.target))*target_size*.13}
    dx,dy:=l.tx-l.sx,l.ty-l.sy
    inv:=1/max(1,dx*dx+dy*dy)
    return Stream_Frame{
        ax=ax,ay=ay,bx=bx,by=by,size=z,
        du=dx*inv,dv=dy*inv,
        wx=bx-ax-dx*v.sx,wy=by-ay-dy*v.sy,
    }
}

tip_screen :: proc(v:Stage,l:^Lane,p:Stream_Frame,x,y:f32)->(f32,f32) {
    dx,dy:=x-l.sx,y-l.sy
    along:=dx*p.du+dy*p.dv
    return p.ax+dx*v.sx+along*p.wx,p.ay+dy*v.sy+along*p.wy
}

gather_force :: proc(v:Stage,l:^Lane,p:Stream_Frame,c:int,major:bool,remaining:f32) {
    x,y:=p.ax,p.ay
    side:=f32(faction(l.source))
    r:=p.size*(major ? .18 : .12)
    q:=smooth_step(1-remaining/17)
    if l.kind==0 {
        s:=&g.b.f[l.source]
        u,h:=body_position(l.source,v.alpha)
        x+=(u-s.home_x)*v.sx
        y+=(h-s.home_y)*v.sy
    }
    switch l.kind {
    case 0:
        if l.source==5 && l.power>=6 {
            span:=r*(1.58-.74*q)
            beak:=r*(.57-.51*q)
            wing(x,y-r*.08,span,-side,.68-.44*q,Honey,q*.87)
            wing(x,y+r*.09,span*.77,-side,-.46+.28*q,0xffae38,q*.83)
            tri(x,y-beak,x+side*r*.51,y,x,y-r*.05,Ivory,q)
            tri(x,y+beak,x+side*r*.51,y,x,y+r*.05,Honey,q)
        }
        glint:=q*q
        glow(x,y,r*.58,r*.46,c,glint*.82)
        oval(x,y,r*.085,r*.065,Ivory,glint)
    case 1,3:
        if l.source==8 || l.source==4 {
            ring:=r*(1.4-.9*q)
            iris(x,y,ring,ring*.44,-2.8+q,5.3,max(.9,r*.067),c,q*.85)
            iris(x,y+r*.16,ring*.72,ring*.30,.2-q,4.9,max(.8,r*.04),Ivory,q*.72)
        }
        if major {
            spill(v,x,y,p.size,c,q)
            coil_cast(v,l,x,y,r,q,c)
        }
        glow(x,y,r*(1.3-q*.48),r*(1.3-q*.48),c,q*.71)
        oval(x,y,r*.21*q,r*.18*q,Ivory,q*.88)
    case 2:
        if l.source==7 {x-=side*p.size*.28}
        if l.source==1 && !mounted(1) {y-=p.size*.16}
        iris(x,y,r*.76,r*.62,-2.1+q,.98,max(1,r*.09),Ivory,q*.74)
    }
}

hot_bolt :: proc(x,y,dx,dy,r,d:f32,c:int,a:f32) {
    bx,by:=x-dx*d,y-dy*d
    // One feathered shaft, drawn entirely behind the swept incandescent tip.
    line(bx,by,x,y,max(1.7,r*.68),0x482b21,a)
    line(bx,by,x,y,max(1.2,r*.43),c,a*.86)
    line(bx,by,x,y,max(1,r*.28),Ivory,a)
    tri(x,y,x-dx*2.6*r-dy*r,y-dy*2.6*r+dx*r,x-dx*2.6*r+dy*r,y-dy*2.6*r-dx*r,c,a)
    tri(x,y,x-dx*2*r,y-dy*2*r,x-dx*2.7*r+dy*r*.7,y-dy*2.7*r-dx*r*.7,Ivory,a)
    for j in 0..<2 {
        s:=f32(j*2-1)
        tri(bx,by,bx+dx*r*2.3,by+dy*r*2.3,bx+dy*r*s,by-dx*r*s,c,a)
    }
    glow(x,y,r*3.2,r*2.8,c,a*.86)
    oval(x-dx*r*.38,y-dy*r*.38,r*.42,r*.36,Ivory,a)
}

paint_stream :: proc(v:Stage,i:int) {
    l:=&g.b.lanes[i]
    if l.miss {return}
    waiting:=!l.active && !l.done
    remaining:=f32(l.launch)-v.now
    if waiting && (remaining<0 || remaining>=17) {return}
    if waiting && l.kind==0 && g.b.f[l.source].lane!=i && remaining>2 {return}
    after:=l.done && g.b.age>l.impact
    if after && (v.now-f32(l.impact)>=20 || (l.kind==3 && l.amount==0)) {return}
    major:=i==g.b.lead || l.source<10 || l.block>0
    p:=stream_frame(v,l)
    c:=force_tint(l)
    if waiting {
        gather_force(v,l,p,c,major,remaining)
        return
    }
    u,q:=l.a.x,l.a.y
    if !l.done {u,q,_,_=lane_tip(i,v.alpha)}
    x,y:=tip_screen(v,l,p,u,q)
    px,py:=tip_screen(v,l,p,l.old_a.x,l.old_a.y)
    if after {
        impact_art(v,i,x,y,px,py,c)
        return
    }
    t:=clamp((v.now-f32(l.launch))/f32(max(1,l.duration)),0,1)
    f:=flight(l.kind,l.key,p.ax,p.ay,p.bx,p.by,t,l.strength,p.size)
    f.x,f.y=x,y
    intensity:=major ? f32(.91) : f32(.54)
    if i==g.b.lead {intensity=1}
    f.radius=clamp(f.radius*.78,major ? 2.25 : 1.25,p.size*.079)
    trail(l.source,l.target,l.kind,f,px,py,c,intensity)
    if major && !l.done && t<.19 && l.kind!=2 && !v.reduced {
        flash:=(1-t/.19)*f.energy
        glow(p.ax,p.ay,p.size*.086,p.size*.067,c,flash*.76)
    }
    if l.done {
        impact_art(v,i,x,y,px,py,c)
        return
    }
    dx,dy:=tip_screen(v,l,p,l.a.x,l.a.y)
    dx,dy=dx-px,dy-py
    speed:=max(.001,math.sqrt(dx*dx+dy*dy))
    dx,dy=dx/speed,dy/speed
    r:=f.radius
    d:=min(p.size*.43,max(1,t*f32(l.duration))*speed)
    tail:=min(d,speed*f.tail*f32(l.duration))
    switch l.kind {
    case 0:
        shaft:=p.size*(l.source==5 ? .38 : .42)
        shaft*=1-.25*abs(dy)
        shaft=min(shaft,p.size*.17+math.sqrt((x-p.ax)*(x-p.ax)+(y-p.ay)*(y-p.ay)))
        hot_bolt(x,y,dx,dy,max(1.55,r*.61),shaft,c,intensity)
    case 1:
        burning_core(v,l,f,dx,dy,tail,t,intensity,c,major)
    case 2:
        if l.source==6 {
            // A narrow wake behind the painted point, not another pike.
            steel_arc(x,y,dx,dy,r*1.35,min(tail,r*3.4),r*.46,c,intensity)
        } else if l.source==7 {
            steel_arc(x,y,dx,dy,r*(3.1+f.spin*.4),min(tail,r*1.65),r*.83,c,intensity)
        } else {
            steel_arc(x,y,dx,dy,r*(2.3+f.spin*.51),min(tail,r*2.3),r*.65,c,intensity*.87)
        }
    case 3:
        if major && l.heal>0 {spill(v,x,y,p.size,c,.54)}
        iris(x,y,r*1.24,r*.76,t*6,4.83,max(.8,r*.21),c,intensity)
        oval(x,y,r*.49,r*.49,Ivory,intensity)
        glow(x,y,r*2.3,r*2.3,c,intensity*.42)
    }
}

impact_art :: proc(v:Stage,i:int,x,y,px,py:f32,c:int) {
    l:=&g.b.lanes[i]
    dt:=v.now-f32(l.impact)
    if dt<0 || dt>=20 || l.miss {return}
    victim:=&g.b.f[l.target]
    lethal:=victim.hp<=0 && victim.killer==l.source && l.amount>0 && l.target<=4 &&
            g.s.hero[l.target-1].dead!=0
    focus:=i==g.b.lead || lethal || l.block>0 || (l.intended!=l.target && l.source<10)
    major:=focus || l.source<10
    life:=focus ? f32(17) : (major ? f32(13) : f32(8))
    a:=1-smooth_step((dt-3)/life)
    if !focus {a*=major ? .65 : .36}
    if a<=.01 {return}
    if g.b.deaths>g.b.shown && !lethal {a*=.57}
    if l.kind==3 {
        if l.amount==0 {return}
        k:=smooth_step(dt/16)
        r:=v.cel*(major ? .15 : .072)
        if l.heal>0 && int(g.reserve[Hit_Share_Byte+i])>1 {
            iris(x,y-r*k,r*(.55+k),r*.36,0,6.283,max(.9,r*.059),c,a)
            glow(x,y+r*.35,r*1.45,r*1.09,c,a*.42)
            if major {healing_bells(v,l,x,y,r,dt,a,c)}
        } else {
            side:=f32(faction(l.target))
            steel_arc(x+side*r*.22,y,-side,0,r*(.59+k*.47),r*.24,max(.8,r*.11),c,a*.84)
        }
        return
    }

    blocked:=int(g.reserve[Hit_Share_Byte+i])-1
    glass:=int(g.reserve[Ward_Share_Byte+i])
    stopped:=blocked>0 && (l.block>0 || l.amount==0 || glass>0)
    energy:=clamp(.54+l.hit.j*.024,.58,1.38)
    r:=v.cel*(focus ? .236 : (major ? .135 : .066))*(.68+.32*l.guide.energy)*energy
    if lethal {r*=1.25}
    if l.amount==0 && !focus {r*=.72}
    peak:=1-smooth_step((dt-2)/(stopped ? f32(7) : f32(4)))
    if v.reduced {peak*=.68}
    dx,dy:=x-px,y-py
    speed:=math.sqrt(dx*dx+dy*dy)
    nx,ny:=-l.hit.nx,-l.hit.ny
    if speed>.001 {nx,ny=dx/speed,dy/speed}
    tint:=stopped ? (glass>0 ? 0xa0edff : 0xffdf95) : c
    if peak>0 {
        glow(x,y,r*1.24,r*.83,tint,a*peak*.74)
    }
    if stopped {
        bend:=r*(.24+.32*peak)
        steel_arc(x,y,nx,ny,r*(.79+dt*.019),bend,max(1,r*.16),tint,a)
        if glass>0 {steel_arc(x-nx*r*.13,y-ny*r*.13,nx,ny,r*.81,bend,r*.063,Ivory,a*.79)}
        if l.block>0 && peak>0 {wing(x,y,r*.91,-nx,.50,tint,a*peak*.86)}
        if focus && peak>0 {ink_shock(x,y,nx,ny,r,tint,a*peak,true)}
    } else if l.kind==0 && peak>0 {
        ink_shock(x,y,nx,ny,r*(.68+.32*peak),c,a*peak,false)
    } else if l.kind==1 {
        if major {spill(v,x,y,v.cel,c,a*.82)}
        if chime_lane(l) {
            wave:=r*(.36+smooth_step(dt/12))
            iris(x,y,wave,wave*.67,-2.6,5.6,max(.9,r*.09),c,a)
            iris(x,y,wave*.68,wave*.46,.1,5.1,max(.8,r*.043),Ivory,a*.86)
        } else {blossom(x,y,r,dt,a,c,l.slow || l.job==6)}
    } else if peak>0 {
        if l.source==6 {
            steel_arc(x,y,nx,ny,r*.52,r*.78,max(1,r*.13),c,a*peak)
            steel_arc(x-nx*r*.19,y-ny*r*.19,nx,ny,r*.37,r*.65,max(.8,r*.07),Ivory,a*peak)
        } else if l.source==7 {
            steel_arc(x,y,nx,ny,r*(1.12+.22*peak),r*.34,max(1,r*.21),c,a*peak)
        } else {
            steel_arc(x,y,nx,ny,r*(.75+.28*peak),r*.50,max(1,r*.17),c,a*peak)
        }
        glow(x,y+r*.83,r*1.25,r*.23,c,a*peak*.43)
    }
    if v.reduced || dt>=18 || a<=.025 {return}
    count:=focus ? 8 : (major ? 4 : 1)
    ash:=l.kind==1 && !stopped && !chime_lane(l) && !l.slow && l.job!=6
    for j in 0..<count {
        age:=clamp(dt/((ash ? f32(11) : f32(8))+f32(j%4)*2.3),0,1)
        if age>=1 {continue}
        k:=f32(j)
        angle:=k*2.399+f32(l.key%23)*.11
        reach:=r*(.78+f32(j%3)*.37)
        along:=stopped ? -abs(math.cos(angle)) : .42+math.cos(angle)*.65
        across:=math.sin(angle)
        ex:=x+(nx*along-ny*across)*reach
        ey:=y+(ny*along+nx*across)*reach*.69+r*.51
        if ash {ey+=r*(.67+.23*f32(j%3))}
        shard:=flight(l.kind,l.key+991+j*43,x,y,ex,ey,age,l.strength,r)
        length:=max(.01,math.sqrt(shard.dx*shard.dx+shard.dy*shard.dy))
        span:=r*(stopped ? .44 : (l.kind==1 ? .15 : .26))*(1-age)
        u,q:=shard.dx/length*span,shard.dy/length*span
        fade:=a*(1-age)
        if ash {glow(shard.x,shard.y,r*.17,r*.14,tint,fade*.79)}
        line(shard.x-u,shard.y-q,shard.x,shard.y,max(.7,shard.radius*.49),tint,fade)
        if major {oval(shard.x,shard.y,max(.6,shard.radius*.34),max(.6,shard.radius*.34),Ivory,fade)}
    }
}
