# Faction plans

Val (2026-12-22): factions should plan where to build before anything is
built, share the plan like the work board, and let members work towards it
themselves or through the characters who work while away. The same goes for
vehicles.

Code: `code/game/mob/groups/faction_plans.dm` and `faction_orders.dm` (orders with
no site). Tests: `tests/faction_plans/`, `tests/faction_away_orders/`. Player guide: `wiki/src/guides/Guide_to_Factions.md`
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
| `works` | none: the code is `C13WORKS/<key>` | `built` of `wanted` |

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

## Orders with no site

Val (2026-12-22): workers should fill any valid work order, place an ordered room
that has no site yet, and not build vehicles or buildings nobody asked for.

A row with `seek` set and no `z` has no site (`faction_plan_unsited()`). It is a
house sheet posted with **where members who work while away choose**, a ready room
from `room_plan()` (**Order a room**, one storey only), or a workshop (**Order a
workshop**). It gets its site one of three ways:

- a member pegs out a copy of the sheet (`faction_plan_sited()`), or builds the
  workshop anywhere (`faction_works_built()`, called by the recipe in `stack.dm`);
- a worker chooses it (`agent_control/faction_away_sites.dm`), and their name is in `picked`;
- a leader refuses a worker's choice with **Choose another site** while nothing
  stands there. The place goes in `refused` and the next one is at least 5 tiles off.

The site finder looks over the ground within the worker's leash once for each
search and counts the tiles in use, so any rectangle is checked in one step. It
keeps off roads, fields, stockpiles, pegs, registered plots somebody holds, all
plots of other factions, and 6 tiles round their stockpiles. Of what is left it
takes the place nearest a stockpile that can be walked to. A ready room's door
is turned towards the stockpile. An automobile workshop must be in plain sight of
one, and every land workshop needs 10 open tiles north or east of its bay. When no
place is found, `again` holds off the next search for ten minutes and `note` says
why on the board.

Workers build no workshop without an order. When an approved vehicle plan has no
workshop that builds it (`faction_works_for()`), or the faction needs a truck
(`away_truck_need()`), has fuel for it and has none, a worker walks to the work board
and proposes the workshop, with the reason in `auto`. It is not proposed
again for three days once a leader takes it down.

## Approval

Every proposal is announced by `announce_faction_plan()`
(`agent_control/agent_discord_requests.dm`): in chat to the leader and officers with
the plans power who are playing, and as a Discord notice to those who are away and
turned it on. They can approve it or take it down from Discord
([Discord bridge](agent-control.md)) with the same standing as at the board.

## Runways

A runway order (`faction_runways.dm`) is a building plan with no sheet: its code is
`C13RUNWAY/<across>x<long>`, and its pegs are of the kind `runway`. A worker's
`find_runway_site()` and `peg_out_runway()` give it a place; the building job lays it.

## For away workers

`find_building()` (`faction_away_building.dm`) works through the building plans in
this order, then the shared pegs nobody posted. Vehicle
plans (`CAR`, planes included, and `SUB`) are built by `faction_away_vehicles.dm` at the
workshops of `faction_presses()`: those members built (kept in
`recruitment_state()["works"]`), those a plan names, and those in sight of a stockpile.
A ship (`SHIP`) is built and launched at a slipway of `faction_slipways()` by
`faction_away_ships.dm`; `slipway_way()` finds the way the post must face for her.
An airship (`AIR`) is built by `faction_away_airships.dm` at an airship yard of
`faction_presses()`: `take_stock()` loads what she costs, and `lay_air_sheet()` builds
her in one go, as after a player's **Build her**.
A train (`TRAIN`) is built the same way by `faction_away_trains.dm` at a rail works of
`faction_rail_works()` (`lay_train_sheet()`); `rail_works_way()` finds the way an
ordered works must face for the longest posted train.
A rover (`faction_rovers.dm`, code `C13ROVER/<key>`) has no sheet: it is one of the rover
assembly bay's own models. `faction_away_rovers.dm` loads the bay's stock and calls
`assemble_for()`, as a player's choice at the bay does; `faction_rover_built()` counts and
records a rover whoever builds it.
`note` on the row says what a plan is waiting for.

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
