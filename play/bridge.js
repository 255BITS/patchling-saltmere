// Inlined by tools/build.py, so a dropped connection cannot strand a
// separate loader dependency. Only the static host needs these helpers.
async function transfer(request) {
  for (const delay of [350, 1200]) {
    try {
      return await request();
    } catch (error) {
      // A disconnected fetch rejects with TypeError. A broken image
      // rejects decode() with EncodingError. Never retry game logic.
      if (!['TypeError', 'NetworkError', 'EncodingError'].includes(error.name)) throw error;
      await new Promise(resolve => setTimeout(resolve, delay));
    }
  }
  return request();
}

function downloadFile(url, options) {
  return transfer(async () => {
    const response = await fetch(url, options);
    // Preserve HTTP errors for the caller. Read inside the retry boundary
    // as a connection can break after the headers have arrived.
    if (!response.ok) return response;
    return new Response(await response.blob());
  });
}

function downloadArt(path) {
  return transfer(async () => {
    const image = new Image();
    image.src = path;
    await image.decode();
    return image;
  });
}

// Browser device adapter. Odin supplies every scene, string, action and position.
const el=id=>document.getElementById(id), cnv=el('screen');
let ctx=cnv.getContext('2d',{alpha:false});
const decode=new TextDecoder(), assets=new Map, colors=new Map;
const low=matchMedia('(prefers-reduced-motion: reduce)');
let mod, meta, mem, bytes, w=0,h=0,ratio=1,prefs='',saveKey='',speed=1,paused=false, muted=true;
let overlay=false,clock=0,lag=0,lastTime=0,lastWrite=0,sound,amp,noise,changed=true,failed=false;
let dom=[],slots=[],items=[],marks=[],inks=[],lettering=[],badValues=0,queued=0;
const probe=false;
function read(ptr,size){return decode.decode(bytes.subarray(ptr,ptr+size))}
function color(n){
 n=n&16777215;
 let c=colors.get(n);if(c)return c;
 c='#'+n.toString(16).padStart(6,'0');if(colors.size<4096)colors.set(n,c);return c;
}
const opacity=a=>Math.max(0,Math.min(1,a));
function brush(rgb,a){ctx.globalAlpha=opacity(a);ctx.fillStyle=color(rgb)}
// The artist supplies palette and pixels in Odin. Limit the sprite cache
// and use a real scale-independent canvas for each distinct drawing.
const stamps=new Map;
// The WASM stack is mutable. Check the complete palette AND the source
// pixels on every hit, even when a pointer is reused by the next draw.
// This small front cache avoids decoding/hash-building strings repeatedly.
// It keeps no canvas references. The 384-image cap below still applies.
const recent=new Array(128);
let words,view;
function knownStamp(entry,ptr,n,p){
 if(!entry||entry.ptr!==ptr||entry.n!==n)return false;
 for(let i=0;i<16;i++)if(words[p+i]!==entry.inks[i])return false;
 let i=0;
 for(;i+4<=n;i+=4)if(view.getUint32(ptr+i,true)!==entry.src.getUint32(i,true))return false;
 for(;i<n;i++)if(bytes[ptr+i]!==entry.src.getUint8(i))return false;
 return true
}
let pixelCount=0,lightCount=0;
function host_stamp(ptr,n,ptrColors,x,y,width,height,a,flip){
 if(!n||n>16770||!(a>0&&width&&height))return;
 if(!view||view.buffer!==mem.buffer){
  bytes=new Uint8Array(mem.buffer);words=new Uint32Array(mem.buffer);view=new DataView(mem.buffer)
 }
 const index=ptrColors>>>2;
 const hash=Math.imul(ptr^n^words[index+2]^words[index+5]^words[index+9],0x9e3779b9)>>>25;
 const hit=recent[hash];
 let im=knownStamp(hit,ptr,n,index)&&stamps.get(hit.key);
 if(!im){
  const rows=read(ptr,n),palette=new Uint32Array(mem.buffer,ptrColors,16);
  const key=rows+';'+palette.join(',');
  recent[hash]={ptr,n,key,inks:palette.slice(),src:new DataView(bytes.slice(ptr,ptr+n).buffer)};
  im=stamps.get(key);
  if(!im){
   const parts=rows.trim().split(/[|\n]/),sw=Math.min(128,Math.max(...parts.slice(0,128).map(s=>s.length))),sh=Math.min(128,parts.length);
   if(!sw||!sh)return;
   im=document.createElement('canvas');im.width=sw;im.height=sh;
   const brush=im.getContext('2d'),raw=brush.createImageData(sw,sh);
   for(let i=0;i<sh;i++){
    const s=parts[i].toUpperCase();
    for(let k=0;k<Math.min(sw,s.length);k++){
     const v='0123456789ABCDEF'.indexOf(s[k]);if(v<0)continue;
     const p=4*(i*sw+k),c=palette[v];
     raw.data[p]=c>>16&255;raw.data[p+1]=c>>8&255;raw.data[p+2]=c&255;raw.data[p+3]=255
    }
   }
   brush.putImageData(raw,0,0);
   if(stamps.size>=384)stamps.delete(stamps.keys().next().value);
   stamps.set(key,im)
  }
 }
 if(probe)pixelCount++;
 ctx.imageSmoothingEnabled=false;ctx.globalAlpha=opacity(a);
 if(flip){ctx.save();ctx.translate(x+width,y);ctx.scale(-1,1);ctx.drawImage(im,0,0,width,height);ctx.restore()}
 else ctx.drawImage(im,x,y,width,height)
}
// Both inference networks run inside the game WASM. This device just
// projects an anchored view and composites the requested physical trails.
let lens=null,streaks=[],contacts=[],xform=[1,0,0],film=null,lastShot=null,blending=0;
const ease=t=>{t=opacity(t);return t*t*(3-2*t)};
const pointX=x=>x*xform[0]+xform[1],pointY=y=>y*xform[0]+xform[2];
const numeric=(ptr,n)=>Array.from(new Float32Array(mem.buffer,ptr,n));
function host_contact(source,target,kind,amount){
 if(probe&&contacts.length<96)contacts.push([source,target,kind,amount,labTick])
}
let labTick=0;
function host_lens(key,mood,t,x,y,u,v,size,ptr,reduced,obs){
 if(lens||!(size>0))return;
 const c=new Float32Array(mem.buffer,ptr,8),q=opacity(t);
 const rise=.515+.095*c[3],fall=.685+.122*c[4];
 const envelope=ease((q-.048-.038*c[6])/rise)*ease((1-q)/Math.max(.13,1-fall+.035*c[7]));
 const desired=reduced||low.matches?0:.109*(1+c[0])*envelope;
 const follow=.5+.14*c[1]+.16*c[5]*(q-.5);
 const cx=x+(u-x)*follow,cy=y+(v-y)*follow-size*(.48+.16*c[2]);
 const edge=(base,lo,hi,limit)=>{
  const a=lo>base?1:(lo-Math.min(.036*limit,Math.max(0,lo)*.75))/Math.max(1,base-lo);
  const b=hi<base?1:((limit-hi)-Math.min(.036*limit,Math.max(0,limit-hi)*.75))/Math.max(1,hi-base);
  return Math.max(0,Math.min(a,b))
 };
 const px=Math.max(0,Math.min(w,cx)),py=Math.max(0,Math.min(h,cy));
 const z=Math.min(desired,edge(px,Math.min(x,u)-size*.18,Math.max(x,u)+size*.18,w),
          edge(py,Math.min(y,v)-size,Math.max(y,v)+size*.07,h));
 xform=[1+z,-px*z,-py*z];ctx.transform(1+z,0,0,1+z,-px*z,-py*z);
 lens=probe?{key,mood,t,desired,z,ax:x,ay:y,bx:u,by:v,size,xform,obs:numeric(obs,6)}:true
}
function host_trail(source,target,kind,x,y,px,py,r,energy,rgb,a,obs){
 if(!(a>.001&&r>0))return;
 const dx=x-px,dy=y-py,len=Math.hypot(dx,dy);
 if(len<.1)return;
 const c=color(rgb),rad=Math.min(55,Math.max(1,r)),nx=-dy/len*rad,ny=dx/len*rad;
 ctx.save();ctx.globalCompositeOperation='lighter';
 const g=ctx.createLinearGradient(px,py,x,y);
 g.addColorStop(0,c+'00');g.addColorStop(.76,c+'91');g.addColorStop(1,c);
 ctx.fillStyle=g;ctx.globalAlpha=opacity(a*energy);
 ctx.beginPath();ctx.moveTo(px,py);ctx.lineTo(x+nx,y+ny);ctx.lineTo(x-nx,y-ny);ctx.closePath();ctx.fill();
 ctx.lineWidth=Math.max(.7,rad*.27);ctx.strokeStyle=g;ctx.beginPath();ctx.moveTo(px,py);ctx.lineTo(x,y);ctx.stroke();
 ctx.restore();
 if(probe&&streaks.length<120)streaks.push([source,target,kind,pointX(x),pointY(y),rad,energy,numeric(obs,6),a])
}
// The user can freeze the transfer or change speed without interrupting
// continuity. Keep the moving HUD outside the optical dissolve. No zoom
// or image distortion when switching between two different projections.
function beforeScene(){
 const raw=new Int32Array(mem.buffer,mod.studio_info(),23);
 const shot={phase:raw[0],tick:raw[3],chapter:raw[1],place:raw[20],clash:raw[4]};
 const old=lastShot;lastShot=shot;blending=0;
 if(!old||shot.tick<old.tick||shot.chapter!==old.chapter||!shot.tick||low.matches||shot.tick-old.tick>15)film=null;
 else if((old.phase===2&&shot.phase===3)||(old.phase===3&&shot.phase===4)||(old.phase===4&&shot.phase===5)){
  const sheet=document.createElement('canvas');sheet.width=cnv.width;sheet.height=cnv.height;
  sheet.getContext('2d',{alpha:false}).drawImage(cnv,0,0);
  film={sheet,start:shot.tick,span:shot.phase===5?10:15,phase:shot.phase}
 }
 if(film&&(shot.phase!==film.phase||film.sheet.width!==cnv.width||film.sheet.height!==cnv.height||shot.tick-film.start>=film.span))film=null;
 lens=null;xform=[1,0,0];streaks=[];
 ctx.save()
}
function afterScene(){
 ctx.restore();
 if(!film)return;
 const t=(lastShot.tick-film.start+lag)/film.span;
 blending=1-ease(t);
 ctx.save();ctx.globalAlpha=blending;ctx.setTransform(1,0,0,1,0,0);ctx.drawImage(film.sheet,0,0);ctx.restore()
}

function host_glow(x,y,rx,ry,rgb,a){
 if(!(a>0&&rx>0&&ry>0))return;
 if(probe)lightCount++;
 const c=color(rgb);ctx.save();ctx.translate(x,y);ctx.scale(rx,ry);ctx.globalAlpha=opacity(a);
 const g=ctx.createRadialGradient(0,0,0,0,0,1);
 g.addColorStop(0,c);g.addColorStop(.42,c+'89');g.addColorStop(1,c+'00');
 ctx.fillStyle=g;ctx.fillRect(-1,-1,2,2);ctx.restore()
}
function host_box(x,y,width,height,rgb,a){brush(rgb,a);ctx.fillRect(x,y,width,height)}
function host_oval(x,y,rx,ry,rgb,a){
 if(rx<=0||ry<=0)return;
 brush(rgb,a);ctx.beginPath();ctx.ellipse(x,y,rx,ry,0,0,Math.PI*2);ctx.fill()
}
function host_tri(x,y,x2,y2,x3,y3,rgb,a){
 brush(rgb,a);ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(x2,y2);ctx.lineTo(x3,y3);ctx.closePath();ctx.fill()
}
function host_line(x,y,u,v,width,rgb,a){
 if(width<=0)return;
 ctx.globalAlpha=opacity(a);ctx.strokeStyle=color(rgb);ctx.lineWidth=width;
 ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(u,v);ctx.stroke()
}
function host_text(ptr,n,x,y,px,rgb,align,a,maxWidth){
 if(!n||a<=0||px<=0)return;
 const txt=read(ptr,n);brush(rgb,a);
 ctx.font='bold '+px+'px system-ui';ctx.textAlign=align<0?'left':align>0?'right':'center';
 ctx.textBaseline='middle';ctx.strokeStyle='#081222e3';ctx.lineWidth=Math.max(2,px*.19);
 const cap=maxWidth>0?maxWidth:1e5;
 ctx.strokeText(txt,x,y,cap);ctx.fillText(txt,x,y,cap);
 if(probe&&a>.5){
  const size=ctx.measureText(txt).width,len=Math.min(size,cap);
  lettering.push({t:txt,x:pointX(x-(align<0?0:align>0?len:len/2)),y:pointY(y-px/2),w:len*xform[0],h:px*xform[0],fit:Math.min(1,len/Math.max(1,size))})
 }
}
function host_pic(id,pose,row,x,y,width,height,a){
 const im=assets.get(id);if(!im||a<=0||!width||!height)return;
 ctx.globalAlpha=opacity(a);ctx.imageSmoothingEnabled=true;ctx.imageSmoothingQuality='medium';
 const flip=width<0,ox=x,oy=y;
 if(flip){ctx.save();ctx.translate(x-width,y);ctx.scale(-1,1);x=0;y=0;width=-width}
 if(id>=400&&id<=600){
  const n=im.naturalWidth/3,count=3*im.naturalHeight/n,k=((pose%count)+count)%count;
  ctx.drawImage(im,(k%3)*n,Math.floor(k/3)*n,n,n,x,y,width,height);
 }else if(id>=100&&id<400){
  const n=im.naturalWidth/12;
  ctx.drawImage(im,(pose%12+12)%12*n,(row%6+6)%6*n,n,n,x,y,width,height);
 }
 else ctx.drawImage(im,x,y,width,height);
 if(flip)ctx.restore();
 if(probe&&id>=100&&id<600)inks.push([id,pointX(ox),pointY(oy),width*xform[0],height*xform[0],a,pose,row]);
}
function host_mark(id,team,x,y,size,a){if(probe)marks.push([id,team,pointX(x),pointY(y),size*xform[0],a])}
function host_ui(kind,slot,code,face,enabled,p,n,q,m){
 const row={code,face,enabled:!!enabled,title:read(p,n),detail:read(q,m)};
 if(kind===2)slots[slot]=row;else if(kind===4)items.push(row);else dom[kind]=row;
}
function audioInit(){
 if(!sound && window.AudioContext){
  sound=new AudioContext();amp=sound.createGain();amp.gain.value=.46;
  const limiter=sound.createDynamicsCompressor();limiter.threshold.value=-14;limiter.ratio.value=6;
  amp.connect(limiter);limiter.connect(sound.destination);
  noise=sound.createBuffer(1,sound.sampleRate,sound.sampleRate);const samples=noise.getChannelData(0);
  let z=27;for(let i=0;i<samples.length;i++){z=(Math.imul(1664525,z)+1013904223)>>>0;samples[i]=z/2147483648-1}
 }
 if(sound?.state==='suspended'&&!paused&&!muted&&!document.hidden)sound.resume().catch(()=>{})
}
function host_audio(wave,hz,endHz,duration,gain,delay,pan){
 if(muted||paused||!sound||gain<=0||queued++>60)return;
 const a=sound.currentTime+Math.min(Math.max(delay,0),5)/speed, b=a+Math.min(6,Math.max(.03,duration));
 const osc=wave===4?sound.createBufferSource():sound.createOscillator();
 const env=sound.createGain(),lr=sound.createStereoPanner();lr.pan.value=Math.min(1,Math.max(-1,pan));
 if(wave===4){osc.buffer=noise;osc.loop=true}
 else {osc.type=['sine','triangle','square','sawtooth'][wave]||'sine';
  osc.frequency.setValueAtTime(Math.max(20,Math.min(16000,hz)),a);
  osc.frequency.exponentialRampToValueAtTime(Math.max(20,Math.min(16000,endHz)),b)}
 env.gain.setValueAtTime(0,a);env.gain.linearRampToValueAtTime(Math.min(gain,.7),a+.009);
 env.gain.exponentialRampToValueAtTime(.00006,b);osc.connect(env).connect(lr).connect(amp);
 osc.start(a);osc.stop(b+.01)
}
function audioState(){
 if(!sound)return;
 if(paused||muted||document.hidden)sound.suspend().catch(()=>{});
 else sound.resume().catch(()=>{})
}
function host_overlay(){ctx.setTransform(ratio,0,0,ratio,0,0);xform=[1,0,0]}
const env={host_overlay,host_trail,host_lens,host_contact,host_stamp,host_glow,host_audio,host_ui,host_text,host_box,host_line,host_tri,host_oval,host_pic,host_mark};
for(const f of ['abs','sin','cos','acos','asin','tan','atan','atan2','log','log2','log10','exp','sqrt','cbrt','pow','tanh','sinh','cosh','trunc','floor','ceil','round']){
 env[f]=env[f+'f']=Math[f]
}
env.fabs=env.fabsf=Math.abs;env.fmod=env.fmodf=(a,b)=>a%b;

function text(node,value){if(node.textContent!==value)node.textContent=value}
function face(node,id){
 const src=id>0?assets.get(id)?.src:null;node.hidden=!src;
 if(src&&node.src!==src)node.src=src
}
function patch(container,rows,kind){
 const list=el(container);
 while(list.childElementCount>rows.length)list.lastChild.remove();
 for(let i=0;i<rows.length;i++){
  const v=rows[i];let b=list.children[i];
  if(!b){b=document.createElement('button');b.type='button';b.dataset.slot=kind+'-'+i;
   if(kind==='card')b.append(document.createElement('img'));
   b.append(document.createElement('strong'),document.createElement('span'));
   b.addEventListener('click',()=>{dispatch(b)});
   list.append(b)
  }
  b.hidden=false;b.style.visibility=v?'visible':'hidden';b.disabled=!v?.enabled;
  if(!v){delete b.dataset.code;continue}
  b.dataset.code=String(v.code);
  b.title=kind==='nav'?v.detail:'';
  if(kind==='card'&&(v.code===3||v.code===4))b.setAttribute('aria-pressed',String(v.title.includes('✓')));
  else b.removeAttribute('aria-pressed');

  if(kind==='card'){face(b.firstElementChild,v.face);b.firstElementChild.alt=''}
  text(b.lastElementChild.previousElementSibling,v.title);text(b.lastElementChild,v.detail);
  b.lastElementChild.hidden=!v.detail;
 }
}
// The browser only arranges Odin's commands and previews them before a purchase.
// All decisions, gear ownership, prices and state changes stay in the module.
const home=new Map([[26,'Deploy'],[7,'Party'],[28,'Inventory'],[8,'Shop']]);
const decodeName=bits=>read(Number(bits&4294967295n),Number(bits>>32n));
const heroString=(p,k,d)=>decodeName(mod.studio_name(p,k,d));
const rosterState=()=>new Int32Array(mem.buffer,mod.studio_info(),51);
function identity(p,state){
 const ix=23+p*7;
 const [level,xp,line,star,hp,men,dead]=state.subarray(ix,ix+7);
 const job=star?2*line+star:line;
 return {level,xp,line,star,hp,men,dead,job,name:heroString(p,job,4),role:heroString(p,job,0)}
}
// The only source of career, price, coverage and outcome data is the
// compiled game. This view previews seven careers, but cannot grant one.
function posed(node,id,cell){
 const img=assets.get(id);
 node.hidden=!img;
 if(!img)return;
 const count=img.naturalHeight/(img.naturalWidth/3);
 cell=cell%(count*3);
 node.style.backgroundImage='url("'+img.src+'")';
 node.style.backgroundSize='300% '+count*100+'%';
 node.style.backgroundPosition=(cell%3)*50+'% '+Math.floor(cell/3)*100/Math.max(1,count-1)+'%'
}
function gem(node,p,k){
 node.hidden=true;
 if(p<0||p>3||k<1||k>3)return;
 posed(node,551+Math.floor(p/2),(p%2)*3+k-1)
}
function illustratedCard(button,p,k){
 button.querySelector('.relic')?.remove();
 if(!k||p<0||p>3)return;
 const emblem=document.createElement('i');emblem.className='relic';emblem.setAttribute('aria-hidden','true');
 gem(emblem,p,k);
 if(emblem.hidden)return;
 button.firstElementChild.hidden=true;
 button.firstElementChild.after(emblem)
}
function keepsakes(state){
 const rail=el('baggage');rail.replaceChildren();
 for(let i=0;i<4;i++){
  const a=identity(i,state),k=mod.studio_rack(i,0);
  const slot=document.createElement('div'),image=document.createElement('img');
  image.alt='';face(image,i+1);
  const name=document.createElement('strong'),wear=document.createElement('span'),plate=document.createElement('i');
  const gear=k?decodeName(mod.studio_item(i,k,0)):'Empty slot';
  text(name,a.name);text(wear,gear);
  plate.className='relic';plate.setAttribute('aria-hidden','true');gem(plate,i,k);
  slot.toggleAttribute('data-dead',!!a.dead);
  slot.append(image,name,wear,plate);rail.append(slot)
 }
}
function trajectory(p){
 const q=identity(p,rosterState());
 text(el('careerName'),q.name+'  ·  Lv '+q.level);face(el('careerFace'),p+1);
 const fighter=el('branchArt').firstElementChild;
 posed(fighter,401+p,3);el('branchArt').hidden=fighter.hidden;
 const root=el('trunk'),[left,right]=el('limbs').children;
 for(const n of [root,left,right])n.replaceChildren();
 const nodes=[];
 function show(job){
  nodes.forEach((node,i)=>node.setAttribute('aria-pressed',String(i===job)));
  const tier=job===0?1:job<3?2:3,path=job===0?0:job<3?job:Math.floor((job-1)/2);
  const now=job===q.job,other=(path&&q.line&&q.line!==path)||(tier===3&&q.star&&!now);
  const passed=!now&&!other&&tier<(q.star?3:q.line?2:1);
  const desc=now?'Current class':other?'Other path':passed?'Previous class':
   'Level '+tier+(tier===3?'  ·  from '+heroString(p,path,0):'');
  const parts=el('jobDetails').children;
  text(parts[0],desc+'    /    '+heroString(p,job,0));
  text(parts[1],heroString(p,job,1));
  text(parts[2],heroString(p,job,2));
  text(parts[3],'Troops   ·   '+heroString(p,job,3));
  el('jobDetails').dataset.job=String(job)
 }
 for(let j=0;j<7;j++){
  const node=document.createElement('button');node.type='button';
  const title=heroString(p,j,0);
  text(node,title);
  node.setAttribute('aria-label',title+(q.job===j?', current class':''));
  if(q.job===j)node.setAttribute('aria-current','step');
  if(j===0)root.append(node);else if(j===1||j===3||j===4)left.append(node);else right.append(node);
  node.onclick=()=>show(j);nodes.push(node)
 }
 show(q.job);el('career').showModal();el('career').scrollTop=0
}
function folio(panel,p,person,state){
 const deployment=panel===26;
 el('sceneEntry').hidden=!deployment;
 el('baggage').hidden=panel!==28;
 if(panel===28)keepsakes(state);
 el('pathLink').hidden=!person;
 el('pathLink').dataset.owner=String(p);
 el('duelist').hidden=true;
 if(person){
  const hero=el('duelist');
  posed(hero,401+p,panel===8?0:1);
  if(person.dead)hero.hidden=true;
  text(el('pathLink'),'Class paths');
 }
 el('lookAhead').hidden=!deployment
}
function bindFolio(){
 el('pathLink').onclick=()=>trajectory(+el('pathLink').dataset.owner);
 el('treeExit').onclick=()=>el('career').close();
 el('lookAhead').onclick=()=>openVision(false);
 el('tryIt').onclick=()=>openVision(true);
 el('visionExit').onclick=closeVision;
 el('laterReveal').onclick=toggleHorizon;
 el('trialOn').onclick=()=>toggleTraining(false);
 el('trialOff').onclick=()=>toggleTraining(true);
 el('vision').oncancel=e=>{e.preventDefault();closeVision()};
 el('visionPlay').onclick=()=>{
  const f=vision;if(!f)return;
  if(f.frame>=f.end)seekVision(0);
  f.play=!f.play;f.last=0;frameVision()
 };
 el('visionSeek').oninput=e=>{
  if(!vision)return;
  vision.play=false;seekVision(+e.target.value);frameVision()
 };
 [...el('dreamTabs').children].forEach((b,i)=>b.onclick=()=>selectVision(i))
}

// Foresight is a read-only fork. A single WASM module, two completely
// separate memories. Never call send, offer, store or audio in the fork.
let compiled,mirror,vision=null,alternatives=[],visionFrame=0;
let openingClips=null,laterClips=null;
function echo(){
 if(!mirror)mirror=new WebAssembly.Instance(compiled,{env:{...env,host_audio(){},host_contact(){}}}).exports;
 return mirror
}
const shadowState=m=>new Int32Array(m.memory.buffer,m.studio_info(),51).slice();
function shadowData(m){
 return new Uint8Array(m.memory.buffer,m.studio_save(),m.studio_bytes())
}
const modelsOf=m=>new Uint8Array(m.memory.buffer,m.studio_bundle(),m.studio_size());
const tacticSpec={"size":146468,"allies":[[12,2240],[4492,2240],[55588,2240],[57828,2240],[60068,2240],[62308,2240],[73508,2240],[75748,2240],[77988,2240],[80228,2240],[91428,2240],[93668,2240],[95908,2240],[98148,2240],[109348,2240],[113828,2240]]};
function copyPolicies(m,off){
 const weights=modelsOf(m);
 weights.set(modelsOf(mod));
 if(!off)return;
 if(weights.length!==tacticSpec.size||tacticSpec.allies.length!==16)throw Error('Unexpected policy layout');
 for(const [i,n] of tacticSpec.allies)weights.fill(0,i,i+n)
}
function glimpse(code,caption,off=false){
 const m=echo();
 copyPolicies(m,off);
 m.studio_boot(meta.seed,0,0,0);
 shadowData(m).set(shadowData(mod));
 new Uint32Array(m.memory.buffer,m.studio_usage(),40).fill(0);
 const act=n=>{if(!m.studio_input(n,0,0,0))throw Error('That plan is unavailable')};
 if(code)act(code);
 let at=shadowState(m);
 if(at[22]&&at[22]!==26)act(9);
 let next=false;
 for(let i=0;i<100;i++){
  const a=shadowState(m);
  if(a[0]===3)break;
  if(a[0]===0){
   if(next)throw Error('No clash on this route');
   if(i)next=true;
   act(1);
  }else m.studio_until(3600)
 }
 return readClash(m,code,caption,next,off)
}
function readClash(m,code,caption,next,off){
 const start=shadowState(m);
 if(start[0]!==3)throw Error('No approaching clash');
 const entry=shadowData(m).slice();
 let end=0,contact=0,report=start;
 while(end<1800&&report[0]===3){
  m.studio_step(1,0);end++;report=shadowState(m);
  if(!contact&&report[13]===3)contact=end
 }
 if(end<2||report[0]!==4)throw Error('No clash report yet');
 const raw=new Float32Array(m.memory.buffer,m.studio_outlook(),52);
 const outlook=Array.from(raw.subarray(32));
 const calls=Array.from(new Uint32Array(m.memory.buffer,m.studio_usage(),40));
 const exit=off?null:shadowData(m).slice();
 return {code,caption,entry,start,report,outlook,calls,next,off,exit,end:end-1,contact:Math.min(contact,end-1)}
}
// If the two first clashes leave the same company, compare later clashes
// in order. Never compare a new chapter, fabricate an upgrade, choose a
// power or reveal a mission ending. Both simulations keep their own saves.
// Keep a rout distinct from death, including in the tactics-off comparison.
// Read exact post-clash HP and the death flag, never the forecast.
function troopCount(n){return n+(Math.abs(n)===1?' troop':' troops')}
function leftField(a,b,h){
 return !a[h+2]&&!b[h+2]&&(a[h]<=0)!==(b[h]<=0)
}
function conditionAt(s,h){
 return s[h+2]?'Fallen':s[h]<=0?'Withdrew':s[h]+' HP'
}
function divergingOfficer(a,b){
 let best=-1,slot=-1;
 for(let i=0;i<4;i++){
  const h=27+i*7;
  const score=a[h+2]!==b[h+2]?10000:leftField(a,b,h)?5000+Math.abs(a[h]-b[h]):
      Math.max(Math.abs(a[h]-b[h]),Math.abs(a[h+1]-b[h+1]));
  if(score>0&&score>best){best=score;slot=i}
 }
 return slot
}
function followCompany(pair){
 if(pair.length!==2||pair.some(v=>v.next||v.off)||pair[0].start[1]!==pair[1].start[1]||
     divergingOfficer(pair[0].report,pair[1].report)>=0)return null;
 const m=echo();
 copyPolicies(m,false);
 for(let more=1;more<=4;more++){
  const later=[];
  for(const prev of pair){
   // Boot clears any private scratch buffers, then rewind to this option's report.
   m.studio_boot(meta.seed,0,0,0);
   shadowData(m).set(prev.exit);
   new Uint32Array(m.memory.buffer,m.studio_usage(),40).set(prev.calls);
   let a=shadowState(m);
   for(let i=0;i<32&&a[0]!==3;i++){
    if(a[0]===0||a[0]===5||a[1]!==prev.report[1])return null;
    m.studio_until(3600);
    const old=a;a=shadowState(m);
    if(old[3]===a[3]&&old[0]===a[0])return null
   }
   if(a[0]!==3||a[1]!==prev.report[1]||a[2]!==prev.report[2]||a[12]!==prev.report[12])return null;
   const v=readClash(m,prev.code,prev.caption,false,false);
   if(v.report[1]!==prev.report[1]||v.report[12]!==prev.report[12])return null;
   // A neutral team may never reach the same later fight. The switch in
   // the opening clip remains the controlled experiment for both choices.
   v.opposed=null;v.more=more;
   later.push(v)
  }
  const who=divergingOfficer(later[0].report,later[1].report);
  if(who>=0){for(const side of later)side.follow=who;return later}
  pair=later
 }
 return null
}
function horizonLabel(n){return n===1?'1 clash later':n+' clashes later'}
function updateHorizon(v){
 const jump=el('laterReveal');
 jump.hidden=!laterClips||v.off;
 if(jump.hidden)return;
 const clip=laterClips[0];
 const label=horizonLabel(clip.more);
 text(jump,v.more?'‹  Back to first replay':
      'Follow '+identity(clip.follow,clip.report).name+'  ·  '+label+'   ▶');
 text(el('visionTitle'),v.more?label:pending?'Compare the next clash':'Try both plans');
 if(v.more)text(el('whatIf'),'Practice • No further orders')
}
function toggleHorizon(){
 if(!vision||vision.off||!laterClips||!openingClips)return;
 const index=alternatives.indexOf(vision);
 if(index<0)return;
 alternatives=vision.more?openingClips:laterClips;
 selectVision(index);
 el('vision').scrollTop=0
}
// The turned-off side still follows legality, hit detection and tie
// rules. Keep its cached outcome tied to the chosen intervention only.
function compareTraining(v){
 const trained=v.off?v.trained:v,other=trained.opposed,area=el('tacticTrial');
 area.hidden=!other;
 if(area.hidden)return;
 el('trialOn').setAttribute('aria-pressed',String(!v.off));
 el('trialOff').setAttribute('aria-pressed',String(v.off));
 const rows=[];
 for(let i=0;i<4;i++){
  const b=27+7*i,n=identity(i,v.report).name;
  const a=trained.report,o=other.report;
  if(a[b+2]!==o[b+2]){
   rows.push([10000,n+(a[b+2]?' falls with training and survives with tactics off.':' survives with training and falls with tactics off.')])
  }else if(leftField(a,o,b)){
   rows.push([5000+Math.abs(a[b]-o[b]),n+' · Trained → '+conditionAt(a,b)+'  /  Off → '+conditionAt(o,b)])
  }else for(let j=0;j<2;j++){
   const d=a[b+j]-o[b+j];
   if(d!==0)rows.push([Math.abs(d)+(j?0:.25),n+' after the clash · '+(j?troopCount(a[b+j]):a[b+j]+' HP')+' trained, '+o[b+j]+' with tactics off.'])
  }
 }
 const score=row=>row.report[5]>row.start[5]?'win':row.report[6]>row.start[6]?'loss':'draw';
 const result=score(trained)!==score(other)?'Trained · '+score(trained)+'   /   Off · '+score(other)+'. ':'';
 const line=rows.sort((a,b)=>b[0]-a[0])[0]?.[1]||'Same officer HP and troop counts in both replays.';
 text(el('trialDelta'),result+line)
}
function toggleTraining(off){
 if(!vision||off===vision.off)return;
 const chosen=vision.off?vision.trained:vision;
 const index=alternatives.indexOf(chosen);
 if(index<0||!chosen.opposed)return;
 selectVision(index,off,{frame:vision.frame,playing:vision.play})
}
function revealStudy(v){
 const area=el('activity');
 const counts=v.calls,entries=counts.slice(0,4).reduce((a,b)=>a+b,0);
 const results=area.querySelector('div');
 results.replaceChildren();
 const distinct=counts.filter((n,i)=>n&&(i<4||i>=7&&i<35)).length;
 text(area.querySelector('p'),'A second copy of this board plays forward with the same starting positions. ParticleGAN blends a team policy and an officer or troop policy with a learned gate. Five forecasts then average 64 trained particles each. Your campaign stays paused.');
 const lines=[['Tactical networks queried',distinct+' of 32'],['Tactical decisions',entries],['On the map',counts[0]+counts[1]],['By officers in combat',counts.slice(15,23).reduce((a,b)=>a+b,0)],['By their troops',counts.slice(23,31).reduce((a,b)=>a+b,0)]];
 for(const [title,n] of lines){
  const row=document.createElement('div'),val=document.createElement('b');
  text(row,title);text(val,String(n));row.append(val);results.append(row)
 }
 const note=document.createElement('p');
 if(v.off){
  text(area.querySelector('p'),'ParticleGAN rehearsal with the same route, party and equipment. All 16 allied tactical networks give neutral scores. Opponents still adapt. Terrain, physics, camera and spell effects use their usual settings.');
  text(note,'Only practice changes. The final column shows the same choice with trained tactics restored. No forecast is used for that comparison.')
 }else if(v.more){
  text(note,'Both choices run with trained tactics in the same scenario. No later promotions, purchases or powers were selected. This is the first later pair of clashes where officer HP, troops or survival differ. Their locations or enemies can differ too. Return to the next clash to try neutral tactics.')
 }else text(note,'Turn ally tactics off to give neutral scores for allied movement, attacks, troops and their decision gates. The opposing army can still adapt. The same models guide the terrain, flight and camera. The forecast assumes no new purchases or miracles.');
 results.append(note);
 const link=document.createElement('a');
 link.href='networks#teams';link.target='_blank';link.rel='noopener noreferrer';text(link,'Compare both armies on 54 fields ↗');
 results.append(link)
}
function displayOutlook(v){
 const {start,report,outlook}=v;
 const name=i=>identity(i,report).name;
 const defeated=report[6]>start[6],won=report[5]>start[5];
 text(el('whatIf'),v.off?'Practice • Ally tactics off':v.next?'Practice • Next map, default plan':'Practice • No Gold spent');
 text(el('visionResult'),won?'Clash won':defeated?'Clash lost':'Clash ended');
 el('visionResult').toggleAttribute('data-loss',defeated);
 const table=el('riskTable');table.replaceChildren();
 const head=document.createElement('div');
 for(const cell of ['Officer','Before → after',v.off?'Trained':'End estimate']){
  const label=document.createElement('small');text(label,cell);head.append(label)
 }
 table.append(head);
 for(let i=0;i<4;i++){
  const base=23+7*i,j=4+4*i;
  const hp=report[base+4],men=report[base+5],dead=report[base+6],before=start[base+4];
  const projected=Math.max(0,Math.round((outlook[j]+1)*10));
  const squad=Math.max(0,Math.round((outlook[j+1]+1)*4));
  const row=document.createElement('div'),person=document.createElement('b'),img=document.createElement('img');
  const exact=document.createElement('span'),later=document.createElement('span');
  face(img,i+1);img.alt='';person.append(img,document.createTextNode(name(i)));
  const h=dead?'Fallen':before+' → '+hp+' HP'+(hp<=0?'\nWithdrew':'');
  const n=start[base+5]+' → '+troopCount(men);
  text(exact,h+(dead?'':'\n'+n));
  text(later,dead?'—':'~'+projected+' HP\n~'+troopCount(squad));
  if(v.off){
   const trained=v.trained.report;
   text(later,conditionAt(trained,base+4)+(trained[base+6]?'':'\n'+troopCount(trained[base+5])))
  }
  row.append(person,exact,later);row.toggleAttribute('data-dead',!!dead);
  if(hp<=0||hp<before)exact.className='wounded';
  table.append(row)
 }
 const rival=v.off?null:alternatives.find(t=>t!==v);
 el('comparison').hidden=!rival;
 if(rival){
  const owner=divergingOfficer(report,rival.report);
  let line='Same officer HP and troop counts in this clash.';
  if(owner>=0){
   const b=27+7*owner;
   const where=rival.caption.includes(' · ')?rival.caption.split(' · ').pop():rival.caption;
   const label=where===name(owner)?'other plan':where;
   if(report[b+2]!==rival.report[b+2]){
    line=name(owner)+(report[b+2]?' falls here but lives with ':' survives here but falls with ')+label+'.'
   }else if(leftField(report,rival.report,b)){
    const route=t=>t.caption.split(' · ').pop()||t.caption;
    line=name(owner)+' · '+route(v)+' → '+conditionAt(report,b)+'  /  '+route(rival)+' → '+conditionAt(rival.report,b)
   }else{
    const hp=report[b]-rival.report[b],troops=report[b+1]-rival.report[b+1];
    const life=Math.abs(hp)>=Math.abs(troops),delta=life?hp:troops;
    line=name(owner)+'  ·  '+(delta>0?'+':'')+(life?delta+' HP':troopCount(delta))+' vs '+label
   }
  }
  text(el('comparison'),line)
 }
 const estimate=el('outlook');
 const banner=outlook[0]<-.27?'Under pressure':outlook[0]>.27?'Favorable':'Close contest';
 text(estimate.firstElementChild,'Objective   ·   '+banner);
 text(estimate.lastElementChild,'Model estimate for the end of this map. The replay shows one possible clash.');
 if(v.off){
  text(estimate.firstElementChild,'Only this replay changes');
  text(estimate.lastElementChild,'Same choice. Your allies use the rules with neutral tactical scores. Enemies still use their training.')
 }
 updateHorizon(v);
 compareTraining(v);
 revealStudy(v)
}
// Use the actual drawing API in the copy. Restore every mutable host
// binding, even if a frame fails. Nothing ever draws onto the live canvas.
function paintVision(v){
 const canvas=el('glimpse'),bounds=canvas.getBoundingClientRect();
 if(!bounds.width||!bounds.height)return;
 const saved=[mod,mem,bytes,words,view,ctx,w,h,ratio,dom,slots,items,marks,inks,lettering,lens,streaks,xform,pixelCount,lightCount];
 try{
  mod=echo();mem=mod.memory;bytes=new Uint8Array(mem.buffer);words=undefined;view=undefined;
  dom=[];slots=[];items=[];marks=[];inks=[];lettering=[];streaks=[];lens=null;xform=[1,0,0];
  ratio=Math.min(devicePixelRatio||1,2);w=bounds.width;h=bounds.height;
  if(canvas.width!==Math.round(w*ratio))canvas.width=Math.round(w*ratio);
  if(canvas.height!==Math.round(h*ratio))canvas.height=Math.round(h*ratio);
  ctx=canvas.getContext('2d',{alpha:false});ctx.save();
  ctx.setTransform(ratio,0,0,ratio,0,0);ctx.lineJoin='round';ctx.lineCap='round';
  brush(0x101a2c,1);ctx.fillRect(0,0,w,h);
  try{mod.studio_present(w,h,0,clock+v.frame/30,low.matches?1:0)}finally{ctx.restore()}
  const cap=el('visionCaption'),line=dom[7]||dom[1];
  text(cap.children[0],line?.title||'');text(cap.children[1],line?.detail||'')
 }finally{
  [mod,mem,bytes,words,view,ctx,w,h,ratio,dom,slots,items,marks,inks,lettering,lens,streaks,xform,pixelCount,lightCount]=saved
 }
}
function seekVision(frame){
 const f=vision;if(!f)return;
 const m=echo(),n=Math.min(f.end,Math.max(0,frame));
 if(f.frame>n||f.frame<0){shadowData(m).set(f.entry);f.frame=0}
 if(n>f.frame)m.studio_step(n-f.frame,0);
 f.frame=n;paintVision(f);
 el('visionSeek').value=String(n);
 text(el('visionTime'),(n/30).toFixed(1)+' / '+(f.end/30).toFixed(1)+' s');
 if(n===f.end)f.play=false
}
function frameVision(){
 cancelAnimationFrame(visionFrame);
 const f=vision;if(!f)return;
 text(el('visionPlay'),f.play?'Pause':f.frame>=f.end?'Replay':'Play');
 if(!f.play)return;
 visionFrame=requestAnimationFrame(now=>{
  if(f!==vision||!f.play)return;
  if(!document.hidden&&f.last)f.elapsed+=Math.min(70,now-f.last)*.03;
  f.last=now;
  const n=Math.floor(f.elapsed);f.elapsed-=n;
  if(n)seekVision(f.frame+n);
  frameVision()
 })
}
// The choice stays beside its consequence, even when the replay and
// comparison table stack vertically. Only exact, paired results go here.
function planTabs(index,off){
 const tabs=el('dreamTabs'),pair=alternatives;
 const who=pair.length===2?divergingOfficer(pair[0].report,pair[1].report):-1;
 const base=27+7*who;
 tabs.hidden=pair.length<2;
 [...tabs.children].forEach((btn,i)=>{
  const v=pair[i];btn.hidden=!v;
  btn.setAttribute('aria-pressed',String(index===i));
  btn.removeAttribute('aria-label');
  btn.replaceChildren();
  if(!v)return;
  if(who<0){text(btn,v.caption);return}
  const lines=document.createElement('span'),outcome=document.createElement('span');
  // The portrait belongs to the officer affected by the choice. Keep a
  // different route leader's name out of the space beside that portrait.
  const parts=v.caption.split(' · ');
  const route=!pending&&parts.length===2&&[0,1,2,3].some(p=>identity(p,v.report).name===parts[0]);
  const title=route?parts[1]:v.caption;
  lines.className='stake';text(lines,title);
  if(off){
   // Switching tabs restores training. Never label that other option
   // with a trained result alongside a neutral trial.
   text(outcome,i===index?'Ally tactics off':'Play with training')
  }else{
   const a=v.report,b=pair[1-i].report,n=identity(who,a).name;
   const hp=a[base]-b[base],men=a[base+1]-b[base+1];
   const death=a[base+2]!==b[base+2];
   const health=death||leftField(a,b,base)||Math.abs(hp)>=Math.abs(men);
   const diff=death?b[base+2]-a[base+2]:health?hp:men;
   const fact=health?conditionAt(a,base):troopCount(a[base+1]);
   const icon=document.createElement('img');
   icon.alt='';icon.className='miniature';icon.classList.toggle('lost',!!a[base+2]);face(icon,who+1);
   btn.append(icon);
   text(outcome,n+' · '+fact);
   outcome.className=diff>0?'benefit':'cost';
   btn.setAttribute('aria-label',title+'. After this clash, '+n+' · '+fact)
  }
  lines.append(outcome);btn.append(lines)
 })
}
function selectVision(index,off=false,resume=null){
 const chosen=alternatives[index];if(!chosen)return;
 if(!Object.hasOwn(chosen,'opposed')&&modelsOf(mod).length===tacticSpec.size){
  try{
   chosen.opposed=glimpse(chosen.code,chosen.caption,true);
   chosen.opposed.trained=chosen
  }catch(err){
   chosen.opposed=null;
   if(probe)console.error('Practice trial failed',err)
  }
 }
 const f=off&&chosen.opposed?chosen.opposed:chosen;
 copyPolicies(echo(),f.off);
 vision=f;f.frame=-1;f.play=resume?resume.playing:!low.matches;f.elapsed=0;f.last=0;
 planTabs(index,f.off);
 el('visionSeek').max=String(f.end);displayOutlook(f);
 seekVision(resume?resume.frame:low.matches?f.contact:0);frameVision()
}
function openVision(change){
 if(!overlay||change&&!pending)return;
 const dialog=el('vision'),tabs=el('dreamTabs');
 el('visionError').hidden=true;el('activity').open=false;el('projection').hidden=false;
 text(el('visionTitle'),change?'Compare the next clash':'Try both plans');
 tabs.hidden=false;dialog.showModal();dialog.scrollTop=0;
 try{
  const label=code=>{
   const title=items.find(x=>x.code===code)?.title.replace(/[✓✔]/g,'').trim()||'';
   const parts=title.split(/[·•]/).map(a=>a.trim()).filter(Boolean);
   return code===3||code===4?parts.slice(0,2).join(' · '):parts[0]
  };
  const other=items.find(x=>(x.code===3||x.code===4)&&x.enabled&&!x.title.includes('✓'));
  const here=items.find(x=>(x.code===3||x.code===4)&&x.title.includes('✓'));
  alternatives=change?[glimpse(0,'Keep current'),glimpse(pending.code,label(pending.code)||'With choice')]:
   [glimpse(0,label(here?.code)||'Your plan')];
  if(!change&&other)alternatives.push(glimpse(other.code,label(other.code)||'Other route'));
  openingClips=alternatives;
  laterClips=null;
  try{laterClips=followCompany(openingClips)}catch(err){
   if(probe)console.error('Later clash comparison unavailable',err)
  }
  selectVision(change?1:0);
  el('visionExit').focus({preventScroll:true})
 }catch(err){
  cancelAnimationFrame(visionFrame);vision=null;alternatives=[];openingClips=null;laterClips=null;
  tabs.hidden=true;el('projection').hidden=true;el('visionError').hidden=false;
  text(el('visionError'),'No preview available here. Your company and Gold are unchanged.');
  if(probe)console.error('Preview failed',err)
 }
}
function closeVision(){
 cancelAnimationFrame(visionFrame);vision=null;alternatives=[];openingClips=null;laterClips=null;
 el('vision').close();
 (pending?el('tryIt'):el('lookAhead')).focus({preventScroll:true})
}
new ResizeObserver(()=>{if(vision)paintVision(vision)}).observe(el('glimpse'));


let pending=null;
function dispatch(button){
 if(button.disabled||!button.dataset.code||pending)return;
 const code=Number(button.dataset.code),sheet=el('sheet');
 if(!sheet.open||!button.closest('#cards')){send(code);return}
 const selected=panelCode>=30&&panelCode<=33?panelCode-30:(dom[3]?.face||0)-1;
 const p=Math.max(0,Math.min(3,selected));
 const row=items.find(a=>a.code===code);
 const idx=[18,19,38].indexOf(code)+1;
 const equip=panelCode===8&&idx>0&&!mod.studio_rack(p,idx);
 const promotion=code===14||code===15;
 const verb=promotion?'Promote':code===17?'Revive':equip?'Buy & equip':'';
 if(!row||!verb){send(code);return}
 const state=rosterState(),actor=identity(p,state);
 const price=row.title.match(/(\d+)\s*Gold\b/i);
 const fee=equip?mod.studio_price(p,idx):price?Number(price[1]):null;
 text(el('purpose'),actor.name+'  /  '+actor.role);
 face(el('signer'),p+1);text(el('verify'),row.title);
 text(el('effect'),row.detail);
 text(el('cost'),(fee===null?state[7]+' Gold':state[7]+' → '+(state[7]-fee)+' Gold')+(promotion?'   ·   Permanent class choice':''));
 text(el('authorize'),verb);
 pending={code,panel:panelCode,origin:button};
 el('commit').showModal();el('cancel').focus({preventScroll:true})
}
function dismiss(accept){
 const before=pending;pending=null;
 if(el('commit').open)el('commit').close();
 if(!before)return;
 if(!accept){before.origin.focus({preventScroll:true});return}
 if(panelCode!==before.panel||!overlay||!items.some(r=>r.code===before.code&&r.enabled))return;
 const ok=send(before.code);
 if(ok&&overlay){
  const button=el('cards').querySelector('[data-code="'+before.code+'"]');
  if(button&&!button.disabled)button.focus({preventScroll:true});
  else el('sheettitle').focus({preventScroll:true});
 }
}
function notebook(panel,rows,changed){
 const state=rosterState(),hasRoster=panel===7||panel===8;
 const sheet=el('sheet'),tabs=el('tabs'),officers=el('officers');
 const p=panel>=30&&panel<=33?panel-30:(dom[3]?.face||0)-1;
 const person=(hasRoster||panel>=30&&panel<=33)&&p>=0&&p<4?identity(p,state):null;
 const available=home.has(panel)?[...home].filter(([c])=>c===panel||rows.some(r=>r.code===c)):[];
 const links=available.map(([c,title])=>{
  const cmd=rows.find(r=>r.code===c);
  return {code:c,title,detail:cmd?.detail||title,enabled:c!==panel&&cmd?.enabled}
 });
 patch('tabs',links,'nav');tabs.dataset.total=String(links.length);
 tabs.hidden=!links.length;
 [...tabs.children].forEach((b,i)=>{
  if(available[i][0]===panel)b.setAttribute('aria-current','page');
  else b.removeAttribute('aria-current')
 });
 const portraits=hasRoster?rows.filter(r=>r.code>=10&&r.code<=13).sort((a,b)=>a.code-b.code):[];
 patch('officers',portraits,'card');officers.hidden=!portraits.length;
 [...officers.children].forEach((b,i)=>{
  const owner=portraits[i].code-10,a=identity(owner,state);
  const hint=portraits[i].detail.trim();
  text(b.querySelector('strong'),a.name);
  b.dataset.owner=String(owner);
  b.style.setProperty('--hp',String(a.hp));
  b.toggleAttribute('data-pips',!a.dead&&a.hp>0&&a.hp<=14);
  b.toggleAttribute('data-few',a.hp<=3);
  b.toggleAttribute('data-fallen',!!a.dead);
  b.setAttribute('aria-pressed',String(owner===p));
  const line=a.dead?'Fallen':/withdr|rout|retreat/i.test(hint)?hint:a.hp+' HP';
  const subtitle=b.querySelector('span');
  text(subtitle,[a.role,'Lv '+a.level+' · '+line].join('\n'));subtitle.hidden=false;
  b.title=hint;b.setAttribute('aria-label',[a.name,a.role,'Level '+a.level,line,hint].join(', '));
  face(b.firstElementChild,owner+1)
 });
 const choices=rows.filter(r=>!home.has(r.code)&&!(hasRoster&&r.code>=10&&r.code<=13));
 const order=[3,4,2,1],pos=r=>order.includes(r.code)?order.indexOf(r.code):order.length;
 if(panel===26)choices.sort((a,b)=>pos(a)-pos(b));
 patch('cards',choices,'card');
 [...el('cards').children].forEach((b,i)=>{
  const c=choices[i].code;
  const line=b.querySelector('strong');
  const pieces=[5,6,14,15,16,17,18,19,38].includes(c)&&choices[i].title.match(/^(.+?)\s*[·•]\s*(\d+\s+Gold)$/i);
  line.toggleAttribute('data-price',!!pieces);
  if(pieces){
   const money=document.createElement('small');
   money.textContent=pieces[2];
   line.replaceChildren(document.createTextNode(pieces[1]+' '),money);
  }
  let own=p,k=[18,19,38].indexOf(c)+1;
  if(panel===28&&c>=40&&c<=51){own=Math.floor((c-40)/3);k=(c-40)%3+1}
  const gear=own>=0&&own<4&&k>0;
  illustratedCard(b,own,k);
  b.toggleAttribute('data-equipped',gear&&mod.studio_rack(own,0)===k);
  b.toggleAttribute('data-fallen',gear&&!!state[29+own*7]);
  b.removeAttribute('aria-current');
  if(gear&&panel===28)b.setAttribute('aria-pressed',String(mod.studio_rack(own,0)===k));
 });
 text(el('funds'),dom[5]?.title||'');sheet.toggleAttribute('data-bereaved',!!person?.dead);
 const left=person?(person.dead?'Fallen':person.hp+' HP  ·  '+troopCount(person.men)):'';
 text(el('profile'),person?person.role+'   /   '+left:'');
 el('loadout').hidden=!person||panel!==7;
 if(person&&panel===7){
  const k=mod.studio_rack(p,0);
  const item=k?decodeName(mod.studio_item(p,k,0)):'No accessory';
  const description=dom[3]?.detail||'';
  const summary=[];
  if(!description.toLowerCase().includes(item.toLowerCase())&&(k||!/empty (accessory )?slot/i.test(description)))summary.push(item);
  if(!/\b(?:XP\s*[:·]?\s*\d+|\d+\s*XP)\b/i.test(description))summary.push(person.xp+' XP');
  el('loadout').hidden=!summary.length;
  text(el('loadout'),summary.join('   ·   '));
 }
 folio(panel,p,person,state);
 if(changed)el('receipt').hidden=true
}
function bindNotebook(){
 bindFolio();
 el('cancel').onclick=()=>dismiss(false);
 el('commit').oncancel=e=>{e.preventDefault();dismiss(false)};
 el('authorize').onclick=()=>dismiss(true);
 el('sheet').addEventListener('keydown',e=>{
  if(e.ctrlKey||e.metaKey||e.altKey||pending)return;
  const group=e.target.closest('#tabs,#cards,#officers');
  const dir=['ArrowDown','ArrowRight'].includes(e.key)?1:['ArrowUp','ArrowLeft'].includes(e.key)?-1:0;
  if(!group||!dir)return;
  const targets=[...group.querySelectorAll('button:enabled')];
  if(!targets.length)return;
  const index=targets.indexOf(e.target);
  e.preventDefault();
  targets[(index+dir+targets.length)%targets.length].focus()
 });
}


const scope=document.createElement('em');
scope.id='scope';el('following').before(scope);
let previousUI='',panelCode=0;
function display(){
 const state=new Int32Array(mem.buffer,mod.studio_info(),23);
 const panel=dom[3]?state[22]:0,clash=state[0]===3;
 const key=JSON.stringify([panel,clash,dom,slots,items]);
 if(key===previousUI)return;
 previousUI=key;
 text(scope,clash?'Clash':'Map');
 scope.toggleAttribute('data-clash',clash);
 el('order').setAttribute('aria-label',clash?'Clash order':'Map turn order');
 text(el('title'),dom[0]?.title||'');text(el('goal'),dom[0]?.detail||'');
 const record=dom[9],queue=dom[8];
 const line=dom[7]||record||dom[1];
 function actor(node,id,name){
  node.dataset.side=id>=1&&id<=4?'ally':id>=5&&id<=9?'enemy':'event';
  face(node.children[1],id>0&&id<=9?id:0);text(node.lastElementChild,name||'')
 }
 actor(el('current'),queue?.face,queue?.title);
 actor(el('following'),queue?.code,queue?.detail);
 el('ribbon').classList.toggle('result',!!record&&!dom[7]);
 el('ribbon').classList.toggle('mourning',!!dom[7]);
 text(el('action'),line?.title||'');text(el('detail'),line?.detail||'');face(el('avatar'),line?.face);
 text(el('wallet'),dom[5]?.title||'');text(el('tally'),dom[5]?.detail||'');
 patch('extra',Array.from({length:5},(_,i)=>slots[i]),'nav');
 const sheet=el('sheet'),before=overlay,change=panelCode!==panel;
 panelCode=panel;overlay=!!dom[3];
 if(overlay){
  const earned=panel>=30&&panel<=33;
  sheet.dataset.kind=earned?'earned':panel===26?'deploy':panel===27?'intervene':panel===28?'inventory':panel===8?'shop':'party';
  const prompt=earned?'Choose a class':panel===26?'Deployment':panel===27?'Intervention':panel===8?'Equipment':panel===28?'Company stores':'Company roster';
  el('chapter').hidden=prompt.toLowerCase()===dom[3].title.trim().toLowerCase();
  text(el('chapter'),prompt);
  text(el('close'),earned?'Later':panel===26?'Scout map':panel===27?'Return':'Field');
  text(el('sheettitle'),dom[3].title);
  // The fixed simulation clock is 30 Hz. Express short cast delays on
  // the pause screen in seconds, including at accelerated playback.
  const detail=panel===27?(dom[3].detail||'').replace(/\b(in|take|takes|after)\s+(\d+)\s+ticks?\b/gi,
   (_,how,n)=>how+' '+Number((Number(n)/(30*speed)).toFixed(2))+' s'):dom[3].detail;
  text(el('body'),detail);face(el('portrait'),dom[3].face);
  el('preview').hidden=panel!==26;
  const recap=el('debrief');
  recap.hidden=panel!==26||!record;
  if(!recap.hidden){
   face(recap.firstElementChild,record.face);text(recap.lastElementChild.firstElementChild,record.title);
   text(recap.lastElementChild.lastElementChild,record.detail)
  }
  notebook(panel,items,change||!before);
  if(!before)sheet.showModal();
  if(change||!before){sheet.scrollTop=0;el('sheettitle').focus({preventScroll:true})}
 } else if(before)sheet.close();
 if(before!==overlay)audioState()
}
function previewField(){
 const preview=el('preview'),c=preview.getContext('2d',{alpha:false});
 if(preview.width!==cnv.width)preview.width=cnv.width;
 if(preview.height!==cnv.height)preview.height=cnv.height;
 c.drawImage(cnv,0,0)
}
function playback(){
 text(el('pause'),paused?'Resume':'Pause');el('pause').setAttribute('aria-pressed',String(paused));
 text(el('speed'),speed+'×');
 text(el('mute'),muted?'Sound off':'Sound on');el('mute').setAttribute('aria-pressed',String(!muted));
 audioState()
}
function store(){
 if(!mod||failed)return;
 try {
  const data=bytes.subarray(mod.studio_save(),mod.studio_save()+mod.studio_bytes());
  let bin='';for(let i=0;i<data.length;i+=16384)bin+=String.fromCharCode(...data.subarray(i,i+16384));
  localStorage.setItem(saveKey,JSON.stringify({data:btoa(bin),version:meta.layout,paused,speed,muted,clock,lag}))
 } catch(e){el('tally').title='Storage unavailable in this browser'}
}
function restore(){
 let old;
 try{old=JSON.parse(localStorage.getItem(saveKey))}catch{return false}
 if(!old || old.version!==meta.layout || typeof old.data!=='string')return false;
 try{
  const data=atob(old.data);
  if(data.length!==mod.studio_bytes())return false;
  const ptr=mod.studio_save();for(let i=0;i<data.length;i++)bytes[ptr+i]=data.charCodeAt(i);
  paused=!!old.paused;muted=old.muted!==false;speed=[1,2,4].includes(old.speed)?old.speed:1;
  clock=Number.isFinite(old.clock)?old.clock:0;lag=Number.isFinite(old.lag)?Math.max(0,Math.min(1,old.lag)):0;
  return true
 } catch{return false}
}
function resize(){
 const rect=cnv.getBoundingClientRect();w=rect.width;h=rect.height;
 ratio=Math.min(2,devicePixelRatio||1);cnv.width=Math.round(w*ratio);cnv.height=Math.round(h*ratio);
 ctx.setTransform(ratio,0,0,ratio,0,0);ctx.lineJoin='round';ctx.lineCap='round';changed=true;
}
// This can only surface a decision, never choose a layout, purchase,
// cast, respond or deploy. The offer belongs to Odin's persistent state.
function offer(){
 const code=mod.studio_opportunity();
 if(!code)return false;
 if(!(code===8||code===26||code===27||(code>=30&&code<=33))||
    !mod.studio_input(code,0,0,0)||new Int32Array(mem.buffer,mod.studio_info(),23)[22]!==code){
   throw Error('Unavailable campaign decision '+code)
 }
 return true
}
function render(opened=false){
 if(!opened)opened=offer();
 pixelCount=0;lightCount=0;
 marks=[];inks=[];lettering=[];dom=[];slots=[];items=[];
 beforeScene();
 brush(0x101a2c,1);ctx.fillRect(0,0,w,h);
 mod.studio_present(w,h,lag,clock,low.matches?1:0);
 afterScene();
 display();
 if(panelCode===26)previewField();
 if(opened){if(!overlay)throw Error('Missing choice display');store()}
 changed=false
}
function fail(e){
 failed=true;console.error(e);el('loading').hidden=false;
 text(el('loading'),'The campaign could not load. Refresh to retry. '+String(e?.message||e).slice(0,160))
}
// Submit every gesture delta in order. Camera paint is due at the
// upcoming display tick with the rest of the scene. This avoids two or
// more full redraws of the same map before a single frame can be seen.
let cameraDue=false;
function scheduleCamera(){
 changed=true;
 if(cameraDue)return;
 cameraDue=true;
 requestAnimationFrame(()=>{
  cameraDue=false;
  // The animation callback usually already painted. The fallback keeps
  // a paused or manually clocked surface responsive too.
  if(changed&&!failed)try{render()}catch(e){fail(e)}
 })
}
function send(code,x=0,y=0,deferCamera=false){
 if(failed||!mod||(overlay&&code>=20&&code<=23))return false;
 try{
  if(!muted)audioInit();
  const purchase=overlay&&[14,15,16,17,18,19,38,39].includes(code);
  const old=purchase?rosterState()[7]:0;
  if(overlay)queued=0;
  const ok=!!mod.studio_input(code,x,y,muted?0:1);
  if(deferCamera&&(code===21||code===23))scheduleCamera();else render();
  if(ok&&overlay){
   const notice=el('receipt'),paid=purchase?old-rosterState()[7]:0;
   notice.hidden=paid<=0;
   if(paid>0)text(notice,'−'+paid+' Gold   ·   '+el('funds').textContent+' left')
  }
  if(ok&&code!==21)store();return ok
 }catch(e){fail(e);return false}
}
function advance(ms){
 queued=0;if(probe)contacts=[];
 let opened=false;
 if(!paused&&!overlay){
  const prev=lag;
  lag+=ms*.03*speed;
  const n=Math.floor(lag+1e-7);lag=Math.max(0,lag-n);
  for(let i=0;i<n;i++){
   if(probe)labTick++;
   mod.studio_step(1,muted?0:1);
   if(offer()){
    clock+=(i+1-prev)/30;lag=0;opened=true;
    break
   }
  }
  if(!opened)clock+=ms*.001*speed;
  changed=true
 }
 if(changed)render(opened)
}
function animate(now){
 if(failed)return;
 try {
  const dt=lastTime?Math.min(64,Math.max(0,now-lastTime)):0;lastTime=now;
  if(!document.hidden)advance(dt);
  if(!paused&&!overlay&&now-lastWrite>2500){store();lastWrite=now}
  requestAnimationFrame(animate)
 }catch(e){fail(e)}
}
function bind(){
 bindNotebook();
 el('pause').onclick=()=>{paused=!paused;playback();store()};
 el('speed').onclick=()=>{speed=speed===4?1:speed*2;playback();store()};
 el('mute').onclick=()=>{muted=!muted;if(!muted)audioInit();playback();store()};
 el('close').onclick=()=>send(9);el('sheet').oncancel=e=>{e.preventDefault();send(9)};
 document.addEventListener('visibilitychange',()=>{lastTime=0;audioState();if(document.hidden)store()});
 window.addEventListener('pagehide',store);
 document.addEventListener('pointerdown',()=>{if(!muted)audioInit()});
 document.addEventListener('keydown',e=>{
  if(e.target.tagName==='BUTTON'||overlay||e.repeat)return;
  if(e.code==='Space'){e.preventDefault();el('pause').click()}
  if(e.key==='+'||e.key==='-')send(23,e.key==='+'?1:-1)
 });
 // Translate physical gestures to the same Odin commands as mouse input.
 // A second finger cancels a pending tap. Lifting it must never jump the map.
 // Canvas drags already use pointer capture. Suppress the browser's
 // follow-up fling, which otherwise eats the next tap on a control.
 for(const type of ['touchstart','touchmove']){
  cnv.addEventListener(type,e=>{if(e.cancelable)e.preventDefault()},{passive:false})
 }
 const active=new Map();
 let point=null,pinching=false,span=0;
 function separation(){
  const [a,b]=active.values();return Math.hypot(a.x-b.x,a.y-b.y)
 }
 cnv.addEventListener('pointerdown',e=>{
  if(e.button!==0)return;
  cnv.setPointerCapture(e.pointerId);
  active.set(e.pointerId,{x:e.clientX,y:e.clientY});
  if(active.size>1){
   point=null;pinching=true;span=active.size===2?separation():0
  }else point={x:e.clientX,y:e.clientY,moved:false,id:e.pointerId}
 });
 cnv.addEventListener('pointermove',e=>{
  if(!active.has(e.pointerId))return;
  active.set(e.pointerId,{x:e.clientX,y:e.clientY});
  if(pinching){
   if(active.size!==2)return;
   const now=separation();
   if(span<12){span=now;return}
   if(now>=span*1.16||now*1.16<=span){
    send(23,now>span?1:-1,0,true);span=now
   }
   return
  }
  if(!point||point.id!==e.pointerId)return;
  const dx=e.clientX-point.x,dy=e.clientY-point.y;
  if(!point.moved&&Math.hypot(dx,dy)<4)return;
  point.moved=true;point.x=e.clientX;point.y=e.clientY;send(21,dx,dy,true)
 });
 function release(e){
  if(!active.delete(e.pointerId))return;
  if(point&&point.id===e.pointerId&&!pinching){
   const r=cnv.getBoundingClientRect();
   if(e.type==='pointerup'&&!point.moved)send(22,e.clientX-r.left,e.clientY-r.top);
   else if(point.moved)store()
  }
  point=null;
  if(!active.size){pinching=false;span=0}
  else if(active.size===2)span=separation()
 }
 for(const name of ['pointerup','pointercancel','lostpointercapture'])cnv.addEventListener(name,release);
 cnv.addEventListener('wheel',e=>{e.preventDefault();send(23,Math.sign(-e.deltaY),0,true)},{passive:false});
 new ResizeObserver(()=>{resize();render()}).observe(el('stage'));
}
async function get(path,hash){
 const config={cache:'no-store'};
 if(hash!==undefined){
  if(!/^[a-f0-9]{64}$/.test(hash))throw Error('Missing edition fingerprint');
  config.integrity='sha256-'+btoa(String.fromCharCode(...hash.match(/../g).map(hex=>parseInt(hex,16))))
 }
 const r=await downloadFile(path,config);if(!r.ok)throw Error(path+' unavailable');return r}
// decode() can leave a large PNG's first rasterization until the canvas
// uses it. Prime one small offscreen surface while the other files load.
// Continue drawing the original images at full resolution in the game.
function prepareStills(){
 const canvas=document.createElement('canvas');
 canvas.width=canvas.height=64;
 const staging=canvas.getContext('2d',{willReadFrequently:true});
 return image=>{
  if(!staging)return;
  staging.drawImage(image,0,0,64,64);
  staging.getImageData(0,0,1,1)
 }
}
async function boot(){
 const data=await (await get('edition.json')).json();meta=data;document.title=data.title;
 saveKey='isekai.odin.'+data.campaign;
 const prime=prepareStills();
 const [wasm,bundle]=await Promise.all([get('game.wasm',data.binary).then(r=>r.arrayBuffer()),get('actors.bin',data.models).then(r=>r.arrayBuffer()),
  ...Object.entries(data.images).map(async ([id,path])=>{
    const im=await downloadArt(path);
    prime(im);
    if(+id===0)document.documentElement.style.setProperty('--sky','url("art/realm.png")');
    assets.set(+id,im)
  })]);
 mod=(await WebAssembly.instantiate(wasm,{env}).then(pair=>{compiled=pair.module;return pair})).instance.exports;mem=mod.memory;bytes=new Uint8Array(mem.buffer);
 if(bundle.byteLength!==mod.studio_size()||bundle.byteLength!==146468||!mod.studio_outlook||!mod.studio_usage)throw Error('Incompatible model layout');
 bytes.set(new Uint8Array(bundle),mod.studio_bundle());
 mod.studio_boot(data.seed,0,0,0);
 const loaded=restore();playback();resize();
 try{render()}catch(e){if(!loaded)throw e;mod.studio_boot(data.seed,0,0,0);render()}
 bind();el('loading').hidden=true;
 if(probe){/*LAB*/}else requestAnimationFrame(animate)
}
boot().catch(fail)

