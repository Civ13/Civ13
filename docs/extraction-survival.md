# Extraction survival implementation

## Current integration target (2026-10-15)

The requested scale is up to 64 mixed PMC and Scav players, with capacity for at
least four PMC teams of four. This is a design target, not the current admission
limit: `mode.dm` still caps distinct round participants at 32, and the existing
map supplies 16 private rooms. Increasing one limit alone cannot establish the
requested capacity. Room allocation, account exclusion, group deployment and
round settlement must be checked together. Four-person teams do not imply that
solo players or smaller consenting groups must be rejected.

There is no existing TDM map selected as the safe-house hub. Design an original
hub and generate its repeated private-room layout so capacity can grow without
hand-copying map tiles. Keep every z-level the same dimensions. The current
mission-floor guards deliberately exclude private homes on z2 and the public
hub on z3; a new layout must preserve those boundaries or explicitly revise and
test the affected guards. A larger visual footprint does not by itself expand
account, equipment, NPC, container or insurance budgets.

The remaining shared interaction work is extraction-only sequential searching
across inventories and timed transfers to or from external inventories. Moving
items within the same player's equipped inventory is exempt from that transfer
delay. Searches and waits need cancellation and post-wait checks against the
actual actor, target, access and item identity before movement. Reuse the shared
interaction rules for faction-war modes where appropriate; their scope must be
explicit rather than changing all inventory movement as a side effect. These
requirements are not reported as implemented or natively verified here.

### Recovery ownership boundary

The ordinary saved-body recovery PR stack does not complete extraction restart
recovery. Admission in `mode.dm` assigns a runtime `extraction_session` and sets
the body to `should_save = FALSE`. Extraction equipment and garage graphs have
separate account-journal ownership. A restored human body alone therefore does
not establish an active account session, its room, raid settlement or item
custody, and must not trigger a second account-graph materialization.

Compose the extraction recovery hooks with the current persistence preflight,
metadata restoration, HUD exclusion and export-frame guards. Do not replace
those shared files with their older extraction-branch versions. The custody
fence and constructor-ledger proposal remains a separate integration contract;
see [the persistence hook proposal](extraction-persistence-hook-proposal.md) and
[custody audit](extraction-custody-fence-audit.md). Acceptance needs interrupted
save/import cases, preserved identities and aliases, account/session rebuilding,
replay rejection and absence of duplicate physical gear. Bounded fixtures and
ordinary Nomads recovery do not establish cross-server ownership or a long-lived
extraction world.

## Existing implementation and evidence

This mode is under implementation and has not received playable acceptance.
Connected vehicle acceptance remains incomplete. Paid party-vehicle exit fees
pass isolated native regression verification; connected-client acceptance remains pending.
The vehicle transfer helper preflights a stopped,
unoccupied car and a clear floor footprint, then moves its existing parts and
nested controller, steering and wheels. It rejects loose footprint cargo and
preserves the actual tank, fuel and wall condition. A bounded explicit vehicle
codec now persists one car graph through the account journal. Three native
processes verify ordinary reload, condition/fuel preservation, durable removal
and stale revision rejection. Interrupted debits remain quarantined; explicit
offline loss settlement forfeits the uncertain garage with an audit receipt.
An omission control proves the test detects retention of that previous garage.
Account admission now restores an acknowledged car into its bounded private
bay. Stash and garage condition checkpoint in one account transaction; tank
parts are excluded from loose stash. A blocked bay exposes no partial account
restoration. Release saves before retiring top parts and contained controller,
steering and wheels. Moving, occupied or displaced cars block save/release.
The private terminal sells a Piccolino for 25 uninsured workshop parts after a
paid level-two house upgrade. A clear bay and a confirmed, unchanged stash
revision are required. Payment commits before the production factory creates
the car, without fuel. Completion records the actual car graph in the next
account revision; reconnect restores that acknowledged graph once. Pending
construction quarantines the account on restart. Explicit offline forfeiture
records the purchase identity and receipt, without refund or car reissue.
A payment-retention mutation control detects keeping spent parts in the stash.
Boot tiles now accept up to eight equipment roots and 32 total size units,
including nested contents. Size uses each approved type's initial item size.
Cargo saves its original equipment identities, condition and provenance beside
the car graph, and cannot also appear in the stash. Reload validates boot
positions and car/cargo identity collisions before constructors run. A changed
nested cargo graph invalidates a previously captured transfer.
The terminal now deploys a solo PMC car. A clear raid footprint and stopped,
empty seats are required before the account atomically debits the car, cargo
and carried loadout. The original parts move into the raid; brought-in cargo
loses found-in-raid status. Normal exits offer vehicle extraction for the
session's parked car or a nearby registered looted car within four tiles. Car, current boot cargo and carried
equipment credit together before the original parts return to the clear bay.
Cancellation, running engines and occupied bays leave raid ownership intact.
Death/session release leaves the actual car in the finite raid; reconnect
cannot reissue it. Remaining raid cars retire after round insurance settlement.
Native process checks cover interruption before physical deployment, after
acknowledged extraction credit and during uncertain credit. Account parts and
nested equipment are excluded from world-save ownership with `should_save`.
Looted-car credit verifies the actual registered controller and exact current
graph, and rejects an identity already acknowledged by another account.
Occupied driver/passenger extraction now asks every seated rider for consent.
It binds their account and carried graph, unloads consenting riders at the exit,
then waits and revalidates the unchanged car, loadouts and clear private bay.
One shared receipt credits each rider's own loot and only the driver's garage
before relocating the actual car and sending each player to their own house.
Declines preserve occupied seats; cancellation after unloading leaves everyone
in the raid. This is isolated transaction evidence, not playable acceptance.

Isolated native tests cover account storage, nested equipment restoration,
bounded NPC combat, extraction cancellation, private rooms and hub navigation.
Existing Factory mode stays available unchanged. Stack transformations and
playable acceptance remain pending. The required genuine concept video has
not been recorded.

The shared concourse terminal offers a server-wide vote for the next round:
Industrial District, Modern City Extraction, Alleyway or Bank Robbery. Only these existing map files
are accepted. Voting records a choice; the map-switch process waits until the
finite raid has finished durable stash and insurance settlement. The terminal
also returns players to their private house. Starting a vote requires an empty
carried inventory and a conscious account owner in the concourse.

The launcher replaces an explicitly marked map-selection block with one
unconditional include. This avoids leaving a selected TDM map inside the
inactive extraction compile conditional. Offline tests exercise the rewrite;
the catalog check compiles the actual catalog environments with BYOND 516.1681.
The mode fixture records the switch request through an injected adapter and
does not deploy, restart production or establish graphical menu acceptance.

The private-house terminal offers raid groups of two to four players. The
leader invites each member, who must accept and ready their own loadout in
their house. Groups share a PMC or Scav faction and expire after five minutes.
Membership changes, withdrawal, condition changes or a new stash revision
invalidate readiness. The leader starts deployment only when every current
member is ready. Each member may authorize their own paid insurance quote instead
of uninsured readiness. Readiness reserves no money: the exact premium is debited
with that member's loadout in the shared deployment receipt. A changed quote or
physical garage invalidates deployment before any account debit.

A PMC leader may select their saved garage car for group travel. That selection
invalidates every ready vote. Each member explicitly agrees to ride when readying;
the selected car identity and exact snapshot bind that consent. Deployment checks
actual stopped-car seats and a clear raid footprint, includes the leader's garage
debit in the same shared receipt, then moves the original car and buckles the
original players into separate seats. A two-seat car cannot carry three members.
Interrupted shared deployment cannot restore a second garage car on reconnect.
Passenger return uses the same forward journal with separately validated
raid-to-home projections. Three native processes exercise eleven interruption
points for deployment and return; incomplete receipts gate all participant
accounts, and exact acknowledged return replay does not credit again.

The paid-return extension records an integer exit fee per rider in
that same receipt. Each rider sees the quote before consenting; a changed quote
or an unfunded rider cancels the attempt before account settlement. The return
planner subtracts the fee from a copy of each account, and recovery validates
the exact projection before replay. Older receipts without a fee retain their
zero-fee interpretation. Native BYOND 516.1681 checks cover insufficient funds,
consent changes, exact debits, forged refunds, interruption recovery and replay.
The fee-debit omission control fails at the intended projection assertion.

The group journal reuses exact forward settlement beneath `_settlement/groups/`.
It validates every home-to-raid projection against the same pure debit planner
used by individual raids, then commits all debits before moving any member.
Existing item atoms move together to one raid spawn. Account access is gated
throughout the commit. A failure before the shared receipt leaves everyone home;
a failure after durable intent locks participants and account access. On restart,
complete recorded projections finish forward and interrupted raids forfeit their
issued gear. An unknown initial intent remains blocked for explicit recovery.
Recovery never reconstructs issued gear as a second copy.

The mode fixture checks four real human constructors and original gear atoms,
consent races, readiness changes, member replacement, mixed paid/uninsured
loadouts, physical premium retirement, live access gates and independent
extraction. `--probe groups` runs three native processes across
eleven journal/account interruption points, including initial and final receipt
writes with a paid member. Its debit, visibility and forged-premium negative controls must fail at the intended
assertions. These checks do not establish connected invitation dialogs, client
movement/rendering or production restart acceptance.

## Milestones and dependencies

1. Durable account snapshots, revision checks and interrupted-transfer barriers.
2. Bounded equipment graph, raid ownership transfers, death/restart forfeiture,
   duplicate-login exclusion and upgrade transactions.
3. Dedicated original raid map and jobs, private room pool, stash interactions,
   extraction cancellation and disconnect lifecycle.
4. Neutral scavengers that react to provocation, hostile contractor NPCs,
   bounded population, path searches, corpse and loot cleanup.
5. Integrated production tests, negative controls, save/restart tests, actual
   gameplay evidence where needed, sprite previews, CI and player wiki updates.

The starting source is master `60b8cf9937617d62c4cc01f82bf32401559b84f4`.
The gun configuration and harvesting changes were merged before implementation;
remote Civ13 had no open PRs at the dependency check.

## Storage contract

The native DM journal uses two snapshot slots per stable registered account.
Each transfer writes and reads back an intent, payload and commit record. The
newest complete revision is authoritative. A malformed or incomplete intent
locks the account for operator recovery, including after a restart. Automatic
rollback could reissue equipment that already left storage, so the retained
previous slot is a recovery backup, not an automatic replacement.

This is logical transaction atomicity with fail-closed recovery. BYOND does not
expose a portable atomic file rename or an operating-system fsync guarantee.
The implementation must not promise survival of arbitrary disk loss. Deployment
requires external backups, one authoritative server for the account directory,
and a documented recovery procedure that reconciles ownership before unlocking.

Profiles are versioned, limited to 2 MiB and 64 stash roots. There are six
committed files per account, plus temporary files during a write. Accounts have
no timers or live worlds while offline. Unsupported versions are rejected;
future schema changes need explicit migrations before release.

## Planned integration constraints

Use a fixed private room pool on the same-sized safe-house level. Allocate rooms
on demand and clear their live contents when released; no z-level per account.
Room access must check the bound account and active session on every interaction.
Gear must be debited durably before entering a raid, and credited durably before
raid items are retired. Interrupted raids forfeit issued gear. Normal full-world
saves must not duplicate account-owned transient entities.

Use existing conventional sprites and production combat procedures. Preserve
contained attachments, ammunition and components through an explicit bounded
equipment graph; never serialize the player or client session. Reject unsupported
equipment before consuming or transferring it. Bound NPC population, perception,
pathfinding and cleanup work. Do not add a recurring timer per account.

## Current verification

The opt-in `EXTRACTION_SURVIVAL_MAP` compile flag selects the original 96x96
industrial raid, 16 fixed private houses on level 2 and shared concourse on
level 3. All levels have the same dimensions. Fixed daylight is an explicit map
design choice. Visiting the concourse requires leaving equipment in private
storage; the return terminal resolves the current account's bound house.

The original hub has a central return/voting square, west lounge, east crafting
reference room and north district briefing room. Four-tile passages connect the
rooms. The crafting desk opens the existing Crafting Atlas. Each private room
has an account-bound production tool workbench outside its car bay; nine raid
warehouses also provide shared benches. Private staged inputs and finished tools
are included in the account stash checkpoint, and release cancels pending
assembly and retires those physical items. No second world-save owner is added.
The native mode fixture verifies access, assembly and condition-preserving
account restoration; offline map checks verify connected public desks and fixed
room/bay placement. Connected-client presentation remains unverified.

### Original safe-house hub layout

There is no existing TDM hub selected as a base. The extraction maps use the
original layout generated by `tests/extraction/build_map.py`, shared by the
short raid and the Modern city variant. Its public floor occupies X22-74,
Y28-72 on level 3 of the 96x96 map. The original map files are
`maps/extraction/industrial_district.dmm` and
`maps/extraction/modern_city_extraction.dmm`.

| Place | Position on level 3 | Purpose |
| --- | --- | --- |
| Central desk | (48,48) | Account-bound return home and next-round map vote |
| West lounge board | (30,48) | Explain group formation and individual consent |
| East reference desk | (66,48) | Open the production Crafting Atlas |
| North operations board | (48,67) | Show the selected mode's round briefing |

Walls at X38 and X58 divide the lounge, central square and reference room;
four-tile openings at Y46-49 keep the east-west route clear. The northern wall
at Y60 has a four-tile opening at X46-49. Chairs stay out of these passages.
The existing offline reachability check walks real DMM floor positions from
the central desk and requires access to all three public boards.

The sixteen private 9x9 rooms occupy level 2 in a four-by-four arrangement,
with centers at X12/34/56/78 and Y12/34/56/78. Each room has its own marker,
secure crate and account-bound workbench. The workbench sits three tiles east
and north of its marker, outside the car bay. Fixed room assignment keeps the
physical pool bounded; account graphs hold durable inventory after release.

Public visits require a conscious home-state owner, proximity to their own
house, no carried equipment and a successful stash checkpoint. The central
desk returns that same account to its assigned room. Shared boards expose
instructions; private stash, insurance mail, paid upgrades and assembly remain
at the owner's private terminal/workbench. The lounge is for meeting partners;
invitations and readying still happen through the existing private group flow.

Remaining layout acceptance is a genuine two-account walkthrough: reach each
desk, return to the correct house, reject the other account's crate/workbench,
and show a clear car bay and readable navigation. Source reachability and native
account probes establish the current geometry and access rules, while connected
presentation and the required concept video remain pending.

Equipment graph schema 2 preserves unique identities and found-in-raid status
for each contained node. Successful extraction retains provenance; bringing
equipment into a subsequent raid clears it throughout the bounded graph.
Schema 1 graphs migrate with new identities and no invented provenance.
Only the explicitly supported material stack types preserve quantities and
default material. Jerrycans preserve approved fuel quantities and lid state;
constructor defaults are cleared before restoration. Other stack and reagent
container types remain rejected. Duplicate identities within a graph
or across stash roots are rejected before account transfer.

See [the probe and video acceptance matrix](../tests/extraction/README.md).
The `restart` probe starts three separate native processes over disposable
storage. The `mode` probe exercises production transitions with injected client
identity/action waits. The provenance negative control intentionally drops the
tag in a generated source copy and must fail the native reload assertion.
These checks do not prove full-world startup, real-client identities or graphics.

## Shipments and conditional exits

Use a raid drop box with an item held in your inventory to send its complete
supported graph home. The account journal commits before the physical copy is
retired. The raid stays active; death and interrupted-raid recovery preserve
already committed shipments. Duplicate root or nested identities reject replay.
The stash capacity also bounds stored shipment history. Pending insurance must
consume the same ownership identity rather than returning a shipped copy.
Each private house has an account-bound secure crate. Deposit a held supported
item to commit its entire graph and secure-storage location in the same account
snapshot. Withdrawal rechecks current ownership and commits the location change.
Released rooms retire their materialized contents; admission restores secure
entries into the newly bound crate. Other accounts and stale sessions cannot
withdraw. Secured gear stays outside raid loadouts until withdrawn, and survives
raid death through the existing stash journal. This uses the fixed room pool;
there is no background world or timer for each offline account.

Deploy as PMC or Scav using your own equipment. The chosen raid role is committed
with the loadout debit. The district has all-role, PMC-only, Scav-only and manhole
exits. A manhole rejects backpacks anywhere in the actual contained inventory.
The secure room requires its matching key, account unlock during the current
raid, entering the room, closing the real door and locking it from inside.
An open/broken/unlocked door, another occupant or losing the key rejects exit.
Conditions are rechecked at each one-second action segment and immediately
before the durable extraction commit. The isolated fixture invokes the production
door switch. Acceptance requires automated coverage of the ordinary interaction
dispatch and these exit guards; capture is needed only if behavioral uncertainty
remains after that verification.

A separate original Modern-city Nomads version uses the same bounded account,
shipment, gear, private hub and game-credit services. Select
`modern_city_extraction.dmm`, or compile with `EXTRACTION_MODERN_CITY_MAP`.
Ordinary Nomads remains the default compile target. The city has six apartment
blocks, wide roads, a central park with ordinary trees and food bushes, a public
workbench and water sink, eighteen finite loot containers and reactive NPCs.
Modern era baseline crafting remains subject to the existing specialist research
gates; buying gear does not complete research nodes.

The city runs for six hours. Hourly departures alternate north railway and south
bus stations, with a five-minute announcement. Click the currently named station
to reserve, then be beside it conscious at departure. Reservations alone do not
extract. Boarding checks the same account and raid sequence and synchronously
commits carried equipment before returning the actor home. A scheduler delayed
ten seconds or more skips that departure rather than awarding late extraction.
After the sixth departure's ten-second processing allowance, closing forfeits
unsent city gear and reconciles insurance. Home currency and committed shipments
remain. These stations evacuate on foot; car garage return remains available in
the short district. No active playable city is resumed across process restart.
Accelerated native tests and an absent-player negative control cover settlement;
six-hour live behavior, connected clients, survival balance and video acceptance
remain unverified.

## Gear that can be taken home

`equipment.dm` saves whole families of guns, clothing, bags and tools, plus exact
item types. Medicine, food, drink, grenades and dog tags are listed one by one in
`extraction_consumables()` (`consumables.dm`) with how each is saved: a stack by
its amount, a container by its chemicals and whether it is open, a grenade only
while it is safe, everything else by its own fields. Add a type there to let
raiders carry it home. One item that cannot be saved still refuses the whole
extraction, and the player is told which item it was. A live grenade is refused.

## Secure pouch

Every account has a pouch (`pouch.dm`) for two small items, four or six after its
upgrades in the safe house rooms. The `Secure Pouch` verb puts the held item away or
takes one out, at home or in a raid. The pouch is not an object: each item is held as
its saved record under `pouch` in the profile, in the same commit that removes it from
the raid or the stash. A death, a disconnect or a crash therefore never touches it,
and an ID can't be in the stash and the pouch at once. Guns, bags, insured items and
anything larger than a small item are refused. Starting a raid or losing one clears the
found in raid mark from everything inside.

## Trader tasks and standing

Traders give tasks (`tasks.dm`, one table) from the "Tasks" entry of their menu. A task
has up to four goals: hand in items found in a raid, kill a kind of enemy, or get out of
a raid alive, on one map or on any. Progress is in the profile under `tasks`, written in
the same commit as the extraction it counts; a kill is credited to whoever hurt the
enemy last. Items are handed in and rewards paid through `trader_commit`, so an item and
its credit can't come apart. Finishing a task pays money and items, opens the next task
of that trader and raises `standing` with them, from -100 to 100. Every 10 points take 1%
off their prices, up to 5%, on top of the contacts desk, and some stock needs a standing.

## Extraction points with a condition

`exits.dm` adds three kinds beside the free, timed, locked and no-backpack ones. A
`hired_driver` is paid in one currency with the money in hand, then takes four people
within a minute, once per round. A `gate_guard` takes one item of a given type per
raider and raid. A `truce` opens while a PMC and a Scav stand there together, and lets
the second follow alone once the first is out. What they take is raid loot, so it is
removed on the spot and no account is written until the raider extracts. They are
`players_only`: hostile characters and cars don't use them. `refusal()` gives the
reason a point is closed to someone, and the `Ways Out` verb lists the usable points.

## Free Scav runs and Scav standing

"Scav run" at the house terminal (`scav_runs.dm`) starts a raid as a Scav with a random
kit: a gun, ammunition, a bag and a few supplies. The raider's own things stay home,
the pouch included. `scav_run` in the profile marks the raid and `scav_ready` holds the
minute the next one opens, both written in the commit that starts it. Scav standing is
the profile's `standing` with the fence. As a Scav, killing a neutral Scav costs 4,
killing a Scav raider 8, and killing contractors or PMC raiders earns 1. Coming back
from a free run earns 2 and a truce crossing 3 for both sides. Standing changes the wait
(20 minutes, 10 to 30), the guns in the kit and the fence's stock. At -20 Scavs attack on
sight, and at 50 the ones who hunt PMCs leave the raider alone.

## Contractor leaders and enemy weapons

`bosses.dm` holds the enemy gun table (`extraction_enemy_guns()`) and the leaders.
Enemies spawn with a gun, its magazine and spares through `arm()`, reload from them and
drop them. `boss_tick()` decides once per round, with `boss_chance` (50), whether a leader
comes in. It then picks an `/obj/effect/extraction_boss_marker` with no raider within 15
tiles and spawns the leader with two or three guards, who stay near that place. Markers
are written by `build_map.py` and, for the mall, from `BOSSES` in `mall_layout.py`.

## Carrying out the wounded

`rescue.dm` takes an unconscious raider home with whoever leaves the raid while dragging
them. `extract_player()` commits the rescuer first, then `carry_out()` commits the wounded
raider's own account and moves them to their house, treated. The exit's conditions are
checked for both: no backpack through the manhole, a free seat with the hired driver. If
the second commit fails they stay in the raid. The rescue counts for the medic's task, and
for Scav standing when the rescuer came as a Scav.

## Night and rain raids

`raid_conditions.dm` decides once per map load whether the round is at night
(`EXTRACTION_NIGHT_CHANCE`, 25%) and whether it rains (`EXTRACTION_RAIN_CHANCE`, 25%).
Raid areas have fixed light by day. On a night round they use the game's normal lighting
with the time of day set to night, so it is dark indoors and dim in the streets. Rain
shows in the outdoor areas only (`/area/extraction_district/outside` and
`/area/extraction_mall/outside`, written by the map generators). `notice_range()` shortens
how far enemies see in the dark and the rain, unless their target carries a light.

## Generator, kitchen, water collector and shooting range

Four more rooms in `extraction_safehouse_rooms()`. The generator shortens the jobs of the
other rooms (`extraction_room_minutes()`, 25/40/50%) and burns one unit of
`generator_fuel` per job it shortens; a full can of petrol adds 10, up to
`EXTRACTION_GENERATOR_TANK` (30). The kitchen and the water collector have recipes of their
own, and `room_raid_benefits()` fills a raider's stomach and thirst when they deploy. The
range adds 10 per level to the pistol, rifle and machine gun skills. Recipes can now use
items that aren't stacks; those are matched by exact type.

## Roads between the raid maps

`/obj/effect/extraction_exit/road` leads to the raid map in `destination_map`. The server
runs one raid map at a time, so a raider who takes one goes home as with any exit, and the
account's `travel` keeps the maps they left (`from`) and are heading for (`to`).
`chosen_next_map()` gives the next round's map: the voted one, or else the one most
raiders took a road to. When an account deploys alone on its `to` map,
`road_arrival_turf()` puts them beside the road back and uninsured finds keep their
found-in-raid mark. That road is closed to them for the raid. Any deployment clears
`travel`. Groups, cars and Scav runs start at the ordinary arrival points.

## Raid experience, skills and results

`raid_results.dm` keeps `xp` and `skills` in the account. `start_raid_log()` runs on every
deployment: it adds the earned skills and the shooting range to the raider's own and notes
where they start. `end_raid()` runs after the raid's own commit, whether the raider got
out, was carried out, drove out, died or was inside when the district closed. It turns the
log into XP, keeps half after a death, saves what the skills grew by (in tenths, 500 at
most) and shows the results. Level n needs 50 * n * (n - 1) XP. A crash between the two
commits loses only that raid's XP.

## First-access loot

The industrial district closes thirty minutes after its round starts and warns
players five minutes before closure. Extract or use shipment boxes before the
deadline. Closing forfeits unsent raid gear and saves equipment left at home.
Human bodies follow the shared corpse lifecycle; extraction does not delete them
after five minutes.

The private terminal offers insured PMC deployment. Its confirmation shows the
premium: one workshop part per reusable equipment component, including attached
sights and magazines. Leave payment parts at home. Ammunition and consumed
supplies are excluded. Payment and claim issuance commit together. Unrecovered
insured gear retains its actual condition until closing, then eligible components
are returned through account mail after their physical sources retire. Gear
recovered into another account's stash does not also return to its original owner.
Use the house terminal's mail action in a later round to move returned equipment
into available stash space. Full mailboxes or unresolved ownership journals hold
settlement for recovery. A process restart does not resume an active raid or infer
physical retirement from missing world objects. Connected-client acceptance and
the separate long-running Nomads version remain pending.

The original district has 27 persistent container journals. Untouched containers
have no generated contents or journal directory. Workshop, ammunition and armory
tables use integer basis-point appearance chances (75%, 80% and 45% per slot),
explicit common/rare/exceptional weighted outcomes, one to four slots and one or
two items per outcome. A validated plan commits before constructors run; full
equipment records commit before the list becomes visible. Partial construction
retries that plan rather than rolling again. Empty results persist too.

The tables are in `goods.dm` (`extraction_loot_tables()`), one per container kind:
`workshop`, `ammunition`, `armory`, `supplies`, `medical`, `food` and `valuables`.
Every building in the district and the city has a third container whose kind is set
by `STORES` in `tests/extraction/build_map.py`. An outcome must be something the
equipment codec can save; the `equipment` probe builds, saves and restores all of
them and checks that each can be sold.

`extraction_goods_values()` in the same file gives the base value of one item in
euros. Traders charge at least twice that and pay half. Rounds, iron sights and the
pockets of a vest count as part of the item that holds them. Opened or used
medicine, food and drink is worth nothing.

The private terminal's Supplies action exchanges one actual uninsured workshop
part for the rouble value of ten euros. Fixed offers sell tool heads and handles, ten-unit
material bundles, ammunition, an AKM, PASGT helmet, carrier vest and gasoline.
Advanced gear, steel and fuel require house level two. Prices are displayed and
confirmed; the account snapshot commits both the money spent and the complete
product before delivery. Reconnecting restores that identity once. These are
prototype game prices, separate from external bot currency, without playtested
economy or connected-client acceptance claims.

Claiming debits the container before exposing a physical item. A pending delivery
or incomplete acknowledgement locks reconciliation and does not automatically
replay, including during a later raid. Containers have no periodic restocking.
Each world instance obtains a durable fresh raid epoch; container records reuse
their two journal slots instead of accumulating per-round directories. Starting
a new world currently begins a new raid and forfeits issued player loadouts.
Reloading a container within the same raid preserves unclaimed/claimed results.
Resuming an active playable raid across process restart is not established.
See [offline journal reconciliation](extraction-recovery.md) for exact-intent
completion, ownership conflicts, non-reissuing delivery retirement and explicitly
approved conservative stash-loss settlement. Recovery is never automatic.
Graphical container interaction and whole-world restart remain acceptance gaps.

`tests/extraction/run.py --byond-bin <516.1681-bin>` compiles the production
account journal and executes real native file operations in temporary storage.
It checks restart readback, isolation, stale revisions, bounded slot reuse,
interruption after intent and snapshot writes, corruption and unsupported
schema rejection. It does not start game systems or verify playable extraction.

The disabled bot transport foundation implements SHA-256 and HMAC in native DM
with two 16-bit limbs per word, avoiding inexact 32-bit arithmetic. Strict compact
envelopes match Civilizationbot's `civ13.safehouse.ipc.v1` signing bytes. Decimal
Unix timestamps are split into days and seconds before comparing the 120-second
lifetime and five-second future allowance. Canonical base64 rejects invalid
padding and nonzero unused bits; the MAC comparison visits all 64 characters.
`tests/extraction/run_crypto.py` compares production code with Python's standard
library and the bot's public synthetic signing fixture. Its negative control
changes a SHA-256 constant in a generated copy and must fail the first hash vector.
The UTC clock combines coarse calendar dates with precise `world.timeofday`,
correcting rounded dates across midnight. The clock comparison and synthetic
midnight cases are independent of envelope signing. Keys must be 32-4096 ASCII
bytes, such as an operator-provisioned random hexadecimal secret.

The disabled native service now validates exact request schemas/digests, stores
five-minute game-origin challenges, and atomically commits one-to-one account
links together with request receipts. Proofs derive from a secret HMAC domain;
only their SHA-256 digest persists. Replayed request IDs must retain the same
actor and digest. A fresh actor-bound `trade.status` request can inspect the
original receipt without repeating its operation. Saved room/stash inspection
reports a bounded eight-entry page and rejects stale revisions or raid state.
It reports the saved snapshot, not unsaved physical changes in an occupied room.
`tests/extraction/run_ipc.py` uses an independent Python signer across challenge,
processing and restart processes with temporary account storage. Removing the
proof check must fail the wrong-proof assertion; interrupted journal intents
block restart rather than rolling back account links.

No listener, spool processor or operator key is enabled by default. The private
terminal's linking option reports unavailable until the host enables it.
An explicitly injected native economic adapter now supports game-priced buyback,
player listings, purchases and cancellation. Quotes expire after 120 seconds and
bind the linked actor, account revision, exact equipment graph, price table,
counterparty and listing revision. Listing requires raid provenance and excludes
secured or insured graphs. The shared settlement journal conserves item identities,
equipment graphs and credits across all participants. It stores the actor's
operation receipt in that same durable transaction, so a fresh signed status
request can recover the original result after interrupted projection. Duplicate
confirmation requests return that receipt without another debit or delivery.

The prototype vendor has a finite one-million-credit treasury and 64 storage
roots; market escrow has 64 roots and at most 128 listing records. These reserved
accounts cannot be opened as player accounts. Prices use the explicit
`modern_safehouse_prices_v1` game-price table and `civ13.game_credits.v1` currency,
which the in-game screens turn into roubles before a purchase and back after a
sale. The traders and the money desk use real exchange rates; see
[currencies, traders and exchange](extraction-economy-contract.md#implemented-currencies-traders-and-exchange).
Active game accounts
cannot participate in offline economic mutations. Capacity, funds or revision failures retain escrow.
The equipment fixture checks signed buy/list/cancel paths, actor/action/expiry and
funds rejection, replay/status and fresh-service recovery of a pending buyback.
Its `--economic-payment-negative-control` deliberately omits buyer payment and
must fail at the purchase assertion because the shared journal rejects creation
of credits. The adapter and transport remain disabled unless explicitly wired;
the connected bot integration remains unaccepted. Current checks do not
establish security acceptance, connected bot acceptance or activation readiness.

The private terminal now offers owner-only Discord linking. Host code must
explicitly configure and enable the adapter with an ASCII key; its default is
disabled and no key file or network connection is opened. A conscious owner at
their home terminal receives a five-minute challenge only after checkpointing
their stash. The proof is shown to that player only. Automated integration still
needs to establish ordinary interaction dispatch, challenge privacy and expiry.

The optional native spool uses a private `data/`-relative directory and the
existing map tick, with eight directory entries per second and a 256-entry cap.
Configure exactly one native writer for a spool directory. Final reply publication
creates `<request-sha256>.reply.pending` before copying reply bytes. The bot must
wait while this marker exists, both before and after its authenticated bound read.
Marker recovery authenticates the original immutable request and requires the
matching durable operation receipt; the marker alone never authorizes a mutation
or replacement. A completed reply is never overwritten. Recovery preserves the
original signed expiry, so expired operations use a fresh read-only status query.

`tests/extraction/run_ipc.py` uses three disposable native processes and an
independent Python signer. It checks marker creation failure, partial publication,
interruption before marker removal, expired recovery, immutable completed replies
and mismatching signed markers. `--publication-negative-control` removes the
durable-receipt comparison and must fail at that exact assertion. `--output` can
export only synthetic request/reply fixtures for isolated bot compatibility tests.
Exports record the source commit and whether the checkout had local changes.
Ordinary process restart does not establish filesystem flush ordering through
power loss. The host must provision a private directory and enforce single-writer
operation before any separately authorized activation.

City Survivors receive the ordinary Nomads faction and leadership controls.
The municipal materials laboratory at (42,42) is a shared tier-six research bench:
it supplies a station, while specialist recipes still require the faction's
prerequisites, study and any prototype submissions. Progress remains round-scoped
under the existing research system. Private supplies also offer carved planks,
copper, gold research stock and kevlar at fixed euro prices paid in roubles and house
levels. Planks support the normal eight-plank research bench and gunsmithing
station recipes; gold can be crafted into the coins ordinary benches consume.
The shared laboratory avoids requiring a new bench to be upgraded through six
tiers during a six-hour city run. These prototype prices still need playtesting.

Saved `stash.inspect` and `room.inspect` pages retain root identity and secure
storage flags and add authoritative root condition/FIR summaries. `stash.detail`
pages expose at most sixteen saved nodes with their stable identities, original
parent indexes, condition, material/quantity and contained ammunition references.
Only the linked account's saved graph is visible; active native accounts reject
offline inspection, and a supplied stale revision rejects. Insurance tokens and
arbitrary saved descriptive strings are excluded. Graph revision is the account
snapshot revision, not a separate invented clock. Legacy unsupported detail is
explicitly unavailable. `market.browse` returns eight active escrow lots per page
with native prices and identities, without seller account/Discord identity.
Purchase quotes revalidate actual escrow rather than trusting this observation.

`room.quote` prices the existing house upgrade at five, ten or fifteen whole
workshop parts and binds their graphs, actor, account revision, operation and
120-second expiry. `room.manage` accepts only that confirmation token and quoted
revision. It uses the production upgrade plan and commits consumption, level and
original request receipt in one account snapshot. The shared trade conservation
journal is unchanged. Lost replies recover the original receipt; partial native
journal writes still fail closed and may require explicit offline recovery.
The room-payment mutation control retains parts and must fail the native payment
assertion. These are disabled bot contracts, not live Discord acceptance.

Signed bodies are limited to 8192 bytes, wire envelopes to 12000 and spool files
to 12001 before outer transport whitespace trimming (including Windows CRLF).
Signed body bytes are unchanged. Oversized projections reject explicitly with
`response_too_large`; nodes or fields are never silently truncated.

## Full-scope source audit (2026-10-13)

This inventory distinguishes implemented source contracts and authored probes from
new runtime acceptance. The native quiet window remains held.

| Requested scope | Source and focused fixture | Remaining limit |
|---|---|---|
| Consenting party deployment | `groups.dm`, shared `settlement.dm`, `group_probe.dm`: two-to-four accounts, membership/version/readiness, per-owner premium, selected garage car, durable group debit | Connected consent and physical group deployment still need acceptance |
| Garage construction, storage, selection and extraction | `private_car_workshop.dm`, `garage.dm`, `vehicle_raid.dm`, `vehicle_transfer.dm`, `vehicle_probe.dm`: paid native component construction, exact saved car, mission support guard and shared rider return receipt | City stations remain pedestrian; uncertain post-commit movement locks recovery |
| Trader and Modern crafting access | `progression.dm`, `modern_city.dm`, map laboratory and `city_probe.dm`: paid stock, native faction research, public tier-six bench and original prerequisite gates | Actual player progression, prices and map interaction need playtesting |
| Nomads city zombies | `city_zombies.dm`, `city_zombie_probe.dm`: separate capped roster, native appearance/melee, bounded local wandering and visible-survivor defense | Fresh pursuit cancellation fixtures are native UNRUN; connected combat and balance remain unverified |
| Existing weapon-component insurance | `transactions.dm`, `insurance_returns.dm`, `scope_insurance_probe.dm`: purchase-time component identities, later attachments excluded, other-account extraction suppresses returns | New native evidence waits for the quiet window |
| Return delay and queue | `insurance_mail.dm`, `equipment_probe.dm`: one additional completed-round generation, disk-sharded eight-entry pages and bounded transactions | There is no automatic expiry; expiry policy is TBI. Sharding avoids a fixed mailbox entry cap, but transaction, account, byte and exact sequence budgets still fail closed; this is not literal infinite storage |

The next implemented gap is stale zombie pursuit: loss of visible targets now
clears the old route and wander goal immediately, even before idle wandering is
eligible again. A separate runtime pursuit flag also handles target references
cleared by deletion. The fixture retains a real native path, moves the survivor
out of the mission level, and checks no stale step; a second vector clears the
mob reference. `--city-pursuit-negative-control` omits the cancellation guard and
must fail only the exact lost-perception assertion. Compilation alone does not
establish either assertion or omission detection.

Surface loot stays disabled and uninstalled. Authoritative fresh-world constructor
coverage before DMM creation remains unsupported; saved-load lists cannot supply
that proof. The floor-only home replica contract still has no durable retirement
or admission handoff and does not cover bodies, containers, benches or vehicles.

The 2026-10-13 capacity audit confirms insurance mail has no fixed total item or
entry entitlement cap. Full eight-entry pages roll forward with decimal text
sequences; the existing 65-return fixture crosses the old mailbox limit without
expiring or deleting returns. Per-transaction work/index/byte bounds and disk or
sequence failures are recovery limits. Planning failures occur before actual
gear retirement; uncertain post-retirement writes retain the durable prepared or
retired plan and block admission/reissue. Expiry remains TBI. A new native fixture
provisions a full page at the 100-digit sequence boundary and asserts append
refusal leaves actual gear, original claims and account bytes intact. It is UNRUN
during the native hold. Disk exhaustion and OS power-loss durability remain
unverified; injected journal cuts do not establish those outcomes.
