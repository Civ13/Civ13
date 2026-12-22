"""DMM export of a verified chapter bundle: what each authored room becomes in Civ13.

The rooms and their furniture come from rooms.py; the turfs, lights and
half-swallowed furniture are in code/modules/1713/liminal/backrooms_rooms.dm.

Slice 3 of docs/liminal/SOURCE-AND-ACCEPTANCE.md writes a static map.dmm, a
semantic sidecar, pins and a parse-back proof, with complete.json last; doors are
open apertures and objectives exist only in the sidecar. With mode='escape'
(slice 4) the same layout is bound to the Liminal Facility round: the map
metadata, start landmarks, route marker, service panel, sealed egress gate and
extraction area are placed from the plan's anchors and links.
"""
import hashlib
import json
from pathlib import Path
import re
from .catalog import ARCHETYPES,PLANS
from .common import canonical_hash
from .io import read_json,new_output,json_text
from .rooms import ASSETS,covered,VERSION as ROOMS_VERSION,WALL_LOOKS,pick

EXPORTER_VERSION='liminal-dmm-export/0.2.0'
KEY_LETTERS='abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ'
EXPORT_FILES=('map.dmm','sidecar.json','export-manifest.json','parse-back.json')
MODE_VERSION='liminal-escape-mode/0.3.0'
# Types defined in code/game/objects/map_metadata/liminal_facility.dm and
# code/modules/1713/liminal/liminal_round.dm.
ESCAPE_TYPES=dict(metadata='/obj/map_metadata/liminal_facility',spawn='/obj/effect/landmark{name = "JoinLateLiminal"}',
                  area='/area/caribbean/liminal',extraction='/area/caribbean/liminal/extraction',gate='/obj/structure/liminal_gate',
                  FOUND_MARKER='/obj/structure/liminal_marker',SERVICE_DONE='/obj/structure/liminal_marker/service',
                  threat='/obj/effect/landmark{name = "LiminalThreat"}')
AREA='/area/caribbean/roofed'
WALL='/turf/wall/backrooms'
WALLS={'paper':WALL,'rot':WALL+'/rot','tile':WALL+'/tile','block':WALL+'/block'}
CARPET='/turf/floor/carpet/backrooms'
FLOORS={'carpet':CARPET,'damp':CARPET+'/damp','grey':CARPET+'/office','redcarpet':'/turf/floor/carpet/redcarpet','bluecarpet':'/turf/floor/carpet/bluecarpet',
        'steel':'/turf/floor/plating/steel','concrete':'/turf/floor/plating/concrete','white':'/turf/floor/plating/white','marble':'/turf/floor/plating/marble/tile',
        'pool':'/turf/floor/plating/backrooms_pool','flooded':'/turf/floor/plating/backrooms_pool/flooded',
        **{f'treads{i}':'/turf/floor/plating/backrooms_treads' for i in range(4)}}
SWALLOWED='/obj/structure/swallowed'
DESK_TOP=8    # pixels a thing on a desk is raised by
WALL_FRONT=-5 # pixels a thing on a wall hangs below the middle of the wall tile
# Ceiling lights sit on a grid, like the ceiling tiles they are set into.
LIGHT='/obj/structure/lamp/lamp_big/alwayson/backrooms'
DEAD_LIGHT=LIGHT+'/dead'
LIGHT_GRID=(5,4)
LIGHT_DEAD={'ON':0,'PATCHY':3,'DIM':0}  # one light in this many is dead; DIM rooms have a single light
THREAT_ROLES=('HUB','TRANSITION','LOWER')
THREAT_MIN_DISTANCE=12  # tiles from every spawn to the threat site
DIRS=((0,1,1),(0,-1,2),(1,0,4),(-1,0,8))  # dx, dy, BYOND dir and wall junction bit


class ExportError(ValueError):
    def __init__(self,code,detail):self.code=code;super().__init__(code+': '+detail)


def _object(path,**variables):
    """A map object with its variables, leaving out the ones at their usual value."""
    usual=dict(dir=2,pixel_x=0,pixel_y=0,density=0,turned=0)
    text='; '.join(f'{k} = {v}' for k,v in variables.items() if usual.get(k)!=v)
    return path+('{'+text+'}' if text else '')


def furniture(o,solid=False):
    """The map text of one authored piece."""
    path,_=ASSETS[o['asset']];fate=o.get('swallowed');lift=DESK_TOP if o.get('raised') else WALL_FRONT if o.get('hung') else 0
    if fate and o.get('raised') and fate['into']==2:return _object(path,dir=o['direction'],pixel_y=lift-fate['depth'])  # goes down with its desk
    if o['asset'] in WALL_LOOKS and not fate:return _object(SWALLOWED,prop=path)  # a door that is only a picture on the wall
    if fate:return _object(SWALLOWED,prop=path,into=fate['into'],depth=fate['depth'],dir=o['direction'],turned=fate.get('turned',0),pixel_y=0 if o.get('hung') else lift,density=int(solid))
    # The big pump's own collision box stands a tile east of its picture.
    if o['asset']=='boiler':return _object(path,dir=o['direction'],bound_x=0)
    return _object(path,dir=o['direction'],pixel_y=lift)


def _floor(key,room,local):
    """A floor turf. The worn patches of the carpet are chosen per tile, and always the same."""
    path=FLOORS[key];n=pick('floor',room,*local)
    if key in ('carpet','grey') and n%5==0:return path+'{icon_state = "%s%d"}'%('carpet' if key=='carpet' else 'office',1+n//5%3)
    if key=='damp' and n%3:return path+'{icon_state = "damp%d"}'%(n%3)
    if key.startswith('treads') and key!='treads0':return path+'{icon_state = "%s"}'%key
    return path


def build_cells(doc):
    """Return {(x, y): (object texts..., turf, area)} for the blueprint, plus semantic notes."""
    if doc['content_version']!=ROOMS_VERSION:raise ExportError('VERSION','the plan was made from other rooms')
    blueprint=doc['blueprint'];width,height=blueprint['width'],blueprint['height'];rows=blueprint['rows']
    if blueprint.get('row_zero')!='SOUTH' or len(rows)!=height or any(len(r)!=width for r in rows):raise ExportError('BLUEPRINT','shape')
    owner={};floor={};walls={};objects={};filled=set()
    for room in doc['rooms']:
        if room['rotation']!=0:raise ExportError('ROTATION','only unrotated rooms are exported')
        plan=PLANS[room['archetype']];ox,oy=room['origin']
        for lx in range(plan['width']):
            for ly in range(plan['height']):
                p=(ox+lx,oy+ly)
                if p in owner:raise ExportError('OVERLAP',f'{p} claimed by {owner[p]} and {room["id"]}')
                owner[p]=room['id']
        for (lx,ly),key in plan['floor'].items():floor[(ox+lx,oy+ly)]=(key,room['id'],(lx,ly))
        for (lx,ly),key in plan['walls'].items():walls[(ox+lx,oy+ly)]=key
        for o in plan['objects']:
            objects.setdefault((ox+o['position'][0],oy+o['position'][1]),[]).append(o)
            filled.update((ox+x,oy+y) for x,y in covered(o))
    cells={};apertures=[]
    for y in range(height):
        for x in range(width):
            sem=rows[y][x];p=(x,y);here=objects.get(p,[]);solid=[o for o in here if ASSETS[o['asset']][1]]
            if sem in 'VW':
                if sem=='V' and (here or p in owner):raise ExportError('VOID','room content on a void cell '+str(p))
                if any(not o.get('hung') for o in here):raise ExportError('WALL_CONTENT',f'furniture inside wall {p}')
                skin=walls.get(p,'paper')
                joined=sum(bit for dx,dy,bit in DIRS if not (0<=x+dx<width and 0<=y+dy<height) or rows[y+dy][x+dx] in 'VW')
                turf=WALLS[skin]+'{icon_state = "%s%d"}'%(skin,joined)
            elif sem=='F':
                if p not in floor:
                    if p not in owner:raise ExportError('UNOWNED_FLOOR',str(p))
                    # A doorway cut through a wall takes the floor of the room it leads out of.
                    apertures.append(p);here=[]
                    beside=[floor[q] for q in ((x-1,y),(x+1,y),(x,y-1),(x,y+1)) if q in floor and owner[q]==owner[p]]
                    turf=_floor(beside[0][0],owner[p],p) if beside else FLOORS['carpet']
                elif solid:raise ExportError('WALKABLE_BLOCKED','blocking asset on walkable '+str(p))
                else:turf=_floor(*floor[p])
            elif sem=='B':
                if not solid and p not in filled:raise ExportError('UNMAPPED_SOLID','solid cell without an asset '+str(p))
                turf=_floor(*floor[p])
            else:raise ExportError('BLUEPRINT','unknown cell '+repr(sem))
            cells[p]=(*(furniture(o,ASSETS[o['asset']][1] and not o.get('hung')) for o in here),turf,AREA)
    return cells,dict(apertures=sorted(apertures),owner=owner)


def gated_cells(doc,notes):
    """Aperture cells on the far side of each flag-gated link: one sealed line per link."""
    owner=notes['owner'];apertures=set(notes['apertures']);out={}
    for link in doc['links']:
        if not link['requires_flags']:continue
        a,b=link['a']['room'],link['b']['room']
        line=sorted(p for p in apertures if owner.get(p)==b and any(owner.get(q)==a and q in apertures
                    for q in [(p[0]+1,p[1]),(p[0]-1,p[1]),(p[0],p[1]+1),(p[0],p[1]-1)]))
        if len(line)!=link['width']:raise ExportError('GATE','gated link '+link['id']+' has no sealable aperture')
        out[link['id']]=line
    return out


def _free_floor(doc,cells,notes,added,room_id):
    """Walkable cells of a room with no object, anchor or aperture, sorted."""
    rows=doc['blueprint']['rows'];apertures=set(notes['apertures'])
    return sorted(p for p,owner in notes['owner'].items() if owner==room_id and rows[p[1]][p[0]]=='F'
                  and len(cells[p])==2 and p not in added and p not in apertures)


def _nearest(cells,point):
    return min(cells,key=lambda p:((p[0]-point[0])**2+(p[1]-point[1])**2,p))


def room_lights(doc):
    """{cell: light text}: the ceiling lights of every room, on their grid. A light hangs over whatever is below it."""
    rows=doc['blueprint']['rows'];out={}
    for room in doc['rooms']:
        a=ARCHETYPES[room['archetype']];ox,oy=room['origin'];w,h=a['width'],a['height'];light=a['tags']['light_intent']
        grid=[(ox+x,oy+y) for y in range(h//2%LIGHT_GRID[1],h,LIGHT_GRID[1]) for x in range(w//2%LIGHT_GRID[0],w,LIGHT_GRID[0])]
        inside=[(ox+x,oy+y) for x in range(w) for y in range(h) if rows[oy+y][ox+x] in 'FB']
        # A light that would be inside a wall moves to the open tile beside it.
        grid=sorted({_nearest(inside,p) for p in grid})
        if light=='DIM':grid=[_nearest(inside,(ox+w//2,oy+h//2))]
        dead=LIGHT_DEAD[light];lit=[p for p in grid if not dead or pick('light',doc['seed'],room['id'],*p)%dead] or grid[:1]
        for p in grid:out[p]=LIGHT if p in lit else DEAD_LIGHT
    return out


def room_distances(doc,start_rooms):
    """Link hops from any start room through ungated links: a room reached only
    through a flag-gated link is not reachable before the tasks are done."""
    dist={r:0 for r in start_rooms};todo=list(start_rooms)
    while todo:
        r=todo.pop(0)
        for l in doc['links']:
            if l['requires_flags']:continue
            for a,b in ((l['a']['room'],l['b']['room']),(l['b']['room'],l['a']['room'])):
                if a==r and b not in dist:dist[b]=dist[r]+1;todo.append(b)
    return dist


def threat_site(doc,cells,notes,added):
    """One cell in the reachable THREAT_ROLES room farthest from the spawns that
    holds no spawn, objective or exit, at least THREAT_MIN_DISTANCE tiles from
    every spawn; None when no room qualifies."""
    reserved={s['room'] for s in doc['spawns']}|{o['room'] for o in doc['objectives']}|{e['room'] for e in doc['exits']}
    spawns=[]
    for s in doc['spawns']:
        r=next(r for r in doc['rooms'] if r['id']==s['room']);spawns.append((r['origin'][0]+s['local_at'][0],r['origin'][1]+s['local_at'][1]))
    dist=room_distances(doc,sorted({s['room'] for s in doc['spawns']}))
    best=None
    for room in sorted(doc['rooms'],key=lambda r:r['id']):
        a=ARCHETYPES[room['archetype']]
        if a['role'] not in THREAT_ROLES or room['id'] in reserved or room['id'] not in dist:continue
        far=[p for p in _free_floor(doc,cells,notes,added,room['id']) if all(abs(p[0]-q[0])+abs(p[1]-q[1])>=THREAT_MIN_DISTANCE for q in spawns)]
        if not far:continue
        ox,oy=room['origin'];p=_nearest(far,(ox+a['width']/2,oy+a['height']/2))
        key=(dist[room['id']],room['id'])
        if best is None or key[0]>best[0][0]:best=(key,p,room['id'])
    return (best[1],best[2]) if best else (None,None)


def escape_cells(doc,cells,notes):
    """Bind the static cells to the Liminal Facility escape round."""
    rows=doc['blueprint']['rows'];owner=notes['owner'];added={}
    def place(p,what,label):
        if rows[p[1]][p[0]]!='F':raise ExportError('ANCHOR',label+' not on walkable floor '+str(p))
        if p in added and what!=ESCAPE_TYPES['spawn']:raise ExportError('ANCHOR',label+' shares a cell '+str(p))
        added.setdefault(p,[]).append(what)
    for s in doc['spawns']:
        r=next(r for r in doc['rooms'] if r['id']==s['room']);place((r['origin'][0]+s['local_at'][0],r['origin'][1]+s['local_at'][1]),ESCAPE_TYPES['spawn'],s['id'])
    flags=[o['grants_flag'] for o in doc['objectives']]
    if sorted(flags)!=['FOUND_MARKER','SERVICE_DONE']:raise ExportError('OBJECTIVES','escape needs exactly one marker and one service objective')
    for o in doc['objectives']:
        r=next(r for r in doc['rooms'] if r['id']==o['room']);p=(r['origin'][0]+o['local_at'][0],r['origin'][1]+o['local_at'][1])
        # Under a wall, the board or panel hangs on it.
        place(p,_object(ESCAPE_TYPES[o['grants_flag']],pixel_y=32+WALL_FRONT if rows[p[1]+1][p[0]]=='W' else 0),o['id'])
    gates=gated_cells(doc,notes)
    if [l['requires_flags'] for l in doc['links'] if l['requires_flags']]!=[['SERVICE_DONE']]:raise ExportError('GATE','escape needs one SERVICE_DONE gate')
    for line in gates.values():
        for p in line:
            if len(cells[p])!=2:raise ExportError('GATE','gate cell is not clear '+str(p))
            place(p,ESCAPE_TYPES['gate'],'gate')
    if len(doc['exits'])!=1:raise ExportError('EXIT','escape needs one exit')
    exit_room=doc['exits'][0]['room']
    site,site_room=threat_site(doc,cells,notes,added)
    if site:place(site,ESCAPE_TYPES['threat'],'threat')
    lights=room_lights(doc)
    out={}
    for p,entry in cells.items():
        area=ESCAPE_TYPES['extraction'] if owner.get(p)==exit_room else ESCAPE_TYPES['area']
        out[p]=(*added.get(p,[]),*([lights[p]] if p in lights else []),*entry[:-1],area)
    out[(0,0)]=(ESCAPE_TYPES['metadata'],*out[(0,0)])
    return out,dict(gates={k:[[x+1,y+1] for x,y in v] for k,v in gates.items()},extraction_room=exit_room,
                    threat=dict(at=[site[0]+1,site[1]+1],room=site_room) if site else None,
                    lights=sorted([x+1,y+1] for (x,y),kind in lights.items() if kind==LIGHT))


def dmm_text(cells,width,height):
    entries=sorted(set(cells.values()))
    size=1
    while len(KEY_LETTERS)**size<len(entries):size+=1
    def key(i):
        out=''
        for _ in range(size):out=KEY_LETTERS[i%len(KEY_LETTERS)]+out;i//=len(KEY_LETTERS)
        return out
    keys={entry:key(i) for i,entry in enumerate(entries)}
    lines=[f'"{keys[e]}" = ({",".join(e)})' for e in entries]
    lines.append('');lines.append('(1,1,1) = {"')
    for y in range(height-1,-1,-1):lines.append(''.join(keys[cells[(x,y)]] for x in range(width)))
    lines.append('"}')
    return '\n'.join(lines)+'\n'


def parse_dmm(text):
    """Parse the exporter's own DMM back into {(x, y): entry tuple} (0-based, y south first)."""
    head,sep,body=text.partition('(1,1,1) = {"\n')
    if not sep or not body.endswith('\n"}\n'):raise ExportError('PARSE','map block')
    entries={}
    for line in head.splitlines():
        if not line:continue
        m=re.fullmatch(r'"([A-Za-z]+)" = \((.*)\)',line)
        if not m or m.group(1) in entries:raise ExportError('PARSE','entry '+repr(line))
        parts=re.findall(r'/[A-Za-z0-9_/]+(?:\{[^{}]*\})?',m.group(2))
        if ','.join(parts)!=m.group(2):raise ExportError('PARSE','entry body '+repr(line))
        if len(parts)<2 or not parts[-1].startswith('/area/') or not parts[-2].startswith('/turf/') or any(not p.startswith('/obj/') for p in parts[:-2]):
            raise ExportError('PARSE','object-turf-area order '+repr(line))
        entries[m.group(1)]=tuple(parts)
    widths={len(k) for k in entries}
    if len(widths)!=1:raise ExportError('PARSE','key widths')
    size=widths.pop();rows=body[:-len('\n"}\n')].split('\n')
    if any(len(r)!=len(rows[0]) or len(r)%size for r in rows):raise ExportError('PARSE','row sizes')
    height=len(rows);width=len(rows[0])//size;grid={}
    for i,row in enumerate(rows):
        for x in range(width):
            k=row[x*size:(x+1)*size]
            if k not in entries:raise ExportError('PARSE','undefined key '+k)
            grid[(x,height-1-i)]=entries[k]
    return grid,width,height


def sidecar(doc,notes,z):
    def native(room_id,local):
        r=next(r for r in doc['rooms'] if r['id']==room_id);return [r['origin'][0]+local[0]+1,r['origin'][1]+local[1]+1]
    rooms=[]
    for r in doc['rooms']:
        a=ARCHETYPES[r['archetype']];x,y=r['origin']
        rooms.append(dict(id=r['id'],archetype=r['archetype'],role=a['role'],zone=r['zone'],tags=a['tags'],
                          bounds=[x+1,y+1,x+a['width'],y+a['height']]))
    return dict(schema='civ13-liminal-sidecar/1',status='STATIC_EXPORT_ONLY_NO_MODE',logical_layer=doc['logical_layer'],native_z=z,
                coordinates='native BYOND x,y (1-based, y north); cells are tiles of map.dmm',
                rooms=rooms,
                links=[dict(id=l['id'],kind=l['kind'],width=l['width'],requires_flags=l['requires_flags'],a=l['a'],b=l['b'],native='OPEN_APERTURE') for l in doc['links']],
                aperture_cells=[[x+1,y+1] for x,y in notes['apertures']],
                spawns=[dict(id=s['id'],at=native(s['room'],s['local_at'])) for s in doc['spawns']],
                objectives=[dict(id=o['id'],at=native(o['room'],o['local_at']),requires_flags=o['requires_flags'],grants_flag=o['grants_flag'],native='PENDING_MODE_ADAPTER') for o in doc['objectives']],
                exits=[dict(id=e['id'],at=native(e['room'],e['local_at']),requires_flags=e['requires_flags'],native='PENDING_MODE_ADAPTER') for e in doc['exits']])


def mode_cells(doc,mode=None):
    cells,notes=build_cells(doc)
    if mode is None:return cells,notes,None
    if mode!='escape':raise ExportError('MODE','unknown mode '+repr(mode))
    cells,binding=escape_cells(doc,cells,notes)
    return cells,notes,binding


def export(doc,folder,z=1,mode=None):
    """Write the export into a new directory. doc must already be a verified plan."""
    if type(z) is not int or not 1<=z<=16:raise ExportError('Z','native z must be 1..16')
    cells,notes,binding=mode_cells(doc,mode)
    width,height=doc['blueprint']['width'],doc['blueprint']['height']
    text=dmm_text(cells,width,height)
    grid,pw,ph=parse_dmm(text)
    if (pw,ph)!=(width,height) or grid!=cells:raise ExportError('PARSE_BACK','parsed map differs from the intended layout')
    side=sidecar(doc,notes,z)
    if binding:
        side.update(status='ESCAPE_MODE_BOUND',mode=MODE_VERSION,gates=binding['gates'],extraction_room=binding['extraction_room'],
                    threat=binding['threat'],lights=binding['lights'])
        for item in side['links']:
            if item['requires_flags']:item['native']='SEALED_UNTIL_FLAGS'
        for item in side['objectives']+side['exits']:item['native']='MODE_OBJECT'
    for s in side['spawns']+side['objectives']+side['exits']:
        x,y=s['at']
        if doc['blueprint']['rows'][y-1][x-1]!='F':raise ExportError('ANCHOR','anchor not on walkable floor '+s['id'])
    manifest=dict(schema='civ13-liminal-export-manifest/1',exporter_version=EXPORTER_VERSION,plan_sha256=canonical_hash(doc),
                  seed=doc['seed'],content_version=doc['content_version'],native_z=z,
                  width=width,height=height,mode_adapter='PENDING')
    if binding:manifest.update(mode='escape',mode_version=MODE_VERSION,mode_adapter='LIMINAL_FACILITY')
    used=sorted({part.split('{')[0] for entry in cells.values() for part in entry})
    proof=dict(schema='civ13-liminal-parse-back/1',status='PARSED_BACK_EQUAL',tiles=width*height,distinct_entries=len(set(cells.values())),
               types_used=used,apertures=len(notes['apertures']),
               blocking_cells=sum(1 for row in doc['blueprint']['rows'] for c in row if c in 'WBV'),
               map_sha256=hashlib.sha256(text.encode()).hexdigest())
    folder=new_output(folder,True)
    (folder/'map.dmm').write_text(text,encoding='utf-8',newline='\n')
    for name,value in [('sidecar.json',side),('export-manifest.json',manifest),('parse-back.json',proof)]:
        (folder/name).write_text(json_text(value),encoding='utf-8',newline='\n')
    complete=dict(schema='civ13-liminal-export/1',status='ESCAPE_DMM_EXPORTED' if binding else 'STATIC_DMM_EXPORTED',native_ready=False,mode_registered=False,
                  files={n:hashlib.sha256((folder/n).read_bytes()).hexdigest() for n in EXPORT_FILES})
    (folder/'complete.json').write_text(json_text(complete),encoding='utf-8',newline='\n')
    return complete


def verify_export(folder,doc=None):
    folder=Path(folder);complete=read_json(folder/'complete.json')
    if complete.get('schema')!='civ13-liminal-export/1' or set(complete.get('files',{}))!=set(EXPORT_FILES):raise ExportError('EXPORT_MARKER','complete.json')
    for name,digest in complete['files'].items():
        if hashlib.sha256((folder/name).read_bytes()).hexdigest()!=digest:raise ExportError('EXPORT_HASH',name)
    manifest=read_json(folder/'export-manifest.json')
    text=(folder/'map.dmm').read_text(encoding='utf-8')
    grid,width,height=parse_dmm(text)
    if (width,height)!=(manifest['width'],manifest['height']):raise ExportError('EXPORT_SIZE','map size')
    if doc is not None:
        if manifest['plan_sha256']!=canonical_hash(doc):raise ExportError('EXPORT_BINDING','plan')
        cells,_,_=mode_cells(doc,manifest.get('mode'))
        if cells!=grid:raise ExportError('EXPORT_DRIFT','map no longer matches the plan')
    return dict(status='VERIFIED_ESCAPE_DMM' if manifest.get('mode') else 'VERIFIED_STATIC_DMM',native_ready=False,tiles=width*height,map_sha256=hashlib.sha256(text.encode()).hexdigest())
