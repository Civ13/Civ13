# Electrical Grids

A cable grid is more than one number. Each grid carries **direct current (DC)** or **alternating current (AC)** at a **voltage**: low (LV), medium (MV) or high (HV). Cables have a rating they must not exceed. AC grids have a frequency. Converters and transformers join grids of different kinds. This guide builds on [Power & Batteries](Guide_to_Power.md), which covers batteries, generators, laying cable, outlets and poles.

Examine any cable to read its grid's current, voltage, line loss, rating, loading and, on AC, frequency. A [power meter](Guide_to_Power.md#transformers-outlets-poles-and-power-meters) shows the same as rows on its panel.

## AC and DC

| Feeds DC | Feeds AC |
| --- | --- |
| Batteries and cells, dynamos, wind chargers, waterwheel generators, photovoltaic panels | Turbo-alternators, hydroelectric and wind turbines, alternators |

An engine's generator is a dynamo (DC) unless you change it. With the engine off, right-click it and choose **Swap Generator (AC/DC)**. Examine an engine or generator to see what it gives.

Most machines run on either kind. The **electroplating bath**, **electrolysis tank** and **chlor-alkali brine cell** need DC. A **plug-in adapter** (Electricity, 1 copper) used on one of them lets it run on AC as well. It draws a tenth more power while it runs on the other kind, and stays fitted.

### Choosing AC or DC

| | AC | DC |
| --- | --- | --- |
| Distance | Steps up through transformers to medium and high voltage, which lose a hundredth and a ten-thousandth as much | Stays on low voltage until Power Electronics, but loses only seven tenths as much as AC on the same cable |
| Storage | Lead-acid batteries need an inverter or motor-generator set | Batteries, cells and solar panels feed it directly |
| Stability | Has a frequency that sags under overload, and grids must be in step to join | No frequency to keep |
| Machines | Everything that runs on either kind | Also electrolysis and electroplating |

AC wins for long lines from one big plant. DC suits a small battery or solar setup, a workshop with electrolysis, or, late on, an HVDC link for the longest runs.

When AC and DC sources share one grid, the grid takes the kind with more live output. The smaller side stands idle and is not used. Nothing is damaged, and examine says which sources are idle. A lead-acid accumulator stores DC: it does not charge or discharge on an AC grid. A lithium-ion bank works on either. When the generators of an AC grid stop, a discharging lithium-ion bank keeps it running on AC, so its transformers and AC machines still work.

All of these need **Electricity** research:

| Machine | Built from | What it does |
| --- | --- | --- |
| Alternator | 12 iron, a shaft, 2 bearings, a belt, 4 copper | The dynamo's AC sibling: turns a shaft drive into AC |
| Motor-generator set | 16 iron, 2 shafts, 4 bearings, 8 copper | Turns AC into DC or DC into AC (Alt-click while off to swap), 85%, up to 50 kW |
| Rotary converter | 20 iron, a shaft, 2 bearings, 10 copper | Turns AC into DC, 90%, up to 200 kW |

**Setting up a converter:** secure it with a wrench. Lay its **output** cable on its own tile and its **input** cable on the tile behind it, then switch it on. To turn it, right-click it and choose **Rotate Converter** while it is unfastened. It keeps the two cables apart, so they are two grids. A second cable run joining them makes one grid, and the converter stops. It passes on what the output grid asks for, taken from the input grid's spare supply, minus its losses. Examine it to see what it draws and gives, or why it has stopped.

## Voltage levels

Ordinary cable is **low voltage** (230 V). Machines only draw from low-voltage cable.

- **Medium-voltage cable** (Electricity, 3 copper for 10 pieces) carries power across a town at 11 kV.
- **High-voltage cable** (High Voltage Transmission, 4 aluminium for 10 pieces) carries power across the map at 132 kV.

Cables of different voltages never join, end to end or by overhead wire.

Every cable tile loses a little power, more as the grid's load rises: 0.2% per low-voltage copper tile at full load. Medium voltage loses a hundredth of that per tile, and high voltage a hundredth again. An idle grid loses nothing. Iron, aluminium and gold cable add their own loss on top (see [Cable of other metals](Guide_to_Power.md#cable-of-other-metals)).

Transformers work on AC only. Direct current cannot be transformed.

| Device | Research | Built from | Steps |
| --- | --- | --- | --- |
| Step-up transformer | Electricity | 25 iron, 12 copper, 6 steel | LV to MV, 98%, up to 500 kW |
| Substation transformer | High Voltage Transmission | 30 steel, 30 copper | HV to MV, 99%, up to 5 MW |
| Distribution transformer | Electricity | 10 iron | Placed on MV cable, it steps the power down for every machine within 5 tiles |

Set up the step-up and substation transformers like a converter: input behind, output under. Alt-click either one while it is off to reverse it. A step-up transformer then steps MV down to LV, and a substation steps a power station's MV up onto a high-voltage line. Outlets and wooden or concrete poles on MV cable feed nothing; use a distribution transformer.

### Poles and pylons

| Pole | Research | Built from | Longest wire | Height | Carries |
| --- | --- | --- | --- | --- | --- |
| Utility pole | Electricity | 6 wood | 8 tiles | up to 2 storeys | LV or MV |
| Concrete pole | Electricity | 4 concrete | 12 tiles | up to 3 storeys | LV or MV |
| Transmission pylon | High Voltage Transmission | 12 steel | 30 tiles | up to 4 storeys | HV only |

A wire between two different poles reaches only as far as the shorter of the two allows. Pylons are strung with high-voltage cable coil and feed no machines.

To change a pole's height, unfasten it, right-click it and choose **Set Pole Height**. Its wires hang at the top, and join poles whose tops are within one storey of each other. This lets a line run from the ground to a pole standing on a roof or an upper storey. Changing a height takes down any wire that no longer reaches.

## Ratings, fuses and breakers

Every cable can carry only so much: 500 kW on low voltage, 10 MW on medium and 500 MW on high, less for weaker metals (iron cable carries 85 kW). A grid is only as strong as its weakest cable. Examine a cable to see the rating and how loaded the grid is.

If a grid asks for more than its weakest cable carries and nothing protects it, that cable crackles and sparks. If the overload lasts five seconds, the cable burns through, and it can start a fire.

All three devices sit on a cable and cut it there when open. Secure one on a cable with a wrench. Each side of an open device is then its own grid.

| Device | Research | Built from | How it opens |
| --- | --- | --- | --- |
| Fuse box | Electricity | 2 iron | Blows when the grid draws past its rating (10 to 500 kW, Alt-click to choose). Use a piece of cable on a blown fuse to rewire it |
| Circuit breaker | Electricity | 6 steel | Trips past its setting (50 kW to 250 MW, Alt-click). Click it to close it again, or to open it by hand |
| Isolator switch | Electricity | 4 iron | Never trips. Click it to open or close the line, to make a section dead for work or split a grid |

When several devices on one grid would trip, only the one with the lowest setting opens.

Fuse boxes, breakers and isolators can be **fixed to a wall** beside their cable: hold a hammer, right-click the device and choose **Fix to Wall**. The device hangs on the wall and stays on its cable. It can only be seen from inside the room, and a wrench cannot unfasten it until it is taken down the same way. Once the cable feeding it is hidden under the floor, along the ceiling or in a chase in that wall, it hangs flush with no conduit down to the floor.

## Switches

Switches sit in a cable run like a fuse box and never trip. While a switch is off, everything fed through it goes dead: lights, outlets, pumps or machines. Secure one on a cable with a wrench, or fix it to a wall beside the cable. The [grid control panel](#power-electronics) lists and works them too.

| Switch | Research | Built from | How it works |
| --- | --- | --- | --- |
| Line switch | Electricity | 2 copper | Click it to switch on or off |
| Time switch | Electricity | 4 brass | On during the times of day set on its dial: Alt-click to pick them. As built it is on in the evening and at night |
| Daylight switch | Consumer Electronics | 3 copper | On from dusk until morning, for street lamps and yard lights |

Switching a time or daylight switch by hand holds it until the next change of the time of day. With no times set on its dial, a time switch stays as last switched. To work all the lights in one room without wiring, use a light switch instead (see [Light switches](Guide_to_Lighting.md#light-switches)).

## Power strips

A **power strip** (Electricity, 2 copper) plugs into a wall outlet, pole or distribution transformer within that point's reach. Set it down and secure it with a wrench. Machines on the tiles around it plug into it, and clicking it switches them all on or off at once. Switched off, those machines stay off rather than drawing from the outlet. A strip cannot plug into another strip. It can also plug into the sockets of a [portable generator](Guide_to_Power.md#portable-generators).

## AC frequency

An AC grid runs at about **50 Hz**, a little lower under heavy load, and every grid drifts a few hundredths of a hertz from the next. DC grids have no frequency.

When supply suddenly falls short, for example because an engine stops or a line is cut, the **spinning** machines on the grid carry the gap from their momentum. These are engines, turbines and alternators. For up to five seconds they hold a shortfall of up to a tenth of their output while the frequency sags. Machines already running keep their power, but new ones cannot start. After that, or at once for a bigger shortfall, ordinary machines are switched off first and [priority machines](Guide_to_Power.md#transformers-outlets-poles-and-power-meters) last. Transformers, rectifiers, inverters and batteries do not spin, so a grid fed only through them has no such reserve.

### Joining two AC grids

Closing a breaker or isolator between two live AC grids joins them, and they must be in step. A **synchroscope** (Electricity, 4 brass) shows when they are. Secure it with a wrench on the same tile as the breaker or isolator, then click or examine it. It shows both frequencies and how far apart the grids are. Close the switch while it reads **in step**, with the needle at twelve o'clock. Closing out of step trips the switch open again at once and wears the engines on both grids.

## High-voltage transmission

**High Voltage Transmission** research (after Electricity and Steelmaking) adds high-voltage cable, transmission pylons and substation transformers, all covered above. It also adds the **mercury-arc rectifier** (15 steel, 6 glass, 8 copper), which turns AC into DC at 95%, up to 2 MW, and only works one way.

A typical long line goes: a generator, a step-up transformer to MV, a substation (reversed) up to HV, pylons across the map, then a substation down to MV in the town, and distribution transformers for the machines.

High-voltage cable can also be laid on the ground as a buried run.

## Power electronics

**Power Electronics** research (after Electronic Computing and High Voltage Transmission) adds converters with no moving parts:

| Device | Built from | What it does |
| --- | --- | --- |
| Solid-state rectifier | 8 steel, 2 electronics, 6 copper | AC to DC, 97%, up to 1 MW |
| Inverter | 6 steel, 3 electronics, 4 copper | DC to AC, 95%, up to 500 kW. Lets batteries, solar panels or a DC line feed an AC grid |
| HVDC converter station | 40 steel, 10 electronics, 40 copper | High-voltage AC to high-voltage DC, 98.5%, up to 50 MW. Alt-click while off to receive instead |
| Subsea HVDC cable | 6 copper for 10 pieces | Armoured high-voltage cable for the seabed |
| Grid control panel | 8 steel, 4 electronics, 2 glass | A control-room display for one grid |

Set these up like the converters above. Two HVDC stations, one sending and one receiving, with a high-voltage line between them, join two AC grids that do not need to be in step. The line can cross water on subsea HVDC cable.

The **grid control panel** is secured on a cable with a wrench; click it to open its display. It shows the grid's current, voltage, frequency, supply and demand against its rating, line loss and warnings. It lists every fuse, breaker and isolator on or at the edge of the grid, with a synchroscope reading for open ones, and every converter feeding or drawing from it. Use it to open or close breakers and isolators from the control room. Closing still needs the grids to be in step.

## Wireless power

There is no power broadcast through the air, only two short, aimed forms.

The **inductive charging pad** (Consumer Electronics, 4 copper and 2 electronics) charges batteries without a plug:

1. Secure it on a powered cable with a wrench.
2. Lay power cells or a laptop on it, or park an electric rover over it.
3. Click it with an empty hand, or click it with an item, which lays the item on the pad.

It draws 5 kW, delivers nine tenths of it, and stops by itself once everything on it is full.

The **microwave power transmitter** and **rectenna** (Orbital Flight) beam power from one grid to another. The transmitter takes 12 aluminium, 8 electronics and 10 copper; the rectenna takes 10 aluminium, 6 electronics and 8 copper.

- Secure the transmitter on a cable on the sending grid. A screwdriver turns it.
- Secure the rectenna on a cable on the receiving grid, facing back at it. Turn it with **Rotate Converter** while it is unfastened.
- Switch the rectenna on.
- The two must be on the same level, within 60 tiles, with nothing in between. Walls, rock and hills block the beam.

The rectenna turns the beam into DC, up to 500 kW. It delivers 85% when the two are close, falling to 40% at 60 tiles, so it suits crossing a gap, a valley or water rather than replacing a line. Anyone who walks into the beam is burnt, and the beam stops until they leave it.

## Troubleshooting

- **A machine says the grid carries the wrong current:** it needs DC (or AC). Fit a plug-in adapter to it, feed it through a converter, or swap the engine's generator.
- **Machines beside a power strip have no power:** check that the strip is switched on and that a wall outlet on a live cable is in reach of it.
- **Batteries idle on an AC grid:** lead-acid accumulators are DC. Put them on a DC grid, and feed an AC grid from them through an inverter or motor-generator set.
- **A converter or transformer does nothing:** examine it. It names the problem: switched off, no input cable behind it, input and output on one grid, wrong current, or the wrong voltage on one side.
- **A machine beside MV or HV cable has no power:** machines draw only from low voltage. Use a distribution transformer on MV, or a substation first on HV.
- **A cable burnt out:** the grid drew more than its weakest cable carries. Lay heavier cable, split the load, or add a fuse or breaker below that cable's rating.
- **A breaker keeps tripping when closed:** the grids on either side are out of step. Use a synchroscope.
- **An overhead wire will not string:** check the distance, that both poles carry the same voltage (pylons carry only HV), and that their heights are within a storey.
- **The rectenna finds no transmitter:** check that both face each other, are within 60 tiles on one level, and that nothing blocks the line between them.
