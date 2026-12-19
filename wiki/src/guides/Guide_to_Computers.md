# Computers

A **minicomputer** is a cabinet computer from the 1960s. On its own it is an empty case: the parts you fit inside decide what it can do. With a processor and a tape drive it runs **Unga OS**, a command-line system with a **Files** program for writing, reading, printing and copying text files.

Linked by data cable, computers form **networks** with mail, chat, bulletin boards, web sites, markets and registries. Later ages add desktops and laptops, wireless, smartphone apps, modems over telephone lines, satellite links and mail to other lands.

## Getting one

- Research **Electronic Computing** on your faction's [tech tree](Guide_to_Research.md). It needs Automation and Electricity, and Digital Computing now comes after it.
- Craft the parts from electronics in the electronics section of the crafting menu. Electronic circuits are made from copper; see [Crafting](Guide_to_Crafting.md).

| Part | Electronics | What it does |
| --- | --- | --- |
| Minicomputer | 8 | The case. One processor, one storage, one diskette drive and two expansion slots. |
| Transistor logic board | 3 | Processor. Needed to start the computer. |
| Tape drive | 2 | Storage, 16 KB. Needed for Files. |
| Diskette drive | 2 | Reads and writes data diskettes. |
| Data diskette | 1 | Removable storage, 4 KB. |
| Line printer | 4 | Prints files on paper (expansion slot). |

Later research brings faster parts that fit the same case: the **microprocessor**, **hard drive** (64 KB) and **multicore processor** with Digital Computing, and the **solid-state drive** (256 KB) with Consumer Electronics.

## Setting it up

1. Place the minicomputer. Use a wrench to fasten or unfasten it.
2. Open the case with a screwdriver, then use each part on the computer to fit it. A full slot refuses another part. Close the case with the screwdriver again.
3. Drag a powered electrical cable onto the computer. It draws 3 power while it is on; see [Power & Batteries](Guide_to_Power.md).
4. Click the computer to start it. If something is missing, it tells you what, such as "It has no processor."

The window opens on the command line. Click a command or type one: `RUN FILES`, `HARDWARE`, `HELP`, `HOME` or `OFF`.

## Files

- **New file** opens an empty editor. Type, give the file a name and press **Save**. Names are up to 24 characters and must be unique on the drive. A file holds up to 2,500 characters.
- **Open**, edit and save a file to change it, or **Delete** it.
- Each KB of storage holds 1,000 characters of names and text. A drive that is full refuses new files.
- **Print** a file onto a sheet of paper. Load the printer first by using blank paper sheets on the computer (up to 20).
- **Diskettes:** use a data diskette on the computer to put it in the diskette drive. Copy files to it or from it, then **Eject** it to carry the files to another computer.

## Parts and theft

Parts are ordinary items. With the case open, the **Hardware** tab can remove any part, and pulling the processor or drive out shuts the computer down. Files live on the drive or diskette itself, so whoever takes the drive takes the files. Computers, their parts, files, diskettes and loaded paper are kept across server saves.

## Networks

Computers that stand on the same run of **data cable** share a network. Lay and shape the cable as described in [Data cables](Guide_to_Communications.md#data-cables); land and sealed cable both work, and from Digital Computing a **fibre data cable** reel (100 segments, from glass) is handy for long runs on dry ground.

| Part | Electronics | Research | What it does |
| --- | --- | --- | --- |
| Network interface card | 2 | Electronic Computing | Fits the network slot and joins the cable under the computer. |
| Network switch | 4 | Electronic Computing | Powered box on the cable: 8 more computers may share the network. |
| Video terminal | 4 | Electronic Computing | A screen and keyboard that borrows a host computer's processor and drive. |
| Modem | 3 | Electronic Computing | Links two networks over a telephone line (see below). |

- **Copper data cable fades** over a long run. A network with more than 100 copper segments needs a powered network switch or router somewhere on it to boost the signal; without one its machines stop answering. Fibre cable never fades, so long runs are best laid in fibre.
- Two computers can share bare cable. A third or more needs a **powered network switch** on the cable; each switch adds 8 ports.
- Each network card has a **hostname**, such as HOST123. Rename it in the **Network** program. The program also lists the machines on the network and lets this computer **host services** for everyone: a mail server, chat server, bulletin board or terminal host (and on 2013 computers a registry, web site or market). A server needs a storage drive, and its records live on that drive.
- Hosting a chat server, bulletin board, web site or market needs a Discord-verified account.

### Network programs

- **Mail:** send mail to a machine's hostname. Write `HOST@SERVER` to use a particular mail server, or just `HOST` for the first one on the network. Whoever sits at a machine reads its mail.
- **Chat:** a live room on a chat server. It keeps the last 50 lines and is not saved.
- **Board:** threads and posts on a bulletin board. The board's own computer can remove posts.
- **Factory:** reads the factory monitors standing on the network's cable.
- **Terminals:** a computer that hosts terminals seats four video terminals per processor tier. A terminal runs the host's programs and saves to the host's drive.

Each player can send one message every 2 seconds and post up to 30 times an hour.

## 2013 computers

**Digital Computing** brings the **desktop computer** and the **laptop** (6 electronics each), which run **Unga OS 94**, a desktop with windows and icons. Unga OS 94 needs at least a microprocessor.

- The **laptop** needs no wrench: it works wherever it is opened. **Alt-click** folds it into a carried item with its parts and files; use the folded laptop to open it again on your tile. A **laptop battery** (2 electronics) runs it for 100 actions away from cable power, and cable power refills it.
- A **network router** (5 electronics) joins two networks without merging them. Stand it on one network's cable facing the other's: a screwdriver turns it, a wrench fastens it, and it needs power. Use it to set a filter of up to 16 hostnames; with a filter, only those machines can talk across it. One search crosses at most 8 networks.

- A **backbone router** (8 electronics, Digital Networks) carries a private **tunnel** across a shared fibre trunk. Stand it on your network's cable facing the trunk's **fibre** cable, power it, and **Alt-click** it to set a tunnel label of up to 12 letters. Networks behind backbone routers with the same label on the same trunk reach each other, and nothing else on the trunk can see them, so several groups can share one trunk. Its hostname filter works as on a router. Whoever holds the trunk can cut a tunnel by unfastening its router.

2013 computers add these programs:

- **Directory:** every machine and service you can reach, across routers too.
- **Browser:** reads web sites. A site is the host's own drive files whose names start with `WWW-`, written in Files; `WWW-INDEX` is the front page.
- **Market:** players' own listings (title, price and details), up to 40 per market. The seller or the market's computer can take a listing down.
- **Registry:** books of permits, plates, deeds, warrants or anything the clerk names. Only the registry's own computer writes entries; everyone it reaches can read and search them.

## Wireless and phones

- A **wireless network card** (2 electronics, Digital Computing) joins a network without cable. It needs a **wireless access point** (4 electronics): stand one on the network's data cable and power it. It reaches about 7 tiles and serves up to 8 wireless computers.
- Wireless signal weakens with distance and with what is in the way. Wooden walls, doors and windows cost a little, stone and brick more, metal walls the most. Each storey floor between you and the access point costs as much as a stone wall, and natural rock blocks it. The signal also bounces round corners and along corridors, losing a little at each turn, so a computer behind a wall may still connect by another way round. Examine a wireless computer, phone or access point to see how strong the signal is where you stand.
- A **mesh access point** (5 electronics, Digital Networks) reaches about 11 tiles and serves up to 16 computers. On data cable it works like any access point. Off cable it carries the network of a cabled mesh point it can hear, through up to 4 mesh points in a row, so a house can be covered with only one point on cable. Each one still needs power.
- A **cell tower** with data cable under it carries data for smartphones across its range.
- A **smartphone** has apps. **Alt-click** it, or use its **Phone Apps** action, while you hold it. It runs **Unga Mobile** with Files, Network, Directory, Mail, Chat, Board, Browser, Market, Registry and Smart Home. The status bar shows signal and battery. Each thing you do uses a little of the phone's battery; charge it from a battery as usual. Its files stay on the phone.
- **Smart Home** (on phones and 2013 computers) lists the smart hubs standing on network cable you can reach and sends them commands. The hub's own rules still decide who may switch what.

## Modems

A **modem** links two networks over a telephone line. Stand it on a network's data cable within two tiles of a utility pole and power it; each modem has its own four-digit number. Use it and dial another modem's number: if that modem's pole is on the same run of line, the call opens and the two networks reach each other until someone hangs up (use the modem again). A modem already on a call is busy. A call drops if either modem loses power or is unfastened, and on a server restart.

## Microwave links

A **microwave link dish** (6 electronics, Electronic Computing) joins two networks by line of sight. Stand it on a network's data cable and power it, then turn it with a screwdriver to face another dish. Two working dishes facing each other up to 60 tiles apart link their networks while the beam between them is clear.

- The dish sits on a short mast, so low clutter does not block it, but walls, buildings, hills and natural rock along the line do. A dish standing on an upper storey sees further over them.
- A **passive microwave reflector** (10 steel, Electronic Computing) bends a link round one obstacle. Face both dishes at the reflector; each needs a clear beam to it, and the two legs together must be within 60 tiles. It needs no power.
- Knocking down a dish or reflector, or losing power at either dish, drops the link at once.

## Mail to other lands

A **region uplink** (8 electronics, Digital Networks) sends mail to other lands. Stand it on a network's data cable beside a [long-range radio relay](Guide_to_Communications.md#long-range-radio-relay) that is on the air, and power it. Address mail as `HOST@SERVER/LAND`, using the other land's name. It goes out on the relay's key and is filed in that mail server if the other land has an uplink beside a relay with the same key. Replies come back the same way.

- Sending needs a Discord-verified account.
- A message holds up to 200 characters.
- Mail that finds no uplink, server or room at the other end is lost.

## Satellite data links

**Data relay satellites** carry networks across the land. Launch each one to its own ground station (see [Satellites](Guide_to_Space_Stations.md#satellites)); it then covers 50 tiles around that station.

- Two data relays pass data to each other when their coverage overlaps, so their ground stations must be no more than 100 tiles apart. Build a chain of them to span a long distance.
- A **satellite data dish** (6 electronics, Digital Networks) stands on a network's data cable and needs power. Under any data relay's coverage, it joins its network to every other dish the chain reaches.
- If a raider cuts a relay's link at its ground station, every path through that relay breaks until it is reacquired.
