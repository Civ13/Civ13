"""Retail floor rooms: the big stores, small shops, security and clinic.

Each function furnishes one room from mall_layout.RETAIL. Drawings run north to
south. The hypermarket, department store and their stockrooms lie north of the
concourse; furniture, hardware and the small shops lie south of it.
"""

# Show rooms in the furniture store: 10 wide, 9 deep, back wall to the north.
SETS = {
    'living': ('''
##########
#v.b...b.#
#..c.....#
s.zz..e..#
s.zz......
s.........
..........
.p.SSSS.p.
..........''', {'v': 'tvw_', 'b': 'bookcase', 'c': 'rugA', 's': 'sofaW', 'z': 'coffeet', 'e': 'comfy', 'S': 'sofaBM', 'p': 'pot0'}, 'fwood'),
    'bedroom': ('''
##########
#nBBn..kk#
#.bb....d#
#.........
#w........
#w..rr....
.........m
.o....SS.m
..........''', {'n': 'wnight', 'B': 'padded', 'b': 'rugB', 'k': 'cabinet', 'd': 'dresser', 'w': 'cabinet', 'r': 'rugC', 'm': 'mirrorstand', 'o': 'comfy', 'S': 'sofaBM'}, 'parquet'),
    'kitchen': ('''
##########
#Rskfdd..#
#R.......#
#R..RRRR..
#R..RRRR..
#...hhhh..
#.........
f...wwww.p
....cccc..''', {'s': 'stove1', 'k': 'ksink', 'f': 'fridge', 'd': 'dishw', 'h': 'chair:N', 'w': 'wctr', 'c': 'wchair:N', 'p': 'pot3'}, 'checker'),
    'office': ('''
##########
#bb.WWW.f#
#...We..f#
#...W.....
#.........
#t........
#.....WW..
#p....cW..
..........''', {'b': 'bookcase', 'e': 'exec', 'f': 'tallfile', 't': 'tv', 'c': 'ochair', 'p': 'pot1'}, 'wood'),
    'nursery': ('''
##########
#u.u..g.k#
#n.n..x.k#
#.........
#..rr.....
#..rr..t..
......ttt.
.q........
..........''', {'u': 'bunk', 'n': 'nightstand', 'g': 'knight', 'k': 'dresserW', 'x': 'cardb gift2', 'r': '~blue', 't': 'nightstand', 'q': 'corgi'}, 'orange'),
    'dining': ('''
##########
#i.b..b.p#
#........#
#..cccc...
#..WWWW...
#..WWWW...
#..hhhh...
p........j
..........''', {'i': 'clockg', 'b': 'cabg', 'c': 'wchair', 'h': 'wchair:N', 'p': 'pot5', 'j': 'juke'}, 'chevron'),
    'bathroom': ('''
##########
#k.k#a.w.#
#...#a...#
#...#.....
#t......l.
###.......
#a..u.....
#a......p.
..........''', {'k': 'sinkw', 'a': 'bath', 'w': 'washm', 't': 'wc', 'l': 'laundry', 'u': 'bathmat', 'p': 'pot8'}, 'white'),
    'lounge': ('''
##########
#pLSSSRp.#
#..zzz...#
#........W
#c......cW
#c.rrrr.cW
#..rrrr..W
.........W
..........''', {'L': 'sofaL', 'R': 'sofaR', 'S': 'sofaM', 'z': 'coffeetw', 'c': 'comfy', 'r': '~red', 'p': 'pot2'}, 'tdark'),
    'studio': ('''
##########
#f.e..E.y#
#........#
#..ss.....
#..ss..j..
#.........
.w..w..w..
..........
.p......p.''', {'f': 'filmp', 'e': 'easel', 'E': 'easel', 'y': 'piano_', 's': 'fsofa', 'j': 'recordp', 'w': 'comfy', 'p': 'potE1'}, 'weave'),
}


def furniture(r):
    r.front('N', [(9, 3), (32, 3)])
    names = ('kitchen', 'dining', 'bathroom', 'office',
             'bedroom', 'nursery', 'lounge', 'studio', 'living')
    spots = ((1, 25), (12, 25), (23, 25), (34, 25), (1, 13), (12, 13), (23, 13), (34, 13), (1, 1))
    for name, (x, y) in zip(names, spots):
        rows, legend, floor = SETS[name]
        r.fl(floor, x, y, x + 9, y + 8)
        r.draw(rows, legend, x, y)
    # Flat-pack aisle and tills in the south-east.
    r.fl('concrete', 12, 0, 44, 11)
    flat = ('crated', 'crateg', 'crated', 'cratebig', 'crate2', 'shelf0', 'crated')
    for y in (1, 4, 7):
        for x in range(13, 34):
            if x in (20, 27):
                continue
            r(x, y, flat[(x // 2 + y) % 7]), r(x, y + 1, flat[(x // 2 + y * 2 + 3) % 7])
    for x, y in ((18, 1), (25, 4), (32, 7)):
        r.clear(x, y)
        r(x, y, 'SHELF=repair_parts')
    for y in (2, 5, 8):
        r(37, y, 'ctr'), r(38, y, 'ctr'), r(39, y, 'ctr tillg'), r(39, y + 1, 'lchair')
    r(43, 1, 'trolley'), r(43, 2, 'trolley'), r(43, 3, 'trolley'), r(42, 10, 'v_hot'), r(41, 10, 'v_snack')
    for x, y, s in ((6, 17, 'LOOT'), (17, 32, 'LOOT'), (30, 23, 'NPC'), (20, 2, 'LOOT'), (30, 35, 'NPC'), (36, 27, 'LOOT')):
        r(x, y, s)
    for x in (3, 15, 21, 27, 40):
        r.hang('N', x, 'sale')
    r.hang('W', 23, 'paint1'), r.hang('W', 11, 'paint5'), r.hang('E', 23, 'paint3'), r.hang('S', 5, 'exitw')
    # The way in: this week's sofas, wardrobes and tables on show either side of a runner.
    r.fl('blue', 1, 34, 42, 36)
    for x, row in ((1, 'sofaM sofaM lampstand'), (5, 'cabinet cabinet dresser'), (14, 'sofaM sofaM nightstand'), (19, 'dresserW wardrobe wardrobe'), (24, 'cabg cabg bookcase'), (28, 'sofaM sofaM pot0'), (37, 'dresser dresser cabinet'), (41, 'sofaM sofaM')):
        for i, key in enumerate(row.split()):
            r(x + i, 36, key)
    for x in (0, 11, 22, 33):
        r(x, 35, 'pot4')


def clothes(r):
    """14 x 22: the film's clothes shop. Rails, a mannequin window, fitting rooms."""
    r.front('N', [(6, 2)])
    r.door('E', 8, 2)
    r.draw('''
.m.f.......m.f
..............
A..BBB..CCC..D
A..BBB..CCC..D
.............D
A.....tt......
A..kk.tt.ee..D
...kk....ee..D
..............
..rrr....rrr..
..r.r....r.r.L
..rrr....rrr..
..............
WWWWW.........
..c.W.........
gg..W..ss.....
####WW..#####.
...N..........
.######.######
.b#b.#b.#b.#..
.v#v.#v.#v.#.L
.o#o.#o.#o.#..
'''.replace('.b#b.#b.#b.#..', 'b.#b.#b.#b.#..').replace('.v#v.#v.#v.#.L', '..#..#..#..#.L').replace('.o#o.#o.#o.#..', 'o.#o.#o.#o.#..').replace('.######.######', 'v.#v.#v.#v.##.'),
           {'m': 'mannF', 'f': 'mannK', 'A': 'rackA', 'B': 'rackD', 'C': 'rackE', 'D': 'rackB', 't': 'wctr', 'k': 'clothes', 'e': 'rackC', 'r': 'clothes', 'c': 'wchair',
            'g': 'cardb', 's': 'sofaBM', 'b': 'wchair', 'v': 'curtain', 'o': 'coats'})
    r(6, 16, 'dressA'), r(7, 16, 'coatB'), r(6, 15, 'hatC'), r(7, 15, 'shoeB'), r(1, 8, 'tillg'), r(3, 8, 'hatB')
    worn = ('dressB', 'coatA', 'dressC', 'suitA', 'coatC', 'dressA', 'coatB', 'suitB', 'shirtA', 'coatD')
    rails = [(x, y) for y in (10, 11, 12) for x in (2, 3, 4, 9, 10, 11) if y != 11 or x not in (3, 10)]
    rails += [(3, 14), (4, 14), (3, 15), (4, 15)]
    for n, (x, y) in enumerate(rails):
        if (r.x0 + x, r.y0 + y, r.z) in r.m.objs:
            r(x, y, worn[(n * 3) % len(worn)] + '/0,4')
    r.hang('W', 5, 'mirror'), r.hang('E', 6, 'mirror'), r.hang('N', 4, 'sale'), r.hang('W', 13, 'poster1')
    r.fl('red', 2, 9, 11, 19), r.fl('wcarpet', 0, 0, 13, 5)


def sweets(r):
    r.front('E', [(6, 2)])
    r.draw('''
mmm.ssss.sss..
..............
m...........m.
m..tt..tt.....
m..tt..tt.....
.....L........
..............
..............
b..dd..dd..d..
b..dd..dd..d..
b.............
..TTTTTTT...N.
..T.....T...x.
v.T.kk..T...x.
v.L.....T...x.
''', {'m': 'shelf0 pile11_', 's': 'shelf1', 't': 'wctr', 'b': 'bookcase', 'd': 'shelf2', 'v': 'v_snack', 'k': 'cooler', 'x': 'v_cig'})
    for x, y, k in ((3, 11, 'sweets'), (4, 11, 'candy'), (3, 10, 'choc'), (4, 10, 'cookie'), (7, 11, 'donutg'), (8, 11, 'pretzel'), (7, 10, 'muffin'), (8, 10, 'choc'),
                    (3, 3, 'tillg'), (5, 3, 'sweets'), (7, 3, 'candy')):
        r(x, y, k)
    r.hang('N', 3, 'donut'), r.hang('W', 6, 'ad3'), r.hang('E', 12, 'open_')
    r.fl('pink', 1, 8, 10, 13), r.fl('checker', 0, 0, 13, 6)


def luggage(r):
    r.front('W', [(6, 2)])
    r.draw('''
aa.bb.cc.dd.ee
..............
.............f
..gg..hh..gg.f
..gg..hh..gg.f
.............f
..............
..............
...rrrrr.....N
..arbbbrc.....
...rrrrr..WWWW
..........W...
.L........W.c.
..........W...
ss.ss.ss..W..L
''', {'a': 'shelf0 bagA', 'b': 'shelf0 bagB', 'c': 'shelf0 bagC', 'd': 'shelf0 bagE', 'e': 'shelf0 bagF', 'f': 'shelf0 bagH', 'g': 'wctr bagD', 'h': 'wctr bagB', 'r': '~blue',
      's': 'crated'})
    r(12, 2, 'lchair'), r(11, 4, 'tillg'), r(13, 4, 'folder_y')
    r.hang('N', 6, 's_map'), r.hang('E', 5, 'ad2'), r.hang('S', 7, 'neontravel')
    r.fl('parquet', 0, 6, 13, 14)


def radio(r):
    """14 x 10: small repair shop."""
    r.front('W', [(4, 2)])
    r.draw('''
s.ss.ss.ss.ss.
..............
..........RRRR
RRRRR.....R..R
....R.........
....R.....RRRR
.c..R...L.....
....R.........
###.########.#
p...x...bb..Lw
''', {'s': 'shelf0 radioA', 'c': 'ochair', 'p': 'pile5', 'x': 'pile2', 'b': 'crated', 'w': 'a9'})
    for x, y, k in ((1, 6, 'radioA'), (3, 6, 'tvb'), (4, 5, 'tillg'), (10, 7, 'radioB'), (12, 7, 'recorder'), (13, 7, 'tvw'), (11, 4, 'headset'), (13, 4, 'tboxY'), (4, 3, 'radioC')):
        r(x, y, k)
    r.hang('N', 7, 'wspeaker'), r.hang('E', 5, 's_shock'), r.hang('N', 3, 'poster2')


def books(r):
    """14 x 11."""
    r.front('W', [(4, 2)]), r.front('N', [(9, 2)])
    r.draw('''
bb.bbb........
............bb
..bb.bb.bb..bb
..bb.bb.bb....
.............b
.............b
..rrrrr......b
..rfFfr.bb.bb.
..rrrrr.bb.bb.
WWWW..........
.c.WL..bbbbbbN
''', {'b': 'bookcase', 'r': '~green', 'f': 'comfy', 'F': 'coffeet', 'c': 'wchair'})
    r(4, 3, '~green'), r(1, 1, 'tillg'), r(3, 1, 'book')
    r.hang('E', 2, 'paint2'), r.hang('S', 2, 'poster3')
    r.fl('wood', 7, 0, 13, 10)


def hardware(r):
    """45 x 38: racking, paint, a garden section and a timber yard. Cache 62 is at local (39, 5)."""
    r.front('N', [(8, 3), (34, 3)])
    r.door('W', 34, 2)
    goods = ('shelf0', 'drumB', 'shelf0 tboxR', 'crateg', 'shelf3', 'shelf0 tboxB', 'drumY', 'shelf0b', 'pallet1', 'shelf0 tboxY', 'drumR', 'shelf3')
    for n, y in enumerate((8, 12, 16, 20, 24)):
        for x in range(2, 28):
            if x in (10, 11, 19, 20):
                continue
            for dy in (0, 1):
                r(x, y + dy, goods[(x // 3 + n * 5 + dy * 2) % len(goods)])
        r(10, y, 'cone') if n % 2 else r(20, y + 1, 'cardb')
    # Garden centre behind a low fence.
    r.fl('grass', 31, 11, 44, 27), r.fl('stonef', 36, 11, 38, 27)
    for y in range(12, 27, 3):
        for x, k in ((31, 'box0'), (33, 'box3'), (34, 'pot0'), (40, 'box2'), (41, 'pot4'), (43, 'box5'), (44, 'tiki')):
            r(x, y, {12: k, 15: 'box8' if x < 40 else 'pot1', 18: k, 21: 'bush' if x in (31, 44) else 'box9', 24: 'potE1' if x in (33, 41) else k}[y])
    r(37, 19, 'fountain')
    for x in (32, 33, 34, 40, 41, 42):
        r(x, 28, 'grail_')
    r(31, 28, 'grail_'), r(35, 28, 'grail_'), r(39, 28, 'grail_'), r(43, 28, 'grail_'), r(44, 28, 'grail_')
    # Checkouts and customer service.
    for x in (4, 9, 14, 19, 24):
        r(x, 30, 'ctr'), r(x, 31, 'ctr'), r(x, 32, 'ctr tillg'), r(x + 1, 31, 'lchair:W')
    r(30, 35, 'trolley'), r(31, 35, 'trolley'), r(29, 36, 'trolley'), r(1, 35, 'v_cola'), r(2, 35, 'v_hot'), r(13, 35, 'sofaM'), r(14, 35, 'sofaM'), r(16, 35, 'pot3')
    # Trade counter, tool crib with the locked cache, timber yard.
    r.draw('''
#######.#########
#.........C.....#
#.WWWW....C.xx..#
#.W..W....C.....#
#.W.cW....=..K..#
#.........C.....#
#.LL......C.tt..#
#.........C.tt..#
'''.replace('LL', 'L.'), {'C': 'chain', '=': 'chaindoor', 'x': 'toolrack', 'K': '~warnf', 't': 'crated', 'c': 'wchair'}, 28, 0)
    r(31, 5, 'tillg'), r(33, 4, 'tboxR')
    r.fl('concrete', 0, 0, 27, 6)
    for x in range(1, 25):
        if x % 6:
            r(x, 1, ('planks', 'timber', 'planks', 'crateg')[x // 6]), r(x, 2, ('timber', 'planks', 'crated', 'planks')[x // 6])
            r(x, 5, ('planks', 'pallet1', 'timber', 'planks')[x // 6])
    r(26, 1, 'forklift_'), r(26, 4, 'lathe')
    for x, y, s in ((11, 10, 'LOOT'), (20, 18, 'LOOT'), (12, 22, 'NPC'), (37, 14, 'LOOT'), (22, 4, 'NPC'), (37, 24, 'NPC'), (13, 12, 'SHELF=repair_parts'), (24, 17, 'SHELF=repair_parts'), (5, 20, 'SHELF=repair_parts'), (16, 25, 'SHELF=repair_parts'), (22, 9, 'SHELF=repair_parts')):
        if s[:5] == 'SHELF':
            r.clear(x, y)
        r(x, y, s)
    r.hang('N', 3, 's_tools'), r.hang('N', 14, 'sale'), r.hang('N', 28, 'poster2'), r.hang('W', 20, 'hydw'), r.hang('W', 10, 'exitw'), r.hang('E', 33, 'axe'), r.hang('S', 12, 's_sec')


def grocery(r):
    """61 x 27: aisles, chillers, produce hall, bakery and checkouts."""
    r.front('S', [(4, 3), (28, 3), (52, 3)])
    r.door('N', 8, 3), r.door('N', 44, 3)
    kinds = (('shelf1', 'shelf2'), ('shelf2', 'shelf2'), ('shelf1', 'shelf0'), ('shelf0b', 'shelf1'), ('shelf2', 'shelf0'), ('shelf1', 'shelf1'))
    for n in range(6):
        x = 21 + n * 5
        for y in range(9, 22):
            if y == 15:
                continue
            a, b = kinds[n]
            r(x, y, a if (y + n) % 6 else 'shelf0b'), r(x + 1, y, b if (y * 3 + n) % 7 else 'shelf0')
    # Produce hall in the west, on a wooden floor.
    r.fl('weave', 1, 9, 17, 21)
    produce = ('cabbage', 'carrot', 'tomato', 'corn', 'melon', 'pumpkin', 'orange', 'banana', 'apple', 'grapes', 'pineapple', 'lemon')
    for n, (x, y) in enumerate((x, y) for y in (10, 14, 18) for x in (3, 7, 11, 15)):
        for dx in (0, 1):
            for dy in (0, 1):
                r(x + dx, y + dy, 'wctr basketg/0,-2')
                r(x + dx, y + dy, produce[n] + '/0,2')
                r(x + dx, y + dy, produce[n] + '/5,7')
    for x in range(1, 18):
        if x % 4:
            r(x, 8, 'fruitc ' + produce[x % 12] + '/0,3')
    # Bakery and butcher counters along the north wall.
    r.row(24, 12, 26, 'ctr'), r.row(24, 28, 40, 'ctr')
    for x, k in ((13, 'bread'), (15, 'baguette'), (17, 'cake'), (19, 'pie'), (21, 'bread'), (23, 'muffin'), (25, 'cake2'), (29, 'steak'), (31, 'sausage'), (33, 'roast'), (35, 'fishg'), (37, 'crab'), (39, 'lobster')):
        r(x, 24, k)
    for x, k in ((13, 'oven'), (15, 'stove2'), (17, 'stove2'), (19, 'shelf0 bread'), (21, 'shelf0 bread'), (23, 'fridge'), (30, 'spike'), (32, 'spike'), (34, 'grinder'), (36, 'fridge'), (38, 'fridge')):
        r(x, 26, k)
    # Chillers and drinks down the east side.
    r.fl('white', 51, 6, 60, 26)
    r.col(60, 7, 24, 'fridge'), r.col(54, 9, 14, 'frz'), r.col(55, 9, 14, 'frz'), r.col(54, 17, 22, 'icecr'), r.col(55, 17, 22, 'frzo')
    # Seven checkouts facing the concourse; four still have a drawer worth searching.
    for n in range(7):
        x = 9 + n * 6
        if x in (27, 33):
            continue
        r(x, 5, 'ctr'), r(x, 4, 'ctr'), r(x, 3, 'TILL=register_cash' if n in (0, 1, 5, 6) else 'ctr tillg'), r(x + 1, 4, 'lchair:W')
    r(1, 2, 'trolley'), r(1, 3, 'trolley'), r(1, 4, 'trolley'), r(0, 2, 'trolley'), r(48, 1, 'trolley'), r(57, 2, 'trolley'), r(58, 2, 'trolley'), r(23, 1, 'v_cola'), r(24, 1, 'v_snack')
    # Tins worth taking, two to an aisle.
    for x, y in ((21, 12), (22, 18), (27, 10), (31, 20), (36, 11), (37, 17), (41, 13), (46, 19)):
        r.clear(x, y)
        r(x, y, 'SHELF=canned_food')
    for x, y, s in ((19, 15, 'NPC'), (39, 16, 'NPC'), (57, 16, 'NPC'), (28, 22, 'LOOT'), (49, 8, 'LOOT'), (1, 24, 'LOOT'), (57, 25, 'LOOT')):
        r(x, y, s)
    for x in (10, 22, 38, 50):
        r.hang('S', x, 'sale')
    r.hang('N', 18, 'menuw'), r.hang('W', 14, 'ad2'), r.hang('W', 20, 'ad3'), r.hang('N', 34, 's_open'), r.hang('N', 4, 'hydw'), r.hang('N', 55, 'exitw')


def groceryback(r):
    """61 x 15 with the north-west stairs at local (19, 7)."""
    r.door('E', 6, 2)
    r.fl('concrete', 0, 0, 34, 14), r.fl('white', 36, 0, 48, 14)
    for y in (1, 4, 11, 13):
        for x in range(1, 32):
            if x % 5 == 0 or 14 <= x <= 24 and y in (4, 11):
                continue
            r(x, y, ('crated', 'pallet2', 'shelf0', 'crateg', 'shelf2', 'cardb', 'crate2')[(x * 2 + y) % 7])
    for y in (7, 8):
        for x in (2, 3, 4, 7, 8, 9, 27, 28, 29):
            r(x, y, 'shelf1' if y == 8 else 'shelf0b')
    r(24, 8, 'forklift_')
    # Cold store, meat rail, then a small staff kitchen.
    for y in range(15):
        if y not in (6, 7):
            r(35, y, '#tiles'), r(49, y, '#tiles')
    for x in range(37, 48, 2):
        r(x, 14, 'fridge'), r(x, 0, 'frz') if x != 45 else None
    for x in range(38, 47, 2):
        r(x, 10, 'spike'), r(x, 12, 'spike'), r(x, 3, 'spike')
    r.row(14, 51, 54, 'lockG'), r.row(14, 57, 60, 'lockG')
    r.row(10, 53, 56, 'wctr'), r.row(9, 53, 56, 'wchair:N'), r.row(11, 53, 56, 'wchair')
    r(51, 0, 'stove1'), r(52, 0, 'ksink'), r(53, 0, 'rctr'), r(54, 0, 'rctr'), r(55, 0, 'fridge'), r(60, 0, 'v_hot'), r(60, 1, 'v_snack'), r(53, 3, 'sofaBM'), r(54, 3, 'sofaBM')
    r.fl('checker', 50, 0, 60, 14)
    for x, y, s in ((12, 7, 'LOOT'), (42, 7, 'LOOT'), (58, 4, 'NPC'), (31, 6, 'NPC')):
        r(x, y, s)
    r.hang('N', 20, 's_sec'), r.hang('W', 6, 'exitw'), r.hang('N', 55, 'notice'), r.hang('S', 57, 'calendar')


def security(r):
    """16 x 14: the film's locked room. The cache stands at local (3, 10)."""
    r.front('S', [(7, 2)])
    r.door('N', 13)
    r.draw('''
gg..gg..#MMMM..
........#......
g.......#.ccc..
........#......
g.......#......
........#WWW..f
###..####....ff
...............
TTTTT..........
.c...T...sss..p
.....T.........
.LT..T......tt.
..TTTT.......N.
.........d.....
'''.replace('.LT..T', 'L....T').replace('..TTTT', 'TT.TTT'),
           {'g': 'lockS', 'M': 'seccams', 'c': 'ochair:N', 'f': 'filing', 's': 'sofaBM', 'p': 'pot2', 't': 'wctr', 'd': 'cone'})
    r(1, 5, 'desktop'), r(3, 5, 'phoneR'), r(5, 4, 'clipboard'), r(9, 8, 'desktop'), r(11, 8, 'radioC'), r(12, 2, 'mugr'), r(4, 1, 'folder_r')
    r.hang('W', 6, 'wmap'), r.hang('N', 2, 's_mug'), r.hang('S', 3, 's_sec'), r.hang('E', 5, 'notice'), r.hang('S', 11, 'cctv')
    r.fl('dark', 0, 0, 15, 13), r.fl('hab', 0, 8, 7, 13), r.fl('blue', 8, 0, 14, 5)


def cells(r):
    """16 x 12: archive to the west, three holding cells to the east."""
    r.door('N', 7)
    r.draw('''
ff.ff...#b..#..#
........#...=..#
ff.ff...#t..#..#
........#######.
ff.ff...#b..#..#
........#...=..#
ff.ff.L.#t..#..#
........#######.
WWWW....#b..#..#
.c......#...=..#
.....N..#t..#..#
................
'''.replace('..#\n', '..N\n', 1).replace('..#\n', '...\n').replace('..N\n', '...\n').replace('#######.', '#####...'),
           {'f': 'tallfile', 'b': 'bunk', 't': 'wc', '=': 'celldoor', 'c': 'ochair'})
    r(0, 3, 'desktop'), r(2, 3, 'desklamp'), r(15, 10, 'filing'), r(15, 7, 'filing'), r(15, 4, 'ctr'), r(15, 3, 'ctr'), r(14, 8, 'ochair')
    r(15, 3, 'mugr'), r(10, 5, 'pile11')
    r.hang('N', 5, 'notice'), r.hang('W', 5, 'cctv'), r.hang('E', 5, 's_n1')


def clinic(r):
    """14 x 14."""
    r.front('S', [(6, 2)])
    r.door('N', 6)
    r.draw('''
m.mm.......mmm
..............
bv..#...#..vb.
....#...#.....
.k..#...#..k..
#####...######
..............
..............
TTTTT...a.a.a.
.c..T.........
....T...a.a.a.
c...T.........
.L..T...p....p
............N.
''', {'m': 'lockM', 'b': 'medbed', 'v': 'iv', 'k': 'rtable', 'a': 'chair', 'c': 'lchair', 'p': 'pot3'})
    r(1, 5, 'desktop'), r(3, 5, 'phoneB'), r(4, 3, 'clipboard'), r(1, 9, 'kitB'), r(11, 9, 'forceps')
    r.hang('N', 3, 's_xray'), r.hang('N', 8, 's_anatomy'), r.hang('W', 5, 's_med'), r.hang('S', 3, 's_green'), r.hang('E', 4, 'aid'), r.hang('E', 6, 'defib')


def ward(r):
    """14 x 12: six beds with curtains, an operating table in the corner."""
    r.door('N', 9)
    r.draw('''
b.d.b.d.b.....
v...v...v....m
..............
..............
b.d.b.d.b.d.b.
v...v...v...v.
..............
#####.########
s...#...k....x
..O.....t....x
.t..#...t..L.x
s...#........N
''', {'b': 'medbed', 'd': 'divider', 'v': 'monitor', 'm': 'medcrate_', 's': 'cabg', 'O': 'optable', 't': 'rtable', 'k': 'ksink', 'x': 'shelf2'})
    r(1, 1, 'forceps'), r(8, 2, 'lbeaker'), r(8, 1, 'kitC')
    r.hang('N', 2, 's_med'), r.hang('N', 7, 'wclock'), r.hang('W', 7, 'defib')


def backhall(r):
    """31 x 15: service crossroads between the stockrooms, with a workshop."""
    r.draw('''
bbbbb.ddd..#llll.llll.......
...........#................
...........#................
bb.WWWWW...#..sss....h......
...W.c.W.........
...........#.....
####..######
...............................
...............................
''', {'b': 'workbench', 'd': 'drumB', 'l': 'lockO', 's': 'sofaBM', 'h': 'hoover', 'c': 'wchair'}, 0, 6)
    r.draw('''
..............................
.tt.tt..mmm...pp..pp...xx..xx.
.tt.tt..mmm............xx..xx.
''', {'t': 'pallet1', 'm': 'mailb', 'p': 'dumpster', 'x': 'crated'}, 0, 1)
    r(4, 11, 'tboxR'), r(6, 11, 'tboxB'), r(8, 11, 'LOOT'), r(20, 9, 'NPC'), r(28, 12, 'washm'), r(29, 12, 'washm2'), r(28, 14, 'ksink'), r(29, 14, 'ksink'), r(12, 0, 'LOOT')
    r(23, 9, 'v_hot'), r(24, 9, 'v_snack')
    r.hang('N', 2, 'poster2'), r.hang('W', 6, 'exitw'), r.hang('E', 9, 'exitw'), r.hang('N', 25, 'hydw'), r.hang('S', 18, 'ext')
    for x in range(0, 31):
        r(x, 7, 'warnline')


def department(r):
    """47 x 27: perfume hall, menswear, womenswear, home, and a central feature."""
    r.front('S', [(6, 3), (22, 3), (38, 3)])
    r.door('N', 6, 3), r.door('N', 38, 3)
    r.fl('ornate', 0, 0, 46, 8), r.fl('red', 0, 10, 13, 26), r.fl('fwood', 15, 10, 31, 26), r.fl('purple', 33, 10, 46, 26)
    # Ground hall: ring counters around the escalator pillar line.
    for x in (3, 12, 30, 39):
        for i in range(5):
            r(x + i, 3, 'gctr'), r(x + i, 6, 'gctr')
        r(x, 4, 'gctr'), r(x, 5, 'gctr'), r(x + 4, 4, 'gctr')
        r(x + 2, 3, 'tillg'), r(x, 6, 'perfume'), r(x + 1, 6, 'perfume/4,2'), r(x + 3, 6, 'perfume'), r(x + 4, 3, 'glassesB'), r(x + 1, 3, 'necklace')
    r(22, 5, 'fountain'), r(20, 4, 'box1'), r(24, 4, 'box1'), r(20, 6, 'box1'), r(24, 6, 'box1'), r(21, 7, 'sofaBM'), r(22, 7, 'sofaBM'), r(23, 7, 'sofaBM')
    # Menswear.
    for y in (11, 14, 17, 20):
        for x in (1, 2, 3, 6, 7, 8):
            r(x, y, ('rackD', 'rackC', 'rackB', 'rackA')[(y // 3 + x // 5) % 4])
        r(11, y, 'mannM' if y % 2 else 'mannK')
    r.draw('''
MMM......WWW
.........c.W
...k.......W''', {'M': 'cabinet', 'c': 'wchair', 'k': 'sofaE'}, 0, 24)
    r(10, 26, 'hatA'), r(11, 25, 'tillg')
    # Home and gifts.
    for x, y, k in ((17, 12, 'cup'), (18, 12, 'mugb'), (22, 12, 'teapot'), (23, 12, 'plate_'), (27, 12, 'glassw'), (28, 12, 'bottleC'),
                    (17, 16, 'deskfan'), (18, 16, 'radioA'), (22, 16, 'desklamp'), (23, 16, 'clockt'), (27, 16, 'gift1'), (28, 16, 'gift3')):
        r(x, y, 'wctr ' + k), r(x, y + 1, 'wctr')
    r.row(26, 15, 31, 'cabg', 2)
    r(16, 21, 'gramo'), r(19, 21, 'clockg'), r(22, 21, 'piano_'), r(25, 21, 'recordp'), r(28, 21, 'tv'), r(30, 21, 'easel')
    # Womenswear with fitting rooms on the east wall.
    for x, y in ((35, 11), (35, 15), (35, 19), (39, 13), (39, 17), (39, 21)):
        r(x, y, 'clothes'), r(x + 1, y, 'clothes'), r(x, y, 'dressC/0,4'), r(x + 1, y, ('dressA' if y % 4 else 'dressB') + '/0,4')
    for x, y in ((34, 23), (37, 23), (42, 10), (33, 13)):
        r(x, y, 'mannF')
    for y in (13, 16, 19):
        r(43, y, '#marble'), r(44, y, '#marble'), r(45, y, '#marble'), r(46, y, '#marble'), r(46, y + 1, 'wchair:W'), r(43, y + 1, 'curtain')
    r(43, 22, '#marble'), r(44, 22, '#marble'), r(45, 22, '#marble'), r(46, 22, '#marble')
    for x, y, s in ((10, 24, 'LOOT'), (20, 24, 'LOOT'), (45, 25, 'LOOT'), (25, 14, 'NPC'), (4, 9, 'NPC'), (32, 18, 'NPC'), (45, 1, 'LOOT')):
        r(x, y, s)
    for x in (3, 13, 29, 44):
        r.hang('S', x, 'sale')
    r.hang('W', 15, 'mirror'), r.hang('W', 19, 'paint5'), r.hang('N', 20, 'paint1'), r.hang('N', 26, 'paint3'), r.hang('E', 8, 'promo')


def departmentback(r):
    """47 x 15 with the north-east stairs at local (27, 7)."""
    r.door('W', 6, 2)
    r.fl('concrete', 0, 0, 46, 14)
    for y in (1, 3, 11, 13):
        for x in range(1, 22):
            if x % 6 == 0:
                continue
            r(x, y, ('rack0', 'cardb', 'crated', 'rackA', 'shelf0', 'crated')[(x + y) % 6])
    for x, y in ((3, 6), (8, 8), (13, 6), (18, 8)):
        r(x, y, 'mannM'), r(x + 1, y, 'mannF'), r(x + 2, y, 'cardbo')
    for y in range(15):
        if y not in (5, 6, 7):
            r(33, y, '#tiles')
    r.row(9, 34, 38, '#tiles'), r.row(9, 41, 46, '#tiles')
    r.fl('checker', 34, 10, 46, 14), r.fl('wood', 34, 0, 46, 8)
    r.row(14, 35, 40, 'lockB'), r.row(12, 42, 45, 'wctr'), r.row(11, 42, 45, 'wchair:N'), r(46, 14, 'fridge'), r(45, 14, 'microtable')
    r.draw('''
.WWW....ff.f
.W.c........
.W.......bb.
............
..sss......p''', {'c': 'exec:W', 'f': 'tallfile', 'b': 'crated', 's': 'sofaBM', 'p': 'pot1'}, 35, 1)
    r(37, 5, 'desktop'), r(36, 4, 'phoneY')
    for x in (24, 26, 28, 30):
        r(x, 12, 'clothes'), r(x, 2, 'pallet2')
    for x, y, s in ((21, 6, 'LOOT'), (45, 6, 'LOOT'), (43, 7, 'NPC'), (11, 9, 'NPC')):
        r(x, y, s)
    r.hang('N', 10, 's_sec'), r.hang('E', 4, 'paint2'), r.hang('N', 31, 'hydw'), r.hang('E', 12, 'calendar')


ROOMS = {f.__name__: f for f in (
    furniture, clothes, sweets, luggage, radio, books, hardware, grocery, groceryback, security, cells, clinic, ward,
    backhall, department, departmentback)}
