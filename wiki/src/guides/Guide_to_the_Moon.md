# The Moon & Mars

The Moon is its own land in the region group: a grey, airless world under a black sky. From 1969 any party can map it with survey probes, fly a crew there in a lander, and settle in sealed habitats. Mars works the same way and opens in 2026.

Nothing walks, sails or flies there from Earth. The only way up is a rocket from a launch pad.

## When it opens

| World | Opens | Conditions |
| --- | --- | --- |
| The Moon | 1969 (Cold War) | No air, no weather, -100 C in the open, dark lava plains, craters with broken rims, a winding rille, ice in the shadowed craters of the south |
| Mars | 2026 (Digital Age) | Thin unbreathable air, -60 C, dust storms, a deep canyon, dry valleys, dunes, an ice cap in the north |

Your world has to reach the era first, and the research below needs a tier 7 research bench. A bench can't be upgraded past the current era. A flight home is never closed by the era.

## Research

Everything here is in the crafting menu's **spaceflight** section.

| Node (Industrial) | Unlocks |
| --- | --- |
| **Rocketry** (after Aviation & Rocketry) | Launch rail, survey probe, mission console |
| **Planetary Survey** (after Rocketry) | Advanced survey probe; sample analysis gives research notes |
| **Crewed Flight** (after Planetary Survey) | Launch pad, crewed lander, Kettle lander, bulk tank, transfer hose, lunar surface kit |
| **Sealed Habitats**, **Life Support**, **Pressure Suits** | Habitat modules, air machines and suits, see [Space Stations](Guide_to_Space_Stations.md) |
| **Off-world Mining**, **Surface Vehicles**, **Local Resources** | Regolith mining, ice melter, rovers, propellant plant |

## Rocket propellant

Every rocket burns **rocket propellant**, mixed from **2 parts hydrazine and 1 part nitric acid**. See [Chemistry](Guide_to_Chemistry.md) for the reagents.

| Craft | Propellant |
| --- | --- |
| Survey probe on a launch rail | 60 |
| Crewed lander, one way | 300 |
| Crewed lander with fuel kept for the flight home | 450 |

## Probe missions

A probe maps a world from the mission console without anyone leaving home.

1. Build a **mission console** (20 electronics) and a **launch rail** (30 electronics) within 7 tiles of it.
2. Load a **survey probe** (25 electronics) or an **advanced survey probe** (35 electronics) onto the rail and fill the rail with 60 units of rocket propellant.
3. Use the console. While no probe is flying it lists every rail in reach. Choose **Destination** to pick the Moon (or Mars), **Aim** to pick a landing cell, then **Launch**. An aimed probe lands on flat ground within 2 cells of the aim; with no aim it lands anywhere flat. You can also do all of this at the rail itself.
4. Drive the probe from the console. Moving costs battery: 1 on plains, 2 on crater floors and in channels (rilles on the Moon), 3 on ice, and ridges block the way. The battery slowly recharges while the mission runs. The probe must stay within relay range of its landing site.
5. **Photograph** new sites and **Sample** the ground. **Ascend** from the landing site to bring the samples home as items, then hand them to the console to turn them into research notes.

| Probe | Battery | Relay range | Samples | Sight |
| --- | --- | --- | --- | --- |
| Survey probe | 100 | 12 cells | 3 | 1 cell |
| Advanced survey probe | 160 | 18 cells | 5 | 2 cells; its relay never drops a command |

The console keeps a separate survey record for each world, and every probe landing site becomes a **surveyed landing site** for crewed flights.

A rocket built with a probe and enough stages to land on the Moon can also fly a one-way probe from a console within 7 tiles of it. That probe maps the Moon and marks its landing site, but it never ascends or brings samples home (see [Rockets](Guide_to_Rockets.md#lunar-probes)).

## Flying a crew there

1. Build a **launch pad** (40 steel) and use it. Choose **The Moon** (or Mars). The pad is ready at once, and you can use it again to change where it flies.
2. Build a **crewed lander** (60 electronics) beside the pad and fill it with rocket propellant: 300 units to get there, or 450 to keep enough for the ascent home.
3. Pack what you need. Each crew member flies with what they wear and carry. The lander's hold takes up to 20 items of space gear and building stacks (habitat kits, suit tanks, glass, plastic, electronics, ice). A **lunar surface kit** (40 steel) holds two pressure suits and helmets, four air tanks, a suit patch kit, a rover battery, and food and water for two people for three days.
4. Up to four people stand on the lander's tile and choose **Strap in**. One of them chooses **Launch** and picks a landing site.
5. A **surveyed site** (from a mission console within 7 tiles of the lander) is safe. **Anywhere flat** works without a survey, but half of those landings are rough and hurt everyone aboard.

The crew arrive inside a landed lander: a 3 x 3 sealed cabin with air, heat and power for three hours, and a bunk you can claim as your home bed. After that you need your own habitat modules, suits and life support, built the same way as on a [space station](Guide_to_Space_Stations.md).

## The Kettle lander

![A landed Kettle: a square hull with an orange hatch, a tank and a leg at each corner and solar leaves at the sides](../images/kettle_lander.png)

The **Kettle lander** (110 electronics) seats six and burns only **methalox**: 300 units to get there, or 450 to keep enough for the flight home. Build it, fill it and launch it like the plain lander. It needs five by five tiles to set down and comes down with its hull closed, so nobody has to put a suit on at once.

- **Hatch:** the orange door in the south side is the only way in or out. Stand right in front of it and use it. It warns you if your suit is not sealed. With a flat battery you crank it by hand, which takes longer.
- **Tanks:** one stands at each corner: 400 oxygen, 200 water, and two for methalox. The oxygen tank keeps the cabin supplied.
- **Systems:** use **Inspect lander** at the core to switch these on and off.

| System | What it does | Battery |
|---|---|---|
| Oxygen feed, scrubber, heater, lights | Keep the cabin fit to live in | 1 second for each second |
| Water cracker | Splits water into oxygen for the tank | Half as much again |
| Solar leaves | Unfold beside the hull and charge the battery by day | Charges |
| Fuel cell | Burns spare methalox, gives back a little water. It leaves the 150 units for the flight home | Charges |

A full battery runs the first four for three hours. **Charge a parked rover** in the same window charges an electric rover standing beside the hull.

A hull panel hit hard enough is holed and lets the air out. Seal it with a hull patch kit; the Kettle won't lift off with a hole in it. To fly home, the two methalox tanks need 150 units between them, and you can refill them on the ground.

## Moving oxygen, water and fuel

A **bulk tank** (25 steel) holds 600 units of one gas or liquid. The first thing you put in labels it, and **Label tank** changes the label when it is empty. Bolted down with a wrench, it fills from and feeds a pipe network. Containers fill and empty it with liquids, and suit air tanks refill from an oxygen tank.

A **transfer hose** (6 steel, or 6 plastic in a 3D printer) moves fluid between two things up to six tiles apart:

1. Use the hose on the tank to draw from.
2. Use it on what you want to fill. It moves ten units a second and stops when one is empty or the other full.
3. Pick the hose up to stop it early.

It fits bulk tanks, holding tanks, a lander's fuel tank, a landed lander's core, a sealed rover's cabin panel and a habitat module's core. It pulls loose if the rover drives off.

## Living there

- **Outside is deadly.** There is nothing to breathe and the cold is extreme. Wear a pressure suit, helmet and an air tank, and patch tears with a suit patch kit. See [Environments & Life Support](Guide_to_Environments_and_Life_Support.md) for breathing tanks, airlocks, life-support machines and personal dosimeters.
- **Hazards:** cold snaps, solar flares that irradiate anyone in the open, and meteorites that can hole a module (patch it). Mars also has dust storms; the Moon has none.
- **Ground:** both worlds have hills. Crater floors lie below the plains behind raised rims, and the Martian canyon is deep. Walk around a slope or climb it slowly; habitat modules and lander decks sit level on any ground.
- **Sunlight:** solar panels give nothing at night, so bring batteries. On Mars they also give a little less in winter; the Moon has no seasons.
- **Water:** sinks, wells and plain showers are dry. Melt ice from the ground in an **ice melter**, reclaim water with a **water recycler**, and pipe it to taps and showers.
- **Mining:** drills and a regolith rig bring up off-world ore and ice.
- **Rovers:** build sealed electric rovers in a rover assembly bay and charge them at a rover charger. Fuel engines need air and won't run here. The **Lodge rover** has a cabin for three, an oxygen tank that keeps it supplied, a water tank and a haul tank you can fill with anything a bulk tank holds. Its bed is outside the cabin, so wear a suit there. A **packed Lodge rover** (180 steel) travels in a lander's hold and unfolds on five by five clear tiles to your northeast.
- **Propellant:** a **propellant plant** cracks ice into rocket propellant, so a settlement can fuel its own landers.

## Coming home

A lander filled to 450 units keeps enough for one ascent. Otherwise build a launch pad and a new lander on the Moon and fill it there. A flight home from the Moon or Mars sets down beside a launch pad on the mainland, first one pointed at the world you left, then any other. If no pad has a clear tile beside it, you arrive at the mainland's arrival point.

Each landing wears a lander's legs and engine bell, a rough landing much more. Below 25 either keeps it from lifting off, so check **Inspect lander** before you go home. See [Vehicle Maintenance](Guide_to_Vehicle_Maintenance.md#landers).

## Landing party scenario (Sol Zero)

**Sol Zero** is a host-started Mars landing scenario (outside the standard map-vote list) where a crew of two to six flies a Kettle lander down from 600 metres and prints a sealed room on the surface.

- **Descent:** one crew member pilots the lander (setting sink rate with **Q** slower and **R** faster, and leaning with movement keys to steer sideways), while callers read altitude, fuel and terrain charts, mark a landing spot and lower the legs. A solo player gets both panels.
- **Touchdown:** landings are graded **soft**, **firm**, **hard** (a buckled leg and scattered cargo) or **crash** (three breached hull panels with patch kits nearby); no landing kills the crew. Once down, the real Kettle stands on the rusty Martian ground with the crew inside; cycle its airlock hatch to swing both doors open and walk straight through with pulled cargo.
- **The Loom:** a folding surface printer carried in the cargo. Unfold it toward you on clear ground; it melts regolith grit and metal into floor, wall, window, hatch, roof and air-unit pieces layer by layer. Set the pieces down by hand to close a room, then run its air unit to fill it with breathable air.
