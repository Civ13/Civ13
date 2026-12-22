"""Private safe houses and the shared hub behind the mall raid.

The rooms, their machines and their markers come from build_map.py, shared with
the other raid maps. Here they are only furnished, round what the game needs
kept clear in every safe house: the car bay, the generator and cable tiles, the
terminal and the way to each machine.
"""
from mall_kit import Room

# Tiles relative to the terminal that the game uses itself.
MACHINES = {(0, 0), (1, 0), (3, 3), (-4, -4)}
CLEAR = {(x, y) for x in (-4, -3, -2) for y in (-2, -1, 0)} | {(-3, -4), (-3, -3), (3, 0), (0, -1), (0, 1), (-1, 0)}

# One 9 x 9 home each, north at the top. '!' marks a machine or a tile kept clear.
HOMES = (('''
bn.v.k.st
.d.S...!t
.rrz....t
.....c...
!!!.!!.!D
!!!......
!!!..w.af
.!...w..u
!!.p.xk.g''', {'k': 'wardrobe', 'x': 'crated', 'a': 'wchair'}, 'rugA'),
         ('''
b.nk.ltst
d......!t
..zz.....
ssss.....
!!!.!!.!D
!!!.....p
!!!.aw..f
.!..aw..u
!!.v.w..g''', {'l': 'bookcase', 's': 'sofaBM', 'a': 'wchair:E', 'z': 'coffeet', 'k': 'wardrobe'}, 'rugB'),
         ('''
b.b.ll.st
n.n....!t
.........
Szz.....j
!!!.!!.!D
!!!......
!!!....ww
.!...a.wf
!!.x.g.up''', {'l': 'lockB', 'j': 'juke', 'b': 'fieldbed', 'x': 'crateg', 'a': 'wchair:E'}, 'rugC'),
         ('''
bnbk.v.st
.......!t
..rr..S..
......z..
!!!.!!.!D
!!!......
!!!.waw.p
.!..www..
!!.l..gfu''', {'l': 'gunrack', 'k': 'dresser', 'a': 'wchair', 'b': 'bed'}, 'rugD'))
COMMON = {'b': 'bed', 'n': 'nightstand', 'd': 'dresser', 'v': 'tv', 's': 'shelf0 boxg', 't': 'shelf0 tboxR', 'S': 'comfy', 'z': 'coffeet', 'c': 'crateg',
          'w': 'wctr', 'f': 'fridge', 'u': 'stove1', 'g': 'ksink', 'p': 'pot3', 'D': 'wctr desktop', 'r': None}


# Floors drawn over the safe house turf, which the garage and delivery code look for by type.
HOUSE = '/turf/floor/plating/extraction_house'
LIVING, KITCHEN = ('woodalt5', 'woodalt10', 'woodalt2', 'woodalt4'), ('white', 'decorative_marble_tile0', 'floor', 'white')


def furnish_homes(m):
    for number in range(16):
        cx, cy = 12 + number % 4 * 22, 12 + number // 4 * 22
        rows, own, rug = HOMES[(number + number // 4) % 4]
        for n, line in enumerate(rows.strip('\n').split('\n')):
            for i, char in enumerate(line):
                dx, dy = i - 4, 4 - n
                if (dx, dy) in MACHINES or (dx, dy) in CLEAR:
                    if char not in '!.':
                        raise ValueError(f'home {number + 1}: {char} on a tile the game uses, {dx},{dy}')
                    continue
                spec = {**COMMON, **own}.get(char)
                if spec:
                    m.put(cx + dx, cy + dy, 2, spec)
        for dx in range(-4, 5):
            for dy in range(-4, 5):
                # The car bay and the corner workshop keep the bare floor.
                if dx > -2 or dy > 0:
                    look = KITCHEN[number % 4] if dx >= 0 and dy <= -2 else LIVING[(number + number // 4) % 4]
                    m.floor[cx + dx, cy + dy, 2] = f"{HOUSE}{{icon = 'icons/turf/floors.dmi'; icon_state = \"{look}\"}}"
        m.put(cx - 2, cy + 2, 2, rug)
        m.put(cx - 1, cy + 4, 2, ('paint1@N', 's_map@N', 'calendar@N', 'poster2@N')[number % 4])
        m.put(cx + 4, cy - 1, 2, 'cctv@E') if number % 2 else m.put(cx + 4, cy + 1, 2, 'wclock@E')
        m.put(cx - 4, cy + 1, 2, ('paint3@W', 'paint5@W', 'wmap@W', 'paint2@W')[number // 4])


def furnish_hub(m):
    # Lounge, west.
    r = Room(m, 3, 'Lounge', (21, 27, 38, 73), None, 'wood')
    r.draw('''
P.bbbbb..bbbbb.P
................
.S.zz..E.S.zz..E
.S.zz..E.S.zz..E
................
WWWWWWWW........
l.k.k..W........
l......W..c.c...
llll..vW..www...
..........c.c...
................
P..............P
.aa..aa..aa..aa.
.ww..ww..ww..ww.
.ee..ee..ee..ee.
................
''', {'P': 'pot1', 'b': 'bookcase', 'S': 'sofaW', 'E': 'sofaE', 'z': 'coffeet', 'l': 'shelf0 bottleA', 'k': 'keg', 'v': 'fridge', 'c': 'wchair', 'w': 'wctr', 'a': 'booth_l', 'e': 'booth_r:N'}, y=29)
    r.fl('red', 0, 14, 15, 17), r.fl('red', 0, 26, 15, 29)
    r.draw('''
................
.g...g....j..t..
.......SSSS.....
................
..YZ.YZ.........
..23.23.........
...........h.h..
P.........hhhhh.
''', {'g': 'arcade', 'j': 'juke', 't': 'tv', 'S': 'sofaBM', 'Y': 'billiard:E', 'Z': 'billiard:N', '2': 'billiard', '3': 'billiard:W', 'h': '~green', 'P': 'pot3'}, y=8)
    r.fl('green', 0, 8, 9, 13)
    r(12, 9, 'poker'), r(11, 9, 'wchair:E'), r(13, 9, 'wchair:W'), r(12, 10, 'wchair'), r(12, 8, 'wchair:N')
    r.draw('''
................
fk.RRRR....tttt.
u..........cccc.
u...............
................
s.b..b..b..b..b.
s.n..n..n..n..n.
''', {'f': 'fridge', 'k': 'ksink', 'u': 'stove1', 't': 'wctr', 'c': 'wchair:N', 's': 'lockB', 'b': 'bunk', 'n': 'nightstand'}, y=0)
    for x, y, k in ((1, 39, 'tillg'), (4, 39, 'mugr'), (6, 39, 'glassw'), (11, 36, 'cup'), (2, 31, 'burger'), (7, 31, 'soup'), (12, 31, 'mugr')):
        r(x, y, k) if (r.x0 + x, r.y0 + y, 3) in m.solid else None
    # Reading corners and a stage either side of the way in from the square.
    r.fl('fwood', 0, 18, 15, 25)
    r.draw('''
.sS..Es..sS..Es.
..................
P..............P
'''.replace('..................', '................'), {'s': 'pot4', 'S': 'sofaW', 'E': 'sofaE', 'P': 'pot1'}, y=26)
    r.draw('''
g.k.d...SS..hh..
................
................
a...............
a..z............
a...............
................
................
c.cc...tt...cc.c
''', {'g': 'gramo', 'k': 'mic', 'd': 'piano_', 'S': 'sofaM', 'h': 'bookcase', 'a': 'sofaE', 'z': 'coffeet', 'c': 'sofaBM', 't': 'wctr'}, y=17)
    r.hang('N', 2, 'paint1'), r.hang('N', 8, 'paint5'), r.hang('N', 13, 'paint3'), r.hang('W', 38, 'barw'), r.hang('W', 13, 'neonclub')

    # Meeting square in the middle; the terminal stays in the open.
    r = Room(m, 3, 'Meeting square', (38, 27, 58, 60), None, 'steel')
    r.fl('ornate', 5, 16, 13, 24), r.fl('blue', 7, 18, 11, 22)
    r.draw('''
P.................P
...................
.SS.............SS.
...................
.zz.............zz.
.TT.............TT.
...................
P..P...........P..P
.B...............B.
...................
...................
...................
...................
...................
...................
.B...............B.
P..P...........P..P
...................
.SS.............SS.
.zz.............zz.
.TT.............TT.
...................
...................
..cc..cc...cc..cc..
..cg..gc...cg..gc..
..xx..xx...xx..xx..
...................
vf..............mmm
...................
.........t.........
ll...............aa
P.................P
'''.replace('P.....w......w....P\n', 'P.................P\n'),
           {'P': 'pot0', 'S': 'sofaM', 'z': 'coffeetw', 'T': 'sofaBM', 'c': 'crated', 'g': 'crateg', 'x': 'pallet1', 'B': 'binw', 'v': 'v_cola', 'f': 'v_hot', 'm': 'mailb', 't': 'cone', 'l': 'trolley', 'a': 'aidcrate'})
    r.hang('N', 3, 'notice'), r.hang('N', 14, 's_map'), r.hang('W', 26, 'poster1'), r.hang('E', 26, 'poster3'), r.hang('S', 9, 'exitw')

    # Operations room, north.
    r = Room(m, 3, 'Operations', (38, 60, 58, 73), None, 'dark')
    r.draw('''
MMMM.sss.i.sss.rrrr
...................
.ccc...........ccc.
...................
...................
.WWW...........WWW.
.W.c...........c.W.
.WWW...........WWW.
...................
g.................f
g.................f
g.................P
''', {'M': 'seccams', 's': 'server', 'i': 'mapdisp', 'r': 'mapdisp', 'c': 'ochair:N', 'g': 'lockS', 'f': 'filing', 'P': 'pot2'})
    for x, y, k in ((2, 6, 'desktop'), (1, 4, 'phoneR'), (16, 6, 'desktop'), (17, 4, 'radio')):
        r(x, y, k)
    r.fl('blue', 6, 3, 12, 8)
    r.hang('N', 4, 's_map'), r.hang('N', 14, 's_map'), r.hang('N', 8, 'wclock'), r.hang('W', 6, 's_sec')

    # Workshop, east.
    r = Room(m, 3, 'Workshop', (58, 27, 75, 73), None, 'concrete')
    r.draw('''
tttt..ssss..llll
................
................
bb..b.........aa
..............aa
..pppppp...h....
..p....p...h..d.
..p....p......d.
..p....p...k....
..pppppp...k..d.
..............d.
................
cc.cc.....yy.yy.
cc.cc.....yy.yy.
................
''', {'t': 'toolrack', 's': 'shelf0 tboxB', 'l': 'lockY', 'b': 'tbench', 'a': 'crated', 'p': '~platef', 'h': 'lathe', 'k': 'dpress', 'd': 'drumY', 'c': 'crateg', 'y': 'tyres3'}, y=30)
    r(3, 37, 'wreckT')
    r.draw('''
................
ggg.ggg....WWWWW
...........W...W
MM.....MM..W.c.W
MM.....MM..WW..W
................
..RRRR....nnnn..
................
aa.aa.......qqq.
aa.aa.......qqq.
................
s..s..s..s..s..s
''', {'g': 'gunrack', 'M': 'cratem', 'c': 'ochair', 'R': 'rctr', 'n': 'gunbench', 'a': 'crate2', 'q': 'pallet1', 's': 'shelf0'}, y=2)
    r(11, 12, 'tillg'), r(13, 12, 'desktop'), r(2, 7, 'tboxY'), r(4, 7, 'radioA')
    # Vehicles under repair and stores between the two halves.
    r(2, 24, 'wreckW'), r(8, 24, 'wreckG'), r(2, 16, 'wreckL')
    for x, y, k in ((13, 25, 'crated'), (14, 25, 'crated'), (15, 25, 'crateg'), (13, 24, 'crated'), (14, 24, 'cratebig'), (15, 24, 'crated'), (15, 22, 'drumR'), (15, 21, 'drumR'), (14, 22, 'drumB'),
                    (0, 25, 'tyres3'), (0, 24, 'tyres2'), (0, 23, 'tboxR'), (6, 23, 'tboxY'), (12, 24, 'drumY'), (8, 17, 'timber'), (9, 17, 'planks'), (10, 17, 'timber'), (8, 16, 'planks'), (9, 16, 'planks'),
                    (13, 17, 'shelf0 tboxB'), (14, 17, 'shelf0'), (15, 17, 'shelf0 boxg'), (13, 16, 'shelf0b'), (14, 16, 'shelf0'), (15, 16, 'shelf0b')):
        r(x, y, k)
    for x in range(16):
        r(x, 15, 'warnline'), r(x, 27, 'warnline')
    r.hang('N', 5, 's_tools'), r.hang('N', 11, 'poster2'), r.hang('E', 25, 'axe'), r.hang('E', 14, 's_armory'), r.hang('E', 35, 's_shock')
