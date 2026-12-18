package game

// Studio runtime. Stable numeric ABI for the saved world and the Python lab.
// There are no game rules here. All choices and visuals are authored in the
// other Odin files. One tick always represents 1/30 of a second.
import "base:runtime"
import "core:math"

Snapshot :: struct {
    phase,chapter,mission,frame,clash,won,lost,cp,turn,limit,setup,casts,decisions:int,
    beat,source,target,signature,casualties,allies,enemies,location,outcome,panel:int,
    hero:[4]Hero_Info,
}
Hero_Info :: struct {level,xp,line,star,hp,men,dead:int}
Model :: struct {
    a:[20][10]f32, b:[20]f32, c:[4][20]f32, d:[4]f32, z:[64][4]f32,
}
Land_Model :: struct {
    a:[40][12]f32, b:[40]f32, c:[210][40]f32, d:[210]f32, z:[64][12]f32,
}
// A compact conditional ParticleGAN shared between the lab and Odin. The
// saved networks are independent. The observation and key stay fixed per take.
Cine_Model :: struct {
    a:[32][10]f32, b:[32]f32, c:[8][32]f32, d:[8]f32, z:[64][4]f32,
}
studio_sample :: proc(m:^Cine_Model,key:int,features:[6]f32)->(result:[8]f32) {
    i:=studio_mix(key)&63
    h:[32]f32
    for j in 0..<32 {
        x:=m.b[j]
        for k in 0..<6 {x+=m.a[j][k]*features[k]}
        for k in 0..<4 {x+=m.a[j][6+k]*m.z[i][k]}
        h[j]=max(x,0.2*x)
    }
    for j in 0..<8 {
        x:=m.d[j]
        for k in 0..<32 {x+=m.c[j][k]*h[k]}
        result[j]=math.tanh(x)
    }
    return
}

// Bounded ballistic basis. Learned drag, lift, bend and time warp move the
// particle itself. Integral and derivative agree, also at either endpoint.
Flight :: struct {x,y,dx,dy,radius,energy,tail,spin:f32,observations:[6]f32}
flight :: proc(kind,key:int,ax,ay,bx,by,t,power,size:f32)->(f:Flight) {
    h:=max(1,size)
    x,y:=bx-ax,by-ay
    d:=max(1,math.sqrt(x*x+y*y))
    dir:=x/d
    k:=clamp(kind,0,3)
    p:=clamp(power,0,1)
    obs:=[6]f32{2*f32(int(k==0))-1,2*f32(int(k==1))-1,2*f32(int(k==2))-1,clamp(d/h*.25-1,-1,1),y/d,2*p-1}
    studio_calls[5]+=1
    c:=studio_sample(&studio_pack.flight,key,obs)
    a:=clamp(t,0,1)
    u:=a+a*(1-a)*(0.48*c[0]+0.18*c[1]*(1-2*a))
    speed:=1+(1-2*a)*0.48*c[0]+(1-6*a*(1-a))*0.18*c[1]
    factor:=min(h,d*.48)
    peak:=factor*(.44+.39*c[2])
    twist:=factor*.47*c[3]
    s:=4*u*(1-u)
    v:=4*(1-2*u)
    offset:=twist*(2*u-1)*s
    change:=twist*(2*s+(2*u-1)*v)
    f.x=ax+x*u-(y/d)*offset
    f.y=ay+y*u+dir*offset-peak*s
    f.dx=(x-(y/d)*change)*speed
    f.dy=(y+dir*change-peak*v)*speed
    f.radius=(.065+.047*c[4])*h
    f.energy=.7+.3*c[5]
    f.tail=.13+.09*c[6]
    f.spin=c[7]
    f.observations=obs
    return
}

// Drawing telemetry is passive. Game code determines targets, kinds, effects
// and real consequences. A stream ID links a moving particle to its owners.
trail :: proc(source,target,kind:int,f:Flight,px,py:f32,rgb:int,alpha:f32=1) {
    inputs:=f.observations
    host_trail(source,target,kind,f.x,f.y,px,py,f.radius,f.energy,rgb,alpha,rawptr(&inputs[0]))
}
direct :: proc(key,mood:int,progress,ax,ay,bx,by,height,w,h:f32,reduced:bool) {
    s:=max(1,w)
    r:=max(1,h)
    span:=abs(bx-ax)/s
    border:=min(min(ax,bx),s-max(ax,bx))/s
    m:=clamp(mood,0,4)
    obs:=[6]f32{2*span-1,clamp(4*border-1,-1,1),clamp(3*height/r-1,-1,1),
        f32(m)*.5-1,clamp(s/r-1.65,-1,1),clamp((by-ay)/r*2,-1,1)}
    studio_calls[6]+=1
    u:=studio_sample(&studio_pack.director,key,obs)
    host_lens(key,m,progress,ax,ay,bx,by,height,rawptr(&u[0]),int(reduced),rawptr(&obs[0]))
}
// Per-tick independent physical contacts. For simulation audits only.
// Invoke once when resolving a real action, never from paint.
contact :: proc(source,target,kind,amount:int){
    if studio_monitor {host_contact(source,target,kind,amount)}
    if studio_collect!=0 {
        h:=studio_trace.strikes
        trace:=[4]int{source,target,kind,amount}
        for v in trace {h=(h~u32(v))*16777619}
        studio_trace.strikes=h
    }
}
studio_monitor:bool

Outlook_Model :: struct {
    a:[28][36]f32, b:[28]f32, c:[4][28]f32, d:[4]f32, z:[64][4]f32,
}
Bundle :: struct {
    balance:[3]f32,
    players:[4]Model,
    terrain:Land_Model,
    flight,director:Cine_Model,
    prices:[12]f32,
    experts:[28]Model,
    forecasters:[5]Outlook_Model,
}
Trace :: struct {
    count:[4]int,
    rows:[4][256][10]f32,
    slots:[4][256]int,
    paths,strikes:u32,
    tiles:[9]int,
}
studio_pack : Bundle
studio_view : Snapshot
studio_trace : Trace
studio_variant : int
studio_collect : int
studio_audio : bool
studio_field : [210]f32
studio_mean,studio_scale : [3]f32
studio_terrain_seed : int

// The policies, gates, forecasters and spatial generator are trained
// by the studio. Exploratory actions exist only while collecting in the lab.
studio_mix :: proc(i:int)->int {
    v:=u32(i)
    v=(v~(v>>16))*0x7feb352d
    v=(v~(v>>15))*0x846ca68b
    return int((v~(v>>16))&0x7fffffff)
}
// All ranks use independently fitted conditional generators. A specialist
// handles its own unit. A second generator decides how much each command
// should follow its faction's policy for this observation.
studio_calls: [40]u32
@(export) studio_usage :: proc "c"()->rawptr {return &studio_calls}
// Tanh via the [7,6] Pade approximant and double-angle identity. Avoid
// thousands of host crossings in CPU-only, deterministic headless replays.
studio_gate :: proc(value:f32)->f32 {
    x:=clamp(value,-8,8)*.5
    y:=x*x
    t:=x*(135135+y*(17325+y*(378+y)))/(135135+y*(62370+y*(3150+28*y)))
    return (2*t)/(1+t*t)
}
studio_infer :: proc(m:^Model,ix:int,obs:[6]f32)->(out:[4]f32) {
    h: [20]f32
    for j in 0..<20 {
        x:=m.b[j]
        for k in 0..<6 {x+=m.a[j][k]*obs[k]}
        for k in 0..<4 {x+=m.a[j][6+k]*m.z[ix][k]}
        h[j]=max(x,.2*x)
    }
    for j in 0..<4 {
        x:=m.d[j]
        for k in 0..<20 {x+=m.c[j][k]*h[k]}
        out[j]=studio_gate(x)
    }
    return
}
policy :: proc(layer,side,key:int,features:[6]f32,role:int,escort:bool)->(action:[4]f32) {
    id:=layer*2+int(side<0)
    slot:=id*4+role
    if layer==1 && escort {slot+=8}
    ix:=studio_mix(key+id*233)&63
    if studio_collect==2 {
        for j in 0..<4 {action[j]=f32(studio_mix(key+j*7841+id+studio_variant)&65535)/32768-1}
    } else {
        doctrine:=studio_infer(&studio_pack.players[id],ix,features)
        unit:=studio_infer(&studio_pack.experts[slot],ix,features)
        router:=studio_infer(&studio_pack.experts[24+id],ix,features)
        studio_calls[id]+=1
        studio_calls[7+slot]+=1
        studio_calls[31+id]+=1
        for j in 0..<4 {
            share:=.5+.4*router[j]
            action[j]=doctrine[j]+share*(unit[j]-doctrine[j])
        }
    }
    if studio_collect!=0 {
        at:=studio_trace.count[id]%256
        row:=&studio_trace.rows[id][at]
        for j in 0..<6 {row[j]=features[j]}
        for j in 0..<4 {row[j+6]=action[j]}
        studio_trace.slots[id][at]=slot
        studio_trace.count[id]+=1
    }
    return
}

// Read-only projection made at the most recent clash report. It cannot
// inspect the future, draw randomness from the game, or choose for the player.
Studio_Outlook :: struct {observed:[32]f32, predictions:[5][4]f32}
studio_projection: Studio_Outlook
@(export) studio_outlook :: proc "c"()->rawptr {
    context=runtime.default_context()
    s:=inspect()
    obs: [32]f32
    for i in 0..<3 {
        obs[i]=2*f32(int(s.mission==i))-1
        obs[3+i]=2*f32(int(s.setup==i))-1
    }
    obs[6]=clamp(2*f32(s.turn)/f32(max(1,s.limit))-1,-1,1)
    obs[7]=clamp(f32(s.won-s.lost)*.45,-1,1)
    for p in 0..<4 {
        h:=s.hero[p]
        j:=8+p*6
        obs[j]=clamp(f32(h.hp)/10-1,-1,1)
        obs[j+1]=clamp(f32(h.men)/4-1,-1,1)
        obs[j+2]=clamp(f32(h.level)/3-1,-1,1)
        obs[j+3]=f32(h.line*3+h.star)*.25-1
        obs[j+4]=f32(gear(p,0))*(2.0/3.0)-1
        obs[j+5]=2*f32(h.dead)-1
    }
    studio_projection.observed=obs
    for i in 0..<5 {
        m:=&studio_pack.forecasters[i]
        base:[28]f32
        for j in 0..<28 {
            v:=m.b[j]
            for k in 0..<32 {v+=m.a[j][k]*obs[k]}
            base[j]=v
        }
        sum:[4]f32
        for n in 0..<64 {
            hidden:[28]f32
            for j in 0..<28 {
                v:=base[j]
                for k in 0..<4 {v+=m.a[j][32+k]*m.z[n][k]}
                hidden[j]=max(v,.2*v)
            }
            for j in 0..<4 {
                v:=m.d[j]
                for k in 0..<28 {v+=m.c[j][k]*hidden[k]}
                sum[j]+=studio_gate(v)
            }
        }
        for j in 0..<4 {studio_projection.predictions[i][j]=sum[j]/64}
        studio_calls[35+i]+=1
    }
    return &studio_projection
}
balance :: proc(index:int)->f32 {return studio_pack.balance[index]}
shop_price :: proc(p,k:int)->int {
    if p<0 || p>3 || k<1 || k>3 {return 0}
    return clamp(int(studio_pack.prices[3*p+k-1]),1,4)
}
studio_generate :: proc(seed:int) {
    studio_calls[4]+=1
    studio_terrain_seed=seed
    m:=&studio_pack.terrain
    ix:=studio_mix(seed)&63
    mid:[40]f32
    for j in 0..<40 {
        x:=m.b[j]
        for k in 0..<12 {x+=m.a[j][k]*m.z[ix][k]}
        mid[j]=max(x,x*0.2)
    }
    for j in 0..<210 {
        x:=m.d[j]
        for k in 0..<40 {x+=m.c[j][k]*mid[k]}
        studio_field[j]=math.tanh(x)
    }
    for k in 0..<3 {
        a, b := f32(0),f32(0)
        for i in 0..<70 {v:=studio_field[i+70*k]; a+=v; b+=v*v}
        a/=70
        studio_mean[k]=a
        studio_scale[k]=0.61/math.sqrt(max(b/70-a*a,0.00001))
    }
}
field :: proc(seed,x,y,channel:int)->f32 {
    if seed!=studio_terrain_seed {studio_generate(seed)}
    u,v:=(f32(x)+f32(y&1)*0.5)*9/39.5,f32(y)*6/27
    i,j:=clamp(int(u),0,8),clamp(int(v),0,5)
    h,k:=u-f32(i),v-f32(j)
    q:=channel*70+j*10+i
    a:=studio_field[q]*(1-h)+studio_field[q+1]*h
    b:=studio_field[q+10]*(1-h)+studio_field[q+11]*h
    return clamp(((a*(1-k)+b*k)-studio_mean[channel])*studio_scale[channel],-1,1)
}

@(export) studio_bundle :: proc "c"()->rawptr {return &studio_pack}
@(export) studio_size :: proc "c"()->int {return size_of(Bundle)}
@(export) studio_samples :: proc "c"()->rawptr {return &studio_trace}
@(export) studio_land :: proc "c"()->rawptr {return &studio_field}
@(export) studio_save :: proc "c"()->rawptr {return &g}
@(export) studio_bytes :: proc "c"()->int {return size_of(g)}
@(export) studio_boot :: proc "c"(seed,mission,collect,variation:int) {
    context=runtime.default_context()
    studio_variant=variation
    studio_trace.count={}
    studio_calls={}
    studio_trace.paths,studio_trace.strikes=2166136261,2166136261
    studio_trace.tiles={}
    studio_collect=collect
    studio_terrain_seed=-1
    studio_audio=false
    reset(seed,mission)
}
@(export) studio_step :: proc "c"(n:int,sound:int) {
    context=runtime.default_context()
    studio_audio=sound!=0
    studio_monitor=true
    studio_motion.n=0
    for i in 0..<n {tick()}
    studio_monitor=false
    studio_audio=false
}
@(export) studio_input :: proc "c"(code:int,x,y:f32,sound:int)->int {
    context=runtime.default_context()
    studio_audio=sound!=0
    ok:=command(code,x,y)
    studio_audio=false
    return int(ok)
}
@(export) studio_opportunity :: proc "c"()->int {
    context=runtime.default_context()
    return opportunity()
}
@(export) studio_info :: proc "c"()->rawptr {
    context=runtime.default_context()
    studio_view=inspect()
    return &studio_view
}
@(export) studio_name :: proc "c"(p,k,which:int)->u64 {
    context=runtime.default_context()
    s:=description(p,k,which)
    return (u64(len(s))<<32)|u64(uintptr(raw_data(s)))
}
@(export) studio_hex :: proc "c"(id:int)->int {
    context=runtime.default_context()
    return hex_of(id)
}
@(export) studio_rack :: proc "c"(p,k:int)->int {
    context=runtime.default_context()
    return gear(p,k)
}
@(export) studio_price :: proc "c"(p,k:int)->int {
    context=runtime.default_context()
    return shop_price(p,k)
}
@(export) studio_item :: proc "c"(p,k,which:int)->u64 {
    context=runtime.default_context()
    v:=item_text(p,k,which)
    return (u64(len(v))<<32)|u64(uintptr(raw_data(v)))
}
@(export) studio_cost :: proc "c"(i:int)->int {
    context=runtime.default_context()
    return terrain_cost(i)
}
@(export) studio_layout :: proc "c"()->int {return size_of(Snapshot)}
@(export) studio_present :: proc "c"(w,h,alpha,time:f32,reduced:int) {
    context=runtime.default_context()
    studio_used=0
    paint(w,h,alpha,time,reduced!=0)
}

// Text helpers use a small scratch arena reset by each paint. No allocator,
// WASI, system clock or heap required. Returned strings are for immediate use.
studio_text: [65536]u8
studio_used:int
num :: proc(n:int)->string {
    buf:[16]u8
    p:=len(buf)
    a:=abs(i64(n))
    for {
        p-=1
        buf[p]=u8(48+a%10)
        a/=10
        if a==0 {break}
    }
    if n<0 {p-=1;buf[p]='-'}
    if studio_used+16>len(studio_text){return "…"}
    lo:=studio_used
    studio_used+=copy(studio_text[lo:],buf[p:])
    return string(studio_text[lo:studio_used])
}
join :: proc(pieces:..string)->string {
    lo:=studio_used
    for s in pieces {
        if studio_used+len(s)>len(studio_text){return "…"}
        studio_used+=copy(studio_text[studio_used:],transmute([]u8)s)
    }
    return string(studio_text[lo:studio_used])
}
foreign import env "env"
foreign env {
    host_overlay :: proc "c"() ---
    host_contact :: proc "c"(source,target,kind,amount:int) ---
    host_trail :: proc "c"(source,target,kind:int,x,y,px,py,radius,energy:f32,rgb:int,a:f32,input:rawptr) ---
    host_lens :: proc "c"(key,mood:int,t,ax,ay,bx,by,height:f32,ptr:rawptr,reduced:int,input:rawptr) ---
    host_stamp :: proc "c"(rows:rawptr,n:int,palette:rawptr,x,y,w,h,a:f32,flip:int) ---
    host_glow :: proc "c"(x,y,rx,ry:f32,rgb:int,a:f32) ---
    host_box :: proc "c"(x,y,w,h:f32,rgb:int,a:f32) ---
    host_oval :: proc "c"(x,y,rx,ry:f32,rgb:int,a:f32) ---
    host_line :: proc "c"(x,y,u,v,width:f32,rgb:int,a:f32) ---
    host_tri :: proc "c"(x1,y1,x2,y2,x3,y3:f32,rgb:int,a:f32) ---
    host_text :: proc "c"(s:rawptr,n:int,x,y,px:f32,rgb,align:int,a,max_w:f32) ---
    host_pic :: proc "c"(id,frame,row:int,x,y,w,h,a:f32) ---
    host_audio :: proc "c"(wave:int,hz,end_hz,duration,gain,delay,pan:f32) ---
    host_mark :: proc "c"(id,side:int,x,y,size,alpha:f32) ---
    host_ui :: proc "c"(kind,slot,code,face,enabled:int,p:rawptr,n:int,q:rawptr,m:int) ---
}
end_shot :: proc(){host_overlay()}
stamp :: proc(rows:string,palette:[16]int,x,y,w,h:f32,a:f32=1,flip:bool=false){
    p:=palette
    host_stamp(raw_data(rows),len(rows),rawptr(&p[0]),x,y,w,h,a,int(flip))
}
glow :: proc(x,y,rx,ry:f32,rgb:int,a:f32=1){host_glow(x,y,rx,ry,rgb,a)}
box :: proc(x,y,w,h:f32,rgb:int,a:f32=1){host_box(x,y,w,h,rgb,a)}
oval :: proc(x,y,rx,ry:f32,rgb:int,a:f32=1){host_oval(x,y,rx,ry,rgb,a)}
line :: proc(x,y,u,v,width:f32,rgb:int,a:f32=1){host_line(x,y,u,v,width,rgb,a)}
tri :: proc(x1,y1,x2,y2,x3,y3:f32,rgb:int,a:f32=1){host_tri(x1,y1,x2,y2,x3,y3,rgb,a)}
label :: proc(s:string,x,y,px:f32,rgb:int,align:int=0,a:f32=1,max_w:f32=0){
    host_text(raw_data(s),len(s),x,y,px,rgb,align,a,max_w)
}
pic :: proc(id:int,x,y,w,h:f32,a:f32=1,frame:int=0,row:int=0){host_pic(id,frame,row,x,y,w,h,a)}
tone :: proc(wave:int,hz,end_hz,duration,gain:f32,delay:f32=0,pan:f32=0){
    if studio_audio {host_audio(wave,hz,end_hz,duration,gain,delay,pan)}
}
mark :: proc(id,side:int,x,y,size:f32,alpha:f32=1){host_mark(id,side,x,y,size,alpha)}
ui :: proc(kind,slot,code,face:int,enabled:bool,title,detail:string){
    host_ui(kind,slot,code,face,int(enabled),raw_data(title),len(title),raw_data(detail),len(detail))
}
header :: proc(title,goal:string){ui(0,0,0,0,true,title,goal)}
farewell :: proc(id:int,name,words:string,face:int=0){ui(7,0,id,face,true,name,words)}
caption :: proc(title,detail:string,face:int=0){ui(1,0,0,face,true,title,detail)}
button :: proc(slot,code:int,title,detail:string,enabled:bool=true){
    ui(2,slot,code,0,enabled,title,detail)
}
panel :: proc(title,body:string,face:int=0){ui(3,0,0,face,true,title,body)}
card :: proc(code:int,title,detail:string,enabled:bool=true,face:int=0){
    ui(4,0,code,face,enabled,title,detail)
}
badge :: proc(left,right:string){ui(5,0,0,0,true,left,right)}
// Both cells are emitted by the game from its actual initiative queue. Commanders
// share IDs with the other device calls. Zero denotes an event with no actor.
initiative_bar :: proc(active,following:string,actor_id,next_id:int){
    ui(8,0,next_id,actor_id,true,active,following)
}
chapter_banner :: proc(title,detail:string,face:int=0){ui(9,0,0,face,true,title,detail)}


// Batch reads keep the lab out of browser timing and preserve exact frame stops.
studio_tiles:[1120]int
studio_skills:[10]int
@(export) studio_grid :: proc "c"()->rawptr {
    context=runtime.default_context()
    for i in 0..<1120 {studio_tiles[i]=terrain_cost(i)}
    return &studio_tiles
}
@(export) studio_skills_used :: proc "c"()->rawptr {return &studio_skills}
@(export) studio_until :: proc "c"(n:int)->int {
    context=runtime.default_context()
    studio_audio=false
    studio_skills={}
    before:=inspect()
    for j in 0..<n {
        tick()
        after:=inspect()
        // Hash actual cell changes and physical contacts independently of
        // the policy scores. An altered score alone is never a game result.
        if studio_collect!=0 && (after.phase==1 || after.phase==2) {
            for a in 0..<9 {
                tile:=hex_of(a+1)
                if tile!=studio_trace.tiles[a] {
                    studio_trace.paths=(studio_trace.paths~u32(2048*a+tile+1))*16777619
                    studio_trace.tiles[a]=tile
                }
            }
        }
        if after.phase==3 && after.signature==1 && after.beat==3 && after.source>0 && after.source<10 {
            studio_skills[after.source]+=1
        }
        if before.phase!=after.phase || before.chapter!=after.chapter || before.won+before.lost!=after.won+after.lost {return j+1}
    }
    return n
}

KBody :: struct {x,y,vx,vy,r,inv:f32}
KHit :: struct {t,nx,ny,j:f32}

// Read-only measurements. The game calls motion_step on bodies in its
// saved attack lanes. Stepping, collision, impulses and all rules are Odin.
Studio_Sweep :: struct {
    source,target,kind,offset:int,
    before,receiver,after,other:KBody,
    hit:KHit,
    ax,ay,dt,e,mu:f32,
}
studio_motion:struct{n:int,rows:[160]Studio_Sweep}
studio_observe:bool
@(export) studio_forces :: proc "c"()->rawptr {
    studio_observe=true
    return &studio_motion
}
motion_step :: proc(source,target,kind:int,a,b:^KBody,ax,ay,dt,e,mu:f32)->KHit {
    if !studio_observe || !studio_monitor || studio_motion.n>=len(studio_motion.rows) {
        return advance_pair(a,b,ax,ay,dt,e,mu)
    }
    row:=&studio_motion.rows[studio_motion.n]
    studio_motion.n+=1
    row.source=source
    row.target=target
    row.kind=kind
    row.offset=int(uintptr(a))-int(uintptr(&g))
    row.before,row.receiver=a^,b^
    row.ax,row.ay,row.dt,row.e,row.mu=ax,ay,dt,e,mu
    row.hit=advance_pair(a,b,ax,ay,dt,e,mu)
    row.after,row.other=a^,b^
    return row.hit
}
