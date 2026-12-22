"""Deck 1 - Engineering and Supply: thorium molten-salt reactor, power, life support, cargo."""
from station_kit import LINKS, START, TUBE_E, TUBE_W, Level, Tmpl, deck_skeleton, dress_halls, outrigger, tube

# ---------------------------------------------------------------- centre: reactor complex
# The reactor stands in a glazed containment cell in the middle of its hall. A
# walkway rings the cell; coolant and steam plant on the west side, fuel handling on
# the east. Both side walls have windows, so the walks outside look in on it.
REACTOR = Tmpl("Reactor complex", """
#==+=S======#==K=S======#
#pf.aCCa.fwi#ll..,.yy..d#
#1...^^.....#ll..,.....d#
#.v.v.v.v.v.+..2.,.!!!.e#
#RcgRmRmRgc.#ss..,.!!!.e#
%%===%%%===%%%%%%K%%%%%%%
%___.xx..,,,,,,,,.xx.___%
%___.xx.nnnnnnnnn.xx.___%
%W__qqqq%%%===%%%qqqqW__%
=o.o....=h.!O!.h=.u.u.zz=
=o.o..3.K..4V...K...A..z=
=o.o....=h.!O!.h=.u.u.zz=
%,,,,,,,%%%===%%%,,,,,,,%
%.......jjjjjjjjj.......%
%dd.cc.s.,,,,,,,.s.xx.zz%
%%%%===%%==%B%==%%===%%%%
""", floor="tdark", sign="s_rad", door="sdoor",
    names={"1": "Reactor Control Room", "2": "Decontamination Lock", "3": "Reactor Hall", "4": "Reactor Core"},
    L={"R": "reactorc", "c": "compc", "g": "gridpanel", "m": "miscc", "y": "shower", "d": "suitlocker", "e": "bench:8",
       "s": "shelf,box", "x": "salttank", "h": "hatch,heatex", "W": "waterpump", "q": "hatch,dp_red:4", "V": "hatch,vessel",
       "u": "outline,cask", "O": "steamgen", "o": "steamdrum", "z": "leadcrate", "n": "danger:2", "j": "danger:1", "4": "hatch",
       "A": "hatch,arm"})

# ---------------------------------------------------------------- north strip (doors on the bottom row)
ATMOS = Tmpl("Atmospherics", """
#############
#OONNAAWW.gg#
#bbbbbbbb...#
#,,,,,,,,,,p#
#uu.aC.F.F.r#
#...^.......+
#l..h.h.h.wi#
##=+=S#=====#
""", floor="tdark", sign="poster2",
    L={"O": "o2tank", "N": "n2tank", "A": "airtank", "W": "watertank", "g": "gasblend", "b": "bpipe:4", "u": "pump",
       "F": "airfilter", "h": "heater"})

LIFE = Tmpl("Life Support", """
###########
#eeee.rrrr#
#,,,,,,,,,#
#x.aC.T.T.#
#x.^......#
#,,,,,,,,,+
#s.sff.dd.#
##+=S#====#
""", floor="tdark", sign="s_green",
    L={"e": "electro", "r": "reclaim", "x": "scrubber", "T": "watertank", "s": "recycler", "f": "fan", "d": "ahu"})

TURBINE = Tmpl("Turbine Hall", """
#############
#gg.gg.gg.gg#
#,,,,,,,,,,,#
#c..c..c..aC#
#T..T..T..^.#
#,,,,,,,,,,,+
#x..x.x..m.i#
##=+==S#===##
""", floor="tdark", sign="s_shock",
    L={"g": "steamdrum", "c": "sealcond", "T": "turbine_on", "x": "a9", "m": "meter"})

COOLANT = Tmpl("Coolant Loop", """
##########
#xxxxxxxx#
#bbbbbbbb#
#h.h..___#
#.....___#
#u.u..W__#
#,,,,,,,,#
#l.aC...i#
##+=S#==##
""", floor="tdark", sign="s_nosmoke",
    L={"x": "salttank", "b": "bpipe:4", "h": "heatex", "u": "coolpump", "W": "waterpump"})

CHIEF = Tmpl("Chief Engineer", """
########
#p....f#
#.aC..f#
#..^..o#
#......+
#xy.t.k#
#l...ik#
##+=S###
""", floor="tdark", sign="s_plaque", rugs=[("orange", 1, 1, 5, 4)], L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

WORKSHOP = Tmpl("Engineering Workshop", """
###########
#L.D.P.M.r#
#,,,,,,,,,#
#b.tat..xr#
#..tat..xs#
#,,,,,,,,,#
#w..A...ci#
##=G=S#===#
""", floor="concrete", sign="s_tools", top="toolbox",
    L={"L": "lathe", "D": "drillpress", "P": "press", "M": "rollmill", "r": "rack,toolbox", "b": "workbench",
       "x": "toolrack", "w": "wirebench", "A": "anvil", "c": "scrate"})

SMES = Tmpl("Power Storage", """
########
#ssssss#
#,,,,,,#
#ss..ss#
#,,,,,,#
#v.aC.m#
#x.^..m#
##K=S###
""", floor="tdarker", sign="s_shock", door="sdoor", L={"s": "smes_live", "v": "inverter_on", "x": "a9", "m": "meter"})

LOCKERS = Tmpl("Engineering Lockers", """
######
#llll#
#,,,,#
#eeee#
#,,,,#
#d.dd#
##+S##
""", floor="tdark", sign="poster2", L={"e": "bench:1", "d": "decklocker"})

TECH = Tmpl("Tech Storage", """
##############
#rxrxrx.ssssi#
#,,,,,,,,,,,,#
#rxrxr..tat.c#
#.......^.^.c#
#,,,,,,,,,,,,#
#uu.pp.vv..zz#
##=+=S#===G###
""", floor="tdark", sign="s_tools", top="etoolbox",
    L={"r": "rack,etoolbox", "x": "parts", "s": "server3", "u": "router", "p": "switch", "v": "modem", "z": "a10",
       "c": "scrate"})

# ---------------------------------------------------------------- south strip (doors on the top row)
MINING = Tmpl("Salvage and Mining Bay", """
#QQ##=G=S#####
#..llo..,.jjc#
#..gg...,.jcc#
X..!!!!.,....#
#..!!!!.,DDrr#
X..!!!!.,.tat#
#i.ddoo.,x^.^#
#=====########
""", floor="concrete", sign="poster2", door="gdoor",
    L={"X": "airlock=Salvage lock", "D": "drill", "o": "barrel", "g": "fbin", "x": "toolrack", "d": "decklocker"})

WAREHOUSE = Tmpl("Warehouse", """
##=QQ=S#####
#jj..cccjjc#
#jj..cc__.c#
#,,,,,,F_,,#
#PP.PP.....#
#PP.PP.ss.r#
#rrrrr.ss.r#
############
""", floor="concrete", sign="s_sale", L={"F": "forklift", "P": "pallet", "s": "store"})

SUPPLY = Tmpl("Supply Desk", """
#===+S==#
#tCt.tCt#
#.^...^.#
+,,,,,,,+
#ss.c.ff#
#ss.c..l#
#########
""", floor="concrete", sign="s_open", L={"s": "store"})

QM = Tmpl("Quartermaster", """
##+=S###
#....pf#
#.aC..f#
#..^..o#
#......#
#xy.t.k#
########
""", floor="concrete", sign="s_plaque", rugs=[("orange", 1, 1, 5, 4)], L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

MACHINE = Tmpl("Machine Shop", """
###=G=S####
#L.D...M.w#
#,,,,,,,,,#
#F.tat..xx#
#F.^.^..oo#
#,,,,,,,,,#
#rr.c.c.si#
###########
""", floor="concrete", sign="s_tools", top="toolbox",
    L={"L": "lathe", "D": "drillpress", "M": "rollmill", "w": "wirebench", "F": "fabricator", "x": "assembler",
       "o": "loader", "r": "rack,toolbox"})

FUEL_STORE = Tmpl("Thorium Fuel Store", """
###K=S##
#dd..dd#
#dd..dd#
#,,,,,,K
#u.bb.h#
#u....h#
#xx..ci#
########
""", floor="tdarker", sign="s_rad", door="sdoor", wall=None,
    L={"d": "cask", "u": "fuelbench", "b": "rtable,box", "h": "fuelproc", "x": "leadcrate"})

HAZMAT = Tmpl("Hazmat and Fire Gear", """
###+=S##
#ss..yy#
#s....y#
#,,,,,,#
#l.ee.w#
#l....i#
#ccrrxx#
########
""", floor="tdark", sign="s_nosmoke",
    L={"s": "suitlocker", "y": "shower", "e": "bench:1", "r": "rack,fireext", "x": "reel"})

KEEPING = Tmpl("Station-keeping", """
####+=S####
#aCa.,.aCa#
#.^..,..^.#
#,,,,,,,,,#
#g!g.,.o!o#
#!!!.,.!!.K
#g!g.,.r!r#
#=========#
""", floor="tdark", sign="s_map", top="orbitc", L={"g": "gyro", "o": "orbitc", "r": "rcs"})

AUX = Tmpl("Auxiliary Power", """
##K=S####
#fff..xX#
#,,,,,,,#
#__..s.s#
#D_..s.s#
#,,,,,,,#
#g.aC.ti#
#########
""", floor="tdarker", sign="s_shock", door="sdoor",
    L={"f": "fuelcell", "x": "inverter", "X": "xfmr", "D": "diesel", "s": "smes_full", "g": "genset", "t": "ctl"})

SUITS = Tmpl("Suit Storage", """
##+S#
#s.s#
#s.s#
#s.s#
#,,,#
#rxr#
#####
""", floor="tdark", sign="s_exit", L={"s": "suitlocker", "r": "rack,rtoolbox", "x": "o2tank"})

# ---------------------------------------------------------------- west middle block
FUEL_PROC = Tmpl("Fuel Salt Processing", """
#=K==S######
#F.F.,.o.o.#
#F.F.,.o.o.#
#,,,,,,,,,,K
#h.h.,.aCa.#
#h.h.,..^..#
#,,,,,,,,,,#
#u.u.xx..dd#
########K###
""", floor="tdarker", sign="s_rad", door="sdoor", top="lab",
    L={"F": "fuelproc", "o": "convplant", "h": "hwplant", "u": "cascade", "x": "leadcrate", "d": "umill"})

HEALTH = Tmpl("Health Physics", """
#===+S######
#tCt.at.yyl#
#.^...^...l#
#,,,,,,,,,,#
#B|B.ss.x.f#
#n|n.ss...f#
#,,,,,,,,,,#
#w.p.ee.rri#
############
""", floor="white", sign="s_med",
    L={"y": "shower", "B": "medbed", "|": "divider", "s": "suitlocker", "x": "scanner", "e": "bench:1",
       "r": "rack,firstaid"})

DRAIN = Tmpl("Drain Tank Room", """
############
#DDDDDDD.xx#
#bbbbbbb...K
#,,,,,,,,,p#
#D.D.D.D...#
#D.D.D.D.aC#
#,,,,,,,.^.#
#u.u..ss..i#
##K=S#######
""", floor="tdarker", sign="s_rad", door="sdoor",
    L={"D": "draintank", "b": "bpipe:4", "x": "leadcrate", "u": "coolpump", "s": "salttank"})

ENG_STORE = Tmpl("Engineering Storage", """
############
#rxrxrx.jjj#
#,,,,,,,,,,#
#ss.cc.ss.c#
#ss.cc.ss.c#
#,,,,,,,,,,#
#l.l.P.P.ti#
#..........#
##=G=S######
""", floor="concrete", sign="s_tools", top="toolbox",
    L={"r": "rack,toolbox", "x": "rack,etoolbox", "s": "store", "c": "scrate", "P": "pallet"})

# ---------------------------------------------------------------- east middle block
SUBSTATION = Tmpl("Electrical Substation", """
#=K==S######
#X.X.X.h.h.#
#,,,,,,,,,,#
#U.U.,.v.v.K
#....,.....#
#a.b.d.a.b.#
#,,,,,,,,,,#
#c.aC.g.m.e#
############
""", floor="tdarker", sign="s_shock", door="sdoor",
    L={"X": "xfmr_on", "h": "hvdc", "U": "substation", "v": "inverter", "a": "a9", "b": "a10", "d": "a11",
       "c": "coil", "g": "gridpanel", "m": "meter", "e": "synchro"})

GRID = Tmpl("Grid Control", """
#===S==+####
#RgRgRg.fff#
#.^.^.^...w#
#,,,,,,,,,,#
#taCa..xy.p#
#..^.......+
#m.s.s.tt..#
#m.s.s.^^.i#
############
""", floor="dark", sign="s_shock", rugs=[("blue", 1, 4, 4, 5), ("blue", 7, 4, 8, 5)],
    L={"R": "gridc", "g": "gridpanel", "x": "sofa_l", "y": "sofa_r", "m": "mainframe", "s": "server3"})

WASTE = Tmpl("Waste Processing", """
############
#d.d.d.R.R.#
#,,,,,,,,,,#
#f.f.cccc.b#
#....>>>>..#
#,,,,,,,,,,+
#x.x.t.aC.i#
#......^...#
##=G=S######
""", floor="concrete", sign="poster2",
    L={"d": "dumpster", "R": "recycle", "f": "fbin", ">": "conveyor:4", "b": "barrel", "x": "press"})

WATER = Tmpl("Water Treatment", """
############
#WWWWWWW.rr#
#bbbbbbb...#
#,,,,,,,,,,#
#u.u.g.g.aC#
#........^.+
#,,,,,,,,,,#
#l..s.s.w.i#
###+=S######
""", floor="tdark", sign="s_green",
    L={"W": "watertank", "r": "recycler", "b": "bpipe:4", "u": "pump", "g": "bilge", "s": "airfilter"})

# ---------------------------------------------------------------- west cap
CARGO_OFFICE = Tmpl("Cargo Office", """
   #########
   #ff.aC.w#
   #...^...=
   #,,,,,,,+
   #tCt.ss.=
   #.^..ss.#
   ###+#####
""", floor="concrete", L={"s": "store"})

MAIL = Tmpl("Mail Room", """
############
#ssss..c.jj#
#,,,,,,,,,,=
#tat.tat...+
#.^...^..pi#
############
""", floor="concrete", top="box", L={"s": "store"})

# The west side of Deck 1 has no hall: the freight floor runs from the cargo dock
# up to the Engineering Hall, with a belt bringing parcels down from the Mail Room.
CARGO_BAY = Tmpl("Cargo Bay", """
             #=QQ#
             #O..#
             #w..#
             #s.c#
             #s.c#
             #v..#
             #v..#
             #v..#
             #v..#
 ######S######v..#
##jj.!!!.cc.cPv..#
X....!D!.cc.cPv..#
##...!D!......v..#
 #___.,..PP.PPf..#
 #___.,..__.***.c#
 #C__.,..F_.***.c#
 #jj..,....***.r.#
##...!D!,,,,,,,,,Q
X....!D!,,,,,,,,,Q
##cc.!!!.PP.ss..i=
 #############QQ##
""", floor="concrete", sign="budget",
    L={"X": "airlock=Cargo dock", "C": "container", "F": "forklift", "P": "pallet", "c": "scrate", "D": "cargopad",
       "O": "orderc", "s": "store", "v": "conveyor:2", "f": "fbin"})

# ---------------------------------------------------------------- east cap
DISPOSALS = Tmpl("Disposals", """
#############
#d.d.d.,fff.##
=......,.....X
+..cccc,..!!##
#..>>>>,..!!#
#..cccc,.PPP#
#R!R!..,.bbb#
#!!!!..,.PPP#
#x!x!tat..li#
+....^.^....#
#jj.jjj.rr.p#
#############
""", floor="concrete", top="box",
    L={"X": "airlock=Disposal lock", "d": "dumpster", "f": "fbin", ">": "conveyor:4", "R": "recycle", "b": "barrel",
       "x": "press", "P": "pallet"})

RADIATOR = Tmpl("Radiator Pump Room", """
##############
+.,.___.___hh#
=.,.___.___hh=
#p,.W__.W__hh=
#i,......>aCs#
##############
""", floor="tdark", L={"W": "waterpump", "h": "heatex", "u": "coolpump", "s": "salttank"})

EJECT = Tmpl("Waste Ejection", """
############
+..cc.,.dd.##
#....r,.!!!.X
+...,,,.!!!##
#taCl,.!!cc#
#i.^l,..cc.#
############
""", floor="tdark", L={"X": "airlock=Ejection lock", "c": "leadcrate", "d": "cask"})

# The east side has none either: a pipe gallery joins the grid, water and waste rooms.
GALLERY = Tmpl("Utility Gallery", """
#=G=#
#h,w#
#b,p#
#b,x#
#b,.#
+.,.+
#u,.#
#b,.#
#b,.#
#b,.#
#u,.+
#b,.#
#.,e#
+.,e#
#.,.#
#l,.+
#=G=#
""", floor="plate", door="gdoor", L={"h": "heatex", "b": "bpipe:1", "x": "reel", "u": "coolpump", "e": "bench:8"})

SECTIONS = {
    "yellow": ("Atmospherics", "Life Support", "Turbine Hall", "Coolant Loop", "Chief Engineer", "Engineering Workshop", "Power Storage",
               "Engineering Lockers", "Tech Storage", "Engineering Storage", "Electrical Substation", "Grid Control", "Station-keeping",
               "Auxiliary Power", "Utility Gallery", "Waste Processing", "Water Treatment", "Disposals", "Waste Ejection"),
    "red": ("Reactor Control Room", "Decontamination Lock", "Reactor Hall", "Fuel Salt Processing", "Drain Tank Room", "Thorium Fuel Store",
            "Hazmat and Fire Gear", "Health Physics", "Suit Storage"),
    "brown": ("Cargo Bay", "Cargo Office", "Mail Room", "Salvage and Mining Bay", "Warehouse", "Supply Desk", "Quartermaster", "Machine Shop"),
}


def build():
    L = Level(1, "Deck 1", "Deck 1 - Engineering and Supply", "level-1-deck-1-engineering-supply")
    deck_skeleton(L, "Engineering Hall", "Supply Hall", None, None, "Reactor Walk West", "Reactor Walk East",
                  floor="plate", floors={"Supply Hall": "concrete"}, south_from=25)
    L.strip(20, 61, "S", [ATMOS, LIFE, TURBINE, COOLANT, CHIEF, WORKSHOP, SMES, LOCKERS], end=92)
    L.strip(92, 61, "S", [tube(4), TECH], end=108)
    L.strip(20, 37, "N", [MINING], end=33)
    L.strip(33, 37, "N", [tube(4, south=True), WAREHOUSE, SUPPLY, QM, MACHINE, FUEL_STORE, HAZMAT, KEEPING, AUX, SUITS], end=108)
    L.strip(24, 57, "N", [FUEL_PROC, HEALTH], end=46)
    L.strip(24, 41, "S", [DRAIN, ENG_STORE], end=46)
    L.stamp(REACTOR, 52, 57)
    L.strip(82, 57, "N", [SUBSTATION, GRID], end=104)
    L.strip(82, 41, "S", [WASTE, WATER], end=104)
    L.strip(20, 61, "E", [CARGO_OFFICE, MAIL], end=50)
    L.strip(20, 50, "E", [TUBE_W], end=48)
    L.stamp(CARGO_BAY, 7, 57)
    L.strip(108, 61, "W", [DISPOSALS], end=50)
    L.strip(108, 50, "W", [TUBE_E, RADIATOR, EJECT], end=37)
    L.stamp(GALLERY, 104, 57)
    for x in (30, 64, 100):
        outrigger(L, x, True, 9)
        outrigger(L, x, False, 9)
    # The controllers of the array over the Turbine Hall, on its mast: the station's power before the reactor runs.
    mast = min(y for (x, y) in L.out if x == 64 and y > 60)
    for y in range(mast + 2, mast + 6):
        L.outside(64, y, "solarctl")
    dress_halls(L, "yellow", SECTIONS, mids={"Engineering Hall": "tdarker", "Supply Hall": "dark"},
                cycle=("crate", "bin", "v", "reel", "scrate", "wcooler", "plant", "o2tank"))
    L.finish(LINKS, START)
    return L
