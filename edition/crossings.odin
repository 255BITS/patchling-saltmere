package game

// The tidal channel narrows beneath the north road and through the
// southern reed bed. Its two ends meet the actual neighboring shoals.
channel_neck :: proc(a:Atlas,t:int) {
    x,y:=chart(a,t)
    s:=a.s
    if !field_rect(a,x-s,y-s,x+s,y+s) {return}
    path:=[5][2]f32{
        {-.50,-.866},{-.23,-.42},{-.04,-.05},{-.19,.37},{-.50,.866},
    }
    widths:=[3]f32{.54,.46,.38}
    tints:=[3]int{0x786440,0xcebb7d,0x328b91}
    for pass in 0..<3 {
        for j in 1..<len(path) {
            p,q:=path[j-1],path[j]
            field_stroke(a,x+s*p[0],y+s*p[1],x+s*q[0],y+s*q[1],
                s*widths[pass],tints[pass],pass==2 ? .89 : .58)
        }
    }
    if g.land[t].kind!=Road {return}
    field_stroke(a,x-s*.43,y+s*.047,x+s*.34,y-s*.009,s*.24,0x493e32,.76)
    field_stroke(a,x-s*.43,y,x+s*.34,y-s*.056,s*.21,0xc9ad7e,.98)
    if s<28 {return}
    for j in 0..<6 {
        u:=f32(j)*.12-.35
        field_stroke(a,x+u*s,y-s*(.125+u*.07),x+(u+.02)*s,y+s*(.067-u*.07),max(.66,s*.012),0x786244,.65)
    }
}

ice_shelf :: proc(x,y,s:f32) {
    oval(x,y+s*.04,s*.46,s*.24,0x1c607b,.66)
    for j in 0..<5 {
        v:=y+s*(f32(j)-2)*.082
        r:=s*(.46-.044*f32(abs(j-2)))
        line(x-r,v+s*.079,x+r,v-s*.079,s*.115,0x9fe5e5,.91)
        if s>22 {line(x-r,v+s*.046,x+r*.8,v-s*.091,max(.7,s*.017),0xe8fff2,.86)}
    }
    line(x-s*.12,y-s*.19,x+s*.04,y-s*.02,max(.6,s*.016),0x408fa8,.8)
    line(x+s*.04,y-s*.02,x-s*.02,y+s*.14,max(.6,s*.013),0x408fa8,.72)
}

// A small rust-colored seine hangs off the downstream pier of the arch.
landing_net :: proc(x,y,s:f32) {
    if s<32 {return}
    u,v:=x+s*.13,y+s*.18
    p,q:=u,v
    for j in 1..<7 {
        k:=f32(j)/6
        h:=4*k*(1-k)
        m:=u+s*.41*k
        n:=v+s*(.12*h-.063*k)
        line(p,q,m,n,max(.7,s*.023),0x713627,.92)
        line(p,q+s*.076,m,n+s*.076,max(.55,s*.012),0x9a4830,.84)
        line(p,q,m,n+s*.076,max(.55,s*.009),0xd17b47,.81)
        p,q=m,n
    }
    for j in 0..<2 {
        m:=u+s*.41*f32(j)
        n:=v-s*.063*f32(j)
        line(m,n+s*.14,m,n-s*.08,s*.038,0x503729,.94)
        oval(m,n-s*.08,s*.021,s*.013,0xffdc94,.95)
    }
}
