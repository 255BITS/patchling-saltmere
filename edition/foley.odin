package game

// Grip, travelling tip and receiver all share the battle's 1000-unit stage.
sound_pan :: proc(x:f32)->f32 {return clamp(x/500-1,-.94,.94)}

score_spell :: proc(code,id:int) {
    if g.b.deaths>g.b.shown {return}
    pan:=sound_pan(g.b.f[id].x)
    if code==5 {
        tone(0,329.63,493.88,.25,.069,0,pan)
        tone(0,659.25,659.25,.29,.043,.095,pan)
    } else {
        tone(4,730,134,.082,.054,0,pan)
        tone(1,493.88,246.94,.19,.046,.037,pan)
        tone(4,355,94,.057,.032,.14,pan)
    }
}

sound_tell :: proc(l:^Lane) {
    b:=&g.b
    beat:=b.age-b.cut-1
    pan:=sound_pan(l.sx)
    if l.signature==1 || l.signature==2 {
        crest_phrase(l.source,beat,b.deaths>0 ? .042 : .052,pan)
    }
    if beat==0 {
        // A single low pedal under the call. Leave the flight unscored.
        roots:=[9]f32{146.83,130.81,82.41,130.81,92.50,73.42,98,123.47,87.31}
        if b.deaths>0 {
            coast_air(-pan)
        } else if l.source>=1 && l.source<=9 {
            hz:=roots[l.source-1]
            tone(0,hz,hz,.47,.034,0,-pan*.42)
        }
        if live(b.frozen) {tone(4,610,122,.09,.038,0,sound_pan(b.f[b.frozen].x))}
    }
    // Weight leaves the back foot when the protecting body starts its run.
    if b.interceptor!=0 && b.age==b.meet-22 {
        id:=b.interceptor
        at:=sound_pan(b.f[id].x)
        tone(4,123,474,.18,.037,0,at)
        if id==1 {
            v:=crest_voice(1)
            tone(v.wave,v.a,v.b,.16,.053,0,at)
            if mounted(1) {tone(1,155,63,.092,.051,.11,at)}
            if flying(1) {tone(4,173,452,.21,.032,.078,at)}
        }
    }
    if b.interceptor==1 && b.age==b.meet-19 && (accessory(1)==1 || accessory(1)==3) {
        kit_click(true,sound_pan(b.f[1].x))
    }
}

// The answering officer gets a quieter load and release, not a second solo.
sound_path :: proc(l:^Lane,front:bool) {
    dt:=g.b.age-l.launch
    if l.done || dt< -14 {return}
    pan:=sound_pan(l.sx)
    if dt<0 {
        hand:=&g.b.f[l.source]
        pan=sound_pan(l.sx+hand.x-hand.home_x)
    }
    gain:=front ? f32(.066) : f32(.035)
    if dt==-14 {
        if l.kind==0 {tone(4,l.source==5 ? 316 : 438,128,.049,gain,0,pan)}
        if l.kind==1 && !chime_lane(l) {tone(4,82,l.slow ? 642 : 435,.32,gain*.8,0,pan)}
    }
    // The hawk's second tooth closes only on a committed Heart Shot.
    if dt==-5 && l.source==5 && l.kind==0 && l.power>=6 {
        tone(1,226,117,.061,gain,0,pan)
        tone(4,522,201,.039,.032,.048,pan)
    }
    if dt==-10 {
        switch l.kind {
        case 0:
            if front {tone(1,140,l.source==5 ? 224 : 298,.23,.038,.027,pan)}
        case 1:
            if chime_lane(l) {
                hz:=l.source==4 ? f32(196) : f32(185)
                tone(0,hz,l.source==4 ? 329.63 : 246.94,.24,gain,0,pan)
            } else if front {
                tone(0,110,l.slow ? 494 : 294,.27,.047,0,pan)
            }
        case 2:
            if l.source==6 {
                tone(1,146.83,73.42,.15,gain,0,pan)
            } else if l.source==7 {
                tone(4,238,718,.115,gain*.8,0,pan)
            } else {tone(1,124,64,.116,gain,0,pan)}
        case 3:
            if l.heal>0 && l.source==8 {tone(0,246.94,369.99,.26,gain,0,pan)} else if l.heal>0 {
                tone(0,196,294,.26,gain,0,pan)
            }
        }
    }
    if !l.active {return}
    if dt==0 {
        switch l.kind {
        case 0:
            tone(4,l.source==5 ? 710 : 935,164,.093,gain,0,pan)
            if front {
                snap:=l.source==5 ? f32(249) : (l.job==2 ? f32(482) : f32(392))
                tone(1,snap,l.source==5 ? 78 : 113,.119,.056,0,pan)
            }
        case 1:
            if chime_lane(l) {
                tone(0,l.source==4 ? 523.25 : 369.99,293.66,.31,gain,0,pan)
            } else if l.slow {
                tone(1,246.94,493.88,.19,gain,0,pan)
            } else if l.strip {
                tone(0,146.83,440,.22,gain,0,pan)
            } else {
                tone(3,98,196,.20,gain*.74,0,pan)
            }
        case 2:
            crest:=l.source==7 ? f32(523) : (l.source==6 ? f32(312) : f32(396))
            tone(4,104,crest,.21,gain,0,pan)
            if front && mounted(l.source) {tone(1,138,56,.104,.05,.09,pan)}
        case 3:
            if l.heal>0 && l.source==8 {
                tone(0,369.99,293.66,.32,gain,0,pan)
            } else if l.heal>0 {
                tone(0,392,523.25,.28,gain,0,pan)
            } else {tone(1,164,246,.13,gain,0,pan)}
        }
    }
    if !front {return}
    // Follow the actual swept tip on both sides of the apex.
    pan=sound_pan(l.a.x)
    speed:=min(52,abs(l.a.vx)+abs(l.a.vy)*.5)
    lift:=clamp((l.sy-l.a.y)*.01,-.5,1)
    air:=clamp(430+speed*8+lift*126,310,930)
    if dt==l.duration/3 {
        switch l.kind {
        case 0: tone(4,315,air,.14,.051,0,pan)
        case 1: tone(4,161,254+speed*7,.16,.049,0,pan)
        case 2: tone(1,92,132+speed*4,.17,.044,0,pan)
        case 3: if l.heal>0 {tone(0,293.66,392,.15,.031,0,pan)}
        }
    }
    if dt==l.duration/2 && l.kind==0 {
        tone(1,air*.71,air*.48,.083,l.job==6 ? .044 : .032,0,pan)
    }
    if dt==l.duration*3/4 {
        switch l.kind {
        case 0: tone(4,air,201,.075,.039,0,pan)
        case 1: tone(0,222+speed*3,114,.085,.039,0,pan)
        case 2: tone(4,232,476+speed*8,.081,.056,0,pan)
        }
    }
}

// Stable representatives, picked from the entire commitment and not just the
// weapons launching this tick. A straggler never restarts the whole chorus.
sound_flights :: proc(main:^Lane) {
    b:=&g.b
    sound_path(main,true)
    answer:=false
    files:=[2]int{-1,-1}
    for i in 0..<b.n {
        if i==b.lead {continue}
        l:=&b.lanes[i]
        if l.source<10 {
            if !answer && faction(l.source)!=faction(main.source) {
                sound_path(l,false)
                answer=true
            } else if l.kind==0 && l.active && b.age==l.launch {
                tone(4,788,199,.084,.035,0,sound_pan(l.sx))
            }
            continue
        }
        side:=int(faction(l.source)<0)
        if l.kind==3 {continue}
        if files[side]<0 || l.sy>b.lanes[files[side]].sy {files[side]=i}
    }
    if b.interceptor!=0 && b.age==b.meet-22 {return}
    for i in files {
        if i<0 {continue}
        l:=&b.lanes[i]
        if !l.active || b.age!=l.launch {continue}
        snaps:=[3]f32{591,230,132}
        tone(4,snaps[l.kind],96,.079,.026,.019,sound_pan(l.sx))
    }
}

// Use the protection receipt, not excess damage discarded at zero HP.
sound_strike :: proc(i:int,front:bool) {
    l:=&g.b.lanes[i]
    pan:=sound_pan(l.a.x)
    share:=int(g.reserve[Hit_Share_Byte+i])-1
    glass:=l.kind!=3 && g.reserve[Ward_Share_Byte+i]>0
    caught:=l.kind!=3 && share>0 && (l.block>0 || l.amount==0)
    if !front || (i!=g.b.lead && l.source>=10 && !glass && !caught) {
        if glass {tone(0,659,494,.21,.041,.022,pan)} else if caught || l.kind==2 {
            tone(4,490,137,.065,.034,.024,pan)
        } else if l.kind==3 {
            if share>0 {tone(0,330,440,.21,.036,.046,pan)} else if l.amount>0 || front {tone(4,231,99,.06,.026,0,pan)}
        } else if l.kind==1 {
            tone(0,130,61,.21,.044,.025,pan)
        } else {tone(4,315,87,.079,.035,.023,pan)}
        return
    }
    if l.kind==3 {
        if share>0 {
            landing:=l.source==8 ? f32(293.66) : f32(392)
            tone(0,landing*.75,landing,.21,.061,0,pan)
            tone(0,landing*1.25,landing*1.25,.31,.043,.096,pan)
        } else if l.amount>0 {tone(1,293.66,220,.16,.049,0,pan)} else {tone(4,208,95,.05,.026,0,pan)}
        return
    }
    depth:=clamp((l.a.y-140)/270,0,1)
    weight:=clamp(.013*l.hit.j+.075*f32(l.amount),0,1)
    gain:=.058+.014*depth+.043*weight
    if glass {
        tone(0,659.25,493.88,.145,gain*.84,0,pan)
        tone(0,329.63,329.63,.30,.046,.067,pan)
        if l.amount>0 {tone(1,137,54,.104,.056,0,pan)}
    } else if caught || l.kind==2 {
        edge:=l.source==7 ? f32(683) : f32(814)
        tone(4,edge,128,.047,gain,0,pan)
        tone(1,151+weight*32,58,.109,gain*.78,0,pan)
        // The edge stops first. Only the struck metal keeps singing.
        ring:=caught ? f32(493.88) : f32(349.23)
        if !caught && l.source==6 {ring=392}
        if !caught && l.source==7 {ring=311.13}
        tone(0,ring,ring,caught ? .42 : .27,gain*.56,.098,pan)
    } else if l.kind==0 {
        tone(4,l.burn ? 468 : 369,76,.061,gain,0,pan)
        tone(1,142+weight*29,52,.108,gain*.89,0,pan)
    } else if chime_lane(l) {
        hz:=captain(l.source)==4 ? f32(261.63) : f32(185)
        tone(0,hz,hz*.75,.29,gain,0,pan)
        tone(1,hz*1.5,hz,.13,gain*.54,.037,pan)
    } else {
        tone(0,142+weight*48,53,.31,gain,0,pan)
        tone(4,l.slow ? 695 : 357,91,.13,gain*.65,0,pan)
    }
}

// One point of attention and a quieter answer, even with a dozen contacts.
sound_hits :: proc(main:^Lane) {
    b:=&g.b
    pick:=[2]int{-1,-1}
    priority:[2]f32
    for i in 0..<b.n {
        l:=&b.lanes[i]
        if !on_surface(l) {continue}
        if b.f[l.target].hp<=0 && b.f[l.target].down_at!=g.s.frame {continue}
        side:=int(faction(l.source)<0)
        depth:=clamp((l.a.y-140)/270,0,1)
        value:=1+depth*1.6+min(l.hit.j*.015,1)
        if l.amount>0 {value+=2}
        if l.source<10 {value+=4}
        if l.kind!=3 && g.reserve[Ward_Share_Byte+i]>0 {value+=10}
        if l.block>0 && g.reserve[Hit_Share_Byte+i]>1 {value+=9}
        if i==b.lead {value+=20}
        if l.kind==3 && l.amount==0 {value*=.1}
        if value>priority[side] {pick[side],priority[side]=i,value}
    }
    front:=int(priority[1]>priority[0])
    // An early or late file gets a single distant report. It must not
    // restart the full impact envelope over the featured weapon.
    near:=!main.miss && !on_surface(main) && (main.done ? b.age-main.impact<=5 : b.age>=b.meet-4)
    if pick[front]>=0 {sound_strike(pick[front],!near)}
    if !near && pick[1-front]>=0 {sound_strike(pick[1-front],false)}
}

// A fatal contact steals the mix. The officer's call breaks before note three.
sound_fall :: proc(id:int) {
    if id<1 || id>4 {return}
    f:=&g.b.f[id]
    dt:=g.s.frame-f.down_at
    if dt>8 {return}
    v:=crest_voice(id)
    pan:=sound_pan(f.x)
    if dt==0 {
        for i in 0..<g.b.n {
            l:=&g.b.lanes[i]
            if !on_surface(l) || l.target!=id || l.source!=f.killer {continue}
            at:=sound_pan(l.a.x)
            edge:=l.kind==2 ? f32(735) : (l.kind==0 ? f32(408) : f32(273))
            weight:=clamp(l.hit.j/35,0,1)
            tone(4,edge,72,.070,.093+.017*weight,0,at)
            tone(0,152,49,.18,.083+.029*weight,0,at)
            break
        }
    }
    if dt==1 {tone(v.wave,v.a,v.a,.024*f32(v.gap),.056,0,pan)}
    if dt==1+v.gap {tone(v.wave,v.b,v.b*.76,.078,.042,0,pan)}
}

score_wave :: proc(contacts:bool) {
    b:=&g.b
    if b.mourning!=0 {return}
    if b.deaths>b.shown {
        sound_fall(b.fallen[b.shown])
        return
    }
    main:=lead_lane()
    if main==nil {return}
    if contacts {
        sound_hits(main)
        return
    }
    if b.age<b.meet {
        sound_tell(main)
        if b.age>=b.meet-37 {sound_flights(main)}
    }
    if b.age==b.finish-18 {coast_air(-sound_pan(main.sx))}
    if b.age>b.meet {
        for id in 1..<5 {
            if !live(id) || b.f[id].item_at<=0 || g.s.frame-b.f[id].item_at!=11 {continue}
            kit_click(true,sound_pan(b.f[id].x))
            break
        }
    }
    if !main.done {return}
    if main.miss {
        if b.age==main.expiry && main.kind!=3 {
            tone(4,265,94,.14,.029,0,sound_pan(main.a.x))
        }
        return
    }
    f:=&b.f[main.target]
    dt:=b.age-main.impact
    pan:=sound_pan(f.x)
    // The sole catches at the end of the actual recoil, not at launch.
    if dt==7 && f.hp>0 && f.last_hit==g.s.frame-dt && (main.block>0 || main.kind==2) {
        drag:=clamp((abs(f.recoil_x)+abs(f.recoil_y))*.04,0,1)
        if drag>0 {tone(4,g.s.mission==1 ? 312 : 184,66,.12,.025+.017*drag,0,pan)}
    }
    if main.kind==1 && main.amount>0 && !chime_lane(main) {
        // Debris leaves the collision normal, then drops beside the receiver.
        if dt==5 {
            side:=clamp(sound_pan(main.a.x)-main.hit.nx*.13,-.94,.94)
            tone(1,main.slow ? 493.88 : 246.94,130,.097,.036,0,side)
        }
        if dt==10 {tone(4,main.slow ? 339 : 218,94,.083,.025,0,pan)}
    }
    if dt==12 && main.target<10 && f.hp<=0 && f.down_at==g.s.frame-dt {
        tone(1,174.61,110,.24,.047,0,pan)
        return
    }
    if dt==25 {
        if main.block>0 && main.target==1 && live(1) && g.reserve[Hit_Share_Byte+b.lead]>1 {
            crest_answer(1,.039,0,pan)
        } else if main.amount>0 && live(main.source) && main.source<10 {
            crest_answer(main.source,.033,0,sound_pan(b.f[main.source].x))
        }
    }
}
