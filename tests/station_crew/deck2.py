"""Deck 2 - Main deck: security, civic rooms, bar and kitchen, medical, science, arrivals."""
from station_kit import LINKS, START, TUBE_E, TUBE_W, Level, Tmpl, deck_skeleton, dress_halls, outrigger, tube

# ---------------------------------------------------------------- north strip (doors on the bottom row)
ARMORY = Tmpl("Armory", """
#######
#ggggg#
#!!!!!#
#d.z.d#
#d....+
#d.z.d#
#lcjol#
###S###
""", floor="dark", door="sdoor", sign="s_armory",
    L={"g": "gunrack", "d": "decklocker", "z": "rtable,box", "o": "safe"})

SEC_OFFICE = Tmpl("Security Office", """
###########
#lllll.RQf#
#,,,,,,,,,#
#.v.v..Ca.#
#.tat..^^.#
#.tCt.....#
#.^.^.p.a.#
#w...,.>Ci#
#=+=S#====#
""", floor="dark", sign="s_sec", rugs=[("blue", 1, 3, 4, 6)], L={"R": "secrecords", "Q": "seccams"})

BRIG = Tmpl("Brig", """
###########
#bo#bo#bo.#
#.n#.n#.ny#
#X##Y##Z###
#,u,,v,,qm#
#....p..Ca#
#e.....^..#
#lf..,..wi#
##=+==S####
""", floor="dark", sign="s_sec",
    L={"b": "padded", "o": "toilet:4", "y": "sink:8", "e": "bench:4", "n": "nightstand",
       "X": "door=cell1", "Y": "door=cell2", "Z": "door=cell3",
       "u": "grid:2,grid:4,timer1", "v": "grid:2,grid:4,timer2", "q": "grid:2,grid:4,timer3",
       "m": "grid:2,grid:4,camera"})

DETECTIVE = Tmpl("Detective's Office", """
#######
#fkkkd#
#..v.o#
#.aCa.#
#.^.^.#
#i...w#
##+=S##
""", floor="wood", sign="s_mug", chair="wchair", table="wtable", top="desklamp",
    rugs=[("red", 1, 2, 5, 4)], L={"d": "drawers", "o": "safe"})

COURT = Tmpl("Courtroom", """
#########
#k..v..k#
#..aCa..#
#.......#
#.Ca.aC.#
#.^^.^^.#
#---.---#
#ee...ee#
#ee...ee#
###G#S###
""", floor="wood", sign="s_court", table="wtable", top="paperbin", chair="wchair",
    rugs=[("blue", 1, 3, 7, 3), ("blue", 4, 4, 4, 8)], L={"-": "rail:1", "e": "bench:1"})

LIBRARY = Tmpl("Library", """
#########
#kkkkkkk#
#.......#
#k.>t<.k#
#k.>a<.k#
#.......#
#kk.p.Ca#
#xy....^#
##+===S##
""", floor="wood", sign="paint2", table="wtable", chair="wchair", top="book",
    rugs=[("green", 2, 3, 6, 4)], L={"x": "sofa_l", "y": "sofa_r"})

CHAPEL = Tmpl("Chapel", """
  ##==##
###.zz.###
#p......p#
#.ee..ee.#
#.ee..ee.#
#.ee..ee.#
#.ee..ee.#
#x......k#
#i..,,..k#
####GG#S##
""", floor="fwood", sign="paint5", rugs=[("red", 4, 2, 5, 7), ("red", 3, 1, 6, 1)],
    L={"z": "altar", "e": "bench:1", "x": "piano"})

HOP = Tmpl("Head of Personnel", """
#########
#fff.lsl#
#.......#
#.aCa...#
#..^..o.#
#.......#
#w.v.v.i#
#pCtC...#
##===#+S#
""", floor="steel", sign="logo_b", rugs=[("blue", 1, 2, 4, 5)], L={"o": "safe"})

TOOLS = Tmpl("Tool Storage", """
########
#rxrxrx#
#,,,,,,#
#s.ta.s#
#s.at.s#
#,,,,,,#
#y....c#
##=G=S##
""", floor="concrete", sign="s_tools", top="toolbox",
    L={"r": "rack,toolbox", "x": "rack,etoolbox", "y": "v_gen", "c": "scrate"})

ROBOTICS = Tmpl("Robotics", """
##############
#FF.rxr.oo.ll#
#,,,,,,,,,,,,#
#u..tat...O.d#
#...^.^...O.d#
#s..........p#
#s.Ca.!!!!!..#
#i..^.!h!!!.w#
##=+==S#QQ####
""", floor="hab", sign="poster2",
    L={"F": "fabricator", "r": "rack,toolbox", "x": "parts", "o": "table,charger", "u": "printer3d", "O": "optable",
       "d": "decklocker", "h": "hatch,arm"})

# ---------------------------------------------------------------- north side of the middle blocks (doors on the top row)
HOS = Tmpl("Head of Security", """
###+=S##
#p....f#
=.aCa.f#
=..^..o#
#......#
#xy.t.l#
#...t.l#
#k.ai.l#
########
""", floor="dark", sign="s_medal", rugs=[("red", 1, 2, 5, 4)], L={"x": "sofa_l", "y": "sofa_r", "o": "safe", "v": "tv"})

SEC_EQUIP = Tmpl("Security Equipment", """
##K=S###
#l....l#
#l.zz.l#
#l.zz.l#
#,,,,,,#
#d.ee.g#
#d....g#
#dbrxsg#
########
""", floor="dark", sign="s_sec", door="sdoor",
    L={"b": "rack,stunbaton,stunbaton", "z": "rtable,box", "d": "decklocker", "g": "gunrack", "e": "bench:1", "r": "rack,toolbox", "x": "rack,firstaid"})

RESTROOMS = Tmpl("Public Restrooms", """
##+S#S+##
#y.y#y.y#
#p..#..p#
#.i.#.i.#
#...#...#
#D#D#D#D#
#.#.#.#.#
#o#o#o#o#
#########
""", floor="marble", sign="s_wc", L={"y": "sink", "o": "toilet", "D": "door=pdoor"})

# ---------------------------------------------------------------- centre: bar, kitchen, hydroponics
BAR = Tmpl("Bar", """
#===#===#===SGG##===#===#
#[t].[t].[t]p...p[t].[t]#
#[t].[t].[t].....[t].[t]#
+.........gfgfg.........+
#.>t<..>t<gfYfg>t<..>t<.#
#.>t<..>t<gfgfg>t<..>t<.#
#P....v.v.v.v.v.v.v....P#
#.X...bdbbdbbdbbdbb.R_.z#
#.^...b::::::::::::....z#
#yM...bDO:hhqhhqUo:.xx.z#
#########+###############
""", floor="wood", f2="mblack", sign="s_bar", chair="rchair", table="wtable", door="gdoor",
    rugs=[("red", 12, 1, 16, 2)],
    L={"[": "booth_l", "]": "booth_r", "g": "~grass,fern", "f": "~grass,flowers", "Y": "~grass,tree",
       "b": "wtable", "d": "wtable,beermug", "D": "~mblack,booze", "O": "~mblack,soda", "q": "~mblack,keg",
       "h": "~mblack,wshelf,whiskey", "U": "~mblack,coffee", "o": "~mblack,juice", "X": "piano", "y": "jukebox",
       "M": "amp", "R": "roulette", "z": "slots", "x": "arcade"})

KITCHEN = Tmpl("Kitchen", """
#########+###
#FFc.OGVY.sK#
#...........+
#h.tatat.x.r#
#h.........r#
#dbdbd.dbd.i#
#=====#===+S#
""", floor="marble", sign="s_open", table="mtable", top="board",
    L={"F": "fridge", "c": "cooler", "O": "oven", "G": "griddle", "V": "stove", "Y": "fryer", "s": "ksink",
       "K": "dishwasher", "h": "spike", "x": "grinder", "d": "mtable,plate", "b": "mtable,bowl", "r": "rack,box"})

HYDRO = Tmpl("Hydroponics", """
#############
#TTTT.TTTT.s#
#...........#
#TTTT.TTTT.W#
#TTTT.TTTT.u#
#....at.gf.k#
#==+==#====S#
""", floor="tdark", sign="s_green", top="bucket",
    L={"T": "tray,growlight", "W": "watertank", "u": "wcooler", "g": "~grass,fern", "f": "~grass,flowers",
       "c": "crate", "k": "shelf,bucket"})

# ---------------------------------------------------------------- south side of the west middle block (doors on the bottom row)
MED_BREAK = Tmpl("Medical Break Room", """
########
#mm.sFu#
#......#
=.>tt<.#
=.>tt<.#
#......#
#xy.p.i#
#.....w#
##=+=S##
""", floor="white", sign="s_green", rugs=[("teal", 1, 2, 6, 5)],
    L={"F": "fridge", "u": "microwave", "s": "ksink", "x": "sofa_l", "y": "sofa_r"})

MED_STORE = Tmpl("Medical Storage", """
########
#xxssxx#
#,,,,,,#
#h.rr.h#
#h.rr.h#
#,,,,,,#
#lo..ic#
#l....c#
###+=S##
""", floor="white", sign="s_med",
    L={"x": "medcrate", "s": "shelf,firstaid", "h": "chem", "r": "rack,firstaid", "o": "iv", "c": "freezer"})

JANITOR = Tmpl("Custodial and Laundry", """
#########
#ww#WWWd#
#b.#....#
#i.#ltt.#
#..+....#
#s.#l.xx#
#s.#....#
#c.#p..m#
##+###+S#
""", floor="tdark", sign="poster2", top="box",
    L={"w": "watertank", "b": "rack,bucket", "s": "shelf,fireext", "W": "washer", "d": "linen", "l": "laundry", "x": "clothes"})

# ---------------------------------------------------------------- south strip (doors on the top row)
PARAMEDIC = Tmpl("Paramedic Bay", """
###=G=S#######
#ll..w..,.xxs#
#..!!!!.,...s#
X..RR.RR,..o.#
#..!!!!.,....#
X..RR.RR,.tat#
#i.!!!!.,.^.^#
#=====########
""", floor="white", sign="s_med",
    L={"X": "airlock=Medical dock", "R": "roller", "x": "medcrate", "s": "shelf,firstaid", "o": "wheelchair"})

TREATMENT = Tmpl("Treatment", """
##=+=S#####
#is.aC.fxx#
#p...^....#
#,,,,,,,,,#
#zB|zB|zBw#
#n^|n^|n^o#
#==#==#===#
""", floor="white", sign="s_med",
    L={"s": "shelf,firstaid", "x": "medcrate", "z": "monitor", "B": "medbed", "|": "divider", "o": "iv"})

MED_LOBBY = Tmpl("Medbay Lobby", """
#=GG=S==#
#e.....m#
+e.....w#
#p.....p#
#tCtat.:#
#::^:^::+
#ff::::k#
#l::aC:k#
#########
""", floor="white", f2="tdark", sign="s_med", door="gdoor", L={"e": "bench:4"})

SURGERY = Tmpl("Surgery", """
####=S###
#sx.w.dy#
#.......#
#..zOu..#
#.......#
#,,,,,,,#
#B|.r.|B#
#n|.r.|n#
#==###==#
""", floor="white", sign="s_anatomy",
    L={"s": "shelf,surgkit", "x": "xray", "d": "dialysis", "y": "sink:8", "z": "iv", "O": "optable", "u": "ventilator",
       "B": "medbed", "|": "divider", "r": "rtable,surgkit"})

PHARMACY = Tmpl("Pharmacy", """
#==S+###
#tCt.ai#
#..^...#
#,,,,,,#
#hDu.zk#
#h....k#
#hffp.k#
########
""", floor="white", sign="s_green", top="lbeaker",
    L={"h": "chem", "D": "chemdisp", "u": "chemmaster", "z": "centrifuge", "k": "shelf,beaker"})

CMO = Tmpl("Chief Medical Officer", """
##+=S###
#....pf#
#.aCa.f#
#..^..o#
#.....k#
#xy.t.k#
#==##==#
""", floor="white", sign="s_plaque", rugs=[("teal", 1, 1, 5, 4)],
    L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

WARD = Tmpl("Patient Ward", """
###==+S####
#.........#
#B|B|.|B|B#
#n|n|.|n|n#
#,,,,,,,,,#
#.aC.p.>t<#
#=#==#==#=#
""", floor="white", sign="s_med", L={"B": "medbed", "|": "divider"})

MORGUE = Tmpl("Morgue", """
##+S###
#M...M#
#M.u.M#
#M.u.M#
#,,,,,#
#fy.il#
#######
""", floor="tdarker", sign="s_xray", L={"M": "morgue", "u": "autopsy", "y": "sink"})

VIROLOGY = Tmpl("Virology", """
###K=S###
#l..,..y#
###+#####
#ta...zu#
#^^...,.#
#,,,,,,C#
#B|B|.sh#
#==#==###
""", floor="white", sign="s_rad", door="sdoor", top="lbeaker",
    L={"y": "sink:8", "z": "micro", "u": "centrifuge", "B": "medbed", "|": "divider", "s": "shelf,beaker", "h": "chem"})

CRYO = Tmpl("Cryogenics and Genetics", """
##=+=S###
#i..,..f#
#c..,.aC#
#c..,..^#
#c..,...#
#,,,,,,,#
#g_.u.xx#
#==###==#
""", floor="white", sign="s_med", L={"c": "cryo", "g": "genelab", "u": "scanner", "x": "dna"})

# ---------------------------------------------------------------- east middle block
RND = Tmpl("Research and Development", """
#=+==S######
#......,ffi#
#.tat.w,...#
#.^.^..,rxr#
#,,,,,,,,,,#
#Pu.zF.,A.d#
#p.....,^.^#
#ksk.CaC...#
############
""", floor="hab", sign="s_periodic", top="lab",
    L={"P": "printer3d", "u": "resin", "z": "zerog", "F": "fabricator", "r": "rack,box", "x": "parts",
       "d": "rdesk", "s": "shelf,beaker", "A": "analyser"})

RD_OFFICE = Tmpl("Research Director", """
##+=S##
#....f#
#.aC..#
#..^.o#
#p....#
#xy.t.#
#k...k#
#kk.kk#
#######
""", floor="hab", sign="s_plaque", rugs=[("purple", 1, 1, 5, 4)], top="rescomp",
    L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

SERVERS = Tmpl("Server Room", """
##K=S#
#s..u#
#s..u#
#,,,,#
#b..r#
#b..r#
#,,,,#
#wC.t#
######
""", floor="tdarker", sign="s_shock", door="sdoor", top="terminal",
    L={"s": "server", "u": "server2", "b": "backbone", "r": "router", "w": "switch", "t": "uplink"})

XENO = Tmpl("Xenobiology", """
############
#TT.#i.aCa.#
#...+...^..#
#===#,,,,,,#
#o..+.tzt.u#
#oo.#.^..d.#
#===#,,,,,,#
#oo.+..s.hl#
######=K=S##
""", floor="hab", sign="s_rad", door="sdoor", top="lab",
    L={"T": "terrarium", "o": "specimen", "z": "table,micro", "u": "centrifuge", "s": "shelf,beaker", "h": "chem", "d": "rdesk"})

CHEM = Tmpl("Chemistry and Materials Lab", """
############
#hh.DuD.kkk#
#,,,,,,,,,,#
#b.tat..x.y#
#b.^.^..x..#
#,,,,,,,,,,#
#l.CtC.z.dp#
#l..^......#
##=+==S#####
""", floor="hab", sign="s_periodic", top="lbeaker",
    L={"h": "chem", "D": "chemdisp", "u": "chemmaster", "k": "shelf,beaker", "b": "rbench", "x": "distill",
       "y": "sink:8", "z": "centrifuge", "d": "rdesk"})

# ---------------------------------------------------------------- west cap (doors on the right column)
CHECKPOINT = Tmpl("Security Checkpoint", """
   #########
   #lf.aC.w#
   #...^...=
   #,,,,,,,K
   #D.e.e.p=
   #i.....m#
   #########
""", floor="dark", door="sdoor", L={"D": "detector", "e": "bench:1"})

ARRIVALS_LOBBY = Tmpl("Arrivals Lobby", """
############
#mmp....pkm#
=.ee.tt.ee.G
=.ee.tt.ee.G
#p........w#
############
""", floor="steel", door="gdoor", rugs=[("blue", 1, 2, 10, 3)],
    L={"e": "bench:2"})

ARRIVALS_DOCK = Tmpl("Arrivals Dock", """
 #############
##c..!!!qe.mp#
X....!!!qe...#
##...!!!q....=
 #cj..,.DCa..G
 #cc.p,...^..G
 #cj.p,.DCa..=
 #cc..,...^..#
##...!!!q....#
X....!!!qe...#
##c..!!!qe.mi#
 #############
""", floor="steel", door="gdoor",
    L={"X": "airlock=Arrivals dock", "e": "bench:8", "c": "footlocker", "q": "crowd", "D": "detector"})

# ---------------------------------------------------------------- east cap (doors on the left column)
PROBE_BAY = Tmpl("Probe Bay", """
#############
#l..!!!!!..c##
#l..!!S_!!...X
=...!!__!!..##
G...!!!!!..c#
G..,,,,,..tC#
=..rxr.w..^.#
#d.....w..at#
#d.ss....p.^#
#d.ss..rxr..#
#i....e.e..p#
#############
""", floor="hab", door="gdoor",
    L={"X": "airlock=Probe bay", "S": "sat", "r": "rack,toolbox", "x": "parts", "d": "decklocker", "s": "scrate",
       "w": "o2tank"})

OBSERVATORY = Tmpl("Observatory", """
###########==#
G.,.xy.aC..T_=
=.,....^...__=
#p,.ee...Ca..#
#k,.......^.d#
##############
""", floor="tdarker", door="gdoor", rugs=[("purple", 3, 1, 6, 3)], top="tracking",
    L={"x": "sofa_l", "y": "sofa_r", "e": "bench:4", "T": "dish", "d": "lunar"})

SAMPLE_LAB = Tmpl("Sample Lab", """
############
=.tat.lz.c.##
K.^.^..,.c..X
=..,,,.,...##
#u.CaC.,.xx#
#i..^.s,.lh#
############
""", floor="hab", door="sdoor", top="lab",
    L={"X": "airlock=Sample lock", "z": "zerog", "c": "leadcrate", "u": "micro", "x": "specimen", "h": "chem"})


def build():
    L = Level(3, "Deck 2", "Deck 2 - Main deck", "level-3-deck-2-main")
    deck_skeleton(L, "Promenade North", "Medbay Hall", "Arrivals Hall", "Science Hall", "Bar Walk West", "Bar Walk East")
    L.strip(20, 61, "S", [ARMORY, SEC_OFFICE, BRIG, DETECTIVE, COURT, LIBRARY, CHAPEL, HOP, TOOLS], end=92)
    L.strip(92, 61, "S", [tube(4), ROBOTICS], end=108)
    L.strip(20, 37, "N", [PARAMEDIC], end=33)
    L.strip(33, 37, "N", [tube(4, south=True), TREATMENT, MED_LOBBY, SURGERY, PHARMACY, CMO, WARD, MORGUE, VIROLOGY, CRYO], end=108)
    L.strip(24, 57, "N", [HOS, SEC_EQUIP, RESTROOMS], end=46)
    L.strip(24, 41, "S", [MED_BREAK, MED_STORE, JANITOR], end=46)
    L.stamp(BAR, 52, 57)
    L.stamp(KITCHEN, 52, 47)
    L.stamp(HYDRO, 64, 47)
    L.strip(82, 57, "N", [RND, RD_OFFICE, SERVERS], end=104)
    L.strip(82, 41, "S", [XENO, CHEM], end=104)
    L.strip(20, 61, "E", [CHECKPOINT, ARRIVALS_LOBBY], end=50)
    L.strip(20, 50, "E", [TUBE_W, ARRIVALS_DOCK], end=37)
    L.strip(108, 61, "W", [PROBE_BAY], end=50)
    L.strip(108, 50, "W", [TUBE_E, OBSERVATORY, SAMPLE_LAB], end=37)
    L.outside(47, outrigger(L, 47, True, 5, None), "dish")
    L.outside(47, outrigger(L, 47, False, 5, None), "sat")
    dress_halls(L, "blue")
    L.finish(LINKS, START)
    return L
