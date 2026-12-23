# Inter-region vehicle audit

Inventory started on 2026-12-03 from `master` at
`9459d78cffa9e2e07fc14c442eb8ae02b5035dd4` (BYOND 516.1689).

## Coverage matrix

The [December 10 update](#december-10-coverage-update) records changes since
this inventory started. Route support is separate from a tested round trip.

Each row identifies the input to exercise in a fixture or isolated game.
Variants that share a crossing still need a check when they change the
controls, propulsion, cargo, placement or ownership.

| Pass | Vehicle family | Crossing entry and restrictions | Coverage and next cases |
| --- | --- | --- | --- |
| 1 | Commissioned ships and steering-oar hulls, including sail, rowing, engines, submersible built hulls and multi-deck builds | Tiller **Sail over the horizon** at a linked edge or inset, **Leave these waters** where that menu is available, and tiller or chart-station voyages at landfall all use `hull_tiller.cross()`. Same-ocean wrap uses `sea_edge_wrap()`. Linked edges require an awake sailor and an eligible drive. Submersible built hulls must surface and refloat. | `tests/naval_carrier/voyage_hold_probe.dm` covers wake, timeout, stale hold, build and escrow refusal, in-place recovery, retry and accepted source departure with simulated peers. Run the connected tiller/oar controls, both linked and non-linked menus, chart **Turn back**, boundary wrapping, cargo and crew on every level, exact and fallback anchorage, and returned trips. |
| 2 | Rafts, dugouts, outriggers, motorboats and other eligible small boat variants | Steering or paddling into a configured narrows via `strait_edge_reached()` and `strait_boat_cross()`. The interval and boat codec must accept the crossing. No self-propelled ocean-edge path. Some can travel as cargo aboard a commissioned ship. | Inventory only. Use `tests/edge_crossings/strait_boats_probe.dm` and add refusal/retry with paddle, tiller and motor controls. Check unloaded versus refused cargo and blocked landing. |
| 2 | Modular frame boats, heavy ships, ramp landing craft and submarine axes | A wheel-operated frame ship uses `ship_frame_crossing.dm` at a linked sea edge with `edge_travel_oceans` enabled. A submerged submarine must surface first. Dock storage, beaching and depth changes remain local. | `tests/naval_carrier/frame_ship_crossing_probe.dm` exercises capture, reconstruction and the receiving berth search. Verify original controls and cargo after a refused live handoff and complete the round trip in two isolated worlds. |
| 2 | Modular aircraft, including workshop airframes, trainer, light/cabin/cargo, airliner, twin/jet, rotorcraft and gliders | Pilot flies into the configured edge via `air_edge_fly_on()` and `air_cross()`. Airborne helicopters delegate to the same check. Gliders have no fuel supply, and the crossing refuses an attached tow. Geography, altitude and the bounded vehicle codec constrain which airframes can cross. | `tests/aircraft/crossing_recovery.dm` exercises the fixed-wing edge controller with simulated wake timeout and escrow refusal, original column and seats, movement, retry and stowed cargo. Run actual client controls, additional airframes, destination rejection and blocked anchorage separately. |
| 2 | Commissioned airships and pedal airships | Commissioned helm **Set out on a voyage** via `airship_voyage_menu()` and the whole-party airship gate. Pedal airship is a separate local vehicle with no voyage gate. | An isolated native helm fixture reaches simulated escrow, preserves the original helm, hull, crew, lift, and nested cargo after refusal, and can steer away and retry. Still open: connected helm input, timeout, two-region arrival in clear and blocked sky, and a pedal airship at a linked edge. |
| 3 | Powered rail, attached consists, and station journeys | Forward throttle from an occupied cab into a compatible rail end through `train_edge_reached()` and `train_edge_cross()`. Steam, diesel, electric and tram routes share this entry. Station boards supply a separate passenger journey. A loose car or a train without a qualified cab operator cannot start a consist crossing. | Native refusal and retry preserve the original consist. Check loaded cargo and other cab orientations. Use `tests/train_edge`, `train_transfer_codec` and `train_escrow` for track alignment, blocked tracks, capture and custody. |
| 3 | Party train and scenario rail | Passenger **Start** at a party railway station uses `party_train.dm`. Scenario trains and shuttles have map-specific rules. The proposed Rail Yard hub vehicle departure is unimplemented. | Compare passenger transfer/return against a drivable consist. Verify scenario boundaries in their actual map metadata. |
| 4 | Modular ground vehicles, including road cars, trucks, rovers and armored/tracked vehicles | Drive forward into a matching land edge via axis movement, `ground_edge_drive_on()` and `ground_edge_cross()`. Driver, permitted axis and exact vehicle codec required. Reverse and hitched rover trailers are excluded. | The native probe drives wheeled and tracked road chassis to a linked border. It exercises wake timeout, preflight refusal, escrow refusal and accepted source handoff with original controls, passenger buckle and loaded boot. Check connected-client input, conventional heavy vehicle codec admission, rover trailers, additional edges and two-region arrival. |
| 4 | Draft carriages/wagons, chariots, bicycles, pulled handcarts and mounts | Carriage driver hits the edge via `region_edge_reached()` and `region_edge_drive()`. A supported bicycle at the edge calls `region_edge_step()`, which dismounts the rider and packs the bicycle. The walking edge also carries a compatible pulled cart or a supported ridden or led animal. | Inventory only. Extend edge fixtures for cart attachment, cargo, wheel/driver identity, draft team and clean return. |
| 4 | Legacy motorcycles and forklifts | The outward edge movement in `transports.dm` uses `region_edge_motorbike.dm` for supported motorcycles, forklifts and flying mops. A modular motorcycle axis has a separate refusal. | `tests/bike_crossing/probe.dm` covers the dedicated codec. Verify original controls after refusal and compare forklift cargo on a two-region trip. |
| 5 | Crewed landers, modular crew rockets, landed return craft and capsule hatches | Launch from ship/lander controls at a configured pad via `launch_prompt()` and `launch_on()`. Orbit launch and return use launch/landing selections or the capsule hatch as applicable. | Start with rejected readiness, save and escrow for original launch controls and fuel. Then test successful launch, blocked touchdown, return and shared cargo/custody. |
| 5 | Uncrewed rockets and orbital freighters | Modular cargo rocket uses its launch action, `launch_cargo()`. Freighter uses its launch action or the standing freight dispatcher, `launch_freight()` and `route_launch()`. Survey-probe launch updates survey state. | Test held receivers, invalid loads, retry, scheduled dispatch and exactly-once cargo arrival. Compare with a survey-probe launch. |
| 5 | Built orbital spacecraft and satellite launchers | Orbital chart helm `depart()`/navigation/`arrive()` shifts a ship between lane and berth slots in the same world. Satellite launches update local survey/station state without sending a vehicle to another world. | Local comparison. Check failed berth/slot allocation leaves helm, crew and cargo usable and follow-up local navigation works. |
| 6 | Other local movers and carried equipment | Tethered balloons, hand-held drones, map transport machinery and magic rides have local movement/control paths. Ship cargo, a shore dock or storage abstraction can move objects through its own entry without vehicle self-travel. | Compare with an ordinary blocked edge and a local movement control. Check scenario or subtype exceptions before closing this row. |

## Acceptance checklist

- [ ] Start with the real player-facing entry. Record source revision, map
  link, vehicle subtype, operator, cargo and exact fault phase.
- [ ] For wake refusal, timeout, player cancellation, late preflight or
  escrow refusal, prove the original control can be used, release the
  hold, move away from the edge and retry. Check a stale operation cannot
  release the hold on a newer operation.
- [ ] Verify the original object identities before departure and compare
  route/chart, charter or papers, engine/gear/brake/anchor state, passengers,
  cargo and couplings. Include a remote refusal during the request.
- [ ] For arrival failure after escrow, test occupied footprint,
  reconstruction failure and the family's return or recovery behavior.
  Check there is one vehicle or intact recovery record and one copy of
  each passenger and cargo item.
- [ ] For success, test the first and subsequent passengers, departure
  cleanup, linked-edge placement, controls and onward movement. Test
  unattended travel where the entry supports it and verify deliberate
  non-crossers as comparisons.
- [ ] Check save/reload at the last source checkpoint and after reassembly,
  plus reconnect and retry for controls and movement. Saved seat occupancy
  is tracked by the separate audit.
- [ ] Keep simulated transfer and headless native evidence separate from
  Dream Seeker input and two-region evidence. Run only isolated fixtures
  or authorized loopback gameplay.

## Rail pass update

| Entry | Verified | Next checks |
| --- | --- | --- |
| Forward throttle from the original locomotive cab at a compatible edge | The headless probe exercises the real reverser and throttle, followed by the crossing continuation. Timeout and escrow refusal preserve the flatbed, secured freight, original cab and passenger buckle. The consist can back away, return and complete a source handoff on retry. | Connected-client admission, multiple locomotives and rear cabs, blocked destination anchorage and checkpoint replay. |
| Legacy storage wagons | The native codec fixture covers the base wagon, mining cart, tender and covered wagon. All four pack an empty bin or supported freight inside it. An unsupported item refuses departure. Earlier checkpoint cargo that wasn't captured stays on the source tile during replay. | Exercise loaded and empty wagons through connected-client rail crossings. |
| Other rail routes | Unmanned, reverse and uncoupled-car approaches cannot start a powered rail crossing. Party-train stations keep their separate entry. Electric locomotives and trams use the powered rail entry; arrival prefers a live overhead line, and any unpowered arrival needs a local connection or a tow. | Exercise the other supported steam and diesel consists and compare with the station passenger route. |

See [rail edge travel](train-edge-crossing.md) and
[`recovery_probe.dm`](../tests/train_edge/recovery_probe.dm) for the source
departure checks. Dream Seeker and two-region play remain open.


## Keyed road vehicle arrival

The route and vehicle payload have two separate responsibilities. The road
crossing codec carries the vehicle's lock identity and generation, and the
character item codec carries the original key. Ignition also requires an
authoritative committed lock record for that generation. Each region has
its own lock store by default; rebuilding the vehicle does not transfer
that record.

The isolated ground placement probe exercises the original issued key and
real ignition against two separate store directories. It verifies the
lock identity on the rebuilt vehicle and on the transferred key, then
checks that the same engine starts when its committed record is available
and refuses when it is not. This models the storage boundary, not a trip
between two running DreamDaemons. Aircraft also use the lock service, but
the two-store aircraft arrival has not been tested in this fixture.

Road departures check the original region's committed lock before putting
the vehicle into the handoff. An ongoing locksmith job or an unavailable
source lock record leaves the original vehicle, controls and cargo at the
source. This is not a destination-side guarantee.

### Transferring responsibility for the lock

Do not treat a matching pair of vehicle and item manifests as authorization
to create an ignition record. A follow-up needs to bind the source's
committed lock generation to the same vehicle and trip as the existing
crossing custody, and confirm the destination can accept that authority
before removing the source vehicle. A refused or interrupted crossing
must leave the original key and vehicle usable at the source. Test
rekey, tamper rejection, repeated delivery, restart, and a return trip
between independently running regions. A writable shared directory is
not a substitute for a single writer or transaction ownership.

Build the next step around the transfer coordinator, not around access to
another world's files. The existing train lease is an example of a route
reservation, not a vehicle lock record. Before accepting a keyed departure,
reserve the vehicle ID and current lock generation for the exact source,
destination and transfer. If the reservation fails or cannot be checked,
keep the vehicle on its original turf. An accepted transfer and its
destination lock must have one durable custody decision. Arrival may
install only that committed generation and must be safe to replay;
destination rekey advances authority instead of reviving an older source
record on return. Include rollback checks on both sides of the source
removal and destination import checkpoints before enabling keyed handoffs
between independent stores.

### Coordinator migration and relay

Keyed departures first reserve the exact vehicle and generation, route,
channel sequence, intended removal effect and serialized manifest. Each
agent reads its own local vehicle-key service directory, not a peer's
directory. The source reads the newest committed profile; the receiving
agent verifies the incoming fence and that its local checkpoint can accept
the generation. A refusal or an unanswered preflight keeps the original
vehicle and crew at source. Abandoned pre-removal requests retire without
consuming their sequence.

After the source lists removal in a successful save, the normal transfer
relay proceeds. The lock changes regions on the coordinator's durable
COMMIT decision. At the receiving region DreamDaemon installs the committed
generation in its local two-slot key journal before importing the vehicle.
A destination journal failure leaves the trip pending without crediting it.
Copies remain valid for that generation; a rekey advances the generation,
and only the current region's independently checked committed profile can
advance the coordinator's record on the next crossing.

For a managed Persistence group, opt in only after all regions support the
handoff and the host has reconciled the group. Stop the coordinator and all
regions first, finish or explicitly recover pending trips and locksmith
jobs, back up the coordinator database and original key stores, and copy
each region's `data/vehicle_key_service` into `DIR/<region>` (including an
empty directory for each enrolled region without locks). Use only verified
latest checkpoints from that stopped group, not a mixture of backup
generations. Run the coordinator once with the existing database and both:

- `--import-frozen-vehicle-locks DIR`
- `--vehicle-lock-checkpoint-epoch EPOCH` (the current coordinator epoch)

The directory names must match the full enrolled roster. An uncommitted
newest slot, conflicting vehicle identities, or an epoch mismatch blocks
the entire import. A repeated import cannot roll back generations. Key files
saved on Windows have CRLF line ends; the checks accept them as they are, so
copy the stores without converting anything. Set
`"vehicle_lock_handoffs": true` and regenerate managed region configs; when
the agents restart, each agent then receives only its own local key-store
path. Standalone Persistence agents use `--vehicle-lock-root`. Do not
restart worlds or enable this feature on a live group until the cutover
has been independently verified. Preserve the coordinator database together
with the matching region stores during backup and recovery.

### Linked-edge ship anchorage and blocked arrivals

The linked-edge search checks the existing two-tile grid and then the skipped
positions. This allows a wired hull to use a fitting berth one tile away.

With the updated game and transfer agent, a committed inbound ship stays in
transit with its crew and cargo while no berth fits every deck and hold.
A main-deck-only hull only needs water that fits that deck, even with wiring.
The world retries during its normal transfer poll. It validates the whole group and commissions the
hull before applying the placement effect. The destination save has to include
that exact placement attempt before the agent reports arrival and queues the
passengers' destination home. An interrupted, unsaved placement can retry
after the destination reloads; requests queued before that reload cannot claim
placement afterward. A released witness cannot record an arrival.

The managed path does not change how a refusal sends a ship back to its source,
and older transfer agents still use the legacy behavior. Test a blocked
crossing and a retry on two running regions before any live rollout.

## Commissioned submarine wiring

The surfaced route may carry a built steel hull's wired diving station.
Native coverage uses a surfaced steel hull with a real cable, ballast,
sealed compartment and partially depleted air bank. It packs and rebuilds
the hull, verifies the connections and then dives and refills on the
destination layout. This does not add direct travel to pen-built
submarines or allow a commissioned hull to travel while submerged.

The save-backed inbound placement applies to surfaced hulls carried in the
same ship manifest. Pen-built submarines and legacy return paths are separate.

## December 10 coverage update

Reviewed against master at `0399dd0618` with BYOND 516.1689.

| Route or load | Current contract and evidence | Next check |
| --- | --- | --- |
| Built hulls, mounted electrical fittings and crew cargo | A fitted sump has a bounded wiring record. Managed ship arrivals wait for a fitting berth and save before crediting crew. The recovered December 4 two-world test passed on the historical `9907440fcb` branch. That test predates the merged inbound save protocol and used [the production ship codecs](ship-crossing.md) with synthetic crew records. | Exercise the current save-backed protocol in two running regions, including restart after blocked placement. Keep the legacy return fallback in view. |
| Built-hull fuel at overlapping storeys | The native crossing probe reproduced a main-deck engine arriving unfuelled when an upper storey held a spare engine and loose barrel at the same coordinates. Rebuilding the original engine entry with its own storey's fuel restores its power to the upper lamp. | Test the fuel layout through a connected voyage. Tanks sharing one storey and tile still use the existing offset-based record. |
| Walking, pulled carts and carriage loads | The walking edge carries worn and held items through the bounded item codec. `region_edge_cart_record()` tracks pulled-cart cargo IDs for replay. `region_edge_wagon_record()` carries eligible draft animals and bounded cargo in closed crates. Carriage passengers dismount and cross on foot. See [the land edge rules](edge-crossings.md). | Compare the same nested pack on foot, in a pulled cart and in a carriage crate. Check source refusal, replay and condition on arrival. |
| Narrows and small craft as deck cargo | The small-craft edge has its own helm entry, and suitable small boats can also ride a commissioned ship as cargo. `smallcraft_crossing_probe.dm` covers the helmsman, a supported deck load, fuel and refusal when another passenger is aboard. | Compare the same load on the two routes, including the outboard, fuel, any additional rider and a blocked berth. |
| Road and fixed-wing ignition | The coordinator handoff described above is on master. Independent key stores still need enrollment and the documented opt-in for the intended route. | Exercise a keyed round trip with independent stores and ordinary ignition after restart. |
| Rail freight | Powered stock can cross with its attached consist. The freight codec covers nested containers, secured flatbed crates and supported cargo inside legacy wagon bins. See [the rail freight rules](train-edge-crossing.md). | Compare a nested load in a secured flatbed crate and an internal wagon bin, including source refusal and a restart between placement and credit. |
| Route infrastructure | Map gates, fixed dock infrastructure and service-owned ledgers stay with their region. A live shore tether does not travel with onboard wiring. | Record a real carrier option separately whenever a movable object lacks self-travel. |
