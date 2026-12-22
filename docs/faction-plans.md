# Faction plans

Val (2026-12-22): factions should plan where to build before anything is
built, share the plan like the work board, and let members work towards it
themselves or through the characters who work while away. The same goes for
vehicles.

Code: `code/game/mob/groups/faction_plans.dm`. Tests:
`tests/faction_plans/`. Player guide: `wiki/src/guides/Guide_to_Factions.md`
"Plans: what to build next".

## What a plan is

A row in `map.faction_recruitment["plans"][faction]`, in the leader's order.
It holds the design code of one sheet and its site. The faction's work board
(`faction_work_orders.dm`) lists the rows to members standing at it.

| kind | sheets | record of what is left |
| --- | --- | --- |
| `building` | house, railway, waterworks | the pegs (`docs/build-markers.md`); the plan's `id` is their `set_id` |
| `vehicle` | ship, submarine, vehicle, airship, train, spacecraft, rocket | `built` of `wanted`, and the workshop it is laid down at (`at`) |
| `structure` | any other sheet | as a vehicle |

- **Posting** needs the drawn sheet in hand at the board. A building must be
  pegged out first. A vehicle sheet may name a place, marked from its menu
  (`mark_build_place()`): the workshop, slipway or rail works beside the
  player, else their tile.
- **Status** is `proposed`, `open`, `paused` or `done`. The leader and holders
  of the `plans` office power post straight to `open` and approve proposals.
- **Pegs** are shared with the faction while the plan is not a proposal. While
  a plan is posted and unfinished its pegs can't be pulled, hidden or moved
  from a sheet (`faction_plan_site_locked()`, `faction_plan_redrawn()`).
- **Copying** puts the drawing and its site on a blank sheet, so any member can
  peg out the next storey.
- **Finished** plans leave the board after three days.

## Progress

`count_faction_plan()` counts a house from its drawing, because storeys nobody
can stand on yet have no pegs, and other buildings from their pegs. It runs
when a peg notices something was built (`faction_plan_touch()`), and when the
board is read while a member is near the site. The board is not a remote view:
damage nobody has seen is not on it.

A press or slipway building the sheet is read for its pieces. The automobile
workshop family, the slipway and the rail works count one built when they
finish the sheet (`faction_plan_finished_at()`). Other yards leave that to
**Mark one built**.

## For away workers

`find_building()` (`faction_away_building.dm`) works through the building plans in
this order, then the shared pegs nobody posted. Vehicles are not built by them yet.

| proc on `map` | use |
| --- | --- |
| `faction_open_plans(faction)` | approved, unfinished rows in order |
| `faction_plan_rank(faction, set_id)` | place in that list, 0 to leave the pegs alone, null when they were never posted |
| `claim_faction_plan(faction, id, owner, name)`, `release_faction_plan(...)` | one builder per vehicle; a claim lapses after a day |
| `faction_plan_laid(faction, code, workshop, owner, name)` | a sheet was laid down some other way than by hand |
| `faction_plan_vehicle_built(faction, id)` | count one finished |

## Not checked

The board section and the sheet menu line have not been seen in Dream Seeker,
and no plan has been through a full world save and load.
