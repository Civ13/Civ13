# Thorium Reactors

A thorium molten-salt reactor makes 300 kW of heat. Its fuel is dissolved in a molten fluoride salt that is pumped through a graphite core. This guide covers building and fuelling one, starting it from cold, reading its gauges, refuelling, shutting it down, emergencies and troubleshooting. For the other reactors see [Steam & Nuclear Power](Guide_to_Steam_and_Nuclear_Power.md).

## Building one

Research **Molten-Salt Reactors** (after Research Reactors).

- **Reactor** (120 steel). It is built empty: the drain tank holds no salt until you add fuel salt canisters.
- **Radiator panels** (20 aluminium each). Bolt them down right beside the vessel. Each sheds 80 kW. A steam generator beside the vessel works too.
- **Fuel.** Make fuel salt and thorium salt canisters at a fuel fabrication bench:

| Canister | Takes |
| --- | --- |
| Fuel salt | 4 measures of enriched uranium, 30 units of FLiBe salt, a steel sheet |
| Thorium salt | 30 units of FLiBe salt, 30 units of thorium fluoride, a steel sheet |

- **Salts.** Purify ores with an extraction kit: spodumene gives lithium, beryl gives beryllium, monazite sand gives thorium and fluorite gives fluorine. In a beaker, 2 lithium, 1 beryllium and 4 fluorine make 3 FLiBe salt, and 1 thorium with 4 fluorine makes 1 thorium fluoride. Pour them into the bench's salt pots from the beaker; each pot holds 120 units.
- Use up to 6 fuel salt canisters on the new reactor to fill its drain tank, then follow the cold start.

## How it works

- **The salt.** The fuel salt is FLiBe, a mix of lithium and beryllium fluorides, carrying uranium and thorium. It freezes below **459 C** and is meant to run near **650 C**, at about normal air pressure. If it freezes, nothing moves.
- **The fuel.** Fuel salt canisters carry low-enriched uranium, which keeps the chain reaction going. Thorium salt canisters add thorium. Thorium can't run the reactor on its own, but some of it turns into new fuel inside the salt. With thorium in the salt, the uranium lasts about a tenth longer.
- **Self-regulation.** Hot salt expands and the reactor loses power. Cooler salt gives more power. So the reactor settles at the temperature where its heat output matches the heat being carried away. The control rods trim power and shut the reactor down.
- **The heat path.** Heat leaves the core through the coolant-salt loop, which only runs while the coolant pump is on. It goes to the steam generators or radiator panels that stand right next to the vessel. The colder the salt, the less heat the exchanger can pass, so a cold core heats up until heat out matches heat in.
- **The drain tank.** Under the core is a drain tank, shaped so the salt can't stay critical in it. A plug of frozen salt in the drain line holds the salt up in the core. A fan keeps that plug frozen.
- **Grid power.** The coolant pump, the trace heaters, the plug fan and the helium sparge all run on grid power. Cable the reactor to the grid.

## Controls

Click the reactor to open its controls. Examine it to read its state.

| Control | What it does |
| --- | --- |
| Rods in 10 / Rods out 10 | Moves the control rods. The rods can't be drawn while the salt is at 720 C or hotter. |
| Scram | Drops every rod in at once. |
| Fill core | Pumps the salt from the drain tank up into the core. This takes a minute. It needs molten salt, a frozen plug and grid power. |
| Thaw freeze plug | Stops the plug fan on purpose. The plug thaws in about four minutes and the salt drains. |
| Plug fan on / off | Keeps the freeze plug frozen, or lets it thaw. |
| Trace heaters on / off | Heats the salt up to 560 C whenever it is colder. The heaters stop by themselves at 560 C. |
| Coolant pump on / off | Carries heat from the core to the steam generators and radiator panels. |
| Sparge on / off | Bubbles helium through the salt and carries xenon off to the charcoal beds. |

## Gauges

| Gauge | Normal | Act when |
| --- | --- | --- |
| Salt temperature | 600 to 680 C running, 560 C standing by | Above 690 C (alarm sounds) or below 480 C |
| Salt | in core (running) or in drain tank (standing by) | It says frozen |
| Rods in | Whatever holds the power you want | - |
| Power | Up to 300 kW | It falls while the rods haven't moved: check temperature and xenon |
| Decay heat | Falls slowly after a shutdown | - |
| Heat carried away | About equal to power plus decay heat | Well below that: the coolant loop is failing |
| Freeze plug | frozen | thawing or open while you want the salt in the core |
| Xenon | 0% with the sparge on | Rising: turn the sparge on |
| Vessel wear | 0% | Any rise: the salt has been over 704 C |
| Fresh fuel | Above 20% | Below 20%: add fuel salt |
| Thorium | Any | 0%: add thorium salt to stretch the uranium |
| Grid power | on | off |

The key temperatures:

- **459 C:** the salt freezes.
- **560 C:** the trace heaters hold the salt here.
- **650 C:** the design running temperature.
- **690 C:** the alarm sounds.
- **704 C:** the vessel alloy's limit. Above this the vessel wears.
- **710 C:** the plug fan can no longer keep the plug frozen, so the plug starts to thaw.
- **720 C:** the rods drop in by themselves.

## Cold start

A reactor standing by has its salt molten at 560 C in the drain tank and its plug frozen: start at step 3. A new or frozen reactor starts at step 1.

1. **Power and heat.** Cable the reactor to the grid, then check that Grid power reads on. Turn on the trace heaters. Frozen salt takes about half an hour to warm past 459 C. Wait until Salt reads "in drain tank", not "frozen in tank".
2. **Freeze the plug.** Turn on the plug fan. An open plug takes about ten minutes to freeze solid again. Wait until Freeze plug reads frozen.
3. **Check the heat path.** At least one steam generator or radiator panel must stand right beside the vessel. A steam generator takes heat only while it is bolted down and holds water: fill it with water from an open container or pipe feedwater to it. Turn on the coolant pump and the sparge. Check that the rods are fully in (100%).
4. **Fill.** Choose Fill core. The salt reaches the core after a minute. Salt then reads "in core".
5. **Raise power.** Draw the rods 10% at a time. Watch Salt temperature and Heat carried away. The salt warms toward 650 C and settles where heat out matches heat in. With more heat sinks beside the vessel, it settles cooler at a higher power.
6. **Settle.** Leave the trace heaters on. They only work below 560 C, and they keep the salt from freezing if power drops.

## Running and refuelling

- **Fuel salt.** The core holds 6 fuel salt canisters. Each lasts about 30 days of full power. Mix one in by using it on the reactor while it runs, with the salt molten and in the core. When the core is full, adding a canister draws off the most spent one. If a spent fuel pool stands beside the vessel, the spent canister goes into it. Otherwise it drops on the floor.
- **Spent canisters.** A spent canister is hot and very radioactive. Keep it in the spent fuel pool for an hour, then move it to a lead safe or dry cask.
- **Thorium salt.** Mix thorium salt in the same way. The salt holds up to 4 canisters, each good for about 60 days of full power. While there is thorium in the salt, the uranium burns about a tenth slower.
- **Xenon.** Running without the sparge builds up xenon, which chokes the power by up to 30%. Turn the sparge on and the xenon clears in a few minutes.

## Shutting down

- **Normal shutdown.** Drive the rods all the way in, or press Scram. Keep the coolant pump on: decay heat keeps coming for a while after shutdown. Leave the salt in the core with the trace heaters on and the plug fan running.
- **Standing by in the drain tank.** To lay the reactor up, choose Thaw freeze plug. After about four minutes the salt drains into the drain tank, and the tank's own cooling takes the decay heat. Turn the plug fan back on so the plug freezes, and keep the trace heaters on so the salt stays molten.
- **Last-resort shutdown.** Draining always stops the reactor, whatever the rods are doing.

## Emergencies

### Salt overheating (alarm at 690 C)

1. Drive the rods in, or scram.
2. Check that the coolant pump is on, that Grid power reads on, and that the steam generators or radiator panels beside the vessel are working.
3. At 710 C the freeze plug starts to thaw, and about four minutes later the salt drains. That is the reactor protecting itself. Let it happen if you can't bring the temperature down.
4. Every second above 704 C wears the vessel. When Vessel wear reaches 100%, the vessel cracks.

### Power cut

With no grid power, the pumps, the heaters, the plug fan and the sparge all stop.

- The plug thaws in about four minutes and the salt drains into the drain tank. That stops the reactor.
- With no heaters, the salt cools slowly. Left for about an hour, it freezes solid.
- Restore power as soon as you can, then follow the cold start.

### Frozen salt

Salt below 459 C can't be pumped, drained or run. Turn on the grid power and the trace heaters, then wait until the salt is molten again. Frozen salt in the core stays in the core until it thaws.

### Cracked vessel

If the vessel wears through, it cracks. Fuel salt spills into the drip pan and freezes where it lands, and fission gas escapes. Nothing burns or explodes, but the area is very radioactive.

- Leave the room and keep people out.
- The reactor is ruined. Seal it under 20 concrete sheets.
- Keep away from the frozen spilled salt around it.

## Troubleshooting

| Problem | Likely cause | Fix |
| --- | --- | --- |
| "The drain tank holds no salt." | A new reactor with no fuel | Use fuel salt canisters on it |
| "The fill pump needs grid power." | No grid power | Cable the reactor and power the grid |
| "The salt in the drain tank is frozen." | Salt below 459 C | Trace heaters on, then wait |
| "The freeze plug is not frozen yet." | Plug fan off or only just turned on | Plug fan on, then wait about ten minutes |
| Power stays low with the rods out | Salt running hot, too little heat carried away, xenon, or spent fuel | Add steam generators or radiator panels, turn the sparge on, add fuel salt |
| Heat carried away is 0 | Coolant pump off, no grid power, no heat sink beside the vessel, or the steam generators are dry | Pump on, check power, place a steam generator or radiator panel against the vessel, fill the steam generators with water |
| Salt drained by itself | Plug fan stopped, a power cut, or salt over 710 C | Find the cause, freeze the plug, then refill |
| Radiator panel sheds less heat | It is damaged | Weld it until it reads its full rating |
| Can't mix in fuel or thorium | Salt drained or frozen | Get the salt molten and into the core first. A drain tank with room still takes fuel salt, but never thorium |

## Hazards

- The fuel salt is far too radioactive to handle. Fuel and thorium go in by sealed canister only.
- The reactor makes no item you can separate uranium-233 from. Nothing is reprocessed on board.
