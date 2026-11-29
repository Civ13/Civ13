# From 1903 to 1943: fuel, freight and industrial demonstrations

**Proposal.** This is for the Nomads/Persistence book-research path. Keep the
1903 and 1943 epoch IDs, existing material bills, saved research, and legacy
modes. Do not move the live epoch as part of this work.

## 1. Play a complete fuel run in 1903

Use the existing wooden well over a working land oil spring, two
labeled barrels, a Combustion petroleum refinery with cable power, and a
vehicle whose engine accepts the selected fuel. Put the empty collection
barrel in the refinery first, then add crude from the other barrel. Select
gasoline or diesel to match the destination. Stop the refinery, collect the
finished fuel, and move it to a depot, vehicle or generator. Use coal or
another already available source to bootstrap refinery power: no refined fuel
should be needed to produce the first usable batch.

| Step | Proof in a 1903 playtest |
| --- | --- |
| Extract | Find a land source, build a well, and collect crude in a barrel. No offshore rig or later technology. |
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

## 3. Demonstrate the technology before advancing

Keep both routes in the [era bills](era-bills.md). Completion by either route
advances the epoch once. Study plus the current bill opens a narrow trial
recipe or assembly permission, not the full 1943 catalog.

| Route | Trial | Evidence for completion |
| --- | --- | --- |
| Powered Flight | Fueled experimental mail plane | A player flies and lands at a distinct local stop, then hands off actual mail there. |
| Mechanized Warfare | Limited 1903 supply convoy | A fueled motor vehicle carries a real supply load between distinct depots and unloads it at the destination. No combat required. |

The trial must not need anything it unlocks. Show the missing trial milestone
next to the study and bill, not as an unexplained refusal. Credit only a
successful handoff, once, with route/vehicle/cargo validation on the server;
failed trials can be retried. A copied book must not duplicate contributions
or demonstration credit. Preserve already completed research and worlds at
1943 or later. Test a save/reload between trial admission and completion,
and both capstones independently from a fresh 1903 world.

## Draft checkpoints

- [ ] Prove the onshore loop on a fresh playable 1903 world and record the recipe gates and player steps.
- [ ] Add standing requests and verify stock conservation through partial deliveries and save/reload.
- [ ] Add both trials, prove neither has a circular unlock, and verify old saves and non-book modes.
- [ ] Verify the player guide and practice scenario against the final controls.
