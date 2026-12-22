"""Upper gallery rooms: small shops, food hall, cinema and staff wing.

Each function furnishes one room from mall_layout.GALLERY. Drawings run north to
south. Shops south of the concourse open to the north, the others to the south;
every shop also has a back door to the service corridor behind it.
"""


def surplus(r):
    r.front('N', [(7, 2)])
    r.door('S', 7)
    r.draw('''
.M.k........k.M.
................
.AAAA......BBBB.
................
.BBBB..CC..AAAA.
.......CC.......
b.............Lh
b..EEE....EEE..h
b.............Nh
b..EEE....EEE..b
................
TTTTT......GGGGG
q...T......G...G
qL..........xx.G
''', {'M': 'mannC', 'k': 'mannM', 'A': 'surplusA', 'B': 'rackC', 'C': 'cratem', 'b': 'shelf0 bagG', 'h': 'shelf0 hatD',
      'E': 'shelf0b kitC', 'q': 'crated', 'x': 'gunrack'})
    r(2, 2, 'tillg'), r(12, 2, 'binoc'), r(14, 2, 'scope'), r(15, 1, 'radioC')
    r.hang('N', 3, 'guns'), r.hang('W', 4, 'flag_med'), r.hang('E', 5, 'poster2')
    r.fl('green', 6, 7, 9, 10)


def electronics(r):
    r.front('N', [(6, 2)])
    r.door('S', 10)
    r.draw('''
.VVVV....VVVV.
..............
s..GGG..GGG..s
s..GGG..GGG..s
s............s
...s.s..s.s..L
...s.s..s.s...
...s.s..s.s...
.............f
u..TTTTTT....f
u..T....T....w
u..T.cc.T....w
.............w
aaL.dd....N...
''', {'V': 'shelf0 tvw', 's': 'shelf2', 'u': 'shelf0 radioA', 'f': 'fridge', 'w': 'washm', 'c': 'lchair', 'a': 'cardb', 'd': 'crated'})
    for i, k in enumerate(('camD', 'cell', 'radioB', 'recorder', 'cell', 'radioC')):
        r((3, 4, 5, 8, 9, 10)[i], 11, k)
        r((3, 4, 5, 8, 9, 10)[i], 10, ('laptop', 'phoneR', 'laptop', 'vidcam', 'headset', 'laptop')[i])
    r(13, 0, 'SHELF=repair_parts')
    r(4, 4, 'tillg'), r(6, 4, 'desktop'), r(8, 3, 'phoneB')
    r.hang('W', 6, 'walltv'), r.hang('E', 9, 'walltv2'), r.hang('N', 3, 'sale')
    r.fl('dark', 2, 5, 11, 12)


def optics(r):
    r.front('N', [(5, 2)])
    r.door('S', 9)
    r.draw('''
.GG.......GG.
.............
s...........s
s..GG...GG..s
s..GG...GG..s
s...........s
s..c.....c..s
......L......
#####...#####
............x
WWWW.....e..x
...W..c.....x
.c.W....#...L
f..W....#....
''', {'s': 'gshelf glassesA', 'c': 'lchair', 'x': 'cabg', 'e': 'exec', 'f': 'tallfile'})
    r(1, 13, 'glassesB'), r(10, 13, 'glassesA'), r(3, 10, 'glassesA'), r(9, 10, 'glassesB'), r(3, 9, 'mirror'), r(9, 9, 'mirror')
    r(1, 3, 'tillg'), r(2, 3, 'clipboard')
    r.hang('E', 3, 's_xray'), r.hang('W', 3, 's_anatomy'), r.hang('W', 8, 'poster1')
    r.fl('teal', 3, 6, 9, 12), r.fl('white', 0, 0, 12, 4)


def music(r):
    r.front('N', [(6, 2)])
    r.door('S', 2)
    r.draw('''
.P...........h
.............h
a..........jj.
a..vv..vv....g
a..vv..vv....g
...vv..vv....g
L............g
...vv..vv.....
...vv..vv..###
...........#dD
TTTTTT.....#..
....qT........
p...cT.....#c.
p..........#mN
''', {'P': 'piano_', 'h': 'shelf0 harp', 'a': 'ampf', 'j': 'juke', 'v': 'shelf0 vinyl', 'g': 'shelf0 eguitar', 'd': 'dj', 'D': 'amp', 'q': 'recordp',
      'p': 'accord', 'c': 'wchair', 'm': 'mic'})
    r(1, 3, 'violin'), r(3, 3, 'tillg'), r(0, 3, 'cornet'), r(5, 2, 'turntable')
    r.hang('W', 8, 'paint5'), r.hang('N', 10, 'neonkar'), r.hang('E', 9, 'poster3')
    r.fl('red', 2, 5, 10, 11), r.fl('black', 12, 0, 13, 4)


def jeweller(r):
    r.front('N', [(6, 2)])
    r.door('S', 11)
    r.draw('''
GG..........GG
..............
...GGGGGGGG...
...G......G...
...G..cc..G...
...G......G...
...GGG..GGG...
..............
c............L
E.fff....fff.E
########..####
s..#.........h
s..#.c.WWW...h
sL.....W..N...
''', {'c': 'lchair:N', 'E': 'pot0', 'f': 'fsofa', 's': 'csafe', 'h': 'lockA'})
    for x, k in ((0, 'necklace'), (13, 'necklace'), (3, 'ringg'), (6, 'crowng'), (10, 'necklace'), (4, 'lockbox'), (9, 'ringg')):
        r(x, 13 if x in (0, 13) else 11 if x in (3, 6, 10) else 7, k)
    r(7, 11, 'tillg'), r(7, 1, 'desklamp')
    r.hang('W', 6, 'mirror'), r.hang('E', 7, 'mirror'), r.hang('N', 2, 'logo_y')
    r.fl('blue', 2, 6, 11, 12), r.fl('red', 0, 4, 13, 5)


def toys(r):
    r.front('N', [(6, 2)])
    r.door('S', 2)
    r.draw('''
k.CC......gg.k
..............
s..xx....yy..s
s.x..x..y..y.s
s............s
...s.ss.ss.s.s
L..s.ss.ss.s..
...s.ss.ss.s..
..............
q..........rrr
q..WWWWWW..rrr
...W....W..rrr
...W..c.W.....
........W...NL
''', {'k': 'tiki', 'C': 'corgi', 'g': 'knight', 's': 'shelf1', 'x': 'cardb gift1', 'y': 'cardb gift2', 'q': 'shelf0 gift3', 'r': '~blue', 'c': 'wchair'})
    r(4, 3, 'tillg'), r(6, 3, 'gift1'), r(7, 3, 'rcctl'), r(12, 3, 'bball'), r(11, 2, 'arcade'), r(13, 4, 'fball')
    r.hang('N', 3, 'fairy'), r.hang('N', 10, 'fairy'), r.hang('W', 7, 'poster3'), r.hang('E', 10, 'promo')
    r.fl('orange', 2, 9, 11, 12)


def sports(r):
    r.front('N', [(6, 2)])
    r.door('S', 11)
    r.draw('''
.M.MM....MM.M.
..............
g..AAA..BBB..s
g............s
g..AAA..BBB..s
.............s
t..t...L......
.........HHHH.
b..b.........h
..............
TTTT...S.S.S..
...T...S.S.S..
c..T...S.S.S.N
........L.....
''', {'M': 'mannT shirtA', 'g': 'shelf0 bball', 'A': 'rackD', 'B': 'rackB', 's': 'shelf0 shoeC', 't': 'treadmill', 'H': 'hurdle', 'b': 'barbell', 'h': 'hoop',
      'S': 'shelf0 shoeG', 'c': 'lchair'})
    r(1, 3, 'tillg'), r(2, 3, 'fball'), r(0, 3, 'weights')
    r.hang('W', 11, 'flag_b'), r.hang('E', 12, 'flag_r'), r.hang('N', 3, 'sale')
    r.fl('parquet', 8, 4, 13, 7), r.fl('black', 0, 4, 5, 7)


def bank(r):
    r.front('N', [(6, 3)])
    r.door('S', 2)
    r.draw('''
p.............p
...............
.ww.........ww.
.ww..v.v.v..ww.
.....v...v.....
.....v...v.....
TTTTTTT.TTTTTTT
.c..c.......c..
.............ff
####.######.###
s..#d...d..#sss
sL.#WW.WW..#..s
s...c...c...N.s
s......#...#..s
''', {'p': 'pot1', 'w': 'comfy', 'v': 'rope', 'c': 'ochair:N', 'f': 'filing', 's': 'csafe', 'd': 'tallfile'})
    for x in (1, 5, 9, 13):
        r(x, 7, 'desktop')
    r(3, 7, 'moneyc'), r(11, 7, 'moneyc'), r(4, 2, 'desktop'), r(8, 2, 'phoneR')
    r.hang('N', 2, 's_plaque'), r.hang('W', 6, 'cctv'), r.hang('E', 6, 'cctv'), r.hang('W', 9, 'paint2'), r.hang('E', 9, 'paint1')
    r.fl('mblack', 0, 8, 14, 13), r.fl('red', 5, 8, 9, 10), r.fl('dark', 0, 0, 14, 3)


def foodhall(r):
    """45 x 20: open to the south wing, stalls along the south and east walls."""
    r.door('N', 3, 3), r.door('N', 38, 3)
    r.draw('''
P...........................................P
.............................................
..bb..bb..bb.........pppp.........bb..bb..bb.
..BB..BB..BB.........pppp.........BB..BB..BB.
..aa..aa..aa..................L...aa..aa..aa.
.............................................
..bb..bb..bb...tct...tct...tct....bb..bb..bb.
..BB..BB..BB...cwc...cwc...cwc....BB..BB..BB.
..aa..aa..aa...tct...tct...tct....aa..aa..aa.
.............................................
...............tct...tct...tct...............
D......N.......cwc...cwc...cwc.........N....D
...............tct...tct...tct...............
.............................................
.............................................
.TTTTTTT..TTTTTTT..TTTTTTT..TTTTTTT..TTTTTTT.
.T.....T..T.....T..T.....T..T.....T..T.....T.
.T.....T..T.....T..T.....T..T.....T..T.....T.
.T.....#..T.....#..T.....#..T.....#..T.......
.TggfsT#..TggfsT#..TvvkkT#..TooucT#..TLiyycT.
''', {'P': 'pot1', 'b': 'booth_l:S', 'B': 'wctr', 'a': 'booth_r:N', 'p': '~grass box3', 't': '~wood', 'c': '~wood wchair', 'w': '~wood wctr', 'D': 'v_cola',
      'g': 'griddle', 'f': 'fryer', 's': 'fridge', 'v': 'stove', 'k': 'grill', 'o': 'oven', 'u': 'stove1', 'i': 'icecr', 'y': 'cooler'})
    menus = (('burger', 'fries', 'tray'), ('pizza', 'pizza', 'glassw'), ('ramen', 'soup', 'mugr'), ('roast', 'bread', 'sauce'), ('donutg', 'cake', 'muffin'))
    for n, goods in enumerate(menus):
        x = 1 + n * 9
        if n == 2:
            r.clear(x + 1, 4), r(x + 1, 4, 'TILL=register_cash'), r.clear(x + 5, 4), r(x + 5, 4, 'TABLE=canned_food')
        else:
            r(x + 1, 4, 'tillg')
        r(x + 2, 4, goods[0]), r(x + 4, 4, goods[1]), r(x + 6, 4, goods[2])
    for x, y, k in ((3, 16, 'burger'), (7, 16, 'mugr'), (11, 12, 'pizza'), (3, 12, 'fries'), (16, 12, 'cup'), (28, 12, 'donutg'), (22, 8, 'ramen'), (35, 16, 'soup'), (39, 12, 'mugr'), (43, 16, 'cake')):
        r(x, y, k)
    for x, k in ((4, 'menuw'), (13, 'menuw'), (22, 'neonkar'), (31, 'menuw'), (40, 'donut')):
        r(x, 1, k + '/0,20')
    r.hang('N', 20, 'ad1'), r.hang('N', 25, 'ad2'), r.hang('W', 16, 'v_pizza'), r.hang('E', 16, 's_wc')
    for n, floor in enumerate(('red', 'mgrid', 'tdark', 'deco', 'pink')):
        r.fl(floor, 1 + n * 9, 0, 7 + n * 9, 4)


def kitchens(r):
    """14 x 20: shared kitchen behind the food hall."""
    r.door('E', 14, 2), r.door('W', 9, 2), r.door('N', 9)
    r.draw('''
ssss.......sss
..............
...RRRRRRR....
...RRRRRRR...L
..............
..............
v.............
v..RRRR.......
v..RRRR...ffff
..............
............k.
.N......RRRRRR
e.............
e.............
..............
####..########
F...........cc
F..#mmm..#..c.
F.L#.....#....
FFF#.#b..#LL..
''', {'s': 'shelf0', 'v': 'stove', 'g': 'griddle', 'e': 'fryer', 'f': 'fridge', 'k': 'grinder', 'F': 'frz', 'm': 'spike', 'c': 'crated', 'b': 'board'})
    for x, y, k in ((4, 17, 'cabbage'), (6, 16, 'steak'), (8, 17, 'tray'), (3, 12, 'pizza'), (5, 11, 'bread'), (9, 8, 'tomato'), (11, 8, 'fishg'), (13, 8, 'pumpkin')):
        r(x, y, k)
    r.hang('N', 2, 'ext'), r.hang('W', 13, 's_nosmoke'), r.hang('E', 10, 'wclock')


def cinema(r):
    """31 x 20: raked seats before the screen, projection room at the back."""
    r.door('E', 9, 2), r.door('E', 3, 2), r.door('N', 26)
    r.fl('red', 0, 0, 30, 19), r.fl('mblack', 0, 0, 4, 19)
    for y in range(0, 20):
        if 4 <= y <= 15:
            r(1, y, 'movscreen')
    for n, x in enumerate(range(7, 24, 2)):
        for y in range(1, 19):
            if y in (6, 7, 12, 13) or (n, y) in ((3, 9), (5, 16), (7, 3), (1, 15)):
                continue
            r(x, y, 'rseat:W')
    r.draw('''
.....
.....
.....
#####
#pp.#
#...#
#.r.#
#..L#
#...#
#..##
''', {'p': 'filmp:W', 'r': 'shelf0 film'}, x=25, y=10)
    r(3, 17, 'speakerbig'), r(3, 2, 'speakerbig'), r(4, 10, 'LOOT'), r(5, 3, 'NPC'), r(27, 5, 'trolley'), r(24, 1, 'LOOT')
    for x in (8, 14, 20):
        r.hang('N', x, 'wspeaker'), r.hang('S', x, 'wspeaker')
    r.hang('N', 23, 'exitw'), r.hang('E', 6, 'exitw')


def foyer(r):
    r.door('N', 5, 3), r.door('E', 9, 2)
    r.draw('''
..........vvv
.............
R.r.......r.R
.............
.............
...TTTTTT....
...T....T....
...T.kk.T....
...Tpp..T..L.
...TTT.TT....
.............
.........rrr.
.............
ss..........N
.............
......WWW....
..aa..W.c....
..aa..W.c...P
......WWW....
P.........L..
''', {'v': 'v_cola', 'R': 'pot1', 'r': 'rope', 'k': 'cooler', 'p': 'popc', 's': 'sofaM', 'a': 'arcade', 'c': 'rchair', 'P': 'pot6'})
    r(4, 14, 'tillg'), r(6, 14, 'bucketc'), r(8, 13, 'candy'), r(5, 10, 'mugr'), r(6, 3, 'tillg'), r(6, 2, 'paperbin')
    r.hang('N', 2, 'ad5'), r.hang('N', 9, 'ad3'), r.hang('W', 11, 'ad6'), r.hang('E', 4, 'poster3'), r.hang('E', 16, 'poster1')
    r.fl('purple', 1, 8, 11, 17)


def admin(r):
    """14 x 20: open office, meeting room, manager."""
    r.door('N', 6), r.door('W', 9, 2)
    r.draw('''
ff...N....ffff
..............
WW.WW...WW.WW.
Wc.Wc...cW.cW.
..............
WW.WW...WW.WW.
Wc.Wc...cW.cW.
..............
..............
###..#########
.....#..cccc.p
x..L.#.WWWWWW.
.....#.WWWWWW.
x....#..cccc..
..............
###..#####..##
bb.....#......
b..WWW.#.WWW..
b..We..#.Wc.L.
p.....s#.....q
''', {'f': 'tallfile', 'c': 'ochair:N', 'x': 'cabg', 'p': 'pot3', 'b': 'bookcase', 'e': 'exec:N', 's': 'csafe', 'q': 'fax'})
    for x, y, k in ((0, 17, 'desktop'), (3, 17, 'phoneR'), (8, 17, 'desktop'), (11, 17, 'folder_b'), (0, 14, 'laptop'), (4, 14, 'desktop'), (9, 14, 'desktop'), (12, 14, 'folder_r'),
                    (8, 8, 'laptop'), (11, 7, 'mugr'), (4, 2, 'desktop'), (3, 1, 'phoneG'), (10, 2, 'desklamp')):
        r(x, y, k)
    r.hang('N', 3, 's_map'), r.hang('N', 8, 'calendar'), r.hang('E', 7, 'walltv'), r.hang('W', 2, 'paint3'), r.hang('N', 11, 'notice')
    r.fl('blue', 6, 6, 13, 9), r.fl('red', 0, 0, 6, 3), r.fl('fwood', 7, 0, 13, 3)


def pharmacy(r):
    r.front('S', [(7, 2)])
    r.door('N', 13)
    r.draw('''
ccccc..#......
....c..#..tt..
.L..c..#..tt.b
.......#.....b
TTTTTTTT..TTTT
..............
s..ss..ss..s..
s..ss..ss..s..
s..ss..ss..s.N
s..ss..ss..s..
s..ss..ss..s..
.............L
k............k
k............k
.w..........w.
''', {'c': 'chem', 't': 'rtable', 'b': 'fridge', 's': 'shelf2', 'k': 'shelf0 toothb', 'w': 'wheelchair'})
    r(2, 10, 'tillg'), r(5, 10, 'kitA'), r(10, 10, 'lbeaker'), r(10, 13, 'beaker'), r(11, 12, 'smicro')
    r.hang('S', 3, 's_pharm'), r.hang('W', 12, 's_green'), r.hang('E', 5, 'poster1'), r.hang('N', 9, 's_periodic')
    r(15, 8, 'pot0'), r(15, 2, 'bagscale')


def barber(r):
    r.front('S', [(6, 2)])
    r.door('N', 11)
    r.draw('''
ss..#.........
s...#.k..k..k.
sL..#.x..x..x.
....#.........
....#########.
..............
w..w..w..w..w.
b..b..b..b..b.
..............
..............
b..b..b..b..b.
w..w..w..w..w.
.............N
TTT.........L.
c.T......aaa.p
''', {'s': 'shelf0', 'k': 'ksink', 'x': 'exec', 'w': 'nightstand', 'b': 'barber', 'c': 'lchair', 'a': 'sofaM', 'p': 'pot2'})
    for x in (0, 3, 6, 9, 12):
        r(x, 8, 'mirror/0,18'), r(x, 3, 'mirror/0,10')
    r(1, 1, 'tillg'), r(2, 0, 'toothb')
    r.hang('S', 4, 's_barber'), r.hang('S', 9, 's_barber'), r.hang('W', 5, 's_barber'), r.hang('E', 6, 'mirror')
    r.fl('checker', 0, 4, 13, 9)


def shoes(r):
    r.front('S', [(5, 2)])
    r.door('N', 9)
    r.draw('''
bbbbbb#......
bb....#..bbbb
.L....#......
......#..bbbb
####.##......
.............
a.a.a...d.d.d
a.a.a...d.d.d
.............
...ccccccc...
.............
e.e.e...f.f.f
e.e.e...f.f.f
........N....
WWW........G.
''', {'b': 'shelf0 cardb', 'a': 'shelf0 shoeA', 'd': 'shelf0 shoeF', 'e': 'shelf0 shoeD', 'f': 'shelf0 shoeE', 'c': 'sofaM'})
    r(1, 0, 'tillg'), r(11, 0, 'shoeB'), r(12, 4, 'LOOT')
    r.hang('W', 7, 'mirror'), r.hang('E', 7, 'mirror'), r.hang('S', 9, 'sale')
    r.fl('purple', 2, 4, 10, 6)


def photo(r):
    r.front('S', [(6, 2)])
    r.door('N', 2)
    r.draw('''
....#LddWW....
....#....W..k.
....#.........
....#........s
.######.######
..............
.l........l...
....rrrr......
...rrffrr..a..
....rrrr......
..............
g..........gg.
g..WWWWWW...g.
...Wc..cW...gN
.........L....
''', {'d': 'desktop_', 'k': 'ksink', 's': 'shelf0 film', 'l': 'lampstand', 'r': '~wcarpet', 'f': '~wcarpet fsofa', 'a': 'camstand', 'g': 'shelf0 camC', 'c': 'wchair:N'})
    r(4, 2, 'tillg'), r(6, 2, 'camB'), r(7, 2, 'photo'), r(8, 13, 'photo')
    r.hang('N', 9, 'paint1'), r.hang('W', 8, 'paint3'), r.hang('W', 5, 'paint8'), r.hang('E', 6, 'paint2')
    r.fl('red', 0, 0, 13, 0), r.fl('dark', 5, 11, 13, 14)


def cafe(r):
    """19 x 15 on the centre spur."""
    r.front('S', [(3, 2), (14, 2)])
    r.door('N', 9)
    r.draw('''
ff.rrvv........fff.
...................
ff.......N........L
WWWWWWWWWWWWWWWW...
...................
.c...c...c...c...c.
.w...w...w...w...w.
.c...c...c...c...c.
...................
s.s............s.s.
swsp..xxx.xxx.pswsP
s.s...wwwwwww..s.s.
......xxx.xxx......
...................
P........L........P
''', {'f': 'fridge', 'r': 'stove', 'v': 'coffee', 'c': 'wchair', 'w': 'wctr', 's': 'comfy', 'p': 'pot2', 'x': 'wchair:N', 'P': 'pot7'})
    r.clear(1, 11), r(1, 11, 'TILL=register_cash'), r.clear(12, 11), r(12, 11, 'TABLE=canned_food')
    for x, k in ((3, 'cup'), (5, 'coffeeb'), (7, 'cake'), (9, 'muffin'), (11, 'cookie'), (13, 'pie'), (15, 'cup')):
        r(x, 11, k)
    for x, y, k in ((1, 8, 'cup'), (9, 8, 'muffin'), (13, 8, 'mugr'), (1, 4, 'mugb'), (16, 4, 'cup'), (8, 3, 'cake2'), (11, 3, 'cup')):
        r(x, y, k)
    r.hang('N', 9, 'menuw'), r.hang('W', 5, 'paint5'), r.hang('E', 5, 'paint3'), r.hang('S', 8, 'cafes_')
    r.fl('fwood', 0, 0, 18, 10), r.fl('orange', 5, 1, 13, 5), r.fl('checker', 0, 11, 18, 14)


def tailor(r):
    r.front('S', [(6, 2)])
    r.door('N', 11)
    r.draw('''
ww.ww.#.rrr...
......#.......
hhhhh.#.rrr...
......#......L
hhhhh.........
......#.......
##.####.######
..............
m..SSS....t..m
...SSS....t...
...........N..
.WWWWWWW...vv.
.W.....W...vv.
.W..c..W......
L...........p.
''', {'w': 'washm', 'h': 'clothes', 'r': 'rackE', 'm': 'mannK', 'S': 'wctr', 't': 'coats', 'c': 'wchair', 'v': 'clothes coatA', 'p': 'pot4'})
    r(3, 6, 'suitA'), r(5, 5, 'coatC'), r(4, 5, 'dressA'), r(2, 3, 'tillg'), r(5, 3, 'hatA')
    r.hang('W', 4, 'mirror'), r.hang('E', 5, 'mirror'), r.hang('S', 9, 'open_')
    r.fl('green', 2, 4, 9, 7), r.fl('white', 0, 9, 13, 14)


def pets(r):
    r.front('S', [(6, 2)])
    r.door('N', 2)
    r.draw('''
...#ss.sss.sss
...#..........
L..#..........
...#s..xx..xxx
...##..#######
..............
t.tt.tt..q.qq.
t........q..q.
t.tt.tt..qqqq.
..............
b..bb..bb....b
b..bb..bb....b
..........N...
WWWW........L.
c..W......kk..
''', {'s': 'crated', 'x': 'cage', 't': 'terrarium', 'q': 'specimen', 'b': 'shelf0 dogbowl', 'c': 'wchair', 'k': 'corgi'})
    r(1, 1, 'tillg'), r(3, 1, 'dogbowl')
    r.hang('W', 5, 'deer'), r.hang('S', 10, 'sale'), r.hang('E', 9, 'paint8')
    r.fl('grass', 9, 6, 12, 8)


def games(r):
    r.front('S', [(6, 2)])
    r.door('N', 11)
    r.draw('''
WWWWWW.aaa....
.k...W......a.
.kL..W......a.
.....W........
..............
..............
.....YZ.YZ....
.....23.23....
.........c.c..
.YZ.......P...
.23......c.c..
...........N..
...........c..
D.........cPc.
DL........p...
''', {'k': 'keg', 'a': 'arcade', 'Y': 'billiard:E', 'Z': 'billiard:N', '2': 'billiard', '3': 'billiard:W', 'c': 'wchair', 'P': 'poker', 'D': 'juke', 'p': 'pot5'})
    for x, k in ((0, 'bottleA'), (2, 'glassw'), (3, 'bottleC'), (4, 'tillg')):
        r(x, 14, k)
    r.hang('W', 9, 'barw'), r.hang('S', 10, 'neonclub'), r.hang('W', 4, 'deer'), r.hang('E', 7, 'paint2')
    r.fl('green', 0, 4, 8, 10), r.fl('red', 8, 0, 13, 7)


def travel(r):
    r.front('S', [(6, 3)])
    r.door('N', 3)
    r.draw('''
ff...#.WWW...xx
.....#.Wc....xx
.....#........L
.....#......xxx
##.#####.######
...............
.c...c...c...c.
WWW.WWW.WWW.WWW
.d...d...d...d.
...............
...............
S.ss.......ss.S
S..z.......z..S
s..............
P.L..........NP
''', {'f': 'tallfile', 'c': 'ochair', 'x': 'crated', 'd': 'chair:N', 's': 'sofaM', 'S': 'sofaW', 'z': 'coffeet', 'P': 'pot4'})
    for x in (1, 5, 9, 13):
        r(x, 7, 'desktop')
    r(2, 7, 'phoneR'), r(8, 7, 'phoneB'), r(8, 14, 'folder_y')
    r.hang('S', 3, 'neontravel'), r.hang('W', 9, 's_map'), r.hang('E', 9, 's_map'), r.hang('N', 9, 'ad3'), r.hang('S', 11, 'ad2')
    r.fl('teal', 0, 0, 14, 4), r.fl('blue', 0, 5, 14, 9)


def washrooms(r):
    """12 x 24: women north, men south, cleaner's cupboard between."""
    r.door('S', 2), r.door('E', 14, 2)
    r.draw('''
t#t#t#t#t#..
.#.#.#.#.#.L
............
............
k..k..k..k..
............
t#t#t#t#t#..
.#.#.#.#.#..
............
............
######..####
bb..........
b...........
########.###
u.........t#
u...........
u.........##
..........t#
k...........
k.........##
k.........t#
............
..........##
N..........p
''', {'t': 'wc', 'k': 'sinkw', 'b': 'bucketm', 'u': 'urinal:E', 'p': 'pot6'})
    for x in (0, 3, 6, 9):
        r(x, 19, 'mirror/0,20')
    r.hang('S', 5, 's_wc'), r.hang('W', 5, 'mirror'), r.hang('W', 4, 'mirror'), r.hang('N', 10, 's_wcf'), r.hang('W', 9, 's_wcm')


def staffroom(r):
    """24 x 24 beside the north-west stairs, which stand at local (6, 16)."""
    r.door('S', 11), r.door('W', 14, 2), r.door('E', 5, 2)
    r.draw('''
llllll...........#bb.bb.
.................#......
....................bb..
.................#......
lll..............#bb.bb.
.................#......
.................#..L...
.................#n..n..
.................#######
........................
.....N..................
######...###..##########
rrff....#...............
......L.#.sSSs....v.v.v.
.wwww...#...............
.wwww...#.zz............
.c..c...#.s.............
........#.....pppppp....
..w.w...#.....p....p....
.cw.wc..#.....pppppp....
........................
........................
.cccc...................
P......................P
''', {'l': 'lockG', 'b': 'bunk', 'n': 'nightstand', 'r': 'stove1', 'f': 'fridge', 's': 'sofaW', 'S': 'sofaM', 'v': 'v_snack', 'w': 'wctr', 'z': 'coffeet',
      'c': 'wchair:N', 'p': 'ptable', 'P': 'pot3'})
    r(1, 2, 'TABLE=canned_food'), r(2, 2, 'wctr mugr'), r(3, 2, 'wctr'), r(4, 2, 'wctr bread')
    r(2, 9, 'mugr'), r(3, 8, 'pizza'), r(12, 7, 'aircon'), r(14, 6, 'fball'), r(18, 4, 'mugr')
    r.hang('N', 10, 'notice'), r.hang('W', 11, 'calendar'), r.hang('E', 9, 'poster3'), r.hang('N', 19, 'paint8'), r.hang('S', 5, 'walltv')
    r.fl('green', 9, 7, 16, 11)


def dental(r):
    """22 x 24: reception, four surgeries, laboratory."""
    r.door('S', 9), r.door('W', 5, 2), r.door('E', 12, 2)
    r.draw('''
#........#############
#cs.....m#k....#k....k
#........#..d..#..d..x
#o.o.o...#.t..x#.t..xx
#........#.....#......
..................L...
###..#################
k....#k....#..........
..d..#..d..#..mm..mm..
.t..x#.t..x#..........
.....#.....#...oo.....
......................
......................
####..##########..####
.............#........
.WWWWWW......#.b..b..b
.W....W......#......N.
.W.cc.W......#........
.W....W.........b..b..
.............#.......L
......................
aaa.p.aaa....#hhh.hhh.
......................
P...........P#........
''', {'c': 'chem', 's': 'shelf0', 'm': 'lockM', 'k': 'ksink', 'd': 'dentchair', 't': 'rtable', 'x': 'cabg', 'o': 'gtable', 'b': 'medbed', 'a': 'chair', 'p': 'coffeet', 'h': 'lockM', 'P': 'pot8'})
    for x, y, k in ((11, 20, 'dentures'), (17, 20, 'forceps'), (1, 14, 'toothb'), (7, 14, 'dentures'), (1, 20, 'smicro'), (3, 20, 'beaker'), (3, 8, 'desktop'), (5, 8, 'phoneR')):
        r(x, y, k)
    r.hang('N', 12, 's_xray'), r.hang('N', 18, 's_anatomy'), r.hang('W', 9, 's_med'), r.hang('S', 5, 's_green'), r.hang('E', 5, 'aid')
    r.fl('teal', 0, 0, 12, 4)


def bowling(r):
    """42 x 24: six lanes running north, seating pits, shoe desk and bar."""
    r.door('S', 14, 3), r.door('S', 30, 2), r.door('W', 12, 2), r.door('E', 12, 2)
    r.fl('parquet', 0, 9, 41, 23)
    for lane in range(6):
        x = 2 + lane * 7
        r.fl('lane', x, 10, x + 2, 23)
        r.col(x + 3, 11, 21, 'gutter')
        r(x, 22, 'pin'), r(x + 1, 22, 'pin/0,8'), r(x + 2, 22, 'pin'), r(x + 1, 21, 'pin/0,2')
        if lane in (0, 3, 4):
            r(x + 1, 11, 'bball/4,0')
        r(x + 4, 9, 'ballrack')
        r(x - 1, 8, 'sofaM'), r(x, 8, 'sofaM'), r(x + 2, 8, 'sofaM'), r(x + 3, 8, 'sofaM')
        r.row(23, x, x + 2, 'machine')
    r.draw('''
.........................................
...TTTTTTTTTT.........c.c...c.c...WWWWWW.
...T........T..........w.....w....W....W.
.s.T.cc..cc.T..L......c.c...c.c...W.kk.W.
.s.T........T.....................W....W.
.s.....sss....................N...WWW.WW.
''', {'s': 'shelf0 shoeA', 'c': 'wchair', 'w': 'wctr', 'k': 'keg'}, y=1)
    r(5, 5, 'tillg'), r(7, 5, 'shoeC'), r(9, 5, 'shoeB'), r(35, 5, 'bottleA'), r(37, 5, 'mugr'), r(38, 1, 'bottleB'), r.clear(36, 5), r(36, 5, 'TABLE=canned_food'), r(23, 4, 'pizza'), r(29, 4, 'mugr')
    r(20, 0, 'v_cola'), r(21, 0, 'v_snack'), r(23, 0, 'arcade'), r(24, 0, 'arcade'), r(25, 0, 'juke'), r(41, 0, 'LOOT'), r(0, 13, 'LOOT')
    r.hang('W', 6, 'neonclub'), r.hang('E', 6, 'barw'), r.hang('N', 8, 'ad6'), r.hang('N', 22, 'ad4'), r.hang('N', 36, 'ad1')
    r.fl('purple', 0, 6, 41, 8), r.fl('blue', 21, 1, 31, 5), r.fl('tdark', 0, 0, 13, 5)


def servers(r):
    r.door('S', 2), r.door('W', 12, 2), r.door('E', 16, 2)
    r.draw('''
aaaaa..aaaaa
............
s..s..s..s.L
s..s..s..s..
s..s..s..s..
s..s..s..s..
............
............
b..b..b..b..
b..b..b..b..
...b..b..b..
...b........
............
#####..#####
rrr.........
TTT.....TTT.
.c.......c..
..........N.
####..######
m...........
m..TTTT..xx.
m...cc...xx.
...........L
.........g..
''', {'a': 'a10', 's': 'server', 'b': 'backbone', 'r': 'mapdisp', 'c': 'ochair:N', 'm': 'mainframe', 'x': 'crated', 'g': 'aircon'})
    r(5, 0, 'SHELF=repair_parts')
    r(0, 8, 'radio'), r(2, 8, 'headset'), r(8, 8, 'desktop'), r(10, 8, 'micdesk'), r(3, 3, 'desktop'), r(5, 3, 'laptop')
    r.hang('N', 2, 's_shock'), r.hang('W', 7, 'info'), r.hang('E', 6, 'ext')


def quarters(r):
    """12 x 24 beside the north-east stairs, which stand at local (4, 16)."""
    r.door('S', 8), r.door('W', 16, 2), r.door('E', 12, 2)
    r.draw('''
b.n.b.n.b.ll
...........l
...........l
b.n.b.n.b.ll
............
............
..........C.
............
..........CN
............
............
.........###
####........
r..#........
f..#..#.wwww
w..#..#.w..w
wL....#c....
####.###....
..........sS
bb..........
b....zz...L.
b..ssss.....
............
p..........p
''', {'b': 'bunk', 'n': 'nightstand', 'l': 'lockB', 'C': 'cardb', 'r': 'stove2', 'f': 'fridge', 'w': 'wctr', 'c': 'wchair', 's': 'sofaBM', 'S': 'lampstand', 'z': 'coffeet', 'p': 'pot5'})
    r(8, 9, 'cup'), r(10, 9, 'radiog'), r(0, 8, 'sauce'), r(5, 3, 'mugr')
    r.hang('N', 3, 'paint8'), r.hang('W', 4, 'walltv'), r.hang('E', 5, 'calendar')
    r.fl('red', 2, 1, 7, 4)


def secops(r):
    """11 x 24: monitor wall, armoury cage, rest corner."""
    r.door('S', 2), r.door('W', 12, 2)
    r.draw('''
ggggggggggg
...........
g...ccc...g
g...ccc...g
......L....
...........
#####=#####
...........
MMMMMMMMMMM
...........
.TT.TT.TT..
..c..c..c..
...........
.........L.
####..#####
lll.....lll
...........
...wwww....
...cccc...N
...........
bb......vk.
...........
b..........
.........p.
''', {'g': 'gunrack', 'c': 'cratem', '=': 'chaindoor', 'M': 'seccams', 'l': 'lockS', 'w': 'wctr', 'b': 'fieldbed', 'v': 'v_hot', 'k': 'fridge', 'p': 'pot2'})
    r(1, 13, 'desktop'), r(4, 13, 'phoneR'), r(7, 13, 'radioC'), r(3, 6, 'mugr'), r(6, 6, 'donutg')
    r.hang('W', 8, 's_sec'), r.hang('E', 14, 'wmap'), r.hang('N', 5, 's_armory')


ROOMS = {f.__name__: f for f in (
    surplus, electronics, optics, music, jeweller, toys, sports, bank, foodhall, kitchens, cinema, foyer, admin,
    pharmacy, barber, shoes, photo, cafe, tailor, pets, games, travel, washrooms, staffroom, dental, bowling,
    servers, quarters, secops)}
