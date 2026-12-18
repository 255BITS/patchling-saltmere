package game

import "core:math"

// Paint variation is fixed to the ground, never to the screen or a policy.
wash_noise :: proc(key:int)->f32 {
    h:=u32(key)*0x9e3779b9
    h=(h~(h>>16))*0x85ebca6b
    return f32(h>>16)*(1.0/65535.0)
}

water_kind :: proc(t:int)->int {
    if t<0 {return Sea}
    k:=g.land[t].kind
    if k==Bridge || k==Shoal {return Shoal}
    return k==Sea ? Sea : Road
}

// Leave the original grain showing through the water instead of resampling
// the entire overhead painting a second time over land and sea alike.
Water_Ink :: 0.875
water_rgb :: proc(k:int)->int {return k==Sea ? 0x104f75 : 0x218e9d}

// A one-cell halo supplies all six neighbors, including offscreen banks.
// Only completely uniform interiors can share a continuous horizontal wash.
tide_rows :: proc(a:Atlas,grid:^Field_Grid,left,right,top,bottom:int) {
    rows:[3][42]int
    full:[2][42]bool
    s:=a.s
    pad:=s+3
    for j in top..<bottom+2 {
        below:=&rows[j%3]
        r:=j-1
        if r<0 || r>=28 {
            below^=[42]int{}
        } else {
            for col in max(0,left-1)..<min(40,right+1) {
                below[col+1]=water_kind(r*40+col)
            }
        }
        if j<top+2 {continue}
        row:=j-2
        odd:=row&1
        above,mid:=&rows[row%3],&rows[(row+1)%3]
        y:=grid.y[row]
        run:=Road
        x0,x1,y0:f32
        for col in left..<right {
            x:=grid.x[odd][col]
            c:=col+1
            k:=mid[c]
            if !field_rect(a,x-pad,y-pad,x+pad,y+pad) {k=Road}
            sides:[6]int
            flat:=k!=Road
            i:=col+odd
            if flat {
                sides=[6]int{mid[c+1],below[i+1],below[i],mid[c-1],above[i],above[i+1]}
                for side in sides {if side!=k {flat=false; break}}
            }
            full[odd][c]=flat
            lip:=y-s*.64
            if flat && row>top && full[1-odd][i] && full[1-odd][i+1] {
                lip=max(lip,grid.y[row-1]+s*.64-.8)
            }
            if run!=Road && (!flat || k!=run || lip!=y0) {
                box(x0,y0,x1-x0,y+s*.64-y0,water_rgb(run),Water_Ink)
                run=Road
            }
            if flat {
                if run==Road {run,x0,y0=k,x-s*.53,lip}
                x1=x+s*.53
            } else if k!=Road {
                tide_cell(a,row*40+col,x,y,k,sides)
            }
        }
        if run!=Road {box(x0,y0,x1-x0,y+s*.64-y0,water_rgb(run),Water_Ink)}
    }
}

tide_face :: proc(a:Atlas,x,y,lap:f32,p,q:[2]f32,c:int) {
    e:=(p-q)*lap
    u,v:=p+e,q-e
    if !field_rect(a,x+min(0,min(u[0],v[0])),y+min(0,min(u[1],v[1])),
        x+max(0,max(u[0],v[0])),y+max(0,max(u[1],v[1]))) {return}
    tri(x,y,x+u[0],y+u[1],x+v[0],y+v[1],c,Water_Ink)
}

// Each corner has a shared lattice address. Pull isolated spits inward,
// swell joined banks outward, and ink only the actual shoreline.
tide_cell :: proc(a:Atlas,t:int,x,y:f32,k:int,sides:[6]int) {
    s:=a.s
    lap:=1.6/s
    deep:=k==Sea
    rgb:=water_rgb(k)

    // East edge first, clockwise, matching neighbor().
    tips:=[6][2]f32{
        {.5,-.2886751},{.5,.2886751},{0,.5773503},
        {-.5,.2886751},{-.5,-.2886751},{0,-.5773503},
    }
    points:[6][2]f32
    base:=int(tile_x(t)*2)+3*(t/40)*97+8301
    for d in 0..<6 {
        prev,next:=sides[(d+5)%6]==Road,sides[d]==Road
        p:=tips[d]
        if prev && next {p*=.79}
        if prev && !next {p+=tips[(d+5)%6]*.27}
        if next && !prev {p+=tips[(d+1)%6]*.27}
        key:=base+int(tips[d][0]*2)+int(tips[d][1]*3.47)*97
        p[0]+=(wash_noise(key)-.5)*.114
        p[1]+=(wash_noise(key+13)-.5)*.108
        points[d]=p*(s+.8)
    }

    for d in 0..<6 {
        p,q:=points[d],points[(d+1)%6]
        if sides[d]!=Road {
            tide_face(a,x,y,lap,p,q,rgb)
            if deep && sides[d]==Shoal {
                field_stroke(a,x+p[0],y+p[1],x+q[0],y+q[1],s*.27,0x1c728a,.57*Water_Ink)
            }
            continue
        }
        key:=wash_noise(t*19+d)
        m:=(p+q)*(.443+key*.116)
        sun:=d==0 || d==1 || d==2
        bank:=s*(.069+.046*key)
        // Join the broad underpainting where both halves share a brush width.
        // The irregular water edge, foam and broken highlights retain the bend.
        bend:=m-(p+q)*.5
        broad:=bend[0]*bend[0]+bend[1]*bend[1]<=bank*bank*.25
        edge:=sun ? 0xe1c682 : 0xa39e66
        if broad {
            u,v:=p+bend*.5,q+bend*.5
            field_stroke(a,x+u[0],y+u[1],x+v[0],y+v[1],bank*1.68,0x48523d,.48*Water_Ink)
            field_stroke(a,x+u[0],y+u[1],x+v[0],y+v[1],bank,edge,.83*Water_Ink)
        }
        for j in 0..<2 {
            u,v:=p,m
            if j==1 {u,v=m,q}
            if !broad {
                field_stroke(a,x+u[0],y+u[1],x+v[0],y+v[1],bank*1.68,0x48523d,.48*Water_Ink)
                field_stroke(a,x+u[0],y+u[1],x+v[0],y+v[1],bank,edge,.83*Water_Ink)
            }
            tide_face(a,x,y,lap,u,v,rgb)
            field_stroke(a,x+u[0]*.96,y+u[1]*.96,x+v[0]*.96,y+v[1]*.96,max(.75,s*.023),0xb9e6cd,.76*Water_Ink)
            if s>32 && key>.32 {
                field_stroke(a,x+u[0]*.81,y+u[1]*.81,x+v[0]*.88,y+v[1]*.88,max(.58,s*.011),0xf0f4d3,.68*Water_Ink)
            }
        }
    }
}

tide_light :: proc(a:Atlas,t:int,x,y:f32) {
    s:=a.s
    if !field_rect(a,x-s*.53,y-s*.31,x+s*.53,y+s*.31) {return}
    k:=wash_noise(t+92)
    if k<.24 {return}
    u:=x+(wash_noise(t+31)-.5)*s*.46
    v:=y+(wash_noise(t+41)-.5)*s*.50
    w:=s*(.065+k*.16)
    if !field_rect(a,u-w-.5,v-w*.15-.5,u+w*1.25+.5,v+w*.22+.5) {return}
    gleam:=.5+.5*math.sin(a.clock*1.35+f32(t)*1.71)
    field_stroke(a,u-w,v,u+w*.7,v-w*.11,max(.7,s*.015),0xb4ebda,.16+.35*gleam)
    if s>=25 {
        field_stroke(a,u-w*.24,v+w*.20,u+w*.93,v+w*.11,s*.012,0xcef3dd,.17+.41*gleam)
        field_stroke(a,u+w*.95,v-w*.11,u+w*1.23,v-w*.13,s*.015,0xe9fae5,.55*gleam)
    }
}

reed_bed :: proc(a:Atlas,t:int,x,y:f32) {
    s:=a.s
    if !field_rect(a,x-s*.70,y-s*.76,x+s*.78,y+s*.39) {return}
    seed:=wash_noise(t+37)
    tufts:=s<26 ? 1 : 1+int(seed>.18)+int(seed>.73)
    // Keep the entire clump in registers/local scratch. Paint each pigment
    // together, with all contact shadows behind the swaying blades.
    stems:[3][3]f32
    n:=0
    for j in 0..<tufts {
        r:=wash_noise(t*7+j+765)
        u:=x+s*((f32(j)-f32(tufts-1)*.5)*.246+(r-.5)*.34)
        v:=y+s*(wash_noise(t*7+j+811)-.45)*.48
        z:=s*(.17+.21*r+.041*seed)
        if !field_rect(a,u-z*.61,v-z*1.22,u+z*.73,v+z*.23) {continue}
        stems[n]=[3]f32{u,v,z}
        n+=1
    }
    if n==0 {return}
    breeze:=.08+.11*math.sin(a.clock*1.6+tile_x(t)*.37+tile_y(t)*.21)
    brushes:=s>=23 ? 6 : 4
    for brush in 0..<brushes {
        for j in 0..<n {
            u,v,z:=stems[j][0],stems[j][1],stems[j][2]
            lean:=z*breeze
            switch brush {
            case 0: field_stroke(a,u-z*.46,v+z*.08,u+z*.42,v-z*.07,z*.29,0x4b572c,.32)
            case 1: field_stroke(a,u-z*.25,v,u-z*.47+lean,v-z*.64,z*.104,0x48572e,.92)
            case 2: field_stroke(a,u,v,u+lean,v-z,z*.089,0x455735,.94)
            case 3: field_stroke(a,u+z*.17,v,u+lean+z*.49,v-z*.69,z*.082,0x829040,.97)
            case 4: field_stroke(a,u+lean,v-z*.91,u+lean*.89,v-z*1.16,z*.115,0xbd772f,.95)
            case 5: field_stroke(a,u-z*.12,v-z*.05,u+lean-z*.25,v-z*.84,z*.055,0xf0c965,.91)
            }
        }
    }
}
