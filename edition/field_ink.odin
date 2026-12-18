package game

// Frame-local screen rectangles: nine meters, nine faces, nine names
// and up to four vacant standards. Nothing here is part of a saved world.
Field_Ink :: struct {
    rect:[32][4]f32,
    n:int,
}

field_meter :: proc(ink:^Field_Ink,a:Atlas,id:int,x,y:f32) {
    s:=a.s
    w,h:=s*.60,max(3,s*.048)
    pip:=max(1.1,s*.022)
    top:=y+s*.075
    base:=top+h+pip+1.8
    left:=x-w*.5
    ink.rect[ink.n]=[4]f32{left-1,top-1,left+w+1,base+pip+1}
    ink.n+=1
    ink.rect[ink.n]=[4]f32{x-s*.15,y-s*.84,x+s*.15,y-s*.48}
    ink.n+=1
    // The name fit still sees both reservations at the edge of the view.
    if !field_rect(a,left-1,top-1,left+w+1,base+pip+1) {return}
    box(left-1,top-1,w+2,h+2,Ink,.96)
    box(left,top,w*f32(g.c[id].hp)/f32(full_hp(id)),h,side_color(faction(id)))
    for j in 0..<men(id) {
        oval(x+(f32(j)-1.5)*pip*3,base,pip,pip,Ivory)
    }
}

// The stationary preview has two name gutters. The slots follow the actual
// homes, including a fallen officer's home, when formation changes.
plan_name :: proc(a:Atlas,id:int,x,foot,size,half:f32,c:int,name:string) {
    strip:=min(a.h,a.w*.54)
    top:=(a.h-strip)*.5
    t:=g.c[id].home
    side:=f32(faction(id))
    slot:=0
    for q in 1..<9 {
        if faction(q)==faction(id) && g.c[q].home>0 && g.c[q].home<t {slot+=1}
    }
    // Fixed outer edges keep the names clear of the rear files. Reserve
    // the lower right of the strip for the device's practice control.
    rails:=[3]f32{2.72,4.34,4.82}
    rail:=rails[g.s.mission]
    if g.s.mission==0 && id>4 {rail=2.28}
    u:=a.w*.5-side*(a.s*rail+half)
    v:=top+strip*(.135+.236*f32(slot))
    if id>4 {
        if g.s.mission==2 {v=top+strip*(.105+.17*f32(slot))} else {v=top+strip*(.23+.36*f32(slot))}
    }
    if id<=4 && g.s.mission!=1 && slot==2 {
        u=x+a.s*.57
        v=foot+max(a.s*.63,size*1.23)
    }
    u=clamp(u,half+3,a.w-half-3)
    v=clamp(v,top+size*.6+2,top+strip-size*.6-2)
    edge:=u+(x>u ? half : -half)
    if abs(x-u)>half+a.s*.17 {
        line(edge,v,x-side*a.s*.26,foot-a.s*.16,max(1,size*.11),Ink,.88)
        line(edge,v,x-side*a.s*.26,foot-a.s*.16,max(.7,size*.05),c,.95)
    }
    label(name,u,v,size,c,0,1,half*2-2)
}

field_name :: proc(ink:^Field_Ink,a:Atlas,id:int,x,foot:f32,c:int,vacant:bool=false) {
    preview:=g.s.panel==26
    scale:=preview ? clamp(a.w/410,1.18,3) : f32(1)
    size:=clamp(max(a.s*.17,14*scale),14,19*scale)
    widths:=[9]f32{2.71,2.19,2.14,2.84,1.98,2.30,2.12,2.89,2.91}
    half:=size*widths[id-1]*.5+2
    name:=officer_name(id)
    if vacant {name=join(name," fell"); half+=size*.95}
    if preview {plan_name(a,id,x,foot,size,half,c,name); return}
    high:=size*.54+1
    y:=foot+a.s*.075+max(3,a.s*.048)+2*max(1.1,a.s*.022)+high+3
    if vacant {y=foot+a.s*.20+high+1}
    if x<0 || x>a.w || foot<0 || foot>a.h {return}
    // A travelling label has one attachment only. On planted formations
    // try the outer shoulder, then the inner one, beside the actual meter.
    tries:=1
    if g.s.phase!=1 && a.s>=32 {tries=3}
    for j in 0..<tries {
        u,v:=x,y
        side:=-f32(faction(id))
        if j>0 {
            if j==2 {side=-side}
            u=x+side*(a.s*.39+half+3)
            v=foot+a.s*.075+max(3,a.s*.048)*.5
        }
        left,right:=u-half,u+half
        upper,lower:=v-high,v+high
        if left<1 || right>a.w-1 || upper<1 || lower>a.h-1 {continue}
        free:=true
        for k in 0..<ink.n {
            q:=ink.rect[k]
            if right<=q[0] || left>=q[2] || lower<=q[1] || upper>=q[3] {continue}
            free=false
            break
        }
        if !free {continue}
        ink.rect[ink.n]=[4]f32{left,upper,right,lower}
        ink.n+=1
        if j>0 {
            p:=x+side*(a.s*.30+2)
            edge:=u-side*half
            line(p,v,edge,v,2.4,Ink,.95)
            line(p,v,edge,v,1,c,.93)
        }
        label(name,u,v,size,c,0,vacant ? .89 : 1,half*2-3)
        return
    }
}
