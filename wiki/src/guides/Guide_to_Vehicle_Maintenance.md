# Vehicle Maintenance

Every vehicle has parts that wear with use and take damage in a fight. You keep them running by hand, wherever the vehicle stands. No workshop is needed, except where the job really needs lifting gear or a fixed place (a jack for a wheel, an engine shed for a locomotive overhaul).

The rules are the same for every kind of vehicle:

- **Parts wear only for a reason.** Running gear wears as you drive, blades as you fly, landing legs as you land. Nothing wears while a vehicle is parked, and nothing breaks at random.
- **Glass breaks only from damage.** Windows, windshields and canopies never crack on their own.
- **Worn parts warn you first.** A part under 60 is worn and under 25 is failing, and each step makes the vehicle slower or weaker. The vehicle stops only when the part reaches 0.

## The Inspect window

Each vehicle has an **Inspect** verb (right-click the vehicle, or use the verb tab while standing next to it):

| Vehicle | Verb | Where |
| --- | --- | --- |
| Cars, trucks, tanks, planes and helicopters | Inspect vehicle | any frame of the vehicle |
| Bicycles, motorcycles, carriages, rafts, canoes and boats | Inspect vehicle | the vehicle |
| Airships | Inspect airship | the helm |
| Trains | Inspect train | any car |
| Ships | Inspect ship | the tiller |
| Spacecraft | Inspect spacecraft | the orbital helm |
| Landers | Inspect lander | the landed lander |
| Rockets | Inspect rocket parts | the launch stand |

The window has a **Condition** section that says whether the vehicle is ready to go and what it still needs. Below that, each part has its own row with its condition and buttons such as **Fit**, **Mend**, **Replace**, **Remove** or **Patch**.

A button doesn't fix the part instantly. It sets your character to work: they walk to the part, take the tools and spares from their hands, their bags, or the vehicle's floor and crates, and do the job by hand. It takes as long as doing it yourself. If something is missing, the window tells you what, and moves on to the next job.

- **Fix and fit everything I can** queues every job you have the tools and spares for right now.
- **Stop** ends the queue. Being knocked out, or walking more than six tiles away, also ends it.

While a plane is in the air, the window shows condition only.

For cars, trucks, tanks, planes and helicopters the window also compares the vehicle with its **sheet**. A vehicle built from a vehicle sheet keeps that sheet. Any other vehicle draws its own lines the first time someone inspects it, as it stands then. The **Against its sheet** section lists each tile that lacks something the sheet shows, such as a frame, a wheel or the engine. **Show what's missing** outlines the tiles that need work for 30 seconds, and only you see the outlines: red where a part is missing, broken or beaten through, amber where a wheel or wall is worn below half.

## Cars, trucks and tanks

### Wheels and tracks

Wheels and tracks wear with every tile driven. A set lasts about 30 hours of road driving. Rough ground (grass, dirt, rock, snow) and sand wear them twice as fast, and mud and standing water three times as fast. Wet roads and black ice also take traction away from tyres (slowing travel and steering on black ice unless fitted with snow chains, with coasting slide and high-gear sideways skids), while full tracks keep far more bite. Driving a low-clearance car fast into deep water or deep flooding can splash its intake and stall the engine; amphibious APCs, half-tracks, trucks, steam engines, electric rovers and bridged crossings are unaffected.

| Condition | Effect |
| --- | --- |
| Under 60 (worn) | The vehicle is slightly slower, and the wheel looks worn |
| Under 25 (failing) | The vehicle is noticeably slower |
| 0 | The wheel or track gives out and the vehicle stops |

A **welding tool** on the wheel or its frame mends it back to full in 20 seconds.

### Jacks and swapping wheels

To take a wheel or track off, first lift that corner with a jack. Use the jack on a frame with a wheel or track, then use a **wrench** on the jacked frame to take the wheel off or lower the jack. A jacked vehicle can't drive.

- **Screw jack:** 8 seconds to lift, **Automobiles** research.
- **Hydraulic jack:** 3 seconds to lift, **Assembly Line** research.

Putting a wheel on an empty corner (drag it onto the frame) needs no jack. An engine also goes into an empty bay just by dragging it there.

In the Inspect window, **Replace** on a wheel jacks the corner, takes off the old wheel, fits the best loose spare within two tiles and lowers the jack for you.

### Wheel upgrades

Each wheel or track can carry one upgrade:

| Upgrade | Fits | Benefit | Drawback | Recipe |
| --- | --- | --- | --- | --- |
| Snow chains | wheel, by hand | Much less slowdown in snow | Slightly slower and twice the wear on a made road | 2 steel, **Automobiles** |
| Mud tyre | wheel, jacked, with a wrench | Much less slowdown in mud, sand and flooded ground | Slightly slower on a made road | 3 rubber, **Automobiles** |
| Run-flat tyre | wheel, jacked, with a wrench | The first time the wheel would give out, it limps on at 15 instead | Used up once it saves the wheel | 4 rubber, **Synthetics** |
| Track grousers | track, with a wrench | Half the track wear on rough, muddy and snowy ground | None | 3 steel, **Automobiles** |

Fit and remove upgrades with the wrench, or with **Upgrade** and **Remove upgrade** on the wheel rows of the Inspect window, which also jacks the corner when needed.

### Fuel tank holes

A shot on a frame with a fuel tank can hole it (one hit in ten, or one in two for a shell), up to three holes. Each hole lets out fuel while you drive, but never while parked. Patch a hole with one piece of cloth, rubber or plastic (4 seconds).

### Doors, windows and panels

The plain walls, doors and glass of a car or truck are bolt-on parts. Armour and a model's own hull sections are not.

- **To take one off:** use a wrench on the frame and pick the side (4 seconds). A locked vehicle can only be unbolted from inside.
- **To put one on:** hold the part with a wrench in the other hand and use it on a frame side that has no wall (4 seconds). A bare frame from a vehicle sheet gets its body this way.

Each part does something:

- **Doors** give cover, keep the weather out, and are the only thing the vehicle's lock works on. A side with no door has no lock and no cover.
- **Glass** stops light shots and lets you see out.
- **Panels** give cover but no view.

Recipes (**Automobiles** research): car body panel (2 steel), car door (3 steel), car window (2 glass), windshield (3 glass), glazed car door (3 glass).

Damaged walls and glass are mended by hand: steel with a welding tool in the other hand for walls, a glass sheet for windows and windshields.

### Battery and hand crank

Every car and heavy vehicle comes with a full battery. Starting the engine uses some charge, and driving with the engine running puts it back (a little slower with the headlights on). Below freezing, a lead-acid battery gets sluggish and needs more charge to turn the starter, and hand-cranking takes more tries to catch. Keep front headlights intact and powered: driving at 3rd gear or above in dense fog or dark night without lit headlights triggers a driver warning. For steam traction engines, inspecting in freezing weather reminds crews to keep the firebox stoked, and black ice makes the iron wheels slip.

With no battery or a flat one, the engine starts by **hand crank**: stand next to the engine and start it with an empty hand. Cranking takes 3 seconds and doesn't always catch.

A wrench on the engine's frame takes the battery out. To fit one, hold the battery with a wrench in the other hand. Recipe: car battery (3 steel, **Electricity**).

Drivers and passengers can sound the horn and turn on the heater on the car's display. The heater warms everyone inside while the engine runs.

### Car alarm

A car alarm (crafted from 2 electronics) rings for up to 40 seconds when somebody breaks the vehicle's glass, and drains the battery while it does. Sit in the car and use the alarm on it to wire it in (8 seconds). Starting the engine stops the ringing.

To take it out again, use wirecutters on the car from inside on help intent (6 seconds). Without the key this sets it off. You can tell a car with an alarm by examining it.

### Siphoning fuel

Hold an open can, bucket or bottle, stand by the vehicle's tank and use the **Siphon Fuel** verb on the vehicle. The engine has to be off, and the vessel has to be empty or hold the same fuel.

### Hitting people and animals

- A slow car shoves a person back and staggers them for a few seconds.
- A fast or heavy vehicle knocks them over. So does a second hit while they still stagger.
- Somebody who lies in the way is run over, which hurts the most.

The dead keep everything they carried, and loose items are pushed out of the way.

### Headlights

Headlights bolt onto a frame on the front row of the vehicle. They light while the engine runs and the battery has charge. Only hits smash them; clear a smashed one with a wrench. Recipe: headlight (1 glass, **Automobiles**).

### The wrench menu

When one frame has several wrench jobs (take off a wheel, lower the jack, take out the battery, unbolt a headlight, door, window or panel), the wrench asks which one you mean.

### Turning a car into a tank

A hand-built car can be moved onto a heavy (tank) axis, or the other way round:

1. Stop the vehicle, turn the engine off, make sure nobody is seated, and jack up at least one corner.
2. Put a loose axis of the other kind within two tiles.
3. In the Inspect window, under **Axis and turret**, press the swap button. It takes 20 seconds with a wrench.

The vehicle keeps its name, paint, battery charge and key. The old axis is left where the new one stood.

On a heavy vehicle you can then add:

- **Armour plates** (8 steel, **Mechanized War** research), bolted onto open outer sides like body panels and mended with steel and a welder.
- **A turret:** put a built tank turret within two tiles, along with any tank cannon, machine gun and crew seats, and the window fits them (10 seconds).

### Gun mounts on jeeps and trucks

A car can carry a machine gun on one of two mounts (6 steel each, **Automobiles**):

- **Roof gun mount:** a hatch ring over a sunroof in the middle of the roof. The roof stays on and the gunner stands up through the hatch.
- **Rear gun mount:** a clamp on the back. The back row loses its roof and becomes an open bed, like a technical's.

Put the mount, a loose emplaced machine gun (not a tank cannon) and a gunner's seat beside the car, then press **Gun mount: Fit** in the Inspect window. The gunner always stays inside the vehicle. Heavy vehicles can take either mount too.

## Stripping a vehicle down

A vehicle you built by hand comes apart from its axis with **Take it apart**. Any other vehicle, such as one from a factory or one you captured, has to be cut apart instead: press **Strip it down** in the Inspect window or on its axis, or right-click a frame and choose **Strip vehicle down**.

Hold a cutting tool that suits the hull:

| Hull | Tools | Time per frame |
| --- | --- | --- |
| Timber (carriages, wooden boats) | hatchet or saw | about 4 seconds |
| Metal (cars, trucks, tanks, planes) | welding torch | about 4 seconds |
| Either | chisel | about 10 seconds |

The vehicle must be stopped with its engine off and nobody seated, and any padlock through a wheel must be opened or cut off first. Frames and parts stay where they stood, loose, with the wear they had, so you can rebuild the vehicle or use the parts on another one. If you stop partway, the frames already cut stay cut and you can carry on later.

If you don't hold the vehicle's key (or the key to its doors), the work takes three times as long, and the noise carries a long way. The locks are cut away, so the loose parts no longer need the old key.

## Wrecks

A frame that takes enough damage breaks, and a broken frame hit hard again is destroyed and leaves a gap. When the gaps cut a car, truck or tank in two, the part that still holds its axis stays the vehicle and the rest breaks off as a **wreck**. The wheels, engine, driver's seat and turrets on the broken-off part go with it, at the wear they had, and anyone standing on it stays where they are. A vehicle that loses its engine or driver's seat this way can't drive until you fit new ones.

A wreck whose frames still fill a rectangle of at least 2 by 2 becomes a vehicle of its own, with no key: tow it away with a rope, or **Take it apart** from its axis for its parts. A smaller piece is left as loose frames, and you can set an axis on them to build them into a vehicle again. Examine a frame to see whether it broke off a vehicle.

A boat built from ship frames breaks apart the same way, and the cut-off part floats as a wrecked boat section that you can tow. A plane that loses a wing or its tail in the air crashes; see [Aircraft](Guide_to_Aircraft.md). Built ships and spacecraft don't break apart: a hole floods them instead, and bulkheads keep the water to one part.

A wreck left for a week anywhere but on a [registered plot](Guide_to_Money.md#land-and-deeds) rusts away: its frames fall to a little steel, and its wheels, engine and other parts are left lying loose. Tow a wreck onto your plot to keep it, or build it into a vehicle again, which makes it an ordinary vehicle once more.

## Planes and helicopters

The Inspect window says **Ready to fly** instead of ready to drive.

- **Airframe:** damage is split between fuselage, wings and tail. Worn wings lengthen the takeoff roll and lower the ceiling, and torn wings refuse a takeoff. A welding tool mends the worst section.
- **Landing gear** wears a little on a runway landing, more on a field and a lot on a rough landing. Worn gear can buckle on a rough landing. A welding tool mends it.
- **Propellers and rotors** wear slowly in flight (about 40 hours) and can be chipped by hits. Worn blades are slower and climb less, and broken blades stop the engine (a helicopter comes down). Swap them on the ground with the engine stopped, using a wrench and a spare: propeller (6 wood, **Powered Flight**) or rotor blades (8 aluminium, **Rotorcraft**).
- **Canopy:** hits on the cockpit can crack it, and a cracked canopy shatters at the next hit. A whole canopy keeps ground fire off the pilot. One glass sheet mends a crack, and two refit a shattered canopy.

## Airships

Use **Inspect airship** on the helm.

- **Deck planks** are worn by shots from the ground and by branches. A holed deck lets more shots through to the crew on that tile and keeps the ship from lifting off. A bundle of the tile's own planks mends it, on the ground or while she holds position.
- **Airscrews** wear slowly under way (about 40 hours) and can be chipped by hits. Worn airscrews push less. Swap one with a propeller and a wrench, with the engine stopped and the ship held in place.
- **Gas cells** are patched with cloth as before.

## Bicycles, motorcycles and carriages

Use **Inspect vehicle** on the vehicle.

| Vehicle | Part | Wears | Mend |
| --- | --- | --- | --- |
| Bicycle | Wheels | per tile, faster off roads | Wrench |
| Bicycle | Chain | per tile; a badly worn chain slips | 2 units of axle oil |
| Bicycle | Frame | bent by shots | Hammer |
| Motorcycle | Wheels | per tile; won't move at 0 | Wrench |
| Motorcycle | Frame and tank | dented by shots; a shot can make the tank leak | Welder, hammer |
| Carriage | Wheels, axle, harness | per tile, faster on rough ground; stops at 0 | Wood (wheels), hammer (axle), leather or rope (harness) |

Rafts, canoes and boats show their existing upkeep (hull, lashings, soak, bilge, sail, fuel, motor) in the same window, with buttons for each job. See [Small boat upkeep](Guide_to_Boats.md#small-boat-upkeep).

## Trains

**Inspect train** on any car opens one window for the whole train, with a section for each car. It shows the servicing a train already needs (axle boxes, brake shoes, mileage, fire clinker and boiler scale) and queues the jobs: oiling, bearings, brake shoes, the fire, washouts and overhauls. Overhauls still need an engine shed, fire cleaning an ash pit and washouts a water crane or tower. See [Servicing](Guide_to_Trains.md#servicing).

## Ships

**Inspect ship** on the tiller of a commissioned hull shows every open hole, the bilge, seams, deck, bottom fouling and each mast. "Shipshape" means nothing is due. The window queues patching (wood and a hammer), bailing (an empty bucket), caulking (tarred oakum and a chisel or hammer), swabbing (a mop or a bucket of water), and mending sails and splicing rigging (cloth or rope). Scraping her bottom and trimming sails are shown but done by hand. See [Ship Damage Control](Guide_to_Ship_Damage_Control.md).

## Spacecraft, landers and rockets

### Spacecraft

**Inspect spacecraft** on the orbital helm shows propulsion, each module and the solar wings.

- **Thrusters** wear as propellant burns, about a quarter for a full tank. Below half, each push costs more propellant, up to half as much again. Worn thrusters never strand you. Refit them with a welder and 2 steel sheets on the helm while she lies off a station or site.
- **Hull breaches** come from debris and meteors and are sealed from inside with habitat sealant.
- **Hatches** are damaged by hits. Weld them with a welder and a steel sheet.
- **Scrubber cartridges** and **solar wing cells** are shown with buttons to replace them.

See [Space Stations](Guide_to_Space_Stations.md).

### Landers

A landed lander's **legs** and **engine bell** wear with each landing: a little on a normal landing, a lot on a rough one. Below 25, either one keeps the lander from lifting off. Nothing wears while it sits. Mend it where it stands:

- **Legs:** 2 steel sheets and a wrench.
- **Engine bell:** 2 steel sheets and a welder, or an engine overhaul kit to make it like new.

**Inspect lander** shows the legs, bell, ascent propellant, power and oxygen, and queues the mends.

### Rockets

**Inspect rocket parts** on a launch stand lists the rocket sections within two tiles, with their condition, flights flown and inspection status. It queues the existing repairs and inspections (see [Rockets](Guide_to_Rockets.md)). **Fix everything I can** repairs first, then inspects.
