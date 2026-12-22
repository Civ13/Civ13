"""Authored Backrooms rooms: ASCII templates, the furniture palette and the lower-floor rule.

A template is drawn north row first, walls included. A character is a wall, a
floor or a palette entry; `legend` adds or replaces characters for one room.
Every HUB room also has a lower-floor twin (`<name>_below`), made by below():
the same plan with stained paper, and furniture that has sunk into the floor or
gone into the walls. Standard library only.
"""
import hashlib

VERSION='liminal-authored-rooms/0.3.1'
S='/obj/structure/'
# asset: (type, solid). solid is the type's density in code.
ASSETS={
    'desk':(S+'table/modern/table',True),
    'round_table':(S+'table/fancy',True),'glass_table':(S+'table/glass',True),'nightstand':(S+'table/nightstand',True),
    'office_chair':(S+'bed/chair/office/dark',False),'pale_chair':(S+'bed/chair/office/light',False),'wood_chair':(S+'bed/chair/wood',False),
    'steel_chair':(S+'bed/chair/steel/alt',False),'red_chair':(S+'bed/chair/steel/alt/red',False),'yellow_chair':(S+'bed/chair/steel/alt/yellow',False),
    'armchair':(S+'bed/chair/comfy/brown',False),
    'sofa_l':(S+'bed/sofa/left',False),'sofa_m':(S+'bed/sofa',False),'sofa_r':(S+'bed/sofa/right',False),
    'booth_l':(S+'bed/chair/comfy/diner_booth/l',False),'booth_r':(S+'bed/chair/comfy/diner_booth/r',False),
    'bed':(S+'bed/wood',False),
    'filing':(S+'filingcabinet',True),'tall_file':(S+'filingcabinet/filingcabinet',True),'drawers':(S+'filingcabinet/chestdrawer',True),
    'bookcase':(S+'bookcase',True),'locker':(S+'closet',True),'wardrobe':(S+'closet/cabinet',True),'rack':(S+'table/rack/shelf',True),
    'fridge':(S+'closet/fridge',True),'crate':(S+'closet/crate',True),'big_crate':(S+'largecrate',True),'bin':(S+'closet/crate/bin',True),
    'terminal':(S+'telecom/terminal',False),'control_desk':(S+'props/computerprops/machine',True),
    'tv':(S+'TV/active',True),'jukebox':(S+'postwar_appliance/music_player/jukebox',True),
    'camera':(S+'postwar_appliance/film_projector',False),'long_clock':(S+'TV/grandfather',True),
    'stove':(S+'props/stove',True),'coatrack':(S+'props/coatrack',True),
    'snacks':(S+'vending/sales/food/snacks',True),'coffee':(S+'vending/sales/drinks/hot',True),'cola':(S+'vending/sales/drinks/cola',True),
    'sink':(S+'sink',False),'toilet':(S+'toilet',False),
    'plant':(S+'potted_plant',False),
    'boiler':(S+'props/engineprops/waterpump',True),'transformer':(S+'props/power_transformer',True),'barrel':(S+'props/barrel',True),
    'pipe':(S+'props/piping/pipe',True),'pipe_up':(S+'props/piping/pipe_up',True),
    'wreck':(S+'props/car_wreck',True),'van':(S+'props/car_wreck/van',True),
    'rug':(S+'sign/wide/carpet',False),'red_rug':(S+'sign/wide/carpet/red',False),
    'phone':('/obj/item/weapon/telephone/landline',False),'paper':('/obj/item/weapon/paper',False),
    'cake':('/obj/item/weapon/reagent_containers/food/snacks/sliceable/chocolatecake',False),
    # hung on the front of a wall
    'clock':(S+'sign/clock',False),'exit_sign':(S+'sign/exit',False),'notice':(S+'noticeboard',False),
    'painting':(S+'sign/painting1',False),'sunset':(S+'sign/painting3',False),'mirror':(S+'mirror',False),
    'shock_sign':(S+'sign/electricity',False),'warning_sign':(S+'sign/securearea',False),'lift_button':(S+'elevator_button',False),
    'vent':(S+'hvac_vent',False),
    # looks only: a door or window that is part of the wall
    'false_door':(S+'simple_door/wood2',False),'fire_door':(S+'simple_door/key_door/anyone/fire_door/steel',False),
    'false_window':(S+'window/classic',False),
}
WALL_LOOKS={'false_door','fire_door','false_window'}  # drawn through /obj/structure/swallowed, never the working type
SPANS={'boiler':(3,3),'wreck':(3,2),'van':(3,2)}  # tiles a big piece fills, east and north of the one it is drawn on
CHAIRS={'^':1,'v':2,'>':4,'<':8}
PALETTE={
    'D':['desk'],'T':['desk','terminal'],'P':['desk','paper'],'O':['round_table'],'G':['glass_table'],'N':['nightstand'],
    'F':['filing'],'f':['tall_file'],'d':['drawers'],'B':['bookcase'],'L':['locker'],'W':['wardrobe'],'K':['rack'],
    'I':['fridge'],'C':['crate'],'Q':['big_crate'],'U':['bin'],'V':['tv'],'J':['jukebox'],'M':['long_clock'],'E':['stove'],
    'S':['snacks'],'H':['coffee'],'Z':['cola'],'Y':['barrel'],'R':['coatrack'],'p':['plant'],'s':['sink'],'t':['toilet'],
    'r':['radiator'],'(':['sofa_l'],'=':['sofa_m'],')':['sofa_r'],'b':['bed'],'A':['armchair'],'X':['terminal'],
}
FLOORS={'.':None,',':'damp',':':'alt',';':'alt2'}  # None: the room's own floor
WALLS={'#':None,'%':'block','$':'tile','&':'rot'}
E_W=dict(W='W',E='E');HUB=dict(E_W,N='N')

ROOMS={}


def room(name,role,rows,*,sockets,floor='carpet',wall='paper',alt='steel',alt2='concrete',chair='office_chair',legend=None,hang=(),
         spawn=(),objective=(),exit=(),light='on',weight=10,offsets=None,note=''):
    """hang: (x, y from the top, asset[, direction]) on a wall tile's front."""
    ROOMS[name]=dict(role=role,rows=rows.strip('\n').split('\n'),sockets=sockets,floor=floor,wall=wall,alt=alt,alt2=alt2,chair=chair,
                     legend=legend or {},hang=[tuple(h) for h in hang],anchors=dict(spawn=list(spawn),objective=list(objective),exit=list(exit)),
                     light=light,weight=weight,offsets=offsets or {},note=note)


# ---------------------------------------------------------------- arrivals
room('wrong_corner','ARRIVAL','''
#############
#...#.......#
#...#..###..#
#......#....#
#.,....#....#
#.,,...#....#
#......#....#
#..#####....#
#..#........#
#.....#.....#
#.....#..v..#
#...R.#.....#
#############
''',sockets=dict(E='E'),legend={'R':['camera']},spawn=[(4,4)],note='Where you come through: bare yellow rooms, a camera left running.')
room('front_desk','ARRIVAL','''
#############
#pK.FFffFK.p#
#...........#
#.PDTDPDTD..#
#.D.^...^...#
#...........#
#...........#
#...........#
#...........#
#..vvvv.vvv.#
#...........#
#pH.vvv.vv.p#
#############
''',sockets=dict(E='E'),floor='grey',chair='office_chair',hang=[(6,0,'clock'),(9,0,'painting')],spawn=[(6,7)],
     legend={'v':['steel_chair']},note='A reception with nobody at it. The waiting chairs face away from the desk.')

# ---------------------------------------------------------------- main floor
room('partition_maze','HUB','''
#####################
#...#.......#..#....#
#...#.......#..#....#
#.......#...#.......#
####..###...###..#..#
#..............#....#
#......#....#..#....#
#..#####....#.......#
#......#....####....#
#......#.......#....#
####..#####....#..###
#..............#....#
#..#.....#..#..#..>.#
#..#..,,.#..#.......#
#####################
''',sockets=HUB,chair='wood_chair',objective=[(10,1)],hang=[(18,0,'vent')],
     note='Level 0: papered walls that make no rooms, and one chair facing a corner.')
room('missing_column','HUB','''
#####################
#...................#
#..##....##....##...#
#..##....##....##...#
#...................#
#...................#
#........,,.........#
#........,,.........#
#.........,.........#
#...................#
#..##..........##...#
#..##..........##...#
#.......^.^.^.......#
#...................#
#####################
''',
     sockets=HUB,floor='carpet',chair='red_chair',objective=[(10,1)],hang=[(4,0,'vent'),(16,0,'vent')],
     note='An even grid of columns with one missing. Three chairs face the gap.')
room('cubicle_farm','HUB','''
#######################
#p..................p.#
#.###############.###.#
#.#TF#TF#TF#PF#TF.#fF.#
#.#^.#^.#^.#^.#^..#f..#
#.....................#
#.....................#
#.....................#
#.....................#
#.#v.#v.#..#v.#v..#v..#
#.#TF#TF#P.#TF#TF.#TF.#
#.###############.###.#
#.....................#
#pSHU.d..DPD..fff.LLLp#
#######################
''',sockets=HUB,floor='grey',chair='office_chair',objective=[(11,1)],hang=[(7,0,'clock'),(15,0,'notice')],
     note='Ten cubicles, every one the same, terminals still on.')
room('waiting_room','HUB','''
###################
#p...............p#
#.^^^^.^^^^.^^^^..#
#.................#
#.^^^^.^^^^.^^^^..#
#.................#
#.................#
#.................#
#.................#
#.................#
#.#PDTDT#.###.###.#
#.#.^.^.#.#ff..F#.#
#.#.....#.#..v..#.#
#.#ffK....#..TP.#.#
###################
''',sockets=HUB,floor='grey',chair='yellow_chair',objective=[(5,1)],hang=[(4,0,'clock'),(14,0,'clock')],
     note='Two dozen seats facing a blank wall. Both clocks are right.')
room('hotel_hall','HUB','''
#######################
#Nb.W#s.#.....#.s#W.bN#
#..e.#.t#.....#t.#.e..#
#V......#.....#......V#
###.#####.....#####.###
#.....................#
#.....................#
#.....................#
#.....................#
#.....................#
###.#####.....#####.###
#V......#.....#......V#
#..e.#.t#.p.p.#t.#.e..#
#Nb.W#s.#..A..#.s#W.bN#
#######################
''',sockets=HUB,floor='redcarpet',legend={'e':['rug']},objective=[(11,2)],
     hang=[(6,4,'false_door'),(16,4,'false_door'),(1,4,'sunset'),(21,4,'sunset'),(10,0,'painting'),(12,0,'sunset')],
     note='Four hotel rooms with the same furniture in the same places.')
room('birthday_room','HUB','''
###################
#J.p...........p.Z#
#.v.v.v.v.v.v.v.v.#
#.DcDDcDDcDDcDDcD.#
#.^.^.^.^.^.^.^.^.#
#.................#
#....:::::::::....#
#....:::::::::....#
#....:::::::::....#
#.................#
#.v.v.v.....v.v.v.#
#.DcDDcD...DcDDcD.#
#.^.^.^.....^.^.^.#
#p..V....M....V..p#
###################
''',sockets=HUB,floor='bluecarpet',chair='red_chair',legend={'c':['desk','cake']},objective=[(5,1)],hang=[(4,0,'sunset'),(13,0,'clock')],
     note='A party laid out for thirty. The cakes are fresh.')
room('records_stacks','HUB','''
#####################
#BBBBBB.......BBBBBB#
#...................#
#.BBBBBBB...BBBBBBB.#
#...................#
#.BBBBBBB...BBBBBBB.#
#...................#
#...................#
#...................#
#.BBBBBBB...BBBBBBB.#
#...................#
#.BBBBBBB...BBBBBBB.#
#.........v.........#
#ffffFF..PTD..FFffff#
#####################
''',sockets=HUB,floor='grey',objective=[(10,1)],hang=[(7,0,'notice')],note='Shelves of empty binders with one desk at the end.')
room('model_homes','HUB','''
#######################
#M.dV.p#M.....p#M.dV.p#
#.e...R#.e....R#.e...R#
#.{=}..#.{=}...#.{=}..#
#####.######.######.###
#.....................#
#.....................#
#.....................#
#.....................#
#.....................#
#####.######.######.###
#.(=)..#.(=)...#.(=)..#
#.e...R#..e...R#.e...R#
#M.dV.p#M..dV.p#M.dV.p#
#######################
''',sockets=HUB,floor='carpet',legend={'e':['rug'],'{':['sofa_l'],'}':['sofa_r']},objective=[(11,1)],hang=[(2,0,'painting'),(20,0,'painting')],
     note='The same living room, six times.')
room('room_in_a_room','HUB','''
#####################
#...................#
#.########.########.#
#.#...............#.#
#.#.######.######.#.#
#...#MBB.....BBp#...#
#...#...........#...#
#...#....>O<....#...#
#...#...........#...#
#...#p.d..e..d.V#...#
#.#.######.######.#.#
#.#...............#.#
#.########.########.#
#...................#
#####################
''',sockets=HUB,floor='carpet',chair='armchair',legend={'O':['round_table','phone'],'e':['rug']},objective=[(10,3)],hang=[(9,4,'clock'),(7,0,'false_door'),(14,0,'false_door'),(5,2,'false_door'),(15,2,'false_door')],
     note='A corridor round a corridor round a sitting room with one telephone.')
room('canteen','HUB','''
###################
#SZH........IIEEss#
#.................#
#.........DDDDDDDD#
#.................#
#.[G].[G].[G].[G].#
#.................#
#.................#
#.................#
#.[G].[G].[G].[G].#
#.................#
#.[G].[G].[G].[G].#
#.................#
#.[G].[G].[G].[G]U#
###################
''',sockets=HUB,floor='white',legend={'[':['booth_l'],']':['booth_r']},objective=[(9,1)],hang=[(5,0,'clock'),(8,0,'notice')],
     note='A works canteen. The fridge is running.')

# ---------------------------------------------------------------- alcoves (the route marker hangs in one)
room('supply_closet','ALCOVE','''
#########
#KKK.KKK#
#.......#
#K.CQC.K#
#K.....K#
#K.YYU.K#
#.......#
#L.....L#
#########
''',sockets=dict(S='S'),floor='steel',light='dim',objective=[(4,1)],note='Shelving, crates and a mop bucket.')
room('phone_room','ALCOVE','''
#######
#.....#
#..O..#
#..^..#
#.....#
#.....#
#######
''',sockets=dict(S='S'),chair='wood_chair',legend={'O':['round_table','phone']},objective=[(3,1)],light='dim',
     note='One telephone on one table.')
room('washroom','ALCOVE','''
###########
#ss.ss....#
#.........#
#.....#.#.#
#.....#t#t#
#.........#
#.....#.#.#
#.....#t#t#
#.........#
###########
''',sockets=dict(S='S'),floor='pool',wall='tile',objective=[(3,1)],hang=[(1,0,'mirror'),(2,0,'mirror'),(4,0,'mirror'),(5,0,'mirror')],
     note='A washroom for a building that has no plumbing.')
room('childs_bedroom','ALCOVE','''
#########
#Nb..W.B#
#.......#
#..e....#
#.......#
#d.....V#
#......A#
#.......#
#########
''',sockets=dict(S='S'),floor='bluecarpet',legend={'e':['red_rug']},objective=[(4,1)],hang=[(4,0,'false_window')],light='dim',
     note='The window looks out on wallpaper.')

# ---------------------------------------------------------------- the way down
room('long_stairs','TRANSITION','''
###########
#p.......p#
#.........#
#.........#
#.........#
#.........#
#.........#
####...####
####000####
####111####
####222####
####333####
####...####
###.....###
%%%00000%%%
%%%11111%%%
%%%22222%%%
%%%33333%%%
%%%:::::%%%
%:::::::::%
%:::::::::%
%:::::::::%
%:::::::::%
%:::::::::%
%:::::::::%
%Y::::::YY%
%%%%%%%%%%%
''',
     sockets=dict(W='W',W2='W'),alt='concrete',offsets=dict(W=22,W2=4),light='patchy',legend={'0':'treads0','1':'treads1','2':'treads2','3':'treads3'},
     hang=[(5,0,'exit_sign')],note='Two flights down, from paper to bare block.')

# ---------------------------------------------------------------- lower floors of their own
room('pool_hall','LOWER','''
$$$$$$$$$$$$$$$$$$$$$
$...................$
$.;;;;;;.$.;;;;;;;..$
$.;;;;;;.$.;;;;;;;..$
$.;;;;;;.$.;;$$;;;..$
$.;;;;;;.$.;;$$;;;..$
$........$..........$
$...................$
$.......v...........$
$........$..........$
$.;;$$;;.$.;;;;;;;..$
$.;;$$;;.$.;;;;;;;..$
$.;;;;;;.$.;;;;;;;..$
$...................$
$$$$$$$$$$$$$$$$$$$$$
''',sockets=E_W,floor='pool',wall='tile',alt2='flooded',chair='pale_chair',note='Warm, clear, ankle-deep water in square basins.')
room('pipe_gallery','LOWER','''
%%%%%%%%%%%%%%%%%%%%%
%u.i.i.i.u.i.i.i.u.X%
%...................%
%..YYY..Q..%%..CC.C.%
%..YY..QQ..%%..CCCC.%
%...................%
%...................%
%...................%
%.%%.L..%%.QQ.%%..K.%
%.%%.L..%%.QQ.%%..K.%
%.................K.%
%i.i.i.u.i.i.i.u.i..%
%%%%%%%%%%%%%%%%%%%%%
''',sockets=E_W,floor='concrete',wall='block',
     legend={'i':['pipe'],'u':['pipe_up'],'X':['control_desk']},hang=[(10,0,'warning_sign')],light='patchy',note='Pipes that come out of the floor and go back in.')
room('car_park','LOWER','''
%%%%%%%%%%%%%%%%%%%%%%%
%.....................%
%.w...w...m...w...m...%
%.....................%
%..%%.....%%.....%%...%
%.....................%
%.....................%
%.....................%
%.....................%
%.....................%
%..%%.....%%.....%%...%
%.....................%
%.m...w.......m...w...%
%.....................%
%%%%%%%%%%%%%%%%%%%%%%%
''',sockets=E_W,floor='concrete',wall='block',legend={'w':['wreck'],'m':['van']},hang=[(7,0,'exit_sign')],light='patchy',
     note='A car park with no ramp.')

# ---------------------------------------------------------------- service and exits
room('boiler_room','SERVICE','''
%%%%%%%%%%%%%%%%%
%u.u...XD......C%
%...........i.CC%
%...........i...%
%..w....w.......%
%...............%
%...............%
%...............%
%..w....w...%%..%
%...........%%..%
%Y............L.%
%YY.i.i.i.i...LK%
%%%%%%%%%%%%%%%%%
''',sockets=E_W,floor='steel',wall='block',legend={'w':['boiler'],'i':['pipe'],'u':['pipe_up'],'X':['control_desk']},
     objective=[(5,1)],hang=[(9,0,'warning_sign')],note='Two pairs of boilers, all cold.')
room('switch_room','SERVICE','''
%%%%%%%%%%%%%%%
%w.w.w...DX.ff%
%.............%
%.............%
%.............%
%.............%
%.............%
%..%%......%%.%
%..%%......%%.%
%KKCC.w.w.wLLL%
%%%%%%%%%%%%%%%
''',sockets=E_W,floor='steel',wall='block',legend={'w':['transformer'],'X':['desk','terminal']},objective=[(7,1)],
     hang=[(2,0,'shock_sign'),(12,0,'shock_sign')],note='Switchgear for a building this size, and one desk.')
room('lift_lobby','EXIT','''
###########
#p...p...p#
#.........#
#.........#
#.........#
#.........#
#.........#
#.........#
#.(=)R(=).#
#p.......p#
###########
''',sockets=dict(E='E'),floor='marble',hang=[(3,0,'fire_door'),(4,0,'lift_button'),(6,0,'fire_door'),(7,0,'lift_button'),(5,0,'exit_sign')],exit=[(4,4)],
     note='Two lifts, both on their way up.')
room('fire_exit','EXIT','''
%%%%%%%%%%%%%
%LL.......CC%
%.........CQ%
%...........%
%...........%
%...........%
%...........%
%YY..K.K..KK%
%%%%%%%%%%%%%
''',sockets=dict(E='E'),floor='steel',wall='block',hang=[(5,0,'fire_door'),(6,0,'fire_door'),(4,0,'exit_sign'),(7,0,'exit_sign')],exit=[(5,3)],
     light='dim',note='Double fire doors under two lit signs.')

ZONES={'ARRIVAL':'OFFICE','HUB':'OFFICE','ALCOVE':'OFFICE','TRANSITION':'BUFFER','LOWER':'UTILITY','SERVICE':'UTILITY','EXIT':'EGRESS'}
FACING_DEFAULT={'E':'h','W':'h','N':'w','S':'w'}


def pick(*parts):
    """A stable number from its arguments, for choices that must repeat."""
    return int.from_bytes(hashlib.sha256('|'.join(map(str,parts)).encode()).digest()[:4],'big')


def covered(o):
    """The other tiles a big piece fills."""
    x,y=o['position'];w,h=SPANS.get(o['asset'],(1,1))
    return [(x+i,y+j) for i in range(w) for j in range(h) if (i,j)!=(0,0)]


def parse(name,spec):
    """{'mask','floor','wall','objects'} with y counted from the south."""
    rows=spec['rows'];h,w=len(rows),len(rows[0])
    if any(len(r)!=w for r in rows):raise ValueError(f'{name}: uneven rows {[len(r) for r in rows]}')
    mask=[['']*w for _ in range(h)];floor={};walls={};objects=[]
    for top,row in enumerate(rows):
        y=h-1-top
        for x,ch in enumerate(row):
            if ch in WALLS:
                mask[y][x]='#';walls[(x,y)]=WALLS[ch] or spec['wall'];continue
            key=spec['floor'];stack=[];turn=2
            if ch in FLOORS:
                kind=FLOORS[ch];key=spec.get(kind) if kind in ('alt','alt2') else (kind or key)
            else:
                entry=spec['legend'].get(ch)
                if isinstance(entry,str):key=entry
                elif ch in CHAIRS:stack=entry or [spec['chair']];turn=CHAIRS[ch]
                elif entry or ch in PALETTE:stack=entry or PALETTE[ch]
                else:raise ValueError(f'{name}: no meaning for {ch!r}')
                if stack:  # furniture stands on the floor drawn around it
                    near=sorted((abs(i-x),c) for i,c in enumerate(row) if c in FLOORS)
                    if near and near[0][1]!='.' and FLOORS[near[0][1]]!='damp':key=spec[FLOORS[near[0][1]]]
            floor[(x,y)]=key
            for i,asset in enumerate(stack):objects.append(dict(asset=asset,position=[x,y],direction=turn,raised=i>0))
            mask[y][x]='X' if any(ASSETS[a][1] for a in stack) else '.'
    for x,y in [q for o in objects for q in covered(o)]:
        if mask[y][x]!='.' or any(o['position']==[x,y] for o in objects):raise ValueError(f'{name}: a big piece needs clear floor at {x},{h-1-y}')
        mask[y][x]='X'
    for x,top,asset,*turn in spec['hang']:
        y=h-1-top
        if (x,y) not in walls or (x,y-1) not in floor:raise ValueError(f'{name}: {asset} needs a wall front at {x},{top}')
        objects.append(dict(asset=asset,position=[x,y],direction=turn[0] if turn else 2,hung=True))
    return dict(width=w,height=h,mask=[''.join(r) for r in mask],floor=floor,walls=walls,objects=objects)


def below(name,plan):
    """The lower-floor twin of a room: same plan, furniture going into the building.

    Solid pieces stay solid and nothing new blocks a floor tile, so the twin
    is as walkable as the room upstairs. Copies stuck in a wall front are extra."""
    walls=plan['walls'];h=plan['height'];objects=[];hung={tuple(o['position']) for o in plan['objects'] if o.get('hung')}
    choice={}
    for o in plan['objects']:
        p=tuple(o['position'])
        if o.get('hung'):
            if pick(name,'hung',*p)%3:objects.append(dict(o))
            continue
        if p not in choice:
            n=pick(name,'fate',*p);beside=[(d,(p[0]+dx,p[1]+dy)) for d,dx,dy in ((1,0,1),(4,1,0),(8,-1,0)) if (p[0]+dx,p[1]+dy) in walls]
            if beside and n%10<6:choice[p]=dict(into=beside[n//10%len(beside)][0],depth=11+n//100%8)
            elif n%10<8:choice[p]=dict(into=2,depth=7+n//100%10)
            else:choice[p]=None
        fate=choice[p];o=dict(o)
        if fate and not o['asset'] in ('rug','red_rug'):
            o['swallowed']=dict(fate)
            # a single chair may also have fallen over on the way in
            if fate['into']==2 and o['asset'].endswith('chair') and pick(name,'turn',*p)%2:o['swallowed'].update(turned=(90,270)[pick(name,'side',*p)%2],depth=6)
        objects.append(o)
    loose=[o for o in plan['objects'] if not o.get('hung') and not o.get('raised') and o['asset'] not in ('rug','red_rug','pipe','pipe_up')]
    fronts=sorted(p for p in walls if (p[0],p[1]-1) not in walls and p[1]>0 and 0<p[0]<plan['width']-1 and p not in hung)
    for p in fronts:
        if loose and pick(name,'front',*p)%7==0:
            o=loose[pick(name,'copy',*p)%len(loose)];side=(4,8,1)[pick(name,'edge',*p)%3]
            objects.append(dict(asset=o['asset'],position=list(p),direction=(2,4,8)[pick(name,'face',*p)%3] if o['asset'].endswith('chair') else o['direction'],
                                hung=True,swallowed=dict(into=side,depth=12+pick(name,'far',*p)%7)))
    floor={p:('damp' if f=='carpet' and pick(name,'wet',*p)%6==0 else f) for p,f in plan['floor'].items()}
    return dict(plan,floor=floor,walls={p:'rot' if w=='paper' else w for p,w in walls.items()},objects=objects)


def derive():
    """(catalog archetypes, plans): the topology catalog and what the exporter places."""
    archetypes={};plans={}
    def add(name,spec,plan,role,light,note,sockets):
        w,h=plan['width'],plan['height'];found={}
        for key,facing in sockets.items():
            offset=spec['offsets'].get(key,(h if FACING_DEFAULT[facing]=='h' else w)//2)
            found[key]=dict(facing=facing,offset=offset,width=3,kind='HUMAN_DOOR',clearance='HUMAN')
        flip=lambda pts:[[x,h-1-y] for x,y in pts]
        archetypes[name]=dict(width=w,height=h,mask=plan['mask'],role=role,zone=ZONES[role],sockets=found,
                              anchors={k:flip(v) if not (role=='LOWER') else [] for k,v in spec['anchors'].items()},
                              tags=dict(light_intent=light.upper(),sound_intent='CARPET_HUM' if 'carpet' in spec['floor'] else 'HARD_ECHO',rarity_weight=spec['weight'],material_intent=spec['wall'].upper()),
                              native_admission='PENDING',authoring='ORIGINAL_ABSTRACT_MASK_NO_ASSET_COPY')
        plans[name]=dict(plan,light=light,note=note)
    for name,spec in ROOMS.items():
        plan=parse(name,spec);add(name,spec,plan,spec['role'],spec['light'],spec['note'],spec['sockets'])
        if spec['role']=='HUB':
            add(name+'_below',spec,below(name,plan),'LOWER','patchy','The same room, further down.',E_W)
    return archetypes,plans
