"""Deck 3 - Command and crew: bridge, captain, crew cabins, recreation, escape pods and shuttle dock."""
from station_kit import SHUTTLE_HULL, LINKS, START, TUBE_E, TUBE_W, Level, Tmpl, deck_skeleton, dress_halls, outrigger, flip, mirror, tube

# ---------------------------------------------------------------- centre: bridge
BRIDGE = Tmpl("Bridge", """
###D#D#D#D#DDD#D#D#D#D###
#p.hrw.smc.oHo.cms.wrh.p#
#..^^^.^^^.^^^.^^^.^^^..#
+,,,,,,,,,,,,,,,,,,,,,,,+
#C<......aC.t.Ca......>C#
#a<.......^.K.^.......>a#
#C<........1..........>C#
#....p.tCtCt.tCtCt.p....#
#......^^^^^.^^^^^......#
#,,,,,,,,,,,,,,,,,,,,,,,#
#===+===#,,,,,,,#===Q===#
#k.vvv.k#..,,,..#sss.uuu#
#.>ttt<.#e.,,,.x#s,,,,,u#
#.>ttt<.#e.,,,.x#s.aC..b#
#..^^^..#p.,,,.p#...^..b#
#p..2..f#l.,,,.l#rr.3.rr#
#########=SGGG#=#########
""", floor="tdark", sign="logo_b", door="gdoor", top="pc",
    names={"1": "Bridge", "2": "Briefing Room", "3": "Computer Core"}, rugs=[("blue", 8, 4, 16, 6)],
    L={"D": "@,mapdisp", "h": "helm", "r": "radar", "w": "weapons", "s": "sonar", "m": "miscc", "c": "compc",
       "o": "orbitc", "H": "survey", "K": "cmd:1", "e": "bench:4", "x": "bench:8", "u": "server2", "b": "backbone",
       "Q": "door=sdoor"})

# ---------------------------------------------------------------- crew cabins
def cabin(n, rug, side="N"):
    art = """
##=##
#bnd#
#...#
#a.l#
#^.p#
##+##
"""
    t = Tmpl(f"Crew Cabin {n}", art, floor="wood", chair="wchair", table="wtable", door="pdoor",
             rugs=[(rug, 1, 2, 3, 2)], L={"b": "bed", "d": "wardrobe", "l": "footlocker"})
    if n % 2 == 0:
        t = mirror(t)
    return flip(t) if side == "S" else t


RUGS = ["blue", "red", "green", "teal", "purple", "orange", "pink", "black"]

# ---------------------------------------------------------------- north strip (doors on the bottom row)
LOUNGE = Tmpl("Crew Lounge", """
###########
#xy.t.xy.k#
#.........#
#>t<.p.>t<#
#>t<...>t<G
#.........#
#T..B...mm#
##=G==S#==#
""", floor="wood", sign="paint3", chair="comfy", table="wtable", door="gdoor", rugs=[("green", 1, 2, 9, 5)],
    L={"x": "sofa_l", "y": "sofa_r", "T": "tv", "B": "billiard"})

MESS = Tmpl("Mess Hall", """
############
#FF.OgV.sK.#
#::::::::::#
#dbdbdbdb:.#
#..........#
#>t<.>t<..m#
#>t<.>t<..m#
#........pw#
##=G=S#====#
""", floor="steel", f2="marble", sign="menu", chair="bchair", door="gdoor",
    L={"F": "~marble,fridge", "O": "~marble,oven", "g": "~marble,griddle", "V": "~marble,stove", "s": "~marble,ksink",
       "K": "~marble,dishwasher", "d": "mtable,plate", "b": "mtable,bowl"})

SHOWERS = Tmpl("Showers and Heads", """
#########
#y,y#o:o#
#,,,#:::#
#y,y+:u:#
#,,,#:u:#
#l.l#o:o#
##+#S#+##
""", floor="marble", f2="mgrid", sign="s_wc", L={"y": "shower,curtain_s", "o": "toilet,curtain", "u": "sink"})

ARBORETUM = Tmpl("Arboretum", """
 ##======##
##gggggggg##
#gYe:__:hYg#
#g:::F_:::g#
#fe::::::hf#
#gf..gg..fg#
#==GG===S==#
""", floor="marble", f2="deco", sign="s_green", door="gdoor",
    L={"g": "~grass,fern", "f": "~grass,flowers", "Y": "~grass,cherry", "F": "fountain", "e": "bench:4", "h": "bench:8"})

HEADS = Tmpl("Heads' Quarters", """
##=###=###==##
#bn.#bn.#bn.d#
#.1.#.2.#.3..#
#a.d#a.d#a..p#
#^..#^..#^...#
##+###+###+=S#
""", floor="wood", sign="s_plaque", chair="wchair", table="wtable", door="pdoor",
    names={"1": "Chief Engineer's Cabin", "2": "Chief Medical Officer's Cabin", "3": "Research Director's Cabin"},
    rugs=[("orange", 1, 2, 3, 2), ("teal", 5, 2, 7, 2), ("purple", 9, 2, 12, 2)],
    L={"b": "bed", "d": "wardrobe"})

# ---------------------------------------------------------------- south strip (doors on the top row)
GYM = Tmpl("Gym", """
###=G=S#######
#lTT..WW,llll#
=..MMMM.,....#
#H.MMMM.,eeee#
=..MMMM.,....#
#H......,yyyy#
#iK.U.p.,l..w#
#=====########
""", floor="tdark", sign="poster3", door="gdoor", L={"M": "mat", "e": "bench:1", "y": "shower,curtain_s", "T": "treadmill", "W": "weights", "H": "heavybag", "K": "wooddummy", "U": "punchbag"})

REC = Tmpl("Recreation Lounge", """
##=G=S######
#m.xy.t.xy.#
#m.........#
#..B..p..vt#
#.....>P<..#
#k.....^...G
#k.xy.T.xy.#
#==========#
""", floor="wood", sign="paint8", chair="comfy", table="wtable", door="gdoor", rugs=[("red", 6, 3, 9, 5), ("green", 2, 1, 10, 2), ("green", 2, 6, 9, 6)],
    L={"x": "sofa_l", "y": "sofa_r", "B": "billiard", "P": "poker", "T": "tv"})

THEATRE = Tmpl("Theatre", """
###GG=S#####
#p........p#
#.vvvv.vvvv#
#.vvvv.vvvv#
#.vvvv.vvvv#
#..........G
#..,,,,,,j.#
#.ZZZZZZZZ.#
############
""", floor="red", sign="paint1", chair="rchair", door="gdoor",
    L={",": "~wood", "j": "~wood,projector", "Z": "~wood,screen"})

ARCADE = Tmpl("Arcade", """
####+=S##
#xxx.xxx#
#.......#
#z.>P<.z#
#z..^..z#
#.......#
#m.B..wi#
#########
""", floor="tdarker", sign="poster1", chair="rchair", rugs=[("purple", 2, 2, 6, 5)],
    L={"x": "arcade", "z": "slots", "P": "poker", "B": "billiard"})

BARBER = Tmpl("Barber", """
##+=S##
#B.Bts#
#:.:::#
#y::.e#
#t.p.e#
#lsw.i#
#######
""", floor="marble", f2="mgrid", sign="s_barber", top="box", L={"B": "barber", "s": "shelf,box", "y": "sink", "e": "bench:8"})

OBS = Tmpl("Observation Lounge", """
###=GG=S###
#p.......p#
#.xy.t.xy.#
#.........#
#>t<.T.>t<#
#.........#
#.e.e.e.e.#
#=========#
""", floor="fwood", sign="paint5", chair="comfy", table="gtable", door="gdoor", rugs=[("blue", 1, 2, 9, 4)],
    L={"x": "sofa_l", "y": "sofa_r", "T": "tracking", "e": "bench:2"})

EMERG = Tmpl("Emergency Storage", """
##+=S##
#s.s.s#
#s...s#
#,,,,,#
#rxr.o#
#u...o#
#######
""", floor="tdark", sign="s_exit", L={"s": "suitlocker", "r": "rack,rtoolbox", "x": "rack,fireext", "o": "o2tank", "u": "v_emerg"})

LAUNDRY = Tmpl("Laundry", """
##+S#
#W.d#
#W.l#
#W.l#
#..t#
#x.t#
#####
""", floor="marble", sign="poster2", L={"W": "washer", "d": "linen", "l": "laundry", "x": "clothes"})

# ---------------------------------------------------------------- west middle block
CAPT_QUARTERS = Tmpl("Captain's Quarters", """
###+=S##
#p...dd#
#......+
#bbn.xy#
#....t.#
###+####
#y.o..u#
#,,,,,u#
########
""", floor="fwood", sign="s_plaque", table="wtable", door="pdoor", rugs=[("red", 1, 2, 6, 4)],
    L={"b": "bed", "d": "wardrobe", "x": "sofa_l", "y": "sofa_r", "o": "~marble,toilet", "u": "~marble,bathtub",
       ",": "~marble", })

CAPT_OFFICE = Tmpl("Captain's Office", """
##+=S###
#....fk#
#.aCa.k#
#..^..o#
#......+
#.>tt<.#
#.>tt<.#
#p.xy.p#
########
""", floor="fwood", sign="s_medal", table="wtable", chair="exec", rugs=[("red", 1, 1, 5, 4)],
    L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

MEETING = Tmpl("Meeting Room", """
##=+=S###
#p.....p#
#.vvvvv.#
#>ttttt<#
#>ttttt<#
#.^^^^^.#
#.......#
#k.TTT.w#
#########
""", floor="wood", sign="paint2", table="wtable", rugs=[("blue", 1, 2, 7, 5)], L={"T": "tracking"})

TRAFFIC = Tmpl("Space Traffic Control", """
############
#sKs.srs.ff#
#.^...^....#
#,,,,,,,,,,+
#tCt.tCt.xy#
#.^...^....#
#,,,,,,,,,,#
#pw......mi#
##=+==S#####
""", floor="tdark", sign="s_map", L={"s": "sonar", "r": "radar", "K": "trafficc", "x": "sofa_l", "y": "sofa_r"})

COMMS = Tmpl("Communications", """
############
#RYR.uuu.bb#
#^^^.......#
#,,,,,,,,,,#
#tat.F.T.dd#
#.^........#
#,,,,,,,,,,#
#lp...xy..i#
###+=S######
""", floor="tdarker", sign="s_shock", top="deskmic",
    L={"R": "radioc", "Y": "commsc", "u": "server2", "b": "backbone", "F": "table,fax", "T": "telex", "d": "uplink", "x": "sofa_l",
       "y": "sofa_r"})

# ---------------------------------------------------------------- east middle block
VAULT = Tmpl("Vault", """
##K=S###
#...,lf#
#aC.,..#
#%%%B%%#
#o.,,.o#
#o.,,.o#
#D....D#
#DzzzzD#
########
""", floor="mblack", sign="s_sec", door="sdoor", L={"o": "safe", "D": "display", "z": "icrate"})

EMERG_OPS = Tmpl("Emergency Operations", """
###S+=##
#MMM.ff#
#,,,,,,#
#.tCCt.#
#.^^^^.#
#......#
#rxr.uw#
#l....i#
########
""", floor="dark", sign="s_exit", L={"M": "tracking", "r": "rack,rtoolbox", "x": "rack,firstaid", "u": "v_emerg"})

OFFICES = Tmpl("Staff Offices", """
##=+=S###
#f.....f#
#aC.#.Ca#
#^..#..^#
#...p...#
#aC.#.Ca#
#^..#..^#
#w.....i#
#########
""", floor="steel", sign="logo_b", rugs=[("teal", 1, 1, 7, 1), ("teal", 1, 4, 7, 4)])

EVA = Tmpl("EVA Storage", """
############
#ssssss.ooo#
#,,,,,,,,,,#
#rxr.tat.jj#
#rxr.....jj#
#,,,,,,,,,,#
#ssssss.e.e#
#.........i#
##=K=S######
""", floor="tdark", sign="s_exit", door="sdoor", top="rtoolbox",
    L={"s": "suitlocker", "o": "o2tank", "r": "rack,rtoolbox", "x": "rack,fireext", "e": "bench:1"})

ESC_POST = Tmpl("Escape Security Post", """
############
#lll.gg.ddf#
#,,,,,,,,,,#
#.aCa..#J###
#,,^,,.#.bn#
#e.....#..o#
#e,,,wp#####
#l......fmi#
##=+==S#####
""", floor="dark", sign="s_sec",
    L={"g": "gunrack", "d": "decklocker", "e": "bench:4", "b": "padded", "o": "toilet"})

# ---------------------------------------------------------------- west cap
EVA_PREP = Tmpl("EVA Prep", """
 ###########
##ss!!!!sss#
X...!!!!...=
##.e!!!!...K
 #e.e,,.rxr=
 #iTss...oo#
 ######+####
""", floor="tdark", door="sdoor",
    L={"X": "airlock=EVA lock", "s": "suitlocker", "e": "bench:1", "r": "rack,rtoolbox", "x": "rack,fireext", "o": "o2tank", "T": "toolrack"})

DOCK_OFFICE = Tmpl("Docking Office", """
############
#ff.sRs.p.m#
=...^^^....G
=.tCt.xy...G
#p.^......w#
############
""", floor="steel", door="gdoor", rugs=[("blue", 1, 2, 6, 3)],
    L={"s": "sonar", "R": "radioc", "x": "sofa_l", "y": "sofa_r"})

POD_BAY = Tmpl("Escape Pod Bay", """
 #############
##ss!!!!.e.rp#
X..!!!!!.e.r.#
##.!!!!!,,,,,=
 #uu..,..aC..G
 #cc.p,...^..G
 #cc.p,......=
 #uu..,..e.e.#
##.!!!!!,,,,,#
X..!!!!!.e.r.#
##ss!!!!.e.ri#
 #############
""", floor="steel", door="gdoor", top="rtoolbox",
    L={"X": "airlock=Escape pod", "s": "suitlocker", "e": "bench:8", "r": "rack,rtoolbox", "u": "v_emerg", "c": "supply"})

# ---------------------------------------------------------------- east cap
SHUTTLE_DOCK = Tmpl("Escape Shuttle Dock", """
#############
#p.e.e.!!!.s##
=......!!!...X
G..e.e.!!!..##
G......,,,.c#
=.tCt..,,,.c#
#..^...,,,.A#
#p.....,,,.u#
G..e.e.!!!..##
=......!!!...X
#Z.e.e.!!!.s##
#############
""", floor="steel", door="gdoor",
    L={"G": "door=gdoor", "Z": "bin", "X": "door=edoor", "e": "bench:4", "s": "suitlocker", "c": "supply", "u": "v_emerg", "A": "beacon"})

# The station shuttle, docked port side to the east of the dock: a craft with a
# hull of its own (code/modules/station_shift/station_shuttle.dm) that flies
# out to a holding point in open space and back. Newcomers ride in on it and
# leavers ride out. Nose north: a stepped nose with the flight deck behind the
# windscreen, the passenger cabin amidships (seats facing forward either side
# of a carpeted aisle, luggage racks along the walls, emergency gear aft) and
# the engine bay astern. Her two port hatches meet the dock's two east doors.
# The engines and jet clusters outside are laid in shuttle_exterior(); her
# hull box (station_kit "shuttlehull") is the box around all of it.
SHUTTLE = Tmpl("Station Shuttle", """
   ===
  =RFC=
 #d<p>x#
#EUBDBUA#
H!n.c..w#
#a^^o^^b=
Iy^^o^^y#
#b^^o^^a=
#y^^o^^y#
#a^^o^^b=
#um.o.ks#
H*..c..i#
#XUBDBUY#
 #T`q`g#
 ###M###
""", floor="white", door="gdoor", chair="bchair", shell=SHUTTLE_HULL,
    names={"p": "Shuttle Flight Deck", "q": "Shuttle Engine Bay", "n": "Station Shuttle"},
    L={"H": "door=edoor", "D": "door=hdoor", "U": "@", "B": "@,light",
       "E": "@,ext", "A": "@,aid", "I": "@,speaker", "X": "@,s_exit", "Y": "@,info",
       "!": "hatch", "*": "hatch,shuttlebox,shuttlehull,jl", "o": "~blue,jl", "c": "~blue",
       "n": "", "p": "~dark", "<": "~dark,cmd:1", ">": "~dark,cmd:1", "d": "~dark,suitlocker", "x": "~dark,rack,firstaid",
       "R": "~dark,navc", "F": "~dark,flightc", "C": "~dark,radioc",
       "a": "rack,briefcase", "b": "rack,satchel", "y": "shelf,backpack",
       "u": "v_emerg", "m": "rack,firstaid", "k": "rack,rtoolbox", "s": "suitlocker",
       "q": "~hab", "`": "~hab,tech", "T": "~hab,o2tank", "g": "~hab,fuelcell", "M": "@,a11"})


def shuttle_exterior(L, x, ytop):
    """Her engines under the stern, a jet cluster off each quarter and two solar fins aft, on grating frames in open space inside her hull box."""
    stern = ytop - SHUTTLE.h
    for dx in (2, 4, 6):
        L.outside(x + dx, stern, "engine", mount="hab")
    for dx, dy in ((1, 1), (7, 1), (0, 13), (8, 13)):
        L.outside(x + dx, ytop - dy, "rcs", mount="hab")
    for dx in (0, 8):
        L.outside(x + dx, ytop - 14, "solarwing", mount="hab")


ESC_LOUNGE = Tmpl("Departure Lounge", """
##############
G..xy.t.xy..m=
=...........m=
#p.>t<.>t<..w#
#k.>t<.>t<..i#
##############
""", floor="steel", door="gdoor", chair="bchair", rugs=[("blue", 2, 1, 10, 4)], L={"x": "sofa_l", "y": "sofa_r"})

ESC_SUPPLY = Tmpl("Emergency Supplies", """
##########+#
=.rxrr,.ss.#
+,,,,,,.ss.=
=.ccrr,....=
#.ccl.,.ooo#
#iuul.,.ooo#
############
""", floor="tdark",
    L={"r": "rack,rtoolbox", "x": "rack,firstaid", "s": "suitlocker", "c": "supply", "o": "o2tank", "u": "v_emerg"})

SECTIONS = {
    "red": ("Escape Shuttle Dock", "Departure Lounge", "Emergency Supplies", "Escape Security Post", "Emergency Operations", "Emergency Storage"),
    "yellow": ("EVA Prep", "Docking Office", "Escape Pod Bay", "EVA Storage"),
    "green": ("Gym", "Recreation Lounge", "Theatre", "Arcade", "Barber", "Observation Lounge", "Laundry"),
}


def build():
    L = Level(5, "Deck 3", "Deck 3 - Command and crew", "level-5-deck-3-command")
    deck_skeleton(L, "Crew Hall", "Recreation Hall", "Docking Hall", "Escape Hall", "Bridge Walk West", "Bridge Walk East",
                  floors={"Crew Hall": "chevron", "Recreation Hall": "fwood", "Bridge Walk West": "tdark", "Bridge Walk East": "tdark"})
    cabins_n = [cabin(i + 1, RUGS[i]) for i in range(8)]
    cabins_s = [cabin(i + 9, RUGS[i + 4], "S") for i in range(4)]
    L.strip(20, 61, "S", cabins_n + [LOUNGE, MESS, SHOWERS, ARBORETUM], end=92)
    L.strip(92, 61, "S", [tube(4), HEADS], end=108)
    L.strip(20, 37, "N", [GYM], end=33)
    L.strip(33, 37, "N", [tube(4, south=True), REC, THEATRE, ARCADE, BARBER] + cabins_s + [OBS, EMERG, LAUNDRY], end=108)
    L.strip(24, 57, "N", [CAPT_QUARTERS, CAPT_OFFICE, MEETING], end=46)
    L.strip(24, 41, "S", [TRAFFIC, COMMS], end=46)
    L.stamp(BRIDGE, 52, 57)
    L.strip(82, 57, "N", [VAULT, EMERG_OPS, OFFICES], end=104)
    L.strip(82, 41, "S", [EVA, ESC_POST], end=104)
    L.strip(20, 61, "E", [EVA_PREP, DOCK_OFFICE], end=50)
    L.strip(20, 50, "E", [TUBE_W, POD_BAY], end=37)
    L.strip(108, 61, "W", [SHUTTLE_DOCK], end=50)
    L.stamp(SHUTTLE, 122, 63)
    shuttle_exterior(L, 122, 63)
    L.strip(108, 50, "W", [TUBE_E, ESC_LOUNGE, ESC_SUPPLY], end=37)
    for (x, y, name) in L.airlocks:
        if name == "Escape pod":
            L.outside(x - 3, y, "pod")
    for x in (40, 88):
        outrigger(L, x, True, 7, span=2)
        outrigger(L, x, False, 7, span=2)
    dress_halls(L, "blue", SECTIONS, mids={"Crew Hall": "blue", "Recreation Hall": "green"}, plain=("Crew Hall", "Recreation Hall"),
                cycle=("plant", "comfy", "comfy", "plant", "v", "wcooler", "bin"))
    L.finish(LINKS, START)
    return L
