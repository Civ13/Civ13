# From 1903 to 1943: fuel, freight and industrial demonstrations

**Proposal.** This is for the Nomads/Persistence book-research path. Keep the
1903 and 1943 epoch IDs, existing material bills, saved research, and legacy
modes. Do not move the live epoch as part of this work.

## 1. Play a complete fuel run in 1903

Land oil flows only on the desert ground of Africa (and the Desert land);
elsewhere land springs run dry once the continent rates phase in
(`continent_land_oil_at`, about 86 flowing springs on Africa). Run the
reference playtest on Africa. Other lands reach fuel before 1943 by an
offshore rig (Combustion, available in 1903), the biofuel refinery, a hot
bulb engine on olive or fat oil, or barrels bought from an oil land. That
scarcity is the trade incentive; no step needs an oil land.

Use the existing wooden well over a working land oil spring, two
labeled barrels, a Combustion petroleum refinery with cable power, and a
vehicle whose engine accepts the selected fuel. Put the empty collection
barrel in the refinery first, then add crude from the other barrel. Select
gasoline or diesel to match the destination. Stop the refinery, collect the
finished fuel, and move it to a depot, vehicle or generator. Use a steam
engine on a coal heat source, a waterwheel generator or a wind charger to
power the refinery: no refined fuel is needed for the first batch.

Throughput: a land well pumps 20 crude every two minutes (#7789), the
refinery turns 10 crude a minute into 8 gasoline (7 diesel), so one well
keeps one refinery fed and a 250-unit wood barrel of crude becomes 200
gasoline. A 1000 cc four-stroke engine burns 0.6 gasoline a second at full
load. Size each trial to about one barrel of fuel.

| Step | Proof in a 1903 playtest |
| --- | --- |
| Extract | On Africa, find a flowing land spring, build a well, and collect crude in a barrel. No offshore rig or later technology. On another land, record the offshore or biofuel route instead. |
| Refine | Build and power the refinery without imported fuel. Load crude and produce a usable batch; no material is lost on a full output barrel. |
| Freight | Load, secure and unload the actual barrel at a different depot; no remote transfer or stock created from a manifest. |
| Use | Refuel a matching engine and complete a trip; verify its fuel reading before delivery and consumption during the trip. |
| Recover | Interrupted collection, dry source and incompatible fuel give useful feedback; save/reload does not refill any store. |

Start with barrels, carts, existing freight wagons or ships. Loading a bulk
tank is an improvement, not a prerequisite. [Offshore oil](../code/modules/1713/offshore_rig.dm)
adds capacity, not a required step. This draft fixes **Remove Barrel** so
interrupting collection leaves the output in the refinery. If another player or
a factory arm replaces the original barrel mid-action, the replacement stays put. Record the exact research, recipes,
materials and loading controls that a fresh settlement used, then put the
verified route in the wiki and a practice-room scenario. A source audit alone
does not establish that a new settlement can do this.

## 2. Make producing and trading worthwhile before 1943

- Add standing, player-authored requests at a depot or existing market stall.
  Start with quantities of fuel, steel, rubber, brass and cloth. Partial
  fulfillment is useful. Fulfillment moves actual items into storage and
  decreases the request by exactly what was accepted. The request does not
  produce stock, generate money, or require a live buyer.
- Give workshops repair jobs for pumps, engines and vehicles using player-made
  spares. Reuse existing recipes and repair hooks first; add standardized parts
  only when at least two machines can use them. Make parts worth stocking even
  without a standing request.
- Keep supplying a shop local to the building and in reach. Transport between
  buildings, floors without a physical link, or regions uses actual cargo.
  Geography should reward trade, but no action requires a minimum faction or
  account count.

Built: [standing requests](standing-requests.md) at freight depots and
[workshop spares](workshop-spares.md) for combustion engines and oil wells.

## 3. Demonstrate the technology before advancing

Keep both routes in the [era bills](era-bills.md). Completion by either route
advances the epoch once. Build the trials on the existing demonstration
system ([demonstrations.dm](../code/modules/research_tree/demonstrations.dm)):
add both nodes to `capstone_demonstrations`, so a book holding half the
chapter lets its carrier build a crude experimental kit that is unreliable
(4% mishap a check) and falls apart after 20 minutes. Adding a demonstration
turns off `capstone_bill_replaces_prototype`, so each capstone needs study,
bill and demonstration, like Steam Power and Electricity.

| Route | Trial | Evidence for completion |
| --- | --- | --- |
| Powered Flight | Fueled experimental light plane (kit: airframe sections and aircraft assembly, both gated by Powered Flight) | The plane stays airborne for a minute and lands intact. |
| Mechanized Warfare | Limited 1903 supply convoy (motor vehicles come from Automobiles, 1903 baseline, so no kit is needed) | A fueled motor vehicle carrying a loaded crate travels a set number of tiles. No combat required. |

Built: the flight trial needs a minute airborne on fuel, then a landing with
the wheels whole (a crash landing fails it); the convoy trial needs 30 seconds
of watching and 100 tiles with the engine running, fuel in the tank and a
crate with something in it aboard. Either has five more minutes to reach its
end. The recorder's notes do not stop when the vehicle moves them. The
experimental airframe controls, sections and pilot's seat assemble into one
experimental plane: the controls take the shortest time left, and when it runs
out the plane comes down if flying and its airframe and seat fall apart,
leaving the engine, tank and wheels loose. An experimental plane may lose its
engine during the trial (the same 4% a check) and crash-land. A save/reload
during a trial ends the recording, which is retried from the start; nothing is
credited until the trial ends well.

The game has no mail item or depot to validate a handoff against, so the
evidence is what the server can measure: time airborne, distance carried and
the cargo aboard. The recorder must stay within `DEMO_RANGE` (3 tiles), so
they ride in the plane or the vehicle; the help text says so.

The trial must not need anything it unlocks (tests/late_research already
checks this for every demonstration). Show the missing trial milestone
next to the study and bill, not as an unexplained refusal. Credit only a
successful handoff, once, with route/vehicle/cargo validation on the server;
failed trials can be retried. A copied book must not duplicate contributions
or demonstration credit. Preserve already completed research and worlds at
1943 or later. Test a save/reload between trial admission and completion,
and both capstones independently from a fresh 1903 world.

## Draft checkpoints

- [ ] Prove the onshore loop on a fresh playable 1903 world and record the recipe gates and player steps.
- [x] Add standing requests and verify stock conservation through partial deliveries and save/reload ([standing requests](standing-requests.md); conservation in the probe, save/reload by the depot holding them as objects, not yet replayed in a save).
- [x] Add both trials, prove neither has a circular unlock, and verify old saves and non-book modes (late research fixture; in-game flight and convoy runs still to play).
- [ ] Verify the player guide and practice scenario against the final controls.
