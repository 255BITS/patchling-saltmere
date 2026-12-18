package game

// Local ink coordinates run from the rear boot toward the weapon, upwards.
Brush :: struct {x,y,k:f32,flat:bool,a:f32}
ink_point :: proc(b:Brush,u,v:f32)->(f32,f32) {
    if b.flat {return b.x+(45-v)*b.k,b.y-(17+u*.30)*b.k}
    return b.x-u*b.k,b.y-v*b.k
}
stroke :: proc(b:Brush,x,y,u,v,width:f32,c:int) {
    x0,y0:=ink_point(b,x,y)
    x1,y1:=ink_point(b,u,v)
    line(x0,y0,x1,y1,max(.65,width*b.k),c,b.a)
}
facet :: proc(b:Brush,x,y,u,v,p,q:f32,c:int) {
    x0,y0:=ink_point(b,x,y)
    x1,y1:=ink_point(b,u,v)
    x2,y2:=ink_point(b,p,q)
    tri(x0,y0,x1,y1,x2,y2,c,b.a)
}
bead :: proc(b:Brush,x,y,rx,ry:f32,c:int) {
    u,v:=ink_point(b,x,y)
    oval(u,v,rx*b.k,ry*b.k,c,b.a)
}

rival :: proc(id,pose:int,x,y,z,a:f32) {
    b:=Brush{x=x,y=y,k=z*.0096,flat=pose==11,a=a}
    run:=pose==1 || (pose>=6 && pose<=8)
    lean:=f32(0)
    if run {lean=pose==7 ? 6 : 10}
    if pose==2 {lean=-5}
    if pose==4 {lean=-13}
    if pose==3 || pose==9 {lean=pose==3 ? 16 : 11}
    low:=pose==5 ? f32(19) : f32(0)
    if pose==2 {low=5}
    if pose==4 {low=6}
    if run && pose==7 {low=4}
    waist:=40-low
    dark:=0x312631
    cloth:=id==6 ? 0x304f79 : (id==7 ? 0x9b342d : 0xe5d6ae)
    hi:=id==6 ? 0x6893ac : (id==7 ? 0xe69152 : 0xfff3d8)
    // Divided coat and trailing mantle.
    facet(b,lean-3,waist+27,-39-lean,waist+5,-18,waist+12,dark)
    facet(b,lean,waist+29,-34-lean,waist-8,-5,waist+2,dark)
    facet(b,lean,waist+27,-31-lean,waist-4,-6,waist+6,cloth)
    facet(b,-4,waist+21,-26-lean,waist,-13,waist+17,hi)
    for j in 0..<2 {
        side:=f32(j*2-1)
        foot:=side*(13+f32(int(run))*10)
        lift:=f32(0)
        if pose==7 {foot=side*6; lift=side>0 ? 12 : 0}
        if pose==8 {foot=-foot; lift=side<0 ? 8 : 0}
        if pose==6 && side>0 {lift=6}
        knee:=foot*.55+6+lift*.44
        stroke(b,side*5,waist,knee,waist*.54,12,dark)
        stroke(b,side*5,waist,knee,waist*.54,8,0x695044)
        stroke(b,knee,waist*.54,foot,4+lift,10,dark)
        stroke(b,knee,waist*.54,foot,5+lift,7,0x70412d)
        stroke(b,foot-3,3+lift,foot+7,3+lift,5,dark)
        stroke(b,knee+2,waist*.54,foot+2,7+lift,1.4,0xd19b63)
    }
    facet(b,-16,waist-13,lean-13,waist+26,17,waist-10,dark)
    facet(b,-12,waist-10,lean-10,waist+26,13,waist-8,cloth)
    facet(b,lean-11,waist+27,lean+13,waist+27,11,waist-3,hi)
    facet(b,lean-11,waist+27,11,waist-3,-8,waist,cloth)
    stroke(b,-11,waist+1,12,waist+2,5,0x482d29)
    stroke(b,-10,waist+2,12,waist+3,1.2,Honey)
    bead(b,1,waist+2,3,3,0xaf733b)
    stroke(b,lean-11,waist+24,lean+10,waist+16,4,0x54352e)
    stroke(b,lean-11,waist+25,lean+10,waist+17,1.3,0xe0bd80)
    if id==6 {
        for j in 0..<3 {
            h:=waist+5+f32(j)*4
            stroke(b,-9+lean*.35,h,10+lean*.35,h-1,1.5,0x87a8bd)
        }
    }
    if id==7 {
        stroke(b,lean-9,waist+16,9,waist+9,3,0xf3b968)
        stroke(b,lean-8,waist+10,11,waist+4,2.5,0x291e2b)
    }
    // Warm-lit profiles: Holt's beard, Kitt's striped cap, Ansel's cowl.
    head:=waist+37
    bead(b,lean,head,12,14,dark)
    bead(b,lean,head+1,11,13,id==8 ? Ivory : 0x684030)
    bead(b,lean+3,head,8.5,10,0xc97d50)
    bead(b,lean+5,head+1,6,8,0xf1ad72)
    facet(b,lean+8,head+4,lean+13,head-1,lean+8,head-2,0xe69d60)
    if id==6 {
        facet(b,lean-5,head-1,lean+10,head-5,lean+5,head-16,0x8f3825)
        facet(b,lean-3,head-2,lean+6,head-8,lean+4,head-13,0xd06832)
        bead(b,lean-2,head+9,12,6,0x577083)
    } else {
        stroke(b,lean-8,head+6,lean+9,head+8,5,cloth)
        stroke(b,lean-8,head+8,lean+9,head+10,1.8,hi)
    }
    stroke(b,lean+3,head+4,lean+9,head+2.8,1.8,dark)
    if pose!=5 && pose!=11 {
        bead(b,lean+7,head+1,2.1,1.35,Ivory)
        bead(b,lean+8,head+1,1.14,1.24,0x503321)
        bead(b,lean+8.4,head+1.5,.48,.48,Ivory)
    } else {stroke(b,lean+4,head+1,lean+9,head+.5,1.1,dark)}
    stroke(b,lean+6,head-5,lean+10,head-4.4,1.05,0x8c492f)
    if id==6 {
        sweep:=run ? f32(7) : f32(0)
        facet(b,lean-7,head+11,lean-29-sweep,head+24-sweep,lean-13,head+5,0x47749e)
        facet(b,lean-8,head+12,lean-26-sweep,head+23-sweep,lean-12,head+10,0x92c8df)
        stroke(b,lean-10,head+8,lean-21-sweep,head+13-sweep,1.6,0xc4e2df)
        stroke(b,lean-10,head+12,lean+9,head+13,1.6,Honey)
    }
    // A fixed grip drives both hands and the entire weapon.
    gx,gy:=lean+15,waist+15
    dx,dy:=f32(17),f32(31)
    if pose==2 {gx,gy=lean+6,waist+29; dx,dy=-8,25}
    if pose==3 || pose==9 {gx,gy=lean+23,waist+13; dx,dy=32,pose==3 ? -5 : 4}
    if run {dx,dy=30,13}
    if pose==4 || pose==5 {dx,dy=17,-17}
    tip_x,tip_y:=gx+dx,gy+dy
    stroke(b,gx-dx*.67,gy-dy*.67,tip_x,tip_y,4.1,dark)
    stroke(b,gx-dx*.67,gy-dy*.67,tip_x,tip_y,2.1,0xc18a4a)
    if id==6 {
        facet(b,tip_x-dy*.15,tip_y+dx*.15,tip_x+dx*.45,tip_y+dy*.45,tip_x+dy*.15,tip_y-dx*.15,0x304357)
        facet(b,tip_x,tip_y,tip_x+dx*.45,tip_y+dy*.45,tip_x+dy*.12,tip_y-dx*.12,Ivory)
        facet(b,tip_x-4,tip_y,tip_x-16,tip_y+6,tip_x-6,tip_y-5,0x437bad)
        stroke(b,tip_x-2,tip_y,tip_x+2,tip_y,2,Honey)
    } else if id==7 {
        facet(b,tip_x-7,tip_y+6,tip_x+9,tip_y+9,tip_x+12,tip_y-10,dark)
        facet(b,tip_x-6,tip_y+4,tip_x+8,tip_y+7,tip_x+10,tip_y-8,0xb0c9ca)
        stroke(b,tip_x+8,tip_y+7,tip_x+10,tip_y-8,2,Ivory)
        bead(b,tip_x,tip_y,3,3,Honey)
    } else {
        bead(b,tip_x,tip_y,7,8,0x925321)
        bead(b,tip_x,tip_y+1,5,6,Honey)
        stroke(b,tip_x-8,tip_y-5,tip_x+8,tip_y-5,3,0xffde86)
    }
    stroke(b,lean-8,waist+23,gx-9,gy-6,11,dark)
    stroke(b,lean-8,waist+23,gx-9,gy-6,8,hi)
    stroke(b,gx-9,gy-6,gx,gy,7,0x89503a)
    bead(b,gx,gy,4,4,0xe09b69)
    bead(b,lean-10,waist+24,7,6,hi)
}
