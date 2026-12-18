package game

// A crest has a rhythm as well as an interval. The same three notes belong
// to the officer on the field, at a class change and under the victory crest.
Crest_Voice :: struct {
    wave,gap:int,
    a,b,c:f32,
}
crest_voice :: proc(id:int)->Crest_Voice {
    voices:=[9]Crest_Voice{
        {1,6,220,293.66,440},          // Bram: a broad rising horn
        {1,3,392,523.25,440},          // Linn: leap and recoil
        {1,4,164.81,146.83,246.94},    // Odo: a low turn upwards
        {0,7,523.25,392,329.63},       // Maud: a settling bell
        {1,6,293.66,277.18,185},       // Vey: closing semitone
        {1,3,146.83,220,130.81},       // Holt: short, planted fifth
        {1,4,196,233.08,174.61},       // Kitt: hooked minor third
        {0,7,246.94,369.99,293.66},    // Ansel: distant answering bell
        {0,5,174.61,261.63,220},       // Reeve
    }
    return voices[id-1]
}

// Musical entries use the running tick, not the render or device clock.
crest_phrase :: proc(id,beat:int,gain,pan:f32) {
    if id<1 || id>9 || beat<0 || beat>10 {return}
    v:=crest_voice(id)
    if beat==0 {tone(v.wave,v.a,v.a,.026*f32(v.gap),gain,0,pan)}
    if beat==v.gap {tone(v.wave,v.b,v.b,.026*f32(10-v.gap),gain,0,pan)}
    if beat==10 {tone(v.wave,v.c,v.c,.23,gain,0,pan)}
}

// The last note of the officer's call gains an answering interval on
// promotion. The same voicing comes back after a successful signature.
crest_answer :: proc(id:int,gain,delay,pan:f32) {
    ratios:=[7]f32{1,1.5,1.333333,2,1.666667,1.25,1.125}
    low:=crest_voice(id).c*.5
    high:=low*ratios[class_of(id)]
    tone(0,low,low,.36,gain,delay,pan)
    if high!=low {tone(1,high,high,.28,gain*.86,delay+.034,pan)}
}

field_pan :: proc(t:int)->f32 {
    if t<0 {return 0}
    span,_:=field_span()
    return clamp(2*(tile_x(t)-g.cam.x-g.cam.pan_x)*g.cam.zoom/read_span(0,span),-.86,.86)
}

coast_air :: proc(pan:f32) {
    switch g.s.mission {
    case 0: tone(4,238,86,.42,.025,0,pan)
    case 1: tone(4,530,326,.55,.025,0,pan)
    case 2: tone(4,110,259,.68,.026,0,pan)
    }
}

score_turn :: proc() {
    // A two-stroke pickup, not the cadence for a victory.
    if hex_of(3)>=0 {tone(0,169,63,.15,.068)}
    tone(1,146.83,146.83,.18,.051,0,-.18)
    tone(4,316,130,.054,.037,.16,.18)
    tone(1,220,220,.114,.044,.167,.18)
}

// Only a planted foot, never a waiting banner or an interpolated pose.
score_step :: proc(id,t:int) {
    u:=&g.c[id]
    surface:=g.land[t].kind
    ice:=surface==Bridge && g.land[t].scar==3
    skis:=id==3 && accessory(3)==3 && surface==Reeds
    if u.step!=1 && u.step!=u.length && id!=g.leader && !ice && !skis {return}
    pan:=field_pan(t)
    if flying(id) {
        tone(4,137,341,.16,.026,0,pan)
    } else if mounted(id) {
        tone(1,182,74,.072,.043,0,pan)
        tone(1,142,61,.083,.035,.092,pan)
    } else if ice || skis {
        tone(4,ice ? 497 : 327,92,.17,.034,0,pan)
        if ice {tone(0,392,293.66,.18,.032,.047,pan)}
    } else if surface==Shoal || surface==Reeds {
        tone(4,surface==Shoal ? 248 : 405,106,.13,.033,0,pan)
    } else {
        pitch:=surface==Bridge ? f32(201) : (surface==Ridge ? f32(169) : f32(135))
        tone(1,pitch,62,.085,.037,0,pan)
    }
}

// The crossing: four bars of 6/8. D-A-G across the first two strides,
// then a different way home. Each missing company takes its part away.
score_march :: proc() {
    if g.age==14 || g.age==93 {coast_air(g.age==14 ? -.46 : .46)}
    if g.age<10 || (g.age-10)%6!=0 {return}
    step:=(g.age-10)/6
    bar,pulse:=(step/6)%4,step%6
    bass:=[4]f32{146.83,116.54,130.81,110}
    root:=bass[bar]
    if pulse==0 {tone(0,root,root,.67,.038,0,-.14)}
    if pulse==3 && hex_of(1)>=0 {tone(1,root*1.5,root*1.5,.37,.03,0,.18)}
    if pulse==5 {
        if hex_of(3)>=0 {tone(0,112,59,.12,.036,0,field_pan(hex_of(3)))}
        if bar==1 && hex_of(4)>=0 {tone(0,349.23,349.23,.32,.027,0,field_pan(hex_of(4)))}
    }
    if pulse!=0 && pulse!=2 && pulse!=3 {return}
    tune:=[2][12]f32{
        {293.66,440,392,349.23,329.63,293.66,261.63,392,329.63,220,261.63,293.66},
        {293.66,440,392,293.66,349.23,293.66,392,329.63,261.63,329.63,293.66,220},
    }
    part:=bar*3+(pulse==0 ? 0 : (pulse==2 ? 1 : 2))
    hz:=tune[(g.s.turn+1)%2][part]
    high:=hex_of(2)>=0
    note:=high ? hz : hz*.5
    length:=pulse==0 ? f32(.33) : (pulse==2 ? f32(.14) : f32(.44))
    tone(high ? 1 : 0,note,note,length,high ? .047 : .036,0,.08)
}

score_report :: proc(t:int) {
    if g.notice!=0 && g.s.frame-g.notice_at<32 {return}
    if t==12 || t==79 {coast_air(t==12 ? .43 : -.43)}
    if g.b.deaths>0 {
        if t==42 {tone(0,110,110,.58,.033)}
        return
    }
    if g.b.won {
        if t==18 {tone(1,220,220,.19,.043)}
        if t==25 {
            tone(1,293.66,293.66,.33,.047)
            tone(0,146.83,146.83,.45,.04)
        }
    } else {
        if t==18 {tone(1,174.61,164.81,.32,.037)}
        if t==30 {tone(0,130.81,130.81,.55,.036)}
    }
}

score_verdict :: proc(t:int) {
    if g.s.outcome<0 {
        if t==0 {tone(1,146.83,138.59,.47,.049)}
        if t==17 {tone(0,110,82.41,.66,.043)}
        if t==66 {coast_air(-.41)}
        return
    }
    // The credited officer calls, the company answers at the salute, and
    // the march resolves in D major. Leave the last call almost unaccompanied.
    id:=g.previous.hero
    pan:=field_pan(hex_of(id))
    // Match the later salute when this province cost a commander's life.
    beat:=t-12*int(g.reserve[Last_Fall_Byte]!=0)
    if beat<0 {return}
    if id>=1 && id<=4 && hex_of(id)>=0 {
        crest_phrase(id,beat,.072,pan)
        crest_phrase(id,beat-85,.034,pan)
    }
    if beat>=29 && beat<=38 && (beat-26)%3==0 {
        q:=(beat-26)/3
        if q!=id && hex_of(q)>=0 {
            answer:=[4]f32{196,220,261.63,196}
            hz:=answer[q-1]
            tone(1,hz,hz,.096,.032,0,field_pan(hex_of(q)))
        }
    }
    switch beat {
    case 0: tone(0,110,110,.44,.058)
    case 13:
        tone(1,293.66,293.66,.31,.076,0,pan)
        tone(0,146.83,146.83,.44,.056)
    case 23: tone(1,440,440,.13,.072,0,pan*.5)
    case 28:
        tone(1,392,392,.35,.072)
        tone(0,130.81,130.81,.52,.055)
    case 40: tone(1,329.63,329.63,.16,.062)
    case 45:
        tone(1,369.99,369.99,.22,.074)
        tone(0,220,220,.41,.048)
    case 52: tone(1,440,440,.14,.066)
    case 57:
        tone(1,587.33,587.33,.56,.072)
        tone(1,293.66,293.66,.67,.049,0,-.22)
        tone(0,369.99,369.99,.61,.042,0,.22)
    case 76: coast_air(-.36)
    }
}

score_field :: proc() {
    t:=g.age
    switch g.s.phase {
    case 1: score_march()
    case 2:
        if t==0 {
            tone(1,164.81,110,.46,.053,0,field_pan(g.s.location))
            tone(0,82.41,82.41,.60,.046)
        }
        if t==20 {coast_air(field_pan(hex_of(g.ally)))}
        if t==36 {tone(0,110,146.83,.38,.04,0,field_pan(hex_of(g.foe)))}
        // Carry the actual initiative leader's first pitch across the cut.
        if t==48 && g.reserve[Approach_Byte]!=0 {
            id:=g.b.queue[0]
            if id>=1 && id<=8 && live(id) {
                v:=crest_voice(id)
                hz:=v.a*.5
                tone(v.wave,hz,hz,.42,.036,0,field_pan(hex_of(id)))
            }
        }
    case 4: score_report(t)
    case 5: score_verdict(t)
    }
}

kit_click :: proc(worn:bool,pan:f32=0) {
    tone(4,416,138,.044,.027,0,pan)
    if worn {tone(1,247,330,.078,.034,.028,pan)} else {tone(1,196,132,.087,.031,.023,pan)}
}

// Only committed purchases reach here. The council itself has no ticking score.
score_purchase :: proc(code,id:int) {
    v:=crest_voice(id)
    pan:=(f32(id)-2.5)*.18
    switch code {
    case 14,15:
        // Keep the officer's rhythm; let the new class finish the phrase.
        gap:=f32(v.gap)/30
        tone(v.wave,v.a*.5,v.a,gap,.061,0,pan)
        tone(v.wave,v.b,v.b,.33-gap,.064,gap,pan)
        tone(v.wave,v.c,v.c,.32,.067,.333,pan)
        crest_answer(id,.061,.46,pan)
    case 16:
        tone(1,184,92,.105,.054,0,pan)
        tone(1,232,116,.11,.046,.113,pan)
    case 17:
        // Restore the note that was missing at the fall.
        gap:=f32(v.gap)/20
        tone(0,v.a*.5,v.a,.32,.057,0,pan)
        tone(v.wave,v.a,v.a,gap,.05,.26,pan)
        tone(v.wave,v.b,v.b,.5-gap,.051,.26+gap,pan)
        tone(v.wave,v.c,v.c,.48,.059,.76,pan)
    case 18,19,38:
        kit_click(true,pan)
        tone(0,330,440,.18,.048,.08,pan)
    }
}
