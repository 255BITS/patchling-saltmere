package game

import "core:math"

Atlas :: struct {
    w,h,s,ox,oy,clock,sub:f32,
    reduced:bool,
    grid:^Field_Grid,
}
chart :: proc(a:Atlas,t:int)->(f32,f32) {
    return a.grid.x[(t/40)&1][t%40],a.grid.y[t/40]
}

// Bounds include a raster fringe. Never round the projected artwork itself.
field_rect :: proc(a:Atlas,left,top,right,bottom:f32)->bool {
    return right>= -2 && bottom>= -2 && left<=a.w+2 && top<=a.h+2
}

// Test the complete stroke, including its caps, without clipping its endpoints.
field_stroke :: proc(a:Atlas,x,y,u,v,width:f32,rgb:int,opacity:f32) {
    r:=width*.5
    if !field_rect(a,min(x,u)-r,min(y,v)-r,max(x,u)+r,max(y,v)+r) {return}
    line(x,y,u,v,width,rgb,opacity)
}

// Frame-local projection and a rolling pair of rows of road junctions.
Field_Grid :: struct {
    x:[2][40]f32,
    y:[28]f32,
    road:[2][40]Road_Point,
    occupied:[28]u64,
    position:[10][2]f32,
}
Road_Point :: struct {key:int,x,y:f32}

hex_border :: proc(a:Atlas,x,y,s,width:f32,rgb:int,opacity:f32) {
    r:=s*.557
    if !field_rect(a,x-r-width,y-r-width,x+r+width,y+r+width) {return}
    corners:=[6][2]f32{
        {.8660254,-.5},{.8660254,.5},{0,1},
        {-.8660254,.5},{-.8660254,-.5},{0,-1},
    }
    u,v:=x,y-r
    for p in corners {
        m,n:=x+r*p[0],y+r*p[1]
        field_stroke(a,u,v,m,n,width,rgb,opacity)
        u,v=m,n
    }
}

// A road is open ground, not a network of six painted spokes per cell.
road_node :: proc(t:int)->bool {
    k:=g.land[t].kind
    return k==Road || k==Bridge || k==Mill || k==Abbey
}

road_segment :: proc(t,q,d,x,y,nx:int)->bool {
    switch g.s.mission {
    case 0:
        if x>=16 && x<=23 && y>=13 && y<=15 {
            branch:=g.road==0 ? 13 : 15
            if d==0 {return y==14 || (y==branch && x>=18 && x<21)}
            if y!=min(14,branch) {return false}
            return (x==18 && nx==18) ||
                   (x==21+int(branch==15) && nx==21+int(branch==13))
        }
    case 1:
        if x>=5 && x<=14 && y>=5 && y<16 {
            if d==0 {
                if y==9 && g.road==1 {return x>=6 && x<8}
                return (y==8 || y==12) && x>=6 && x<13
            }
            if g.road==1 {return t==g.goals[0] && nx==8}
            return x==9+int(y>=10) && nx==9+int(y>=9)
        }
    case 2:
        if x>=25 && x<=35 && y>=16 && y<=22 {
            if d==0 {return y==19}
            return g.road==0 && y<22 && (x==29 || x==32) && nx==x
        }
    }
    if !road_node(t) || !road_node(q) {return false}
    if d==0 {return y%6==4}
    return x%11==4 && nx==x
}

road_point :: proc(a:Atlas,grid:^Field_Grid,t:int)->(f32,f32) {
    row,col:=t/40,t%40
    p:=&grid.road[row&1][col]
    if p.key!=t+1 {
        p.key=t+1
        p.x,p.y=grid.x[row&1][col],grid.y[row]
        if g.land[t].kind==Road {
            p.x+=a.s*.22*(wash_noise(t+77)-.5)
            p.y+=a.s*.22*(wash_noise(t+89)-.5)
        }
    }
    return p.x,p.y
}

ground_path :: proc(a:Atlas,grid:^Field_Grid,t:int) {
    s:=a.s
    pad:=s*.17
    row,col:=t/40,t%40
    // Only east and the two downward edges are owned by this cell.
    for d in 0..<3 {
        nx,ny:=col+1,row
        if d!=0 {nx,ny=col+(row&1)+1-d,row+1}
        if nx<0 || nx>=40 || ny>=28 {continue}
        q:=ny*40+nx
        if g.land[q].cost==0 || g.land[q].kind==Shoal {continue}
        if !road_segment(t,q,d,col,row,nx) {continue}
        x,y:=road_point(a,grid,t)
        u,v:=road_point(a,grid,q)
        if !field_rect(a,min(x,u)-pad,min(y,v)-pad,max(x,u)+pad,max(y,v)+pad) {continue}
        stone:=d!=0 && g.road==0 && ((g.s.mission==1 && t%40>=9 && t%40<=10) ||
               (g.s.mission==2 && (t%40==29 || t%40==32)))
        bank:=!road_node(t) || !road_node(q)
        w:=s*(stone ? .175 : (bank ? .085 : .137))
        k:=wash_noise(17*t+d)
        shade:=bank ? f32(.39) : f32(.75)
        // The road thins to a worn footpath through cover and over the pass.
        line(x,y+s*.025,u,v+s*.025,w*1.52,0x62472c,shade*.44)
        line(x,y,u,v,w,stone ? 0xb2aaa0 : 0xd4aa67,shade)
        if !stone {
            if s<23 || bank {continue}
            field_stroke(a,x,y-w*.21,u,v-w*.21,w*.21,0xffde97,.46)
            field_stroke(a,x,y+w*.21,u+(x-u)*k*.32,v+(y-v)*k*.32+w*.21,w*.14,0x87623d,.36)
            continue
        }
        if s>23 {
            for j in 1..<5 {
                f:=f32(j)*.2
                p,r:=x+(u-x)*f,y+(v-y)*f
                field_stroke(a,p-w*.44,r,p+w*.44,r-w*.07,max(.65,w*.086),0x675949,.72)
                if s>42 {field_stroke(a,p-w*.36,r-w*.09,p+w*.25,r-w*.15,w*.047,0xffedc5,.82)}
            }
        }
    }
}

relief :: proc(a:Atlas,t:int,x,y:f32) {
    s:=a.s
    p:=g.land[t]
    if !field_rect(a,x-s*.93,y-s*1.22,x+s*1.06,y+s*.52) {return}
    frame:=-1
    z:=s
    switch p.kind {
    case Ridge,Grove:
        z*=.72+.44*wash_noise(t+121)
        if p.kind==Ridge {frame=1; z*=1.12} else {frame=0}
    case Bridge:
        if p.scar==3 {
            ice_shelf(x,y,s)
        } else {
            frame=4
            z=s*(t==g.goals[0] ? 1.35 : 1.12)
        }
    case Abbey: frame=2; z=s*1.37
    case Mill: frame=3; z=s*1.24
    case Road:
        if t/40%6==4 {
            seed:=wash_noise(t+121)
            if seed>.81 && distance(t,g.goals[0])>4 {frame=3; z=s*(.69+.42*seed)*.86}
        }
    case Reeds:
        reed_bed(a,t,x,y)
    }
    if frame>=0 {
        u,v:=x,y
        facing:=f32(1)
        if p.kind==Grove || p.kind==Ridge {
            u+=s*(wash_noise(t+91)-.5)*.31
            v+=s*(wash_noise(t+35)-.5)*.23
            if wash_noise(t+217)>.51 {facing=-1}
            if (a.grid.occupied[t/40]&(u64(1)<<uint(t%40)))!=0 {z*=.69}
        }
        if p.kind==Abbey && field_rect(a,u-z*.59,v-z*.85,u+z*.05,v-z*.21) {
            pic(600,u-z*.59,v-z*.85,z*.64,z*.64,1,5)
        }
        if field_rect(a,u-z*.31,v-z*.038,u+z*.67,v+z*.278) {
            oval(u+z*.18,v+z*.12,z*.49,z*.158,0x273e38,.23)
        }
        if field_rect(a,u-z*.341,v+z*.016,u+z*.429,v+z*.218) {
            oval(u+z*.044,v+z*.117,z*.385,z*.101,0x162c30,.38)
        }
        if field_rect(a,u-z*.5,v-z*.75,u+z*.5,v+z*.25) {pic(600,u-z*.5,v-z*.75,z*facing,z,1,frame)}
    }
    if p.scar==1 || p.scar==2 {
        oval(x,y+s*.06,s*.32,s*.14,0x422c26,.43)
        line(x-s*.19,y+s*.05,x+s*.22,y-s*.11,s*.045,0x462e29,.68)
        line(x-s*.22,y-s*.10,x+s*.17,y+s*.12,s*.027,0xe6b673,.68)
        if p.scar==2 {
            for j in 0..<3 {
                u:=x+s*(f32(j)*.11-.16)
                line(u,y+s*.08,u+s*.043,y-s*(.06+.12*wash_noise(t+j)),max(.8,s*.021),0x3e3124,.91)
            }
        }
    }
}

// The plate is continuous beneath the moving light, roads and relief.
field_scene :: proc(w,h,alpha,time:f32,reduced:bool) {
    cx,cy:=map_center(alpha)
    s:=map_scale(w,h,alpha)
    grid:Field_Grid
    a:=Atlas{w=w,h=h,s=s,ox=w*.5-cx*s,oy=h*.5-cy*s,clock=time,sub=alpha,reduced=reduced,grid=&grid}
    if reduced {a.clock=0}
    px,py:=a.ox-s*.5,a.oy-s*3.08
    pw,ph:=s*40.5,s*27
    // Back only exposed margins, with a pixel of overlap under the opaque plate.
    if px> -1 {box(0,0,min(w,px+1),h,0x155979)}
    if px+pw<w+1 {box(max(0,px+pw-1),0,min(w,w-px-pw+1),h,0x155979)}
    if py> -1 {box(0,0,w,min(h,py+1),0x155979)}
    if py+ph<h+1 {box(0,max(0,py+ph-1),w,min(h,h-py-ph+1),0x155979)}
    pic(601,px,py,pw,ph)
    left,right:=max(0,int(cx-w*.5/s)-2),min(40,int(cx+w*.5/s)+3)
    top,bottom:=max(0,int((cy-h*.5/s)/.8660254)-2),min(28,int((cy+h*.5/s)/.8660254)+3)
    for col in 0..<40 {
        grid.x[0][col]=a.ox+s*f32(col)
        grid.x[1][col]=a.ox+s*(f32(col)+.5)
    }
    for row in 0..<28 {grid.y[row]=a.oy+s*tile_y(row*40)}
    for id in 1..<10 {
        t:=hex_of(id)
        if t<0 {continue}
        grid.occupied[t/40]|=u64(1)<<uint(t%40)
        u,v:=map_position(id,alpha)
        grid.position[id]=[2]f32{u,v}
    }
    tide_rows(a,&grid,left,right,top,bottom)
    if g.s.mission==0 {
        channel_neck(a,13*40+20)
        channel_neck(a,17*40+20)
    }
    for row in top..<bottom {
        y:=grid.y[row]
        if y+1.16*s< -2 || y-.34*s>h+2 {continue}
        for col in left..<right {
            x:=grid.x[row&1][col]
            if x+1.29*s< -2 || x-.79*s>w+2 {continue}
            t:=row*40+col
            kind:=g.land[t].kind
            if kind==Sea || kind==Shoal || kind==Bridge {tide_light(a,t,x,y)}
            if kind!=Sea && kind!=Shoal {ground_path(a,&grid,t)}
        }
    }
    for row in top..<bottom {
        y:=grid.y[row]
        if y+s*.52< -2 || y-s*1.22>h+2 {continue}
        for col in left..<right {relief(a,row*40+col,grid.x[row&1][col],y)}
    }
    if g.s.mission==1 {box(0,0,w,h,0x194b65,.15)}
    if g.s.mission==2 {box(0,0,w,h,0x353d50,.13)}
    rx,ry:=s*7,s*4
    for j in 0..<3 {
        k:=f32(j)
        u:=a.ox+s*(7+k*13+math.sin(a.clock*.084+k)*2)
        v:=a.oy+s*(7+k*5+math.cos(a.clock*.065+k)*1.8)
        dx,dy:=max(0,abs(u-w*.5)-w*.5-2)/rx,max(0,abs(v-h*.5)-h*.5-2)/ry
        if dx*dx+dy*dy>1 {continue}
        glow(u,v,rx,ry,0x1d3850,.17)
    }
    for i in 0..<1+int(g.s.mission==1) {landmark(a,g.goals[i])}
    map_tracks(a,alpha)
    sea_wind(w,h,a.clock,reduced)
    map_forces(a,alpha)
}
