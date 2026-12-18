#!/usr/bin/env bash
# Install the local studio and commission the first playable build exactly once.
set +x
set -euo pipefail
umask 077
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

# The two scripts are distributable by themselves. Install missing graphs and
# project skill files without replacing anything the artist has saved.
art_studio() {
    local interpreter=$PWD/.isekai/venv/bin/python
    if [[ $1 == seed ]]; then interpreter=python3; fi
    [[ -x $interpreter || $interpreter == python3 ]] || { echo 'Run ./bootstrap.sh --setup-only first.' >&2; exit 1; }
    "$interpreter" -Iu - "$@" <<'PY'
import hashlib, io, json, math, os, re, sys, tempfile
from pathlib import Path

mode=sys.argv[1]
def require(ok,msg):
    if not ok: raise SystemExit(msg)
def directory(p):
    here=Path('.')
    for part in p.parts:
        here/=part
        require(not here.is_symlink(),f'Linked studio path refused: {here}')
        if mode not in ('check','verify','library','pack'):here.mkdir(mode=0o700,exist_ok=True)
        require(here.is_dir(),f'Missing directory {here}. Use ./bootstrap.sh --workflows.')
    return p
def regular(p):
    return not p.is_symlink() and p.is_file() and p.stat().st_nlink==1
def install(p,text):
    if mode not in ('check','verify','library','pack') and not p.is_symlink() and not p.exists():
        with tempfile.NamedTemporaryFile(dir=p.parent,mode='w',encoding='utf-8') as temp:
            temp.write(text.rstrip()+'\n')
            temp.flush()
            try:os.link(temp.name,p)
            except FileExistsError:pass
            else:print('Installed',p)
    require(regular(p),f'Missing or linked studio file: {p}. Run ./bootstrap.sh --workflows for missing files.')
def node(ident,kind,title,fields,x,y=60):
    return dict(id=ident,type=kind,name=title,fields=fields,x=x,y=y,w=350)
def wire(source,port,target,entry):
    return dict(id='to-'+target,**{'from':dict(node=source,port=port),'to':dict(node=target,port=entry)})
def pair(a,port,b,entry):
    return dict(version=1,nodes=[a,b],links=[wire(a['id'],port,b['id'],entry)])
def painting(title,style,size='1:1',model='krea/v2/large/text-to-image'):
    return pair(node('brief','text','Art direction',dict(text=style),30),'text',
                node('paint','image',title,dict(model=model,size=size,variations='1'),480),'prompt')
def transform(title,kind,fields):
    return pair(node('source','upload','Original illustration',{},30),'image',
                node('finish',kind,title,fields,480),'image')
def projection(count,pitch,scale):
    graph=dict(version=1,nodes=[node('stack','upload','Horizontal slice atlas',{},30)],links=[])
    for i in range(count):
        k='view'+str(i)
        yaw=i*15 if count==24 else i*60-90
        graph['nodes'].append(node(k,'sprite-stack-render',f'View {i+1} · {yaw} degrees',
            dict(yaw=yaw,pitch=pitch,spacing=1,scale=scale,turntable=False),460+410*(i//6),60+400*(i%6)))
        graph['links'].append(wire('stack','image',k,'sheet'))
    return graph
figure_style=("hand-painted tactical miniature. Use curved hair locks, sweeping cloth folds, a clean ink "
              "contour and two broad cel shadow tones. Give armor rounded edges with short painted highlights. "
              "Keep the silhouette clear at 32 pixels. Avoid faceted surfaces and angular polygon shading")
templates={
 'portrait':painting('Officer portrait',"""A single original adult officer in a fantasy army. Square, very close three-quarter bust with both eyes visible. A pointed expression that makes the viewer want to hear the next line. One clear readable gesture of the eyebrow and mouth, eyes sharp even at 80 pixels. Handmade early 1990s Japanese fantasy OVA character cel for a premium strategy RPG. Beautiful tapered midnight ink, clean grouped bangs, sculptural two-step cel shadows, a slender warm edge of sunset on cheek and hair. One signature clasp at the collar. Hair, eyes and chin inside the central 85 percent. Rich dark turquoise sky with distant pale clouds, a red standard behind one shoulder and a few windblown bright petals at the outer foreground. Bold value groups. Edge to edge illustration. No frame, text, letters, logos, interface, other people, photorealism or 3D gloss."""),
 'realm':painting('Theater painting',"""Original widescreen cel animation background for an epic 1990s Japanese fantasy strategy RPG. Painted gouache on board. Sweeping view from a low rise across a contested land at the instant sunlight breaks through a storm. Great receding planes of saturated lapis, verdigris, apricot and amber. A tremendous specific silhouette on the upper third, curling lit cloud edges and a monumental sense of scale. Gentle open shapes and lower contrast in the lower half, room for moving pixel companies to read. Atmospheric depth and clean grouping at small scale. Landscape alone. No figures, UI, type, borders or logos.""",'3:2'),
 'planes':transform('Registered depth planes','edit',dict(model='nano-banana-3',size='1024x1024',
     prompt="""Separate the illustration into four aligned full-canvas PNG depth layers back to front. 1 complete opaque sky and distant clouds. 2 the fabric standard behind the officer. 3 the entire intact officer including every hair, face and garment together as one cel. 4 near drifting petals. Fill in hidden areas behind occluders. Transparent pixels outside each upper subject. Preserve the identity, expression, framing, colors and precise registration. No panels, labels, checkerboard, fragments or extra people.""",
     modelOpts=dict(nano_banana_3_mode='layer-decomposition',num_layers=4,resolution='1k'))),
 'miniature':transform('Full body for rigging','edit',dict(model='nano-banana-3',size='1024x1024',
     prompt=f"""Translate this officer to a single standing {figure_style}. Match the character's face, adult features, hair silhouette, clasp and uniform colors. Show the complete figure in a relaxed symmetrical A pose, front on, both boots visible and slightly separated. Keep the head large and expressive, about four heads tall overall. Short fitted cloak, two hands empty and clear of the body. Bright clean flat painted colors, crisp contrasting boots and cuffs. Neutral even light against pure white. One centered character fills 90 percent of the frame. No floor, shadow, base, equipment in hands, props, scenery, text, panels or annotations.""",
     modelOpts=dict(resolution='1k',output_format='png'))),
 'rig':transform('Rig and movement clips','model3d',dict(model='speridlabs/idol/max/turbo',prompt='',
     modelOpts=dict(image_type='synthetic',enable_pbr=False,rig=True,mesh_resolution=1024,animations=['walk','run','idle']))),
 'march':pair(node('actor','mupload','Animated officer GLB',{},30),'model',
     node('slice','slice-3d','Twelve registered walking poses',dict(preset='character',clip='walk',
     frames=12,resolution=40,slices=40,outline=True,upAxis='auto'),480),'model'),
 'headings':projection(6,23,2),
 'turn':projection(24,math.degrees(math.atan(1/6)),math.sqrt(37)),
 'concept':painting('Optional map concept',"""Original 16-bit fantasy strategy art study with a connected top-down tile landscape, coastlines, crossroads, strongholds and one iconic solid guardian. Hand clustered pixels, limited palette, coherent late afternoon light. No type or interface.""",'1k','bytedance/seedream-v5.5')
}
# Keep the classic mesh workflows intact. The production fight uses original
# large key animation drawings. Individual weapons come from the approved plan.
def cel(title,prompt):
    return transform(title,'edit',dict(model='nano-banana-3',size='1536x1024',
        prompt=prompt,modelOpts=dict(resolution='2k',output_format='png')))
stock_layout="""One landscape 3:2 production animation sheet of exactly SIX isolated drawings on a completely uniform bright green chroma key background (#00ff00). EXACTLY THREE EQUAL COLUMNS by TWO EQUAL ROWS. Centers at x 16.67%, 50%, 83.33%, y 25%, 75%. Each drawing fully inside its own invisible square with generous empty green gutters at ALL edges. Every single tip and boot fits. No grid lines or lettering. Pure green is only the backdrop. No ground, cast shadow, lettering, divisions, checkerboard, sparkle, scenery or motion effects. All outlines closed. """
fighting=stock_layout+"""Hand-drawn action cels for a lavish Japanese fantasy war OVA. Same one adult fighter six times, all facing RIGHT in side view. Identical full costume and colors, match the portrait. Six heads tall heroic proportions, expressive face, handsome hands correctly gripping ONE consistent weapon. Clean fine indigo contours varying with weight, deep ink shadows, brilliant narrow rim light and saturated jewel tones. Dramatic billowing cloth. NOT pixel art or 3D. Full bodies at identical scale, no portrait inset. Reading order left to right, then second row. 1 ready with weapon, 2 sprinting forward, 3 winding up for a strike or drawing the bowstring, 4 STRIKING to the right in powerful full extension or releasing, 5 staggering from a blow, 6 deeply bowed on one knee. Keep weapon and hair inside each cell, never cross the gutters. """
templates.update({
 'principal':painting('Key animation portrait',"""A single original adult fantasy commander. Draw an exceptionally appealing, expressive close-up in hand-inked 1990s Japanese theatrical animation. Sunlit color cel on warm ivory stock. A bright DAYTIME portrait. Soft warm sunlight illuminates the FRONT of the whole face, direct eye contact, both expressive eyes clearly lit with tiny sharp catchlights. Natural human skin in the character's own complexion, rich warm reflected light, lively rosy cheek and ear, honey and warm terracotta shadows, a tiny bright edge on the nose. Fine tapered dark sepia inks. A few windblown locks framing a strong distinctive face, confident linework, curved hair highlights. One unforgettable detail on their collar and a little movement in loose cloth. Tight square head and shoulders with the entire face large, centered and legible even at 48 pixels. Airy pale cream sky behind them. Keep saturated color on fabric and accents. No blue or violet lighting, shadow mask, backlight, silhouette, color wash, text, border, extra people, 3D or pixels."""),
 'panorama':painting('Battle stage',"""Painted background for premium fantasy war anime on 35mm film. A breathtaking original panoramic Japanese animation establishing shot, intense theatrical side lighting, sun burning through storm clouds, wind ripping glowing amber leaves through deep ultramarine shadows. A very specific epic fortress or natural monument high on the horizon. Hand painted gouache architecture, rich material detail and layered atmospheric perspective. SIDE VIEW low to the ground. Horizon on upper third. Entire lower half is a continuous gently lit empty flat field with broken rock and painted grass underfoot, darker toward the viewer, a clean fighting stage. No people, crowds, weapons, typography, character art, borders, pixel art, low-poly or vector graphics.""",'3:2'),
 'duel':cel('Six keyed hero poses',fighting),
 'cavalry':cel('Mounted officer',stock_layout+"""Original hand inked 1990s fantasy OVA. Six side views of the SAME adult officer from the reference in full costume ON the specified mount. Ride toward the RIGHT. Show the entire animal in profile, all legs, muzzle, mane, tail, rider, tack and weapon comfortably INSIDE every cell. The subject is one rider firmly seated in the saddle in all six drawings. Paint convincing reins, weight, moving cloth, narrow rim light and rich cel shadows. Correct gait and anatomy for this species. Keep scale constant, ground the hooves on a common baseline. Reading order 1 ready, 2 gathering stride, 3 raise weapon to attack, 4 decisive charge with weapon thrust forward, 5 recoiling from impact, 6 kneeling exhausted with rider leaning forward. No speed lines or effects. """),
 'gallop':cel('Mounted movement and reactions',stock_layout+"""Use this exact animation model and profile facing RIGHT in all six cells. Same identifiable officer, mount, armor, equipment, scale, palette and ink. Draw six NEW poses for the same mounted character. Fit all limbs and weapons inside each invisible square. Across top draw three successive frames of one anatomically sound gallop, rider firmly in the saddle. 1 hind legs launch and forelegs gather, 2 full extension airborne, 3 forefeet land and take weight. Bottom row 4 weapon follows through, 5 victory raising the weapon on a rearing mount, 6 defeated officer lying motionless on the ground beside folded tack, no blood. No added symbols, text or effects. """),
 'encore':cel('Six extra motion and emotion poses',stock_layout+"""Use the six-panel picture as the exact registration and character model. Keep ALL clothing, weapon, face, ink and colors identical. Replace the poses with SIX DIFFERENT FULL BODY action drawings of this same fighter facing RIGHT, following an animation exposure sheet. Each head, boot, weapon and fold stays inside its own square. Upper row left to right: (1) run, left foot extended in front, right foot stretched far back, (2) run, passing step one foot planted under hips, other knee lifted, (3) run, right foot extended, left foot stretched far back. Bottom row left to right: (4) END of the attack, leaning forward, weapon extended AFTER contact. For an archer, show the bow arm extended to the right holding a RELAXED EMPTY bow, straight undrawn bowstring, other hand flung back BEHIND the ear, arrow gone. (5) Victory! Triumphant raised weapon, roaring, strong upward silhouette. (6) Fallen in defeat, lying fully prone along the floor facing right, motionless, closed eyes, weapon lowered. No blood, text, frames, magic, scenery or arrows in flight. Keep empty pure green space between all six drawings."""),
 'company':cel('Six keyed company poses',fighting+"""Only borrow the palette and ink technique of the reference. Design a NEW anonymous helmeted conscript with an opaque dark visor and neat simple equipment. No distinctive face, no hero hair or hero accessories. """),
 'relics':cel('Illustrated equipment',stock_layout+"""Six unique illustrated treasures for the shop in an original hand-inked 1990s adventure RPG. Follow the ordered names appended to this brief. Left to right in the TOP row, then left to right in the BOTTOM row. One isolated object centered per cell, each with a unique instantly readable bold silhouette. Match the exquisite craftsmanship of the reference's costume. Painted highlights on polished metal, colored enamel, crimson thread, glinting jewel facets, dark brown ink edges, simple expressive volumes, rich bright contrast especially at thumbnail size. All objects completely in frame and well separated. No people or parts of people, no stands, borders, tiles, typography, labels, shadows or extra objects. Absolutely no green on the objects."""),
 'landmarks':cel('Painted overhead terrain',stock_layout+"""Borrow the illustration's world and sunlight. Exactly six DIFFERENT detailed isometric terrain objects from a high three-quarter overhead camera. Glorious 1990s fantasy strategy RPG hand-painted tiny landscape miniatures. Intricate gouache, soft atmospheric layers, crisp midnight outlines and cast shadows within each object. In order across the TOP row show (1) a lush dark blue-green grove of clustered pines and one amber tree, (2) a high slate and chalk rocky mountain ridge, (3) a walled stone castle with crimson pennants. Across the BOTTOM row show (4) a cluster of red roofed cottages, (5) an old horizontal stone arch bridge, (6) a fortified watchtower with blue flags. No green in objects, use deep petrol blue for leaves. No rectangular bases or hex tiles. Leave empty green gutters."""),
 'terrain':cel('Overhead ground',"""Adapt the palette, lighting and brushwork of the reference into an entire new image of nearly flat open meadow viewed vertically from above, for an illustrated tactics game. Fine atmospheric gouache textures, sunlit golden moss and cool blue-green patches, muted grassy glades and earthy flecks. Expensive hand animated 1990s fantasy landscape detail. Consistent scale edge to edge. Seamlessly repeatable play field. Very low contrast and small soft clusters. Ground ONLY. No sky, horizon, mountains, buildings, trees, shadows of figures, roads, rivers, tiles, frames, text, symbols, hexagons or grid.""")
})

folder=directory(Path('workflows'))
skill=directory(Path('.agents/skills/nanoodle'))
directory(skill/'agents')
install(skill/'SKILL.md',"""---
name: nanoodle
description: Design, inspect and test this project's Nanoodle workflows for officer portraits, depth planes, landscapes, animated GLB marches and fixed sprite turns. Use for game art pipeline work in bootstrap.sh and run.sh.
---

# Nanoodle game art

Work from the project root, three levels above this file. The artist's graph library is `workflows/`. Start with `./bootstrap.sh --check-workflows`. Restore missing templates with `./bootstrap.sh --workflows`. Both are free. Install the local runtime with `./bootstrap.sh --setup-only` if needed.

Inspect a graph offline with `.isekai/venv/bin/python -I -m nanoodle inspect workflows/march.noodle-graph.json`. The same files can open in the Nanoodle editor or via `nanoodle-mcp --graphs ./workflows` when installed. Use a new filename for an experiment. Preserve other graphs and existing artist edits. Only named, validated workflows take part in builds. New graph shapes need corresponding validation and consumption in the scripts.

* New campaigns use the principal and panorama graphs for character art and the side-on field. The duel graph converts the corresponding portrait into a 3 × 2 sheet. Company uses the same style for faceless troops. Encore takes the actual first sheet and draws six additional poses. The studio keys, checks and registers each cel at 448 pixels. Landmarks and terrain take the panorama as a reference for the overworld. Keep empty chroma gutters and match the hand, weapon and boots across all drawings. Only use the paid graph results after their private receipts verify.
* The two relics sheets take the actual kit1 through kit4 accessory names from the blueprint. Six treasures per sheet, three per officer. Check the art against Party, Inventory and Shop before reusing. The principal graph checks warm front lighting before deriving further assets.
* Separate battle locations use the same `panorama` workflow with a dedicated Patchling brief per mission. The first stage is `realm.png`, followed by `realm2.png` and `realm3.png` when commissioned. `cavalry` takes a matching portrait and the planned mount description. `gallop` uses the resulting sheet as its registration guide. The two six-pose plates are assembled into one alternate `mountN.png` for the named officer. A plan may commission one previously missing rider. Art packs retain the extra plates and briefs.
* The original `portrait` and `realm` take `brief.text` and return `paint`. The studio combines their saved style with the current Patchling design. `concept` is a separate optional map study.
* `planes`, `miniature` and `rig` take `source.image` and return `finish`. Use `result.nodes["finish"].out["images"]` for all four PNGs and `layers` for optional depth metadata. Keep the complete face on one plane.
* `march` takes `actor.model` and returns a local slice animation. Inspect `result.nodes["slice"].out["layout"]` and the twelve APNG poses in `sheet`. `headings` and `turn` take `stack.image`. Check one shared crop, loop seams, planted feet, six headings and stable silhouettes. Keep characters intact. Test with networking disabled.
* A planned first edition can illustrate the four allied officers and their rival. ART_CAST_LIMIT defaults to 5. For an authorized expanded cast, ART_CAST_LIMIT=8 lets the loop illustrate up to three deployed rivals per later edition. Inspect the missing IDs with ./run.sh --dry-run and keep the same allowance on a retry. Only the lead needs a layered portrait. The rigged map clips use 128-pixel cells. Keep maps separate from the larger combat poses. The brief comes from GPT-6.3. Luna can only merge an existing edit. Keep private models and miniature sources outside the public game. To reuse the previous set, see assets/README.md and run ./bootstrap.sh --check-assets first. ART_LIBRARY=tidetithe is opt-in. Its workflow snapshots never replace the editable project graphs.
* Krea, Nano Banana, mesh and concept calls spend NanoGPT credit. New stock miniature orders use cel shading. Custom prompts and existing paid orders are preserved. Use only authorized jobs, keep NANOGPT_API_KEY in the environment or private project .env, and report the provider's cost when available. Use the isolated run of Nanoodle from bootstrap. Avoid disclosing provider URLs, raw responses or keys. Check the private receipt in `.isekai/art-cache/` before retrying a failed job. A timeout can still be billed.

Keep graphs free of credentials and embedded personal media. The loop owns game content through the Patchling CLI. Change the reusable brief or compiler when improving the loop. Validate existing play with `./run.sh --scan` and `./run.sh --check`. Only launch a paid edition or retire a campaign when authorized.""")
install(skill/'agents/openai.yaml','''interface:
  display_name: "Nanoodle Game Art"
  short_description: "Design and validate persistent game art workflows"
  default_prompt: "Use $nanoodle to inspect my game art workflows and check which nodes run locally before editing."''')
for key,spec in templates.items():
    path=folder/(key+'.noodle-graph.json')
    install(path,json.dumps(spec,indent=2,ensure_ascii=False))
if mode=='seed':
    print('Ready · workflows/ and .agents/skills/nanoodle/ · existing files preserved')
    sys.exit()

from collections import Counter
from importlib.metadata import version
from dotenv import dotenv_values
from nanoodle import Workflow
from PIL import Image
def no_network(*args,**kwargs):raise RuntimeError('Unexpected network access during local rendering')
def parse(p):
    require(regular(p) and p.stat().st_size<=65536,'Expected small unlinked graph '+str(p))
    def unique(pairs):
        require(len(pairs)==len(dict(pairs)),f'Duplicate graph field in {p}')
        return dict(pairs)
    try:return json.loads(p.read_text(),object_pairs_hook=unique)
    except (ValueError,UnicodeError):sys.exit(f'Invalid JSON in {p}. Your original file is intact.')
def safe_text(value):
    return (isinstance(value,str) and 0<len(value.strip())<=2600 and
            not re.search(r'https?://|data:|sk-[\w-]{16,}|(?:API_KEY|PRIVATE KEY)\s*[=:]|[\x00-\x08\x0b-\x1f]',value,re.I))
def read_graph(name,base):
    # Allow natural language, layout and a short model menu. Neither the game
    # nor extra nodes in the library can add billable operations or endpoints.
    path=folder/(name+'.noodle-graph.json')
    g=parse(path)
    error=f'Unexpected workflow structure or settings in {path}. Kept the file. Review it or move it aside and run --workflows.'
    def connections(graph):
        return sorted((l['from']['node'],l['from']['port'],l['to']['node'],l['to']['port']) for l in graph['links'])
    approved=json.loads(json.dumps(base))
    raw={n['id']:n for n in g['nodes']}
    require(g.get('version',g.get('v'))==1 and connections(g)==connections(base) and
            len(raw)==len(base['nodes'])==len(g['nodes']),error)
    for node in approved['nodes']:
        origin=raw[node['id']]
        require(node['type']==origin['type'],error)
        actual=origin['fields']
        f=node['fields']
        if node['type'] in ('text','edit'):
            k='text' if node['type']=='text' else 'prompt'
            require(safe_text(actual[k]),error)
            f[k]=actual[k]
        if name in ('portrait','realm','principal','panorama') and node['type']=='image':
            require(actual['model'] in ('krea/v2/large/text-to-image','krea/v2/medium/text-to-image'),error)
            f['model']=actual['model']
        if name=='march' and node['type']=='slice-3d':
            for dim,bounds in (('slices',(8,128)),('resolution',(16,128))):
                lo,hi=bounds
                require(type(actual[dim]) is int and lo<=actual[dim]<=hi,error)
                f[dim]=actual[dim]
            require(type(actual['outline']) is bool,error)
            f['outline']=actual['outline']
        if name=='headings' and node['type']=='sprite-stack-render':
            require(type(actual['pitch']) in (float,int) and 12<=actual['pitch']<=42,error)
            f['pitch']=actual['pitch']
        require(json.dumps(actual,sort_keys=True)==json.dumps(f,sort_keys=True),error)
    if name=='headings':
        require(len({r['fields']['pitch'] for r in approved['nodes'][1:]})==1,
                'Use one fixed camera pitch for all six hex headings.')
    test=Workflow(approved,api_key='',http=no_network)
    require(not test.warnings,error)
    if mode=='check':
        print(name,'·',', '.join(v.node_id+'.'+v.field for v in test.inputs),'·',
              next((n['fields']['model'] for n in approved['nodes'] if 'model' in n['fields']),'local'))
    return approved
graphs={}
for key,spec in templates.items():
    try:graphs[key]=read_graph(key,spec)
    except (ValueError,AttributeError,TypeError,KeyError,IndexError):
        sys.exit('Invalid saved workflow '+key+'. Original file preserved.')
# The artist may have a custom prompt on disk. Upgrade only the exact
# original stock recipe in memory and keep the file unchanged.
old_figure=json.loads(json.dumps(templates['miniature']))
old_fields=old_figure['nodes'][1]['fields']
old_fields['prompt']=old_fields['prompt'].replace(figure_style,'collectible low-poly tactical miniature')
if graphs['miniature']==old_figure:
    graphs['miniature']=templates['miniature']
    require(not Workflow(graphs['miniature'],api_key='',http=no_network).warnings,'Invalid figure style')
    if mode=='check':print('Miniature · original stock prompt · cel shading for new figures · saved graph preserved')
if mode=='check':
    # Compile every graph and prove the installed package can execute
    # the two projection workflows. The marker is asymmetric so that
    # missing views and accidentally frozen rotation both fail this check.
    marker=Image.new('RGBA',(16*8,16))
    for z in range(8):
        marker.paste((210,140+z*12,48,255),(16*z+4,5,16*z+10,11))
    marker.paste((71,160,235,255),(16*6+7,3,16*6+15,6))
    with io.BytesIO() as buf:
        marker.save(buf,'PNG')
        stack=buf.getvalue()
    for label,count in [('headings',6),('turn',24)]:
        run=Workflow(graphs[label],api_key='',http=no_network)
        result=run.run({'stack.image':stack},timeout=60)
        require(not result.errors and not result.cost_usd,'Offline Nanoodle projection failed for '+label)
        views=set()
        for i in range(count):
            raw=result['view'+str(i)].bytes()
            with Image.open(io.BytesIO(raw)) as image:
                require(image.format=='PNG' and image.convert('RGBA').getbbox(),'Empty '+label+' projection')
            views.add(hashlib.sha256(raw).digest())
        require(len(views)>=count//2,'Missing rotations in '+label)
    print('Nanoodle',version('nanoodle'),'· Workflow.run · 6 headings + 24 turns rendered offline · no paid calls')
    print('Validated',len(graphs),'project graphs offline. Extra files are ignored.')
    sys.exit()

def preview(label,data,timing=None):
    # Copy only studio-produced public game PNGs to the preview allowlist.
    # The dashboard never opens pending game source or raw provider results.
    folder=work/'studio-view'
    folder.mkdir(exist_ok=True)
    require(folder.resolve()==folder,'Bad art preview folder')
    write(folder/'number',str(n).encode())
    if timing is not None:
        record(folder/(label+'.json'),dict(duration=timing['duration'],sha256=timing['sha256']))
    write(folder/('desktop-'+label+'.png'),data)
records=[]
# Workflow.run can read a saved submission or make many polls. Keep the
# number of graph executions separate from provider orders and cache hits.
executed=Counter()
cached_clips=[]
def write(p,raw):
    require(not p.is_symlink(),'Refusing linked art output')
    with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:
        f.write(raw)
        f.flush()
        os.fsync(f.fileno())
    os.replace(f.name,p)
def record(p,data):
    write(p,(json.dumps(data,indent=2,allow_nan=False)+'\n').encode())
def digest(raw):
    return hashlib.sha256(raw).hexdigest()
def image_data(raw):
    with Image.open(io.BytesIO(raw)) as im:
        if not (im.format in ('PNG','WEBP','JPEG') and max(im.size)<=4096 and min(im.size)>=384 and not im.is_animated):
            raise ValueError('Bad size or media type')
        return im.convert('RGBA' if 'A' in im.getbands() or 'transparency' in im.info else 'RGB')
def encode(im):
    buf=io.BytesIO()
    im.save(buf,format='PNG')
    return buf.getvalue()
def reference(raw):
    # NanoGPT's inline limit includes base64 expansion and the request body.
    if len(raw)<2800000:return raw
    frame=image_data(raw)
    f=io.BytesIO()
    frame.convert('RGB').save(f,format='JPEG',quality=95,subsampling=0)
    if len(f.getvalue())>=2800000:raise ValueError('Reference too large')
    return f.getvalue()
def model_data(raw):
    import struct
    if not 20<len(raw)<96*1024**2 or raw[:4]!=b'glTF' or raw[16:20]!=b'JSON':raise ValueError('Expected GLB')
    size=struct.unpack_from('<I',raw,12)[0]
    if size>16000000:raise ValueError('Unexpected model header')
    doc=json.loads(raw[20:20+size])
    if any('uri' in r and not r['uri'].startswith('data:') for k in ('buffers','images') for r in doc.get(k,[])):
        raise ValueError('Expected a self contained GLB')
    return doc
def decode_model(raw):
    return [str(entry.get('name','')) for entry in model_data(raw).get('animations',[])]
def checked_result(name,result):
    if result.errors or result.prompt_trims:raise ValueError('Node did not complete as specified')
    if name=='rig':
        raw=result['finish'].bytes()
        decode_model(raw)
        return [raw]
    if name=='planes':
        data=result.nodes['finish'].out
        refs=data['images']
        if len(refs)!=4:raise ValueError('Expected 4 layers')
        tags=[(r or {}).get('z_index') for r in data.get('layers',[])]
        if len(tags)==4 and all(type(z) is int for z in tags) and len(set(tags))==4:
            refs=[ref for _,ref in sorted(zip(tags,refs))]
        frames=[image_data(r.bytes()).convert('RGBA') for r in refs]
        ranges=[p.getchannel('A').getextrema() for p in frames]
        if (len({p.size for p in frames})!=1 or ranges[0][0]<245 or
            any(a>8 or b<40 for a,b in ranges[1:])):raise ValueError('Expected aligned transparent overlays')
        return [encode(p) for p in frames]
    shot=image_data(result['paint' if name in ('portrait','realm','principal','panorama','concept') else 'finish'].bytes())
    # Full-body turnarounds can arrive in portrait orientation. Preserve
    # the whole stance for the rig. Only the story inset requires a square.
    if name in ('portrait','principal') and abs(shot.width/shot.height-1)>.05:raise ValueError('Expected square')
    if name in ('realm','panorama') and shot.width<shot.height:raise ValueError('Expected panorama')
    return [encode(shot)]
def order_recipe(name,payload):
    def identify(graph):
        return digest(json.dumps(graph,sort_keys=True).encode()+b'\x00'+payload)
    graph=graphs[name]
    if name=='miniature' and graph==templates['miniature']:
        # Reuse the original receipt or honor a pending/failed order for
        # this exact face. A style update must never repeat an order.
        key=identify(old_figure)
        prior=Path('.isekai/art-cache')/key
        if prior.exists() or prior.is_symlink():return old_figure,key
    return graph,identify(graph)
def paid(name,detail='',source=None):
    from nanoodle.transport import default_http,HttpResponse
    if source is not None:
        payload=reference(source)
        given={'source.image':payload}
    else:
        require(safe_text(detail),'Invalid art brief. Keep the design descriptive and free of secrets.')
        text=graphs[name]['nodes'][0]['fields']['text']+'\nScene direction. '+detail
        given={'brief.text':text}
        payload=text.encode()
    direction=''
    if source and name in ('duel','company','landmarks','terrain','cavalry','relics') and detail:
        require(safe_text(detail),'Invalid scene direction.')
        direction='\nDesign reference for this plate. '+detail[:700]
        payload+=b'\0'+direction.encode()
    spec,tag=order_recipe(name,payload)
    graph=json.loads(json.dumps(spec))
    if direction:graph['nodes'][1]['fields']['prompt']+=direction
    model=graph['nodes'][1]['fields']['model']
    d=directory(cache/tag)
    status=d/'receipt.json'
    event=dict(job=name,model=model,cache=tag,runtime=version('nanoodle'))
    records.append(event)
    def save(state):
        event['state']=state
        record(status,event)
        record(journal,records)
    count=4 if name=='planes' else 1
    outputs=[d/(str(i)+('.glb' if name=='rig' else '.png')) for i in range(count)]
    if regular(status):
        previous=json.loads(status.read_text())
        if previous.get('state')=='ready':
            require(all(regular(p) for p in outputs) and previous.get('sha256')==[digest(p.read_bytes()) for p in outputs],
                    'Saved art failed verification. No second order was placed.')
            event.update(state='cached',sha256=previous['sha256'])
            record(journal,records)
            print('Nanoodle ·',name,'· reused verified asset')
            return [p.read_bytes() for p in outputs]
    # One network submission per stage. If interrupted after acceptance, replay
    # the same receipt into Nanoodle, which can resume a mesh status poll.
    accepted=d/'accepted.json'
    pending=d/'requested'
    def failure():
        msg=f'Nanoodle · {name} unavailable · see .isekai/art-cache/{tag}/receipt.json'
        if art=='nanoodle' or name=='concept' or (mesh=='paid' and name in ('portrait','principal','miniature','rig')):
            sys.exit(msg+'. No duplicate request. See --help before retrying.')
        print(msg+' · using available art',file=sys.stderr)
        return []
    if pending.exists() and not regular(accepted):
        if os.environ.get('ART_RETRY','')!=tag or not regular(pending):
            event['state']='held'
            record(journal,records)
            return failure()
        old=directory(d/('attempt-'+str(len(list(d.glob('attempt-*')))+1)))
        for p in (pending,status):
            if regular(p):p.replace(old/p.name)
    if regular(accepted):
        event['resumed']=True
    if name in ('planes','miniature','duel','company','landmarks','terrain','encore','cavalry','gallop','relics'):
        graph['nodes'][1]['fields']['modelOpts']['clientRequestId']='studio-'+tag[:36]
    def transport(method,url,headers=None,body=None,timeout=None,**kwargs):
        if method=='POST':
            if regular(accepted):
                saved=json.loads(accepted.read_text())
                return HttpResponse(saved['status'],saved['headers'],saved['body'].encode())
            with pending.open('xb') as f:f.write(b'Submitted or unknown. Check provider billing before a retry.\n')
        if method=='GET' and not any(k.lower() in ('authorization','x-api-key') for k in headers or {}):
            # A new signed image or model can take a moment to reach storage.
            # Only retry unauthenticated retrieval of an accepted output.
            from nanoodle.errors import NanoodleError
            from urllib.parse import urlsplit
            import time
            if urlsplit(url).scheme!='https':raise ValueError('Expected secure media URL')
            for attempt,delay in enumerate((0,1,3)):
                if delay:
                    print('Nanoodle · retrying media download · no new order')
                    time.sleep(delay)
                try:
                    media=default_http(method,url,headers=headers,body=body,timeout=min(75,timeout or 75),**kwargs)
                    if media.status not in (403,404,408,425,429) and media.status<500:return media
                    event['media_status']=int(media.status)
                    if attempt==2:return media
                except (NanoodleError,OSError):
                    if attempt==2:raise
        response=default_http(method,url,headers=headers,body=body,timeout=timeout,**kwargs)
        if method=='POST':
            event['http']=int(response.status)
            if 200<=response.status<300:
                record(accepted,dict(status=response.status,headers={k:v for k,v in response.headers.items()
                    if k in ('x-cost','x-nano-cost','content-type')},body=response.text()))
        return response
    print('Nanoodle ·',name,'·',model,'·','resuming' if regular(accepted) else 'one paid job')
    save('started')
    try:
        executed[name]+=1
        result=Workflow(graph,api_key=nano,http=transport,timeouts={'http':400}).run(given,timeout=1540 if name=='rig' else 450)
        if result.cost_exact or result.cost_usd:
            event['usd']=round(float(result.cost_usd),7)
            event['exact']=bool(result.cost_exact)
            print('Nanoodle ·',name,'· reported cost $%.4f'%event['usd'])
        if result.errors:
            note=str(result.errors[0].get('message',''))
            for term in ('clientRequestId','unsupported','insufficient','too large','401','402','403','429','timeout','no model url','no image'):
                if term.lower() in note.lower():event['reason']=term;break
        data=checked_result(name,result)
        for target,raw in zip(outputs,data,strict=True):write(target,raw)
        event['sha256']=[digest(raw) for raw in data]
        save('ready')
        accepted.unlink(missing_ok=True)
        return data
    except Exception as exc:
        event['error']=type(exc).__name__
        save('incomplete')
        return failure()

def atlas(raw,scenery=False):
    # Nanoodle returns a registration sheet. Pack the six independent
    # drawings at their real scale, with a common baseline and soft key.
    import numpy as np
    pic=np.asarray(image_data(raw).convert('RGB'),dtype=np.int16)
    H,W=pic.shape[:2]
    red,g,blue=pic.transpose(2,0,1)
    green=g-np.maximum(red,blue)
    border=np.concatenate([green[:8].ravel(),green[-8:].ravel(),green[:,:8].ravel(),green[:,-8:].ravel()])
    key=float(np.median(border))
    if key<62:raise ValueError('Sheet has no chroma key')
    transparency=np.clip((green.astype('f4')-max(5,key*.07))/(max(15,key*.73)),0,1)
    alpha=((1-transparency)*255).round().astype('uint8')
    # Recover antialiased edge colors from the known key. Despill thin rims.
    neutral=np.maximum(red,blue)
    pic[:,:,1]=np.where(green>key*.09,np.minimum(g,neutral+4),g)
    data=np.dstack([pic.astype('uint8'),alpha])
    data[alpha<17]=0
    strong=alpha>135
    def split(profile,boundary,room):
        x=np.arange(len(profile))
        score=np.where(abs(x-boundary)<room,profile+abs(x-boundary)/room*1.4,1e8)
        return int(np.argmin(score))
    mids=split(strong.sum(1),H/2,H*.115)
    cells=[]
    for top,bottom in [(0,mids),(mids,H)]:
        strikes=strong[top:bottom].sum(0)
        divs=[0,split(strikes,W/3,W*.105),split(strikes,W*2/3,W*.105),W]
        for l,r in zip(divs,divs[1:]):
            rawcell=data[top:bottom,l:r].copy()
            ih,iw=rawcell.shape[:2]
            # Segment rows into connected silhouette spans. Sideline marks,
            # editor guides and an adjacent weapon tip cannot shift a foot.
            def components(mask):
                refs=[];sizes=[];boxes=[];prior=[];runs=[]
                def find(a):
                    while refs[a]!=a:refs[a]=refs[refs[a]];a=refs[a]
                    return a
                for y,row in enumerate(mask):
                    spans=np.flatnonzero(np.diff(row,prepend=False,append=False)).reshape(-1,2)
                    new=[]
                    for start,end in spans.tolist():
                        parents=[find(c) for l0,r0,c in prior if l0<=end and start<=r0]
                        if parents:
                            idx=min(parents)
                            for n0 in set(parents)-{idx}:
                                refs[n0]=idx
                                sizes[idx]+=sizes[n0]
                                a,b,c,d=boxes[n0];left,up,right,down=boxes[idx]
                                boxes[idx]=[min(left,a),min(up,b),max(right,c),max(down,d)]
                        else:
                            idx=len(refs);refs.append(idx);sizes.append(0);boxes.append([start,y,end,y])
                        sizes[idx]+=end-start
                        box=boxes[idx];box[0]=min(box[0],start);box[2]=max(box[2],end);box[3]=y
                        new.append((start,end,idx));runs.append((y,start,end,idx))
                    prior=new
                if not sizes:raise ValueError('Empty key pose')
                largest=max(range(len(sizes)),key=sizes.__getitem__)
                core=sizes[largest];left,up,right,down=boxes[largest]
                if core<.016*iw*ih or core>.87*iw*ih or down-up<.20*ih:raise ValueError('Ambiguous key pose')
                keep={largest}
                for idx,size in enumerate(sizes):
                    a,b,c,d=boxes[idx]
                    if refs[idx]!=idx or size<core*.004:continue
                    if min(a,b,iw-c,ih-d)<3:continue
                    if min(c-left,right-a)>-.07*iw and min(d-up,down-b)>-.08*ih:keep.add(idx)
                active=np.zeros_like(mask)
                for y,a,b,idx in runs:
                    if find(idx) in keep:active[y,a:b]=True
                return active
            obj=components(rawcell[:,:,3]>55)
            ys,xs=np.nonzero(obj)
            x0,x1=max(0,int(xs.min())-2),min(iw,int(xs.max())+3)
            y0,y1=max(0,int(ys.min())-2),min(ih,int(ys.max())+3)
            span=xs[(ys>y0+.35*(y1-y0))&(ys<y0+.8*(y1-y0))]
            mid=.5*(x0+x1) if scenery or not len(span) else float(np.median(span))
            anchor=round(.63*mid+.37*(x0+x1)*.5-x0)
            from PIL import ImageFilter
            mask=np.asarray(Image.fromarray(obj.astype('uint8')).filter(ImageFilter.MaxFilter(3)))
            rawcell[mask==0]=0
            cell=Image.fromarray(rawcell[y0:y1,x0:x1])
            cells.append((cell,anchor))
    size=448
    result=Image.new('RGBA',(3*size,2*size))
    ref=max(c.height for c,m in cells)
    for i,(im,anchor) in enumerate(cells):
        room=max(anchor,im.width-anchor)
        scale=min(size*.46/max(1,room),size*.89/(im.height if scenery else ref))
        w,h=round(im.width*scale),round(im.height*scale)
        if min(w,h)<30:raise ValueError('Under-resolved pose')
        im=im.resize((w,h),Image.Resampling.LANCZOS)
        dest=(i%3*size+size//2-round(anchor*scale),i//3*size+round(size*.94)-h)
        result.paste(im,dest)
    return encode(result)

def drawing(name,brief,reference_data,filename):
    batch=paid(name,detail=brief,source=reference_data)
    if not batch:return
    try:raw=atlas(batch[0],name in ('landmarks','relics'))
    except ValueError as exc:
        print('Nanoodle ·',name,'·',exc,'· held unregistered sheet for inspection')
        if art=='nanoodle':raise
        return
    if name in ('duel','company','cavalry'):
        extra=paid('gallop' if name=='cavalry' else 'encore',source=batch[0])
        if extra:
            try:
                next_cels=atlas(extra[0])
                joined=Image.new('RGBA',(3*448,4*448))
                joined.paste(image_data(raw),(0,0));joined.paste(image_data(next_cels),(0,896))
                raw=encode(joined)
            except ValueError as exc:
                print('Nanoodle ·',name,'·',exc,'· using first six cels')
                if art=='nanoodle':raise
    send(filename,raw)
    print('Nanoodle ·',filename,'·',image_data(raw).height//448*3,'registered 448px cels')
    preview('cels' if name=='duel' else name,raw)


def forward(raw):
    # Idol rigs use Y-up. Infer forward from the two ankle-to-toe vectors
    # when the bind pose uses simple offsets. Snap to a cardinal axis to
    # cancel small foot splay. Unfamiliar skeletons use the graph default.
    doc=model_data(raw)
    nodes=doc.get('nodes',[])
    parents={child:i for i,node in enumerate(nodes) for child in node.get('children',[])}
    tips=[]
    for index in {v for skin in doc.get('skins',[]) for v in skin.get('joints',[])}:
        node=nodes[index]
        if node.get('children'):continue
        x,y,z=node.get('translation',(0,0,0))
        height=0
        lineage=set()
        while index is not None:
            if index in lineage:raise ValueError('Bad skeleton')
            lineage.add(index)
            joint=nodes[index]
            if any(k in joint for k in ('rotation','matrix','scale')):return 90
            height+=joint.get('translation',(0,0,0))[1]
            index=parents.get(index)
        tips.append((height,x,z))
    if len(tips)<2:return 90
    (a,x,z),(b,u,v)=sorted(tips)[:2]
    if abs(b-a)>math.hypot(x+u,z+v) or math.hypot(x+u,z+v)<1e-6:return 90
    return round(math.degrees(math.atan2(z+v,x+u))/90)*90

def walking_sheet(raw,action,filename,dimension=128):
    import numpy as np
    # Sample a real animated solid. Never warp a portrait to fake a walk.
    from nanoodle.sprite_animation import read_stack_animation
    names=decode_model(raw)
    clip=next((v for v in names if action in v.lower()),None)
    if not clip:raise ValueError('Required motion missing')
    yaw=forward(raw)
    fields=graphs['march']['nodes'][1]['fields']
    spec=dict(v=2,model=digest(raw),clip=clip,yaw=yaw,graphs=[graphs[k] for k in ('march','headings')])
    if dimension!=64:spec.update(v=3,size=dimension)
    key=digest(json.dumps(spec,sort_keys=True).encode())
    if mode!='verify':
        saved=directory(Path('.isekai/pose-cache')/key)
        pic=saved/'sheet.png'
        stamp=saved/'motion.json'
        if regular(pic) and regular(stamp):
            meta=json.loads(stamp.read_text())
            if digest(pic.read_bytes())==meta.get('sha256'):
                cached_clips.append(filename)
                return pic.read_bytes(),meta['duration'],yaw
    def local(name,graph,inputs,seconds):
        executed[name]+=1
        result=Workflow(graph,api_key='',http=no_network).run(inputs,timeout=seconds)
        if result.errors or result.cost_usd:raise ValueError('Local stack rendering failed')
        return result
    # The saved graph can preview at low resolution. Supersample output.
    # A dark outline on every horizontal cross section stripes the coat.
    # Apply it just once to the combined silhouette in screen space.
    g=json.loads(json.dumps(graphs['march']))
    g['nodes'][1]['fields'].update(clip=clip,outline=False,resolution=max(96,fields['resolution']),
                                   slices=max(120,fields['slices']))
    cameras=json.loads(json.dumps(graphs['headings']))
    for camera in cameras['nodes'][1:]:camera['fields']['yaw']+=90-yaw
    print(f'Nanoodle · sampling {action}, 12 poses × 6 hex headings')
    poses=local('march',g,{'actor.model':raw},300).nodes['slice'].out
    seq=read_stack_animation(poses['sheet'].bytes())
    duration=json.loads(poses['layout'])['animation']['duration']
    if not seq or len(seq.delays)!=12 or not 0<duration<60:raise ValueError('Bad motion atlas')
    pictures=[]
    for t in range(12):
        w,h,data=seq.sheet(t)
        atlas=encode(Image.frombytes('RGBA',(w,h),data))
        turns=local('headings',cameras,{'stack.image':atlas},45)
        for row in range(6):
            im=Image.open(io.BytesIO(turns['view'+str(row)].bytes())).convert('RGBA')
            if not im.getbbox():raise ValueError('Empty walk pose')
            pictures.append(im)
    W,H=pictures[0].size
    if len({p.size for p in pictures})!=1:raise ValueError('Varying cameras')
    bounds=[p.getbbox() for p in pictures]
    left,top,right,bottom=[op(v) for op,v in zip((min,min,max,max),zip(*bounds))]
    # One common square. The feet can lift, the camera cannot chase them.
    crop=max(W-2*min(left,W-right),bottom-top)
    rim=max(3,round(crop*.05))
    side=crop+2*rim
    rect=((W-side)//2,bottom+rim-side,(W-side)//2+side,bottom+rim)
    sheet=Image.new('RGBA',(12*dimension,6*dimension))
    for i,im in enumerate(pictures):
        if dimension!=64:
            from PIL import ImageFilter
            tile=im.crop(rect).resize((dimension,dimension),Image.Resampling.LANCZOS)
            if fields['outline']:
                edge=tile.getchannel('A').filter(ImageFilter.MaxFilter(3))
                ink=Image.new('RGBA',(dimension,dimension),(22,15,39,0))
                ink.putalpha(edge)
                tile=Image.alpha_composite(ink,tile)
            require(tile.getbbox(),'Empty map pose')
            x,y=divmod(i,6)
            sheet.paste(tile,(x*dimension,y*dimension))
            continue
        # Legacy replay of the original 64px library.

        tile=np.array(im.crop(rect).resize((64,64),Image.Resampling.BOX))
        ink=tile[:,:,3]>128
        if not ink.any():raise ValueError('Empty projected pose')
        tile[~ink]=0
        tile[ink,3]=255
        # Stable lighting across poses, with a short color ramp for crisp
        # pixel clusters at map scale. Nearest sampling in the browser.
        tile[ink,:3]=np.clip(np.rint((tile[ink,:3]*1.11+4)/8)*8,0,255).astype('uint8')
        if fields['outline']:
            edge=np.logical_or.reduce([np.roll(ink,d,k) for d in (-1,1) for k in (0,1)])&~ink
            tile[edge]=[35,22,40,255]
        if tile[[0,-1],:,3].any() or tile[:,[0,-1],3].any():raise ValueError('Clipped projected pose')
        x,y=divmod(i,6)
        sheet.paste(Image.fromarray(tile),(x*64,y*64))
    for row in range(6):
        if len({sheet.crop((i*dimension,row*dimension,(i+1)*dimension,(row+1)*dimension)).tobytes() for i in range(12)})<3:
            raise ValueError('Static march')
    data=encode(sheet)
    if mode!='verify':
        write(pic,data)
        record(stamp,dict(duration=round(duration,3),sha256=digest(data)))
    return data,round(duration,3),yaw

def send(filename,raw):
    if regular(out/filename) and (out/filename).read_bytes()==raw:return
    require(not (out/filename).exists(),'Will not replace an existing asset '+filename)
    write(out/filename,raw)
    if n==1 and re.fullmatch(r'face[1-4]\.png',filename):
        preview('hero'+filename[4],raw)
def face_light(raw):
    # Check a thumbnail of the center of the face. An art-direction
    # heuristic, never a recoloring filter or a skin classifier.
    small=image_data(raw).convert('RGB').resize((100,100))
    chips=small.crop((30,34,70,72)).get_flattened_data()
    def frac(test):return round(sum(test(*rgb) for rgb in chips)/len(chips),3)
    violet=frac(lambda r,g,b:b>=g+10 and b>.78*r and r>=g+4)
    warm=frac(lambda r,g,b:r>=b+10 and r>=g+7 and g>=b-4 and r>60)
    shade=frac(lambda r,g,b:max(r,g,b)<75)
    blue=frac(lambda r,g,b:b>=r+5)
    score=warm-.8*violet-.48*blue-.42*shade
    return dict(violet=violet,warm=warm,shade=shade,blue=blue,score=round(score,3),
                review=violet>.18 or (shade>.6 and warm<.25) or (warm<.2 and blue>.23))
def product(path,job,detail='',source=None):
    data=paid(job,detail,source)
    if data and job=='principal' and graphs[job]==templates[job]:
        first=face_light(data[0]);test=dict(primary=first,chosen='primary')
        if first['review']:
            # At most one distinct, cache-keyed daylight retake BEFORE any
            # dependent pose, layer or mesh. Never re-submit a paid job.
            alt=paid(job,detail[:2000]+' Portrait retake. Keep identity and clothing. Bright cloud-soft neutral daylight, the entire face in sunlight. Both cheeks and the forehead radiant and fully exposed, natural warm skin, reddish brown ink, amber bounce. White sky. No dark shadows or dramatic light effects.')
            if alt:
                second=face_light(alt[0]);test.update(retake=second)
                if second['score']>first['score']:test.update(chosen='retake');data=alt
        record(work/('light-'+Path(path).stem+'.json'),test)
        print('Portrait light ·',path,'·',test['chosen'],test[test['chosen']])
    if data:
        send(path,data[0])
        preview('portrait' if job in ('portrait','principal') else 'vista',data[0])
        return data[0]
def prior_run(pointer):
    if not regular(pointer):return
    label=pointer.read_text().strip()
    if not re.fullmatch(r'[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9_]{8}',label):return
    prior=work.parent/label
    if prior.resolve()==prior and prior.is_dir():return prior
def prior_cast():
    history=prior_run(work/'previous-run')
    visited=set()
    while history and history not in visited:
        visited.add(history)
        saved=history/'cast.json'
        if regular(saved):return json.loads(saved.read_text())
        # The first version kept the same identity in two separate receipts.
        if regular(history/'art.json') and regular(history/'walk.json'):
            tag=next((r['cache'] for r in json.loads((history/'art.json').read_text())
                      if r.get('job')=='rig' and r.get('state') in ('ready','cached')),None)
            index=int((history/'number').read_text())
            portrait=json.loads((history/'design.json').read_text()).get('portrait','') if regular(history/'design.json') else ''
            if tag:return {str(index):dict(rig=tag,portrait=portrait,
                sheets={'march':json.loads((history/'walk.json').read_text())})}
        history=prior_run(history/'retried')
    return {}
def project(index,raw,tag,description,previous=None):
    motions={};names=decode_model(raw)
    for stem,action in CLIPS.items():
        if action!='walk' and not any(action in name.lower() for name in names):continue
        filename=stem+str(index)+'.png'
        try:
            picture,duration,yaw=walking_sheet(raw,action,filename)
        except Exception as exc:
            print('Local '+action+' could not be baked · '+type(exc).__name__+'. Kept the cached rig.',file=sys.stderr)
            if action=='walk':
                if mesh=='paid' or art=='nanoodle' or library:sys.exit(1)
                return previous
            continue
        target=out/filename
        if target.exists() and previous is not None:
            known=previous.get('sheets',{}).get(stem,{}).get('sha256')
            require(regular(target) and known==digest(target.read_bytes()),'Existing movement art changed. Current game preserved.')
            if digest(picture)!=known:write(target,picture)
        else:
            # An interrupted art stage may already have projected the rig
            # but not yet saved cast.json. Accept an identical sheet through
            # the normal immutable writer, which rejects any changed bytes.
            send(filename,picture)
        motions[stem]=dict(poses=12,headings=6,size=128,duration=duration,sha256=digest(picture),forward=yaw)
        # Show completed clips immediately even when the next clip or a
        # paid order is still rendering. Keep a newer officer on display
        # when processing an unchanged cache hit from a much older cast.
        if index==n or index==n-1 and (previous or {}).get('sheets',{}).get(stem)!=motions[stem]:
            preview({'march':'poses','sprint':'sprint','rest':'rest'}[stem],picture,motions[stem])
        if index==n and action=='walk':record(work/'walk.json',motions[stem])
        print('Nanoodle ·',filename,'·',duration,'s · 12 poses × 6 headings')
    return dict(rig=tag,portrait=description,sheets=motions)
# An opt-in pack lives outside both the hosted game and the replaceable
# studio state. Use only known image slots. Snapshots never install code or
# replace the artist's live workflows. They have no provider receipts.
def extra_briefs(data):
    require(isinstance(data,dict) and len(data)<=7 and all(
        re.fullmatch(r'(?:realm[23]|mount[1-5])\.png',f) and safe_text(note) for f,note in data.items()),
        'Invalid saved battle location or mount description.')
    return data
def pack_ids(actors):
    # A deployed rival can have a higher ID than a reserve without a rig.
    # The founding party and every declared officer must still be complete.
    if not isinstance(actors,dict) or not 1<=len(actors)<=24:return False
    keys=set(actors)
    return keys==set(map(str,range(1,len(keys)+1))) or set('1234')<=keys<=set('123456789')
def album(name,staged=None):
    require(isinstance(name,str) and re.fullmatch('[a-z0-9][a-z0-9_-]{0,47}',name),'Invalid ART_LIBRARY name.')
    base=staged or Path('assets')/name
    manifest=base/'manifest.json'
    require(base.absolute()==base.resolve() and regular(manifest) and manifest.stat().st_size<=150000,
            'Missing or linked asset pack. No orders placed.')
    catalog=parse(manifest)
    items=catalog['files']
    actors=catalog['officers']
    require(catalog['version']==1 and isinstance(items,dict) and 1<=len(items)<=300 and
            pack_ids(actors)
            and safe_text(catalog['landscape']),'Incomplete asset pack.')
    for key,stamp in items.items():
        require(re.fullmatch(r'(?:art|source|workflows|patterns|emblems)/[a-zA-Z0-9_-][a-zA-Z0-9_.-]*\.(?:json|png|glb)',key)
                and re.fullmatch('[a-f0-9]{64}',stamp),'Bad asset index.')
    def read_file(key):
        p=base/key
        require(key in items and p.absolute()==p.resolve() and regular(p) and p.stat().st_size<(96 if key.endswith('.glb') else 16)*1024**2,
                'Missing or unsafe library asset '+key)
        raw=p.read_bytes()
        require(digest(raw)==items[key],'Changed library asset '+key+'. No replacement ordered.')
        return raw
    for i,actor in actors.items():
        planes=sum(f'art/face{i}-{j}.png' in items for j in range(4))
        require(safe_text(actor['portrait']) and f'art/face{i}.png' in items and
            planes in (0,4) and f'source/rig{i}.glb' in items and
            f'source/miniature{i}.png' in items and 'art/realm.png' in items,
            'Incomplete artwork for a saved officer.')
    require(all('art/'+f in items for f in extra_briefs(catalog.get('extra_briefs',{}))),'Missing described art.')
    return catalog,read_file

def check_pack(label,staged=None):
    catalog,load=album(label,staged)
    for name in catalog['files']:
        raw=load(name)
        if name.endswith('.png'):
            with Image.open(io.BytesIO(raw)) as im:
                require(im.format=='PNG' and max(im.size)<=4096 and not im.is_animated,'Unexpected library image.')
                im.verify()
        elif name.endswith('.glb'):
            require('walk' in decode_model(raw),'Saved motion missing.')
        else:json.loads(raw)
    for i,actor in catalog['officers'].items():
        require('march' in actor['sheets'],'Saved walking sheet required.')
        for stem,meta in actor['sheets'].items():
            require(stem in CLIPS and meta['sha256']==catalog['files'][f'art/{stem}{i}.png'] and
                    meta['headings']==6 and meta['poses']==12 and 0<meta['duration']<60,
                    'Saved sheet and motion record disagree.')
    return catalog

def rig_for(i,actor):
    key=actor['rig']
    if source:=actor.get('library'):
        pack,read=album(source)
        raw=read(f'source/rig{i}.glb')
        require(key==digest(raw),'Asset pack changed during the campaign.')
        return raw
    d=Path('.isekai/art-cache')/key
    glb=d/'0.glb';receipt=d/'receipt.json'
    if d.absolute()!=d.resolve() or not regular(glb) or not regular(receipt):
        require(mode!='verify','Missing original officer model or receipt.')
        return
    event=parse(receipt)
    raw=glb.read_bytes()
    require(event.get('job')=='rig' and event.get('state')=='ready' and event.get('cache')==key and
            event.get('sha256')==[digest(raw)],'Saved rig changed. No replacement ordered.')
    return raw


def verify_art():
    # Read only the currently published edition. Never invoke the ordering
    # code, refresh a cache, consult .env or reuse a previously baked sheet.
    meta=Path('game/edition.json')
    require(regular(meta) and not meta.parent.is_symlink(),'Publish a game before verifying its commissioned art.')
    before=meta.read_bytes()
    edition=json.loads(before)
    tag=edition.get('run','')
    require(re.fullmatch(r'[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9_]{8}',tag),'Invalid published run ID')
    folder=directory(Path('.isekai/rounds')/tag)
    public=directory(Path('game/art'))
    def load(p,optional=False):
        if optional and not p.exists() and not p.is_symlink():return {}
        require(regular(p) and p.stat().st_size<1048576,'Missing or invalid receipt '+p.name)
        data=json.loads(p.read_bytes())
        require(isinstance(data,dict),'Invalid art record '+p.name)
        return data
    manifest=load(folder/'art-files.json',optional=True)
    cast=load(folder/'cast.json',optional=True)
    pattern=r'(?:face\d+(?:-[0-3])?|(?:march|sprint|rest|duel|company)\d+|realm[23]?|mount[1-5]|relics[12]|landmarks|terrain)\.png'
    files={'art/'+p.name:p for p in public.iterdir() if re.fullmatch(pattern,p.name)}
    require(set(manifest)==set(files),'Published art and commission inventory differ. No changes made.')
    for name,p in files.items():
        require(regular(p) and digest(p.read_bytes())==manifest[name],'Published art changed · '+name)
    print('Nanoodle',version('nanoodle'),'· edition',edition['round'],'·',len(files),'commissioned PNG hashes verified')
    rebuilt=set()
    for i,actor in cast.items():
        require(re.fullmatch('[1-9][0-9]?',i) and isinstance(actor,dict) and
                isinstance(actor.get('sheets'),dict) and 'march' in actor['sheets'] and
                isinstance(actor.get('rig'),str) and re.fullmatch('[a-f0-9]{64}',actor['rig']),
                'Invalid saved cast')
        raw=rig_for(i,actor)
        for stem,details in actor['sheets'].items():
            action=CLIPS.get(stem)
            name='art/'+stem+i+'.png'
            require(action and name in manifest and isinstance(details,dict) and
                    details.get('poses')==12 and details.get('headings')==6 and
                    details.get('sha256')==manifest[name],
                    'Cast and commissioned motion sheets differ.')
            data,duration,yaw=walking_sheet(raw,action,name,details.get('size',64))
            require(digest(data)==manifest[name] and details.get('duration')==duration and details.get('forward')==yaw,
                    'Local projection differs from '+name+'. Check saved workflow edits and package versions.')
            rebuilt.add(name)
            print('Matched',name,'·',duration,'s')
    require(rebuilt=={name for name in files if re.fullmatch(r'art/(?:march|sprint|rest)\d+\.png',name)},
            'Missing original cast for a published motion sheet.')
    require(regular(meta) and before==meta.read_bytes(),'The published edition changed. Run the check again.')
    require(not cached_clips and executed['march']==len(rebuilt) and executed['headings']==12*len(rebuilt),
            'Incomplete local Nanoodle replay')
    if rebuilt:
        print('Workflow.run · march ×',executed['march'],'· headings ×',executed['headings'],
              '·',len(rebuilt),'identical sheets ·',len(rebuilt)*12*6,'views · pose cache bypassed')
    else:print('No commissioned mesh animations in this edition. Try --check-workflows for sample projections.')
    print('Offline verification only. No paid calls or file changes.')

def pack_kits(plan):
    result={}
    for p in range(1,5):
        name='kit'+str(p)
        if name in plan:
            names=plan[name]
            require(isinstance(names,list) and len(names)==3 and all(isinstance(x,str) and
                    re.fullmatch(r'[A-Za-z][A-Za-z ]{0,14}[A-Za-z]',x) for x in names),'Invalid kit names')
            result[name]=names
    return result
def save_pack():
    """Export the published artwork alone. Pack creation never calls a provider."""
    import shutil
    meta=Path('game/edition.json')
    identifier=os.environ.get('ART_PACK','').strip()
    require(re.fullmatch('[a-z0-9][a-z0-9_-]{0,47}',identifier),
            'Choose a new name, for example ART_PACK=expedition ./bootstrap.sh --save-assets.')
    library_root=Path('assets')
    require(not library_root.is_symlink(),'Cannot use a linked library.')
    library_root.mkdir(mode=0o700,exist_ok=True)
    target=library_root/identifier
    require(not target.exists() and not target.is_symlink(),'This asset pack already exists. Choose another name.')
    require(regular(meta) and meta.absolute()==meta.resolve(),'Publish a game first.')
    before=meta.read_bytes()
    edition=parse(meta)
    tag=edition['run']
    require(re.fullmatch(r'[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9_]{8}',tag) and
            type(edition['round']) is int and edition['round']>0,'Invalid game edition.')
    source=directory(Path('.isekai/rounds')/tag)
    cast=parse(source/'cast.json')
    manifest=parse(source/'art-files.json')
    plan=parse(source/'blueprint.json') if regular(source/'blueprint.json') else {}
    public=directory(Path('game/art'))
    require(pack_ids(cast),
            'This pack needs a complete set of officers with motion data. No copy made.')
    title=plan.get('title') or 'Campaign '+str(edition['round'])
    vista=plan.get('vista') or 'Use the saved panoramic landscape.'
    require(safe_text(title) and safe_text(vista),'Invalid art description.')
    stage=Path(tempfile.mkdtemp(dir=library_root,prefix='.packing-'))
    items={}
    actors={}
    def emit(path,raw):
        dest=stage/path
        dest.parent.mkdir(exist_ok=True,mode=0o700)
        write(dest,raw);items[path]=digest(raw)
    try:
        for name,expected in manifest.items():
            require(re.fullmatch(r'art/(?:face[1-9]\d?(?:-[0-3])?|(?:march|sprint|rest|duel|company)[1-9]\d?|realm[23]?|mount[1-5]|relics[12]|landmarks|terrain)\.png',name),
                    'Unknown commissioned file.')
            path=Path('game')/name
            require(regular(path) and path.stat().st_size<16*1024**2,'Missing commissioned art.')
            raw=path.read_bytes()
            require(digest(raw)==expected,'Changed published art '+name)
            emit(name,raw)
        for index,who in cast.items():
            require(re.fullmatch(r'[1-9][0-9]?',index) and re.fullmatch('[0-9a-f]{64}',who['rig'])
                and safe_text(who['portrait']),'Bad officer record.')
            rig=rig_for(index,who)
            require(rig and 'walk' in decode_model(rig),'Missing saved rig '+index)
            if who.get('library'):
                original,get=album(who['library'])
                mini=get('source/miniature'+index+'.png')
                vista=original['landscape']
            else:
                # Match the actual source image to its order, without copying any requests or receipts.
                def job(name,picture):
                    return order_recipe(name,reference(picture))[1]
                key=job('miniature',(stage/f'art/face{index}.png').read_bytes())
                folder=directory(Path('.isekai/art-cache')/key)
                event=parse(folder/'receipt.json')
                photo=folder/'0.png'
                require(regular(photo) and event.get('job')=='miniature' and event.get('cache')==key
                        and event.get('state')=='ready','Missing original figure '+index)
                mini=photo.read_bytes()
                require(event.get('sha256')==[digest(mini)] and job('rig',mini)==who['rig'],
                        'Current graphs do not match the original figure and rig.')
            emit(f'source/miniature{index}.png',mini)
            emit(f'source/rig{index}.glb',rig)
            clips={}
            for stem,entry in who['sheets'].items():
                require(stem in CLIPS and entry['sha256']==items['art/'+stem+index+'.png'],'Unrecognized motion data.')
                clips[stem]={k:entry[k] for k in ('sha256','duration','poses','headings','forward')}
                clips[stem]['size']=entry.get('size',64)
                require(all(type(clips[stem][k]) in (int,float) for k in ('duration','poses','headings','forward')),
                        'Invalid motion record.')
            actors[index]=dict(portrait=who['portrait'],sheets=clips)
        for path in sorted(public.glob('cel*.sprite.json')):
            if not re.fullmatch(r'cel[1-9]\d*\.sprite\.json',path.name):continue
            drawing=parse(path)
            require(set(drawing)<={'name','pixels','palette','depth'} and
                    not re.search(r'https?://|data:|sk-[\w-]{16,}|API_KEY|PRIVATE KEY',path.read_text(),re.I),
                    'Unexpected text in emblem.')
            pic=path.with_name(path.name.removesuffix('.sprite.json')+'.png')
            require(regular(pic),'Missing rendered emblem.')
            emit('art/'+path.name,path.read_bytes())
            emit('art/'+pic.name,pic.read_bytes())
        # Only export validated graph fields, never editor-local metadata or uploads.
        for key,graph in graphs.items():
            emit('workflows/'+key+'.noodle-graph.json',(json.dumps(graph,indent=2,ensure_ascii=False)+'\n').encode())
        notes=extra_briefs(parse(source/'art-notes.json')) if regular(source/'art-notes.json') else {}
        record(stage/'manifest.json',dict(version=1,title=title,edition=edition['round'],extra_briefs=notes,kits=pack_kits(plan),
            renderer='nanoodle '+version('nanoodle'),officers=actors,landscape=vista,files=dict(sorted(items.items()))))
        items['manifest.json']=digest((stage/'manifest.json').read_bytes())
        write(stage/'SHA256SUMS',''.join(items[k]+'  '+k+'\n' for k in sorted(items)).encode())
        check_pack(identifier,staged=stage)
        require(meta.read_bytes()==before and not target.exists() and not target.is_symlink(),
                'Campaign or library changed during export. No pack replaced.')
        stage.rename(target)
    finally:
        if stage.exists():shutil.rmtree(stage)
    print('Saved',len(items)-1,'verified media and workflow files to',target,'· offline')


CLIPS={'march':'walk','sprint':'run','rest':'idle'}
if mode=='pack':
    save_pack()
    sys.exit()
if mode=='library':
    name=os.environ.get('ART_LIBRARY') or 'tidetithe'
    catalog=check_pack(name)
    print('Verified assets/'+name,'·',len(catalog['files']),'files ·',len(catalog['officers']),'officers · offline')
    sys.exit()
if mode=='verify':
    try:verify_art()
    except (ValueError,KeyError,TypeError,AttributeError,RuntimeError,OSError) as exc:
        sys.exit('Unable to validate local art ('+type(exc).__name__+
                 '). Check workflows, saved receipts and mesh files. No replacement ordered.')
    sys.exit()


env=dotenv_values('.env',interpolate=False)
def value(k,default=''):
    return (os.environ.get(k) or env.get(k) or default).strip()
nano=value('NANOGPT_API_KEY')
art=value('ART_MODE','auto')
library=value('ART_LIBRARY')
mesh=value('ART_MESH','auto')
concept=value('NANOODLE')=='1'
require(art in ('auto','local','nanoodle'),'ART_MODE must be auto, nanoodle or local.')
require(mesh in ('auto','off','paid'),'ART_MESH must be auto, paid or off.')
require(nano or not (art=='nanoodle' or mesh=='paid' or concept),
        'Paid Nanoodle art needs NANOGPT_API_KEY. Current campaign preserved.')
require(mesh!='paid' or art!='local','ART_MESH=paid needs ART_MODE=nanoodle or auto.')
require(value('ART_CAST_LIMIT','5').isdigit() and 0<=int(value('ART_CAST_LIMIT','5'))<=24,
        'ART_CAST_LIMIT must be 0 to 24.')
limit=int(value('ART_CAST_LIMIT','5'))
if library:
    require(not concept and mesh!='paid' and art!='nanoodle',
            'ART_LIBRARY is offline. Disable the paid concept, required mesh and paid-only art mode.')
    catalog=check_pack(library)
paint=bool(nano) and art!='local' and not library
def supporting_slot(edition,media,planned):
    # All four founding faces are created in edition one. Do not wait for
    # an edition number to match an unfilled slot. Only a real plan and an
    # explicit cast allowance above four can commission a supporting actor.
    if not (paint and limit>4 and planned and int(edition)>1 and
            all(regular(media/f'face{i}.png') for i in range(1,5))):return None
    return next((i for i in range(5,limit+1) if not (media/f'face{i}.png').exists()),None)
if mode=='preflight':
    edition=os.environ.get('ISEKAI_EDITION','1')
    require(re.fullmatch('[1-9][0-9]{0,8}',edition),'Invalid edition for art preview.')
    jobs=[]
    if library and edition=='1':
        print('Local library selected. Use these original officer designs and cast them in new roles. No art orders.')
        for index,item in catalog['officers'].items():print('Officer',index,'·',item['portrait'][:500])
        print('Vista ·',catalog['landscape'][:500])
        for k,values in pack_kits(catalog.get('kits',{})).items():
            print('Illustrated kit. Reuse this exact list in',k,json.dumps(values))
        for filename,detail in catalog.get('extra_briefs',{}).items():print(filename,'·',detail[:500])
    planned=os.environ.get('ISEKAI_PLAN','1')=='1'
    has_blueprint=regular(Path('.isekai/blueprint.json'))
    if not planned:paint=concept=False
    observed=os.environ.get('ISEKAI_ACTIVE_RIVALS')
    slots=[]
    if observed is not None:
        require(re.fullmatch(r'(?:[5-9](?:,[5-9]){0,4})?',observed) and edition!='1','Bad field roster.')
        ids=sorted({int(i) for i in observed.split(',') if i})
        media=Path('game/art')
        if paint and has_blueprint and all(regular(media/f'face{i}.png') for i in range(1,5)):
            slots=[i for i in ids if i<=limit and not (media/f'face{i}.png').exists()][:3]
        print('Observed rival art slots · '+','.join(map(str,slots)))
    slot=None if observed is not None else supporting_slot(edition,Path('game/art'),has_blueprint and planned)
    if slot:
        print(f'New supporting portrait · face{slot}.png. Choose an established rival who lacks matching artwork.')
    supplied=edition!='1' and regular(Path('game/art')/('face'+edition+'.png'))
    if slots or slot or (paint and int(edition)<=limit and not supplied and (edition=='1' or not has_blueprint or int(edition)<=4)):
        count=min(5,limit) if edition=='1' and os.environ.get('ISEKAI_PLAN','1')=='1' else (len(slots) or 1)
        jobs+=['principal × '+str(count)+' (plus at most one daylight retake per flagged face)','duel × '+str(count),'encore × '+str(count+(3 if edition=='1' else 0))]
        if edition=='1':jobs+=['company × 3','landmarks','terrain','relics × 2']
        if edition=='1' or not has_blueprint:jobs.append('planes')
        if edition=='1':jobs.append('panorama')
        if mesh!='off':jobs+=['miniature × '+str(count),'rig × '+str(count)]
    if planned and (edition=='1' or has_blueprint):
        inventory={f.name for f in Path('game/art').glob('*.png')} if edition!='1' else set()
        if library and edition=='1':inventory={Path(f).name for f in catalog['files'] if f.startswith('art/')}
        print('Available later battle locations and mounts · '+(', '.join(sorted(
            f for f in inventory if re.fullmatch(r'(?:realm[23]|mount[1-5])\.png',f))) or 'none'))
        if paint and limit:
            extra=sum('realm'+str(i)+'.png' not in inventory for i in (2,3))
            if extra:jobs.append('additional panorama × '+str(extra))
            if not all('mount'+str(i)+'.png' in inventory for i in range(1,min(limit,5)+1)):
                jobs.append('optional mounted role × 1 (cavalry + gallop)')
    if concept:jobs.append('concept')
    print('Nanoodle · persistent workflows ready · planned paid graphs · '+(', '.join(jobs) or 'none'))
    sys.exit()
require(mode=='stage','Bad studio action.')
root=Path.cwd()
work=Path(sys.argv[2])
require(work.parent==root/'.isekai/rounds' and work.resolve()==work and
        re.fullmatch(r'[0-9]{8}T[0-9]{6}Z-[A-Za-z0-9_]{8}',work.name)
        and (work/'action').read_text().strip() in ('--init','run'),'Art requires the current private gameplay stage.')
site=work/'site'
require(site.resolve()==site and site.is_dir() and not (site/'art').is_symlink(),'Unsafe game art folder')
n=int((work/'number').read_text())
out=site/'art'
out.mkdir(exist_ok=True)
plan=json.loads((work/'design.json').read_text()) if regular(work/'design.json') else {}
cache=directory(Path('.isekai/art-cache'))
journal=work/'art.json'
blueprint=parse(work/'blueprint.json') if regular(work/'blueprint.json') else {}
cast=prior_cast()
# Never invent an art brief in the shell. Unplanned gameplay reuses
# existing assets. Every new paid image needs a validated GPT-6.3 design.
if not plan:paint=concept=False
# The preflight list is a frozen order plan. Read the prior release for
# vacancy, since a resumed work folder may already contain a paid face.
selection=work/'new-rivals.json'
slots=[]
if selection.exists():
    slots=parse(selection)
    require(isinstance(slots,list) and len(slots)<=3 and all(type(i)==int and 5<=i<=9 for i in slots)
            and slots==sorted(set(slots)) and n>1,'Invalid art selection.')
    if slots:
        deployed=parse(work/'deployed.json')
        active=set().union(*deployed.values())
        require(blueprint and plan and all(i in active and safe_text(plan.get('rival'+str(i))) and
            75<=len(plan['rival'+str(i)])<=480 and not (Path('game/art')/f'face{i}.png').exists() for i in slots),
            'Changing the field roster or the commissioned cast is unsafe during a pending order.')
        if paint:require(max(slots)<=limit,'Resume with the same ART_CAST_LIMIT or ART_MODE=local.')
support=None if selection.exists() else supporting_slot(n,out,bool(blueprint and plan.get('portrait')))
if library or slots and paint or support or cast and mesh!='off' or paint and n<=limit or concept:write(work/'art-started',b'1')
# Local-only refresh when a saved projection changes. A previously released
# likeness must match both the public sprite and the original rig receipt.
# Never follow a model-provided path or buy a replacement for a missing GLB.
if mesh!='off':
    for key,info in list(cast.items()):
        require(re.fullmatch(r'[1-9][0-9]?',key) and re.fullmatch('[0-9a-f]{64}',info['rig']),
                'Invalid previous actor record')
        raw=rig_for(key,info)
        if not raw:continue
        fresh=project(int(key),raw,info['rig'],info.get('portrait',''),info)
        cast[key]=dict(info,**fresh)
face='face'+str(n)
def save_actor(i,detail):
    face='face'+str(i)
    hero=product(face+'.png','principal',detail)
    if i==1:
        stage=product('realm.png','panorama',blueprint.get('vista') or plan['landscape'])
        if stage:
            drawing('landmarks','',stage,'landmarks.png')
            ground=paid('terrain',source=stage)
            if ground:send('terrain.png',ground[0])
    if not hero:return
    drawing('duel',detail,hero,'duel'+str(i)+'.png')
    if i==1:
        for k,description in enumerate((
          'Anonymous armored infantry, silver closed helmet, navy tabard, short sword and round red shield.',
          'Anonymous lightly armored archer, deep ochre hood, one curved wooden longbow and an actual nocked arrow. Side-on archery stance, bowstring drawn in cell three, outstretched bow arm at release in cell four.',
          'A faceless elite in a burgundy cloak and winged closed helm carrying a long silver spear. A lightning-fast spear thrust. No horse.'),1):
            drawing('company',description,hero,'company'+str(k)+'.png')
    # One layered cut-in for the lead. Keep the rest of the party light
    # enough to load on a phone. Every member gets an original likeness.
    if i==1 or not blueprint:
        for j,layer in enumerate(paid('planes',source=hero)):send(f'{face}-{j}.png',layer)
    if mesh!='off':
        miniature=paid('miniature',source=hero)
        if miniature:preview('miniature',miniature[0])
        actor=paid('rig',source=miniature[0]) if miniature else []
        if actor:
            tag=records[-1]['cache']
            if info:=project(i,actor[0],tag,detail):cast[str(i)]=info

if n==1 and library:
    pack,read=album(library)
    for i,person in pack['officers'].items():
        for suffix in ('','-0','-1','-2','-3'):
            name='face'+i+suffix+'.png'
            if suffix and 'art/'+name not in pack['files']:continue
            raw=read('art/'+name)
            send(name,raw)
            if i=='1' and not suffix:preview('portrait',raw)
        if mesh!='off':
            rig=read(f'source/rig{i}.glb')
            entry=project(int(i),rig,digest(rig),person['portrait'])
            require(entry,'The selected library could not be projected. No replacement was ordered.')
            cast[i]=dict(entry,library=library)
    for name in pack['files']:
        if re.fullmatch(r'art/(?:duel\d+|company\d+|landmarks|terrain|realm[23]|mount[1-5])\.png',name):send(name[4:],read(name))
    for i in (1,2):
        label=f'relics{i}.png'
        keys=['kit'+str(i*2-1),'kit'+str(i*2)]
        if ('art/'+label in pack['files'] and all(blueprint.get(k) and blueprint[k]==pack.get('kits',{}).get(k) for k in keys)):
            send(label,read('art/'+label))
    raw=read('art/realm.png')
    send('realm.png',raw);preview('vista',raw)
    print('Restored',len(pack['officers']),'officers and the vista from assets/'+library+' without ordering.')
elif slots and paint:
    for i in slots:save_actor(i,plan['rival'+str(i)])
elif support:
    save_actor(support,plan['portrait'])
    if regular(out/f'face{support}.png'):
        write(work/'support-slot',str(support).encode())
elif paint and n<=limit and (n<=4 or not blueprint) and (n==1 or not (out/(face+'.png')).exists()):
    if n==1 and blueprint:
        for i in range(1,min(limit,4)+1):save_actor(i,blueprint['hero'+str(i)])
        if limit>=5:save_actor(5,blueprint.get('rival') or plan['portrait'])
    else:save_actor(n,blueprint.get('hero'+str(n)) or plan['portrait'])

# A later plan may complete missing scenes in an existing campaign. The
# original order ledger and immutable image names avoid duplicate purchases.
notes={}
if library and n==1:
    notes=extra_briefs(catalog.get('extra_briefs',{}))
elif previous:=prior_run(work/'previous-run'):
    if regular(previous/'art-notes.json'):notes=extra_briefs(parse(previous/'art-notes.json'))
if regular(work/'art-notes.json'):notes=extra_briefs(parse(work/'art-notes.json'))
if paint and limit and blueprint and regular(out/'realm.png'):
    for mission in (2,3):
        name='realm'+str(mission)+'.png'
        detail=plan.get('horizon'+str(mission))
        if not detail or regular(out/name):continue
        require(safe_text(detail),'Unsafe battle horizon.')
        image=paid('panorama',detail)
        if image:
            send(name,image[0])
            notes[name]=detail
            record(work/'art-notes.json',notes)
    rider=re.fullmatch(r'([1-5]) (.{20,})',plan.get('cavalry',''))
    if rider and int(rider[1])<=limit:
        name='mount'+rider[1]+'.png'
        facefile=out/('face'+rider[1]+'.png')
        if regular(facefile) and not regular(out/name):
            drawing('cavalry',rider[2],facefile.read_bytes(),name)
            if regular(out/name):
                notes[name]=rider[2]
                record(work/'art-notes.json',notes)
if n==1 and paint and limit and not library and len(pack_kits(blueprint))==4:
    for i in (1,2):
        facefile=out/f'face{i*2-1}.png'
        if not regular(facefile):facefile=out/'face1.png'
        if not regular(facefile):continue
        top,bot=[', '.join(blueprint['kit'+str(k)]) for k in (i*2-1,i*2)]
        drawing('relics',f'Top row left to right. {top}. Bottom row left to right. {bot}.',
                facefile.read_bytes(),f'relics{i}.png')
if notes:record(work/'art-notes.json',extra_briefs(notes))
if cast:record(work/'cast.json',cast)
if concept:
    data=paid('concept',plan['landscape'])
    write(work/'concept.png',data[0])
# Keep models, private metadata, keys and graphs out of the published tree.
# Supply only local filenames and art direction to Patchling.
inventory=sorted(p.name for p in out.glob('*.png') if re.fullmatch(r'(?:face\d+(?:-[0-3])?|(?:march|sprint|rest|duel|company)\d+|realm[23]?|mount[1-5]|relics[12]|landmarks|terrain)\.png',p.name))
if inventory:
    with (work/'brief.md').open('a') as f:
        print('\nCommissioned art already in art/ · binary, read only. Use these exact relative paths.',file=f)
        print(', '.join('art/'+p for p in inventory),file=f)
        if blueprint:
            print('Treat face1 through face4, when supplied, as the founding party in blueprint order. '
                  'These are playable allied heroes. Carry matching hair, hues and equipment into their map and combat poses. '
                  'Only the file list above confirms supplied media. Draw original local sprites for missing slots. '
                  'Use the most readable orientation in portraits. Each face has its own base colors.',file=f)
        painted=[i for i in range(5,10) if f'face{i}.png' in inventory and f'duel{i}.png' in inventory]
        if painted:
            print('Rival officer IDs with supplied art',*painted,file=f)
            print('Bind each portrait to its actual deployed officer ID N. Use faceN ID N for the initiative '
                  'queue and captions. Show each duelN sheet with pic(400+N,...) when this rival fights. '
                  'Apply the same planted feet, scale, attack, travel, contact, fall and recovery discipline as '
                  'the leads. Check sheet facing first. Keep the real weapon aligned with its hand and effect. '
                  'Use matching restN, marchN and sprintN clips on the map where available. Preserve existing '
                  'officer names, equipment and save IDs. Retire blocky substitutes for supplied cast members.',file=f)
            for i in slots:
                if i in painted:print('Commissioned this round for ID',i,plan['rival'+str(i)],file=f)
        if slots and painted:
            print('Prioritize integrating the supplied opposition into both map and battle.',file=f)
        elif support and f'face{support}.png' in inventory:
            print(f'The plan names the new supporting character in art/face{support}.png. Match that likeness. '
                  'Use it for the rival on the overhead map and battlefield. Use the corresponding '
                  'motion clips listed below. Keep the four founders and their identities unchanged. '
                  'Use consistent outline, shading, ground scale and cadence across both sides.',file=f)
        elif not blueprint and face+'.png' in inventory:
            print(f'This edition’s portrait is art/{face}.png. Follow the portrait description in the plan. '
                  'Use it in play for this person. Preserve earlier portraits for their owners. '
                  'If a portrait is supplied as a reference, use it to match the colors and silhouette of the corresponding field sprite.',file=f)
        elif n>1 and not (blueprint and n<=4 and not regular(Path('game/art')/(face+'.png'))):
            print('No new commissioned officer this edition. Reuse the listed art for its existing owners. '
                  'Animate incoming characters using the Odin drawing interface.',file=f)
        if cast:
            print('Motion library from this campaign, with actual clip lengths in seconds.',file=f)
            for key,person in cast.items():
                moves={f'art/{stem}{key}.png':meta['duration'] for stem,meta in person['sheets'].items()}
                print('Officer '+key,person['portrait'][:360],json.dumps(moves),file=f)
            print('Use the first march on the MAP ONLY. Use new officers in actual play. '
                  'Rest for a planted idle, march on travel and sprint for a charge, retreat or intercept. '
                  'All three share a 12 × 6 atlas. First row faces east, then clockwise. '
                  'Size these sprites as real officers, integrate them into the ground and existing animation. '
                  'Change pace with intent. Keep reduced motion and read the actual clip lengths.',file=f)
        print("""Follow the portrait, march and landscape directions in the common brief. Face5 and duel5 are the rival. Keep unmistakable silhouettes. When duelN and companyN exist they are the HIGH DEFINITION full-body FIGHTERS for the actual battle. Use genuine hand-drawn poses from the list below, facing right. No pixel replacements. Companies 1,2,3 respectively carry sword and shield, bow, spear. Keep weapons anatomically attached, read the art. Landmarks and terrain are for the overhead map. Field sprites MUST not substitute for battle key animation.
Each optional faceN-0 through faceN-3 set is a complete four-plane painting of faceN in back-to-front order.
Only use a layered set when present. Do not edit or create any PNG, mesh or graph in your diff.""",file=f)
        for fn,note in notes.items():
            if fn in inventory:
                print(fn,'· id',600+int(fn[5]) if fn.startswith('realm') else 450+int(fn[5]),
                      '· USE in the correct mission and role. Match the supplied art.',note,file=f)
        for name in inventory:
            if re.fullmatch(r'(duel|company|mount)\d+\.png',name):
                with Image.open(out/name) as artfile:
                    print(name,'·',artfile.height//448*3,'key drawings in row-major order.',file=f)
    record(work/'art-files.json',{'art/'+p:digest((out/p).read_bytes()) for p in inventory})
record(work/'nanoodle.json',dict(version=version('nanoodle'),runs=dict(executed),
    reused_sheets=cached_clips,reused_orders=[r['job'] for r in records if r.get('state')=='cached'],
    resumed_orders=[r['job'] for r in records if r.get('resumed')]))
print('Nanoodle',version('nanoodle'),'· art ·',sum(executed.values()),'Workflow.run calls ·',
      len(cached_clips),'motion sheets reused')
write(work/'art-complete',b'1')
PY
}


# Install only into this studio. The compiler sees sources through a private
# read-only mount, a local linker, a temporary directory and an output folder.
odin_setup() {
    [[ $(uname -sm) == 'Linux x86_64' ]] || { echo "The pinned studio currently needs x86-64 Linux." >&2; return 1; }
    local odin_dir="$PWD/.isekai/toolchain" archive=odin-linux-amd64-dev-2026-12.tar.gz
    local odin_sum=ba6a84b22abf05827792352b859a573ddca5c25c7fd1743ca9194609b11fec01
    local lld_sum=eb4f4208329364938c91d958fcdc3226db032c88ae3529adce13c4f3983c0603
    local tmp tool linker=''
    mkdir -p "$odin_dir"
    if [[ ! -x $odin_dir/odin/odin || ! -f $odin_dir/pinned || $(<"$odin_dir/pinned") != "$odin_sum" ]]; then
        tmp=$(mktemp -d "$odin_dir/install.XXXXXXXX")
        echo 'Fetching the pinned Odin release from odin-lang/Odin'
        curl -fsSL --proto '=https' --retry 3 --max-time 240 \
            "https://github.com/odin-lang/Odin/releases/download/dev-2026-12/$archive" -o "$tmp/odin.tgz"
        printf '%s  %s\n' "$odin_sum" "$tmp/odin.tgz" | sha256sum -c -
        mkdir "$tmp/odin"
        tar -xzf "$tmp/odin.tgz" -C "$tmp/odin" --strip-components=1
        "$tmp/odin/odin" version
        if [[ -e $odin_dir/odin ]]; then mv -T "$odin_dir/odin" "$tmp/prior"; fi
        mv -T "$tmp/odin" "$odin_dir/odin"
        printf '%s\n' "$odin_sum" > "$odin_dir/pinned"
        rm -f -- "$tmp/odin.tgz"
        rmdir "$tmp" 2>/dev/null || true
    fi
    # Keep a copy of the multicall ELF under the wasm-ld name. No system
    # package changes. The pinned fallback uses the host LLVM 21 library.
    if [[ ! -x $odin_dir/wasm-ld ]] || ! "$odin_dir/wasm-ld" --version >/dev/null 2>&1; then
        for tool in wasm-ld wasm-ld-23 wasm-ld-22 wasm-ld-21 wasm-ld-20 wasm-ld-19 wasm-ld-18; do
            if command -v "$tool" >/dev/null; then linker=$(command -v "$tool"); break;fi
        done
        if [[ ! $linker ]]; then
            tmp=$(mktemp -d "$odin_dir/link.XXXXXXXX")
            curl -fsSL --proto '=https' --retry 3 --max-time 90 \
                'https://archive.ubuntu.com/ubuntu/pool/universe/l/llvm-toolchain-21/lld-21_21.1.8-6ubuntu1_amd64.deb' -o "$tmp/lld.deb"
            printf '%s  %s\n' "$lld_sum" "$tmp/lld.deb" | sha256sum -c -
            dpkg-deb -x "$tmp/lld.deb" "$tmp/extract"
            linker="$tmp/extract/usr/bin/wasm-ld-21"
        fi
        install -m700 "$linker" "$odin_dir/wasm-ld"
    fi
    "$odin_dir/odin/odin" version
    "$odin_dir/wasm-ld" --version || { echo 'Install a compatible wasm-ld from LLVM, then repeat setup.' >&2; return 1; }
    bwrap --unshare-all --die-with-parent --ro-bind /usr /usr --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
      --ro-bind "$odin_dir" /toolchain /toolchain/wasm-ld --version >/dev/null
}


interface_direction() {
    cat <<'FLOW'
Direction for this and future editions
These forty ParticleGAN generators are the heart of play. Use all of them.
Four shared tactical policies work with four learned gates, eight individual
march policies, eight fighting officers and eight independent escort policies.
Terrain, flight and directing have their own generators. Four trained health
outlooks and one objective outlook advise the god using an isolated preview.
All autonomous intent and tactics MUST rely on the trained policies. Even an
escort must choose a real target, line, guard or action according to what its
own leader risks. Different escort policies should actively change the fate of
their leaders. Use the whole score range for plausible choices. Physical reach,
adjacency, actual contact and scarce resources constrain actions. No hidden bot,
coin-flip fallback, canned protagonist win, scripted enemy turn or rubber banding.
A watchable outcome needs clear causes. The same enemies should adapt visibly if
a fallen flank, equipped ward or lifesaving interception changes the geometry.
Design four recurring enemy tactical roles with unique decisions. Spread them
across the three missions. Make every role fight, march and field its own troops.
The lab isolates each generator on matched seeds. In model_effects, changed gives
route, party and victory changes, then player wins gained and lost when known.
Each turning_points example switches one network off and flips the mission result.
Clash counts are [all active, one off]. Read who actually fell, who withdrew and
how the objective differed from the melee verdict. Can players see why a route,
skill or weapon mattered while they still have a chance to intervene? Use the
cases for presentation. Never target a particular seed. If quiet, find the constraint
drowning out that role. Give it a meaningful tradeoff. Never add cosmetic noise
to move a metric. A changed score alone does not demonstrate a changed action.

Earn attention immediately. Start two live threats at different distances from
the heroes, a visibly endangered favorite and a chance to turn the tables.
A small purchase, changed road or promotion can set off a team play with the
same exalted signature but a different target, interruption or rescue. Give
each commander an extraordinary technique from the start. A climactic first
exchange must be possible on issued gear. A new class changes choreography,
position, followers and risk, not merely damage. No grind to see the magic.
Replace repetition with reversals. Give every chapter a new spatial problem,
weather and stakes. Carry battlefield scars, changed standards, broken cover,
survivors or a claimed crossing back to their exact positions. After a defeat
offer a fresh tactic without a farming detour. Avoid long stretches of travel
or identical recaps. Vary the intensity. Silence can sell the hardest blow.
Do not tint any face violet, magenta or blue. Warm human complexions with varied
natural undertones, light in both eyes, distinct profiles and readable expression.
Use bright frontal daylight for portraits. Reserve strong color accents for cloth,
banners, gold and magic. Keep dark skin luminous. Never put a dark mask on a face.
Where provided, company-study.png is an original mock-up of the chosen menu.
Use its window hierarchy, cursor, breathing room and portrait emphasis. All
characters, numbers and labels in that one mock are placeholders. Actual state,
identities, item and class names always come from the current campaign.
If supplied, laststandN, fallN, farewellN, absenceN and memorialN follow one officer
in the same actual battle and the next deployment. The N is their party slot.
Look at the weapon and ally positions before the loss. Was the cause and physical
consequence readable? Does the missing role change the plan? Is its cost clear?
A missing image proves nothing. Use actual observations and the current source.


* Make a strategy RPG that is exciting to watch with the sound off. Remove the story,
  dialogue, speeches, greetings, fabricated quotes, lore, chatter and generic fantasy
  flavor. Give the commanders personality through how they move, protect each other,
  celebrate and fall. A distinctive face, weapon, color, sound and way of taking a risk
  make each one unforgettable. Show the human stakes of a loss without writing a scene.
  Conscripts are nameless. A successful initiative needs a visible payoff on the field.
* The opening presents a real battle plan. One named objective, deadline and loss
  condition. Show a scrollable field with separate commanders, followers, defenders
  and distinct paths to the objective. Let me preview two free deployments, switch
  formation, open the Shop beside Party, equip several officers, or deploy now.
  Write clear labels, prices, consequences and names. Remove questions, stances,
  oaths, moral prompts and disguised text adventures. Let an empty slot be fine.
* Tactical granularity. The four heroes and their companies all occupy different
  playable hexes on the first map, opposite at least two independent enemy officers.
  Each is a player on the board with a stable identity, visible portrait or field
  sprite, own occupancy, route, objective, movement budget, class, reach, troop count,
  injuries and initiative. Use map policy per actor to choose legal positions, targets,
  flank, intercept, protect, claim, reinforce or disengage. Use path costs and actual
  axial or odd-row adjacency. Never simulate one army pawn with cosmetic escorts.
  Make the center and two flanks compete for support and ground. A lone survivor
  stays a lone survivor. No ghosts. Scouts and rear guards keep acting during a turn.
  No manual moves or direct commander orders, no extra click to end a turn.
* Many actors, one readable field. Let independent companies advance on overlapping
  windows, reserve cells and resolve collisions fairly. Keep the front compact at
  first. Show at least two allied and two hostile commanders at once at phone scale.
  Give movement sufficient time to read. Follow the contested area, hold the view
  while several forces move and light the active route and destination. Never whip
  between turns. Distinguish the vanguard, waiting and arriving units and name the
  next actor. A contact only brings in actual local fighters, ranged support and
  timely reinforcements. Distance matters. Far units hold their hex and their HP.
  Resume on the same cells, with each casualty, retreat and vacancy accounted for.
* Menu design decision. We considered a war table (spatial overview) and a hero
  journal (one long page per person). Use the Company roster instead. Keep the
  tactical preview only at deployment. On narrow portrait screens the preview
  frames a centered horizontal strip (about 1.85:1). At initial deployment keep
  both armies, the contested hex and route differences visible there. Keep Scout
  map useful for the full field. Keep all four portraits at Party and Shop
  with one visibly selected owner. One item per row, name and exact consequence.
  A selected hero's current weapon, class, skill and remaining company make their
  needs obvious. Use the Inventory tab to review everything already owned and swap
  gear for free. Put prices next to what they buy, make equipped distinct from owned,
  tell the price shortfall. The device previews promotion, revival and new spending
  before confirming. No modal nested in another game modal. Let the player change
  tabs, back out or return without losing their place. Use short everyday words.
  Let the joy of promotions come from a change the player can name. Keep a recognizable
  core hero. Contrast the next two skills, their reach, unit or trigger, real sacrifice
  and the branch each unlocks. Use actual job data, not ranks with decorative names.
  Celebrate a purchase with an audible and visible response if sound is on. Use the
  same move name, emblem and motion at its first opportunity. Preserve a manual way
  back to a declined offer. Never force a purchase or an irreversible choice on focus.
* Gear creates decisions through play. Every commander starts visibly armed and has a
  personal equipment slot. Stock three distinct named items for each. The 12 items
  have different effects with literal numbers, a trigger and an opportunity cost.
  Accessories can alter reach, shield breaks, troop survival, paths and class combos.
  Avoid cosmetic-only gear, universal stat upgrades and interchangeable flavor.
  Give each item a usable effect before promotion. A specialized class may add
  a stronger interaction. State who benefits and show any condition on the card.
  Avoid a first purchase that quietly does nothing until an unearned class.
  Feature a useful early choice for every officer. Highlight a changed attack, sound,
  ward, movement, rescue or outcome when the item actually fires. Show the equipped
  item on the owner in Party, shop, combat and after promotion. Make ownership and
  swaps free to revisit. No shopping prompts during combat. All prices come from
  shop_price, recalibrated by ParticleGAN on same-party purchases versus saving.
* Combat direction from the player's reference. Invent original animation and attacks.
  Read the rhythm of the supplied ten-second sample. Around 4s a hot arrow describes
  an uninterrupted arc, the victim folds on contact. Around 6–7.5s a compact core
  emerges from gathering fire, rushes, flares AT the body, breaks into sinking
  embers and exposes the changed stance. At 8s a tight, hard crescent reads as metal.
  Use those material and timing contrasts for original attacks. Skip the sample's
  long initial wait. Stage an answering action during the first recovery.
  Focus attention by contrast. A stable composition with atmospheric depth, breathing
  ranks and gusts of cloth establishes who can strike whom. Hold a legible silhouette
  briefly. Compress into the windup, accelerate through release, then let a physical
  consequence and a short tail carry the eye into the next action. A faster rhythm
  than the reference. Start meaningful motion immediately. Overlap anticipation and
  recovery. No multi-second static draw, turn placard or inert stretch between hits.
  Let a wave breathe for about 2.2–3.2s, a little longer for a first warning or loss.
  Aim for 10–16s for a normal opening engagement. Fast does not mean teleporting.
* Each material needs a complete force path. String tension and an archer's planted
  release lead the eye into a single arcing projectile with an incandescent tip and
  thinning tail, then a sharp directional chip of light and a flinch. A spell winds
  around the caster's body and hand, lights nearby armor, condenses into a fast core
  trailing different-sized fragments, blossoms ON the target with a brief hot center,
  then ashes and afterlight reveal the damage and changed pose. A cut covers ground
  in a continuous lunge with an arc following the actual weapon, a shield catches
  the force, both bodies recoil, boots skid and armor settles. Invent other equally
  distinct motion families. Never treat a line, uniform glowing dots or a pasted
  star as the attack. Give depth with occlusion, hot-to-cool gradients, varying
  tapered contours and light on the ground. Keep faces and aim readable throughout.
* Play several real actions together. Vary windup, release and recovery across lanes,
  and aim them to converge through swept physical contact. Never gate on a timer. Leave negative
  space around the lead. The learned director settles before release and protects
  both ends of the path. Use contrast in speed, scale, sound and local light for
  weight. Distinguish string snap and air, swells and a low fiery bloom, cutting air,
  a hard metal ring and its dying resonance. Duck music around the biggest hit.
  No wall of simultaneous tones. Mute still reads. Labels and health move on real
  contact only. Never leave a previous attacker's caption up during someone else's move.
* Before implementing the battle, design the 3 seconds someone would want to replay.
  Plan one original grand spectacle in the opening fight and something distinct for
  each commander. Earn it with contrast. Let the field breathe before the ranks unleash
  a synchronized volley, silhouette the decisive officer against a falling shadow,
  follow the weapon to its victim, hold the brilliant instant where the defense gives
  way. Show a real number change, broken rank, or commander saved. Then bring back air
  and distance. Big attacks have different compositions, rhythms and consequences.
  No generic burst pasted on every hit. Restrained local color shifts, darkness,
  directional light, an arc through mist or a cutting shadow are stronger than noise.
* A battle is a sequence of simultaneous exchanges. One lead action gives each wave a
  clear point of attention. Both armies make commitments before impact. Followers fire
  arrows, attack, block or weave magic at the SAME TIME as their officers. Many visible
  bodies act together in overlapping lanes at multiple depths. Resolve actual effects
  for several living attackers on one tick, using the pre-hit state for both sides.
  Attacking, support and defense have costs and geometry. Shots in flight keep traveling
  through a last stand. Telegraph threats together, vary launches slightly, converge
  on the beat. Keep diagonal opposing lines easy to follow. The focus may shift for
  the next wave. Never fake a volley with inert ambient sparks or repeat one attack
  with a new caption. Every line of fire joins a visible source to a real outcome.
* A still fighter's name must stay still. On a narrow or short stage choose
  the lanes for the full clash at setup. Keep the vertical order of nearby
  officers and their nameplates consistent. Cross neither lines nor captions.
  Reserve room for the longest troop count, incoming effects and recoil. Let
  the strike move through the scene without shuffling identifiers around it.
  If a label must move, track its owner continuously with a short pointer.
  Test this in motion with sound off, including a 320 px wide phone in portrait
  and a short phone in landscape. Preserve faces, health and troop counts.
* Treat each window as a single composition. The adapter already shows a
  section label, Gold, four portraits in Party and Shop,
  and the selected officer's class, HP, troops, current accessory and XP in Party.
  Never repeat those in a heading or copy. Earned title is just name and level.
  Omit the face on redundant actions for the same person. Use the spare space
  for one tangible improvement and one cost. Compare paths in plain language.
  No engine ticks or internal labels in the UI. Give time as a moment in the
  attack or a familiar unit. Avoid a string of numbers with no named subjects.
  Use a ward cue for prevented harm, never a +0 heal.
* Give each number a clear scope. In a crowded clash the featured arrow may be
  blocked while a different hit kills members of the same squad. A tank may take
  a hit and be healed at once. Show the local result at contact and the net change
  for that unit or formation. Let a watcher reconcile both on mute. Where outcomes
  differ, use a short attributed cause and a single legible before-to-after total.
  Distinguish HP on one body from survivors in a group. Avoid blanket claims that
  nobody was hurt. Preserve simultaneous attacks, honest blocks, heals and losses.
* Real neural effects. The same ParticleGAN models travel with the game across builds.
  Flight generates physical trajectories, changing velocity, lift, bend, radius, tail
  and intensity. Evaluate with stable identities for individual arrows, the luminous
  core of spells, sweeping weapon strikes, defending or healing streams and debris.
  The kind of energy is visible from its shape, motion and target, even in grayscale.
  The arrow must leave a plausible nock on release, tip aligned with instantaneous
  velocity, shaft and fletching trailing behind. Never let it hang after impact.
  Don't add a second weapon to a painted weapon or an arrow to an already nocked one.
* Real neural direction. An independent director trained from simulated compositions
  and actual play controls the lens. Give it meaningful steady framing anchors and a
  full smooth take per wave. Start wide enough to count both ranks, build tension,
  travel with a decisive moment, linger on its cost and release. Give the quiet loss
  and the big save different takes. Never whip, lose the threatened subject, shake,
  reverse the action axis or cut from an airborne attacker to their starting mark.
  Keep HUD stable. Reduced motion still conveys cause, timing and result.
* Use original lavish high-definition Japanese fantasy cel animation. Strong varying
  ink lines, clustered material highlights, warm edges, sunlit faces, luminous
  gouache environment with real scale. One visual language across art and UI. Think
  1990s theatrical fantasy photographed today. No upscaled pixel sprites, jagged half
  pixels, crude polygons, cheap shapes, blocky text, stick soldiers, debug lines, generic
  card tokens or flat terrain. Give bodies legible anatomy and layered silhouettes.
  Compose every scene with a foreground accent, a spacious middle and a deep background.
  Reserve the brightest edge and most saturated color for action. Preserve contrast.
* A sumptuous playable terrain painting. A distant scale still reads settlements,
  coast, hills, woodland, landmarks, forces, objective and paths. Brushlike irregular
  shorelines, shadows from actual landmarks, distinct roads and bridges, drifting
  cloud light, ground texture continuous under purposeful hex highlights. One likely
  conflict at a glance. The layout choice changes where the lines meet and who can
  reach them. A gentle follow keeps the current tactical question in a safe area.
  March the full route with steps, weighted momentum and intentional stops. No chasing
  each unit or swapping the view to a distant action without a preceding cue.
* Test each cut in three silent frames. First freeze on the two paths that meet,
  their crests, the threatened tile and one plain reason for the clash. A visual
  bridge carries one recognizable element across the cut (a pennant, bridge arch,
  horizon color). As it clears, the exact same commanders face the same direction.
  No attack is spent under a dissolve. For the return, first settle the recoil and
  show who held, broke or withdrew. Restore the contested hex at the same focus,
  change the troop count or flag in place, then pass the turn. A battle report,
  a provincial victory and a change of chapter have distinct titles and timing.
  A decisive event must remain comprehensible when the user chooses reduced motion.
* Stage the transition as a shot in its own right. In approach, settle on the actual
  contact hex, both parties and one shared visual landmark. Let wind, lighting, terrain
  color, movement direction, music and the same crest carry us into a side view of
  that ground. The device dissolves into the new scene over a half-second. Hold stable
  matching compositions on both sides of it, then unleash the action. Let physical
  results play out BEFORE returning by the same route. Ease the map back from that
  hex with casualties, XP and control changed in place. One camera path, clear visual
  cause and easing on both sides. No blank curtain, jarring change of brightness,
  stacked fades, sliding dialog obscuring a hit or hard reset to an unrelated place.
* Every visible body has one identity, side and continuous physical placement. Animate
  poses against the same planted foot. Interpolate motion at display cadence. Approach,
  anticipation, travel, strike, recoil and recovery have real weight. Stagger followers
  by fraction of a beat. Give arrows, officers and falling cloth clear negative space.
  No paper cutout wobble, floating dolls, moving portraits as attacks or sudden swaps
  after a casualty. Keep officers appreciably larger and sharper than their followers.
* Now and Next show the actual map initiative, then the actual wave leads in battle.
  Hold through a wave, give the successor a visible handoff and explain interceptions.
  Show the round turning. One unmistakable intention around 0.8 to 1.2 seconds,
  trackable 0.45 to 0.9 second travel, a tight 2–4 tick hit stop, visible recoil and
  a result readable for 1.1 to 1.5 seconds. Several waves in a 10–16 second opening.
  Use the actual skill, target and price. State results AFTER impact. Never cycle
  captions between every secondary soldier. Controls remain still and readable.
* One treasury in Gold. Show every price, balance, conquest gain and spend. Show an
  earned promotion with a big class change, the new silhouette, an answered weakness,
  a signature in the next battle. Keep both forks, hires, miracles, costly revival
  and optional commander gear purchases with visible tradeoffs. Reward clever
  formations, counters and map choices. Never auto-buy or block the idle flow.
* Make despair visible. Telegraph danger while the player can still intervene. On a
  lethal blow show the actual body buckle, color drain locally, time hold and a
  familiar musical phrase break off. Give the fallen the whole frame's attention for
  2–3 seconds. Show their name and a painfully specific, factual loss, then an empty
  place, changed prospects and the subdued portrait at council. A soldier leaves a
  gap and a count change. Only a true named officer death gets this treatment.
  First make it clear who dealt the killing blow. Finish committed paths. Hold
  the fallen officer's face and unmistakable collapse, give a nearby companion a
  changed guard or lowered weapon. Let the air go still. No victory flourish over
  a farewell, no simultaneous obituaries and no other caption stealing its time.
  Do not resurrect their drawing in recovery or on the map. Keep the empty place
  visible in Party and Inventory. State exactly who fell and one concrete cost to
  the company (who loses protection, which unit is gone). A rout says withdrew.
  The next opportunity to revive shows the real price or shortfall. Never confuse
  one soldier going down with a hero dying. No dialogue or disposable lore.
* A won exchange, victory over a company, a promotion and taking a province need
  different punctuation. Give a true victory room to soar, a visible officer salute,
  a company response, orchestral release and a crest rising over the conquered place.
  Never salute a defeat. Phase 5 holds about four seconds before the next council, with
  Victory or Defeat, resolved location, responsible officer, why and exact Gold change.
  Leave this result distinct from the next objective and fresh deployment decision.
* Preserve legibility, responsive UI, uncluttered faces, performance at 1× and 4×,
  reduced motion, pause, zoom, mute, party access, intervention windows and save/load.
  Every pass owns its contribution to the complete experience. Protect prior gains.
FLOW
}
brief() {
    cat <<'BRIEF'
Create and deepen one ORIGINAL idle fantasy strategy RPG for the browser. Use Odin for
the actual game. Python trains the ParticleGAN models. The studio compiles the same
Odin code to WebAssembly for the browser, self-play and evaluation. All game design,
writing, strategy, physics, presentation, animation, abilities, input interpretation,
character art direction and sound belong in your Odin source. The uneditable web
adapter provides devices and responsive layout. Never add JS, HTML, binaries, scripts,
outside services, imports beyond core:math or separate libraries. Output one complete
unified diff for the requested pass. Check that every name resolves and files compose.

Keep the whole experience smooth. Budget for a 16.7 ms frame on desktop and phone
at 1× and 4×. The scrollable overworld counts just as much as a great battle.
Keep full-resolution details in view. Limit work outside the camera, reuse common
drawing and route computations, and protect fast layout, zoom and formation previews.
A separate performance pass will profile real play and tune both views. Preserve
its savings through later edits. Never trade away art, agency or legibility for speed.

Promise to the player
You are a god protecting four adult commanders and their companies through a series
of military objectives. The abrasive male lead and his companions reveal themselves in
what they risk on the field. The campaign is pure tactical play. Remove story, chat
and dialogue. The only on-screen writing is actionable, specific information, outcomes
and succinct names. A short useful phrase beats a page of clever fantasy jargon.
Give each officer a face, color, musical motif, signature motion and fighting style.
Take the spectacle and readability of 1990s Japanese strategy RPGs into lavish new
theatrical animation with modern high-definition illustrated assets, rich landscapes
and kinetic simultaneous action. Make every character, world, interface, technique
and score original. Never reproduce an existing cast, map, artwork, plot or exact scene.

Feel of the game
The time spent with the company between fights should be as enjoyable as seeing
them win. Use the chosen Company roster design. The studio supplies original
cobalt enamel windows, ivory double rules, gold diamond cursor, native touch
controls, portrait roster, fixed treasury, class and item comparisons. Keep the
warmth of a classic 16-bit console party menu with modern readable type. Invent
original layouts, names, icons and scenes. No imitation of any existing UI.
Make the menu a place to play. The device gives these windows an illustrated
class tree, a personal equipment case, a roster of real survivors and a practice
vision. Before spending Gold or deploying, a player can watch a possible clash
from a copy of the live board. When two choices leave the same allied HP, troops
and survival, the device checks up to four more clashes in this scenario with
no new orders. If their party conditions diverge it offers a replay following
the affected commander. Both option buttons show the SAME affected officer
and that officer's actual condition after the selected clash. A death comes
first, then a withdrawal, then the largest change in HP or troops. Preserve a
short, distinct route name after each officer's name. The label follows the
consequence. A purchase for one hero can be the reason someone else survived.
Make that help visible in the fight. Keep the scenario ending a surprise. The player can switch the 16 allied ParticleGAN
tactical networks off in this practice copy and immediately see the same choice
with neutral allied scores. The campaign always runs with the trained models active.
Make their intelligence visible through distinct tactics, spacing, protection and
punishment. Give a seemingly lost position a credible rescue through a change of
equipment. Demonstrate a concrete risk too. Never script different results for a
replay or inspect model internals. Their investment must alter how an officer plays
and how their followers respond. Make two players genuinely want different builds.
A player should recognize the purchase again in motion without re-reading a tooltip.
Every mechanic has to produce a visible decision, tell, payoff or consequence.
The party is four people with recognizable needs. Inventory is the player's
collection for this company, distinct from the Shop. Choosing who wears an item,
which skill to earn or whose life to save has to be understandable on a phone.

Only the actual play of a scenario is idle. The god makes every strategic choice.
Open on a deployment view of the actual front. Give the player a working squad
and visible starting gear. Present two free terrain previews and formation, Party,
Inventory, Shop and Deploy together. One objective with deadline and failure rule. No quiz,
binary conversation, forced commandment or choice of who to like. Show which
commander starts on each flank and what changes on selecting the other terrain.
Keep two free layouts, one set of clear tabs and one explicit deploy action.
The Shop is a real equipment decision available before anyone moves. Let the player
spend starting Gold on any commander or deploy with their issued gear and save it.
A second player who enjoys tactics can inspect the details in Scout or Party. A curious player
can scout individual threats, real movement costs and terrain. Preserve camera and
selection. A 40 by 28 scrollable odd-row hex world deserves weighted pathfinding,
contiguous steps with momentum and tactical terrain authored from trained spatial
fields. Vary geography, foe, objective, time pressure, explicit win AND loss conditions
over at least three linked scenarios. Occupy the whole province over time.

After commitment all troops, friends and enemies, decide and act autonomously through
map and combat using their learned networks, terrain, range, resources and morale.
No orders, reaction tests or Continue spam. Battles play themselves. Every strategic
choice is a genuine time-stopping dialog. Open at the right quiet moment for layout,
earned class forks and equipment selection. Show the hero's face, why now,
what changes, the actual price and a way to defer. Never buy, promote, equip an item
or start the next scenario for the player. Optional divine interventions use the
same modal language. During the first fight and in later eligible actions the
player can open Intervene, pause and spend 1 Gold for either spell. Do not limit this
to setup. A defeat leads to a fresh deployment on the next mission with consequences
and a way to recover. Keep all three objectives reachable even after setbacks. No bottom buttons, idle upgrade badges as the only offer, hidden
choices or modal interruption of physical action. Keep status, intention and result
legible with sound off. Provide one inviting decision, then let the player watch.

The campaign bible defines four allied heroes and seven jobs per hero in breadth-first
order. Use exact names. Distinctive skills, tactics, vulnerable matchups, retinue,
formation, trigger, range, equipment silhouette and VISIBLE consequence for each.
Real party XP. Level 2 and Gold permit a choice between two classes. Level 3 and
Gold permits a separate choice of two specialties under that branch. Let the player
actually choose the future they have earned. Explain both effects before commitment,
cost and what the unit becomes. After purchase, make the commander matter in a near
fight while respecting geography. No phantom celebrations. Players can bank Gold
and revisit offers. Earn Gold for conquest. Recruit class followers, retain
losses. Death matters and revival is expensive. Avoid unrecoverable loss loops even
with no surviving original heroes. Weapons, purchases, levels, rosters and classes persist between
chapters. Give a defeated party an honest route back. Never let a dead companion
fight or lead a plan. A replacement must be visibly distinct.
Test the fourth circuit as carefully as the first. Keep several independent
commanders in play over a dozen scenarios under thoughtful management. A real
death is exceptional and the loss should hurt. Distinguish a survivable defeat
from death clearly. A player down to one officer with little Gold needs an
understandable path back to a party through real tactical and economic choices.
Never invalidate an earned class, erase equipment, clear the save, auto-spend
or grant a free revival. All late campaigns use the same honest rules. Older campaigns stranded
survivors who delayed a promotion. A weaker company needs a route back through
a good deployment and one affordable purchase. Retain meaningful spikes and
strong rewards for mastery without runaway escalating enemy stats.

Earn affection through tactical dependence. Let a named hero save someone, then
unmistakably miss their presence when they fall. Stage a real loss with weight,
a dying pose, one factual status line and silence. A visible vacancy and costly
revival make it matter later. Conscripts show attrition in the ranks and count.
No names, portraits, speeches or individual death holds for soldiers. Separate
actual deaths, retreats and injuries honestly.

Easy to love, demanding to master. Each scenario must regularly be both won AND lost
in seeded self-play. Give promotions a noticeable, timely spike in power and a legible
weakness. Preserve a fighting chance when saving Gold, reward well-matched choices
and leave real risk even for veterans. Use enemy counters, terrain and recovery after
loss. Never script a result, rubber-band to a target or force a random failure.

Design for someone joining midway with sound off. They should see what a side wants,
who will act on whom and why, the risk, whether the player can intervene, and the
result. Connect cause and effect with physical action, matching illustration and a
plain sentence. Name actor, verb, target, damage, blocked loss or terrain consequence.
The sentence is about a visible act. Avoid scrolling transcripts, jittery numbers,
constantly rotating text, shouts with no meaning, unexplained bars or a fog of
indistinguishable particles. Color, shape, timing and words work together. Build a score with motifs,
anticipation, directional attacks, parry, reward and quiet. Respect mute and reduced
motion. Let idle play be compelling and let intelligent choices look and feel decisive.
Odin package contract · dev-2026-12 · freestanding_wasm32
All source files share package game and live at the same directory level. The host
owns system.odin. You may READ it. Never edit it, recreate its definitions or add
entrypoints, imports except import "core:math", directives, files to read, web calls
or generated code. The runtime supplies Snapshot, Hero_Info, battle policy functions,
balance, field, scratch text, HUD and drawing. See signatures. Only create/edit .odin.
Use short separated names such as world.odin, march.odin, roster.odin, clashes.odin,
techniques.odin, choices.odin, field_art.odin, battle_art.odin, hud.odin, score.odin.
No OS suffix (_js, _wasm, _linux, _test, etc). Use full file paths in headers relative
to this directory. Use --- /dev/null and +++ b/name.odin for a new file.

Game code (all of this is yours)
* Define Game :: struct {...} and g:Game. One save is exactly the bytes of g. Use fixed
  arrays, values, indices and IDs. Keep ALL mutable game data in g. No strings, pointers,
  slices, dynamic arrays, callbacks, maps or references in saved data. Use functions
  or immutable literal lookup tables for text. Game size under 128 KiB. Support raw
  resume at any frame without simulation steps, scripted transitions or reinitializing.
  Do not change the existing Game layout or nested record layouts on later editions.
  Reserve some scratch space for later mechanics. No hidden mutable state outside g.
* reset :: proc(seed,mission:int) initializes a fresh setup on one of at least 3 maps.
  mission is zero-based, chapter starts at 1. Seed positive. Fully zero g first.
  tick :: proc() advances exactly 1/30 s while the campaign is running. At setup or
  during any panel no simulation advancement. Screen motion can use the render clock
  for idle poses. Keep tick and results independent of display, device, audio and speed.
* command :: proc(code:int,x,y:f32)->bool applies only legal actions to g once and
  returns true iff accepted. Use exactly these int codes for all states and the lab.
  1 deploy from setup, 2 free cycle through 3 different formations at setup.
  3 and 4 select two distinct hex layouts on EACH scenario. These are idempotent,
  free previews. Selecting either returns true even if already selected. Change
  movement costs of at least 4 cells, real routes, risk and what is drawn immediately.
  Keep the same seed, party, equipment, formation, other choices and chapter while previewing.
  5 and 6 different one-Gold divine miracles both valid early in the first fight
  including at 24 ticks after entry. 7 open party, 8 open Shop, 9 close any panel
  including a preview and return to that instant. 10..13 select hero 0..3 in party.
  14/15 buy left/right earned fork for selected hero (first promotion, later mastery),
  16 hire that hero's class troop, 17 revive selected fallen hero at a serious price,
  18/19/38 buy or equip item 1/2/3 in the Shop. 39 clears the accessory. 20 restore map follow,
  21 drag map x,y pixel delta, 22 inspect cell x,y CSS pixels, 23 zoom signed x.
  26 opens deployment council (setup only). 27 opens intervention (when 5 or 6 legal).
  28 opens company Inventory. 40..51 toggle owned accessories in Inventory only.
  30..33 open an earned fork directly, select the corresponding hero index 0..3.
  In ALL commands use actual panel code as inspect().panel. Selection 10..13 in panel 7 or 8 stays
  in the same panel and selects that commander. Accept 1,2,3,4,7,8 from panel 26 as well as from 0 during setup.
  Accept 5,6 from 27 or directly from 0 for self-play with identical legality. Accept
  14/15 from 7 or matching 30..33 when legal. Reject unaffordable and premature buys.
  After 1,5,6,14,15 close to panel 0. 9 from any dialog returns to panel 0.
  Do not require visiting a different menu first. No start timer or expenses on open.
* Menu navigation. At setup (phase 0) switch freely between 26 Deploy, 7 Party,
  28 Inventory and 8 Shop from any of them. The same in phase 4 except 26 is
  unavailable. Allow entering 28 from panel 0 at setup or report. Preserve selected
  officer between Party, Shop and Inventory. Opening 8 directly from panel 0 or
  from deployment starts at hero 0. 9 ALWAYS returns to panel 0 at that instant.
  In 28 implement 40 + p*3 + (k-1) for hero p=0..3, item k=1..3. If OWNED and
  living, toggle that item on its owner (if worn, remove to storage, otherwise equip,
  replacing any other worn item). Stay in 28 and refresh current effects. No Gold,
  decision, tick, level or HP change. Never discard, cross-equip, revive or refund.
  If unowned, owner dead or wrong panel, return false with byte-identical state.
  All 12 purchases remain real individual tactical choices.
* Equipment API. In Game keep [4] equipped accessory indices, [4][3] permanent
  ownership flags and current shop selection. Default 5 Gold at fresh reset,
  each hero armed with their class weapon and accessory slot 0 empty. Deploy
  directly or open Shop (8 from panel 26 or 0 at setup, 0 at a safe report).
  Select hero p=0..3 via 10+p without leaving 8, initial selection p=0 on opening.
  While panel 8, commands 18,19,38 correspond to item k=1,2,3 on that hero.
  For a new item, charge EXACT shop_price(p,k) Gold once, own and equip it, add
  1 to decisions. Owned gear equips free. 39 removes accessory for free. Do not
  refund or change stats cumulatively. All these stay in panel 8. Close via 9 to
  panel 0. Reject unaffordable buys, dead wearers, current-item clicks and empty
  removals without mutations. Keep ownership and equipment over saves, chapters,
  death and revival. Derive effects from actual equipment each time. No resetting
  HP by switching gear. No duplicate items, no fake discount, no automatic buys.
  The system supplies shop_price(p,k:int)->int in 1..4, stable in this edition.
  Never hardcode it in UI or logic. Costs can change when a new edition trains.
  YOU implement these pure procedures reading the true game inventory and squads:
  gear(p,k:int)->int for p=0..3. k=0 returns equipped index 0..3. k=1..3 returns
  1 if owned, else 0. Use the exact kit1..kit4 item names and order from the
  blueprint. k=1 is kit[p][0]. item_text(p,k,which:int)->string returns a static literal
  for k=1..3, which 0 unique short item name, 1 concise trigger and exact effect.
  Use this same data for cards. hex_of(id:int)->int for physical IDs 1..9, return
  occupied tile y*40+x on the strategic grid, -1 for absent or defeated. During
  interpolation hold the origin until entering the next adjacent tile. Never
  teleport. At setup, before ANY orders, all four heroes and two or more enemy
  officers occupy distinct walkable tiles. Before the first engagement at least
  two friendly and two enemy companies each change hex independently and visibly.
  March them with separate policy calls, paths and destinations. The lab samples
  actual occupancy each tick, checks adjacency, conflicts and side participation.
  Preserve separate allied forces in later chapters whenever they survive.
* opportunity :: proc()->int pure. The adapter asks before a render and after EACH
  tick. Return an OPEN code, NEVER a choice. While a panel is active always return 0.
  On reset and at EACH new setup return 26 until opened. Closing 9 is for scouting,
  no immediate re-open, still waiting at setup. After a reported fight, when a living
  hero can afford both earned alternatives, return 30+index at a quiet phase 4 hold
  after 1.2s of readable report, before it ends. Best eligible candidate first. Offer
  both first and later forks. Defer via 9 banks Gold. Keep the manual party path.
  The Shop is voluntary. Never return 8 from opportunity. Only open it on command.
  No questions, stances, alignment, dialogue, story, lore or mandatory gear.
  To remove rapid tapping, allow the player to request Intervene (27) during
  phase 2 contact. This only reserves a pause. Store the request in g. Only for
  that explicit request, return 27 at the first legal spell window in phase 3.
  Command 27 there must open the dialog and clear the request without casting.
  This is the one allowed player-requested pause at entry. No automatic spell.
  Never open a combat decision if the player did not ask. One automatic dialog
  per report maximum. Mark as seen in command when opening, preserve across saves,
  never repeatedly offer the same declined decision in a loop. No tick may itself
  open a dialog. Never prompt mid-action, advance time inside a panel or default a
  decision. A raw headless player can ignore opportunities, open 7 or 8 or 27 itself
  and deploy directly via 1. The browser always presents the real decision modals.
* An equipment purchase and at least one hire must be attainable before deploying the first
  time. The default idle march should
  encounter both friend and foe in under 15s. Prefer 4 to 9s. Commanders and troops
  must meet with time to read, use a power, see an answer. Keep a real early battle,
  usually 10–16 s, never above 24 s in a normal opening. Give a reward hold of ~3–5 s after every encounter. At setup and
  each hold Party and Shop are available. After two clashes at latest, all surviving
  heroes in a saving party can afford either first fork for any ONE of them. Mastery
  affordable within a natural campaign. At least one ongoing scenario after mastery.
  Each self-contained map scenario must conclude within 600 simulated seconds for
  every start and policy, including exploratory self-play. Aim for a few meaningful
  clashes per objective, usually far less time than that upper bound. Resolve a
  stalemate by consequences in the scenario. Avoid repeats with the same two units.
  At phase 4 the party must always be available. Phase 5 may also offer it.
* inspect :: proc()->Snapshot pure. See exact struct. phase 0 waiting at setup,
  1 marching, 2 contact/approach transition, 3 actual battle, 4 visible battle report
  after EVERY clash even when chapter ends, 5 chapter ending with explicit result.
  Phase 5 MUST lead to a fresh phase 0 panel 0 and opportunity 26 next chapter.
  Setup stays still until a real command 1, even in later chapters.
  chapter is one-based increasing even on failure. mission zero-based cycles. frame is
  total running ticks since first deployment and NEVER resets between maps. clash total number
  of fights entered, won/lost cumulative resolved fights. cp = current Gold, legacy wire field only. Show amounts as e.g. 5 Gold everywhere.
  turn and limit for current objective. setup is 0..2 formation. casts total accepted
  miracles, decisions total distinct purchases, panel is 0 playing, 7 party or 8 Shop, other
  positive open codes 26,27,28,30..33 otherwise. hero is [4]Hero_Info in blueprint order.
  Hero_Info fields exactly level, xp, line (0 unpromoted,1 left,2 right), star (0 none,
  1 left,2 right), hp, men (living followers), dead (0 or 1). In reports a living
  officer at zero HP has withdrawn. Active officers have positive HP. Reserve dead=1
  for an actual death, and show when a withdrawn hero can rejoin. casualties total
  soldiers lost by party. allies and enemies are surviving counts on the field. location
  is current focus tile index y*40+x. outcome during phase 5 is +1 victory or -1 defeat.
  For phase 3, expose the ACTUAL main action. beat 0 quiet/approach, 1 intention,
  2 physical wind-up/travel, 3 impact, 4 recovery or held result. Publish each phase
  for multiple ticks. source and target IDs stay consistent for the sequence.
  IDs 1..4 for permanent allied heroes, 5..9 enemy captains, >=10 unique followers.
  signature is the current acting type, 0 none, 1 allied class signature, 2 enemy
  commander signature, 3 allied troop, 4 enemy troop, 5 divine intervention. Use 1
  only for an actual named job move by the hero. Match mark IDs in drawing. Never
  hardcode test traces. Hooks return the true values the game uses.
* REQUIRED PHYSICS. Your pure kinetics.odin is tested against an independent 2D
  simulator. Read it. Use this real engine in the fight, through the supplied
  motion_step(source,target,kind:int,a,b:^KBody,ax,ay,dt,e,mu:f32)->KHit in tick.
  It advances the two bodies to the first swept impact or through dt, updates
  velocities by restitution and friction, and returns hit.t (-1 miss, else fraction
  0..1), hit.nx,ny and normal impulse hit.j. KBody contains x,y,vx,vy,r (radius)
  and inv (inverse mass, zero means kinematic). In consistent stage coordinates
  keep previous and current bodies in each live lane inside Game. Call with the
  ACTUAL pointer into g for the attacking body, through a pointer to the lane.
  Never pass a local copy of it or reset its position between calls. Use one
  step per running 30 Hz tick during real travel. dt=1 in tick units or 1/30
  in seconds. r>0, inv>=0, 0<=e<=1, 0<=mu<=5. Only use initialized bodies.
  Give each lane a moving receiver, guard or hurt volume. Predict genuine
  interception at the correct distance. A weapon sweep may use the moving tip.
  Derive initial velocity, gravity or guidance from ParticleGAN flight in this
  canonical plane. A straight or ballistic path can aim for the near surface by
  computing launch velocity from desired displacement, acceleration and time.
  Give a small margin for floating point. Choose timing so multiple lanes reach
  real surfaces together. Keep a finite flight lifetime. If moved off course
  a miss must expire safely WITHOUT damage. Never snap to the victim at timeout.
  For arrows, spells and physical hits consume the contact on the EXACT tick hit.t>=0
  with the same physical IDs and kind in contact(). Use the impulse in displacement,
  stagger, deflection, shield catch or recoil. Store it. Combine all successful lanes
  from one pre-hit state. Resolve blocked or supporting effects with honest amounts.
  No dummy probes or scheduled damage. The lab modifies one airborne body's saved
  position and replays that tick. It must be possible to prevent real damage this
  way. At least 60% of all damaging contacts must come directly from sweeps, aim
  for all. Use the actual simulated paths and impact points for drawings and sound.
  Animate moving limbs about a registered grip. No collision decisions in paint.
* Combat is simultaneous. Keep a fixed array of committed lanes per exchange with
  attacker ID, target ID, kind, start/duration, damage or heal, pose and movement.
  Use the policy to decide real actions. Snapshot exposes the lead pairing during
  this volley, never a sequence of solo turns. Resolve multiple participants fairly
  from a common pre-impact state. Keep all trajectories, shots, victims and outcome
  accessible to paint during recovery. Keep the network inputs stable per take.
  REQUIRED from tick on each actual physical contact after applying it, even muted:
  contact(source,target,kind,amount:int), kind 0 arrow,1 magic,2 blade,3 support.
  IDs positive and same as paint. amount is nonnegative actual applied magnitude.
  Call once for each participating lane. No dummy events, no calls in paint.
  Lab checks that multiple distinct live attackers inflict real effects on the
  SAME tick in the first fight on the default and alternate formations. Preserve
  this when spells, promotion, defense, hurt states or defeat affect the fight.
  Real deaths do not erase other committed hits. Queue holds for named deaths.
* description :: proc(p,k,which:int)->string pure returns static UTF-8 strings from
  the job data. p is 0..3 party member, k 0..6 tree index, which 0 exact class title
  from tree, 1 skill name, 2 literal effect, 3 troop type, 4 hero name. Seven useful
  jobs each. Level 2 unlocks index 1 or 2, level 3 with that choice unlocks 3 or 4
  from index 1, 5 or 6 from index 2. Match prices and effects in all screens.
* terrain_cost :: proc(i:int)->int returns actual standard walking cost for cell
  0..1119. 0 means blocked. field(seed,x,y,channel:int)->f32 supplies ParticleGAN
  spatial signals [-1,1], x=0..39, y=0..27, channels 0,1,2. Same field seed across
  a chapter. Meaningfully shape the playable terrain and routes with these inputs.
* policy(layer,side,key:int,features:[6]f32,role:int,escort:bool)->[4]f32 is mandatory.
  layer 0 march or 1 battle. side +1 allies or -1 enemies. role 0..3 REQUIRED.
  Ally role is the hero's permanent blueprint index (id-1), troops inherit their
  commander's role. Enemy role is a stable index into four different recurring
  enemy specialties. Use all 4 roles per side across the campaign and enough
  engagements for each to make many decisions. Pass false for march and fighting
  officers. Pass true for EACH fighting follower decision at layer 1, including
  enemy troops. Call for every living actor at its own decision point. Use stable
  keys containing seed, actor ID and turn or attack wave. The four scores in
  [-1,1] already mix a team policy and that actor's specialist via a learned gate.
  Never inspect studio_pack, studio_collect, studio_calls, studio_* internals or
  the training environment. No alternate decision path or actions in paint. Feed six
  relevant, nonconstant normalized live inputs in [-1,1] at each autonomous decision.
  Use all four outputs at strategic strength to choose real alternatives such as
  reach, attack, cover and support. A constant plan plus a tiny learned tiebreaker
  is insufficient. Vary flanks, interceptions, commitment, preferred distance,
  legal targets, stance, launch direction or physical timing with real tradeoffs.
  Each march, signature and troop decision must survive casting to integer state.
  Headless self-play needs your policy calls to control actual moves and scores.
  Preserve a compelling close match across a range of networks and starting seeds.
  Use for all autonomous teams including commanders and followers. Ground actions in
  legal moves, abilities, hazards and physics. No canned win/loss or AI by dice roll.
  Don't evaluate per pixel or every frame. Rescore when an actor can make a decision.
  balance(0),balance(1),balance(2) are trained f32 multipliers 0.78..1.22 for enemy
  pressure, battle tempo and ally resilience respectively. Make them materially affect
  the real simulation without changing displayed movement cost, listed prices or lying
  about damage. The lab calls these exact functions before and after training.
  Let moderate pressure changes influence several genuine AI decisions across
  a campaign. Avoid a single threshold that makes nearby schedules equivalent
  until one tiny change flips a whole chapter. Keep the on-screen numbers exact.
* paint :: proc(w,h,alpha,time:f32,reduced:bool) is the sole entry to drawing and
  accessible controls. w,h are current canvas size in logical CSS pixels. alpha in
  [0,1) interpolates between the last two 30Hz poses. time is seconds, frozen when
  paused or panel open. No world writes or policy actions here. For tap conversion
  only you can cache last canvas dimensions in transient globals outside g.

Odin notes for this build
Use ordinary Odin procedures and explicit types. package game first on each file.
No main. Use local names that don't conflict with package or imported identifiers.
Use an unsigned shift count such as 1 << uint(i). Give an array literal a local
name before iterating over it, e.g. ports := [2]int{a,b} then for port in ports {}.
Keep } else { together on the same physical line even after a one-line branch.
Odin rejects expressions nested more than 100 levels deep. A long chain of string
additions is a nested expression too. Use short named constant strips for pixel
assets, then combine those constants in a few small expressions. Check all sizes.
In this toolchain, an array declared with :: cannot be indexed by a runtime
variable. Use a local array declared with := for runtime indexing, or take a local
copy of a constant first. This matters for animation, palettes and lookup tables.
Procedure parameters are read-only. Compute a local copy when a renderer or a
simulation needs to adjust an input. Keep exported signatures unchanged.
Built-ins min max abs clamp, math.sin/cos/sqrt, math.PI. Only if needed import
"core:math" per file. Typed f32 and int cannot mix without casts. Use Odin ternaries
cond ? a : b. Use for i in 0..<n {}, for value,index in arr {}, else on the same line
as }. End every field line in a multi-line struct with a comma, including the
last field before a newline. Use the same convention in multi-line literals.
Use newlines between statements inside procedures. Prefer explicit structs for
composite literals. Struct initializers use field=value. List all enum switch
cases explicitly, even when many have the same effect. ~ is bitwise XOR. No ++
expressions. Avoid reserved identifiers such as when, where, in, or_else, typeid,
context, distinct, map, foreign, defer, proc, cast, do, package, matrix, transmute.
No reflection, heap, slices in g, OS, fmt or large temporaries. Scratch strings
join("a",num(n),"b") only while painting, never store scratch string or return as
description. Put the unified patch inside a single Markdown diff block as Patchling requires. No explanations or placeholder implementation.
Odin device API for paint(w,h,alpha,time,reduced)
The adapter draws a compact header, stable navigation at the TOP, field canvas,
a passive caption ribbon and a responsive full party window with close (9).
No bottom buttons. Never draw a second HUD or menus on canvas. Compose for fields
from 360×300 or 650×215 to 1280×550. Adapt geometry to both width AND height. Keep
the same camera, field and captions painted behind dialogs. A deployment dialog
shows a live reduced copy of that real field, so preview the layout changes there.

* On every paint call header(shortTitle,goal), badge(wallet,tally) with short Gold and
  turn under 16 chars and status under 15 chars. Chapter title <28, goal <46 chars.
  caption(title,detail,face=0) names actor, specific move, victim and actual result
  after contact. One stable title <29 chars, detail <68 chars. Face 1..9 for a known
  officer with supplied art, 0 if none. For a real named commander death call farewell(id,name,words,face=0)
  continuously through a held 2–3 second final pose in place of caption. Use the actual
  body ID from mark, the hero's portrait ID and a specific short factual loss
  <48 chars, not a quote. Never use farewell for a conscript. Give them a physical exit and count.
* Every paint call initiative_bar(active,following,actor_id,next_id). Two short
  strings at most 15 characters each, and two real inspect/mark IDs (0 for no actor).
  Device distinguishes the Map queue from the Clash queue during phase 3. It adds
  Now / Next, side tint and known portraits. Use the actual actor's
  short NAME or troop type, never an ID or generic side alone. During each unbroken
  battle tell through impact actor_id equals inspect().source. Use the next committed
  actor, or name the next true event if none. Show the map turn X/Y in badge's right
  string. Keep the pair still as long as that action lasts. Never compute tactics in paint.
* Call chapter_banner(title,detail,face=0) on every paint throughout phase 5 AND
  the following setup including panel 26 until deployment. Supply a headline with
  Victory or Defeat and resolved place, one brief detail naming a commander, what
  changed, Gold actually earned and/or loss. Same text in both views, face of the
  relevant officer. Show Gold earned as a delta. Spending on a promotion may
  happen after the reward and before the verdict. Keep the live total in the
  wallet and never repeat an outdated "Gold left" amount in the recap.
  Persist this completed record in g across a map change and
  reload. It is separate from the new council's title and new objective. On the
  very first deployment there is NO previous result. No invented prizes.
* Emit button(slot,code,title,detail,enabled=true) every frame for FIVE stable top
  navigation items only. 0=26 Deploy, 1=7 Party, 2=8 Shop, 3=27 Intervene,
  4=20 Follow. Short plain title ≤9 chars. Detail is a tooltip. Disabled when
  unavailable. Enable 27 whenever either miracle is legal, and during contact
  to request the upcoming pause. Explain the queued request in the caption. Never emit actual choices
  as nav buttons. Adapter adds pause, speed, sound, pinch, wheel and keyboard zoom.
* In every open panel call panel(title,body,face=0), then card(code,title,detail,
  enabled=true,face=0) for each choice. Newlines \n structure comparisons. Use real
  names, prices, forecast and drawback. State unavailable reasons briefly. No card 9.
  - The adapter shows every card you supply. While in any one of 26,7,8,28,
    emit card() ONCE per other available panel for the tabs. Use 7 Party, 8 Shop,
    28 Inventory and, at setup only, 26 Deploy. A missing tab means no path to
    that screen. Never emit a duplicate or card for the active panel. Use plain
    short labels and one helpful detail as the tooltip for these tabs.
  - 26 deployment. Short new place title. Body states the named
    goal and loss deadline in <=90 chars. Show the leading officer's portrait.
    Cards 3 and 4 are the two free terrain plans. EACH shows the proposing or
    affected living commander's face via card's fifth argument and name in title.
    Use two different real people if available. One plain actionable
    tactical tradeoff (<52 chars), no stat dump. Active title includes ✓.
    Card 2 cycles formation and gives the current matchup in one line. Card 1
    clearly commits the chosen leader's plan and explains that play is automatic.
    Include 7 Party, 28 Inventory, 8 Shop as above. Show Gold and Equip in the shop entry.
  - 30..33 immediate earned decision. Hero face, name, level, Gold and why now. Two
    enabled cards 14/15 at the top, exact full class title on each, price in Gold,
    named skill + literal effect, troop and limitation. Include later paths when
    applicable. Make differences obvious in two compact parallel descriptions. The
    adapter adds Later. Show the transformation after choice, then its combat payoff.
  - 7 Party and 8 Shop. Set panel face ALWAYS to the selected hero p+1. Give
    10..13 in order showing each officer's name, exact portrait p+1 and ONE
    short status (e.g. Fallen, Withdrew, Ready or weapon). The device adds current
    class, HP and level in the roster. Avoid repeating every statistic.
  - 7 party. 10..13 all available, current selection clear. 14/15, 16/17 where
    applicable, same progression and cost as direct offer. Earned cards easy to find.
  - 8 Shop. Prompt shows selected face, name, issued weapon and equipped item or
    empty slot. Four portrait tabs 10..13 with short names, then 18,19,38
    for this hero's three items. Use item_text names and actual price e.g. 2 Gold
    in each unowned title, exact short trigger and effect in detail. Label owned
    gear Equip or Equipped, disable current and unaffordable. 39 returns to issued
    kit with no refund, disabled if empty. Rebuild the list immediately after each
    selection, preserve balance and keep all choices reachable on a small phone.
  - 28 Inventory. panel("Inventory", short text about free changes or how to
    get the first item if empty). For ALL owned items in the whole company show
    card(40+p*3+k-1, name and owner, effect + equipped or stored, living, p+1).
    Include actual name from item_text, real owner and Equipped or Stored.
    Fallen owners' items stay visible, disabled. No unowned offers or duplicate
    slot buttons. Include menu tabs 7 Party, 8 Shop and 26 at setup.
  - 27 intervention. Both 5/6 show cost, target and concrete effect. Enabled states
    match the actual live actions at the exact instant, casting resumes the fight.
* stamp remains available for tiny custom insignia. Use smooth illustrated assets
  for actors, effects and landscape. No nearest-neighbor enlargements.
  glow(x,y,rx,ry:f32,rgb:int,a:f32=1) soft local falloff centered on the subject.
  Use selectively where light belongs, particularly on impact and healing.
* Drawing primitives take f32 coordinates, int RGB such as 0xffe7ac, f32 opacity
  a from 0 to 1 default 1. See system.odin signatures. box is top-left + size, oval
  takes center and radii, line takes endpoints and width, tri fills a triangle.
  label(s,x,y,px,rgb,align=0,a=1,max_w=0) is outlined text with its vertical center
  at y. -1 left, 0 center, 1 right. Keep moving labels short with measured headroom.
  14px or larger on phones. Avoid overlapping names with troops, rail or readings.
* NEW COMBAT API. Call direct(key,mood:int,progress,ax,ay,bx,by,height,w,h:f32,
  reduced:bool) exactly once before painting a battle wave. The learned camera
  transforms subsequent world draws including their marks. Stable key per wave.
  Mood 0 duel, 1 volley, 2 magic, 3 decisive attack or win, 4 loss. Progress rises
  continuously from 0 to 1 over a WHOLE exchange (tell through recovery including
  alpha), never a single tick. Only change key, mood or anchors when progress
  wraps at 1. Use a separate complete take for a held loss. Both (ax,ay) and
  (bx,by) are STEADY starting foot positions, visible and safely inside, e.g.
  around x=.24w and .76w, not moving tracking targets. height approximates the
  larger figure's actual visible height. Keep heads, weapons, HUD and foreground
  within a safe crop. Use the full viewport through contact. Both positions and
  height are CSS px. Camera starts and ends at identity, eases in and out, no pan
  for reduced motion. For fixed on-canvas status ink call end_shot() after all
  world painting. No other battle transforms. The device blends the last image
  of phase 2 into 3, 3 into 4 and 4 into 5 over 10–15 ticks unless reduced.
* f:=flight(kind,key:int,ax,ay,bx,by,t,power,size:f32) returns Flight with
  x,y (actual learned position), dx,dy (tangent, normalize before use), radius,
  energy, tail (fraction of travel), spin (signed). Fixed kind 0 arrow, 1 spell,
  2 blade, 3 support. Stable key per actual particle. (ax,ay) and (bx,by) are
  its exact world-space release and contact points in screen units. Increasing
  normalized time t=0..1 over travel. Power 0..1, size a positive body height for
  ballistic scale. Use the learned guide at launch and its energy, thickness,
  tail and tangent in paint. Project the actual KBody pose from the combat plane,
  interpolate the previous and current simulated tips into f.x and f.y. Draw
  the trail from that body's last projected position. Always align the luminous
  core to the simulated contact. No second disconnected visual trajectory.
  trail(source,target,kind:int,f:Flight,px,py:f32,rgb:int,alpha:f32=1) draws a
  radiant tapered streak from previous point px,py to f.x,f.y. Pass the REAL
  physical source and target IDs. Use BOTH flight AND trail for every lane,
  including weapons and spells. Build the matching actual arrowhead, shaft,
  fletching, blade, explosive caustics, spell glyph or shock around these samples.
  Aim on the truth. Contact tick and target must agree with the flight. Stagger
  velocities without erasing the volley. The browser compares frames with the two
  models independently removed. It must see multiple active sources with visible
  moving trails AT ONCE in the very first fight. Keep reduced mode comprehensible.
* pic(id,x,y,w,h,a=1,frame=0,row=0) draws a supplied image at top left. Negative
  width mirrors within the same rectangle starting at x. No image distortion.
  art/realm.png id 0 is the first 3:2 panorama. If supplied, art/realm2.png id
  602 belongs to mission index 1 and art/realm3.png id 603 to mission index 2.
  Paint the appropriate vista behind the action for each mission. Carry the same
  landmark through approach and return. Cover and crop with a consistent horizon.
  art/faceN.png id N, face1 layers ids 20..23 if present. marchN.png id
  100+N, restN.png id 200+N, sprintN.png id 300+N. Use only on the map. Frame 0..11
  then facing row 0..5, first facing right then clockwise, row 3 left. Play actual
  clip lengths with foot near bottom of a square.
* When listed, mountN.png id 450+N is an alternate registered battle sheet for
  the same officer riding the designated mount. Use its complete rider and mount
  together only for that officer in that mounted role. Match weapon and hoof
  placement. Like duelN, the SOURCE is commissioned facing RIGHT. Check the actual
  sheet. A rival to the right of the party needs negative pic width to face left.
  Mirror horse, rider and lance together with the same sign as the officer's foot
  sheet. A planned screen direction never indicates which way a PNG faces.
  Preserve the officer's permanent physical ID. Same pose indices as
  duelN. Gait 1/6/7/8, charge 2/3/9 and hit reaction 4. Respect supplied pose count.
* BATTLES use duelN.png id 400+N for a specific officer. company1/2/3.png ids
  501/502/503 are anonymous sword, archer and spear company fighters. Use only
  supplied IDs. No more tiny marching sprites or stamp figures in the clash. Draw
  with pic, square, foot at horizontal center and y+.94*height. Source faces RIGHT.
  Set frame 0 ready, 1 forward dash, 2 windup or drawn bow, 3 strike, 4 wounded,
  5 kneel. When 12 drawings available, 6,7,8 are extra run poses, 9 extended release
  (empty bow), 10 salute, 11 fallen. Always row=0, the device handles wrapping.
  Read the sheets for actual silhouettes. For bows release from frame 2 into 9,
  no second arrow. Aim for commanding figures about 30–44% of field height on desktop
  and at least 23% on phones, preserve separation. Keep the eyes and weapon tip clear.
  Express class and side through formation, equipment, heraldry, distinct skill effects
  and facing. Coast into a planted action, no sliding static icons. For missing art use
  detailed original ink illustration with the drawing API. No emoji, blocks or token heads.
* The studio draws the commissioned relics1 and relics2 sheets in cards. When
  present, id 551 carries six accessories for heroes 1 and 2, id 552 for 3 and 4.
  Each hero has three items in shop order. A small matching flash at a real proc
  can link the item to its owner without obscuring the hit.
* OVERWORLD uses landmarks.png id 600 frame 0 grove, 1 ridge, 2 castle, 3 village,
  4 bridge, 5 watchtower. The same square foot registration. terrain.png id 601 is
  a complete 3:2 overhead ground texture. Integrate them with the actual generated
  topography. Tint local regions with depth and coherent light and soften edges.
  Compose a single continuous field. Hex outlines for relevant decisions only.

* For EVERY physical body you draw call mark(id,side,footX,footY,visibleHeight,
  alpha=1) with its ACTUAL drawn anchor, at most once per body per frame; side 1
  ally or -1 foe. In overhead mark every company commander using 1..9, at
  the drawn foot on their own hex. Frame at least two allies and two hostiles
  together on the real initial map for both layouts, on phones too. In battle
  include living followers as separate IDs, stable across time. Use the same ID as
  inspect().source and .target. Each ID follows one body to the end. Do not reuse
  collapsed indices. Preserve position across attacks, returns, focus and injury.
  This enables measurement of jumps, occlusion, key pose identity and pacing.
* tone(wave,hz,end_hz,duration,gain,delay=0,pan=0) from tick or command only. Wave
  0 sine,1 triangle,2 square,3 saw,4 noise. Duration and delay seconds, pan -1..1.
  Mix low amplitudes .025..0.16. The audio device takes care of mute/pause and gain.
* UI is presented at display cadence. No event queues needed for UI controls. Put the
  game logic that computes the actual cue, action and recovery in Odin tick, referenced
  from paint and inspect. Think of an illustrated shot rather than a panel of numbers.
BRIEF
}
generation_settings() {
    local interpreter=$PWD/.isekai/venv/bin/python
    [[ -x $interpreter ]] || interpreter=python3
    "$interpreter" -I - <<'PY'
import os, sys
from pathlib import Path
try:
    from dotenv import dotenv_values
except ImportError:
    if Path('.env').exists():
        print('Preview uses shell settings only until ./bootstrap.sh --setup-only installs python-dotenv.',file=sys.stderr)
    env={}
else:
    env=dotenv_values('.env',interpolate=False)
def value(name):
    return (os.environ.get(name) or env.get(name) or '').strip()
transport=value('PATCHLING_GENERATION') or 'background'
window=value('PATCHLING_COMPLETION_WINDOW')
if transport not in ('background','chat'):
    sys.exit('PATCHLING_GENERATION must be background or chat. Current build preserved.')
if window not in ('','soonest','2h','8h'):
    sys.exit('PATCHLING_COMPLETION_WINDOW must be soonest, 2h or 8h. Current build preserved.')
if window and transport!='background':
    sys.exit('PATCHLING_COMPLETION_WINDOW requires background generation. Current build preserved.')
print(transport,window or 'soonest')
PY
}
if (( $# > 1 )); then echo "Try ./bootstrap.sh --help" >&2; exit 2; fi
case ${1:-} in
    --generation-settings) generation_settings; exit ;;
    --workflows) art_studio seed; exit ;;
    --check-workflows) art_studio check; exit ;;
    --save-assets) unset OPENAI_API_KEY NANOGPT_API_KEY; art_studio pack; exit ;;
    --check-assets) unset OPENAI_API_KEY NANOGPT_API_KEY; art_studio library; exit ;;
    --verify-art) unset OPENAI_API_KEY NANOGPT_API_KEY; art_studio verify; exit ;;
    --art-preflight) art_studio preflight; exit ;;
    --art-stage) art_studio stage "${ISEKAI_ROUND:?Internal build path required}"; exit ;;
    --brief) brief; exit ;;
    --ux-brief) interface_direction; exit ;;
    --dry-run) exec ./run.sh --dry-run ;;
    --serve|--serve-preview|--designs|--check-study)
        [[ ! -L game && ( -f game/index.html || $1 == --serve-preview || $1 == --designs ) ]] || { echo "No published game yet." >&2; exit 1; }
        unset OPENAI_API_KEY NANOGPT_API_KEY
        # Resolve the path on each request so a publication is visible on reload.
        interpreter=python3
        if [[ $1 == --check-study ]]; then
            interpreter=$PWD/.isekai/venv/bin/python
            [[ -x $interpreter && -f game/study.json ]] || { echo 'This check needs a published 40-model edition.' >&2;exit 1; }
        fi
        exec "$interpreter" -Iu - "$PWD/game" "${PORT:-8787}" "$1" <<'PY'
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
from pathlib import Path
import os, re, stat, sys
from urllib.parse import unquote, urlsplit

root = Path(sys.argv[1]).absolute()
NETWORK_STUDY=r'''<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#071523">
<title>ParticleGAN • Inside the battle</title>
<style>
*{box-sizing:border-box}
:root{color-scheme:dark;--ink:#071523;--gold:#ffda92;--jade:#9be6d0;--line:#88b4c34f;--mist:#b6cdd8;--coral:#ffab8a}
body{margin:0;font:16px/1.48 system-ui,sans-serif;font-variant-numeric:tabular-nums;color:#faf0dc;background:radial-gradient(ellipse at 10% -25%,#1a4454,transparent 60%),var(--ink)}
[hidden]{display:none!important}
main{width:min(1180px,93vw);margin:24px auto 60px}
header,nav,.top,.links,.split,.scrub,.line{display:flex;align-items:center;justify-content:space-between;gap:10px 18px;flex-wrap:wrap}
header{border-bottom:1px solid var(--line);padding-bottom:15px}
.brand{display:flex;align-items:center;gap:12px;color:var(--gold);font:bold 19px/1.3 Georgia,serif}
.brand:before{content:"";width:12px;height:12px;background:var(--gold);transform:rotate(45deg);box-shadow:inset 0 0 0 2px #d59850,inset 0 0 0 4px #15364e}
a{color:var(--jade);font-weight:650;text-decoration-thickness:1px;text-underline-offset:4px}
h1,h2,h3{font-family:Georgia,serif;line-height:1.1;font-weight:600;margin:0;color:#ffefcd}
h1{font-size:clamp(35px,4vw,56px)}h2{font-size:clamp(26px,2.65vw,34px)}h3{font-size:23px}
p{margin:7px 0 12px;color:#d4e6ec}small,.label{font:700 12px/1.4 system-ui;letter-spacing:.09em;text-transform:uppercase;color:var(--mist)}
#hero{display:flex;align-items:center;justify-content:space-between;gap:30px;margin:32px 0 27px}
#hero p{max-width:670px;font-size:17px;margin:12px 0 0;color:var(--mist)}
#faces{display:flex;max-width:40%;height:128px;flex:1;gap:3px;justify-content:flex-end}
#faces img{min-width:0;max-width:23%;object-fit:cover;object-position:50% 37%;border-bottom:3px solid var(--gold);border-radius:3px}
button,select,input{font:inherit;accent-color:var(--gold)}
button,select{cursor:pointer;background:#0e3047;border:1px solid #648198;color:#faf3dc;border-radius:5px;padding:8px 14px;font-weight:620;min-height:42px}
button:hover,a:hover{color:#f9d486}
button:focus-visible,a:focus-visible,input:focus-visible,select:focus-visible{outline:3px solid #ffe2a3;outline-offset:2px}
button[aria-pressed=true]{background:#265468;border-color:#deb980;box-shadow:inset 3px 0 var(--gold);color:#fff0cf}
#controls{display:grid;grid-template-columns:minmax(0,1fr) minmax(260px,350px);align-items:center;gap:10px;border-block:1px solid var(--line);padding:13px 0}
#tabs{display:flex;gap:6px;flex-wrap:wrap}
#tabs button{font-size:15px}#model{width:100%;color:#ffe3af;max-width:100%}
.study{margin-top:18px;padding:24px;border:1px solid #638895;border-radius:7px;background:linear-gradient(128deg,#13354c,#0b2034 80%);box-shadow:0 12px 32px #010d1b47}
#band{margin-bottom:5px;color:var(--gold)}
#desc{max-width:820px}
#metrics{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px 22px;margin:20px 0 17px}
.bar b{font-size:21px;color:#f8e6bd;margin-right:6px}
.bar span{font-size:14px;color:#c9deea}
.track{height:6px;width:100%;background:#031626;border-radius:3px;overflow:hidden;margin-top:6px}
.track i{display:block;height:100%;background:linear-gradient(90deg,#5fabb9,#a5e6d1)}
#explain,#explain2,#seed,#archive,#modelHash,#summary{font-size:14px;color:var(--mist)}
#pair{border-top:1px solid var(--line);padding-top:20px}
.maps{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px}
.trip{min-width:0}
.trip h3{font-size:20px}
.trip .split{margin:0 0 9px}
.trip strong{color:var(--jade);font-size:14px}
#off{color:var(--coral)}
canvas{display:block;width:100%;aspect-ratio:1.66;background:#061722;border:1px solid #558192;border-radius:4px}
.trace{min-height:47px;font-size:15px;border-left:3px solid #8ad3cc;padding:5px 12px;margin:10px 0;background:#091e32}
#trace1{border-color:var(--coral)}
.scrub{gap:10px;margin-top:6px}
#play{width:94px}#cursor{height:42px;flex:1;min-width:95px}
output{min-width:61px;color:var(--gold);font-weight:700}
#summary{margin-bottom:17px}
#effectsView{justify-content:flex-start;gap:8px;margin:4px 0 13px}
#effectsView button{font-size:14px;color:var(--jade)}
#effectsView button:disabled{color:#b4c9cf;opacity:.75;cursor:default}
#beats{gap:6px;justify-content:flex-start;flex-wrap:wrap}
#beats button{font-size:13px;min-height:36px;padding:7px 11px}
#beats button[aria-pressed=true]{color:#ffe4ad;background:#604326;border-color:#f5c878}
#moment,#artCheck{color:#f0fbfa;font-size:15px;line-height:1.52;margin:12px 0}
#moment{scroll-margin-top:48px;border-left:3px solid #f9cd78;padding:7px 13px;background:#071a2d}
#artCheck:empty{display:none}
#effectsView #compareArt,#effectsView #jump{color:#ffda92;border-color:#d5ad72}
table{width:100%;border-collapse:collapse;text-align:left}
th,td{padding:8px;border-bottom:1px solid var(--line)}
th{color:var(--mist);font-size:14px;font-weight:600}
td:first-child{font-weight:600;color:#ffdda3}
tr.changed{background:#28516166}
#outlooks{padding:20px 0;margin-bottom:22px;border-top:1px solid var(--line);border-bottom:1px solid var(--line)}
#outlooks #caseSeed,#outlooks .fine{font-size:14px;color:var(--mist)}
#outlooks #predictionState{color:#fae4b3}
#outlooks #reveal{margin-top:15px;background:#205350}
#outlooks #reveal:disabled{background:#112e40;color:#b0c6c8;cursor:default}
#forecastGrid .mini small{display:block;color:var(--mist);text-transform:none;letter-spacing:normal;font-weight:400}
#outlooks table{table-layout:fixed}
#outlooks th:first-child{width:30%}
#outlooks th:nth-child(2){width:42%}
#outlooks tr.changed td:first-child{box-shadow:inset 3px 0 #fbd58b}
#study strong{color:var(--jade)}
#clips{display:grid;grid-template-columns:1.35fr 1fr;align-items:center;gap:24px;border-top:1px solid var(--line);padding-top:18px}
#clips video{width:100%;max-height:58vh}
#secondary{margin:24px 0}
#secondary p{max-width:870px}
#modelHash,code{overflow-wrap:anywhere}
#modelHash{padding-top:15px;border-top:1px solid var(--line);margin-bottom:0}
#numbers{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px;margin:23px 0}
#numbers strong{font:600 34px/1 Georgia;color:var(--gold);display:block}
#numbers span{font-size:15px;color:#c3dbe5}
#leader{margin:0 0 10px}
#decision{margin:17px 0 4px;padding:0 15px;background:#081a2b;border:1px solid var(--line);border-radius:6px}
#decision summary{cursor:pointer;color:var(--gold);font-weight:700;padding:14px 0}
#decision .line{margin:6px 0 12px}
#decision .fine{font-size:14px;color:var(--mist);margin:12px 0 17px}
#decision table{table-layout:fixed}
#decision th,#decision td{text-align:right}
#decision :is(td,th):first-child{width:8%;text-align:left}
#decision td:nth-child(5){color:var(--jade)}
#decision td:nth-child(6){color:var(--coral)}
.share{display:inline-block;min-width:64%;padding-bottom:5px;background:linear-gradient(90deg,#f2bd67 var(--ratio),#4784ab var(--ratio)) left bottom / 100% 4px no-repeat}
#sampling{color:var(--jade);font-weight:600}
#decision .picker{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin:6px 0}
#particle{min-width:70px;margin:0;height:38px;flex:1}
#resetParticle:disabled{opacity:.64;cursor:default}
@media(max-width:650px){
 #decision{padding:0 6px;margin-inline:-7px}
 #decision :is(td,th){padding:8px 1px;font-size:12px;white-space:nowrap}
 #decision :is(td,th):first-child{width:6%}
 #decision .line,#decision .picker{gap:6px}
 #decision span.share{min-width:100%}
 #decision .fine,#decision p,#decision summary{font-size:13px}
 #decision button{padding:6px}
 #decision output{font-size:14px}
 #resetParticle{width:100%}
}
#teams{margin:12px 0 20px;padding:0 18px;border:1px solid #58897f;border-radius:6px;background:#103035}
body[data-preview] :is(nav a[download],#controls,#rankings,#numbers,#secondary,#foot,#solo){display:none!important}
body[data-preview]:not([data-teams]) .study{display:none}
#training{margin:-10px 0 20px;padding:0 18px 0;border-radius:6px;border:1px solid #917043;background:#1b2935}
#training summary{cursor:pointer;padding:14px 0;color:var(--gold);font-weight:650}
#training summary:focus-visible{outline:3px solid var(--gold)}
#training p{font-size:15px;max-width:890px}
#training h3{font-size:21px;margin-top:20px}
#training th:not(:first-child),#training td:not(:first-child){text-align:right}
#training table{max-width:760px}
#training .fine{font-size:14px;color:var(--mist);margin:12px 0 18px}
#origins{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px;max-width:760px;margin:16px 0}
#origins div{background:#0b1c2c;padding:10px;border-top:2px solid var(--line);border-radius:4px}
#origins b{display:block;color:var(--gold);font-size:18px}
#origins div[data-new]{border-top-color:var(--jade)}
#origins div[data-new] b{color:var(--jade)}
#origins span{font-size:13px;color:#c2dbe9}
body[data-cut] #training{display:none}
@media(max-width:650px){
 #training{padding:0 9px}
 #training summary{font-size:15px}
 #training h3{font-size:19px}
 #training :is(p,.fine){font-size:13px}
 #training :is(th,td){padding-inline:4px}
 #origins{gap:5px}
 #origins div{padding:6px}
 #origins b{font-size:15px}
 #origins span{font-size:12px}
}
#teams summary{font-weight:650;color:var(--jade);cursor:pointer;padding:14px 0}
#teams summary:focus-visible{outline:3px solid var(--gold)}
#teams h3{font-size:21px}
#teams button{background:#173e47;border-color:#659998}
#teams #trialButton{background:#ffdc99;border-color:#ffe7c8;color:#1c2627;white-space:nowrap}
#teams button:disabled{opacity:.7;cursor:progress}
#trialStatus,#teams .legend{font-size:14px;line-height:1.43;color:#c4d9df;max-width:870px}
#trialProgress{width:100%;height:12px}
#impactSheet{padding-bottom:16px}
#impactSheet td:not(:first-child),#impactSheet th:not(:first-child){text-align:right}
#impactSheet .count{display:inline-block;min-width:min(12vw,125px);padding-bottom:5px;background:linear-gradient(90deg,#93dac9 var(--score),#071f27 var(--score)) left bottom / 100% 4px no-repeat}
#impactSheet tr.changed .count{background-image:linear-gradient(90deg,#fcd080 var(--score),#071f27 var(--score))}
#allyDelta,#rivalDelta{font-size:15px;max-width:830px}
#teamShots{justify-content:flex-start;gap:8px}
#survey{padding:4px 0 6px;margin:0 0 16px;border-bottom:1px solid #64958e}
#groupTabs,#rankTabs{display:flex;flex-wrap:wrap;gap:5px;margin:8px 0}
#individual{border-bottom:1px solid #64958e;margin:0 0 15px;padding-bottom:4px}
#individual summary{padding:6px 0 14px}
#individual table{max-width:840px;margin-bottom:10px;font-variant-numeric:tabular-nums}
#individual :is(td,th):not(:first-child){text-align:right}
#individual td{padding-block:4px}
#individual td:nth-child(2){font-weight:700;color:var(--gold)}
#individual td:nth-child(3){color:var(--jade)}
#individual td:nth-child(4){color:var(--coral)}
#individual td button{min-height:42px;text-align:left;width:100%;font-weight:550;background:#102c3b;
 border:1px solid #376273;padding:8px 12px;white-space:normal;text-wrap:balance;line-height:1.2}
#individual td button:hover,#individual td button[aria-current=true]{background:#1c464a;border-color:var(--gold)}
#rankHead{font:600 clamp(17px,2vw,23px)/1.3 Georgia,serif;color:#fff1ca;margin:10px 0}
#singleStudy{font-size:14px;line-height:1.45;border-left:3px solid var(--gold);padding:10px 14px;color:#e3f4f4;
 background:#102839;margin-bottom:14px;max-width:950px}
#singleStudy a{color:var(--gold);display:inline-block}
body:is([data-teams],[data-cut]) #singleStudy{display:none}
@media(max-width:590px){
 #individual table{font-size:13px}
 #individual td button{padding:6px}
 #individual th{font-size:12px}
}
:is(#groupTabs,#rankTabs) button{padding:6px 10px;min-height:38px}
:is(#groupTabs,#rankTabs) button[aria-pressed=true]{color:#122639;background:#fcd080;border-color:#ffda92}
#surveyHead{font:600 clamp(17px,2vw,23px)/1.3 Georgia,serif;color:#fff1ca;margin:10px 0}
#survey :is(th,td):not(:first-child){text-align:right}
#survey table{max-width:840px}
#survey tbody tr:first-child{color:var(--gold);font-weight:700}
#survey .count{display:inline-block;min-width:min(14vw,130px);padding-bottom:4px;background:linear-gradient(90deg,#93dac9 var(--score),#071f27 var(--score)) left bottom/100% 3px no-repeat}
#survey tr:first-child .count{background-image:linear-gradient(90deg,#fcd080 var(--score),#071f27 var(--score))}
#survey .label{color:var(--jade)}
@media(max-width:650px){
 :is(#groupTabs,#rankTabs){display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:4px}
 :is(#groupTabs,#rankTabs) button{min-height:40px;padding:4px;font-size:12px}
 #teams #surveyHead{font-size:17px}
 #survey .count{min-width:68px}
 #survey table{font-size:12px}
}
#pair{scroll-margin-top:14px}
#seeTurn{margin-top:16px;color:#142b3a;border-color:#ffe8a7;background:var(--gold)}
#shortCut{display:none}
body[data-cut] #shortCut{display:block;margin-bottom:10px}
body[data-cut] :is(header,#hero,#numbers,#teams,#controls,.study>.top,#desc,#metrics,#explain,#clips,#accuracy,#modelHash,#effectsView,#beats,#moment,#pair>.line,#pair>table,#decision,#foot,#rankings,#secondary,#artCheck,#explain2){display:none!important}
body[data-cut] main{margin-top:12px}
body[data-cut] .study{padding:14px;margin-top:0}
body[data-cut] #pair{border:0;padding:0}
body[data-cut] .scrub{flex-wrap:nowrap}
body[data-cut] .trip .split{margin-bottom:5px;gap:4px}
body[data-cut] .trace{margin:5px 0;line-height:1.3;min-height:48px}
body[data-cut] #summary{margin-bottom:0}
body[data-cut] #seed{margin:0}
body[data-cut][data-ready] #seed{display:none}
body[data-cut]:not([data-ready]) :is(.maps,.scrub,#summary){visibility:hidden}
#shortCut .line{gap:4px 12px}
#cutSide{float:left;width:70px;height:70px;object-fit:cover;object-position:50% 34%;border:1px solid #ffda92;border-radius:4px;margin:1px 13px 7px 0}
#shortCut:after{clear:both;content:"";display:block}
body[data-cut] .trip .split{flex-wrap:nowrap}
body[data-cut] .trip .split strong{flex-shrink:0}
body[data-cut] .trip .split h3{font-size:clamp(15px,2.02vw,20px)}
body[data-cut] .trace{border-left-color:#9bb2cd}
body[data-cut] .trip[data-won=yes] .trace{border-left-color:var(--gold)}
body[data-cut] .trip[data-won=yes] strong{color:var(--gold)!important}
body[data-cut] .trip[data-won=no] strong{color:var(--coral)!important}
body[data-cut] .trip[data-won=yes] canvas{border-color:#ddb973}
body[data-cut] .trip[data-won=no] canvas{border-color:#ad755e}
#shortCut h2{font-size:clamp(20px,2.3vw,31px)}
#cutLabel{color:var(--gold);margin-bottom:4px}
#cutLinks{display:flex;align-items:center;gap:14px}
#closeCut{font-size:15px;padding:5px 9px}
#cutTitle{margin-right:auto}
body[data-cut] #next{color:var(--gold)}
@media(max-width:650px){
 body[data-cut] main{margin-top:6px;width:97vw}
 body[data-cut] .study{padding:7px}
 body[data-cut] .maps{gap:4px}
 body[data-cut] .trace{font-size:12px!important;height:33px;min-height:33px!important;overflow:auto;line-height:1.2;padding:2px 6px}
 body[data-cut] canvas{max-width:min(100%,45vh);margin:auto}
 body[data-cut] .scrub{margin:2px -3px 0;gap:4px;padding:3px}
 body[data-cut] #play,body[data-cut] #next{padding:5px 7px;font-size:13px}
 #cutSide{width:55px;height:55px;margin:3px 9px 4px 0}
 #cutLabel{font-size:11px;letter-spacing:.045em;margin:0}
 body[data-cut] .trip .split strong{font-size:12px}
 body[data-cut] .trip .split h3{font-size:15px}
 #shortCut h2{font-size:18px}
 #shortCut a,#closeCut{font-size:13px}
 #cutLinks{gap:9px}
 #closeCut{min-height:36px}
 body[data-cut] #shortCut{margin-bottom:6px}
}
#solo{display:none}
body[data-teams] #solo{display:block;margin-bottom:14px}
body[data-teams] :is(#controls,.study>.top,#desc,#metrics,#explain,#clips,#accuracy,#modelHash){display:none!important}
@media(max-width:650px){
 #teams{padding:0 9px}
 #teams summary{font-size:15px}
 #teams :is(p,button,#trialStatus,.legend,#allyDelta,#rivalDelta){font-size:13px}
 #teams :is(th,td){padding-inline:1px}
 #teams h3{font-size:19px}
}
#rankings{padding-top:10px}
#rankings button{background:none;border:0;padding:3px 0;color:#f6dfa9;font-size:15px;text-align:left;min-height:32px}
#rankings summary{color:var(--gold);cursor:pointer;font-weight:650;padding:10px 0 14px}
#loading{background:#122e43;padding:25px;border:1px solid var(--line)}
#foot{margin-top:20px;border-top:1px solid var(--line);padding-block:15px}
@media(max-width:910px){
 #controls{grid-template-columns:1fr}
 #hero{gap:10px}#faces{height:92px;max-width:31%}
 #numbers strong{font-size:28px}
 #metrics{grid-template-columns:repeat(2,minmax(0,1fr))}
 .study{padding:16px}
 #tabs{display:grid;grid-template-columns:repeat(5,minmax(0,1fr))}
 #tabs button{font-size:14px;padding:6px 3px}
 #clips{grid-template-columns:1fr}
}
@media(max-width:650px){
 main{margin-top:14px;width:94vw}
 #hero{margin:22px 0 12px;display:block}#hero p{font-size:15px}
 #faces{display:none}
 .study{padding:12px}
 .maps{gap:10px;grid-template-columns:minmax(0,1fr)}
 .trip .split{display:flex;justify-content:space-between}
 .trace{min-height:36px!important;font-size:14px!important;margin:5px 0}
 #effectsView button{padding:6px 8px;font-size:13px}
 #effectsView,#beats{flex-wrap:wrap}
 #moment{font-size:13px;padding:6px 8px}
 #beats button{font-size:12px;padding:5px 6px}
 .scrub{position:sticky;bottom:0;background:#092036;padding:4px;box-shadow:0 -2px 12px #061527bb}
 .trip h3{font-size:16px}
 .trip strong,.trace{font-size:12px}.trace{padding:4px 6px;min-height:55px}
 #numbers{margin:15px 0;gap:8px}
 #numbers span{font-size:13px;line-height:1.27;display:block;margin-top:4px}
 #numbers strong{font-size:25px}
 #metrics{gap:10px 15px}
 #metrics b{font-size:18px}#metrics span{font-size:12px}
 #tabs{gap:4px}#tabs button{font-size:12px}
 #explain,#explain2,#desc,#seed{font-size:14px}
 nav{font-size:14px}
 table{font-size:13px;line-height:1.32}th,td{padding:6px 4px;overflow-wrap:anywhere}
 th{font-size:12px}
 #rankings button{font-size:13px}
 button{font-size:14px}
 .scrub{gap:4px}#play{width:auto}
 #cursor{min-width:48px}#next{padding-inline:6px}
 .scrub button{padding-inline:7px}.scrub output{font-size:13px;min-width:51px}
}
@media(prefers-reduced-motion:reduce){*{scroll-behavior:auto!important}}
</style></head>
<body><main>
<header><div class="brand" id="brand">Inside the battle</div><nav><a href="/">Play</a><a href="/live">Build progress</a><a href="/actors.bin" download>Weights</a><a href="/networks.json" download>Layout</a></nav></header>
<div id="hero"><div><h1>What changed the battle?</h1><p>Turn off one trained ParticleGAN network and watch the same army face the same field. These comparisons run in isolation. Your campaign stays untouched.</p>
<button type="button" id="seeTurn" hidden>▶ Watch a battle turn</button></div><div id="faces"></div></div>
<div id="loading" role="status">Loading the published study…</div>
<div id="content" hidden>
<div id="numbers"><div><strong id="total"></strong><span>trained networks</span></div><div><strong id="effects"></strong><span>field models that changed play</span></div><div><strong id="flips"></strong><span>field models that flipped a win</span></div></div>
<details id="teams">
<summary>Do trained tactics help? Compare both armies</summary>
<div id="survey" hidden>
<div class="label">Published edition · 2,700 starts · 10,800 games</div>
<div id="groupTabs" role="group" aria-label="Compare by scenario">
<button>All</button><button>Scenario 1</button><button>Scenario 2</button><button>Scenario 3</button></div>
<p id="surveyHead" aria-live="polite"></p>
<table aria-label="Outcome of linked tactics tests"><thead><tr><th>Tactics</th><th>Your wins</th><th>Parties</th><th>Deaths</th></tr></thead>
<tbody id="surveyRows"></tbody></table>
<p id="surveyTrade" class="legend"></p>
<p class="legend">Each scenario starts 900 fresh parties. Each start plays four ways with the same equipment, terrain, physical rules and opening. Parties count distinct combinations of final HP, troop counts and deaths. Deaths count fallen allied officers across every start in the row.</p>
</div>
<details id="individual" hidden>
<summary>Which models changed the winner?</summary>
<div class="label">One network at a time · 89,100 additional games</div>
<div id="rankTabs" role="group" aria-label="Individual models by scenario"></div>
<p id="rankHead" role="status"></p>
<p class="legend">Select a model to watch an example from the separate replay study. Each row compares all models active with just this one disabled. Gained and lost count your wins with it active, even on enemy rows. The effects overlap.</p>
<table aria-label="Changed winners by individual network"><thead><tr><th>Model</th><th>Flips</th><th>Gained</th><th>Lost</th></tr></thead><tbody id="rankRows"></tbody></table>
</details>
<div class="line"><h3>Play 54 boards four ways</h3><button id="trialButton">Run the comparison</button></div>
<p class="legend">Each army uses 16 tactical networks. Switch a side off to set its tactical scores to zero. All four trials share the same terrain, physics, flight model, starting equipment and Gold.</p>
<progress hidden id="trialProgress" max="54" value="0" aria-label="Matched starts played"></progress>
<p id="trialStatus" role="status">This runs here in your browser. No saved games or credits are used.</p>
<div id="impactSheet" hidden>
<h3>Your party’s results</h3>
<table><thead><tr><th>Tactics</th><th>Wins</th><th>Survivors</th><th>Parties</th></tr></thead><tbody id="impactRows"></tbody></table>
<p class="legend">Survivors are averaged across the set. Different HP, troop counts or deaths make a distinct final party.</p>
<p id="allyDelta"></p><p id="rivalDelta"></p>
<div id="teamShots" class="links" aria-label="Replay a matched board"></div>
</div>
</details>
<details id="training" hidden>
<summary>How did these armies train?</summary>
<p id="plays"></p>
<p id="cohort"></p>
<h3>What made it into play</h3>
<div id="origins"></div>
<p id="candidates"></p>
<h3>How many games did your party win?</h3>
<p id="rule"></p>
<table><thead><tr><th>Your victories</th><th>First set</th><th>Second set</th></tr></thead><tbody id="trainingRows"></tbody></table>
<p id="fitReading"></p>
<p class="fine">These were selection matches, before final prices and difficulty. Use <a href="#teams" id="tryTrained">Compare both armies</a> to test a new set on the published game. Terrain, legal moves, the clock and impact physics stay in force throughout.</p>
</details>
<div id="controls"><div id="tabs" role="group" aria-label="Network family"></div><select id="model" aria-label="Pick one trained network"></select></div>
<section class="study">
<div class="top"><div><div class="label" id="band"></div><h2 id="name"></h2></div><button id="nextModel">Next network →</button></div>
<p id="desc"></p>
<aside id="singleStudy" hidden><span id="singleScore"></span> <a href="#impact" id="seeRank">Compare all 33</a></aside>
<div id="metrics"></div><p id="explain"></p>
<section id="pair" hidden>
<div id="shortCut">
<img id="cutSide" alt="" hidden>
<div class="line"><div class="label" id="cutLabel">Turning point</div>
<div id="cutLinks"><a href="/">Play game</a><button type="button" id="closeCut">Explore model</button></div></div>
<h2 id="cutTitle" aria-live="polite"></h2>
</div>
<button id="solo">← Back to one network</button>
<div class="line"><h3 id="pairedTitle">One board, two replays</h3><div class="links"><button id="restore">Featured start</button><button id="another">Try a new seed</button></div></div>
<p id="seed"></p>
<div id="effectsView" class="links"><button id="compareArt" hidden>Compare the first volley</button><button id="jump" disabled>First change</button><button id="painted" hidden aria-pressed="false">Show battle art</button></div>
<div id="artCheck" role="status"></div>
<div id="beats" class="links" aria-label="First observed differences" hidden></div>
<div id="moment"></div>
<div class="maps">
<div class="trip"><div class="split"><h3>All models</h3><strong id="on"></strong></div><canvas width="880" height="530" id="first" aria-label="Movement with all models"></canvas><div class="trace" id="trace0"></div></div>
<div class="trip"><div class="split"><h3 id="secondTitle">One disabled</h3><strong id="off"></strong></div><canvas width="880" height="530" id="second" aria-label="Movement without this model"></canvas><div class="trace" id="trace1"></div></div>
</div>
<div class="scrub"><button id="play">Replay</button><input id="cursor" type="range" min="0" max="100" value="100" step="1" aria-label="Seconds into both battles"><output id="time"></output><button id="next">Next hit</button></div>
<p id="summary"></p>
<table><thead><tr><th>Final party</th><th>All models</th><th id="secondColumn">One disabled</th></tr></thead><tbody id="results"></tbody></table>
<details id="decision" hidden>
<summary>Inside the first decision · 64 trained particles</summary>
<div class="line"><h3 id="firstCall"></h3><button id="seeChoice">See this moment</button></div>
<p id="replayMix"></p>
<div class="picker"><label id="sampling" for="particle">Recorded decision</label><input id="particle" type="range" min="1" max="64" step="1" aria-label="Particle at this decision"><output id="particleId" for="particle"></output>
<button id="resetParticle">Use recorded particle</button></div>
<table aria-label="Policy scores"><thead><tr><th></th><th>Team</th><th>Unit</th><th>Share</th><th>Mix</th><th>Off</th></tr></thead><tbody id="decisions"></tbody></table>
<p class="fine">Each row is one of four scores from −1 to +1. The game uses them to weigh legal actions. Mix shows the combined score. Off shows the same inputs with the selected network disabled. Slide through 64 alternatives for this instant. The two replays stay fixed.</p>
</details>
<p id="explain2">Moments show the earliest difference per category. Contacts use the exact simulation tick. The party and positions are sampled five times a second and on phase changes. Blue circles follow your numbered officers. Coral diamonds track opposing officers. Lines trace real hex visits. Darker hexes cost more to cross. Charts show movement and contact in the compiled game. All squads act autonomously.</p>
</section>
<section id="clips" hidden><video controls playsinline preload="none"></video><div><h3 id="clipTitle"></h3><p id="clipDetail"></p><a id="direct">Open film</a></div></section>
<section id="accuracy" hidden>
<div id="outlooks"><div class="line"><h3>Can it see the outcome?</h3><button id="predictAgain">Try a new start</button></div>
<p id="caseSeed"></p><p id="predictionState" role="status"></p>
<div id="forecastGrid" hidden>
<table><thead><tr><th>First clash report</th><th>Predicted finish</th><th>Actual finish</th></tr></thead><tbody id="forecastRows"></tbody></table>
<button id="reveal">Finish this scenario</button>
<p class="fine">A new party takes the default route with no purchases or further orders. Each estimate averages 64 learned samples. We round HP and troops to whole numbers. The independent tests below show how reliable these estimates are across many scenarios.</p>
</div></div><h3>Prediction error</h3><p id="study"></p><table><thead><tr><th>Metric</th><th>Trained model</th><th>Training average</th></tr></thead><tbody id="scores"></tbody></table></section>
<p id="modelHash"></p>
</section>
<details id="rankings"><summary>Compare all 33 field models</summary><p id="leader">The same starts are replayed for each model. Counts can overlap. Select a row to see the result.</p><table><thead><tr><th>Model</th><th>Routes</th><th>Hits</th><th>Party</th><th>Win flips</th></tr></thead><tbody id="ranks"></tbody></table></details>
<section id="secondary"><h3>How to read this experiment</h3>
<p>Four team policies learn from self-play in the same Odin simulation you play. Each turn, a commander or escort reads six inputs about the field. A learned gate decides how much to trust the team policy and how much to trust the specialist in each of four decisions. The game enforces legal movement and physical contact.</p>
<p>The lab zeros the chosen model’s weights and latent particles in a separate copy of memory. Everything else stays in place. Removing a gate gives equal weight to both policies. Removing terrain changes the battlefield itself. Removing a forecast changes the advice you see. It never gets to spend your Gold.</p>
<p>Changed outcomes measure influence. An individual change may help or hurt. A quiet model may matter on other maps, builds or seeds. The featured example favors an outcome change, then a different loss or route. Use a new seed to test an unscreened start.</p>
</section>
<div id="foot" class="links"><a href="/">Return to the game</a><a href="/study.json" download>Download study</a></div>
</div></main>
<script type="module">

const $=id=>document.getElementById(id),set=(id,s)=>$(id).textContent=s;
// A preview serves only verified team offsets. Published measurements
// remain tied to the final weights and executable.
const roster=/*playtest*/null,prefix=roster?location.pathname.slice(0,-8):'/';
const grab=async(url,hash)=>{
 const opts={cache:'no-store'};
 if(hash){
  if(!/^[0-9a-f]{64}$/.test(hash))throw Error('Missing fingerprint');
  opts.integrity='sha256-'+btoa(String.fromCharCode(...hash.match(/../g).map(x=>parseInt(x,16))));
 }
 const r=await fetch(prefix+url,opts);if(!r.ok)throw Error('Missing file '+url);return r
};
const labels={ally_map:'Your side • March',enemy_map:'Enemy • March',ally_battle:'Your side • Combat',enemy_battle:'Enemy • Combat',
 terrain:'Terrain',flight:'Flight',director:'Camera',objective:'Objective outlook'};
const categories=['Allies','Enemies','Teams','World','Outlook'];
let doc,meta,manifest,module,pack,all,picked,pair=[],reset,layout=0,animation=0,serial=0,scale=1,selected=0;
function explain(m,i){
 const key=m.name,d=doc.models[key];
 let title=labels[key],label='',category=2,desc='';
 if(i===4){
  category=3;desc='A trained terrain generator samples three spatial fields. The campaign uses them to shape the cost and availability of real routes.';
 }else if(i===5||i===6){
  category=3;desc=i===5?'The flight network bends physical trajectories and sets the speed, radius and energy of a shot.':'The director learns how to track subjects, frame an impact and release a shot without losing either actor.';
 }else if(i>=35){
  category=4;
  if(i>35)title=doc.actors[i-36]+' • Outlook';
  desc=i===35?'This network estimates the objective from a simulated clash report. It can influence a player’s decision, never the outcome directly.':
   'One network for this commander estimates remaining health, followers and survival at the end of the scenario. Each estimate averages all 64 latent samples.';
 }else if(i>=31){
  title=labels[key.slice(5)]+' gate';desc='A gate reads the same board as the team and specialist. It learns which one to favor for each of four action scores. With this network removed, the two policies count equally.';
 }else if(i>=7){
  const [side,task,id]=key.split('_'),hero=side==='ally'?doc.actors[+id-1]:'Enemy role '+id;
  category=side==='ally'?0:1;
  title=hero+' • '+({march:'March',commander:'Combat',escort:'Troops'})[task];
  desc=({march:'This officer’s map policy scores competing approaches to the objective. A change of route can decide who meets the enemy first.',
    commander:'This officer’s combat policy ranks physical actions under pressure. Its choices combine with the team’s policy at each decision.',
    escort:'These soldiers have their own combat policy. An altered target, timing or interception can put a different officer in danger.'})[task];
 }else{
  desc='The shared team policy learns from successful '+(i<2?'marches':'fights')+'. Each individual also has a specialist. The learned gate mixes their suggestions for each decision.';
 }
 return {title,category,desc,model:m,index:i,...d}
}
function line(parent,values,attr){
 const tr=document.createElement('tr');
 if(attr)tr.className=attr;
 for(const v of values){
  const td=document.createElement('td');
  if(v instanceof HTMLElement)td.append(v);else td.textContent=v;
  tr.append(td)
 }
 parent.append(tr)
}
function bar(value,title,total){
 const wrap=document.createElement('div'),big=document.createElement('b'),detail=document.createElement('span');
 wrap.className='bar';big.textContent=value.toLocaleString('en');detail.textContent=title;
 wrap.append(big,detail);
 if(total){
  const bg=document.createElement('div'),fill=document.createElement('i');
  bg.className='track';fill.style.width=100*value/total+'%';bg.append(fill);wrap.append(bg)
 }
 $('metrics').append(wrap)
}
const followers=n=>n===1?'1 troop':n+' troops';
const conditionLabel=h=>h[2]?'Fallen':h[0]<=0?'Withdrew · 0 HP':h[0]+' HP';
const partyLabel=h=>h[2]?'Fallen':conditionLabel(h)+' · '+followers(h[1]);
let forecastStart={seed:17,mission:0,formation:0,layout:0},prediction,trialSerial=0;
function predictionSnapshot(m,q){
 const v=Array.from(new Float32Array(m.memory.buffer,m.studio_outlook(),52).subarray(32));
 if(!v.every(Number.isFinite))throw Error('Invalid prediction');
 const current=[27,34,41,48].map(ix=>Array.from(q.subarray(ix,ix+3)));
 const turn=q[8];
 // Leave the instance at the report. No future state exists here until
 // the viewer explicitly reveals the outcome.
 function finish(){
  for(let t=0;t<18000;t++){
   m.studio_step(1,0);
   const end=new Int32Array(m.memory.buffer,m.studio_info(),51);
   if(end[0]===5)return {ally:end[21]>0,party:[27,34,41,48].map(ix=>Array.from(end.subarray(ix,ix+3)))}
  }
  throw Error('The scenario did not end')
 }
 return {v,current,turn,finish}
}
function renderPrediction(){
 const p=prediction,index=picked.index-35;
 const pct=x=>x<-.98?'<1%':x>.98?'>99%':Math.round((x+1)*50)+'%';
 const party=partyLabel;
 const show=p.result;
 const {seed,mission,formation}=forecastStart;
 set('caseSeed','Seed '+seed+'  ·  Scenario '+(mission+1)+'  ·  Formation '+(formation+1)+'  ·  Turn '+p.turn);
 const body=$('forecastRows');body.replaceChildren();
 line(body,['Objective',pct(p.v[0])+' win estimate',show?(show.ally?'Victory':'Defeat'):'Pending'],index===0?'changed':'');
 for(let i=0;i<4;i++){
  const j=4*(i+1),h=p.current[i];
  const card=document.createElement('div');card.className='mini';
  const name=document.createElement('span');name.textContent=doc.actors[i];
  const detail=document.createElement('small');detail.textContent=party(h);
  card.append(name,detail);
  const projection=Math.round((p.v[j]+1)*10)+' HP · '+followers(Math.round((p.v[j+1]+1)*4))+' · '+pct(p.v[j+2])+' survival';
  line(body,[card,projection,show?party(show.party[i]):'Pending'],index===i+1?'changed':'')
 }
 $('reveal').disabled=!!show;
 set('reveal',show?'Result revealed':'Finish this scenario');
 set('predictionState',show?'The same battle just ran to the end. Compare the estimates with the final column.':'Paused after the first clash. The five forecasts are locked in. Finish the scenario to see how they do.');
 $('forecastGrid').hidden=false
}
async function predict(reseed=false){
 const id=++trialSerial,key=serial;
 if(reseed){
  prediction=null;
  const values=crypto.getRandomValues(new Uint32Array(3));
  forecastStart={seed:1+values[0]%945000000,mission:values[1]%3,formation:values[2]%3,layout:0}
 }
 $('forecastGrid').hidden=true;
 set('predictionState','Playing to the first report…');
 set('caseSeed','');
 try{
  if(!engineReady)engineReady=loadEngine();
  await engineReady;
  if(id!==trialSerial||serial!==key)return;
  if(!prediction)prediction=simulate(forecastStart,false,true);
  if(!prediction?.finish){prediction=null;set('predictionState','This scenario ended without a clash. Choose a new start.');return}
  renderPrediction()
 }catch(e){
  if(id!==trialSerial||serial!==key)return;
  prediction=null;set('predictionState','Prediction unavailable. Refresh to check the current release.')
 }
}
function finishPrediction(){
 const sample=prediction;
 if(!sample||sample.result||picked.index<35)return;
 try{sample.result=sample.finish();sample.finish=()=>sample.result;renderPrediction()}
 catch(e){set('predictionState','This scenario could not finish. Try another start.')}
}


function metricDisplay(m){
 const avg=m.constant,score=m.validation;
 const names={hp_mae:'HP • mean absolute error',troop_mae:'Troops • mean absolute error',survival_brier:'Survival • Brier score',brier:'Objective • Brier score'};
 $('scores').replaceChildren();
 for(const [id,v] of Object.entries(score))line($('scores'),[names[id],v,avg[id]],v<avg[id]?'changed':'');
 for(const [group,title] of [['base','Starting classes'],['promoted','After promotion']]){
  const stats=m.by_class?.[group];if(!stats)continue;
  for(const [id,v] of Object.entries(stats.validation)){
   const metric=id==='brier'?'Brier':id==='hp_mae'?'HP error':id==='troop_mae'?'Troop error':'Survival Brier';
   line($('scores'),[title+' ('+stats.rows+') · '+metric,v,stats.constant[id]],v<stats.constant[id]?'changed':'')
  }
 }
 set('study','Lower is better. Each row compares the model with a constant prediction from the training set. A Brier score is the mean squared error of a probability against a yes or no outcome. Highlighted rows beat the constant.');
 bar(doc.training,'training reports');bar(doc.holdout,'unseen reports');bar(m.changed,'changed projections',m.views);bar(m.views,'paired previews');
 set('explain','The model only receives the state at the report. The lab records what actually happened at the end of that scenario. Entire seeds are held out of training.'+(doc.advanced?' The test included '+doc.advanced+' parties after an earned class change, including '+doc.mastered+' with a mastery.':'') )
}
function configure(category,index){
 const list=all.filter(m=>m.category===category);
 const pick=list.find(m=>m.index===index)||list.slice().sort((a,b)=>(b.result-a.result)||(b.any-a.any))[0];
 const options=$('model');options.replaceChildren();
 for(const m of list){options.append(new Option(m.title,m.index))}
 [...$('tabs').children].forEach((b,k)=>b.setAttribute('aria-pressed',String(category===k)));
 options.value=String(pick.index);
 choose(pick)
}
// Short, reproducible examples from the same held-out starts as the study.
// Only the model name is shareable. A link cannot supply a seed, branch,
// file path, outcome, sample interval or instructions to the simulator.
let turns=[],cut=null;
function playerSwings(m){
 if(!Number.isInteger(m.gained)||!Number.isInteger(m.lost)||m.gained+m.lost!==m.result)return '';
 return 'Activating it gained your party '+m.gained+' '+(m.gained===1?'win':'wins')+' and cost it '+m.lost+'. '
}
function turningList(fields){
 const changes=fields.filter(m=>m.example&&m.example.full.ally!==m.example.without.ally);
 const score=m=>{
  const a=m.example.full,b=m.example.without;
  const hero=a.party.some((h,i)=>!!h[2]!==!!b.party[i][2]);
  return 8*Number(hero)+4*Number(m.category===0)+2*Number(m.category===1)+m.result/doc.starts
 };
 const pool=changes.sort((a,b)=>score(b)-score(a)),result=[];
 let favor=true;
 while(pool.length){
  const i=pool.findIndex(m=>!!m.example.full.ally===favor);
  result.push(...pool.splice(Math.max(0,i),1));favor=!favor
 }
 return result
}
function showTurn(m){
 if(!m||cut?.busy||$('painted').disabled)return;
 stop();
 cut={m,busy:true};
 document.body.setAttribute('data-cut','');document.body.removeAttribute('data-ready');
 $('next').disabled=true;set('next','Next example');
 $('cursor').min='0';$('cursor').setAttribute('aria-label','Moment in this short replay');
 $('cutSide').hidden=true;
 set('cutTitle','Checking both endings…');set('cutLabel','Turning point  /  '+m.title);
 configure(m.category,m.index);
 scrollTo(0,0)
}
function leaveTurn(){
 if(!cut)return;
 const m=cut.m;
 cut=null;stop();serial++;
 document.body.removeAttribute('data-cut');document.body.removeAttribute('data-ready');
 $('next').disabled=false;set('next','Next hit');
 set('secondTitle','One disabled');$('cursor').min='0';$('cursor').setAttribute('aria-label','Seconds into both battles');
 configure(m.category,m.index);$('controls').scrollIntoView({block:'start'})
}
async function cutReplay(id){
 const {m}=cut;
 if(!movieMode&&!$('painted').hidden)await illustration();
 if(!cut||id!==serial)return;
 const [full,removed]=pair;
 const flip=full.ally?'Victory with the model':'Defeat with the model';
 const without=full.ally?'defeat':'victory';
 // Focus on an officer whose absence lasts to the end on just one side.
 // Temporary HP changes alone must never be captioned as a saved life.
 const lost=full.party.findIndex((h,i)=>!!h[2]!==!!removed.party[i][2]);
 let point;
 if(lost>=0){
  const victim=full.party[lost][2]?full:removed;
  point=victim.samples.find(s=>s.party[lost][2])?.tick
 }
 if(point===undefined)point=(marks.find(a=>a.kind==='Hit')||marks.find(a=>a.kind==='Party')||marks[0])?.tick;
 const center=point??full.contacts[0]?.tick??0;
 const end=Math.min(Math.max(full.tick,removed.tick),center+72);
 const begin=Math.max(0,end-150);
 const name=doc.actors[lost];
 const portrait=$('cutSide'),face=meta.images[lost+1];
 portrait.hidden=lost<0||!face;
 if(!portrait.hidden){portrait.src=prefix+face;portrait.alt=name}
 const title=lost>=0?name+' falls only '+(full.party[lost][2]?'with this model active':'when this model is off'):flip+' · '+without+' without it';
 set('cutTitle',title);
 set('cutLabel','Turning point  /  '+m.title);
 set('secondTitle',m.title+' off');
 set('summary',flip+', '+without+' without it. This example was selected for a reversal. Switching this network off changed the winner in '+m.result+' of '+doc.starts+' matched starts. '+playerSwings(m)+'Same starting conditions and clock. '+(movieMode?'':'Showing paths. ')+$('seed').textContent);
 $('cursor').min=String(begin);$('cursor').max=String(end);
 $('next').disabled=turns.length<2;
 const still=matchMedia('(prefers-reduced-motion: reduce)').matches;
 display(still?Math.min(end,center+3):begin);stop();
 document.body.setAttribute('data-ready','');
 cut.busy=false;
 if(!still)start()
}
function choose(m){
 stop();pair=[];serial++;picked=m;singleResult(m);
 document.body.removeAttribute('data-teams');
 set('secondTitle','One disabled');set('secondColumn','One disabled');set('restore','Featured start');
 $('second').setAttribute('aria-label','Movement without this model');
 const hash='#'+(cut?'turning-point/':'')+m.model.name;
 if(location.hash!==hash)history.replaceState(null,'',hash);
 $('pair').hidden=m.routes===undefined&&!m.pixels;
 $('compareArt').hidden=!m.pixels||$('painted').hidden;
 set('artCheck','');
 set('pairedTitle',m.pixels?'Compare the same shot':'One board, two replays');
 $('jump').hidden=!!m.pixels;
 $('clips').hidden=!m.pixels;
 $('accuracy').hidden=!m.validation;
 $('clips').querySelector('video').pause();
 set('name',m.title);set('band','ParticleGAN   /   '+categories[m.category]+'   /   '+(m.index+1)+' of 40');
 set('desc',m.desc);set('modelHash',m.model.name+'  ·  '+m.bytes.toLocaleString('en')+' bytes  ·  64 particles  ·  SHA-256  '+m.sha256);
 $('metrics').replaceChildren();
 if(m.validation){metricDisplay(m);predict();return}
 if(m.pixels){
  const camera=m.index===6;
  bar(m.pixels.desktop,'desktop pixels');bar(m.pixels.phone,'phone pixels');
  set('explain','Largest observed change in a matched frame when the generator was removed. The screen sizes differ.');
  const film=camera?'/director.mp4':'/watch.mp4';
  $('clips').querySelector('video').src=film;$('direct').href=film;
  set('clipTitle',camera?'Learned and fixed framing':'Flight in the field');
  set('clipDetail',camera?'Watch two views of the same actions and compare the position of the fighters. The upper view follows the trained director.':'Watch for the paths of the volleys and spells. This film shows the actual campaign. Pixel counts above come from the individual frame test.');
  reset={seed:17,mission:0,formation:0,layout:0};
  run(reset,false);return
 }
 for(const [name,n] of [['changed routes',m.routes],['changed hit sequences',m.contacts],['changed parties',m.party],['win flips',m.result]])bar(n,name,doc.starts);
 set('explain',playerSwings(m)+m.uses.toLocaleString('en')+' calls across '+m.starts+' of '+doc.starts+' starts. '+m.any+' of '+doc.starts+' starts changed a route, hit sequence, timing, party, clash count or result. Party includes Gold, HP, deaths and troops.');
 reset=m.example||{seed:17,mission:0,formation:0,layout:0};
 run(reset,!!m.example)
}
async function loadEngine(){
 const files=await Promise.all([grab('game.wasm',meta.binary),grab('actors.bin',meta.models)]);
 const [a,b]=await Promise.all(files.map(v=>v.arrayBuffer()));
 if(b.byteLength!==manifest.bytes)throw Error('Model layout');
 pack=new Uint8Array(b);module=await WebAssembly.compile(a)
}
let engineReady;
// Run each board four times. Only the 16 tactical policies for each
// neutral side are replaced with zeros. Reuse one WASM instance per side.
function comparisonMachine(onContact){
 const env={};
 for(const item of WebAssembly.Module.imports(module)){
  const key=item.name,base=key.endsWith('f')?key.slice(0,-1):key;
  if(item.module!=='env'||item.kind!=='function')throw Error('Unexpected imports');
  if(key==='host_contact')env[key]=onContact;
  else if(key.startsWith('host_'))env[key]=()=>{};
  else if(base==='fmod')env[key]=(x,y)=>x%y;
  else env[key]=base==='fabs'?Math.abs:Math[base]
 }
 return new WebAssembly.Instance(module,{env}).exports
}
function removeModels(buffer,specs){
 for(const {offset,bytes} of specs)buffer.fill(0,offset,offset+bytes)
}
function startSquad(specs){
 const m=comparisonMachine(()=>{});
 const weights=new Uint8Array(m.memory.buffer,m.studio_bundle(),m.studio_size());
 weights.set(pack);removeModels(weights,specs);
 function act(code){if(!m.studio_input(code,0,0,0))throw Error('Deployment changed')}
 return opening=>{
  m.studio_boot(opening.seed,opening.mission,0,0);
  for(let f=0;f<opening.formation;f++)act(2);
  if(opening.layout)act(opening.layout);
  act(1);
  for(let t=0,steps=0;t<128&&steps<=18000;t++){
   const q=new Int32Array(m.memory.buffer,m.studio_info(),51);
   if(q[0]===5){
    const party=[27,34,41,48].map(i=>Array.from(q.subarray(i,i+3)));
    return {party,ally:Math.max(0,q[21]),won:q[5],lost:q[6],cp:q[7]}
   }
   steps+=m.studio_until(q[0]===3?1800:3600)
  }
  throw Error('A scenario did not finish')
 }
}
let individualReport=null;
function openRanking(){
 if(!individualReport)return;
 $('teams').open=true;$('individual').open=true;
 history.replaceState(null,'','#impact');
 $('individual').scrollIntoView({block:'start'})
}
function singleResult(m){
 const info=individualReport?.get(m.index);
 $('singleStudy').hidden=!info;
 if(!info)return;
 const [wins,losses,different]=info[0];
 set('singleScore','Across 2,700 matched starts, this model changed the winner '+(wins+losses).toLocaleString('en')+
  ' times. With it on, your army gained '+wins+' wins and lost '+losses+'. The final party changed on '+
  different.toLocaleString('en')+' starts. The replay study below uses a smaller, separate sample.');
 for(const b of $('rankRows').querySelectorAll('button'))b.setAttribute('aria-current',String(+b.dataset.index===m.index))
}
function showRanking(cells){
 const roles=all.filter(m=>m.index<=4||m.index>=7&&m.index<35);
 if(!Array.isArray(cells)||cells.length!==33||roles.length!==33)return;
 individualReport=new Map();
 roles.forEach((m,i)=>{
  const row=cells[i],sum=[0,1,2].map(j=>row.reduce((n,group)=>n+group[j],0));
  individualReport.set(m.index,[sum,...row])
 });
 const switches=Array.from($('groupTabs').children,b=>{
  const btn=document.createElement('button');btn.textContent=b.textContent;$('rankTabs').append(btn);return btn
 });
 const update=i=>{
  const rows=roles.map(m=>{
    const [plus,minus]=individualReport.get(m.index)[i];
    return {m,plus,minus,flips:plus+minus}
  }).sort((a,b)=>b.flips-a.flips||a.m.index-b.m.index);
  switches.forEach((b,k)=>b.setAttribute('aria-pressed',String(k===i)));
  const hits=rows.filter(row=>row.flips).length;
  set('rankHead',hits+' of 33 models changed the winner on at least one of '+(i?'900':'2,700')+' starts.');
  const body=$('rankRows');body.replaceChildren();
  for(const {m,flips,plus,minus} of rows){
   const b=document.createElement('button');b.textContent=m.title;b.dataset.index=m.index;
   b.setAttribute('aria-current',String(m.index===picked?.index));
   b.onclick=()=>{configure(m.category,m.index);$('model').focus({preventScroll:true});$('controls').scrollIntoView({block:'start'})};
   line(body,[b,flips,plus,minus])
  }
 };
 switches.forEach((b,i)=>b.onclick=()=>update(i));
 $('seeRank').onclick=e=>{e.preventDefault();openRanking()};
 update(0);$('individual').hidden=false
}
function showSurvey(d){
 if(!d||d.bundle!==meta.models||d.binary!==meta.binary||roster)return;
 const tabs=Array.from($('groupTabs').children);
 function selectGroup(i){
  const results=d.groups[i],n=i?900:2700;
  const count=value=>value.toLocaleString('en');
  const {trained:a,ally_off:b,enemy_off:e}=results;
  tabs.forEach((btn,j)=>btn.setAttribute('aria-pressed',String(i===j)));
  $('surveyRows').replaceChildren();
  for(const [key,name] of [['trained','All trained'],['ally_off','Allies off'],['enemy_off','Enemies off'],['both_off','Both off']]){
    const row=results[key],wins=document.createElement('span');
    wins.className='count';wins.style.setProperty('--score',100*row.wins/n+'%');
    wins.textContent=count(row.wins)+' / '+count(n);
    line($('surveyRows'),[name,wins,count(row.parties),count(row.deaths)])
  }
  const delta=a.wins-b.wins,points=Math.abs(100*delta/n).toFixed(1);
  set('surveyHead',delta?'Your army won '+count(Math.abs(delta))+' '+(delta>0?'more':'fewer')+' games with its tactics active ('+points+' percentage points).':'Your army won the same number of games with its tactics on and off.');
  set('surveyTrade','Your tactics turned '+count(b.gained)+' defeats into wins and '+count(b.lost)+' wins into defeats. Enemy tactics turned '+count(e.lost)+' of your wins into defeats and '+count(e.gained)+' defeats into wins.')
 }
 tabs.forEach((btn,i)=>btn.onclick=()=>selectGroup(i));
 selectGroup(0);$('survey').hidden=false;
 showRanking(d.individual)
}
function showTraining(d){
 if(!d||d.sets?.length!==2)return;
 $('training').hidden=false;
 set('plays','The studio ran '+d.starts+' starts in self-play, '+d.equipped+' with equipment purchases. The armies fought '+d.fights+' clashes across those starts.');
 set('cohort','The lab recorded '+d.decisions.toLocaleString('en')+' tactical decisions in total, including '+d.after_promotion.toLocaleString('en')+' after '+d.parties+' parties earned promotions and paid for them in Gold. It ranked plays separately for each side. ParticleGAN trained on decisions from the stronger runs.');
 for(const [side,name] of [['allies','Allies'],['enemies','Rivals'],['field','Terrain']]){
  const tile=document.createElement('div'),role=document.createElement('span'),value=document.createElement('b');
  role.textContent=name+' · '+(side==='field'?'1':'16');
  value.textContent={previous:'Retained',new:'New fit',same:'Unchanged'}[d.teams[side]];
  if(d.teams[side]==='new')tile.setAttribute('data-new','');
  tile.append(role,value);$('origins').append(tile)
 }
 set('candidates','The game tested '+d.combinations+' combinations of existing and newly trained networks for both sides and the field. '+d.compared+' advanced to the paired tests. The lab verified these choices against the published weights.');
 set('rule','Each set replayed '+d.paired_starts+' starts three ways. Read down a column. Stronger allied tactics raise your win count. Stronger rivals lower it.');
 const [a,b]=d.sets;
 for(const [id,label] of [['trained','Both active'],['ally_off','Allies off'],['enemy_off','Rivals off']])
  line($('trainingRows'),[label,a[id]??'Incomplete',b[id]??'Incomplete'],id==='trained'?'changed':'');
 const helps=v=>v.ally_off!=null&&v.enemy_off!=null&&v.ally_off<v.trained&&v.trained<v.enemy_off;
 const result=d.sets.every(helps)?'Both armies won more with their own training in both sets.':'The tests did not establish a consistent advantage for both sides.';
 set('fitReading',result+(d.switched?' This broke a close balance tie.':' The best balance score held.'));
 $('tryTrained').onclick=e=>{
  e.preventDefault();$('teams').open=true;history.replaceState(null,'','#teams');$('teams').scrollIntoView({block:'start'})
 }
}
function teamProfiles(){
 const side=name=>all.filter(a=>(a.index<4||a.index>=7&&a.index<35)&&a.model.name.includes(name)).map(a=>a.model);
 const allies=side('ally_'),enemies=side('enemy_');
 if(allies.length!==16||enemies.length!==16)throw Error('Expected 16 tactical policies per side');
 return [['All trained',[]],['Allies off',allies],['Enemies off',enemies],['Both off',[...allies,...enemies]]].map(([title,disabled])=>({
  title,disabled,play:startSquad(disabled),wins:0,survived:0,ends:new Set(),onlyWith:0,onlyOff:0
 }))
}
function newBoard(x,i){
 return {seed:10001+x%940000000,mission:i%3,formation:Math.floor(i/3)%3,layout:[0,3,4][Math.floor(i/9)%3]}
}
function tally(profiles,opening){
 const rows=profiles.map(p=>p.play(opening));
 const full=rows[0];
 profiles.forEach((profile,i)=>{
  const without=rows[i];
  profile.wins+=without.ally;
  profile.ends.add(JSON.stringify(without.party));
  profile.survived+=without.party.filter(h=>!h[2]).length;
  if(i===0)return;
  const diff=full.ally-without.ally;
  if(diff>0)profile.onlyWith++;
  if(diff<0)profile.onlyOff++;
  // Pick the first changed outcome. When none changes show the first
  // different party, or the first board if parties also stay the same.
  const rank=diff!==0?2:JSON.stringify(full.party)!==JSON.stringify(without.party)?1:0;
  if(!profile.example||rank>profile.rank){
   profile.rank=rank;
   profile.example={...opening,full,without,disabled:profile.disabled,title:profile.title}
  }
 })
}
let batchSeed;
function showBatch(profiles,n){
 $('impactRows').replaceChildren();
 $('teamShots').replaceChildren();
 for(const p of profiles){
  const wins=document.createElement('span');
  wins.className='count';wins.style.setProperty('--score',100*p.wins/n+'%');wins.textContent=p.wins+' / '+n;
  line($('impactRows'),[p.title,wins,(p.survived/n).toFixed(2),p.ends.size],p.disabled.length===0?'changed':'');
  if(!p.example)continue;
  const tile=document.createElement('button');
  tile.textContent=p.title+' · '+(p.rank===2?'First win flip':p.rank===1?'First party change':'First start');
  tile.onclick=()=>teamReplay(p.example);
  $('teamShots').append(tile)
 }
 const [,a,e]=profiles;
 set('allyDelta','Your tactics turned '+a.onlyWith+' defeats into wins and '+a.onlyOff+' wins into defeats.');
 set('rivalDelta','Enemy tactics turned '+e.onlyOff+' of your wins into defeats and '+e.onlyWith+' defeats into wins.');
 $('impactSheet').hidden=false
}
async function fightTeams(){
 const btn=$('trialButton');if(btn.disabled)return;
 stop();btn.disabled=true;
 const total=54;
 $('impactSheet').hidden=true;
 if(document.body.hasAttribute('data-teams')){
  if(roster){pair=[];serial++;document.body.removeAttribute('data-teams')}
  else choose(picked)
 }
 $('trialProgress').hidden=false;$('trialProgress').value=0;
 try{
  if(!engineReady)engineReady=loadEngine();
  await engineReady;
  const teams=teamProfiles();
  batchSeed=batchSeed===undefined?501221961:crypto.getRandomValues(new Uint32Array(1))[0];
  let key=batchSeed,prev=performance.now();
  set('trialStatus','Playing fresh parties on the same '+total+' boards…');
  for(let i=0;i<total;i++){
   key=(Math.imul(key,1664525)+1013904223)>>>0;
   tally(teams,newBoard(key,i));
   if(performance.now()-prev>16){
    $('trialProgress').value=i+1;
    await new Promise(resolve=>requestAnimationFrame(resolve));
    prev=performance.now()
   }
  }
  showBatch(teams,total);
  set('trialStatus','216 scenarios complete   ·   54 matched starts   ·   Set '+batchSeed);
  btn.textContent='Try 54 new starts'
 }catch(e){set('trialStatus','Comparison stopped. '+e.message+'. No partial results shown.')}
 finally{btn.disabled=false;$('trialProgress').hidden=true}
}
function teamReplay(opening){
 $('clips').querySelector('video').pause();
 $('pair').hidden=false;
 $('compareArt').hidden=true;$('jump').hidden=false;
 document.body.setAttribute('data-teams','');
 set('pairedTitle','Whole teams   /   '+opening.title);
 set('secondTitle',opening.title);set('secondColumn',opening.title);
 $('second').setAttribute('aria-label','Movement · '+opening.title);
 set('restore','Trial start');
 reset=opening;run(opening,true);
 $('pair').scrollIntoView({block:'start'})
}


// Record the first use of the selected policy. Trace mode 1 only copies
// observations. The game still chooses every action in the compiled engine.
function watchPolicy(m,id){
 const target=id>=7&&id<31?id-7:-1;
 const group=target<0?(id<4?id:id-31):Math.floor(target/4)-(target>=16?2:0);
 const ptr=m.studio_samples();
 let count=0,found;
 return tick=>{
  if(found)return found;
  const data=new DataView(m.memory.buffer,ptr),end=data.getUint32(group*4,true);
  if(end-count>256)return found={error:true};
  for(;count<end;count++){
   const row=group*256+(count%256),slot=data.getUint32(16+40960+4*row,true);
   if(target>=0&&target!==slot)continue;
   const f=Array.from(new Float32Array(m.memory.buffer,ptr+16+40*row,10));
   return found={tick,group,slot,x:f.slice(0,6),y:f.slice(6)}
  }
 }
}
// Evaluate the recorded observation at all 64 latent indices. Match both
// full and ablated scores before assigning a particle to the actual replay.
function samplesFor(index,inputs){
 const {offset,bytes,hidden,latent,outputs,particles}=all[index].model;
 if(bytes!==2240||hidden!==20||latent!==4||outputs!==4||particles!==64)throw Error('Unknown policy shape');
 const weights=new Float32Array(pack.buffer,pack.byteOffset+offset,bytes/4);
 const hiddenLayer=new Float32Array(20);
 const f=Math.fround,product=(x,y)=>f(x*y),add=(x,y,z)=>f(x+product(y,z));
 // Same operation order as studio_gate in the trusted Odin runtime.
 const squash=v=>{
  const x=.5*Math.max(-8,Math.min(8,v)),y=product(x,x);
  const num=add(135135,y,add(17325,y,f(378+y)));
  const den=add(135135,y,add(62370,y,add(3150,28,y)));
  const t=f(product(x,num)/den);
  return f((2*t)/add(1,t,t))
 };
 function one(p){
  for(let j=0;j<20;j++){
   let a=weights[200+j];
   for(let i=0;i<6;i++)a=add(a,weights[10*j+i],inputs[i]);
   for(let i=0;i<4;i++)a=add(a,weights[10*j+6+i],weights[304+p*4+i]);
   hiddenLayer[j]=Math.max(a,product(f(.2),a))
  }
  return Array.from({length:4},(_,j)=>{
   let a=weights[300+j];
   for(let i=0;i<20;i++)a=add(a,weights[220+20*j+i],hiddenLayer[i]);
   return squash(a)
  })
 }
 return Array.from({length:64},(_,p)=>one(p))
}
function tracePolicy(a,b,disabled){
 if(!a||!b||a.error||b.error||a.tick!==b.tick||a.group!==b.group||a.slot!==b.slot||a.x.some((v,i)=>v!==b.x[i]))return;
 const t=a.group,u=a.slot+7,r=t+31;
 if(![t,u,r].includes(disabled))return;
 const team=samplesFor(t,a.x),unit=samplesFor(u,a.x),gate=samplesFor(r,a.x);
 const close=[],rows=team.map((v,p)=>{
  const scores=v.map((shared,j)=>{
   const f=Math.fround,personal=unit[p][j],share=f(.5+f(f(.4)*gate[p][j]));
   const mix=(a,b,u)=>f(a+f(f(b-a)*u)),mixed=mix(shared,personal,share);
   const off=mix(t===disabled?0:shared,u===disabled?0:personal,r===disabled ? .5 : share);
   return {shared,personal,share,mixed,off}
  });
  if(scores.every((s,j)=>s.mixed===a.y[j]&&s.off===b.y[j]))close.push(p);
  return scores
 });
 if(close.length!==1)return;
 const which=close[0];
 // The featured row always displays the values read from Odin itself.
 rows[which].forEach((s,j)=>{s.mixed=a.y[j];s.off=b.y[j]});
 return {rows,which,off:disabled,index:u,tick:a.tick}
}
function inspectPolicy(data){
 const area=$('decision');
 if(!data){area.hidden=true;return}
 const {which,rows,index,tick,off}=data;
 area.hidden=false;
 set('firstCall',all[index].title+'   /   '+seconds(tick));
 const format=value=>Math.abs(value)<.005?'0.00':value.toFixed(2).replace('-','−');
 function sample(value){
  const actual=value===which;
  $('resetParticle').disabled=actual;
  $('particle').value=String(value+1);
  set('particleId',(value+1)+' / 64');
  set('sampling',actual?'Recorded decision':'Alternative sample');
  $('decisions').replaceChildren();
  rows[value].forEach((row,j)=>{
   const {shared,personal,share,mixed,off:missing}=row;
   const meter=document.createElement('span');
   meter.className='share';meter.textContent=Math.round(100*share)+'%';
   meter.style.setProperty('--ratio',(100*share)+'%');
   line($('decisions'),['ABCD'[j],format(shared),format(personal),meter,format(mixed),format(missing)])
  })
 }
 $('particle').oninput=e=>sample(+e.target.value-1);
 $('resetParticle').onclick=()=>sample(which);
 $('seeChoice').onclick=()=>{seek(tick);$('moment').scrollIntoView({block:'center'})};
 set('replayMix','The first call to '+all[off].title+' used particle '+(which+1)+'. Each score combines the team and unit proposals. The gate gives the unit the share shown in gold. The team gets the rest.');
 sample(which)
}


function simulate(start,off,predictOnly=false){
 const contacts=[],samples=[];
 let tick=0,m;
 m=comparisonMachine((s,t,k,n)=>contacts.push({tick,s,t,k,n}));
 const weights=new Uint8Array(m.memory.buffer,m.studio_bundle(),m.studio_size());
 weights.set(pack);
 if(off)removeModels(weights,start.disabled||[picked.model]);
 const record=!predictOnly&&!start.disabled&&(picked.index<4||picked.index>=7&&picked.index<35);
 m.studio_boot(start.seed,start.mission,record?1:0,0);
 const trace=record?watchPolicy(m,picked.index):null;
 let firstUse;
 function act(code){if(!m.studio_input(code,0,0,0))throw Error('Deployment changed')}
 for(let i=0;i<start.formation;i++)act(2);
 if(start.layout)act(start.layout);
 const terrain=Array.from(new Int32Array(m.memory.buffer,m.studio_grid(),1120));
 act(1);
 const inspect=()=>new Int32Array(m.memory.buffer,m.studio_info(),51);
 const tiles=()=>Array.from({length:9},(_,i)=>m.studio_hex(i+1));
 let points=tiles(),lastPhase=-1;
 for(tick=0;tick<=18000;){
  const q=inspect(),phase=q[0];
  if(trace&&!firstUse)firstUse=trace(tick);
  if(predictOnly&&phase===4)return predictionSnapshot(m,q);
  if(phase!==3||lastPhase!==phase)points=tiles();
  if(phase!==lastPhase||tick%6===0||phase===5)
    samples.push({tick,points,phase,turn:q[8],battle:q[4],place:q[20],party:[27,34,41,48].map(ix=>Array.from(q.subarray(ix,ix+3)))});
  if(phase===5){
   const party=[0,1,2,3].map(i=>Array.from(q.subarray(27+7*i,30+7*i)));
   return {samples,contacts,tick,terrain,party,firstUse,won:q[5],lost:q[6],ally:Math.max(0,q[21]),gold:q[7]}
  }
  lastPhase=phase;tick++;m.studio_step(1,0)
 }
 throw Error('Simulation exceeded scenario limit')
}
const point=k=>[ k%40+.5*(Math.floor(k/40)%2),Math.floor(k/40)*.87 ];
function bounds(){
 const tiles=pair.flatMap(v=>v.samples.flatMap(s=>s.points)).filter(q=>q>=0&&q<1120);
 if(!tiles.length)return {x:20,y:12,z:21};
 let low=[Infinity,Infinity],high=[-Infinity,-Infinity];
 for(const i of tiles){
  const p=point(i);for(let a=0;a<2;a++){low[a]=Math.min(low[a],p[a]);high[a]=Math.max(high[a],p[a])}
 }
 return {x:(low[0]+high[0])/2,y:(low[1]+high[1])/2,z:Math.min(54,866/(high[0]-low[0]+3.3),516/(high[1]-low[1]+3.3))}
}
function field(v){
 const canvas=document.createElement('canvas');canvas.width=880;canvas.height=530;
 const g=canvas.getContext('2d');
 const {x,y,z}=layout;
 g.fillStyle='#071926';g.fillRect(0,0,880,530);
 for(let k=0;k<1120;k++){
  const [u,b]=point(k),ox=(u-x)*z+440,oy=(b-y)*z+265;
  if(ox< -z||oy< -z||ox>880+z||oy>530+z)continue;
  const cost=v.terrain[k];g.fillStyle=!cost?'#071320':cost===1?'#295659':cost===2?'#204248':cost===3?'#19343d':'#122739';
  g.beginPath();
  for(let p=0;p<6;p++){
   const angle=(p+.5)*Math.PI/3;
   g.lineTo(ox+Math.cos(angle)*z*.548,oy+Math.sin(angle)*z*.548)
  }
  g.closePath();g.fill()
 }
 return canvas
}

// The server inserts just the hash-verified drawing primitives of the
// published device. No campaign clock, network clients, inputs or saves.
function replayDevice(cnv,pictures,start,off){
 const ctx=cnv.getContext('2d',{alpha:false});
 /*renderer*/
 function host_audio(){}
 const wLogical=688;
 const render=()=>{
  mod=new WebAssembly.Instance(module,{env}).exports;mem=mod.memory;bytes=new Uint8Array(mem.buffer);
  const params=new Uint8Array(mem.buffer,mod.studio_bundle(),mod.studio_size());
  params.set(pack);
  if(off)removeModels(params,start.disabled||[picked.model]);
  return mod
 };
 const m=render();
 for(const [k,img] of pictures)assets.set(k,img);
 ratio=cnv.width/wLogical;w=wLogical;h=cnv.height/ratio;
 let position=-1;
 function go(){
  m.studio_boot(start.seed,start.mission,0,0);
  const act=c=>m.studio_input(c,0,0,0);
  for(let i=0;i<start.formation;i++)act(2);
  if(start.layout)act(start.layout);
  act(1);position=0
 }
 return tick=>{
  if(position<0||position>tick)go();
  if(tick>position)m.studio_step(tick-position,0);
  position=tick;dom=[];slots=[];items=[];lens=null;streaks=[];xform=[1,0,0];
  ctx.save();
  try{
   ctx.setTransform(ratio,0,0,ratio,0,0);ctx.lineCap='round';ctx.lineJoin='round';
   brush(0x101a2c,1);ctx.fillRect(0,0,w,h);
   m.studio_present(w,h,0,tick/30,low.matches?1:0)
  }finally{ctx.restore()}
  const line=dom[7]||dom[9]||dom[1];
  return line?[line.title,line.detail].filter(Boolean).join('  ·  '):''
 }
}
let movieMode=false,images,splitAt=0,marks=[];
const label=id=>id>=1&&id<=4?doc.actors[id-1]:id>=5&&id<=9?'Enemy '+(id-4):'Troop '+id;
const phaseName=n=>['Deploy','March','Contact','Clash','Report','Outcome'][n]||'Turn';
const seconds=n=>(n/30).toFixed(1)+' s';
function firstDifferences([a,b]){
 const muted=a.opening.title||'One disabled';
 // Match simultaneous hits as a multiset. A later matching hit cannot
 // hide an earlier difference, and emit order alone cannot imply damage.
 const found=new Map();
 const mark=(kind,tick,text,officer=-1)=>{
  if(!found.has(kind))found.set(kind,{kind,tick,text,officer})
 };
 const contactKey=c=>[c.s,c.t,c.k,c.n].join('/');
 const phrase=c=>c?label(c.s)+' → '+label(c.t)+' · '+(['arrow','spell','blade','support'][c.k]||'hit')+' '+c.n:'no matching contact';
 const ticks=[...new Set([...a.contacts,...b.contacts].map(c=>c.tick))].sort((x,y)=>x-y);
 for(const at of ticks){
  const l=a.contacts.filter(c=>c.tick===at),r=b.contacts.filter(c=>c.tick===at);
  for(let i=l.length-1;i>=0;i--){
   const j=r.findIndex(c=>contactKey(c)===contactKey(l[i]));
   if(j!==-1){r.splice(j,1);l.splice(i,1)}
  }
  if(l.length||r.length){
   mark('Hit',at,'All models · '+phrase(l[0])+'. '+muted+' · '+phrase(r[0])+'.');
   break
  }
 }
 // The two branches may enter a fight on different steps. Compare the
 // last state actually observed in each branch on one shared clock.
 const times=[...new Set([...a.samples,...b.samples].map(r=>r.tick))].sort((x,y)=>x-y);
 const place=id=>id<0||id>=1120?'off the map':'hex '+(id%40+1)+', '+(Math.floor(id/40)+1);
 const condition=h=>h[2]?'fallen':h[0]<=0?'withdrawn with '+followers(h[1]):h[0]+' HP and '+followers(h[1]);
 let i=0,j=0;
 for(const at of times){
  while(a.samples[i+1]?.tick<=at)i++;
  while(b.samples[j+1]?.tick<=at)j++;
  const x=a.samples[i],y=b.samples[j];
  if(x.phase!==y.phase||x.turn!==y.turn)
   mark('Timing',at,'All models · turn '+x.turn+' '+phaseName(x.phase)+'. '+muted+' · turn '+y.turn+' '+phaseName(y.phase)+'.');
  const k=x.points.findIndex((p,n)=>p!==y.points[n]);
  if(k!==-1)mark('Path',at,label(k+1)+' · '+place(x.points[k])+' with all models, '+place(y.points[k])+' with '+muted.toLowerCase()+'.',k);
  else if(x.place!==y.place&&x.phase===3&&y.phase===3)
   mark('Path',at,'The clash is at '+place(x.place)+' with all models, '+place(y.place)+' with '+muted.toLowerCase()+'.');
  for(let n=0;n<4;n++){
   const u=x.party[n],v=y.party[n];
   if(u[0]!==v[0]||u[1]!==v[1]||u[2]!==v[2]){
    const message=doc.actors[n]+' · '+condition(u)+' with all models, '+condition(v)+' with '+muted.toLowerCase()+'.';
    mark('Party',at,message,n);
    if(!!u[2]!==!!v[2])mark('Loss',at,message,n)
   }
  }
 }
 return [...found.values()].sort((x,y)=>x.tick-y.tick)
}
function seek(n){
 stop();display(n);stop();
 const focus=$('moment'),hover=focus.getBoundingClientRect();
 const bottom=document.querySelector('.maps').getBoundingClientRect().bottom;
 if(hover.top<0||bottom>innerHeight-44)focus.scrollIntoView({block:'start'})
}
function makeMarks(){
 const list=$('beats');list.replaceChildren();
 for(const {kind,tick,text} of marks){
  if(kind==='Party'&&marks.some(m=>m.kind==='Loss'&&m.tick===tick&&m.text===text))continue;
  const button=document.createElement('button');
  button.type='button';button.dataset.tick=tick;
  button.textContent=kind+' · '+seconds(tick);
  button.onclick=()=>seek(tick);list.append(button)
 }
 list.hidden=!list.childElementCount
}
function showChange(t){
 const change=marks.filter(m=>m.tick<=t);
 const at=change.at(-1)?.tick;
 const current=change.filter(m=>m.tick===at);
 const caption=[...new Set(current.map(m=>m.text))].join(' ');
 const fallback=marks.length?'Both replays still match on the tracked events.':'Sampled paths, contacts and party condition agree. Framing and projectiles can still look different.';
 const value=caption?'At '+seconds(at)+' · '+caption:fallback;
 if($('moment').textContent!==value)set('moment',value);
 for(const b of $('beats').children)b.setAttribute('aria-pressed',String(Number(b.dataset.tick)===at));
 return current.find(m=>m.kind==='Path')?.officer
}
async function bestShot(){
 const v=serial,btn=$('compareArt');
 if(!pair.length||btn.disabled||$('painted').disabled)return;
 btn.disabled=true;
 try{
  if(!movieMode)await illustration();
  if(!movieMode||serial!==v||!pair.length)return;
  stop();
  // Search a small range around first contact for an illustrative frame
  // from this browser. These measurements never replace the lab report.
  const small=document.createElement('canvas');small.width=176;small.height=106;
  const ctx=small.getContext('2d',{willReadFrequently:true});
  const read=key=>{ctx.drawImage($(key),0,0,176,106);return ctx.getImageData(0,0,176,106).data};
  const base=pair[0].contacts[0]?.tick??pair[0].samples.find(x=>x.phase===3)?.tick??0;
  let best=0,spot=base;
  for(const delta of [-28,-18,-12,-8,-5,-3,0,2,4,7,12,15,21]){
   const tick=Math.min(+($('cursor').max),Math.max(0,base+delta));
   display(tick);
   const a=read('first'),b=read('second');
   let error=0;
   for(let i=0;i<a.length;i+=4)error+=Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2]);
   if(error>best){best=error;spot=tick}
  }
  const still=picked.model.name==='director' && matchMedia('(prefers-reduced-motion: reduce)').matches;
  const advice=still?'Reduced motion is on. Both cameras stay fixed. Play the paired film below to see the director move.':
    'No visible difference in these 13 samples near first contact. Try another seed.';
  set('artCheck',best?'The two views differ at '+seconds(spot)+'. Selected from 13 frames near first contact.':advice);
  seek(spot)
 }finally{if(serial===v)btn.disabled=false}
}

async function illustration(){
 const control=$('painted');
 if(movieMode){
  movieMode=false;control.setAttribute('aria-pressed','false');
  set('painted','Show battle art');display(+$('cursor').value);return
 }
 stop();control.disabled=true;set('painted','Loading artwork…');
 try{
  if(!images)images=Promise.all(Object.entries(meta.images).map(async ([id,path])=>{
   if(!/^art\/[a-z0-9-]+\.png$/.test(path))throw Error('Image path');
   const im=new Image();im.src=prefix+path;await im.decode();return [+id,im]
  }));
  images=await images;movieMode=true;
  control.setAttribute('aria-pressed','true');set('painted','Show paths');
  display(+$('cursor').value)
 }catch(e){
  images=null;movieMode=false;control.setAttribute('aria-pressed','false');
  set('painted','Retry artwork')
 }finally{control.disabled=false}
}


function display(t){
 if(!pair.length)return;
 const {x,y,z}=layout;
 const px=k=>[440+(point(k)[0]-x)*z,265+(point(k)[1]-y)*z];
 set('time',(t/30).toFixed(1)+' s');$('cursor').value=t;
 const mark=showChange(t);
 pair.forEach((a,index)=>{
  const g=$(index?'second':'first').getContext('2d');
  if(!movieMode)g.drawImage(a.field,0,0);
  const cut=a.samples.findIndex(s=>s.tick>t);
  const end=cut===-1?a.samples.length:cut;
  const now=a.samples[Math.max(0,end-1)];
  const color=i=>['#fff2a3','#8fe8f7','#91ecb2','#8eacfa'][i]||'#ff9c7f';
  if(!movieMode){
  g.lineJoin='round';g.lineCap='round';
  for(let i=0;i<9;i++){
   g.strokeStyle=color(i);g.globalAlpha=i<4?.75:.58;g.lineWidth=i<4?5:3;g.beginPath();
   let at=-1;
   for(let j=0;j<end;j++){
    const key=a.samples[j].points[i];if(at===key)continue;
    if(key<0||key>1119){at=-1;continue}
    if(at<0)g.moveTo(...px(key));else g.lineTo(...px(key));
    at=key
   }
   g.stroke()
  }
  g.globalAlpha=1;
  if(now.phase===3&&now.place>=0){
   const [fx,fy]=px(now.place);
   g.strokeStyle='#ffdd8c';g.lineWidth=4;
   g.beginPath();g.arc(fx,fy,z*.86,0,Math.PI*2);g.stroke()
  }
  for(let i=8;i>=0;i--){
   const q=now.points[i];if(q<0||q>1119)continue;
   const [u,v]=px(q),r=Math.min(23,Math.max(13,z*.43));
   if(i===mark){g.strokeStyle='#fff8ab';g.lineWidth=4;g.beginPath();g.arc(u,v,r+7,0,2*Math.PI);g.stroke()}
   g.fillStyle=i<4?'#12688a':'#9f412c';g.strokeStyle=color(i);g.lineWidth=3;g.beginPath();
   if(i<4)g.arc(u,v,r,0,Math.PI*2);
   else {g.moveTo(u,v-r);g.lineTo(u+r,v);g.lineTo(u,v+r);g.lineTo(u-r,v);g.closePath()}
   g.fill();g.stroke();g.fillStyle='#fff6dc';g.textAlign='center';g.textBaseline='middle';
   g.font='bold '+Math.floor(1.22*r)+'px system-ui';g.fillText(String(i<4?i+1:i-3),u,v)
  }
  }
  const last=[...a.contacts].reverse().find(q=>q.tick<=t);
  const result=(a.ally?'Victory':'Defeat')+' · '+a.gold+' Gold';
  if(cut)$(index?'second':'first').parentNode.dataset.won=a.ally?'yes':'no';
  set(index?'off':'on',cut?(a.ally?'Final • Victory':'Final • Defeat'):t>=a.tick?result:'Turn '+now.turn+' · '+(['Deploy','March','Contact','Clash','Report','Outcome'][now.phase]));
  set('trace'+index,t>=a.tick?a.won+' clashes won · '+a.lost+' lost · '+(a.tick/30).toFixed(1)+' s':
   last?'Latest contact · '+label(last.s)+' → '+label(last.t)+' at '+(last.tick/30).toFixed(1)+' s':'Approaching the first contact');
  if(movieMode){
   if(!a.scene)a.scene=replayDevice($(index?'second':'first'),images,a.opening,index===1);
   const shown=a.scene(Math.min(a.tick,t));
   if(shown)set('trace'+index,shown)
  }
 })
}
function stop(){
 if(animation)cancelAnimationFrame(animation);animation=0;
 set('play',+$('cursor').value>=+$('cursor').max?'Replay':'Play')
}
function start(){
 if(animation){stop();return}
 if(!pair.length)return;
 let v=+$('cursor').value,last=0;
 if(v>=+$('cursor').max)v=+$('cursor').min;
 const step=now=>{
  if(last)v+=Math.min(80,now-last)*((movieMode||cut)?.03:.12);
  last=now;display(Math.min(+$('cursor').max,Math.round(v)));
  if(v>=+$('cursor').max)stop();else animation=requestAnimationFrame(step)
 };
 set('play','Pause');animation=requestAnimationFrame(step)
}
async function run(opening,featured){
 stop();
 const id=++serial;
 $('decision').hidden=true;
 // Mobile visitors can reach the comparison before the first Wasm
 // download finishes. Do not accept a tap until both results exist.
 $('compareArt').disabled=true;
 set('seed','Replaying both starts in this browser…');
 try{
  if(!engineReady)engineReady=loadEngine();
  await engineReady;
  if(id!==serial)return;
  const result=[simulate(opening,false),simulate(opening,true)];
  for(const item of result)item.opening=opening;
  marks=firstDifferences(result);makeMarks();set('artCheck','');
  splitAt=marks[0]?.tick??Infinity;
  $('jump').disabled=!Number.isFinite(splitAt);
  set('jump',Number.isFinite(splitAt)?'First change  ·  '+(splitAt/30).toFixed(1)+' s':'No split detected');
  const matches=(a,b)=>a.won===b.won&&a.lost===b.lost&&a.ally===b.ally&&a.gold===b.cp&&JSON.stringify(a.party)===JSON.stringify(b.party);
  if(featured&&!(matches(result[0],opening.full)&&matches(result[1],opening.without)))throw Error('Outcome mismatch');
  pair=result;
  $('compareArt').disabled=false;
  const {seed,mission,formation,layout:road}=opening;
  set('seed',(featured?(opening.disabled?'Trial reproduced':'Lab result reproduced'):'Browser comparison')+'  ·  Seed '+seed+'  ·  Scenario '+(mission+1)+'  ·  Formation '+(formation+1)+'  ·  '+(road?'Layout '+(road-2):'Default layout'));
  layout=bounds();
  for(const a of result)a.field=field(a);
  const end=Math.max(...pair.map(x=>x.tick));
  $('cursor').max=end;
  $('results').replaceChildren();
  const format=partyLabel;
  for(let i=0;i<4;i++){
   const one=format(pair[0].party[i]),two=format(pair[1].party[i]);
   line($('results'),[(i+1)+' · '+doc.actors[i],one,two],one===two?'':'changed')
  }
  const flips=pair[0].ally!==pair[1].ally;
  const changed=JSON.stringify(pair[0].party)!==JSON.stringify(pair[1].party);
  set('summary',(flips?'Different winners.':changed?'Same winner, different party.':'Same winner and final party on this start.')+' Drag to compare the same second. Paths play at 4×. Battle art plays at 1×.');
  if(cut){await cutReplay(id);return}
  display(end);stop();
  try{if(!opening.disabled)inspectPolicy(tracePolicy(pair[0].firstUse,pair[1].firstUse,picked.index))}
  catch{ $('decision').hidden=true }
 }catch(e){
  if(serial!==id)return;
  marks=[];makeMarks();$('jump').disabled=true;set('moment','');set('artCheck','');
  if(cut){cut.busy=false;set('cutTitle','Could not verify both endings')}
  $('compareArt').disabled=true;
  pair=[];set('seed','Paired replay unavailable. '+e.message+'. Refresh to load matching game files.');
  for(const key of ['first','second'])$(key).getContext('2d').clearRect(0,0,880,530);
  for(const key of ['trace0','trace1','on','off','summary'])set(key,'');
  $('results').replaceChildren()
 }
}
async function trialSquads(){
 meta=await (await grab('edition.json')).json();
 manifest={bytes:146468};
 engineReady=loadEngine();await engineReady;
 const m=comparisonMachine(()=>{});
 if(m.studio_size()!==manifest.bytes)throw Error('Unrecognized preview');
 new Uint8Array(m.memory.buffer,m.studio_bundle(),m.studio_size()).set(pack);
 m.studio_boot(17,0,0,0);
 const decoder=new TextDecoder();
 doc={actors:Array.from({length:4},(_,i)=>{
  const ref=m.studio_name(i,0,4),length=Number(ref>>32n);
  if(length<=0||length>1800)throw Error('Invalid officer name');
  return decoder.decode(new Uint8Array(m.memory.buffer,Number(ref&4294967295n),length))
 })};
 all=roster.map(([index,offset,side])=>({index,model:{offset,bytes:2240,name:side?'enemy_':'ally_'}}));
 document.body.setAttribute('data-preview','');
 document.querySelector('nav a').href=prefix;
 set('brand',meta.title+'  /  Playtest');
 document.querySelector('h1').textContent='What do the armies learn?';
 document.querySelector('#hero p').textContent='Playtest · Compare both armies with this build’s trained tactics. You can watch any pair of results. The full study opens after release.';
 $('teams').open=true
}
async function begin(){
 if(roster)await trialSquads();
 else{
 [meta,manifest]=await Promise.all(['edition.json','networks.json'].map(async p=>(await grab(p)).json()));
 if(manifest.format!=='isekai-particle-v4'){
  set('loading','The current release has '+manifest.models.length+' trained models. The comparison opens when the first 40-model campaign passes its tests.');return
 }
 doc=await (await grab('study.json')).json();
 if(doc.bundle!==meta.models||doc.bundle!==manifest.sha256||manifest.models.length!==40||
  !manifest.models.every(v=>v.sha256===doc.models[v.name]?.sha256))throw Error('The release changed during loading');
 all=manifest.models.map(explain);
 set('brand',meta.title+'  /  Inside the battle')
 }
 document.title=meta.title+' • ParticleGAN';
 doc.actors.forEach((name,i)=>{
  const path=meta.images[i+1];
  if(!path)return;
  const photo=document.createElement('img');photo.src=prefix+path;photo.alt=name;$('faces').append(photo)
 });
 if(!roster){
 const fields=all.filter(m=>m.routes!==undefined);
 set('total',all.length);
 set('effects',fields.filter(m=>m.any>0).length+' / '+fields.length);
 set('flips',fields.filter(m=>m.result>0).length+' / '+fields.length);
 categories.forEach((name,i)=>{
  const tab=document.createElement('button');tab.textContent=name;
  tab.onclick=()=>configure(i);$('tabs').append(tab)
 });
 for(const m of fields.slice().sort((a,b)=>b.result-a.result||b.any-a.any)){
  const btn=document.createElement('button');btn.textContent=m.title;
  btn.onclick=()=>{configure(m.category,m.index);$('controls').scrollIntoView({block:'start'})};
  line($('ranks'),[btn,m.routes,m.contacts,m.party,m.result])
 }
 $('model').onchange=e=>choose(all[+e.target.value]);
 $('nextModel').onclick=()=>{const n=all[(picked.index+1)%all.length];configure(n.category,n.index)};
 }
 $('restore').onclick=()=>run(reset,!!(reset.disabled||picked.example));
 $('trialButton').onclick=fightTeams;
 $('solo').onclick=()=>{choose(picked);$('controls').scrollIntoView({block:'start'})};
 $('another').onclick=()=>{
  const seed=1+crypto.getRandomValues(new Uint32Array(1))[0]%945000000;
  run({...reset,seed},false)
 };
 $('reveal').onclick=finishPrediction;
 $('predictAgain').onclick=()=>predict(true);
 $('compareArt').onclick=bestShot;
 $('jump').onclick=()=>{if(pair.length&&Number.isFinite(splitAt))seek(splitAt)};
 $('painted').onclick=illustration;
 $('play').onclick=start;
 $('cursor').oninput=e=>{stop();display(+e.target.value)};
 $('next').onclick=()=>{
  if(cut){showTurn(turns[(turns.indexOf(cut.m)+1)%turns.length]);return}
  stop();if(!pair.length)return;
  const n=+$('cursor').value;
  const moments=pair.flatMap(v=>v.contacts.map(hit=>hit.tick)).sort((a,b)=>a-b);
  seek(moments.find(j=>j>n)??moments[0]??0)
 };
 $('loading').hidden=true;$('content').hidden=false;
 if(roster)return;
 showSurvey(/*survey*/null);
 showTraining(doc.selection);
 turns=turningList(all);
 $('closeCut').onclick=leaveTurn;
 $('seeTurn').hidden=!turns.length;
 $('seeTurn').onclick=()=>showTurn(turns[0]);
 const direct=location.hash.match(/^#turning-point(?:\/([a-z0-9_]+))?$/);
 if(direct){
  const pick=direct[1]?turns.find(m=>m.model.name===direct[1]):turns[0];
  if(pick){showTurn(pick);return}
  $('loading').hidden=false;set('loading','This replay is unavailable for this edition. Explore the current comparisons below.')
 }
 const current=all.find(m=>m.model.name===location.hash.slice(1));
 const teamLink=location.hash==='#teams',fitLink=location.hash==='#training',rankLink=location.hash==='#impact';
 configure(current?.category??0,current?.index);
 if(fitLink&&!$('training').hidden){history.replaceState(null,'','#training');$('training').open=true;$('training').scrollIntoView({block:'start'})}
 if(rankLink)openRanking();
 if(teamLink){history.replaceState(null,'','#teams');$('teams').open=true;$('teams').scrollIntoView({block:'start'})}
}
begin().catch(()=>{set('loading','The study needs a matching edition, weights and game. Refresh after the current build finishes.')});
</script></body></html>
'''
# Three self-contained menu studies. They can never read or modify a save.
DESIGNS=r'''<!doctype html><html lang="en"><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>The company at rest · Menu studies</title><style>
*{box-sizing:border-box}body{margin:0;color:#f8f1dc;background:#070e1d;font:16px/1.45 system-ui,sans-serif;font-variant-numeric:tabular-nums}
body:before{content:"";position:fixed;inset:0;background:linear-gradient(0deg,#071122 3%,#050f22cc 55%,#070e1de6),url("/art/realm.png") center/cover;z-index:-1}
main{max-width:1050px;width:94vw;margin:auto;padding:4vh 0 6vh}header,nav,.top,.line,.links{display:flex;align-items:center;justify-content:space-between;gap:10px}
h1,h2,h3,p{margin:0}h1,h2,h3,b,.hero strong{font-family:Georgia,serif}h1{font-size:clamp(22px,4vw,38px);font-weight:500}h2{font-size:28px}h3{font-size:22px}a{color:#d9edff;text-decoration:none}
small,.kicker{font:bold 12px/1.4 system-ui;letter-spacing:1.5px;text-transform:uppercase;color:#ffd992}
p{color:#ccdbef}header{margin-bottom:22px}nav{justify-content:stretch;gap:0;background:#101b30;margin-bottom:12px}button{font:inherit;cursor:pointer;min-height:44px;color:inherit;border:none;background:none;-webkit-tap-highlight-color:transparent}
button:focus-visible,a:focus-visible{outline:3px solid #ffe4a7;outline-offset:-3px}button:hover{background-color:#8ac2ff1a}
nav button{flex:1;padding:12px 6px;border-bottom:2px solid #344461;color:#aebfd6}nav [aria-pressed=true]{border-color:#ffd996;color:#ffebbe;background:#253554}
#pitch{min-height:3.6em;font-size:16px}#frame{display:grid;gap:9px;grid-template-columns:1.04fr 1fr;margin:8px 0 16px;isolation:isolate}
.window{position:relative;border:2px solid #b6c8ef;border-radius:9px;box-shadow:inset 0 0 0 2px #050d32,inset 0 0 0 3px #618ace,0 5px 14px #02091c99;background:linear-gradient(108deg,#3769bb29,transparent 65%),linear-gradient(160deg,#1b4990,#0d2460 58%,#070f39);padding:18px 20px;text-shadow:0 2px 2px #030b2d;overflow:hidden}
.window:before,.window:after{content:"";width:6px;height:6px;position:absolute;top:8px;transform:rotate(45deg);background:#ffe6a3;box-shadow:0 0 0 1px #74512d;pointer-events:none}.window:before{left:8px}.window:after{right:8px}
.top{grid-column:1/-1;padding:11px 23px}.top b{color:#ffde91;font-size:22px}.top>b:last-child{margin-left:12px;white-space:nowrap}.top>span:nth-child(2){margin-left:auto}
#roster{display:flex;flex-direction:column;gap:2px;padding:9px 12px}.hero{display:grid;grid-template-columns:18px 76px 1fr auto;gap:11px;align-items:center;flex:auto;min-height:101px;padding:8px;border-bottom:1px solid #99baf44d;text-align:left}
.hero:last-child{border-bottom:0}.hero img,#portrait{display:block;width:100%;aspect-ratio:1;object-fit:cover;object-position:50% 37%;border:1px solid #95afd6;box-shadow:0 0 0 2px #111a36;background:#162454}
.hero[aria-pressed=true]{color:#ffe7a2;background:linear-gradient(90deg,#6dabea65,#3097ca21);box-shadow:inset 3px 0 #ffc76d}
.pointer{width:15px;height:15px}.hero[aria-pressed=true] .pointer{clip-path:polygon(0 0,100% 50%,0 100%,20% 50%);background:#ffe094;filter:drop-shadow(1px 0 2px #06081a)}
.hero strong{font-size:24px}.hero .sub,.hero .hp{display:block;font-size:14px;color:#e1eeff}.hp{white-space:nowrap}.meter{display:block;margin-top:6px;height:5px;border-radius:8px;background:#071229;overflow:hidden}.meter i{display:block;height:100%;background:linear-gradient(90deg,#49c8c2,#abf6d4)}
#detail{display:flex;flex-direction:column;gap:13px}.profile{display:grid;gap:17px;align-items:center;grid-template-columns:108px 1fr}
#portrait{aspect-ratio:1/1.13}.profile p{margin-top:5px;font-size:15px}.links{border-block:1px solid #80a2df75;gap:0}.links button{flex:1}
.links [aria-pressed=true]{color:#ffda82;box-shadow:inset 0 -3px #ffdb87}.choice{padding:10px 3px;position:relative;border-bottom:1px solid #99baf43d}
.choice:last-child{border-bottom:none}.choice p{font-size:15px}.choice b{font-size:20px;color:#ffeaad}.choice span{float:right;font-size:14px;color:#aff4d5}.arrow{color:#ffe4a6}.thin{font-size:14px;color:#aec5e5}.crest{display:inline-block;border:2px solid #e8bc78;transform:rotate(45deg);box-shadow:inset 0 0 0 3px #18264e;background:#ffde91;width:17px;height:17px;margin-right:15px}
#land{display:none}footer{display:flex;justify-content:space-between;align-items:baseline;gap:15px}
[data-mode="war"] #land{display:flex;grid-column:1/-1;justify-content:space-between;align-items:end;padding:20px;background:linear-gradient(transparent,#061317f0),url(/art/realm2.png) center/cover;min-height:220px}
[data-mode="war"] .window{background-color:#103137;border:1px solid #b7c491;background-image:linear-gradient(145deg,#224647,#051920);box-shadow:inset 0 0 0 5px #162920,0 4px 12px #090e1c;border-radius:1px}
[data-mode="war"] #roster{grid-column:1/-1;display:grid;grid-template-columns:repeat(4,1fr)}
[data-mode="war"] .hero{display:flex;gap:8px;min-height:64px}.hero img{width:76px}[data-mode="war"] .hero img{width:55px}[data-mode="war"] .hp{display:none}
[data-mode="war"] #detail{grid-column:1/-1;display:grid;grid-template-columns:.8fr 1fr;align-items:center}[data-mode="war"] .profile{grid-row:1/3}
[data-mode="journal"] #frame{grid-template-columns:.8fr 2fr;gap:0;border:solid #534333 7px}
[data-mode="journal"] .window{border:none;border-radius:0;box-shadow:inset 0 0 0 1px #947245; background:linear-gradient(95deg,#c7aa71,#f7e8c0 8%,#ead2a3 85%,#d8ba7d);color:#32261d;text-shadow:none}
[data-mode="journal"] .window :is(p,span,small,b){color:#563523}[data-mode="journal"] .window .choice span{color:#1a6054}[data-mode="journal"] .profile{grid-template-columns:180px 1fr}[data-mode="journal"] .hero{grid-template-columns:16px 62px 1fr;border-color:#795d48}
[data-mode="journal"] .hero img{width:62px}[data-mode="journal"] .hp{display:none}[data-mode="journal"] .hero[aria-pressed=true]{background:#7c331d22;box-shadow:inset 3px 0 #8c2e1d}[data-mode="journal"] .pointer{background-color:#862314}
[data-mode="journal"] .links{border-color:#815b39}[data-mode="journal"] .links [aria-pressed=true]{color:#832f16;box-shadow:inset 0 -3px #832f16}[data-mode="journal"] .choice{border-color:#87624885}
@media(max-width:790px){
 main{padding-top:18px}header{margin-bottom:15px}#pitch{min-height:0;margin:0 0 18px;font-size:14px}nav button{font-size:14px;padding:7px 3px}
 #frame, [data-mode="journal"] #frame{grid-template-columns:minmax(0,1fr);gap:6px}#roster,[data-mode] #roster{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));padding:7px 5px}
 .hero,[data-mode] .hero{display:flex;flex-direction:column;text-align:center;min-height:0;gap:4px;padding:6px 1px;border:0}
 .hero strong{font-size:17px}.hero .sub,.hero .hp,.pointer,[data-mode] .hero .hp{display:none}.hero img,[data-mode] .hero img{width:46px}
 .hero[aria-pressed=true]{box-shadow:inset 0 -2px #ffdb88}.top{padding:11px 16px}.top b{font-size:18px}.top>span:nth-child(2){display:none}
 .window{padding:15px}.profile,[data-mode="journal"] .profile{grid-template-columns:84px 1fr;gap:12px}
 #detail,[data-mode="war"] #detail{display:flex;gap:8px}
 [data-mode="war"] #land{min-height:140px}.profile small{font-size:11px}.profile p{font-size:14px}h2{font-size:23px}footer{flex-wrap:wrap;gap:5px}
}
</style></head>
<body data-mode="roster"><main>
<header><div><small>Interface studies &nbsp; / &nbsp; 01–03</small><h1>The company at rest</h1></div><a href="/">Play ↗</a></header>
<nav aria-label="Choose a study"><button data-view="roster">Company roster</button><button data-view="war">War table</button><button data-view="journal">Captain’s journal</button></nav>
<p id="pitch"></p>
<div id="frame">
<div class="window top"><b><i class="crest"></i><span id="context"></span></b><span>Red Mill &nbsp; / &nbsp; Turn 2</span><b>5 Gold</b></div>
<div id="land"><div><small>Salt Stair</small><h2>Hold the landing</h2><p>Keep the enemy off the stairs for five turns.</p></div></div>
<section class="window" id="roster" aria-label="Choose a commander"></section>
<section class="window" id="detail" aria-live="polite"><div class="profile"><img alt="" id="portrait"><div><small id="rank"></small><h2 id="name"></h2><p id="health"></p><p id="arma"></p></div></div>
<div class="links" aria-label="View details"><button data-page="0">Status</button><button data-page="1">Inventory</button><button data-page="2">Classes</button></div><div id="info"></div></section>
</div><footer><span class="thin">Interactive studies using the previous cast. No purchases or save changes.</span><a href="/live">Studio ↗</a></footer></main>
<script>
const $=id=>document.getElementById(id);
const actors=[
 ['Bram','Guard',8,12,4,'Heron shield','Guard','Catch an arrow meant for a neighbor.',['Knight','Ride three hexes. Shove after two straight steps.'],['Shield Captain','Catch two arrows without taking a wound.'],'Reed Boots','Cross shallows in one step.'],
 ['Nell','Archer',6,8,3,'Horn longbow','High Volley','Shoot three hexes and pin a company for one step.',['Ranger','Move through pines easily and shoot past tree cover.'],['Horse Archer','Ride three hexes and retreat one after shooting.'],'Horn Sight','Shoot four hexes from a ridge.'],
 ['Hester','Fire Mage',8,8,4,'Ember fan','Fireball','Burn through shields at a range of two hexes.',['Flame Dancer','Sweep fire across two ranks.'],['Storm Mage','Soak a hex and stop a mounted rush.'],'Oil Flask','Keep the ground burning for two turns.'],
 ['Ivo','Cleric',5,9,3,'Ash staff','Heal','Restore three HP to an adjacent officer after a wave.',['Priest','Protect a nearby company.'],['Monk','Push past the front rank.'],'Amber Bead','Save a follower once per clash.']
];
const views={
 roster:['Company roster','My pick. Four commanders stay in view while you compare their needs. Pick a portrait, then try Inventory or Classes.'],
 war:['War table','Keep the next objective above the party. It gives a purchase context, but leaves less space for comparing two classes.'],
 journal:['Captain’s journal','A whole page for one hero. Good for learning a class path, slower for checking the health of the party.']
};
let who=1,tab=2;
function change(v){document.body.dataset.mode=v;$('context').textContent=views[v][0];$('pitch').textContent=views[v][1];document.querySelector('.top>span:nth-child(2)').textContent=v==='war'?'Salt Stair':'Red Mill   /   Turn 2';for(let b of document.querySelectorAll('[data-view]'))b.setAttribute('aria-pressed',b.dataset.view===v)}
function row(x,y,z){return '<div class="choice"><span>'+z+'</span><b>'+x+'</b><p>'+y+'</p></div>'}
function show(){
 let a=actors[who];$('portrait').src='/art/face'+(1+who)+'.png';$('rank').textContent='Level 2   /   '+a[1];$('name').textContent=a[0];$('health').textContent=a[2]+' / '+a[3]+' HP   ·   '+a[4]+' troops';$('arma').textContent=a[5];
 for(let b of document.querySelectorAll('[data-hero]'))b.setAttribute('aria-pressed',+b.dataset.hero===who);
 for(let b of document.querySelectorAll('[data-page]'))b.setAttribute('aria-pressed',+b.dataset.page===tab);
 $('info').innerHTML=tab===0?row(a[6],a[7],'Skill')+row(a[10],a[11],'Equipped'):tab===1?actors.map((v,i)=>row(v[10],i===who?v[11]:'',v[0])).join(''):row(...a[8],'2 Gold')+row(...a[9],'2 Gold')
}
actors.forEach((a,i)=>{let b=document.createElement('button');b.className='hero';b.dataset.hero=i;b.innerHTML='<i class="pointer"></i><img alt="" src="/art/face'+(i+1)+'.png"><span><strong>'+a[0]+'</strong><span class="sub">'+a[1]+'</span></span><span class="hp">'+a[2]+' / '+a[3]+' HP<span class="meter"><i style="width:'+100*a[2]/a[3]+'%"></i></span></span>';b.onclick=()=>{who=i;show()};$('roster').append(b)});
for(let b of document.querySelectorAll('[data-view]'))b.onclick=()=>change(b.dataset.view);
for(let b of document.querySelectorAll('[data-page]'))b.onclick=()=>{tab=+b.dataset.page;show()};
change('roster');show();
</script></body></html>
'''
if sys.argv[3]=='--designs':
    print(DESIGNS,end='')
    raise SystemExit
# Public progress is a small allowlist of labels and counters. No RPC,
# prompt text, filenames, logs, receipts, player state or credentials.
LIVE=r"""<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#101827">
<title>Campaign live · Isekai Battler</title><style>
*{box-sizing:border-box}body{margin:0;background:#0b1321;color:#f6e9cd;font:16px/1.5 system-ui,sans-serif}
main{width:min(1056px,92%);margin:5vh auto 3rem}header,footer,.row{display:flex;align-items:center;justify-content:space-between;gap:14px;flex-wrap:wrap}
header{border-bottom:1px solid #434758;padding-bottom:16px}.tag,header,small{font:bold 12px/1.6 ui-monospace,monospace;letter-spacing:1.4px;text-transform:uppercase}
.tag{color:#e7bd78}header span{display:flex;align-items:center;gap:12px}header b{font:700 19px Georgia,serif;letter-spacing:2px}
#light{width:9px;height:9px;display:inline-block;background:#86dcbe;box-shadow:0 0 12px #5cd8ae;transform:rotate(45deg)}
#frame{position:relative;overflow:hidden;border:1px solid #71634b;margin:22px 0 18px;background:#090f18}
canvas,img{display:block;width:100%;height:auto}img{max-height:72vh;object-fit:contain}canvas{image-rendering:auto}
#reel{margin:auto;max-width:min(100%,720px,96vh);background:radial-gradient(ellipse at 50% 55%,#7c8580 0%,#40566b 62%,#28364b)}
#toggle{margin-left:8px;min-width:82px}
#trial{background:#97e5cf;border-color:#97e5cf}#release:has(#trial:not([hidden])) #play{background:#17263c;color:#f2c37a}
#release{display:flex;flex-wrap:wrap;gap:10px}#watchmovie{background:#17263c;color:#f2c37a}#release a{flex:1;text-align:center}
#caption{color:#849cb3}
h1{font:500 clamp(28px,4vw,46px)/1.1 Georgia,serif;margin:5px 0 12px}p{margin:0;color:#b5c6db;max-width:62ch}
a,button{display:inline-block;cursor:pointer;font:600 15px system-ui;padding:12px 20px;background:#f2c37a;color:#151b29;text-decoration:none;border:1px solid #f2c37a;border-radius:4px}
button{background:#17263c;color:#ead8ae;padding:8px 13px;border-color:#435671}button[aria-pressed=true]{border-color:#d8a45a;color:#ffd690}
#enlarge{display:block;padding:0;border:0;cursor:zoom-in;background:none}
#buttons div{display:flex;gap:8px;flex-wrap:wrap;margin-top:10px}#device{font-size:13px;padding:7px 10px}ol{display:flex;flex-wrap:wrap;gap:8px;list-style:none;padding:0;margin:26px 0 0}
li{flex:1;color:#97abc6;border-top:3px solid #2a3b51;padding:8px 0;font-size:14px}li.done{color:#8cd7c3;border-color:#4f9d8a}li.now{color:#ffd68b;border-color:#f4ba56}
#bundle{margin:12px 0;font-size:14px}#bundle summary{color:#f2c37a;cursor:pointer;font-size:15px}
#bundle p{margin:10px 0;font-size:15px}#bundle code{overflow-wrap:anywhere}#bundle div{display:flex;gap:8px;flex-wrap:wrap}#bundle a{padding:8px 12px}
#process{border-top:1px solid #36445b;margin:20px 0 14px;padding-top:12px;display:flex;align-items:baseline;flex-wrap:wrap;gap:8px 22px}
#process a{color:#f2c37a;border:none;background:none;padding:8px 0;white-space:nowrap}
#impact summary{cursor:pointer;padding:8px 0;color:#a2decf;font-weight:600}
#impact p{font-size:15px;max-width:76ch;margin-bottom:6px}
#timings{border-top:1px solid #36445b;margin-top:20px;padding-top:12px;font-size:14px}
#timings summary{cursor:pointer;color:#f2c37a;font-weight:600;padding:8px 0}
#timings label{display:inline-block;margin:5px 14px 6px 0;color:#c0cde0}
#timings select{font:inherit;color:#fff3d7;padding:7px 8px;background:#17263c;border:1px solid #435671;border-radius:4px}
#timings table{border-collapse:collapse;width:100%;max-width:660px;margin:6px 0 12px;font-variant-numeric:tabular-nums}
#timings :is(td,th){border-bottom:1px solid #2a3b51;padding:7px 2px;text-align:right;font-weight:400}
#timings tr>:first-child{text-align:left}#timings thead th{color:#97abc6}
#timings p{font-size:13px;max-width:83ch}#timings td:last-child{color:#a2decf}
footer{margin-top:25px;padding:14px 0;border-top:1px solid #36445b;color:#9aacc2;font-size:13px}
[hidden]{display:none!important}@media(max-width:690px){main{margin-top:22px}ol{display:grid;grid-template-columns:repeat(3,1fr)}
header b{font-size:15px}header{font-size:10px}.row{gap:12px}li{font-size:13px}p{font-size:15px}#buttons button{font-size:13px;min-height:42px;padding:7px 10px}#release{width:100%}#release #trial,#release #watchpair{flex-basis:100%}#release a{padding:12px 10px;font-size:14px;min-width:126px}}
</style></head><body><main>
<header><span><b>✦ Isekai Battler</b></span><span><i id="light"></i><label id="flag">Connecting</label></span></header>
<section id="frame"><canvas width="480" height="134" aria-label="Illustrated studio placeholder"></canvas><a id="enlarge" target="_blank" rel="noopener" title="Open full-size playtest image"><img id="still" hidden alt="Latest browser playtest"><canvas id="reel" hidden width="192" height="128" aria-label="Animation preview from six directions"></canvas></a></section>
<div class="row"><div><small id="caption">Studio illustration</small>
<button id="toggle" hidden>Pause</button></div><button id="device" hidden>Phone view</button></div>
<div id="buttons" hidden>
<div role="group" aria-label="Browser captures">
<button data-shot="council">Council</button><button data-shot="map">Map</button><button data-shot="plan">Deployment</button><button data-shot="atlas">Atlas</button><button data-shot="march">March</button>
<button data-shot="contact">Contact</button><button data-shot="battle">Battle</button><button data-shot="intent">Intent</button>
<button data-shot="travel">Travel</button><button data-shot="impact">Impact</button><button data-shot="recovery">Recovery</button><button data-shot="troop">Troops</button><button data-shot="signature">Commander</button><button data-shot="later">Later clash</button><button data-shot="next">Next chapter</button><button data-shot="story">Story</button>
<button data-shot="watch">Idle timeline</button></div>
<div role="group" aria-label="Same moment with two camera settings">
<button data-shot="director" title="Learned framing at the same tick as Fixed camera">Director</button>
<button data-shot="fixed" title="The same moment with camera movement off">Fixed camera</button>
</div>
<div role="group" aria-label="Blind camera comparisons at matching times">
<button data-shot="take-desktop-duel">Duel takes</button><button data-shot="take-desktop-finish">Decisive strike</button><button data-shot="take-desktop-magic">Spell takes</button>
<button data-shot="take-phone-volley">Volley takes</button><button data-shot="take-phone-loss">Loss takes</button>
</div>
<div role="group" aria-label="Alternate ranged attack on phone">
<button data-shot="phone-ranged-draw">Draw</button><button data-shot="phone-ranged-loose">Release</button>
<button data-shot="phone-ranged-flight">Flight</button><button data-shot="phone-ranged-contact">Hit</button>
<button data-shot="phone-ranged-settle">Follow-through</button>
</div>
<div role="group" aria-label="Party and spells">
<button data-shot="untrained">Tactics off</button><button data-shot="vision">Route preview</button><button data-shot="tree">Class paths</button><button data-shot="try">Try gear</button><button data-shot="futureclass">Try a class</button>
<button data-shot="captains">Party</button><button data-shot="shop">Shop</button><button data-shot="purchase">Buy</button><button data-shot="equipped">Equipped</button><button data-shot="inventory">Inventory</button><button data-shot="stored">Stored</button><button data-shot="grief">Loss</button>
<button data-shot="result">Clash result</button><button data-shot="verdict">Scenario result</button><button data-shot="redeploy">Next council</button>
<button data-shot="earned">Class choice</button><button data-shot="classcheck">Confirm</button><button data-shot="promoted">Promotion</button>
<button data-shot="mastery">Mastery</button><button data-shot="miracles">Intervene</button><button data-shot="magic1">First spell</button><button data-shot="magic2">Second spell</button>
</div>
<div role="group" aria-label="Nanoodle artwork">
<button data-shot="hero1">Hero I</button><button data-shot="hero2">Hero II</button>
<button data-shot="hero3">Hero III</button><button data-shot="hero4">Hero IV</button>
<button data-shot="farewell1">Farewell I</button><button data-shot="farewell2">Farewell II</button>
<button data-shot="farewell3">Farewell III</button><button data-shot="farewell4">Farewell IV</button>
<button data-shot="laststand" data-history="laststand" hidden>Last stand</button>
<button data-shot="fall" data-history="fall" hidden>Fall</button>
<button data-shot="absence" data-history="absence" hidden>Survivors</button>
<button data-shot="memorial" data-history="memorial" hidden>Memorial</button>
<button data-shot="portrait">Portrait</button><button data-shot="vista">Vista</button><button data-shot="miniature">Figure</button><button data-shot="cels">Hero cels</button><button data-shot="company">Soldiers</button><button data-shot="landmarks">Scenery</button>
<button data-shot="relics1">Gear I</button><button data-shot="relics2">Gear II</button>
<button data-shot="poses">Walk</button><button data-shot="sprint">Run</button><button data-shot="rest">Idle</button>
</div>
<div role="group" aria-label="Campaign illustrations">
<button data-shot="field2">Mission II</button><button data-shot="field3">Mission III</button>
<button data-shot="realm2">Second landscape</button><button data-shot="realm3">Third landscape</button>
<button data-shot="mount1">Rider I</button><button data-shot="mount2">Rider II</button><button data-shot="mount3">Rider III</button>
<button data-shot="mount4">Rider IV</button><button data-shot="mount5">Mounted rival</button>
</div>
<div role="group" aria-label="Combat sheets">
<button data-shot="duel1">Officer I</button><button data-shot="duel2">Officer II</button>
<button data-shot="duel3">Officer III</button><button data-shot="duel4">Officer IV</button>
<button data-shot="duel5">Rival I</button><button data-shot="duel6">Rival II</button>
<button data-shot="duel7">Rival III</button><button data-shot="duel8">Rival IV</button><button data-shot="duel9">Rival V</button>
<button data-shot="hero5">Portrait V</button><button data-shot="hero6">Portrait VI</button>
<button data-shot="hero7">Portrait VII</button><button data-shot="hero8">Portrait VIII</button><button data-shot="hero9">Portrait IX</button>
<button data-shot="company1">Swords</button>
<button data-shot="company2">Archers</button><button data-shot="company3">Spears</button>
</div></div>
<div class="row" style="margin-top:24px"><div><span class="tag" id="issue">Campaign</span><h1 id="heading" aria-live="polite">Checking the studio…</h1>
<p id="detail"></p></div><div id="release"><a id="trial" hidden href="/playtest/" target="_blank" rel="noopener" title="Latest tested build, with a separate save">Play test build</a><a href="/" id="play" hidden target="_blank" rel="noopener">Play</a><a href="/watch.mp4" id="watchmovie" hidden target="_blank" rel="noopener">Watch</a><a href="/director.mp4" id="watchpair" hidden target="_blank" rel="noopener" title="Compare the same battle at the same ticks">Compare cameras ↗</a></div></div><ol></ol>
<div id="process"><a id="turnReplay" hidden href="/networks#turning-point" target="_blank" rel="noopener">Watch a battle turn ↗</a><a href="/networks" id="evidence" target="_blank" rel="noopener">Inside the trained networks ↗</a><a href="/designs" target="_blank" rel="noopener">Compare menu designs ↗</a>
<a href="/farewell.mp4" id="watchloss" hidden target="_blank" rel="noopener">A commander falls ↗</a>
<details id="impact" hidden><summary>Fight physics</summary>
<p id="solved"></p><p id="sweeps"></p><p id="diverted"></p></details></div>
<details hidden id="bundle"><summary>Share the trained ParticleGAN models</summary>
<p id="networkNames"></p>
<div><a href="/actors.bin" download="actors.bin">Weights</a><a href="/networks.json" download="networks.json">Model layout</a></div>
<p>Keep both files in <code>networks/&lt;SHA-256&gt;/</code>. Verify with <code>./run.sh --check-networks</code> before reusing.</p>
<p>SHA-256 <code id="bundleHash"></code></p></details>
<details hidden id="timings"><summary>Overworld and battle performance</summary>
<label>Screen <select id="benchDevice"><option value="desktop">Desktop</option><option value="phone">Phone</option></select></label>
<label>Measure <select id="benchKind"><option value="work">Game work · ms</option><option value="late">Late frames</option><option value="calls">Device calls</option></select></label>
<table aria-label="Performance by scene"><thead id="benchHead"></thead><tbody id="benchRows"></tbody></table>
<p id="benchPlayback" hidden></p><p id="benchGuide"></p></details>
<footer><span id="clock"></span><span id="notice">Updates automatically</span></footer>
</main><script>
const $=id=>document.getElementById(id),g=document.querySelector('canvas').getContext('2d');
function rect(x,y,w,h,col){g.fillStyle=col;g.fillRect(x|0,y|0,w|0,h|0)}
// A quiet pixel skyline while the first browser captures are pending.
['#111831','#182752','#263e68','#455775','#795b74','#c77c74','#ffa871'].forEach((c,i)=>rect(0,i*16,480,16,c))
for(let i=0;i<58;i++)rect((i*367)%480,(i*i*137)%51,1,1,'#c4dee5')
for(let i=-18;i<=18;i++){let w=Math.sqrt(325-i*i);rect(323-w,57+i,2*w,1,'#ffdea3')}
for(let i=0;i<16;i++)rect((i*159)%478,(i*107)%59+31,8+i%5*7,1,'#fbc5a4')
for(let k=0;k<3;k++)for(let x=0;x<480;x++){
 let y=60+14*k+9*Math.sin(.044*x+k)+4*Math.cos(.21*x)+16*Math.cos(.015*x+k)+2*Math.cos(.38*x);
 rect(x,y,1,128,['#3d4663','#293957','#142643'][k])}
rect(0,96,480,38,'#294567')
for(let j=0;j<39;j++)rect((127*j)%479,97+(j*241)%34,2+j%11,1,'#4a6686')
for(let j=0;j<14;j++)rect(306+Math.sin(j*4)*9,96+j*3,9+(j%5)*4,1,'#eeac7d')
for(let x=0;x<480;x++)rect(x,130-62*Math.exp(-((x-106)**2)/10302)-23*Math.cos(x*.009)+5*Math.sin(x*.12),1,111,'#0c192b')
for(let j=0;j<3;j++){let x=55+j*19,y=41-(j%2)*15;rect(x,y,15,47,'#101a2f');for(let a=0;a<11;a++)rect(x+6-a*.9,y-11+a,2+a*1.8,1,'#0a1526')
 for(let v=0;v<2;v++)rect(x+4+6*v,y+5,2,5,'#ffd089')}
for(let x of [140,186,401]){let y=x<180?40:x<200?58:80;rect(x,y,2,42,'#0d192d');for(let i=0;i<27;i++)rect(x+2+i,y+Math.sin(i*.24)*2,1,12-Math.max(0,i-15)/2,x>300?'#62aba7':'#cf5848');rect(x+5,y+5,5,3,'#ffdb91')}
let mode='map',chosenView=false,phone=matchMedia('(max-width:690px)').matches,imageKey='',data,first=true;
const device=$('device');
device.onclick=()=>{
 chosenView=true;phone=!phone;showImage();
 const key=phone&&data.available.includes('phone-'+mode)?'phone-'+mode:mode;
 history.replaceState(null,'','#view='+key)
};
// Preview real, baked frames at the rig's clip speed. The artwork remains
// a link to the original sheet. Never load scripts from an unfinished game.
const motion=matchMedia('(prefers-reduced-motion: reduce)');
const reel=$('reel'),pen=reel.getContext('2d'),toggle=$('toggle');
const clips={poses:'Walk',sprint:'Run',rest:'Idle'};
let halted=motion.matches, timer, frame=0, duration=0;
function drawPose(){
 const n=$('still').naturalWidth/12;
 if(n!==64&&n!==128)return;
 if(reel.width!==n*3||reel.height!==n*2){reel.width=n*3;reel.height=n*2}
 pen.clearRect(0,0,n*3,n*2);
 for(let row=0;row<6;row++)pen.drawImage($('still'),frame*n,row*n,n,n,(row%3)*n,Math.floor(row/3)*n,n,n)
}
function playPose(){
 clearInterval(timer);
 if(reel.hidden)return;
 toggle.textContent=halted?'Play':'Pause';
 drawPose();
 if(!halted&&!document.hidden)timer=setInterval(()=>{frame=(frame+1)%12;drawPose()},duration/12)
}
function hidePose(){clearInterval(timer);reel.hidden=toggle.hidden=true}
toggle.onclick=()=>{chosenView=true;halted=!halted;playPose()};
motion.addEventListener('change',()=>{halted=motion.matches;playPose()});
document.addEventListener('visibilitychange',playPose);
function showImage(){
 if(!data?.shot||!data.available?.length){
    hidePose();device.hidden=$('buttons').hidden=true;$('still').hidden=true;g.canvas.hidden=false;
    $('enlarge').removeAttribute('href');$('caption').textContent='Studio illustration';imageKey='';return
 }
 $('buttons').hidden=false;
 if(!chosenView&&location.hash.startsWith('#view=')){
  const view=location.hash.slice(6);
  if(data.available.includes(view)){
   chosenView=true;mode=view.replace(/^phone-/,'');phone=view.startsWith('phone-')
  }
 }
 if(!chosenView&&data.available.includes('map'))mode='map';
 const partyArt=data.available.includes('hero1');
 if(partyArt&&mode==='portrait'&&data.shotEditions.portrait===1)mode='hero1';
 if(!data.available.includes(mode))mode=data.available.find(k=>!k.startsWith('phone-')&&!(k==='portrait'&&partyArt))||data.available[0];
 device.hidden=!data.available.includes('phone-'+mode);
 device.textContent=phone?'Desktop view':'Phone view';
 const screen=phone&&!device.hidden?'phone-'+mode:mode;
 const officer=/^(?:laststand|fall|farewell|absence|memorial)([1-4])$/.exec(mode)?.[1]||'';
 for(let b of document.querySelectorAll('button[data-shot]')){
  if(b.dataset.history)b.dataset.shot=b.dataset.history+officer;
  b.hidden=!data.available.includes(b.dataset.shot)||(b.dataset.shot==='portrait'&&partyArt&&data.shotEditions.portrait===1);
  b.setAttribute('aria-pressed',b.dataset.shot===mode)
 }
 for(let group of $('buttons').querySelectorAll('[role=group]'))
   group.hidden=!group.querySelector('button:not([hidden])');
 const ms=data.clipMs?.[mode];
 const key=screen+data.shot+'-'+ms;if(key===imageKey)return;imageKey=key;
 const img=$('still');hidePose();
 img.onload=()=>{
   const loop=clips[mode]&&ms&&[768,1536].includes(img.naturalWidth)&&img.naturalHeight===img.naturalWidth/2;
   g.canvas.hidden=true;img.hidden=!!loop;
   $('enlarge').href=img.src;
   $('enlarge').title=loop?'Open full sprite sheet':'Open full-size image';
   const label=clips[mode]||document.querySelector('button[data-shot="'+mode+'"]')?.textContent||mode;
   const edition=data.shotEditions?.[screen]||data.shotRound;
   img.alt=label+' · Edition '+edition;
   $('caption').textContent=loop?label+' · '+(ms/1000).toFixed(2)+'s · Ed. '+edition:
      (clips[mode]||/^(hero|duel|company|realm|mount|relics)/.test(mode)||['portrait','vista','miniature','cels','landmarks'].includes(mode)?'Studio art · ':screen!==mode?'Phone · ':'Playtest · ')+img.alt;
   if(data.cuts?.[mode])$('caption').textContent=img.alt+' · Patchling picked row '+data.cuts[mode]+' · Read left to right';
   if(loop){duration=ms;frame=0;reel.hidden=toggle.hidden=false;playPose()}
 };
 img.onerror=()=>{hidePose();imageKey='';img.hidden=true;g.canvas.hidden=false;$('caption').textContent='Studio illustration'};
 img.src='/live/'+screen+'.png?v='+data.shot
}
addEventListener('hashchange',()=>{
 if(location.hash.startsWith('#view=')){chosenView=false;showImage()}
});
for(let b of document.querySelectorAll('button[data-shot]'))b.onclick=()=>{
 chosenView=true;mode=b.dataset.shot;showImage();
 const key=phone&&data.available.includes('phone-'+mode)?'phone-'+mode:mode;
 history.replaceState(null,'','#view='+key)
}
function showTimings(){
 const metrics=data?.timings||{};
 const columns=[['before','Before'],['after','Tuned'],['final','Release']].filter(([key])=>metrics[key]);
 $('timings').hidden=!columns.length;if(!columns.length)return;
 const mode=$('benchKind').value,screen=$('benchDevice').value;
 const row=(header,list)=>{
  const tr=document.createElement('tr');
  list.forEach((value,i)=>{const cell=document.createElement(header||i===0?'th':'td');
   if(header||!i)cell.scope=header?'col':'row';cell.textContent=value;tr.append(cell)});
  return tr
 };
 $('benchHead').replaceChildren(row(true,['Scene',...columns.map(x=>x[1])]));
 const order=[['layouts','Layouts'],['formation','Formation'],['scout','Scout'],['pan','Pan'],
   ['wide_pan','Wide pan'],['zoom','Zoom'],['march','March'],['march_4x','March 4×'],['contact','Approach'],
   ['battle','Battle'],['battle_4x','Battle 4×'],['impact','Impact'],['return','Map return']];
 const scenes=order.filter(([key])=>columns.some(([col])=>metrics[col][screen][key]?.[mode]!=null));
 $('benchRows').replaceChildren(...scenes.map(([key,label])=>row(false,[label,...columns.map(([col])=>{
   const item=metrics[col][screen][key];
   if(item?.[mode]==null)return '–';
   return mode==='work'?item.work.toFixed(1):mode==='late'?item.late+' / '+item.frames:String(item.calls)
 })])));
 const playback=metrics.final?.[screen]?.playback;
 $('benchPlayback').hidden=!playback;
 if(playback)$('benchPlayback').textContent='Release at 1× with sound · '+playback.seconds.toFixed(1)+' s. '+
 playback.over_25ms+' of '+playback.frames+' intervals exceeded 25 ms. 95th percentile '+
 playback.p95_ms.toFixed(1)+' ms. Longest '+playback.peak_ms.toFixed(1)+' ms.';
 $('benchGuide').textContent=({work:'Time to process and draw a frame at the 95th percentile. At 60 Hz each frame has 16.7 ms.',late:'Frame intervals above 25 ms out of all measured intervals.',calls:'Average calls to the browser per frame in a separate stress test. This includes drawing, controls and state updates.'})[mode]+
 ' Measured in headless Chrome on the build machine. Phone uses a touch viewport at double pixel density. Lower is better.'+
 (metrics.before?.[screen]?.pan?.frames>=280?' Paced tests pool four runs each for Before and Tuned with the same browser adapter.':'');
}
for(const id of ['benchDevice','benchKind'])$(id).onchange=showTimings;
function showImpacts(){
 const {proof}=data;
 const section=$('impact');
 section.hidden=!proof;
 if(!proof)return;
 const {solver,fight,stage}=proof;
 $('solved').textContent=solver?'Odin passed '+solver.cases+' collision tests, including '+solver.hits+' contacts and '+solver.misses+' misses.':'';
 $('sweeps').textContent=fight?stage+' · Three opening formations. '+fight.linked+' of '+fight.direct+' damaging strikes had a matching collision in the same simulation step.':'';
 $('diverted').textContent=fight?'The tester replayed '+fight.perturbed+' impacts with the attacker or projectile shifted off course. It prevented the hit in '+fight.misses+' replays and changed a commander, casualty total or enemy count in '+fight.roster_delta+'.':'';
 if(location.hash==='#impact'&&!section.dataset.once){section.open=true;section.dataset.once='y';section.scrollIntoView({block:'center'})}
}
async function update(){
 try{
 const r=await fetch('/live.json',{cache:'no-store',signal:AbortSignal.timeout(8000)});if(!r.ok)throw 0;
 data=await r.json();const {edition,live,busy,stages,index}=data;
 showTimings();showImpacts();
 if(live&&location.pathname==='/'){location.replace('/');return}
 $('flag').textContent=busy?'Patchling at work':data.previous?'Studio paused':live?'Playable':'Studio paused';
 $('issue').textContent='Edition '+String(edition).padStart(2,'0')+(data.revision?' · revision '+data.revision:'');
 $('heading').textContent=busy?stages[index][1]:data.previous?'Rebuild paused':live?'The campaign is live':'Waiting for a build';
 $('detail').textContent=busy?stages[index][2]:data.previous?'The previous campaign is still playable. This page will update when the new build resumes.':live?'New editions appear here after playtesting. Open the latest one whenever you’re ready.':'This page will update when Patchling resumes.';
 $('networkNames').textContent=(data.modelCount===40?'40 trained ParticleGAN networks. Teams, officers, troops, gates, terrain, flight, camera and five outlooks.':'Four tactical policies, terrain, flight and camera direction.')+' Includes their latent particles. No player saves or keys.';
 $('turnReplay').hidden=data.modelCount!==40;
 $('evidence').hidden=data.modelCount!==40&&!data.trial;
 $('evidence').href=data.trial?'/playtest/networks':'/networks';
 $('evidence').textContent=data.trial?'Compare the playtest armies ↗':'Inside the trained networks ↗';
 $('bundle').hidden=!data.bundle;$('bundleHash').textContent=data.bundle||'';
 $('trial').hidden=!data.trial;$('trial').textContent='Play test build ↗';
 $('trial').title=data.trial+' · uses a separate preview save';
 $('watchmovie').hidden=!data.movie;
 $('watchpair').hidden=!data.pairedMovie;
 $('watchloss').hidden=!data.farewellMovie;
 $('watchloss').textContent=(data.previous?'Previous campaign · A commander falls':'A commander falls')+' ↗';
 $('watchmovie').textContent=(data.previous?'Watch previous':'Watch edition '+live)+' ↗';
 $('play').hidden=!live;$('play').textContent=(data.previous?'Play previous':'Play edition '+live)+' ↗';
 $('clock').textContent=busy?'This attempt · '+Math.floor(data.elapsed/60)+'m '+(data.elapsed%60)+'s':live?'Published · Edition '+live:'Waiting for the first release';
 $('notice').textContent=location.pathname==='/'?'Opens automatically when ready':'Live view · refreshes every 6 seconds';
 document.querySelector('ol').replaceChildren(...stages.map(([t],i)=>{const li=document.createElement('li');li.className=i<index||edition===live&&!busy&&!data.previous?'done':i===index?'now':'';li.textContent=(li.className==='done'?'✓ ':'')+t;return li}));
 showImage();first=false
 }catch(e){$('flag').textContent='Reconnecting';if(first)$('heading').textContent='Waiting for the studio…'}
 setTimeout(update,6000)
}
update()
</script></body></html>""".encode()

VIEWS=('council','redeploy','vision','untrained','tree','try','futureclass','director','fixed','field2','field3','grief','mastery','miracles','map','atlas','battle','impact','march','shop','purchase','equipped','inventory','stored','captains','classcheck','result','verdict','earned','promoted','magic1','magic2','intent','travel','recovery','contact','plan','later','next','signature','troop')
SHOTS={k:'desktop-'+k+'.png' for k in (*VIEWS,'portrait','vista','miniature','poses','sprint','rest','cels','company','landmarks')}
SHOTS.update({'phone-'+k:'phone-'+k+'.png' for k in VIEWS})
SHOTS.update({'phone-ranged-'+k:'phone-ranged-'+k+'.png' for k in ('draw','loose','flight','contact','settle')})
SHOTS['watch']='watch.png'
CUTS=('take-desktop-duel','take-desktop-finish','take-desktop-magic','take-phone-volley','take-phone-loss')
SHOTS.update({k:'desktop-'+k+'.png' for k in CUTS})
SHOTS.update({f'hero{i}':f'desktop-hero{i}.png' for i in range(1,5)})
SHOTS.update({f'farewell{i}':f'desktop-farewell{i}.png' for i in range(1,5)})
STAGES={
 'blueprint':['World','Designing the party and campaign','Patchling is planning the world, four heroes, earned class paths and first tactical decisions.'],
 'plan':['Plan','Planning the campaign','Patchling is choosing a dilemma, a consequence and a scene to test.'],
 'art':['Art','Illustrating the campaign','Nanoodle paints officers, combat poses and landmarks, then renders each march from a moving 3D model.'],
 'physics':['Physics','Testing the force of a strike','Building an Odin collision solver and checking fast arrows, sliding, recoil and moving shields.'],
 'gameplay':['Odin','Building the world in Odin','Patchling is writing the rules and testing real Odin simulations before drawing the scene.'],
 'scene':['Scenes','Staging the battles','Building the map, combat animation and controls around the same compiled rules.'],
 'review':['Review','Reviewing the first march','Checking the opening council, idle battles, losses and earned promotions on desktop and phone.'],
 'ux':['Interface','Refining the controls','Checking choices, scouting, reading time and the transition into battle.'],
 'map':['Map art','Painting the overhead map','Patchling is refining the terrain, landmarks and marching companies on desktop and phone.'],
 'sound':['Sound','Shaping the score','Matching sound to real events and checking the mix.'],
 'performance':['Performance','Timing the overworld and battles','Measuring map pans, marching, impacts and returns on desktop and phone. Replaying the same decisions after tuning.'],
 'motion':['Motion','Staging the action','Reviewing overlapping volleys, learned camera motion, impact timing and the return to the field.'],
 'legibility':['Clarity','Checking readability','Looking for crowded controls and hard-to-read labels.'],
 'training':['Simulation','Testing the armies','Training 40 ParticleGAN models. The lab tests equipment prices, isolates movement and battle decisions and checks the forecasts against unseen scenarios.'],
 'release':['Release','Verifying the release','The trained armies face one last browser replay before publication.']}
def published():
    # During an explicit rebuild, keep only the previous public game
    # playable. No HTTP parameter can name an archive, run, receipt or key.
    if sys.argv[3]!='--serve-preview' or root.exists():return root
    marker=root.parent/'.isekai/previous-live'
    try:
        if marker.resolve()!=marker or not marker.is_file() or marker.stat().st_size>48:return root
        ident=marker.read_text().strip()
        if not re.fullmatch(r'campaign-[a-z0-9_]{8}',ident):return root
        old=marker.parent/'archive'/ident/'game'
        if old.resolve()==old and (old/'edition.json').is_file() and (old/'index.html').is_file():return old
    except (OSError,ValueError):pass
    return root
# A trial URL resolves only to an accepted browser build of the active
# edition. No HTTP path is interpreted as a run, filename or directory.
import hashlib,json
DEVICE_FILES={'index.html': 'fc3e32e1b10366517a9a27aa485c0b3056c76bf4ef67131ee00a5bfebc800498', 'bridge.css': 'dcd23d18b0bfbe2f8a7c0875ca76fe9952de87f6aa036f36daa35fdcd6bb6598', 'bridge.js': '127d640e7d8ecbb5ca5ce4a2fa8776e7688a7b004da380629cf36116aa7a19be'}
DEVICE_TAG=hashlib.sha256(''.join(DEVICE_FILES.values()).encode()).hexdigest()
def trial_bytes(path,limit):
    if path.resolve()!=path:return None
    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
        info=os.fstat(f.fileno())
        if stat.S_ISREG(info.st_mode) and info.st_nlink==1 and 0<info.st_size<=limit:
            return f.read(info.st_size)
    return None
def released_survey(root):
    # Only a complete numerical grid and the two matching digests may cross
    # into the page. Preview builds have their own 54-board browser test.
    import re,json
    try:
        meta=json.loads(trial_bytes(root/'edition.json',65536))
        tag=meta['run']
        if not re.fullmatch(r'\d{8}T\d{6}Z-[A-Za-z0-9_]{8}',tag):return
        path=root.parent/'.isekai/scans'/('teams-'+tag+'.json')
        info=json.loads(trial_bytes(path,32768))
        if (info['version']!=1 or info['starts']!=2700 or info['seed']!=691398919 or
            info['binary']!=meta['binary'] or info['bundle']!=meta['models'] or
            not all(re.fullmatch('[a-f0-9]{64}',info[k]) for k in ('binary','bundle'))):return
        groups=info['groups']
        if type(groups)!=list or len(groups)!=4:return
        fields={'wins','gained','lost','changed','parties','deaths'}
        names={'trained','ally_off','enemy_off','both_off'}
        for count,group in zip((2700,900,900,900),groups):
            if type(group)!=dict or set(group)!=names:return
            for name,row in group.items():
                if type(row)!=dict or set(row)!=fields:return
                if not all(type(v)==int and 0<=v<=(4 if k=='deaths' else 1)*count for k,v in row.items()):return
                if row['wins']+row['gained']-row['lost']!=group['trained']['wins']:return
                if row['parties']==0 or row['gained']+row['wins']>count or row['lost']>row['wins']:return
                if name=='trained' and any(row[k] for k in ('gained','lost','changed')):return
        for name in names:
            if any(groups[0][name][k]!=sum(v[name][k] for v in groups[1:]) for k in fields-{'parties'}):return
            parts=[v[name]['parties'] for v in groups[1:]]
            if not max(parts)<=groups[0][name]['parties']<=sum(parts):return
        payload={k:info[k] for k in ('binary','bundle','groups')}
        # No executable labels, source, seeds or filenames from the private
        # survey. The verified bundle fixes this order for the browser.
        if 'individual' in info:
            cells=info['individual']
            if type(cells)!=list or len(cells)!=33:return
            for model in cells:
                if type(model)!=list or len(model)!=3:return
                for row,group in zip(model,groups[1:]):
                    if type(row)!=list or len(row)!=3 or not all(type(v)==int and 0<=v<=900 for v in row):return
                    if row[0]>group['trained']['wins'] or row[1]>900-group['trained']['wins']:return
            payload['individual']=cells
        return payload
    except (ValueError,AttributeError,TypeError,KeyError,IndexError,OSError,RecursionError):return

def study_response(root):
    # Offline paired replay uses only the hash-pinned browser primitives.
    # No dynamic source selection or unreviewed content can reach this page.
    try:
        script=trial_bytes(root/'bridge.js',131072)
        if not script or hashlib.sha256(script).hexdigest() not in {
                DEVICE_FILES['bridge.js'],
                'c55ee16469272690a7441a27ae7e5a03d7b5d688175b460320ce63bacb77b608',
                'cc1540618ec2176f25bf300604dad86a99da847cf49add0809aa274394a05549',
                '2af5a7789ad285fec4e1ea41cda6359530adce59c5515aac1c76cd982f4dcaf0'}:return NETWORK_STUDY
        js=script.decode()
        def block(a,b):
            i=js.index(a);return js[i:js.index(b,i)]
        draw='\n'.join((block('const decode=new TextDecoder()','function beforeScene('),
                   block('function host_glow(','function audioInit('),
                   block('function host_overlay(','function text(node,value)')))
        if '</script' in draw.lower():return NETWORK_STUDY
        import json
        page=NETWORK_STUDY.replace('/*survey*/null',json.dumps(released_survey(root),separators=(',',':')))
        return page.replace('/*renderer*/',draw).replace('id="painted" hidden','id="painted"')
    except (ValueError,OSError,KeyError):return NETWORK_STUDY
def safe_trial_json(path):
    return json.loads(trial_bytes(path,256*1024) or b'{}')
def browser_passes(base,jobs):
    # Release corrections are outside the planned list. A correction only
    # becomes a preview after successful desktop and phone acceptance.
    for i in reversed(range(5)):
        name='finish'+str(i)
        if (base/'passes'/name/'accepted.json').is_file():yield name
    for name in reversed(jobs):
        if name in ('gameplay','scene','ux','map','performance','motion','sound','legibility'):yield name
def trial_builds():
    if sys.argv[3]!='--serve-preview':return
    lab=root.parent/'.isekai'
    try:
        attempt=(trial_bytes(lab/'retry',80) or b'').decode().strip()
        if not re.fullmatch(r'\d{8}T\d{6}Z-[A-Za-z0-9_]{8}',attempt):return
        base=lab/'rounds'/attempt
        jobs=(trial_bytes(base/'requested-passes',360) or b'').decode().strip().split(',')
        files=safe_trial_json(base/'art-files.json')
        for job in browser_passes(base,jobs):
            stage=base/'passes'/job
            if not (stage/'accepted.json').is_file():continue
            revision=safe_trial_json(stage/'accepted.json').get('revision')
            if type(revision)!=int or not 0<=revision<10:continue
            if revision:stage=stage/'revisions'/str(revision)
            candidate=stage/'browser'
            if not (candidate/'edition.json').is_file():continue
            scan=safe_trial_json(stage/'scan.json')
            if scan.get('required')!=[] or not all(scan.get(k,{}).get('pinned_hits') for k in ('desktop','phone')):continue
            meta=safe_trial_json(candidate/'edition.json')
            if (meta.get('run')!=attempt or meta.get('engine')!='odin/wasm32' or
               not isinstance(meta.get('images'),dict) or len(meta['images'])>180 or
               not all(re.fullmatch(r'art/(?:face\d{1,2}(?:-[0-3])?|realm[23]?|mount[1-5]|relics[12]|landmarks|terrain|(?:duel|company|march)\d{1,2}|sprint\d{1,2}|rest\d{1,2})\.png',v)
                   and k.isdigit() and v in files for k,v in meta['images'].items())):continue
            key=hashlib.sha256((attempt+meta['binary']+meta['models']).encode()).hexdigest()[:20]
            meta['campaign']='playtest-'+key
            meta['run']='playtest'
            payload={k:meta[k] for k in ('title','round','seed','layout','engine','binary','models','campaign','images','run')}
            trusted={**DEVICE_FILES,'game.wasm':meta['binary'],'actors.bin':meta['models'],**{k:files[k] for k in meta['images'].values()}}
            device=candidate
            override=stage/('device-'+DEVICE_TAG)
            if (override/'verified.json').is_file():
                check=safe_trial_json(override/'verified.json')
                if (check.get('edition')==attempt and check.get('binary')==meta['binary'] and
                    check.get('models')==meta['models'] and len(check.get('checks',[]))==2):
                    device=override
            if any(hashlib.sha256(trial_bytes(device/k,131072) or b'').hexdigest()!=digest for k,digest in DEVICE_FILES.items()):continue
            yield key,job,payload,trusted,candidate,device
    except (OSError,ValueError,TypeError,KeyError,AttributeError,RecursionError):return

def trial_squads(base,device,meta):
    # Only emit the verified numerical offsets for this preview's tactical
    # policies. Never use a file name, code, prose or URL from a manifest.
    try:
        info=safe_trial_json(base/'networks.json')
        if (info.get('format')!='isekai-particle-v4' or info.get('sha256')!=meta['models']
            or info.get('bytes')!=146468 or len(info.get('models',[]))!=40):return
        roster=[]
        for index in [*range(4),*range(7,35)]:
            policy=info['models'][index]
            offset=12+index*2240 if index<4 else 55588+(index-7)*2240
            side=index%2 if index<4 else ((index-7)//4)%2 if index<31 else (index-31)%2
            if policy['offset']!=offset or policy['bytes']!=2240 or ('enemy_' if side else 'ally_') not in policy['name']:return
            roster.append((index,offset,side))
        return study_response(device).replace('/*playtest*/null',json.dumps(roster))
    except (OSError,KeyError,TypeError,AttributeError,ValueError,RecursionError):return

def playtest_response(handler,path):
    def go(where):
        handler.send_response(302)
        handler.send_header('Location',where)
        handler.send_header('Content-Length','0')
        handler.end_headers()
        return BytesIO()
    if path=='/playtest/networks':
        trial=next(trial_builds(),None)
        return go('/playtest/'+trial[0]+'/networks' if trial else '/networks#teams')
    if path in ('/playtest','/playtest/'):
        latest=next(trial_builds(),None)
        return go('/playtest/'+latest[0]+'/' if latest else '/')
    m=re.fullmatch(r'/playtest/([a-f0-9]{20})/((?:art/)?[a-z0-9_.-]*)',path)
    if not m:return handler.send_error(404)
    for key,job,meta,listing,base,device in trial_builds():
        if key!=m[1]:continue
        requested=m[2] or 'index.html'
        if requested=='networks':
            page=trial_squads(base,device,meta)
            if not page:break
            return handler.payload('text/html; charset=utf-8',page.encode())
        if requested=='edition.json':
            return handler.payload('application/json',json.dumps(meta).encode())
        allowed={k:k for k in listing}
        if requested not in allowed:break
        file=(device if requested in DEVICE_FILES else base)/allowed[requested]
        try:
            raw=trial_bytes(file,16*1024**2)
            if not raw:break
            digest=hashlib.sha256(raw).hexdigest()
            if digest!=listing[requested]:break
            return handler.payload(handler.guess_type(file),raw)
        except (OSError,KeyError,TypeError,ValueError):break
    if m[2]=='networks':return go('/networks#teams')
    if not m[2]:return go('/playtest/')
    return handler.send_error(404)



def display_timings(folder,live):
    # The public page gets bounded numeric summaries, never log text,
    # model responses, internal paths or player data.
    try:pooled=safe_trial_json(folder/'paired-frames.json')
    except (OSError,ValueError,TypeError,RecursionError):pooled={}
    def extract(report,pace_key=None):
        def metric(x):
            if type(x) not in (int,float) or not 0<=x<10**7:raise ValueError()
            return x
        result={}
        for name in ('desktop','phone'):
            data=report['devices'][name]
            rows=result[name]={}
            pace=pooled[pace_key][name] if pace_key and pace_key in pooled else data['cadence']
            for k in ('layouts','formation','scout','pan','wide_pan','zoom','march','march_4x',
                      'contact','battle','battle_4x','impact','return'):
                if k not in data['cpu_ms']:continue
                raw=data['cpu_ms'][k]
                # Counts for all host invocations include HUD and simulation
                # metadata. Never label those as drawing operations.
                rows[k]={'calls':metric(raw['calls'])}
                if k in pace:
                    sample=pace[k]
                    rows[k].update(work=metric(sample['work95']),frames=metric(sample['frames']),late=metric(sample['over_25ms']))
            if audio:=report.get('realtime',{}).get(name):
                rows['playback']={k:metric(audio[k]) for k in ('seconds','frames','p95_ms','peak_ms','over_25ms')}
        return result
    out={}
    for key,filename in [('before','performance-before/performance.json'),('after','performance-pass.json')]:
        try:
            raw=safe_trial_json(folder/filename)
            out[key]=extract(raw['after'] if key=='after' else raw,key)
        except (KeyError,TypeError,ValueError,AttributeError,OSError,RecursionError):pass
    if live:
        for path in ['latest-profile.json']+[f'release-{i}/profile/performance.json' for i in reversed(range(4))]:
            try:
                out['final']=extract(safe_trial_json(folder/path))
                break
            except (KeyError,TypeError,ValueError,AttributeError,OSError,RecursionError):pass
    return out

def collision_proof(base,jobs,finished):
    # Only numerical measurements from completed work. Never expose a raw
    # player state, a module, diagnostics or an unfinished candidate.
    def row(path,fields,key=None):
        try:
            data=safe_trial_json(path)
            if key:data=data[key]
            if all(type(data[k])==int and 0<=data[k]<=1000000 for k in fields):
                return {k:data[k] for k in fields}
        except (KeyError,ValueError,TypeError,AttributeError,OSError,RecursionError):pass
    def accepted(k):
        folder=base/'passes'/k
        if rev:=row(folder/'accepted.json',['revision']):
            i=rev['revision']
            if i<=9:return (folder/'revisions'/str(i)) if i else folder
    solve=['cases','hits','misses']
    impacts=['linked','direct','perturbed','misses','roster_delta']
    solver=fight=None;stage=''
    if finished:
        solver=row(base/'physics.json',solve)
        fight=row(base/'contact-study.json',impacts,'summary')
        stage='Release'
    else:
        if p:=accepted('physics'):solver=row(p/'physics.json',solve)
        for k in browser_passes(base,jobs):
            if (p:=accepted(k)) and (fight:=row(p/'contact-study.json',impacts,'summary')):
                stage='Release test' if k.startswith('finish') else STAGES[k][0]
                if v:=row(p/'physics.json',solve):solver=v
                break
    if fight or solver:return dict(solver=solver,fight=fight,stage=stage)

def studio():
    import fcntl,json,time
    lab=root.parent/'.isekai'
    def small(p,limit=4096):
        try:
            if p.is_file() and p.resolve()==p and p.stat().st_size<limit and p.stat().st_nlink==1:return p.read_text()
        except (OSError,ValueError):pass
        return ''
    def number(p):
        s=small(p).strip()
        return int(s) if re.fullmatch(r'[0-9]{1,8}',s) else 0
    live=0;bundle="";model_count=0
    try:
        n=json.loads(small(published()/'edition.json')).get('round')
        if type(n)==int and n>0:live=n
    except (ValueError,AttributeError):pass
    busy=False
    try:
        with (lab/'lock').open('rb') as fp:
            try:fcntl.flock(fp,fcntl.LOCK_SH|fcntl.LOCK_NB)
            except BlockingIOError:busy=True
    except OSError:pass
    dirs=sorted((p for p in (lab/'rounds').glob('*') if re.fullmatch(r'\d{8}T\d{6}Z-[A-Za-z0-9_]{8}',p.name)
                 and p.is_dir() and not p.is_symlink()),reverse=True)
    d=dirs[0] if dirs else lab/'rounds'/'none'
    n=number(d/'number') or live or 1
    order=[k for k in small(d/'requested-passes').strip().split(',') if k in STAGES and k not in ('training','release')][:14]+['training','release']
    if (d/'direction/blueprint').is_dir() and 'blueprint' not in order:order.insert(0,'blueprint')
    if 'art' not in order and 'gameplay' in order and ((d/'art-started').is_file() or (d/'art.json').is_file()):
        order.insert(order.index('gameplay'),'art')
    stage='release'
    if not (d/'final-ui').is_dir():
        for k in order:
            if k in ('training','release'):
                stage='training';break
            if k=='blueprint':
                if not (d/'blueprint.json').is_file():stage=k;break
                continue
            if k=='art':
                if not (d/'art-complete').is_file():stage=k;break
                continue
            ok=(d/('design.json' if k=='plan' else 'review.json')).is_file() if k in ('plan','review') else (
                (d/'passes'/k/'scan.json').is_file() or (d/'lab.log').is_file() or
                (d/'retried').is_file() and k not in small(d/'plan').splitlines() and k!='gameplay')
            if not ok:stage=k;break
    explicit=small(d/'stage').strip()
    if explicit in order:stage=explicit
    elapsed=0
    try:elapsed=max(0,int(time.time()-(d/'number').stat().st_mtime))
    except OSError:pass
    # A newer layer study should not hide the latest browser views and
    # vice versa. Keep one trusted path and edition number per named image.
    shots={}
    cuts={}
    rounds={}
    # A later offline layout check can have newer public screenshots than
    # final-ui. Match the published device, edition and successful replay.
    latest_view={}
    if live and published()==root:
        try:
            released=safe_trial_json(root/'edition.json')
            code=released['run']
            if (root/'networks.json').is_file():
                model=safe_trial_json(root/'networks.json')
                identity=hashlib.sha256(trial_bytes(root/'actors.bin',262144) or b'').hexdigest()
                if (model.get('sha256')==identity==released.get('models') and
                        len(model['models'])=={'isekai-particle-v2':7,'isekai-particle-v3':7,'isekai-particle-v4':40}.get(model.get('format'))):
                    bundle=identity;model_count=len(model['models'])
            if re.fullmatch(r'\d{8}T\d{6}Z-[A-Za-z0-9_]{8}',code):
                checked=json.loads(trial_bytes(lab/'scans'/('replay-'+code+'.json'),1024*1024) or b'{}')
                key=checked['replay']['checked']
                if checked.get('edition')==released and not checked['visual']['required'] and re.fullmatch(r'\d{8}T\d{6}Z-[A-Za-z0-9_]{8}',key):
                    capture=lab/'scans'/key
                    if (number(capture/'number')==live and capture.resolve()==capture and
                            hashlib.sha256(trial_bytes(root/'bridge.css',65536) or b'').hexdigest()==DEVICE_FILES['bridge.css']):
                        latest_view[code]=(capture,)
        except (OSError,KeyError,ValueError,AttributeError,TypeError):pass
    for source in dirs[:12]:
        for view in (*latest_view.get(source.name,()),'final-ui',*('passes/'+k for k in browser_passes(source,order)),'studio-view','before'):
            folder=source/view
            if folder.parent==source/'passes':
                # A successful compiler or playtest correction can live a
                # few revisions below the initial (failed) pass.
                try:
                    accepted=safe_trial_json(folder/'accepted.json')
                    revision=accepted.get('revision',0)
                    if type(revision)!=int or not 0<=revision<=10:continue
                    if revision:folder=folder/'revisions'/str(revision)
                    elif not accepted and (folder/'problem.txt').exists():continue
                except (OSError,ValueError,AttributeError,TypeError):continue
            for key,filename in SHOTS.items():
                if key in shots:continue
                if key in CUTS:
                    if folder!=source/'studio-view':continue
                    try:pick=safe_trial_json(folder/'cuts.json').get(key)
                    except (OSError,ValueError,AttributeError,TypeError):continue
                    if pick not in ('A','B','C'):continue
                if key.removeprefix('phone-') in ('fixed','director'):
                    pair=[folder/(filename.split('-')[0]+'-'+k+'.png') for k in ('fixed','director')]
                    if not all(p.is_file() and p.resolve()==p for p in pair):continue
                p=folder/filename
                if p.is_file() and p.resolve()==p:
                    shots[key]=p
                    if key in CUTS:cuts[key]=pick
                    rounds[key]=number(folder/'number')
            if len(shots)==len(SHOTS):break
        if len(shots)==len(SHOTS):break
    # Expose just the verified registered artwork of this illustration
    # stage. No unreviewed code, receipt, GLB or unprocessed source sheet.
    if dirs:
        try:
            inventory=safe_trial_json(d/'art-files.json')
            for i in ('duel1','duel2','duel3','duel4','duel5','duel6','duel7','duel8','duel9','face5','face6','face7','face8','face9','company1','company2','company3','realm2','realm3','mount1','mount2','mount3','mount4','mount5','relics1','relics2'):
                filename='art/'+i+'.png'
                if filename not in inventory:continue
                p=d/'site'/filename
                if p.resolve()==p and p.is_file() and p.stat().st_nlink==1 and p.stat().st_size<=8*1024**2:
                    key='hero'+i[4:] if i.startswith('face') else i
                    shots[key]=p;rounds[key]=n
        except (OSError,ValueError,AttributeError,TypeError):pass
    # Show the exact next council and party memorial from that farewell.
    # Never attach another run's outcome to the selected officer.
    for i in range(1,5):
        anchor='farewell'+str(i)
        if anchor not in shots:continue
        for field in ('laststand','fall','farewell','absence','memorial'):
            key=field+str(i)
            for screen in ('desktop','phone'):
                p=shots[anchor].parent/(screen+'-'+key+'.png')
                code=key if screen=='desktop' else 'phone-'+key
                if p.is_file() and p.resolve()==p and p.stat().st_nlink==1:
                    shots[code]=p
                    rounds[code]=rounds[anchor]
    # Only expose a bounded duration for the actual PNG. A previous
    # actor or an in-progress render can share the same preview filename.
    clip_ms={}
    for label,stem in [('poses','march'),('rest','rest'),('sprint','sprint')]:
        shot=shots.get(label)
        if not shot or shot.parent.name!='studio-view':continue
        folder=shot.parent.parent
        try:
            if shot.stat().st_size>4*1024**2 or shot.stat().st_nlink!=1:continue
            sha=hashlib.sha256(shot.read_bytes()).hexdigest()
            cast=json.loads(small(folder/'cast.json',65536) or '{}')
            timings=[json.loads(small(shot.parent/(label+'.json')) or '{}')]
            timings.extend(v.get('sheets',{}).get(stem,{}) for v in cast.values())
            if stem=='march':timings.append(json.loads(small(folder/'walk.json') or '{}'))
            for meta in timings:
                seconds=meta.get('duration')
                if meta.get('sha256')==sha and type(seconds) in (float,int) and .12<=seconds<=60:
                    clip_ms[label]=round(1000*seconds)
                    break
        except (ValueError,TypeError,OSError,AttributeError,RecursionError):pass
    available=list(shots)
    try:stamp=max((p.stat().st_mtime_ns for p in shots.values()),default=0)//1000000
    except OSError:stamp=0
    def clip_ready(name):
        reel=published().parent/name
        try:return bool(live and reel.resolve()==reel and reel.is_file() and reel.stat().st_nlink==1 and 12<=reel.stat().st_size<=64*1024**2)
        except OSError:return False
    movie=clip_ready('gameplay.mp4')
    paired=clip_ready('director.mp4')
    farewell=clip_ready('farewell.mp4')
    if live==n and published()==root and (d/'final-ui').is_dir() and not (lab/'retry').is_file():busy=False
    test=next(trial_builds(),None)
    trial_label=''
    if test:
        trial_label=('Release test '+str(int(test[1][-1])+1) if test[1].startswith('finish') else STAGES[test[1]][0])
    finished=live==n and published()==root and (d/'final-ui').is_dir()
    timings=display_timings(d,finished)
    proof=collision_proof(d,order,finished)
    return dict(live=live,proof=proof,cuts=cuts,bundle=bundle,modelCount=model_count,previous=published()!=root,edition=n,movie=movie,pairedMovie=paired,farewellMovie=farewell,timings=timings,trial=trial_label, busy=busy,revision=number(d/'revisions'),elapsed=elapsed,
                stages=[STAGES[k] for k in order],index=order.index(stage),shot=stamp,available=available,
                shotRound=rounds.get(available[0],0) if available else 0,shotEditions=rounds,clipMs=clip_ms),shots

class Game(SimpleHTTPRequestHandler):
    def payload(self,kind,body):
        self.send_response(200)
        self.send_header('Content-Type',kind)
        self.send_header('Content-Length',str(len(body)))
        self.end_headers()
        return BytesIO(b'' if self.command=='HEAD' else body)
    def dashboard(self,path):
        if path in ('/','/live','/live/'):
            return self.payload('text/html; charset=utf-8',LIVE)
        import json
        data,shots=studio()
        if path=='/live.json':
            return self.payload('application/json',json.dumps(data).encode())
        target={'/live/'+k+'.png':v for k,v in shots.items()}.get(path)
        if target:
            try:
                if target.resolve()==target:
                    fd=os.open(target,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
                    with os.fdopen(fd,'rb') as p:
                        info=os.fstat(p.fileno())
                        if stat.S_ISREG(info.st_mode) and info.st_nlink==1 and info.st_size<=8*1024**2:
                            img=p.read()
                            if target.parent.name=='art':
                                entry=safe_trial_json(target.parents[2]/'art-files.json')
                                if hashlib.sha256(img).hexdigest()!=entry.get('art/'+target.name):return self.send_error(404)
                            if img.startswith(b'\x89PNG\r\n\x1a\n'):return self.payload('image/png',img)
            except OSError:pass
        return self.send_error(404)
    def preview(self,base,paired=False,farewell=False):
        # This optional recording is outside both the writable game and
        # the private lab. No request data determines a filesystem path.
        try:
            fd=os.open(base.parent/('director.mp4' if paired else 'farewell.mp4' if farewell else 'gameplay.mp4'),os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
        except OSError:
            return self.send_error(404)
        with os.fdopen(fd,'rb') as clip:
            st=os.fstat(clip.fileno())
            size=st.st_size
            if (not stat.S_ISREG(st.st_mode) or st.st_nlink!=1 or not 12<=size<=64*1024**2
                    or clip.read(8)[4:]!=b'ftyp'):
                return self.send_error(404)
            lo,hi=0,size-1
            part=re.fullmatch(r'bytes=([0-9]{0,9})-([0-9]{0,9})',self.headers.get('Range',''))
            if part and any(part.groups()):
                a,b=part.groups()
                if a:
                    lo=int(a)
                    if b:hi=min(hi,int(b))
                else:lo=max(0,size-int(b))
                if lo>hi:
                    self.send_response(416)
                    self.send_header('Content-Range',f'bytes */{size}')
                    self.end_headers()
                    return None
                self.send_response(206)
                self.send_header('Content-Range',f'bytes {lo}-{hi}/{size}')
            else:self.send_response(200)
            self.send_header('Content-Type','video/mp4')
            self.send_header('Accept-Ranges','bytes')
            self.send_header('Content-Length',str(hi-lo+1))
            self.end_headers()
            clip.seek(lo)
            return BytesIO(clip.read(hi-lo+1) if self.command=='GET' else b'')
    def artwork(self,path):
        # A campaign reset can replace a portrait at the same path, size
        # and timestamp. Validate the exact public PNG bytes on every visit.
        try:body=trial_bytes(path,16*1024**2)
        except OSError:body=None
        if not body or not body.startswith(b'\x89PNG\r\n\x1a\n'):return self.send_error(404)
        self.art_tag='"'+hashlib.sha256(body).hexdigest()+'"'
        tags=self.headers.get('If-None-Match','').split(',')
        if any(t.strip().removeprefix('W/') in (self.art_tag,'*') for t in tags):
            self.send_response(304)
            self.end_headers()
            return None
        return self.payload('image/png',body)
    def send_head(self):
        root=published()
        self.directory=str(root)
        path = unquote(urlsplit(self.path).path)
        # Only this reviewed note is readable over a tailnet address.
        # No paths from the request, game, working copy or archived state.
        if sys.argv[3]=='--serve-preview' and path in ('/networks','/networks/'):
            return self.payload('text/html; charset=utf-8',study_response(root).encode())
        if sys.argv[3]=='--serve-preview' and path in ('/designs','/designs/'):
            return self.payload('text/html; charset=utf-8',DESIGNS.encode())
        if sys.argv[3]=='--serve-preview' and path=='/patchling-review.md':
            import hashlib, ipaddress
            tail=ipaddress.ip_network('100.64.0.0/10')
            if all(ipaddress.ip_address(host) in tail for host in
                   (self.connection.getsockname()[0],self.client_address[0])):
                note=trial_bytes(Path(sys.argv[1]).absolute().parent/'PATCHLING_REVIEW.md',32768)
                if note and hashlib.sha256(note).hexdigest()=='e61a75c67b821e6f9fc99c59693520801fe9443fb279d3f4a318f0b48eb1f9b4':
                    return self.payload('text/plain; charset=utf-8',note)
            return self.send_error(404)
        if sys.argv[3]=='--serve-preview' and (path in ('/live','/live.json') or path.startswith('/live/')
                or path=='/' and not (root/'index.html').is_file()):
            return self.dashboard(path)
        if sys.argv[3]=='--serve-preview' and (path=='/playtest' or path.startswith('/playtest/')):
            return playtest_response(self,path)
        if path in ('/watch.mp4','/director.mp4','/farewell.mp4') and sys.argv[3]=='--serve-preview':
            return self.preview(root,path=='/director.mp4',path=='/farewell.mp4')
        if path=='/favicon.ico' and not (root/'favicon.ico').exists():
            self.send_response(204)
            self.end_headers()
            return None
        if '\x00' in path or any(part.startswith('.') for part in path.split('/')):
            return self.send_error(404)
        file = Path(self.translate_path(self.path))
        if root.resolve()!=root or not file.resolve().is_relative_to(root) or file.resolve()!=file:
            return self.send_error(404)
        if file==root and ((root/'index.html').is_symlink() or not (root/'index.html').is_file()):
            return self.send_error(404)
        if file.is_dir() and file != root:
            return self.send_error(404)
        if file.parent==root/'art' and re.fullmatch(r'[a-zA-Z0-9_-]+\.png',file.name):
            return self.artwork(file)
        return super().send_head()
    def guess_type(self,path):
        if str(path).endswith('.wasm'):return 'application/wasm'
        if str(path).endswith('.odin'):return 'text/plain; charset=utf-8'
        return super().guess_type(path)
    def list_directory(self, path):
        return self.send_error(404)
    def end_headers(self):
        if tag:=getattr(self,'art_tag',None):
            self.send_header('ETag',tag)
            self.send_header('Cache-Control','private, no-cache')
            self.art_tag=None
        else:self.send_header('Cache-Control','no-store')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Referrer-Policy', 'no-referrer')
        self.send_header('Content-Security-Policy', "default-src 'self' data: blob: 'unsafe-inline' 'wasm-unsafe-eval'; object-src 'none'; base-uri 'none'; frame-src 'none'; form-action 'none'; frame-ancestors 'none'")
        super().end_headers()

def check_study():
    """Run the public comparison against the local release, with all traffic intercepted."""
    from playwright.sync_api import sync_playwright
    def expect(ok,message):
        if not ok:raise SystemExit('Network study · '+message)
    origin='http://comparison.invalid'
    blobs={}
    for name,limit in [('edition.json',65536),('networks.json',32768),('study.json',262144),
                       ('game.wasm',8388608),('actors.bin',146468)]:
        data=trial_bytes(root/name,limit)
        expect(data,'Missing or invalid '+name)
        blobs['/'+name]=data
    meta,manifest,study=(json.loads(blobs['/'+k+'.json']) for k in ('edition','networks','study'))
    pack=blobs['/actors.bin']
    expect(len(pack)==146468 and manifest['format']=='isekai-particle-v4' and
           hashlib.sha256(pack).hexdigest()==study['bundle']==meta['models']==manifest['sha256'],
           'Expected a matching 40-model release.')
    expect(len(manifest['models'])==40 and len({m['sha256'] for m in manifest['models']})==40,
           'Expected forty distinct model hashes.')
    for m in manifest['models']:
        a,n=m['offset'],m['bytes']
        expect(hashlib.sha256(pack[a:a+n]).hexdigest()==m['sha256']==study['models'][m['name']]['sha256'],
               'A model disagrees with the published study.')
    for row in study['models'].values():
        if 'gained' in row or 'lost' in row:
            expect(all(type(row.get(k))==int and 0<=row[k]<=study['starts'] for k in ('gained','lost','result'))
                   and row['gained']+row['lost']==row['result'],'Invalid victory counts for a network.')
    if selection:=study.get('selection'):
        for key,word in [('allies','ally_'),('enemies','enemy_'),('field','terrain')]:
            group=[m for m in manifest['models'] if word in m['name']]
            whole=b''.join(pack[m['offset']:m['offset']+m['bytes']] for m in group)
            expect(len(group)==(1 if key=='field' else 16) and
                   hashlib.sha256(whole).hexdigest()==selection['sha256'][key],
                   'Tactical selection does not match the published '+key+'.')
        expect(len(selection['sets'])==2 and 0<selection['compared']<=selection['combinations'] and
               0<=selection['after_promotion']<=selection['decisions'] and
               all(v is None or type(v)==int and 0<=v<=selection['paired_starts']
                   for row in selection['sets'] for v in row.values()),'Inconsistent selection evidence.')
    expect(hashlib.sha256(blobs['/game.wasm']).hexdigest()==meta['binary'],'Game hash mismatch.')
    for name in set(meta['images'].values()):
        expect(re.fullmatch(r'art/[a-z0-9-]+\.png',name),'Unknown artwork path.')
        data=trial_bytes(root/name,16*1024**2)
        expect(data and data.startswith(b'\x89PNG\r\n\x1a\n'),'Missing or invalid artwork.')
        blobs['/'+name]=data
    page=study_response(root)
    expect('/*renderer*/' not in page,'The comparison requires a matching renderer.')
    blobs['/networks']=page.encode()
    def respond(query):
        key=query.request.url.removeprefix(origin).split('?')[0]
        if not query.request.url.startswith(origin+'/') or query.request.method!='GET':return query.abort()
        if key in ('/favicon.ico','/watch.mp4','/director.mp4'):return query.fulfill(status=204)
        if key not in blobs:return query.abort()
        types={'.json':'application/json','.bin':'application/octet-stream','.wasm':'application/wasm',
               '.png':'image/png','':'text/html; charset=utf-8'}
        return query.fulfill(body=blobs[key],content_type=types[Path(key).suffix])
    with sync_playwright() as api:
        browser=api.chromium.launch(channel='chrome' if Path('/opt/google/chrome/chrome').is_file() else None,
            chromium_sandbox=True,args=['--disable-background-networking','--host-resolver-rules=MAP * ~NOTFOUND','--no-proxy-server'])
        try:
            for width,height in [(1366,820),(390,844)]:
                touch=width<500
                ctx=browser.new_context(viewport=dict(width=width,height=height),is_mobile=touch,has_touch=touch,service_workers='block')
                ctx.route('**/*',respond)
                p=ctx.new_page();p.set_default_timeout(18000)
                errors=[];seen=set();matched=0;prepared=False;verified=0
                p.on('pageerror',lambda e:errors.append(str(e)[:180]))
                p.goto(origin+'/networks')
                p.locator('#content').wait_for()
                expect(p.locator('#ranks tr').count()==33,'Incomplete field comparison.')
                for tab in p.locator('#tabs button').all():
                    tab.click()
                    for option in p.locator('#model option').all():
                        slot=option.get_attribute('value');i=int(slot);seen.add(i)
                        p.locator('#model').select_option(value=slot)
                        name=manifest['models'][i]['name']
                        expect(p.url.endswith('#'+name),'Wrong model selected.')
                        if i>=35:
                            p.locator('#forecastGrid').wait_for()
                            expect(p.locator('#forecastRows tr').count()==5 and
                                   p.locator('#forecastRows tr.changed').count()==1,'Expected five forecasts.')
                            if i==35:
                                cells=p.locator('#forecastRows td:last-child')
                                expect(all(c=='Pending' for c in cells.all_inner_texts()),'Forecast ran ahead of the player.')
                                p.locator('#reveal').click()
                                expect(all(c!='Pending' for c in cells.all_inner_texts()) and p.locator('#reveal').is_disabled(),
                                       'Forecast did not reach an outcome.')
                        else:
                            p.wait_for_function("document.querySelector('#seed').textContent.includes('Seed ')||document.querySelector('#seed').textContent.includes('unavailable')")
                            expect(p.locator('#results tr').count()==4 and 'Seed ' in p.locator('#seed').inner_text(),'Missing replay for '+name)
                            if study['models'][name].get('example'):
                                expect(p.locator('#seed').inner_text().startswith('Lab result reproduced'),'Replay mismatch for '+name)
                                matched+=1
                            if i in (5,6) or i==4:
                                expect(p.locator('#decision').is_hidden(),'Unexpected policy trace.')
                            elif p.locator('#decision').is_visible():
                                # Shown only for a unique, exact match to all eight Odin scores.
                                verified+=1
                                p.locator('#decision summary').click()
                                scores=p.locator('#decisions')
                                slider=p.locator('#particle')
                                back=p.locator('#resetParticle')
                                before=scores.inner_text();which=slider.input_value()
                                expect(scores.locator('tr').count()==4 and back.is_disabled() and
                                       1<=int(which)<=64,'Incorrect particle for '+name)
                                slider.press('Home' if which=='64' else 'End')
                                expect(back.is_enabled() and slider.input_value()!=which,'Particle selector failed.')
                                back.click()
                                expect(back.is_disabled() and slider.input_value()==which and scores.inner_text()==before,
                                       'Selecting a new particle altered the recorded policy.')
                                expect(p.evaluate("document.querySelector('#decision').scrollWidth<=document.querySelector('#decision').clientWidth+1"),
                                       'The decision scores overflowed the screen.')
                                p.locator('#decision summary').click()
                            if i in (5,6):
                                p.locator('#compareArt').click()
                                p.wait_for_function("document.querySelector('#artCheck').textContent.length>0")
                                expect(p.locator('#painted').get_attribute('aria-pressed')=='true','No paired battle art.')
                                p.locator('#painted').click()
                            elif not prepared and p.locator('#jump').is_enabled():
                                p.locator('#jump').click();prepared=True
                                expect(p.locator('#moment').inner_text().startswith('At '),'No observation at the selected change.')
                        expect(p.evaluate('document.documentElement.scrollWidth<=innerWidth+1'),'Comparison overflows at '+str(width))
                expect(not errors and seen==set(range(40)),'Browser replay failed. '+str(errors[:1]))
                expect(verified>0,'No exact tactical traces found.')
                if study.get('selection'):
                    p.locator('#training summary').click()
                    expect(p.locator('#trainingRows tr').count()==3 and p.locator('#origins div').count()==3,'Missing training evidence.')
                    expect(p.evaluate('document.documentElement.scrollWidth<=innerWidth+1'),'Training comparison overflowed.')
                    p.locator('#tryTrained').click()
                else:p.locator('#teams summary').click()
                if panel:=released_survey(root):
                    expect(p.locator('#survey').is_visible(),'Missing matched campaign outcomes.')
                    for i,group in enumerate(panel['groups']):
                        p.locator('#groupTabs button').nth(i).click()
                        values=p.locator('#surveyRows tr td:nth-child(2)').all_inner_texts()
                        expect([int(v.split('/')[0].replace(',','').strip()) for v in values]==
                               [group[k]['wins'] for k in ('trained','ally_off','enemy_off','both_off')],
                               'Incorrect victories for scenario group '+str(i))
                        expect(p.evaluate('document.documentElement.scrollWidth<=innerWidth+1'),'The chapter survey overflowed.')
                p.locator('#trialButton').click()
                p.locator('#impactSheet').wait_for(timeout=35000)
                expect(p.locator('#impactRows tr').count()==4,'Missing team comparison.')
                expect(p.locator('#teamShots button').count()==3,'Missing team replays.')
                for button in p.locator('#teamShots button').all():
                    button.click()
                    p.wait_for_function("document.querySelector('#seed').innerText.startsWith('Trial reproduced')")
                    expect(p.locator('#decision').is_hidden(),'Single decision leaked into the team comparison.')
                    expect(p.evaluate('document.documentElement.scrollWidth<=innerWidth+1'),'The team comparison overflowed the screen.')
                p.locator('#solo').click()
                expect(p.locator('#model').is_visible() and not errors,'Could not return to individual models.')
                reversals={k:m for k,m in study['models'].items() if (e:=m.get('example')) and e['full']['ally']!=e['without']['ally']}
                expect(p.locator('#seeTurn').is_visible()==bool(reversals),'Unexpected turning point control.')
                if reversals:
                    p.locator('#seeTurn').click()
                    for index in range(min(2,len(reversals))):
                        if index:p.locator('#next').click()
                        p.locator('body[data-cut][data-ready]').wait_for(timeout=25000)
                        key=p.url.split('#turning-point/')[-1]
                        expect(key in reversals and p.locator('#painted').get_attribute('aria-pressed')=='true',
                               'Missing painted reversal.')
                        text=p.locator('#summary').inner_text()
                        expect(('Victory with the model' in text)==bool(reversals[key]['example']['full']['ally']),
                               'Incorrect ending in the short replay.')
                        expect(p.evaluate("document.documentElement.scrollWidth<=innerWidth+1 && +document.querySelector('#cursor').max-Number(document.querySelector('#cursor').min)<=150"),
                               'The short replay exceeded the screen or time bounds.')
                    p.locator('#closeCut').click()
                    p.wait_for_function("document.querySelector('#seed').innerText.startsWith('Lab result reproduced')")
                    expect(p.locator('#cursor').get_attribute('min')=='0' and not errors,'Could not restore the full replay.')
                print('Network study ·',width,'px · 40 models ·',matched,'recorded starts matched ·',
                      verified,'verified first decisions · team, flight, camera and forecast replay passed')
                ctx.close()
        finally:browser.close()

if sys.argv[3]=='--check-study':
    check_study()
    sys.exit()


with ThreadingHTTPServer(('0.0.0.0',int(sys.argv[2])),partial(Game, directory=str(root))) as http:
    print(f'Serving game/ on http://0.0.0.0:{http.server_port}/')
    http.serve_forever()
PY
        ;;
    -h|--help)
        cat <<'HELP'
Isekai Battler · Odin and WebAssembly
./bootstrap.sh --setup-only     Install and verify the private studio
./bootstrap.sh                  Build an original campaign once, preserve an existing game
./bootstrap.sh --fresh          Archive the campaign, spend credits on a fresh Odin campaign
./run.sh                        Advance or resume one edition through Patchling
./run.sh --dry-run              Preview direction, game contracts, evidence and stages offline
./run.sh --status               Show progress and current checkpoint
./run.sh --usage                Print Patchling role and token receipts
./run.sh --report               Read the published playtest, pacing, careers and balance
./run.sh --profile              Measure the published overworld and battles in Chrome offline
./run.sh --record               Record the latest battle with its own audio offline
./run.sh --director             Record both cameras in sync from the published game offline
./run.sh --farewell             Replay a witnessed loss through Party with sound offline
./run.sh --refresh-device       Verify and install the complete v4 menu and renderer offline
./run.sh --refresh-layout       Test and install the studio's latest responsive CSS offline
./run.sh --refresh-renderer     Verify and install the fixed browser drawing adapter offline
./run.sh --refresh-trials       Retest preview controls and fill missing loss studies offline
./run.sh --scan                 Recompile and sample published play without credits
./run.sh --check                Recompile and run the full release lab offline
./run.sh --check-device         Compare preview files with the host's trusted hashes
./run.sh --retry                Resume locally until the next required paid stage
./run.sh --resume               Explicit paid continuation after an interrupted request
./run.sh --repair               Explicit paid continuation after the correction allowance
./bootstrap.sh --serve          Serve game/ on 0.0.0.0 with PORT defaulting to 8787
./bootstrap.sh --check-study    Replay all 40 trained models in a local browser offline
./run.sh --test-teams           Compare teams, gear and individual networks offline.
./bootstrap.sh --serve-preview  Also serve /live, /networks, /designs, /playtest/ and the verified films
./bootstrap.sh --designs        Print the interactive menu studies as HTML
                                /designs has the three interactive layouts.
                                /live#impact shows collision and replay checks.
                                /live#view=tree opens Class paths when available.
                                /live#view=phone-try shows a mobile purchase preview.
./run.sh --save-networks       Save the live ParticleGAN generators and latent tables in networks/
./run.sh --check-networks      Check all bundles and show the next seed, offline
NETWORK_LIBRARY=none ./bootstrap.sh --fresh    Ignore retained generators for this new campaign
NETWORK_LIBRARY=<sha256> ./bootstrap.sh --fresh    Use one verified generator bundle
./bootstrap.sh --workflows      Restore missing workflow definitions and local skill files
./bootstrap.sh --check-workflows Validate saved graphs and run offline projections
./bootstrap.sh --verify-art     Rebuild all published motion sheets offline and compare hashes
ART_PACK=example ./bootstrap.sh --save-assets    Archive current models, graphics and workflows
ART_LIBRARY=example ./bootstrap.sh --check-assets  Check the local art pack offline
ART_LIBRARY=example ./bootstrap.sh --fresh       Use a saved cast for a new campaign

The project needs x86-64 Linux, uv, curl, bubblewrap with user namespaces, Python 3,
GNU coreutils with mv --exchange and a working Chrome or Chromium sandbox. Bootstrap
installs the checksum-pinned Odin dev-2026-12 compiler locally. It uses a local
wasm-ld when installed. The verified Ubuntu linker fallback needs libLLVM 21.
The free-standing target uses one Odin package and the same game.wasm for the
Python self-play lab and browsers. Version 4 actors.bin carries 40 trained ParticleGAN
generators. Four team policies mix with eight march, eight officer and eight troop
specialists through four learned gates. Terrain, physical flight and camera direction
have their own generators. Five more estimate the objective and the prospects of
each commander from an isolated clash preview. The forecasts are estimates.
Practice uses a second copy of the compiled game with its own state. If two
orders first leave the same allied HP, troops and survival, Follow shows the
first later clash where those differ. It checks up to four more clashes in the
current scenario with no new orders. Enemies and positions may differ. The
training switch stays with the original clash since a different army might
never reach the same later battle. The predicted map result is an estimate.
It cannot spend Gold, advance the campaign or change a player's save.
The Python studio simulates trajectories and camera compositions, compares a
fixed shot against learned framing, then refits on actual browser inputs. These
are framing proxies. Player enjoyment still needs a human review. The release
test removes each visual generator on identical frames and measures changed pixels.
It also plays identical battles with and without camera moves. It checks turn
order, impacts and outcomes, counts newly cropped subjects and measures framing
at 30 Hz. Later reviews get these comparisons alongside the screenshots.
Select Director and Fixed camera on /live to compare the same moment.
During a build /playtest/networks compares both armies on the latest accepted
preview. At release /networks#teams opens the same test against the final models.
The longer post-release study covers 900 fresh parties per scenario. It compares
2,700 starts in four conditions. Find its per-scenario counts on /networks#teams
and in the next planning brief. The same test compares 216 gear choices on
the starting seed across all three scenarios. A final 89,100 games remove each
of the 33 tactical and terrain models individually on the same 2,700 starts.
Open /networks#impact for the per-scenario ranking, allied wins gained and
lost, and links to each separate replay. The team and individual comparisons
share their baseline for 99,900 complete games. See ./run.sh --report for the
timing of the first differences. Reproduce both studies with ./run.sh --test-teams
or --check.
Open /networks#training to see the actual self-play and which side, if any,
adopted fresh tactics. This appears after the next eight-combination tournament.
Open /networks#turning-point for a short, synchronized replay. It selects a verified
change in the winner and cuts to an officer's fall, hit or split. Next example
alternates wins and defeats while both are available. Explore model shows the full
clock, exact model name, score samples and matched results where available.
The /networks page replays one change at a time using two private browser copies
of the published simulation. Enter through /live or by a model name such as
/networks#ally_escort_2. Inspect paired routes, physical contacts and forecasts.
Each published study.json lists measurements, a matched example when available
and model fingerprints. The interactive comparison checks the final party,
victory, Gold and clash counts against its featured start before displaying it.
During review, Patchling also sees blind comparisons of the same game ticks.
It can pick a framing for duels, volleys, magic, decisive strikes and losses,
or skip a tie. A loss comparison uses the exact deployment and frame of a
witnessed casualty when available, even late in the scenario.
Those choices influence the camera fit for similar shots. View the selected
rows on /live and see networks/README.md for how the lab measures framing.
The trained generators and their particles are saved without player data under networks/<SHA-256>/.
To reuse elsewhere, copy actors.bin and networks.json from the game into that
matching folder and set NETWORK_LIBRARY to the SHA-256 for --fresh. The previous
five- and seven-model formats can seed a fresh build too. Balancing starts again from neutral.
The device adapter handles input, responsive DOM controls, canvas primitives, audio, storage and a fixed step clock.
The game is Odin. Never hand-edit game/ to steer a later pass.

Set OPENAI_API_KEY in .env or your environment. Each new generation can be billed.
Patchling CLI is the only code authoring path. GPT-6.3 Astra xhigh authors all
design documents, reviews, rules, scenes, words, music and fixes. Local source
ranking and the local patch matcher run first. Only merging an unmatched patch
may call gpt-6-luna. Literal merge auditing rejects unproposed lines. Each pass
stores routing.json, application.json, filter.json and the proposed diff when
available. Patchling 0.9.9 keeps a private recovery directory per proposal.
It tries anchored matches and only sends eligible unresolved windows to Luna.
The v2 receipt includes hunk decisions and the next repair receives bounded
mismatch evidence. Compiler and browser checks stay in the isolated studio. For an isolated rejected file the lab can restore line breaks in
unchanged outer context only when the location is unique. Patchling then replays
the same additions and deletions offline and the lab checks every output byte. Provider records determine actual charges. PATCHLING_GENERATION may
be background (default) or chat. PATCHLING_COMPLETION_WINDOW may be soonest
(default), 2h or 8h for background. Pending submissions are never auto-reordered.

A new campaign runs a blueprint, plan, Nanoodle, an Odin physics kernel, gameplay, scenes,
independent UX review, UX, map, performance, battle motion, sound and legibility. Later calls
retest the same solver and its effect on actual hits. They start with a browser survey
and a fresh plan, followed by gameplay, review and the focused passes. Each edition relearns from simulated battles, compares held-out worlds,
and checks actual browser frames on desktop and phone. The planner sees the
published observations on the next call. Every playable pass tests real travel,
several fights and map returns on both screens. The lab samples every game tick
at 30 Hz, then replays suspect steps and the opening fight at 60 Hz on release.
It checks for sudden shifts, briefly visible text, missing targets and mismatched
outcomes. The legibility pass also receives the audio pass's latest measurements.

Patchling writes kinetics.odin before the first combat simulation. The studio
tests moving circles, glancing blows, recoil, friction and fast crossings against
an independent calculation. In three actual opening fights it saves motion just
before contact, repeats that step, then redirects a body on a private copy.
The replay counts hits prevented and immediate changes to the units involved.
See ./run.sh --report for the released game or /live#impact during generation.
A fresh campaign uses a separate save. --refresh-renderer only works
with an edition that already has a compatible game and menu interface.
Use --refresh-device to update matching HTML, CSS and JavaScript together
on a released v4 game. The same screen and gameplay checks run on a private
copy before an atomic swap. It retains the original in the scan folder.
This operation uses no paid calls. Customized device files block the swap.

Performance profiles the current game just after map art, sends the timings and
browser call counts to a separate Patchling pass and repeats both tests. When a
scene runs close to the frame budget, a private browser also isolates the cost
of lines, lights, sprites, ovals and text at identical game ticks. These probes
are diagnostic only. All timed comparisons use complete frames. Matched seeds,
powers, promotions and outcome checks protect the simulation. Two paired runs
must reproduce a substantial slowdown before a timing repair. A second comparison
times 648 scenarios including 162 exploratory trials in alternating order, with
the same seeds and weights. It checks training traces and terrain as well.
The full offline check repeats those trials on fresh seeds. Display measurements
pool four paced runs per build, alternating the order on both screen sizes. Later stages see
the measurements. The release and --check repeat the tests on trained actors.
They also run the public adapter at 1× with sound on, timing the first 30 seconds
or until the next decision. --profile includes this real-time test too.
--report separates rapid redraw stress times from display-paced intervals and
callback costs in headless Chrome. The phone test uses a touch viewport at DPR 2
on this computer. Device performance may differ. --profile runs only these tests.
The device accepts all camera deltas immediately and draws once per display cycle.
Its bounded sprite cache checks the exact source pixels and colors on reuse.
The browser prepares the original still images as they load. Sound-on timing
also records isolated slow frames with the current caption and elapsed time.
An interval of 80 ms or more triggers one extra sound-on playthrough on that
screen. The lab compares the same occurrence of the visible action and keeps
the original measurements. Release and --check include both results in the
next plan without a paid retry. Standalone --profile saves a separate report.
--refresh-renderer can update an older publication after a full offline test,
including 60 identical canvas pictures and controls, matched runs and a fresh
timing comparison. It preserves custom device scripts, Odin, models and saves.
Use PATCHLING_ADD_PERFORMANCE=1 ./run.sh --retry to add the stage to a pending
default plan from an older script before later stages start. This command stops
before a new paid call. Resume the edition with ./run.sh as usual.

Council choices name the commander and show the cost of their plan. A fixed
Now / Next strip identifies map turns and separate actions during a clash.
Earn and spend Gold, recruit anonymous
conscripts, equip individual commanders and see the cost of losing an officer. The
next council carries the previous verdict and the officer who brought you there.
The lab replays spending before that verdict and checks both amounts on reload.
Each pass compares the two deployments on 48 matched starts per mission. The
final tournament uses a separate 84 starts per plan and checks for at least
four wins and four losses on each. These are playtest checks. Neither test
changes the result of a player's campaign.
The full offline check saves replay measurements for that exact build, including
newly detected defects, even if they would now block publication. Each iteration
is idle on the field. A time-stopping council opens before each scenario.
Compare two actual hex layouts, cycle the formation or scout before deploying.
Earned class choices open at safe holds. Defer an upgrade with Later,
or pay for either branch. Optional powers use Intervene at the top. The bottom
ribbon is reserved for intentions, results and losses. A saved dialog resumes
at the same instant. Automatic prompts never choose for the player.
The lab measures next-battle effects by forking at a promotion, replays each
scenario both ways, and checks matched campaign odds before publishing.
Start with four armed commanders and 5 Gold. Shop lets you equip any of them
before deploying. Three accessories per hero add distinct triggers. Buying an
item equips it. Cancel a purchase or permanent promotion without spending Gold.
Party, Shop and Inventory share the same loadouts. Inventory lists the party's
owned items. Select an entry to store it or equip it again for free. A fallen
officer's equipment stays with that officer. The lab checks each item's owner,
price, paid purchase, storage and free return. It also tests cancel and reload
on phone and desktop. Each company occupies its own hex and decides its route. The simulation checks occupation and steps
per commander before contact. Combat remains fully automatic.
Four seeds and 16 class paths give 320 baseline campaigns, plus 1,536
crossing both layouts with three formations and four equipment choices.
The report keeps the baseline counts and shows examples of paths found
only in those additional campaigns. Before testing the selected settings
on new starts, the lab screens the incumbent and 12 proposed schedules
against both fresh layouts and parties carrying losses between missions.
Settings that pass both tests also face a 12-chapter survival check on
36 other starts per strategy before selection.
The lab compares each of 12 items with saving Gold on identical deployments.
It also tests surviving parties with earned classes in chapters two and three.
Both copies have paid the same price. One wears the item and one removes it.
New price training gives those trials up to 35% weight, with less for small
samples. It compares ParticleGAN price lists using independent fresh starts
and returning parties. Prices stay fixed for the edition. A new campaign starts
with neutral prices, even when reusing learned weights.
At each later council the release lab tries all six combinations of formations
and plans on identical returning parties. It counts how often switching one
choice changes the winner or who survives. The next planner sees how many pairs changed the battle sites, party, treasury
or results over three maps. Presentation still needs a human review.
A separate set of 84 starts per layout compares the two arrangements of each
mission. The browser replays naturally occurring deaths to inspect visible consequences.
Even when the usual party survives, the visual review looks for an officer's
last stand in other starts. It follows the same person through impact, the
hold, the next deployment and their place on the roster, on both screens.
One ./run.sh invocation aims to publish one complete edition. Repeat with
while ./run.sh; do :; done
Each repetition spends credits. The first error stops that shell loop. Use
PATCHLING_PASSES=gameplay,review,performance,motion,legibility for a shorter pass list.
Plan and gameplay remain, plus blueprint and scene for the first edition.
The default budget is eight automatic corrections per edition. An Odin pass
can use two general corrections and up to four corrections in total, including
narrow compiler or patch fixes. An early compiler fix leaves room for the
balance check after the simulation first runs. Set PATCHLING_REVISIONS=0 through 5 for a
strict per-pass limit. Zero disables automatic corrections. Planning and
review documents allow at most three corrections. Final release tests
can request up to four corrections by default. Every correction counts
toward the same edition budget. An explicit --repair or
--resume allows a new correction budget, or one repair if set to zero.
Inspect --status and --usage before explicitly resuming any interrupted provider job.

NANOGPT_API_KEY enables separately billed Nanoodle Workflow.run art jobs.
ART_MODE=local skips paid graphics. ART_CAST_LIMIT defaults to 5. Choose
ART_CAST_LIMIT=8 on later editions for up to three new deployed rivals per run.
The v4 loop scouts chapters on both roads and asks the planner for missing
characters with IDs 5 through the limit (field IDs end at 9). Reuse their portraits,
battle cels and rigs on subsequent runs. See ./run.sh --dry-run before buying.
Stock portraits use
warm daylight. A thumbnail check for strong violet casts or heavy underexposure can
commission one extra Krea attempt per flagged portrait before starting poses and rigs.
Both results are cached by request. Custom prompts keep their original behavior.
A planned opening can include four heroes and the rival. The principal and
panorama workflows paint the cast and battleground. A new plan can supply
two missing landscapes for the second and third objectives and one mounted
role per edition, if a real class or rival calls for a mount. These can cost two
additional panorama orders and up to one cavalry and one gallop order.
Saved packs use their own art without buying the missing alternatives.
Duel and company produce
six registered HD combat drawings each. Encore adds six more poses including
the follow-through, celebration and fallen pose. Landmarks and terrain supply
the painted overhead board. All graphs run through the Nanoodle package.
New stock miniatures use painted contours and cel shading. The original
stock prompt updates in memory. Custom workflows and saved files stay
intact. Existing orders for the same portrait still use their receipts.
ART_MESH=off omits 3D poses. NANOODLE=1 also commissions a concept reference.
For a saved library, set ART_LIBRARY on the fresh build and the later calls
where you want library-only art. Keep assets/, networks/, workflows/ and .agents/ across
resets. An existing campaign and its checkpoints move into .isekai/archive/
only on an explicit --fresh. The preview server continues serving the previous
game until a complete replacement ships. While a new edition is underway,
/playtest/ opens the latest build to pass both desktop and phone checks,
including accepted release corrections. It may still be awaiting balance tests.
Each test build uses a separate save. Reopen /playtest/ for an update or
/ for the release.
Open Overworld and battle performance on /live for desktop and phone measurements
from before tuning, after the Odin performance pass and on the latest release.
Both servers revalidate public art by content on reload. Unchanged PNGs can
stay in the browser cache. Code, campaign data and playtests remain uncached.
Only the final edition carries campaign saves forward.
Rebuilds preserve .env, existing art packs, workflow edits, toolchain and caches.
New editions always include the current browser controls. If only the studio's
stylesheet changed after publishing, --refresh-layout runs a full check on a copy
and updates only bridge.css after verifying gameplay and phone stability. It saves
the prior CSS under .isekai/scans/ and refuses to overwrite a customized stylesheet.
The map accepts mouse or one-finger drag, wheel, +/- keys and two-finger pinch.
Each publication records a real browser playthrough with audio. Set RECORD_PREVIEW=0
to skip local encoding. /director.mp4 shows the same fight at the same instants,
with the learned camera above and a fixed view below. /watch.mp4 shows the
interactive journey including the menus. /farewell.mp4 follows a real loss through
the report to the fallen officer in Party. It uses a witnessed loss from this
edition's desktop test at 1× with no skips. If nobody fell with a verified
farewell and saved absence, there is no clip. Each film is decoded before release.
The studio compares individual missions and whole campaigns. It fits the teams, specialists,
routers and terrain, compares their effects and tests 12 ParticleGAN settings.
It ranks the candidates again on 54 unseen starts, screens all 12 against
fresh and returning parties and checks one challenger on 72 separate starts.
After selection, 180 fixed starts per strategy measure changes
since the previous edition, including finale results for parties missing a hero.
The five strategies cover saving Gold, buying earned promotions, and buying
each of three accessories for a rotating commander before pursuing promotions.
The lab also follows 108 parties per approach through 12 consecutive
deployments. It compares saving, paid revival, rotating plans and class
investment. At least one managed approach must still field two officers
in a quarter of the trials on each of the last three maps, win at least
five times per map and leave fewer than half the parties alone and
losing for six consecutive maps. Read --report for all counts.
The offline check also removes each model in turn to measure its effect on play.
Measurements in .isekai/scans/ inform the next plan only for the corresponding
edition. --report shows the latest checks. Original receipts remain unchanged.

The lab tests map coverage, Gold spending, 16 class paths, skill use
within 20 clashes of promotion, visible movement, target and impact, message
duration, save/load and frame time. It follows up to nine fights per playable
pass. At release it covers three chapter endings or ten minutes of campaign
time on each screen, including a different deployment and a promotion if earned.
It rotates a phone during an attack and compares the same games with and without
sound. The visible miracle buttons must agree with Odin throughout the opening
fight. The lab tries the last legal tap and checks that a late tap spends nothing.
These checks give GPT-6.3 evidence for its next plan. They cannot measure fun.
HELP
        exit 0
        ;;
    --setup-only|--fresh|'') ;;
    *) echo "Try ./bootstrap.sh --help" >&2; exit 2 ;;
esac

for tool in uv flock timeout diff bwrap curl tar sha256sum; do
    command -v "$tool" >/dev/null || { echo "Missing $tool. Install it first (uv from https://docs.astral.sh/uv/)." >&2; exit 1; }
done
if [[ $(mv --help) != *--exchange* ]]; then
    echo "Atomic publication requires GNU mv with --exchange (coreutils 9.5+)." >&2
    exit 1
fi
mkdir -p .isekai/rounds
exec 9>.isekai/lock
flock -n 9 || { echo "Another build is in progress." >&2; exit 1; }
if [[ ! -e .gitignore ]]; then
    printf '%s\n' '.env' '.env.*' '.isekai/' > .gitignore
fi

venv="$PWD/.isekai/venv"
(
    unset OPENAI_API_KEY NANOGPT_API_KEY
    art_studio seed
    odin_setup
    if [[ ! -x $venv/bin/python ]]; then
        uv venv --python 3.13 "$venv"
    fi
    # Pin the tested CLI, including its offline matcher and merge flags.
    patchling=${PATCHLING_SOURCE:-"patchling @ https://github.com/255BITS/patchling-py/archive/e88cbb6b85c2c2f016aa437f84862b76406394d1.tar.gz"}
    uv pip install --python "$venv/bin/python" --torch-backend cpu --link-mode copy \
        "$patchling" openai==3.68.0 python-dotenv==1.2.4 \
        particlegan==0.18.0 torch==2.15.0 playwright==1.66.0 \
        nanoodle==0.9.2 pillow==13.0.0 wasmtime==51.0.0 imageio-ffmpeg==0.8.2
    "$venv/bin/patchling" --version
    help=$("$venv/bin/patchling" --help)
    [[ $help == *--apply-reasoning-effort* && $help == *--generation-timeout* && $help == *--openai* && $help == *--openai-background* && $help == *--openai-completion-window* && $help == *--local-first* && $help == *--anchored-context* && $help == *--save-diff* && $help == *--apply-json* ]] || {
        echo "PATCHLING_SOURCE must provide OpenAI background windows, effort, timeout, local-first, anchored-context, apply-json and save-diff." >&2
        exit 1
    }
    apply_help=$("$venv/bin/patchling-apply" --help)
    [[ $help == *--recovery-dir* && $help == *--repair-pending* && $help == *--diagnostics* && $help == *--diagnostic-excerpts* && $apply_help == *--resume* && $apply_help == *--diagnostics* ]] || {
        echo "This loop needs Patchling 0.9.9 with v2 diagnostics, checkpointing and offline resume." >&2
        exit 1
    }
    if [[ ! -x /opt/google/chrome/chrome ]]; then
        "$venv/bin/playwright" install --only-shell chromium
    fi
    "$venv/bin/python" -I - <<'PY'
from pathlib import Path
from particlegan import GANTrainer, get_recipe
from nanoodle import Workflow
import wasmtime
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    channel = 'chrome' if Path('/opt/google/chrome/chrome').is_file() else None
    b = p.chromium.launch(channel=channel, chromium_sandbox=True)
    print('Playtest browser ready:', b.version)
    b.close()
PY
)
art_studio check
./run.sh --check-device
if [[ ${1:-} == --setup-only ]]; then exit; fi
if [[ ${1:-} == --fresh ]]; then
    generation_settings >/dev/null
    art_studio preflight
    if [[ -f game/actors.bin ]]; then ./run.sh --save-networks; fi
    if [[ -d networks ]]; then ./run.sh --check-networks; fi
    # Only this explicit option retires a campaign. Preserve recovery data
    # outside all active input paths and keep the build lock through reset.
    "$venv/bin/python" -I - <<'PY'
from pathlib import Path
from dotenv import dotenv_values
import os, tempfile
env=dotenv_values('.env',interpolate=False)
def envval(key):return (os.environ.get(key) or env.get(key) or '').strip()
if not envval('OPENAI_API_KEY'):
    raise SystemExit('Set OPENAI_API_KEY before starting over. Current build preserved.')
lab=Path('.isekai')
archive=lab/'archive'
inputs=[Path('game'),Path('gameplay.mp4'),Path('director.mp4'),Path('farewell.mp4')]+[lab/k for k in
        ('rounds','scans','pending-plan.json','blueprint.json','retry','rejected.txt')]
if any(p.is_symlink() for p in [lab,archive,*inputs]):
    raise SystemExit('Cannot archive a linked campaign path. Current build preserved.')
archive.mkdir(mode=0o700,exist_ok=True)
d=Path(tempfile.mkdtemp(prefix='campaign-',dir=archive))
moved=[]
try:
    if (Path('game/index.html').is_file() and Path('game/edition.json').is_file()):
        with tempfile.NamedTemporaryFile(mode='w',dir=lab,delete=False) as fp:
            fp.write(d.name+'\n')
        os.replace(fp.name,lab/'previous-live')
    for p in inputs:
        if p.exists():
            p.rename(d/p.name)
            moved.append(p)
    (lab/'rounds').mkdir(mode=0o700)
except BaseException:
    for p in reversed(moved):
        (d/p.name).rename(p)
    raise
print('New campaign. Previous work retained privately in',d)
PY
fi
if [[ -e game || -L game ]]; then
    echo "Preserved existing game/. Use ./run.sh for the next round."
    exit
fi
exec 9>&-
exec ./run.sh --init
