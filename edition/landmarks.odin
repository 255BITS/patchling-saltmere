package game

import "core:math"

mill_wheel :: proc(x,y,r,clock:f32) {
    oval(x+r*.12,y+r*.20,r*1.13,r*.95,0x322921,.65)
    oval(x,y,r,r,0x54372b)
    iris(x,y,r*.88,r*.88,0,6.283,max(1,r*.16),0xbd7138)
    for j in 0..<6 {
        angle:=f32(j)*.5235988+clock*.34
        u,v:=r*math.cos(angle),r*math.sin(angle)
        line(x-u,y-v,x+u,y+v,max(.75,r*.106),0xe5b16b)
        line(x-u*.76,y-v*.76,x+u*.76,y+v*.76,max(.6,r*.042),0x825132)
        oval(x+u,y+v,r*.115,r*.09,0xf2c17c)
    }
    iris(x,y,r,r,-2.86,2.68,max(.8,r*.073),0xffda94,.94)
    oval(x,y,r*.23,r*.23,0x482d20)
    oval(x-r*.032,y-r*.055,r*.12,r*.12,0xe9ad55)
}

// The notch in the lip and the warm reflected rim face the inlet.
bronze_bell :: proc(x,y,r,clock:f32,broken:bool) {
    line(x-r*1.3,y+r*2.8,x-r*1.3,y-r*1.44,r*.22,0x543725)
    line(x-r*1.55,y-r*1.4,x+r*.64,y-r*1.4,r*.22,0x503325)
    line(x-r*1.55,y-r*1.48,x+r*.64,y-r*1.48,r*.066,0xe4a85d)
    if broken {
        line(x,y-r*1.4,x-r*.19,y-r*.63,r*.09,0x372a24)
        oval(x+r*.37,y+r*1.7,r*.89,r*.31,0x63442a)
        return
    }
    swing:=math.sin(clock*1.47)*r*.14
    u:=x+swing
    oval(u+swing,y+r*.94,r*.24,r*.31,0x4a3022)
    line(x,y-r*1.4,u,y-r*.72,r*.18,0x382920)
    oval(u,y,r*.84,r*1.04,0x4d3024)
    oval(u-r*.04,y-r*.06,r*.73,r*.94,0xb56b27)
    oval(u-r*.21,y-r*.12,r*.41,r*.76,0xe9a13b)
    oval(u,y+r*.72,r*1.14,r*.37,0x593323)
    oval(u-r*.04,y+r*.61,r*1.03,r*.23,0xe19832)
    line(u-r*.82,y+r*.48,u+r*.68,y+r*.48,r*.073,0xffdf8c)
    tri(u-r*.49,y+r*.98,u-r*.21,y+r*.39,u-r*.08,y+r*.98,0x583423)
}

landmark :: proc(a:Atlas,t:int) {
    x,y:=chart(a,t)
    s:=a.s
    // Include the raised pennant, suspended bell and full conquest light.
    pad:=s*2
    if !field_rect(a,x-pad,y-pad,x+pad,y+pad) {return}
    flag:=g.land[t].flag
    holder:=occupant(t)
    taken:=holder!=0
    broken:=taken && g.c[holder].pushed>0
    if g.s.mission==0 {
        flag=taken && !broken ? faction(holder) : 0
    }
    victory:=g.s.phase==5 && g.s.outcome>0
    color:=flag==0 ? Honey : side_color(flag)
    lift:=victory ? smooth_step(f32(g.age)/30) : f32(0)
    focus:=distance(t,g.s.location)<=3 ? contact_blend(a) : f32(0)
    if focus>0 {glow(x,y-s*.21,s*1.21,s*.93,0xffda87,focus*.26)}
    hex_border(a,x,y,s,max(2,s*.055),0x563c29,.72)
    hex_border(a,x,y,s,max(1.3,s*.027),color,.98)
    // The returning map shows the result before the provincial headline.
    // The broken standard and the exposed crossing remain in reduced mode.
    change:=g.s.phase==4 && goal_shift(t)
    rise:=f32(0)
    if change {
        rise=a.reduced ? 1 : smooth_step((f32(g.age)+a.sub-8)/21)
        tint:=g.s.mission==2 ? 0xff936f : color
        if rise>0 {
            hex_border(a,x,y,s*.91,max(1.2,s*.025),tint,.91*rise)
            glow(x,y-s*.17,s*.68,s*.48,tint,.18*rise)
        }
    }
    if g.s.mission==1 {
        r:=s*(taken ? .19 : .246)
        oval(x+s*.34,y+s*.14,r*1.14,r*.32,0x8accc6,.57)
        mill_wheel(x+s*.34,y-s*.032,r,a.clock)
    } else {
        abbey:=g.s.mission==2
        r:=s*(abbey ? .161 : .129)
        if !abbey {landing_net(x,y,s)}
        bx,by:=x+s*.34,y-s*(abbey ? .65 : .54)
        bronze_bell(bx,by,r,a.clock,abbey && g.bell<=0)
        if abbey && g.bell>0 && g.bell<10 {
            line(bx+r*.38,by-r*.74,bx+r*.12,by-r*.24,max(.8,r*.11),0x4e3428,.96)
            line(bx+r*.12,by-r*.24,bx+r*.46,by+r*.12,max(.8,r*.11),0x4e3428,.96)
            if g.bell<=5 {line(bx+r*.46,by+r*.12,bx+r*.20,by+r*.62,max(.8,r*.12),0x4e3428,.96)}
        }
    }
    if victory {glow(x,y-s*.32,s*1.5,s*1.35,Honey,.45*lift)}
    mast:=s*(.54+.39*lift+.08*focus+.17*rise)
    pole,side:=x-s*.36,f32(-1)
    if taken && (g.s.phase==4 || g.s.phase==5) {
        side=f32(faction(holder))
        pole=x+side*s*.39
    }
    if broken && !victory {mast=s*.25}
    if broken && g.s.mission==0 {
        line(pole,y-s*.13,pole+side*s*.15,y-s*.26,max(1,s*.033),0x583c30,.96)
        tri(pole+side*s*.15,y-s*.26,pole+side*s*.31,y-s*.13,pole+side*s*.14,y-s*.10,Honey,.83)
    } else {standard(pole,y-s*.13,mast,side,math.sin(a.clock*3),color)}
}
