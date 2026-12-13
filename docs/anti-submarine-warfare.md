# Anti-submarine warfare

Code: `code/modules/naval/anti_submarine.dm`. Research: Magnetic Mines & Degaussing (1943).

A submerged submarine dives down the water storeys under the ocean on her own
level (`docs/rock-storeys.md`, "Submarines on the water storeys"), where nothing
on the surface can see or reach her. A surface ship hunts her with two pieces of gear.

| Gear | Recipe | Use |
| --- | --- | --- |
| Hydrophone set (`/obj/structure/hydrophone`) | 12 steel | Bolt it to a deck or a quay beside the sea and click it. After 4 seconds of listening it lists every submerged boat in range with a bearing and a rough range: a running boat (engine on, under way) out to 25 tiles, a stopped one within 6. It never names the boat. It hears boats dived on its own level (`hydrophone_storey_lines`). |
| Depth charge (`/obj/item/depth_charge`) | 10 steel | Click an open-water tile next to you to roll it over the side (1 second), or load it into a rack. |
| Depth charge rack (`/obj/structure/depth_charge_rack`) | 15 steel | Holds 6 charges. Unbolted, a click swings it round; bolted, a click rolls one charge off onto the first tile past the hull in the direction it faces. Alt-click lifts a charge off. Dismantled, it drops its charges. |

A charge goes off 4 seconds after it hits the water, in the water column below
it (`depth_charge_storey_burst` in `torpedo_storeys.dm`). It cannot go over the
side onto a hull, a boat at periscope depth included. A submerged boat with a hull section within 2 tiles of the burst takes the
same blow as a mine under her keel (the frames within a tile of her nearest
section lose 25 plating on every side and she springs 2 leaks); one directly under it springs one
more. A dived built hull takes mine damage at her nearest cell. The burst stays under
water: it never harms anything on the surface. With no dived boat within 2 tiles, or
where the map has no water storeys, a charge only throws up a column of water.

Test: `tests/submarine/probe.dm` (anti-submarine checks).
