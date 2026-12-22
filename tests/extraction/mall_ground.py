"""Ground level: the rooms round the car park, the car park itself and everything outside."""
from mall_layout import BUILDING, LANES, OUTSIDE, ROADS


def ticket(r):
    """20 x 13: pay windows, an office and the parking guards' room."""
    r.door('N', 14, 2), r.door('E', 4, 2)
    r.draw('''
ooooooooooo.#...ff.f
WWWWWWWWWWW.#.......
.c...c...c..#.......
................WWW.
............#....c..
#####..######.......
............####..##
s...................
s..zz.....v........L
...zz.....v..WWWW...
s............W..W...
s..........L.Wc.....
.ll.ll.ll...........
'''.replace('ooooooooooo.', 'xx.xx.xx.x..'), {'c': 'ochair:N', 'f': 'filing', 's': 'sofaW', 'z': 'coffeet', 'v': 'v_hot', 'l': 'lockR', 'x': 'tallfile'})
    for x, k in ((1, 'tillg'), (3, 'phoneR'), (5, 'tillg'), (9, 'desktop'), (17, 'desktop')):
        r(x, 11 if x < 12 else 9, k)
    r(13, 3, 'radioC'), r(15, 3, 'mugr')
    r.hang('W', 8, 'parkmap')
    r.hang('N', 18, 'wmap'), r.hang('E', 9, 'calendar'), r.hang('W', 3, 'notice')
    r.fl('checker', 0, 0, 12, 6), r.fl('dark', 13, 0, 19, 12)


def carwash(r):
    """15 x 13: drive-through bay open to the car park, closed to the ramp."""
    r.door('N', 5, 5), r.door('W', 1, 2)
    r.draw('''
h.............h
...............
b..ggggggggg..b
b..g.......g..b
...g.......g...
b..g.......g..b
b..g.......g..b
...g.......g...
...ggggggggg...
...............
..dd.........ww
...........L.ww
.....t.t......p
''', {'h': 'reel_', 'b': 'washbrush', 'g': '~platef', 'd': 'drumB', 'w': 'watertank_', 't': 'tyres1', 'p': 'pumpu'})
    for y in (4, 7):
        r(6, y, 'puddle'), r(8, y, 'puddle')
    r(4, 1, 'FLOOR=parking_fuel'), r(6, 5, 'carB'), r(1, 2, 'bucketm'), r(3, 0, 'hoover'), r(12, 0, 'v_cola')
    r.hang('N', 2, 'open_'), r.hang('E', 5, 'menuw'), r.hang('S', 5, 'ad4')


def entrance(r):
    """37 x 13: glass doors from the plaza, the south stairs, a guard post and vending."""
    r.front('S', [(9, 3), (18, 3), (27, 3)])
    r.door('N', 8, 3), r.door('N', 27, 3)
    r.fl('ornate', 0, 0, 36, 12), r.fl('blue', 9, 0, 11, 12), r.fl('blue', 27, 0, 29, 12)
    r.draw('''
P.vvv.....................TTTT.....P.
..........................T..T.......
..........................T.cT.......
..............#.......#..............
.............P.........P.........bb..
.bb..............................BB..
.bb..............................BB..
.................................bb..
.............P.........P.............
..............#.......#..............
...................................L.
.....N...............................
P...........p...........p...........P
'''.replace('TTTT.....P.', '....TTTT.P.').replace('T..T.......', '....T..T...').replace('T.cT.......', '....T.cT...').replace('P.........bb..', 'P.........bb.'),
           {'P': 'pot0', 'v': 'v_cola', 'c': 'ochair', 'b': 'sofaM', 'B': 'sofaBM', 'p': 'detect'})
    r.hang('N', 18, 'neonmall'), r.hang('N', 4, 'wmap'), r.hang('N', 22, 'exitw'), r.hang('W', 6, 'ad2'), r.hang('E', 5, 'ad3'), r.hang('N', 14, 's_n1')


def tyres(r):
    """14 x 13."""
    r.door('N', 4, 5)
    r.draw('''
1............b
2............b
3...yyyyyyy..b
3...y.....y...
4...y.....y..k
2...y.....y..k
1...y.....y...
....yyyyyyy..c
.............c
33.........N..
12.42.......L.
...........WWW
gg.pp.r....W..
''', {'1': 'tyres3', '2': 'tyres2', '3': 'tyres3', '4': 'tyres4', 'b': 'shelf0 batt', 'y': '~platef', 'k': 'tbench', 'c': 'comp', 'g': 'gaspump1', 'p': 'drumR', 'r': 'press_'})
    r(4, 1, 'FLOOR=parking_wheel'), r(7, 2, 'FLOOR=parking_wheel'), r(2, 4, 'FLOOR=parking_wheel'), r(5, 0, 'FLOOR=parking_fuel'), r(8, 0, 'SHELF=repair_parts')
    r(5, 7, 'carO'), r(11, 1, 'tillg'), r(12, 1, 'tboxR')
    r.hang('N', 2, 'poster2'), r.hang('E', 10, 's_shock'), r.hang('W', 2, 'axe')


def plant(r):
    """16 x 13: generators and pumps either side of a service lane."""
    r.door('N', 2, 2), r.door('E', 9, 2)
    r.draw('''
m............sss
................
.gg..gg..gg.....
.gg..gg..gg.....
...............t
...............t
.ww..ww..ww....t
.ww..ww..ww.....
................
hhh..hhh..pp...L
................
tt.tt.tt.....cc.
xx.......N...cc.
'''.replace('gg', 'g.').replace('ww', 'w.').replace('g..g.', 'g..g.'), {'m': 'a11', 's': 'a10', 'g': 'diesel_', 't': 'redtank', 'w': 'pumpu', 'h': 'boiler_', 'p': 'airf', 'c': 'crated', 'x': 'drumY'})
    for x in range(0, 16):
        r(x, 8, 'warnline')
    r(3, 0, 'FLOOR=parking_fuel'), r(12, 1, 'SHELF=repair_parts')
    r.hang('N', 7, 's_shock'), r.hang('W', 6, 'ext'), r.hang('E', 3, 's_nosmoke')


def utility(r):
    """16 x 13: stores cage and cleaner's room."""
    r.door('N', 12, 2)
    r.door('W', 9, 2)
    r.draw('''
.....#ss.ss.....
.....#..........
bb...#......ss..
................
.........c..ss..
.....#..........
b.b..#......ss..
##.###..........
................
cc.ss.CCC=CCCCCC
cc....C.....L...
......C.........
ss.ss.C.pp.pp.pp
''', {'s': 'shelf0b', 'b': 'bucketm', 'c': 'cardb', 'C': 'chain', '=': 'chaindoor', 'p': 'crated'})
    r(4, 12, 'hoover'), r(0, 8, 'ksink')
    r.hang('W', 6, 'ext'), r.hang('E', 9, 'notice'), r.hang('N', 9, 'poster2')


def core(r):
    """8 x 10 stair hall, open to the car park on both long sides."""
    r.door('W', 4, 2), r.door('E', 4, 2), r.door('S', 3, 2)
    r.fl('steel', 0, 0, 7, 9)
    for x, y, k in ((0, 9, 'pot2'), (7, 9, 'v_cola'), (6, 9, 'v_snack'), (0, 0, 'binw'), (7, 0, 'pot2'), (7, 7, 'sofaE'), (7, 8, 'sofaE')):
        r(x, y, k)
    r.hang('N', 2, 'wmap'), r.hang('N', 4, 'exitw'), r.hang('W', 7, 'hydw')
    for x in range(8):
        r(x, 6, 'warnline')


def lobby(r):
    """21 x 10 round the centre stairs: broken lifts to the north, glass to the car park."""
    r.front('S', [(4, 3), (14, 3)])
    r.front('E', [(4, 2)]), r.front('W', [(4, 2)])
    r.fl('ornate', 0, 0, 20, 9), r.fl('red', 7, 2, 13, 6)
    for x in (3, 4, 9, 10, 15, 16):
        r(x, 9, 'liftdoor')
    for x, y, k in ((0, 9, 'pot0'), (20, 9, 'pot0'), (0, 0, 'pot0'), (20, 0, 'pot0'), (6, 8, 'liftb'), (12, 8, 'liftb'), (18, 8, 'liftb'), (1, 9, 'v_cola'), (19, 9, 'v_hot'),
                    (9, 0, 'sofaBM'), (10, 0, 'sofaBM'), (11, 0, 'sofaBM')):
        r(x, y, k)
    r.hang('N', 7, 'wmap'), r.hang('N', 13, 's_n1'), r.hang('N', 11, 'neonmall')


def dock(r):
    """37 x 15: raised bays facing the yard, with the north-west stairs at local (19, 7)."""
    r.door('N', 3, 4), r.door('N', 13, 4), r.door('N', 29, 4), r.door('S', 10, 3), r.door('E', 6, 2)
    r.draw('''
.........................m...........
..c...................c..m...c.......
.....................................
#......#.#......#........#..#.......#
.pp.......................xx...pp....
.pp.......................xx...pp....
...........dd........................
.................................f...
...........dd........................
.....................................
####.####........................bb.b
s......#......rr..rr.rr..rr..........
s..WW..#......rr..rr.rr..rr......bb.b
s..Wc..#.............................
s....L.#.....pppp............L..g....
'''.replace('#......#.#......#........#..#.......#', 'k......k.k......k........k..k.......k'),
           {'m': 'mailb', 'c': 'cone', 'k': 'bollard', 'p': 'pallet1', 'x': 'crate2', 'd': 'crated', 'f': 'forklift_', 'b': 'cratebig', 's': 'shelf0', 'r': 'shelf0b', 'g': 'drumG'})
    for x in list(range(3, 7)) + list(range(13, 17)) + list(range(29, 33)):
        r(x, 13, 'warnline')
    r(3, 2, 'desktop'), r(4, 2, 'clipboard')
    r.hang('N', 10, 's_warn2'), r.hang('N', 20, 'exitw'), r.hang('W', 8, 'hydw'), r.hang('S', 4, 'calendar')


def maintenance(r):
    """25 x 15."""
    r.door('S', 11, 3), r.door('W', 6, 2), r.door('E', 6, 2)
    r.draw('''
bbbb.llll..tttt..#ss.ss..
.................#.......
....n....n.......#....L..
.........................
..eeee....hh.....#ss.ss..
..e..e....hh.....#.......
..e..e...........##..####
..eeee...................
.........................
.........................
dd........cc..cc.........
dd...ww...cc..cc....aa...
.....ww.............aa...
ss.................N.....
ss..kk.....L....pp.pp.gg.
'''.replace('....n....n....', '..............').replace('..kk.....L....', '..kk..........').replace('dd........cc..cc.........', 'dd.L......cc..cc.........'),
           {'b': 'tbench', 'l': 'lathe', 't': 'lockY', 's': 'shelf0', 'e': '~platef', 'h': 'dpress', 'd': 'drumR', 'w': 'pallet2', 'c': 'crated', 'a': 'aircon', 'k': 'tyres3', 'p': 'pile3', 'g': 'gaspump2'})
    r(16, 2, 'FLOOR=parking_fuel'), r(20, 12, 'FLOOR=parking_wheel'), r(5, 12, 'SHELF=repair_parts'), r(12, 10, 'SHELF=repair_parts')
    r(3, 9, 'diesel_'), r(0, 14, 'tboxR'), r(2, 14, 'tboxY'), r(18, 14, 'batt')
    r.hang('N', 6, 'poster2'), r.hang('N', 15, 's_tools'), r.hang('E', 3, 'ext'), r.hang('W', 11, 's_nosmoke')


def canteen(r):
    """23 x 15."""
    r.door('S', 10, 3), r.door('W', 6, 2), r.door('E', 6, 2)
    r.draw('''
rgfk#..............lll.
....#..................
.L..#..WWWW..WWWW..lll.
.......cccc..cccc......
WWWWW..............lll.
.......cccc..cccc......
.......WWWW..WWWW..lll.
.......................
.......................
.......................
vv.....cccc..cccc...#d#
v......WWWW..WWWW...#.#
.......................
p...ss.ss...........###
p...ss.ss....N......#w.
'''.replace('...#d#', '...#w.').replace('...#.#\n', '...#..\n').replace('...###', '......'),
           {'r': 'stove1', 'g': 'griddle', 'f': 'fridge', 'k': 'ksink', 'c': 'wchair', 'l': 'lockG', 'v': 'v_meal', 's': 'sofaM', 'p': 'pot6', 'w': 'wc'})
    for x, y, k in ((1, 10, 'tray2'), (3, 10, 'soup'), (8, 12, 'mugr'), (14, 12, 'bread'), (9, 8, 'pizza'), (15, 3, 'mugr')):
        r(x, y, k)
    r.hang('N', 9, 'notice'), r.hang('N', 14, 'walltv'), r.hang('W', 9, 'menuw'), r.hang('S', 2, 's_nosmoke'), r.hang('E', 9, 'calendar')
    r.fl('checker', 0, 0, 18, 14)


def dispatch(r):
    """53 x 15 with the north-east stairs at local (33, 7)."""
    r.door('N', 6, 4), r.door('N', 40, 4), r.door('S', 20, 3), r.door('S', 45, 3), r.door('W', 6, 2)
    for n, x in enumerate((12, 16, 20, 24)):
        for y in (1, 2, 3, 4, 9, 10, 11, 12):
            if x == 20 and y < 6:
                continue
            r(x, y, ('shelf0', 'crated', 'shelf0b', 'crateg', 'shelf0')[(y + n) % 5]), r(x + 1, y, ('crated', 'shelf0b', 'shelf0', 'crate2')[(y * 2 + n) % 4])
    r.draw('''
.......................
.......................
.......................
..pp........pp...xx.xx.
..pp........pp.........
...............f.xx.xx.
.......................
.......................
..................mm.mm
..................mm.mm
.........WWWW..........
.........W..W....ss.ss.
.........W.c....N......
L........W..W....ss.ss.
.......................
''', {'p': 'pallet1', 'x': 'crated', 'f': 'forklift_', 'c': 'ochair:W', 'm': 'mailb', 's': 'cratebig'}, x=30)
    r(39, 3, 'desktop'), r(39, 2, 'phoneY'), r(41, 4, 'clipboard')
    r(1, 0, 'cont2'), r(1, 3, 'cont5'), r(1, 10, 'aidcrate'), r(3, 10, 'aidcrate'), r(1, 12, 'aidcrate'), r(8, 3, 'scale_')
    for x in list(range(6, 10)) + list(range(40, 44)):
        r(x, 13, 'warnline')
    r.hang('N', 14, 's_warn2'), r.hang('N', 25, 'poster3'), r.hang('N', 36, 'exitw'), r.hang('W', 9, 'hydw'), r.hang('E', 8, 'notice')


ROOMS = {f.__name__: f for f in (ticket, carwash, entrance, tyres, plant, utility, core, lobby, dock, maintenance, canteen, dispatch)}

CARS = ('wreckT', 'wreckG', 'wreckV', 'wreckW', 'carO', 'carB', 'carR', 'wreckT', 'wreckW', 'wreckG')


def in_room(m, x, y):
    return any(z == 1 and b[0] <= x <= b[2] and b[1] <= y <= b[3] for z, _, b, _ in m.rooms)


def car_park(m):
    """Bays in back-to-back columns between the driving lanes, pillars down the middle."""
    x0, y0, x1, y1 = BUILDING
    lane = set()
    for box in LANES:
        lane |= {(x, y) for x in range(box[0], box[2] + 1) for y in range(box[1], box[3] + 1)}
    for (x, y) in lane:
        m.floor[x, y, 1] = '/turf/floor/plating/road'
    # Centre lines and arrows only on the long lanes.
    for box in LANES[:4]:
        y = box[1] + 2
        for x in range(box[0] + 1, box[2]):
            if x % 4 < 2 and not any(b[0] - 1 <= x <= b[2] + 1 for b in LANES[4:]):
                m.floor[x, y, 1] = '/turf/floor/plating/road/whiteline'
    n = 0
    for left, right in ((32, 77), (84, 106), (113, 158)):
        for bottom in (48, 66, 84):
            columns = []
            x = left
            while x + 4 <= right:
                columns.append(x)
                x += 5 if len(columns) % 2 == 0 else 9
            for i, cx in enumerate(columns):
                for row in range(4):
                    cy = bottom + row * 3
                    cells = [(xx, yy) for xx in range(cx, cx + 5) for yy in range(cy, cy + 3)]
                    if any((xx, yy, 1) in m.walls or (xx, yy, 1) in m.keep or m.floor.get((xx, yy, 1)) != m.asphalt for xx, yy in cells):
                        continue
                    for xx in range(cx, cx + 5):
                        m.floor[xx, cy, 1] = '/turf/floor/plating/road/whiteline'
                    n += 1
                    # Leave the ways to the centre stairs, the west door and both ramps open.
                    if n % 9 in (0, 5) or 84 <= cx <= 106 and row in (0, 3):
                        continue
                    car = CARS[(n * 7 + row) % len(CARS)]
                    if car.startswith('car'):
                        m.put(cx + 1, cy + 1, 1, car)
                    else:
                        m.put(cx + (0 if car == 'wreckG' else 1), cy, 1, car)
            # Pillars stand where four bays meet.
            for i in range(1, len(columns), 2):
                for py in (bottom, bottom + 6, bottom + 11):
                    for tx in (columns[i] - 1,):
                        if m.free(tx, py, 1) and m.floor[tx, py, 1] == m.asphalt and not in_room(m, tx, py):
                            m.wall(tx, py, 1, 'cement')
    # What the shops and the caretakers left along the north wall.
    left = ('dumpster', 'dumpo', 'pallet1', 'crated', 'crated', 'cratebig', 'pallet2', 'drumB', 'drumR', 'cone', 'trolley', 'trolley', 'trolley', 'tyres1', 'tyres3', 'mailb', 'hazbar', 'hazbar', 'jersey1', 'jersey1')
    for i, x in enumerate(range(27, 164)):
        if x % 13 in (5, 6, 7, 8):
            continue
        for y in (107, 106) if x % 13 in (0, 1, 2, 9) else (107,):
            if m.free(x, y, 1):
                m.put(x, y, 1, left[(i // 2 * 7 + y) % len(left)])
    for x, y, car in ((38, 103, 'wreckL'), (58, 103, 'wreckV'), (72, 103, 'carB'), (99, 103, 'wreckL'), (120, 103, 'wreckW'), (141, 103, 'wreckT'), (152, 103, 'wreckG')):
        m.put(x, y, 1, car)
    # Crossings, trolley parks and signs along the lanes.
    for x in (94, 95, 96):
        for y in range(60, 66):
            m.put(x, y, 1, 'zebra')
    for x, y, k in ((71, 57, 'trolley'), (72, 57, 'trolley'), (73, 57, 'trolley'), (118, 74, 'trolley'), (119, 74, 'trolley'),
                    (45, 41, 'noentry'), (54, 41, 'parkw'), (123, 41, 'parkw'), (132, 41, 'stopw'), (25, 58, 'bollardi'), (25, 66, 'bollardi'),
                    (25, 52, 'binw'), (165, 52, 'binw'), (25, 90, 'drumY'), (165, 90, 'drumB'), (165, 74, 'phonebox'), (25, 74, 'phonebox')):
        if m.free(x, y, 1):
            m.put(x, y, 1, k)


def outside(m):
    """Highways, service road, yards, railway and the overgrown verges."""
    rnd = m.random
    x0, y0, x1, y1 = BUILDING
    road = '/turf/floor/plating/road'
    for name, box in ROADS.items():
        m.fill(1, box, road)
    # South highway: two carriageways with a broken barrier between them.
    for x in range(2, 176):
        m.floor[x, 5, 1] = m.floor[x, 12, 1] = road + '/whiteline'
        if x % 6 < 3:
            m.floor[x, 8, 1] = m.floor[x, 14, 1] = road + '/whiteline'
    for x in range(14, 172):
        if 60 <= x <= 100 or 44 <= x <= 55 or 122 <= x <= 133 or x % 23 in (0, 1, 2):
            continue
        m.put(x, 11, 1, 'jersey3' if x % 7 == 0 else 'jersey2' if x % 5 == 0 else 'jersey1')
    for y in range(20, 156):
        if y % 6 < 3:
            m.put(182, y, 1, 'laneline:E')
    for x, y, k in ((26, 13, 'wreckL'), (36, 14, 'wreckT'), (62, 14, 'wreckV'), (108, 13, 'wreckL'), (117, 14, 'wreckG'), (140, 7, 'wreckT'), (150, 13, 'wreckW'),
                    (120, 7, 'wreckV'), (160, 8, 'wreckG'), (57, 14, 'carR'), (155, 6, 'carO'), (103, 14, 'carB'),
                    (177, 30, 'wreckU'), (185, 44, 'wreckU'), (177, 58, 'wreckT'), (185, 70, 'wreckG'), (178, 100, 'wreckU'), (184, 112, 'wreckW'), (177, 124, 'wreckV'), (186, 128, 'wreckU'), (177, 140, 'wreckG')):
        m.put(x, y, 1, k)
    for x, y in ((24, 13), (24, 15), (106, 13), (106, 15), (138, 7), (187, 118), (182, 116)):
        m.put(x, y, 1, 'cone')
    # A collapsed checkpoint across the far end of each highway.
    for y in range(6, 17):
        m.put(3, y, 1, 'hazbar' if y % 3 else 'jersey3')
    for x in range(177, 188):
        m.put(x, 156, 1, 'hazbar' if x % 3 else 'jersey3')
    for x in range(178, 187, 2):
        m.put(x, 157, 1, 'sandb')
    # Service road and the delivery yard.
    for y in range(20, 134):
        if y % 6 < 3:
            m.put(13, y, 1, 'laneline:E')
    m.fill(1, OUTSIDE['Delivery yard'], 'concrete')
    for x, y, k in ((30, 134, 'cont1'), (30, 136, 'cont3'), (36, 135, 'cont4'), (44, 137, 'cont2'), (60, 135, 'cont5'), (60, 137, 'cont3'), (66, 136, 'cont1'),
                    (50, 129, 'wreckL'), (92, 132, 'wreckL'), (84, 136, 'crane_'), (100, 136, 'dumpster'), (102, 136, 'dumpo'), (104, 136, 'dumpster'), (72, 131, 'forklift_'),
                    (110, 133, 'pallet1'), (111, 133, 'pallet2'), (112, 134, 'crated'), (113, 134, 'crated'), (24, 130, 'drumR'), (25, 130, 'drumR'), (25, 131, 'drumB'),
                    (94, 137, 'pallet1'), (95, 137, 'pallet1'), (54, 137, 'mailbox'), (74, 126, 'crated'), (75, 126, 'crated'), (76, 126, 'cratebig'), (74, 127, 'pallet1'),
                    (80, 127, 'wreckV'), (16, 135, 'wreckG'), (18, 125, 'dumpster'), (40, 131, 'pallet1'), (42, 127, 'crated'), (43, 127, 'crateg'), (43, 128, 'crated'), (68, 128, 'drumB'), (69, 128, 'drumY'), (106, 128, 'wreckL'), (88, 127, 'pallet2'), (89, 127, 'pallet1')):
        m.put(x, y, 1, k)
    for x in range(28, 32):
        m.put(x, 126, 1, 'hatchm')
    for lo in (28, 38, 54):
        for x in range(lo, lo + 4):
            for y in range(125, 132):
                if m.free(x, y, 1) and x in (lo, lo + 3):
                    m.put(x, y, 1, 'laneline:E')
    # Aid checkpoint: tents would block the sprites we have, so barriers and crates.
    m.fill(1, OUTSIDE['Aid checkpoint'], 'gravel')
    for x in range(120, 150):
        if x not in (126, 127, 128, 129, 130, 140, 141):
            m.put(x, 138, 1, 'hesco')
    for y in range(127, 138):
        if y not in (131, 132, 133):
            m.put(120, y, 1, 'sandb')
    for x, y, k in ((123, 128, 'aidcrate'), (124, 128, 'aidcrate'), (123, 130, 'cratem'), (133, 128, 'medbed'), (135, 128, 'medbed'), (137, 128, 'medbed'), (134, 128, 'iv'), (133, 131, 'wctr kitA'), (134, 131, 'wctr'),
                    (140, 129, 'cont4'), (145, 133, 'wreckW'), (152, 128, 'fieldbed'), (154, 128, 'fieldbed'), (156, 128, 'fieldbed'), (152, 131, 'fieldbed'), (154, 131, 'fieldbed'),
                    (160, 134, 'genny'), (161, 134, 'drumY'), (166, 130, 'watertank_'), (167, 130, 'watertank_'), (138, 135, 'flagpole'), (160, 129, 'wctr radiog'), (161, 129, 'wctr')):
        m.put(x, y, 1, k)
    # Main entrance plaza.
    m.fill(1, OUTSIDE['Main entrance plaza'], 'grid')
    for x in range(81, 107, 3):
        if x not in (90, 93, 96, 99):
            m.put(x, 18, 1, 'bollard')
    for x, y, k in ((82, 21, 'box0'), (82, 23, 'box2'), (105, 21, 'box0'), (105, 23, 'box2'), (86, 24, 'sofaM'), (87, 24, 'sofaM'), (101, 24, 'sofaM'), (102, 24, 'sofaM'),
                    (93, 21, 'fountain'), (89, 20, 'binw'), (84, 19, 'mailbox'), (103, 19, 'phonebox')):
        m.put(x, y, 1, k)
    # Railway: three tracks on ballast, with wagons and a signal hut.
    x0r, y0r, x1r, y1r = OUTSIDE['Railway']
    m.fill(1, (x0r, y0r, x1r, y1r), 'ballast')
    for y in (145, 149, 154):
        for x in range(x0r, x1r + 1):
            m.put(x, y, 1, 'track:E')
    for x in (12, 16, 20, 24, 100, 104, 108, 150, 154):
        m.put(x, 154, 1, 'tankwag:E')
    for x in (40, 44, 48, 126, 130):
        m.put(x, 145, 1, ('cont1', 'cont3', 'cont4')[x % 3])
    for x in range(66, 92):
        m.fill(1, (x, 151, x, 152), 'concrete')
    for x, y, k in ((68, 152, 'sofaM'), (69, 152, 'sofaM'), (87, 152, 'sofaM'), (88, 152, 'sofaM'), (72, 152, 'binw'), (84, 152, 'v_cola')):
        m.put(x, y, 1, k)
    # Fences: along the railway and the service road, with ways through.
    for x in range(20, 175):
        if x in (76, 77, 78, 79, 80, 126, 127, 128, 129, 130, 40, 41, 42):
            continue
        m.put(x, 141, 1, 'chaincut' if x % 29 == 0 else 'chain')
    for y in range(20, 124):
        if 58 <= y <= 67 or 94 <= y <= 101:
            continue
        m.put(19, y, 1, 'chaincut' if y % 31 == 0 else 'chain')
    # The footpath from the service road to the car park's west door.
    m.fill(1, (18, 60, 23, 65), 'slab'), m.fill(1, (2, 58, 9, 62), 'slab')
    m.fill(1, OUTSIDE['Storm drain'], 'cobble')
    m.fill(1, (2, 95, 9, 100), 'dirt')
    for y in (92, 93, 102, 103):
        m.put(4, y, 1, 'stone1'), m.put(7, y, 1, 'stone2')
    m.fill(1, (167, 110, 175, 114), 'slab'), m.fill(1, (167, 38, 175, 42), 'slab')
    for y in (108, 109, 115, 116):
        m.put(170, y, 1, 'chain')
    # Street lamps and pylons.
    for x in range(24, 172, 18):
        if not 46 <= x <= 53 and not 80 <= x <= 107 and not 124 <= x <= 131:
            m.put(x, 19, 1, 'lampb' if x % 4 else 'lampp')
    for y in range(26, 150, 18):
        m.put(175, y, 1, 'lampb' if y % 4 else 'lampp') if m.free(175, y, 1) else None
        m.put(18, y, 1, 'lampp') if m.free(18, y, 1) else None
    for x, k in ((70, 'ad1'), (112, 'ad2'), (142, 'ad3')):
        m.put(x, 20, 1, 'billboard'), m.put(x, 20, 1, k + '/4,18')
    # Overgrown verges: trees in clumps, bushes and flowers.
    grass = '/turf/floor/grass'
    spots = [(x, y) for (x, y, z), f in m.floor.items() if z == 1 and f == grass]
    spots.sort()
    trees = set()
    for x, y in spots:
        if (x, y, 1) in m.keep or (x, y, 1) in m.objs:
            continue
        clump = ((x * 5 + y * 3) // 17 + (x * 2 - y * 7) // 23) % 4
        roll = rnd.random()
        if roll < (0.13 if clump == 0 else 0.03) and all((x + dx, y + dy) not in trees for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            near = [(x + dx, y + dy, 1) for dx in range(-2, 3) for dy in range(-2, 3)]
            if not any(p in m.keep for p in near):
                m.put(x, y, 1, rnd.choice(('tree1', 'tree2', 'tree3', 'tree4', 'tree5', 'dead1', 'dead2', 'pine')) + '/-16,0')
                trees.add((x, y))
        elif roll < 0.22:
            m.put(x, y, 1, rnd.choice(('bush1', 'bush4', 'bush8', 'bush12', 'bush17', 'bush22', 'bush30', 'bush36', 'flow1', 'flow5', 'flow9', 'stump')) if roll < 0.215 else 'stone1')
