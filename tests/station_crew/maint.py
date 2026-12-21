"""Maintenance levels A and B: their own storeys between the decks, reached by the Jefferies tubes."""
import copy

from station_kit import LINKS, START, TUBE_E, TUBE_W, Level, Tmpl, deck_skeleton, dress_tunnels, flip, mirror, tube

M = dict(floor="plate", door="fdoor")

# ---------------------------------------------------------------- small closets (door on the bottom row)
PIPES = Tmpl("Pipe Gallery", """
#########
#-------#
#vvv.ooo#
#,,,,,,,#
#c.'...i#
###+#####
""", L={"-": "bpipe:4", "v": "ballast", "o": "pump"}, **M)

CABLE = Tmpl("Cable Vault", """
#######
#abdab#
#,,,,,#
#r.'.e#
#r...c#
###+###
""", L={"a": "a9", "b": "a10", "d": "a11", "r": "rack,etoolbox", "e": "coil"}, **M)

TANKS = Tmpl("Water Tanks", """
########
#WWWWWW#
#------#
#,,,,,,#
#u.g..c#
#u..'.i#
##+#####
""", L={"W": "watertank", "-": "bpipe:4", "u": "pump", "g": "bilge"}, **M)

AHU = Tmpl("Air Handler", """
########
#AA.ddd#
#,,,,,F#
#f.f..F#
#.'...c#
#####+##
""", L={"A": "ahu", "d": "ventduct", "F": "fan", "f": "airfilter"}, **M)

JUNK = Tmpl("Junk Store", """
######
#jjcj#
#c..j#
#o.'c#
#r..k#
##+###
""", L={"o": "barrel", "k": "junk"}, **M)

SUB = Tmpl("Breaker Room", """
#######
#x.x.x#
#,,,,,#
#t....#
#t.aCm#
#..^.i#
###+###
""", top="terminal", L={"x": "a11", "t": "ctl", "m": "meter"}, **M)

WORK = Tmpl("Maintenance Workshop", """
#######
#rxr.w#
#,,,,w#
#a.'.l#
#a...l#
##+####
""", L={"r": "rack,toolbox", "x": "toolrack", "w": "workbench"}, **M)

NEST = Tmpl("Abandoned Bunk", """
######
#b.nl#
#'...#
#a<.w#
#p'.i#
###+##
""", chair="wchair", L={"b": "fieldbed"}, **M)

SCRUB = Tmpl("Scrubber Bank", """
#########
#sssssss#
#,,,,,,,#
#d.d.d.o#
#.'....c#
####+####
""", L={"s": "scrubber", "d": "ventduct", "o": "airtank"}, **M)

BATT = Tmpl("Backup Batteries", """
#######
#sssss#
#,,,,,#
#.xX.g#
#.'..c#
###+###
""", L={"s": "smes_full", "x": "inverter", "X": "xfmr", "g": "genset"}, **M)

DATA = Tmpl("Data Trunk", """
######
#s.rr#
#s...#
#b..w#
#b'.C#
##+###
""", top="terminal", L={"s": "server3", "r": "router", "b": "backbone", "w": "switch"}, **M)

STILL = Tmpl("Hidden Still", """
#######
#kkk.D#
#,,,,a#
#c.'.a#
#c..e.#
####+##
""", L={"k": "keg", "D": "distill", "a": "wtable,beermug", "e": "bench:4"}, **M)

FIRE = Tmpl("Fire Locker", """
#####
#RxR#
#.'.#
#h.c#
##+##
""", L={"R": "reel", "x": "rack,fireext", "h": "hydrant"}, **M)

# ---------------------------------------------------------------- deep rooms of the middle blocks (door on the top row)
GALLERY = Tmpl("Coolant Header Gallery", """
##+#########
#..'.....vv#
#-------.--#
#o.o.o.o...#
#,,,,,,,,,,#
#h.h.h.h.u.#
#-.--------#
#c.'....rri#
############
""", L={"-": "bpipe:4", "v": "ballast", "o": "salttank", "h": "heatex", "u": "coolpump", "r": "rack,toolbox"}, **M)

VAULT = Tmpl("Main Cable Vault", """
####+#######
#x.x.x.x.x.#
#,,,,,,,,,,#
#yyyy.yyyy.#
#..........#
#s.s.,.b.b.#
#,,,,,,,,,,#
#r.'..aCa.i#
############
""", top="terminal", L={"x": "a10", "y": "a9", "s": "server3", "b": "backbone", "r": "rack,etoolbox"}, **M)

PLANT = Tmpl("Air Plant", """
######+#####
#AA.AA.dd.F#
#,,,,,,,,,F#
#f.f.f.f...#
#'.....j..c#
#TT.TT.o.oo#
#-----.----#
#c...'...ri#
############
""", L={"A": "ahu", "d": "ventduct", "F": "fan", "f": "airfilter", "T": "airtank", "o": "o2tank", "-": "bpipe:4",
        "r": "rack,toolbox"}, **M)

STORES = Tmpl("Stores and Bunkroom", """
###+########
#jj..'#b.nl#
#j....+....#
#c.kk.#a<.w#
#,,,,,#p.'i#
#rr.rr######
#.....'..cc#
#o.o.jj..cc#
############
""", chair="wchair", L={"k": "junk", "b": "fieldbed", "o": "barrel"}, **M)

# ---------------------------------------------------------------- caps (door on the right column)
CAP1 = Tmpl("Hull Frame Bay", """
  ########
###cjjj.r#
#o.....'.+
#o.vv.,,.#
#-----.a.#
#cj.'..a.#
##########
""", L={"o": "airtank", "v": "ballast", "-": "bpipe:4"}, **M)

CAP2 = Tmpl("Suit Lockup", """
 #########
##ss.,.rr#
#x...,...+
#x.'.,.cc#
##u.u,.jj#
 #########
""", L={"s": "suitlocker", "r": "rack,rtoolbox", "x": "o2tank", "u": "v_emerg"}, **M)

CAP3 = Tmpl("Sump and Bilge", """
  ##########
###W.W.,.rr#
#jcc.'.,.j.#
#jvv...,.a.+
##-----,.a.#
 #oo...,...#
 #oo...,.cc#
##-----,.'.#
#cjj...,.u.+
#cgg...,.u.#
###j.'.,.ii#
  ##########
""", L={"W": "watertank", "v": "ballast", "-": "bpipe:4", "o": "bilge", "g": "pump", "u": "recycler",
        "r": "rack,toolbox"}, **M)

# ---------------------------------------------------------------- centres
PLUG = Tmpl("Reactor Plenum Gallery", """
####+###############+####
#u.c.vv.-------.vv.c.u.i#
#```````````````````````#
#o`%%%%%%%%%B%%%%%%%%%`o#
#.`%%%%%%%%%,%%%%%%%%%`.#
#v`%%%%%%%%%,%%%%%%%%%`v#
#.`%%%%%%%%%,%%%%%%%%%`.#
#o`%%%%%%d.d1d.d%%%%%%`o#
#.`%%%%%%.......%%%%%%`.#
#v`%%%%%%C.c.c.R%%%%%%`v#
#.`%%%%%%%%%%%%%%%%%%%`.#
#o`%%%%%%%%%%%%%%%%%%%`o#
#.`%%%%%%%%%%%%%%%%%%%`.#
#v`%%%%%%%%%%%%%%%%%%%`v#
#```````````````````````#
#i.u.c.vv.-------.vv.c.u#
####+###############+####
""", names={"1": "Control Rod Drive Room"}, top="reactorc",
    L={"u": "coolpump", "c": "leadcrate", "v": "ballast", "-": "bpipe:4", "o": "salttank", "d": "roddrive",
       "R": "reactorc"}, **M)

HUB = Tmpl("Ventilation Hub", """
####+#######+#######+####
#AA.1.AA#s.s2s.s#WWW3WWW#
#,,,,,,,#,,,,,,,#---.---#
#f.f.f.F#b.b.r.r#u.g.g.u#
#.....F.#.......#.......#
#dd.'.d.+..aC..'+..'.coo#
#dd...d.#...^...#....coo#
####+#######+#######+####
#,,,,,,,,,,,,,,,,,,,,,,,#
#F.F.dddd.F.F.dddd.F.F.c#
#.....d..d.....d..d.....#
#AA.A.d..d.AAA.d..d.A.AA#
#,,,,,,,,,,,,,,,,,,,,,,,#
#j.c.'.rr.4..tat.'.o.o.j#
#jj.c....'.....^....o.jj#
#,,,,,,,,,,,,,,,,,,,,,,,#
####+###############+####
""", top="terminal",
    names={"1": "Air Handler Room", "2": "Bridge Data Trunk", "3": "Water Reservoir", "4": "Ventilation Hub"},
    L={"A": "ahu", "f": "airfilter", "F": "fan", "d": "ventduct", "s": "server3", "b": "backbone", "r": "router",
       "W": "watertank", "-": "bpipe:4", "u": "pump", "g": "bilge", "o": "o2tank"}, **M)


class Namer:
    """Gives every reused closet its own numbered name, so areas stay one per room."""

    def __init__(self):
        self.count = {}

    def __call__(self, t, name=None):
        base = name or t.name
        self.count[base] = self.count.get(base, 0) + 1
        c = copy.copy(t)
        c.name = f"{base} {self.count[base]}"
        return c


def _level(z, short, title, slug, centre, north, north2, south1, south, inner, note):
    L = Level(z, short, title, slug, deck=False)
    deck_skeleton(L, "North Tunnel", "South Tunnel", "West Tunnel", "East Tunnel", "Cross Tunnel West", "Cross Tunnel East",
                  floor="plate")
    nm = Namer()
    L.strip(20, 61, "S", [nm(t) for t in north], end=92)
    L.strip(92, 61, "S", [tube(4)] + [nm(mirror(t)) for t in north2], end=108)
    L.strip(20, 37, "N", [nm(flip(t)) for t in south1], end=33)
    L.strip(33, 37, "N", [tube(4, south=True)] + [nm(flip(t)) for t in south], end=108)
    (wn, ws, en, es) = inner
    L.strip(24, 57, "N", [nm(t, n) for t, n in wn], end=46)
    L.strip(24, 41, "S", [nm(flip(t), n) for t, n in ws], end=46)
    L.strip(82, 57, "N", [nm(mirror(t), n) for t, n in en], end=104)
    L.strip(82, 41, "S", [nm(flip(mirror(t)), n) for t, n in es], end=104)
    L.stamp(centre, 52, 57)
    L.strip(20, 61, "E", [nm(CAP1), nm(CAP2)], end=50)
    L.strip(20, 50, "E", [TUBE_W, nm(CAP3)], end=37)
    L.strip(108, 61, "W", [nm(mirror(CAP3))], end=50)
    L.strip(108, 50, "W", [TUBE_E, nm(mirror(CAP2)), nm(mirror(CAP1))], end=37)
    dress_tunnels(L)
    if note:
        L.notes.append(note)
    L.finish(LINKS, START)
    return L


def build_a():
    return _level(
        2, "Maint A", "Maintenance level A (between Deck 1 and Deck 2)", "level-2-maintenance-a", PLUG,
        [PIPES, CABLE, AHU, JUNK, SUB, WORK, NEST, SCRUB, BATT, DATA, STILL, FIRE], [TANKS, CABLE],
        [TANKS, SUB], [FIRE, SCRUB, DATA, WORK, PIPES, JUNK, BATT, AHU, NEST, CABLE, STILL, CABLE],
        ([(GALLERY, "Coolant Header Gallery"), (VAULT, "Main Cable Vault")],
         [(PLANT, "Air Plant"), (STORES, "Stores and Bunkroom")],
         [(VAULT, "Cable Vault East"), (STORES, "Salvage Stores")],
         [(GALLERY, "Coolant Return Gallery"), (PLANT, "Water and Air Plant")]),
        ("Reactor shield plug (solid)", 55, 44, 73, 54))


def build_b():
    return _level(
        4, "Maint B", "Maintenance level B (between Deck 2 and Deck 3)", "level-4-maintenance-b", HUB,
        [SCRUB, DATA, STILL, PIPES, NEST, BATT, JUNK, AHU, WORK, FIRE, CABLE, SUB], [SUB, TANKS],
        [AHU, CABLE], [CABLE, NEST, AHU, STILL, FIRE, PIPES, SUB, JUNK, SCRUB, WORK, DATA, BATT],
        ([(PLANT, "Air Plant"), (STORES, "Forgotten Stores")],
         [(VAULT, "Data Vault"), (GALLERY, "Chilled Water Gallery")],
         [(GALLERY, "Hot Water Gallery"), (PLANT, "Scrubber Plant")],
         [(STORES, "Lost Property Store"), (VAULT, "Signal Vault")]),
        None)
