"""Deck 2 - Main deck: security, civic rooms, bar and kitchen, medical, science, prison."""
from station_kit import LINKS, START, TUBE_E, Level, Tmpl, deck_skeleton, dress_halls, outrigger, tube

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
#.tCt.....K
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
#e.p..aC.f#
#e..,..^..+
#l,,,,,.wi#
##=+==S####
""", floor="dark", sign="s_sec",
    L={"b": "padded", "o": "toilet:4", "y": "sink:8", "e": "bench:4", "n": "nightstand",
       "X": "door=cell1", "Y": "door=cell2", "Z": "door=cell3",
       "u": "grid:2,grid:4,timer1", "v": "grid:2,grid:4,timer2", "q": "grid:2,grid:4,timer3",
       "m": "grid:2,grid:4,camera"})

DETECTIVE = Tmpl("Detective's Office", """
#######
#fkkkd#
#o.v..+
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
    rugs=[("green", 2, 2, 6, 5)], L={"x": "sofa_l", "y": "sofa_r"})

CHAPEL = Tmpl("Chapel", """
  ##==##
###.zz.###
#p......p#
#.EW..EW.#
#.EW..EW.#
#.EW..EW.#
#.EW..EW.#
#x......k#
#i..,,..k#
####GG#S##
""", floor="fwood", sign="paint5", rugs=[("red", 4, 2, 5, 7), ("red", 3, 1, 6, 1)],
    L={"z": "altar", "E": "pew_l:1", "W": "pew_r:1", "x": "piano"})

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
K......K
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
#:i:#:i:#
#:::#:::#
#D#D#D#D#
#:#:#:#:#
#o#o#o#o#
#########
""", floor="marble", f2="mgrid", sign="s_wc", L={"y": "sink", "o": "toilet", "D": "door=pdoor"})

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
#,,,,,,,,...+
#h.tatatxx.r#
#h,,,,,,,..r#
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
#.>tt<.#
#.>tt<.#
#......+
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
#b,#,,,,#
#i,#ltt.#
#.,+...e#
#s,#ltt.#
#s,#xx..#
#c,#p..m#
##+###+S#
""", floor="tdark", sign="poster2", top="box",
    L={"w": "watertank", "b": "rack,bucket", "s": "shelf,fireext", "W": "washer", "d": "linen", "l": "laundry", "x": "clothes"})

# ---------------------------------------------------------------- south strip (doors on the top row)
PARAMEDIC = Tmpl("Paramedic Bay", """
###=G=S#######
#ll..w..,xxxs#
#..!!!!.,...s#
X..RR!RR,oo..#
#..!!!!.,....#
X..RR!RR,.tat#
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
#.:::::.+
#s:zOu:.#
#.:::::.#
#,,,,,,,#
#B|.r.|B#
#n|.r.|n#
#==###==#
""", floor="white", f2="mgrid", sign="s_anatomy",
    L={"s": "shelf,surgkit", "x": "xray", "d": "dialysis", "y": "sink:8", "z": "iv", "O": "optable", "u": "ventilator",
       "B": "medbed", "|": "divider", "r": "rtable,surgkit"})

PHARMACY = Tmpl("Pharmacy", """
#==S+###
#tCt.ai#
#..^...#
#,,,,,,+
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
#......+
#xy.t.k#
#==##==#
""", floor="white", sign="s_plaque", rugs=[("teal", 1, 1, 5, 4)],
    L={"x": "sofa_l", "y": "sofa_r", "o": "safe"})

WARD = Tmpl("Patient Ward", """
###==+S####
#.........#
#B|B|.|B|B#
#n|n|.|n|n#
#,,,,,,,,,+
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
#^^...,.K
#,,,,,,C#
#B|B|.sh#
#==#==###
""", floor="white", sign="s_rad", door="sdoor", top="lbeaker",
    L={"y": "sink:8", "z": "micro", "u": "centrifuge", "B": "medbed", "|": "divider", "s": "shelf,beaker", "h": "chem"})

CRYO = Tmpl("Cryogenics and Genetics", """
##=+=S###
#i..,.ff#
#ch.,.aC#
#ch.,..^#
#.h.,.hc#
#,,,,,,,#
#g_.u.xx#
#==###==#
""", floor="white", sign="s_med", L={"c": "cryo", "h": "hatchw", "g": "genelab", "u": "scanner", "x": "dna"})

# ---------------------------------------------------------------- east middle block
RND = Tmpl("Research and Development", """
#=+==S######
#......,ffi#
#.tat.w,...#
#.^.^..,rxr#
#,,,,,,,,,,+
#Pu.zF.,A.d#
#p.....,^.^#
#ksk.CaC...#
##########K#
""", floor="hab", sign="s_periodic", top="lab",
    L={"P": "printer3d", "u": "resin", "z": "zerog", "F": "fabricator", "r": "rack,box", "x": "parts",
       "d": "rdesk", "s": "shelf,beaker", "A": "analyser"})

RD_OFFICE = Tmpl("Research Director", """
##+=S##
#....f#
#.aC..#
#..^.o#
#..p..#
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
#,,,,K
#b..r#
#b..r#
#,,,,#
#wC.t#
######
""", floor="tdarker", sign="s_shock", door="sdoor", top="terminal",
    L={"s": "server", "u": "server2", "b": "backbone", "r": "router", "w": "switch", "t": "uplink"})

XENO = Tmpl("Xenobiology", """
############
#TT:#i.aCa.#
#:::+...^..#
#===#,,,,,,#
#o::+.tzt.u#
#oo:#.^.d..K
#===#,,,,,,#
#oo:+..s.hl#
######=K=S##
""", floor="hab", f2="grass", sign="s_rad", door="sdoor", top="lab",
    L={"T": "~grass,terrarium", "o": "~grass,specimen", "z": "table,micro", "u": "centrifuge", "s": "shelf,beaker", "h": "chem", "d": "rdesk"})

CHEM = Tmpl("Chemistry and Materials Lab", """
############
#hh.DuD.kkk#
#,,,,,,,,,,#
#b.tat..x.y#
#b.^.^..x..#
#,,,,,,,,,,K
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
   #....^..=
   #,,,,,,,K
   #D.e.e.p=
   #i.,,,.m#
   #########
""", floor="dark", door="sdoor", L={"D": "detector", "e": "bench:1"})

VISITING = Tmpl("Visiting Room", """
############
#e,>t=t<,pf#
#e,>t=t<,..K
#.,>t=t<,.e#
#..mw#pi..e#
##+#########
""", floor="dark", door="cdoor", sign=None, L={"e": "bench:8", "m": "locker"})

# The tube closet between the visiting room and the prison, with the prisoners' passage beside it.
PRISON_TUBE = Tmpl("Jefferies tube closet", """
##+#########
##1######..H
##+#########
""", floor="plate", door="cdoor", label=False, names={"1": "Prisoners' Passage"}, L={"1": ""})

# The old Arrivals Dock: everyone rides the station shuttle to Deck 3, so this dock
# takes prison transports. Four cells round a yard, a glazed sally port on the dock side.
PRISON = Tmpl("Prison Wing", """
 ###+#########
##!,.#bon#bon#
X.!,.#..l#..l#
##!,.##D###E##
 #.,=..,u,,,v#
 #e,J.MM>tt<.=
 #e,=.MM>tt<.K
 #.,=..,x,,,z#
##!,.##F###G##
X.!,.#..l#..l#
##!,.#bon#bon#
 #############
""", floor="dark", door="sdoor", sign="s_sec",
    L={"X": "airlock=Prison transport dock", "b": "padded", "o": "toilet", "l": "footlocker", "e": "bench:4", "M": "mat",
       "D": "door=cell4", "E": "door=cell5", "F": "door=cell6", "G": "door=cell7",
       "u": "grid:2,grid:4,timer4", "v": "grid:2,grid:4,timer5", "x": "grid:2,grid:4,timer6", "z": "grid:2,grid:4,timer7"})

# Deck 2's ring is closed on both sides: security keeps the strip west of its offices
# behind its own doors, science the strip east of its labs.
SEC_WING = Tmpl("Security Wing", """
#=K=#
#l,d#
#l,.=
#.,.=
K.,.K
#.,e#
#p,e#
#g,.#
H.,.#
#.,w#
#e,.#
#e,l#
#.,l#
#.,l#
=.,.#
K.,.#
#=K=#
""", floor="dark", door="sdoor", L={"d": "decklocker", "g": "gunrack", "e": "bench:4"})

# ---------------------------------------------------------------- east cap (doors on the left column)
PROBE_BAY = Tmpl("Probe Bay", """
#############
#l..!!!!!.cc##
#l..!!S_!!...X
G...!!__!!..##
#l..!!!!!.rc#
G..,,,,,,.tC#
=..rxr.ww.^.#
#d,,,,,ww.at#
#d.sss.,...^#
#d.sss.,rxr.#
#i.ee..,...p#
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
K..tat.z.cc##
#..^.^.,....X
#,,,,,,,..c##
#u.CaC.,xxx#
#iu.^.s,.lh#
############
""", floor="hab", door="sdoor", top="lab",
    L={"X": "airlock=Sample lock", "z": "zerog", "c": "leadcrate", "u": "micro", "x": "specimen", "h": "chem"})

SCI_WING = Tmpl("Science Wing", """
#=G=#
#d,.G
#x,.=
K.,.#
#.,p#
#e,k#
#e,k#
#w,.#
#.,.H
#s,.#
#s,.G
#p,.=
#.,.#
K.,l#
#.,l#
#d,.K
#=G=#
""", floor="hab", door="gdoor", L={"d": "display", "x": "specimen", "e": "bench:4", "s": "shelf,beaker"})

# Paramedics wheel patients straight through from the ambulance bay to treatment.
AMBULANCE = Tmpl("Jefferies tube closet", """
#H##
#..#
####
+1.+
####
####
####
""", floor="white", door="gdoor", label=False, names={"1": "Ambulance Passage"}, L={"1": ""})

SECTIONS = {
    "red": ("Armory", "Security Office", "Brig", "Detective's Office", "Head of Security", "Security Equipment", "Security Checkpoint",
            "Security Wing", "Courtroom"),
    "pale": ("Medical Break Room", "Medical Storage", "Paramedic Bay", "Treatment", "Medbay Lobby", "Surgery", "Pharmacy",
             "Chief Medical Officer", "Patient Ward", "Morgue", "Virology", "Cryogenics and Genetics"),
    "purple": ("Robotics", "Research and Development", "Research Director", "Server Room", "Xenobiology", "Chemistry and Materials Lab",
               "Science Wing", "Probe Bay", "Observatory", "Sample Lab"),
    "green": ("Bar", "Kitchen", "Hydroponics", "Custodial and Laundry", "Public Restrooms"),
    "blue": ("Library", "Chapel", "Head of Personnel", "Tool Storage"),
}


def build():
    L = Level(3, "Deck 2", "Deck 2 - Main deck", "level-3-deck-2-main")
    deck_skeleton(L, "Promenade North", "Medbay Hall", None, None, "Bar Walk West", "Bar Walk East",
                  floors={"Promenade North": "marble", "Medbay Hall": "white", "Bar Walk West": "weave", "Bar Walk East": "weave"})
    L.strip(20, 61, "S", [ARMORY, SEC_OFFICE, BRIG, DETECTIVE, COURT, LIBRARY, CHAPEL, HOP, TOOLS], end=92)
    L.strip(92, 61, "S", [tube(4), ROBOTICS], end=108)
    L.strip(20, 37, "N", [PARAMEDIC], end=33)
    L.strip(33, 37, "N", [AMBULANCE, TREATMENT, MED_LOBBY, SURGERY, PHARMACY, CMO, WARD, MORGUE, VIROLOGY, CRYO], end=108)
    L.strip(24, 57, "N", [HOS, SEC_EQUIP, RESTROOMS], end=46)
    L.strip(24, 41, "S", [MED_BREAK, MED_STORE, JANITOR], end=46)
    L.stamp(BAR, 52, 57)
    L.stamp(KITCHEN, 52, 47)
    L.stamp(HYDRO, 64, 47)
    L.strip(82, 57, "N", [RND, RD_OFFICE, SERVERS], end=104)
    L.strip(82, 41, "S", [XENO, CHEM], end=104)
    L.strip(20, 61, "E", [CHECKPOINT, VISITING], end=50)
    L.strip(20, 50, "E", [PRISON_TUBE, PRISON], end=37)
    L.stamp(SEC_WING, 20, 57)
    L.strip(108, 61, "W", [PROBE_BAY], end=50)
    L.strip(108, 50, "W", [TUBE_E, OBSERVATORY, SAMPLE_LAB], end=37)
    L.stamp(SCI_WING, 104, 57)
    L.outside(47, outrigger(L, 47, True, 5, None), "dish")
    L.outside(47, outrigger(L, 47, False, 5, None), "sat")
    dress_halls(L, "blue", SECTIONS, mids={"Promenade North": "ornate", "Medbay Hall": "mgrid"}, plain=("Bar Walk West", "Bar Walk East"),
                cycle=("plant", "bench", "v", "plant", "bin", "bench", "wcooler", "v"))
    L.finish(LINKS, START)
    return L
