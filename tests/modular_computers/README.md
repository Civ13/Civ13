# Modular computer regression

Run `python3 tests/modular_computers/run.py --byond-bin <pinned-bin>` on Linux
or Windows; it checks the compiler against `tools/byond/version.json`. The
runner compiles production sources without ordinary startup or maps, rejects
listening ports and uses unique temporary save storage.

Checks cover the Electronic Computing node and recipe gates, lazily built OS
and program definitions, slot limits and the closed case, capabilities from
modules, the Files program (new, save, rename rules, size and capacity caps,
delete), diskette copies both ways, printing to paper, power off, part
removal shutting the computer down, and a native save and reload of the
chassis, its parts, drive files, diskette and printer paper.

Region uplinks also work beside a ready interconnector station with no relay: mail goes out on the station's link key over the subsea data channel, mail arriving on that key is filed, another key is ignored and a station switched off carries nothing.

Wired LAN checks (phase 3): two machines on bare data cable, addresses by
position, one cached network, hostnames, the verified gate for chat and board
servers, mail to a hostname (inbox, read flag, per-key two-second limit),
the switch rule for a third machine, chat scrollback (50 lines, sanitised),
board threads (20-thread cap, console-only removal, 30 posts an hour),
terminal seats borrowing a host's processor, drive and OS, the Factory
program finding a monitor on the cable, cutting the cable splitting the
network, and a save round trip of hostnames, hosted services, mail and board
records (chat is not saved).

2013 checks (phase 4): the desktop's Unga OS 94 needing a microprocessor,
a router joining two networks without merging them and its hostname filter,
the Directory listing routed machines, browser pages from WWW- files only,
market listings by their seller, registry entries written only at the clerk's
console and found by book or search, mail across a router, laptop battery
use and recharge, folding and unfolding a laptop with its files, the circuit
Network Port reaching only ports on its own network, and a save round trip of
the router's facing and filter, registry and site files, a folded laptop and
the desktop. They do not cover
the window in a real client or graphical acceptance.

Wireless signal checks: the signal losing one a tile in the open, stone,
wood and metal walls costing by material, a laptop at the edge dropping
behind a wall, the signal bouncing round a lone wall but not a wall right
across, natural rock stopping it, a storey floor costing it, cell towers
clearing storeys above ground only, and the 2026 mesh access point (more
reach and clients, carrying a cabled mesh point's network through up to
four hops, the chain breaking when the middle point is unfastened).

Copper and backbone checks: a copper run past a hundred segments fading
without a repeater, a powered switch repeating it, fibre carrying the whole
run, and the 2026 backbone router (no tunnel carries nothing, labels cleaned
to capitals, networks behind the same tunnel on a fibre trunk reaching each
other, another tunnel and the trunk's own machines staying apart, the
router's filter applying to its tunnel, a router facing copper carrying
nothing, unfastening it cutting the tunnel, and a save round trip of the
tunnel label and facing).

Microwave link checks: dishes not facing each other staying apart, two
facing dishes with a clear line joining their networks, the masts clearing
a built wall, natural rock blocking the beam, a passive reflector both dishes
face bending the link round the rock, an unfastened reflector carrying
nothing, the range limit, and a save round trip of a dish's facing and link.
