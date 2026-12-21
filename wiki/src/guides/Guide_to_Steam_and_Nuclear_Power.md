# Steam & Nuclear Power

Every steam plant works the same way: **heat source → boiler → steam line → engine, turbine or turbo-alternator**. Furnaces, fireboxes, geothermal wells and nuclear reactors are all heat sources. A boiler set against them turns their heat into steam, and anything driven by steam draws it from the boiler. Heat is measured in kilowatts (kW). For cable grids see [Power & Batteries](Guide_to_Power.md); for shafts and torque see [Mechanical Power](Guide_to_Mechanical_Power.md).

All the machines here are in the **production** crafting category unless noted.

## Boilers

| Boiler | Research | Built from | Holds water | Takes heat | Notes |
| --- | --- | --- | --- | --- | --- |
| Fire-tube boiler | Steam Power | 20 iron | 400 | 60 kW | Holds plenty of water; forgiving. |
| Water-tube boiler | Factories | 20 steel | 200 | 120 kW | Raises steam fast but boils dry quickly. |
| Supercritical boiler | Automation | 30 steel | 100 | 360 kW | Gives the most steam per heat. Its feedwater controls need grid power. |
| Steam generator | Nuclear Power | 40 steel | 1500 | 1100 kW | For a light water reactor. Treated feedwater scales slowly. |

- **Heat.** A boiler takes heat from every heat source on the tiles around it, up to its own limit. A lit iron furnace gives 15 kW. A **boiler firebox** (Factories, 20 iron) is a bigger furnace that burns fuel four times as fast for 60 kW.
- **Water.** Pour water in from any open container, or pump it in through a fluid pipe network (see [Factory Automation](Guide_to_Factory_Automation.md)). The water glass shows when you examine it.
- **Steam lines.** Engines beside a boiler, or joined to it by fluid pipes, draw its steam. Steam moves under its own pressure, so a steam line needs no pump. A steam engine still burns its own furnace first and only draws boiler steam after that.
- **Safety valve.** It lifts at 90% pressure and vents the excess. If you tie the valve down, a boiler held at full pressure for 20 seconds **bursts**: an explosion and scalding steam.
- **Running dry.** A boiler fired with no water cracks after a minute. Patch it with 5 steel sheets.
- **Scale.** Hard water leaves scale that cuts the steam a boiler gives, by up to 30%. Use **Blow Down Boiler** to clear it.

### Condensers and cooling towers

A **steam condenser** (Steam Power, 10 steel) must stand beside open water. Put it next to the boiler or anywhere on its pipe network. It gives 25% more steam for the same fire and returns 80% of the boiled water, so the boiler needs far less feed.

A **cooling tower** (Electricity, 30 concrete) does the same job away from water. It holds up to 1000 units of water, and loses 15% of what it condenses as vapour, so top it up now and then.

## Steam machines

| Machine | Research | Built from | What it does |
| --- | --- | --- | --- |
| Atmospheric engine | Blast Furnaces & Coke | 25 iron | A slow cellar pump that drains flooded mines and cellars up to 5 tiles away. It burns 3 fuel a minute, or boiler steam once its fire is out. |
| Beam engine | Blast Furnaces & Coke | 20 iron | A heavy, slow shaft engine: 5000 N·m. A condenser beside it cuts its fuel to a third. |
| Turbo-alternator | Electricity | 25 steel | Turns steam into cable power, up to 200 kW. It gets the full worth of the steam with a condenser on the line, and 60% without one. |
| Steam turbine | Electricity | 20 steel | A fast shaft mover: 900 N·m, 12 kW of steam a second. |
| Geothermal well head | Electricity | 15 steel | A heat source of 40 kW on hot or scalding ground (where springs and wells run hot and steam), on hot underground ground, or within 3 tiles of lava. |

## Nuclear reactors

A reactor is a heat source: set boilers against it and its heat raises steam. **Control rods** (Set Control Rods, 0 to 100% in) set the power it climbs toward. It climbs 5% of its rating a second, and only as far as its fuel allows.

- **Fuel burns only while the reactor makes heat.** At half power it burns half as fast. Nothing burns while the world is not running.
- **Cooling.** Heat must go into boilers with water, or into the reactor's own cooling. Heat that has nowhere to go warms the core.
  - At 60% core temperature the reactor **scrams**: every rod drops in.
  - At 100% it **melts down**.
- **Decay heat.** After a scram or shutdown, decay heat lingers for a few minutes, so keep cooling it.
- **Scram Reactor** drops the rods by hand at any time.

| Reactor | Research and era | Built from | Heat | Fuel | Fuel life at full power | Refuelling |
| --- | --- | --- | --- | --- | --- | --- |
| Graphite pile | Atomic Piles, 1943 | 40 concrete | 60 kW | 8 natural uranium slugs | 2 weeks | While running |
| Gas-cooled reactor | Gas-Cooled Reactors, 1943 | 80 concrete | 400 kW | 8 magnox elements | 4 weeks | While running |
| Heavy water reactor | Heavy Water Reactors, 1943 | 100 concrete | 600 kW | 12 fuel bundles | 10 days | While running |
| Light water reactor | Nuclear Power, 1969 | 150 concrete | 1000 kW | 9 fuel assemblies | 9 months (three 3-month cycles) | Shut down and cooled |
| Research reactor | Research Reactors, 1969 | 60 concrete | 20 kW | 4 research fuel elements | 18 months | Shut down and cooled |
| Compact reactor | Compact Reactors, 1969 | 60 steel | 150 kW | 1 sealed core | 12 months | Shut down and cooled |
| Thorium molten-salt reactor | Molten-Salt Reactors, 1969 | 120 steel | 300 kW | 6 fuel salt canisters | 30 days each | While running |

- **Graphite pile.** It cools itself with 10 kW of air. Cable it to a grid and its fans carry off 50 kW more.
- **Gas-cooled reactor.** Its gas circulators need 40 kW of grid power. Without them no heat reaches the boilers and it overheats.
- **Heavy water reactor.** It runs at the share of heavy water in its calandria, so fill it with 10 drums for full power.
- **Light water reactor.** One steam generator takes its whole output, but it boils off fast, so keep the feedwater up. Cable it to a grid for its residual heat pumps. If its steam generators boil dry while its pumps have no power, it melts down.
- **Research reactor.** Its pool cools it, so it cannot overheat. Lower **irradiation capsules** (Research Reactors, 2 aluminium) into its pool, two at a time.
  - Half an hour beside the core at full power turns a capsule into an **isotope heat source**. Lift it out with **Lift Out Capsules**.
  - Fit isotope heat sources into a radioisotope generator. Each adds 10 kW, up to three.
- **Compact reactor.** A shielded skid for remote stations, underwater bases and islands. From 2026 it gives 300 kW.
- **Thorium molten-salt reactor.** Its fuel is dissolved in molten salt, which must be kept above 459 C. It cools through radiator panels (Molten-Salt Reactors, 20 aluminium, 80 kW each) or steam generators beside it, and runs its pumps and heaters on grid power. See [Thorium Reactors](Guide_to_Thorium_Reactors.md).

### Refuelling

- Reactors that refuel while running take a new element with the reactor on. A full core pushes its most burned element out the far side.
  - With a **spent fuel pool** beside the reactor, the element drops into the pool. Without one, it drops onto the floor.
  - **Discharge Spent Fuel** pushes out every spent element at once.
- Other reactors must be shut down and their decay heat gone before you open them.
- Spent fuel comes out hot. Rack it in a **spent fuel pool** (Atomic Piles, 20 concrete).
  - Most spent fuel needs an hour in the pool before it is safe to move. Light water assemblies and sealed cores need two.
  - The water shields its radiation. Lift out a cooled element with an empty hand.
- Store cooled fuel in a lead safe or a **dry cask** (Atomic Piles, 15 concrete). There is no reprocessing: spent fuel is waste.

## Making fuel

1. **Uranium mill** (Atomic Piles, 20 steel, 10 kW of grid power): 5 uranium ore make a bag of **yellowcake**.
2. **Fuel fabrication bench** (Atomic Piles, 10 steel): use **Choose Fuel**, load the feed, then use a sheet on it to can the fuel.

| Fuel | Feed | Can |
| --- | --- | --- |
| Natural uranium slug | 2 yellowcake | aluminium or steel sheet |
| Magnox fuel element | 3 yellowcake | aluminium sheet |
| Heavy water reactor fuel bundle | 4 yellowcake | steel sheet |
| Light water reactor fuel assembly | 3 enriched uranium | steel sheet |
| Research reactor fuel element | 1 enriched uranium | steel sheet |
| Sealed reactor core | 8 enriched uranium | steel sheet |
| Fuel salt canister | 4 enriched uranium, 30 units of FLiBe salt | steel sheet |
| Thorium salt canister | 30 units of FLiBe salt, 30 units of thorium fluoride | steel sheet |

The two salt canisters need **Molten-Salt Reactors**. Pour FLiBe salt and thorium fluoride into the bench's salt pots from a beaker. Mix them in a beaker from purified elements: 2 lithium, 1 beryllium and 4 fluorine make 3 FLiBe salt, and 1 thorium with 4 fluorine makes 1 thorium fluoride. Lithium comes from spodumene, beryllium from beryl, thorium from monazite sand and fluorine from fluorite, each purified with an extraction kit.

**Enrichment** (Nuclear Power) turns yellowcake into reactor-grade enriched uranium oxide:

- A **conversion plant** (25 steel, 20 kW) turns each bag of yellowcake into a uranium hexafluoride cylinder.
- A **centrifuge cascade** (50 steel, 100 kW) needs 2 cylinders and 5 minutes of running for each measure of enriched uranium oxide. It enriches to reactor grade and no higher.

A **heavy water plant** (Heavy Water Reactors, 30 steel) must stand beside open water and needs 30 kW of grid power. It makes a drum of heavy water every 10 minutes and holds up to 4.

## Meltdowns

A meltdown ruins the core for good and gives off a burst of radiation. It also scatters **radioactive debris** around the core: bigger reactors throw more debris further, and a light water reactor's vessel bursts with an explosion.

- Shovel the debris up into sacks of radioactive waste, and seal the waste in a lead safe or dry cask.
- Seal the ruined core itself under 20 concrete sheets.
- Loose spent fuel, debris and waste irradiate everyone near them; see [Radiation](Guide_to_Radiation.md).

## Nuclear ships

A **naval reactor plant** (Compact Reactors, 80 steel) is a ship's engine: a sealed reactor core and a geared steam turbine in one unit.

- It needs no fuel, air, furnace or boiler, so it runs submerged.
- Its core lasts a year of full power and burns only as hard as the ship is driven. Idling burns a tenth as fast.
- Lower a sealed core into it, and take it out, while it is stopped.
- It is the **EN** piece on a ship design sheet; see [Boats](Guide_to_Boats.md).
- From 2026 it is twice as strong.

Left alone, its control rods follow the turbine. Examine it to read its core temperature, on the same 0 to 100% scale as other reactors.

- Its **coolant pumps** carry away the heat the turbine does not. If its compartment floods a quarter of the way up, the pumps short out and their breaker trips. Without them a hard-worked plant heats past 60% and **scrams**: the rods drop in and the turbine stops. Pump the room dry, then right-click the plant and choose **Reset Pump Breaker**. Once the core cools below 30% the scram resets and the plant can be started again.
- Left far past scram temperature, the core **burns out**. It gives nothing until it is stopped, cooled below 15% and welded back together with a welding tool, four times over.

### Reactor desk

A **reactor desk** (Compact Reactors, 25 electronics, **production** section) is a reactor's control board. Cable it to power. Aboard a hull it runs the reactor plant aboard her; anywhere else it runs the nearest reactor within 7 tiles on its own floor, such as a compact reactor. On a ship design sheet it is the **RD** piece. Water in its room shorts it like the pumps: reset its breaker at the desk once the room is dry.

Click the desk to read every gauge and work its keys, or choose **Reactor display** for the REACTOR window. On a naval reactor plant:

- **Take the rods by hand** and **Rods in 10** / **Rods out 10** set its power yourself. With the rods out and the turbine stopped, the heat has nowhere to go but the pumps: the core runs hot and sounds an alarm to the crew at 45%. **Rods to automatic** gives them back.
- **Stop coolant pumps** / **Start coolant pumps**, and **Reset pump breaker** after a short.
- **Scram** drops the rods at once. With the rods in hand, a scram waits for **Reset the scram** once the core is below 30%.

On a fission reactor it moves the rods 10% at a time and scrams it.
