package game

// Odd rows are displaced half a hex east. All walking uses these six edges.
tile_x :: proc(t:int)->f32 {return f32(t%40)+.5*f32((t/40)&1)}
tile_y :: proc(t:int)->f32 {return f32(t/40)*.8660254}
neighbor :: proc(t,d:int)->int {
    if t<0 || t>=1120 {return -1}
    x,y:=t%40,t/40
    odd:=y&1

    switch d {
    case 0: x+=1
    case 1: x+=odd; y+=1
    case 2: x+=odd-1; y+=1
    case 3: x-=1
    case 4: x+=odd-1; y-=1
    case 5: x+=odd; y-=1
    }
    if x<0 || x>=40 || y<0 || y>=28 {return -1}

    return y*40+x
}
distance :: proc(a,b:int)->int {
    if a<0 || b<0 {return 100}
    ay,by:=a/40,b/40
    dx:=a%40-ay/2-(b%40-by/2)
    dy:=ay-by
    return (abs(dx)+abs(dy)+abs(dx+dy))/2
}

Sea :: 0
Road :: 1
Reeds :: 2
Ridge :: 3
Grove :: 4
Shoal :: 5
Bridge :: 6
Mill :: 7
Abbey :: 8

terrain_cost :: proc(i:int)->int {
    if i<0 || i>=1120 {return 0}
    return g.land[i].cost
}
set_ground :: proc(t,kind:int) {
    if t<0 || t>=1120 {return}
    costs:=[9]int{0,1,2,3,2,3,1,1,1}
    g.land[t].kind=kind
    g.land[t].cost=costs[kind]

}
generate_coast :: proc() {
    for i in 0..<1120 {
        x,y:=i%40,i/40
        h:=field(g.soil,x,y,0)
        wet:=field(g.soil,x,y,1)
        trees:=field(g.soil,x,y,2)
        coast:=f32(y)+h*3+.07*f32(x)
        kind:=Road

        if coast>26 || (h<-.83 && wet>.36) {
            kind=Sea
        } else if coast>23 || wet>.81 {
            kind=Shoal
        } else if h>.67 {
            kind=Ridge
        } else if trees>.36 {
            kind=Grove
        } else if wet>.18 {

            kind=Reeds
        }
        // Keep the operational area connected even on a flooded field.
        if min(distance(i,g.goals[0]),distance(i,g.goals[1]))<=6 && kind==Sea {
            kind=Shoal
        }
        g.land[i]={}
        set_ground(i,kind)
    }
    center:=g.goals[0]

    switch g.s.mission {
    case 0:
        for y in 5..<23 {
            channel:=y*40+20
            set_ground(channel,Shoal)
            if y<11 {set_ground(channel-1,Ridge)}
        }
        for x in 16..<25 {set_ground(11*40+x,Ridge)}
        for x in 16..<25 {set_ground(17*40+x,Reeds)}

        for x in 17..<24 {set_ground(14*40+x,Road)}
        if g.road==0 {
            // Holt must climb the east bank or wade around it.
            set_ground(center+1,Ridge)
            set_ground(center-40,Road)
            set_ground(center-41,Road)
            set_ground(center+40,Shoal)
            set_ground(center+39,Reeds)
            set_ground(center+41,Reeds)
            set_ground(center-81,Road)
        } else {

            set_ground(center-40,Reeds)
            set_ground(center-41,Reeds)
            set_ground(center-81,Reeds)
            set_ground(center+1,Reeds)
            set_ground(center-1,Reeds)
            set_ground(center+40,Bridge)
            set_ground(center+39,Road)
            set_ground(center+41,Road)
        }
        set_ground(center,Bridge)
    case 1:

        for y in 5..<17 {
            x:=9+int(y>=11)
            set_ground(y*40+x,g.road==0 ? Road : Shoal)
            set_ground(y*40+x-1,g.road==0 ? Reeds : Grove)
            set_ground(y*40+x+1,g.road==0 ? Road : Reeds)
        }
        for x in 6..<14 {
            set_ground(8*40+x,g.road==0 ? Road : Reeds)
            set_ground(12*40+x,g.road==0 ? Reeds : Road)

        }
        // The dam has a western landing, but the last reed bank still costs two.
        if g.road==0 {
            set_ground(g.goals[1]-2,Road)
            set_ground(g.goals[1]-42,Road)
        } else {
            // A dry lane below the north orchard lets a second company
            // reinforce the mill. The flooded middle still divides the flags.
            set_ground(9*40+7,Road)
            set_ground(9*40+8,Road)
        }
        set_ground(center,Mill)
        set_ground(g.goals[1],Mill)
    case 2:
        for y in 16..<23 {
            set_ground(y*40+31,g.road==0 ? Ridge : Reeds)
            set_ground(y*40+29,g.road==0 ? Road : Shoal)
            set_ground(y*40+32,g.road==0 ? Road : Shoal)
        }

        for x in 26..<36 {set_ground(19*40+x,Road)}
        set_ground(center-39,g.road==0 ? Ridge : Reeds)
        set_ground(center+41,g.road==0 ? Ridge : Reeds)
        set_ground(center-37,g.road==0 ? Ridge : Grove)
        set_ground(center-40,g.road==0 ? Road : Reeds)
        set_ground(center+40,g.road==0 ? Road : Reeds)
        set_ground(center+(g.road==0 ? 2 : 1),Reeds)
        set_ground(center,Abbey)
    }
    for id in 1..<9 {
        t:=g.c[id].home
        if t>0 && terrain_cost(t)==0 {set_ground(t,Road)}

    }
}
flying :: proc(id:int)->bool {
    k:=class_of(id)
    return (id==1 && k==3) || (id==3 && k==3) || (id==4 && k==4)
}
mounted :: proc(id:int)->bool {
    k:=class_of(id)
    return (id==1 && (k==1 || k==4)) || (id==2 && k==4)

}
walk_cost :: proc(id,t:int)->int {
    if t<0 || terrain_cost(t)==0 {return 0}
    k:=g.land[t].kind
    if flying(id) {return 1}
    if k==Shoal {
        if mounted(id) {return 0}
        job:=class_of(id)
        if (id==3 && (job==2 || job==5)) || (id==4 && job==6) {return 1}

    }
    if k==Reeds && id==3 && accessory(id)==3 {return 1}
    return terrain_cost(t)
}
// A ridge blocks flat lines; a gap in either shortest ray is sufficient.
clear_ray :: proc(a,b:int)->bool {
    d:=distance(a,b)
    if d<=1 {return d==1}
    if d>5 {return false}

    for dir in 0..<6 {
        t:=neighbor(a,dir)
        if t<0 || distance(t,b)!=d-1 {continue}
        if g.land[t].kind==Ridge && g.land[a].kind!=Ridge {continue}
        if clear_ray(t,b) {return true}
    }
    return false
}
occupant :: proc(t:int)->int {

    if t<0 {return 0}
    for id in 1..<10 {
        if hex_of(id)==t {return id}
    }
    return 0
}
in_cover :: proc(id:int)->bool {
    t:=hex_of(id)
    return t>=0 && (g.land[t].kind==Reeds || g.land[t].kind==Grove)
}
