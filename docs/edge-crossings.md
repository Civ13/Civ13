# Walking between connected lands

Where one land mass is split over two regions, players walk off the shared map
edge and come out on the facing edge of the neighbouring region. Keep walking
straight outward at the border to cross without a menu. Walking along the
border does not cross. Mounts, one led animal, a pulled
hand cart, a bicycle, a motorcycle, forklift or flying mop and a carriage go with them (see
[americas-regions.md](americas-regions.md)).

## The links

Only land links are walked; seas are crossed by ship or plane
(`continent_layout`, [world-links.md](world-links.md)).

| From | Edge | To | Edge |
| --- | --- | --- | --- |
| northamerica | south (isthmus) | southamerica | north |
| europe | east | asia | west, northern 55% |
| africa | east, northern 32% (Sinai) | asia | west, southern 45% |

Gaia is an island and has no walking link. The Bering Strait is sea, and the
North America map has no land on its west edge, so Asia and North America are
linked by sea and air only.

## Where the links live

The links are in the world links table, `tools/world_links/world_links.json`
([world-links.md](world-links.md)), keyed by region id. The surface level walked
is still the map's `edge_crossing_z` (default 1). A fixture outside the earth
group can set the same shape on its map metadata:

```dm
edge_crossings = list("east" = "asia")                      // the whole edge
edge_crossings = list("west" = list("africa" = list(0, 0.45), "europe" = list(0.45, 1)))
```

A side names one region for the whole edge, or a list of region id =
`list(from, to)`: the stretch of the edge leading there, as fractions of its
length counted west to east or south to north. A walker on dry ground of the
stretch, or wading up to four tiles beside it, can continue outward. Where they come out is
matched by the share of the stretch's dry tiles they were along, so a walker on
land arrives on land even when the two edges have different coastlines; the
nearest free dry tile three or more tiles in is used.

Every link must be answered on the facing edge of the other map.
`tests/edge_crossings/test_edge_crossings.py` checks that, that both stretches
have dry ground, and that the walked level is the map's surface.

Both regions must be in the same shard group (the earth group's ids:
`europe`, `asia`, `africa`, `northamerica`, `southamerica`). The
far region must be up or asleep, as for any region travel.

## Underground

`code/modules/persistence/region_edge_deep.dm`. The land links hold below the
surface too. Every underground level has a bedrock rim along the map border, so
underground the edge is the row just inside the rim. A walker who digs a
tunnel out to the rim on a linked stretch can continue outward as on the
surface, and the crossing record carries a fourth field, the depth.

- The place along is counted over the whole stretch, since there is no dry
  ground to count underground.
- On arrival, that depth of the far land is added if nobody has dug down to it
  yet and it is the next level down (`underground_create`). The tunnel is then
  dug in from the rim to three tiles inside it, so the way back is open.
- Hot rock, lava, water and anything solid are never dug into: the walker comes
  out at the nearest place along the stretch that is clear of them, or on the
  surface when no tunnel can be dug or the depth cannot be reached.
- Carriages do not cross underground.
- The open-air levels have no walk links, because nothing stands at the same
  height on the far side. Planes cross there (`aircraft_edge.dm`).

The probe is `tests/edge_crossings/deep_probe.dm`:

    python3 tests/ecology_spawning/run_linux.py . tests/edge_crossings/deep_probe.dm 300

## Trains

A train driven to the end of a line at a linked border drives on over it
whole: see [trains over linked map edges](train-edge-crossing.md).

## Vehicles

A car, truck, bus, halftrack, traction engine or rover driven forward off a linked border drives on into
the land beyond (`code/modules/1713/machinery/modular_vehicles/ground_crossing.dm`).
It goes the way a plane does: the stopped vehicle is packed by the bounded
vehicle codec (`extraction_vehicle_codec`, as garages store it), the driver
carries the record, and everyone aboard leaves in one transfer. The
far land builds it on open ground three tiles in from the facing edge, matched
along the border as a walker is, facing on, with the driver back at the wheel
and the crew aboard. An engine that was running when it set out starts again
for the driver if it has fuel (record field `engine_on`, optional, so older
records still load).

Loose items anywhere on the vehicle's tiles (a boot table is not needed) ride
as cargo with their nested contents, through the extraction equipment codec,
and come back on the same tile: at most 8 loose items and 32 size units.
Up to four shut, standing crates and closets ride along whole with what they
hold, as generic travel records (`region_travel_generic.dm`, the same records
a ship's deck cargo uses), in the optional record field `structures`
(`dx`, `dy`, `entry`); each comes back on its own tile. An open crate, a
wall-mounted closet, a fifth crate or one holding something the generic
record cannot keep is refused by name. Crates on a parked vehicle that is not
crossing are still refused. Loose things the equipment codec cannot store
(ammunition belts, for instance) cross the same way as whole generic
records, as do shell racks, radios and lamps standing on the vehicle; with
the crates, at most 16 such things ride one vehicle. Spare fuel tanks and
too many loose items keep the vehicle here. The driver is told which thing
to unload. Nothing is deleted.

Turrets cross whole (`extraction/vehicle_turrets.dm`, optional record field
`turrets`, at most two): the turret's type, facing, aim and damage, the guns
mounted in it as generic records (a loaded shell or a belt in the machine
gun stays loaded), and its gunner's, loader's and commander's seats. The far
land builds a new turret of the same type, removes what its maker fits in a
new one, and mounts the carried guns and seats again. A turret seat taken by
someone who is not crossing keeps the vehicle here. A gunner's controls stay
with the seat; the arriving seat has its own.

Parts also carry their wear (optional scalars, so older records still load):
the axis's battery charge, a frame's headlight and any breached walls
(`breached`, what each wall was before it was shot down), and each wheel's or
track's condition and upgrade.

A vehicle the codec cannot pack, or a crew member who cannot travel, keeps it
here. The driver is told why and another attempt can start after 30 seconds.
While the destination wakes or records the trip, the vehicle, crew and cargo
stay in place. A refusal leaves the original controls, engine and buckled
passengers in place. The source removes the vehicle after the whole party is
accepted. Reversing into an edge never crosses. Bikes, carriages, small boats,
built hulls, frame ships and planes cross their own ways (motorcycles, forklifts and mops:
`region_edge_motorbike.dm`, probe `tests/bike_crossing/probe.dm`). A modular
vehicle on a motorcycle axis is refused at the edge with a message.

Tanks and other armoured (`axis/heavy`) vehicles cross like cars, with
their tracks, turrets and racks (probe `tests/heavy_crossing/probe.dm`:
Panzer IV and BTR-80), but are never put into vehicle storage. A traction engine carries its steam engine
and its furnace's fuel and flame. Loose items anywhere on the footprint ride
as cargo with their nested contents, within the cargo budget and the
equipment codec's supported items; anything else crosses as a generic
record, as above. An engine that was
running when the vehicle set out is started again for the driver on arrival.

Frame ships (a rudder axis on ship frames: hand-built boats, landing craft,
submarines on the surface) sail on over a linked sea edge
(`ship_frame_crossing.dm`). They use the sea links and the host's
`edge_travel_oceans` option that built hulls use (`ship_edge_crossing.dm`),
and the ground crossing's gate and record, with an optional `sea` field
(arrival side, fraction along it). The helmsman is whoever stands at her
ship's wheel. Nobody at the wheel, or a submerged submarine, keeps her here
with a reason. The codec packs her up to 13x13 tiles and 64 frames with her
masts and their sails (canvas wear, set or furled), her wheel, her anchor,
engine and tank, a submarine's ballast station and fittings, and her name,
class, stripes, battery and air bank. Deck cargo, crates and lockers ride as
for cars. She comes out on free deep water off the facing edge
(`sea_edge_anchorage()`), with the helmsman back at the wheel. Frame ships
are never put into vehicle storage; a boathouse keeps them. Probe:
`tests/naval_carrier/frame_ship_crossing_probe.dm`.

Planes also carry where their airframe damage lies (optional `sections`),
and each section's blade wear and cracked canopy (optional scalars).
A turret record may carry `turret_x` and `turret_y` (a converted car's
centred turret).

Checks: `ground_crossing` offline suite (`tests/ground_crossing/test_sources.py`)
and the native probe
`python3 tests/ecology_spawning/run_linux.py . tests/ground_crossing/probe.dm`
(also `car_family_probe.dm` for cargo, refusals, premades and the engine),
and `tests/heavy_crossing/probe.dm` for heavy vehicles and deck cargo.
