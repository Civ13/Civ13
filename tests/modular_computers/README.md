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

Wired LAN checks (phase 3): two machines on bare data cable, addresses by
position, one cached network, hostnames, the verified gate for chat and board
servers, mail to a hostname (inbox, read flag, per-key two-second limit),
the switch rule for a third machine, chat scrollback (50 lines, sanitised),
board threads (20-thread cap, console-only removal, 30 posts an hour),
terminal seats borrowing a host's processor, drive and OS, the Factory
program finding a monitor on the cable, cutting the cable splitting the
network, and a save round trip of hostnames, hosted services, mail and board
records (chat is not saved). They do not cover
the window in a real client or graphical acceptance.
