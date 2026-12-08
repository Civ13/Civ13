# Mechanical Power

Treadwheels, horse gins, mill wheels, windmills and engines turn shafts, and the shafts turn machines: potter's wheels, saws, trip hammers, rolling mills, pumps, hopper machines and factory belts. This guide covers how much a drive can turn, how to carry it further, and how to change it to and from electricity. For the movers themselves and the first workshop machines, see [Mechanical power](Guide_to_Pottery_and_Lime.md#mechanical-power) in the pottery guide.

## Torque and power

Every turning mover gives its drive two things:

- **Torque** (in newton metres, Nm): how hard it turns. Each machine on the drive needs a **minimum torque** before it turns at all.
- **Power** (in kilowatts, kW): how much work it keeps up. Each machine **draws** some power while it works.

Machines take torque in order, starting with the ones nearest a mover. A machine that the torque left over cannot turn **stalls**: it stands still and takes nothing, while the machines nearer the mover keep working. When the machines that do turn draw more power than the movers give, they all slow down together.

Movers joined by shafts, or standing next to one another, add their torque and power together.

Examine a mover, a shaft or a driven machine to read the drive:

- the torque it gives;
- the torque its machines take;
- its power against their draw, and how fast they work;
- how many machines stand stalled.

A stalled machine also says how much torque it needs and how much is left for it.

### What the movers give

| | Mover | Torque | Power |
| --- | --- | --- | --- |
| <img src="../images/Treadwheel.png"> | **Treadwheel** | 600 Nm | 0.5 kW |
| <img src="../images/Counterweight_drum.png"> | **Counterweight drum** | 500 Nm | 0.5 kW |
| <img src="../images/Horse_gin.png"> | **Horse gin** | 1,600 Nm | 1 kW |
| <img src="../images/Mill_wheel.png"> | **Mill wheel** | 2,000 Nm on a normal river | 1.5 kW |
| <img src="../images/Windmill.png"> | **Windmill** | 500 / 1,000 / 1,800 Nm as the wind rises | 0.5 / 1 / 1.5 kW |
| <img src="../images/Stationary_steam_engine.png"> | **Stationary steam engine** | 6,000 Nm | 3 kW |
| <img src="../images/Belt_pulley.png"> | **Belt pulley** | from its engine (see below) | 90% of its engine's spare power |
| <img src="../images/Electric_motor.png"> | **Electric motor** | from its rating (see below) | 90% of its rating |

- **Mill wheel:** a river at low water turns it at three quarters of its torque, and a river in flood at up to half again. A mill race off an aqueduct adds 800 Nm and 0.5 kW.
- **Windmill:** click it with an empty hand to set or release its brake; a [lever's cord](Guide_to_Levers_and_Mechanisms.md) can work the brake too. Sails left turning in a gale wear twice as fast.

### What the machines need

| Machine | Torque | Draw |
| --- | --- | --- |
| Potter's wheel, cam drum | 100 Nm | 0.5 kW |
| Hand pump | 150 Nm | 0.5 kW |
| Mason's saw, wire drawing bench, printing press | 200 Nm | 0.5 kW |
| Drill press, bellows, Archimedes screw, windmill pump | 300 Nm | 0.5 kW |
| Shear legs and treadwheel crane | 400 Nm | 0.5 kW |
| Cement mixer, hydraulic monitor | 500 Nm | 0.5 kW |
| Hopper machines (millstones, sash saw, fulling stocks, bark stamps, power loom) | 500 Nm | 1 kW |
| Blast furnace | 600 Nm | 1 kW |
| Trip hammer, water stamp mill | 900 Nm | 1 kW |
| Threshing machine | 1,000 Nm | 1.5 kW |
| Stone crusher | 1,200 Nm | 1 kW |
| Rolling mill | 1,500 Nm | 1 kW |

A treadwheel alone turns a potter's wheel and a saw, but not a rolling mill. Put a mill wheel or an engine on that.

## Shafts

[Line shafts, gear boxes, clutches and rope drives](Guide_to_Pottery_and_Lime.md#line-shafts-gear-boxes-and-clutches) carry the drive to machines further away. Each kind of part carries only so much torque. When the movers give more torque than the weakest part of the run carries, the run slips and passes no more than that part's limit.

Shafts and machines join only parts on their own floor, and on a loft or a ship's decks, hold and bilge, only parts on their own storey. A pair of [gear boxes](Guide_to_Pottery_and_Lime.md#line-shafts-gear-boxes-and-clutches) on the same tile, one floor or storey apart, carries the drive between them, so an engine in a ship's hold can drive a machine on her deck.

| | Part | Made from | Research | Carries up to | Longest run |
| --- | --- | --- | --- | --- | --- |
| <img src="../images/Line_shaft.png"> | Wooden line shaft, clutch, gear box | wood | Watermills | 2,500 Nm | 8 lengths |
| <img src="../images/Rope_drive_wheel.png"> | Rope drive wheel | 4 iron, 1 bearing, 2 rope | Machined Tools | 4,000 Nm | - |
| <img src="../images/Iron_line_shaft.png"> | Iron line shaft | 3 iron, 1 bearing | Machined Tools | 12,000 Nm | 16 lengths |
| <img src="../images/Steel_line_shaft.png"> | **Steel line shaft** | 3 steel, 1 bearing | Factories | 40,000 Nm | 24 lengths |
| <img src="../images/Shaft_gauge.png"> | **Shaft gauge** | 4 iron, 1 bearing, 1 spring | Machined Tools | 12,000 Nm (it is an iron length) | 16 lengths |

The **shaft gauge** is a length of iron shaft with a brass dial.

- Click it with an empty hand to tap the glass and read the drive: torque used out of torque given, power against draw, and stalls.
- The needle rises with the load and swings into the red when a machine on the drive stalls.

Throw out a [shaft clutch](Guide_to_Pottery_and_Lime.md#line-shafts-gear-boxes-and-clutches) to shed the machines past it when a drive is overloaded.

## Engines on a shaft

<img src="../images/Belt_pulley.png"> The **belt pulley** (6 iron, 1 shaft, 1 bearing, 1 belt; Machined Tools) joins an engine to your shafts.

- Fasten it next to a combustion, steam or Stirling engine, and set the engine running.
- The belt turns the shafts and machines joined to the pulley.
- The engine burns fuel for the work its machines actually do.

Every engine has a torque curve, shown when you examine it:

- Its torque peaks at some speed and falls away above its rated speed.
- Steam, Stirling and traction engines and electric drives give their most torque from a standstill.
- Diesels peak low in their range. Small petrol, two-stroke and rotary engines peak high and give less.

An engine's torque is strong enough to slip wooden shafts, so run it on iron or steel. A small 1,000 cc diesel gives a shaft over 7,000 Nm.

The same curve sets how much weight a vehicle can pull. For the same power, a diesel, steam or electric drive hauls more than a petrol engine, and a two-stroke or rotary engine hauls less. Aircraft are not affected.

## Electricity from a shaft, and a shaft from electricity

| | Machine | Made from | Research | What it does |
| --- | --- | --- | --- | --- |
| <img src="../images/Dynamo.png"> | **Dynamo** | 12 iron, 1 shaft, 2 bearings, 1 belt, 4 copper | Electricity | Turns a drive's power into power for the cable grid |
| <img src="../images/Electric_motor.png"> | **Electric motor** | 10 iron, 1 shaft, 2 bearings, 4 copper | Electricity | Turns grid power into a drive for your shafts |

- **Dynamo:**
  - Fasten it next to a mover, a belt pulley or a line shaft, [cable it](Guide_to_Power.md) and switch it on.
  - Alt-click it to set its field, from 0.5 kW to 25 kW. A stronger field draws more from the drive and needs more torque to turn (100 Nm for each 0.5 kW).
  - It gives the cable four fifths of the power it gets from the drive, and checks the drive about once a minute.
  - A mill wheel or windmill with a dynamo is a generator that never needs fuel.
- **Electric motor:**
  - Cable it, fasten it next to a shaft or a machine, and switch it on.
  - Alt-click it to set its rating, from 1 kW to 20 kW.
  - While the grid can spare its rating, it gives 90% of it to the drive. A 5 kW motor gives about 700 Nm.

## Factory belts on shaft power

[Factory belts and arms](Guide_to_Factory_Automation.md) normally run from a cabled belt drive. These parts run them from a shaft instead, so a mill or an engine house can run a belt line before electricity.

| | Part | Made from | Research | What it does |
| --- | --- | --- | --- | --- |
| <img src="../images/Shaft_belt_drive.png"> | **Shaft belt drive** | 10 wood, 1 gear set, 1 shaft, 2 bearings | Watermills | Runs every belt within 5 tiles off the shaft beside it |
| <img src="../images/Canvas_belt.png"> | **Canvas belt** | 3 wood, 1 bearing, 2 rope | Watermills | A belt that carries items a tile every two seconds, half as fast as a steel belt |
| <img src="../images/Bucket_elevator.png"> | **Bucket elevator** | 10 wood, 1 belt, 2 bearings | Watermills | Lifts what reaches its hopper to the level above |
| <img src="../images/Geared_feeder_arm.png"> | **Geared feeder arm** | 6 iron, 1 gear set, 1 shaft, 1 spring | Machined Tools | A feeder arm that swings off a shaft |

- **Shaft belt drive:**
  - Fasten it next to a line shaft or a mover and click it to switch it on. It takes no cable.
  - It needs 200 Nm, plus 40 Nm for every item on its belts, and draws 0.5 kW, plus 0.5 kW for every 8 items.
  - When the drive is short of power, its belts run slower. When it runs out of torque, the drive stalls and the belts stop until you add a mover or take load off.
  - It runs any belt: canvas belts, steel belts, sorting gates, splitters and tunnels.
- **Bucket elevator:**
  - Lay it like a belt. Its hopper faces you.
  - Belts and arms can feed it from any side.
  - It lifts each item to the tile directly above, setting it on a belt, in a crate or machine, or on the floor there. It cannot lift into open air.
- **Geared feeder arm:**
  - It works like a [feeder arm](Guide_to_Factory_Automation.md#arms-and-bins): it lifts an item from the tile behind it and sets it down in front.
  - It needs 300 Nm and draws 0.5 kW. It swings every 3 seconds, and slower when the drive is short of power.

All of these are built from [machine parts](Guide_to_Tool_Materials.md), which wear as they work and can be greased or replaced like any machine's.
