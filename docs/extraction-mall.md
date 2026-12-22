# Interchange Mall design and implementation

This is an original Civ13 shopping-centre raid, inspired by the mall, parking,
service-space and perimeter-extraction concept of Escape from Tarkov's
Interchange. No Tarkov geometry, trademarks, textures or game assets are imported.
The layout was redone from scratch in December 2026.

## Plan

All five levels are 192 x 160. The raid uses z1 (car park and outdoors), z4
(shops) and z5 (upper gallery). z2 private homes and z3 the hub keep the rooms,
machines and markers `build_map.py` gives every raid map, with this map's
furniture added. They are separate secure spaces, never stair destinations.

| Level | What is there | Ways round |
| --- | --- | --- |
| z1 | Car park with marked bays and parked wrecks, ticket office, car wash, entrance hall, tyre bay, plant room, dock, workshop, canteen, dispatch; outside, two highways, a service road, delivery yard, aid checkpoint, railway | Two ramps from the south highway, a way out to the east highway, a pedestrian door from the service road |
| z4 | Hearth & Home, Thread & Needle, Foundry hardware, Harvest hypermarket, Fairweather department store, Transit security, clinic and smaller shops round a concourse with kiosks, gardens and a fountain | Concourse, south spur, and a service corridor behind the northern shops |
| z5 | 29 rooms: cinema, bowling, food hall, bank, shops, offices, server room and night-shift quarters round two openings that look down on the concourse | Gallery loop, back corridors north and south |

The generator is split by what each file holds:

| File in `tests/extraction/` | Holds |
| --- | --- |
| `mall_layout.py` | Rooms, roads, stairs, entries and exits as coordinates |
| `mall_ground.py`, `mall_retail.py`, `mall_gallery.py`, `mall_homes.py` | One furnishing function per room, mostly ASCII drawings |
| `mall_dress.py` | Second pass: floor borders, wall lines, stacks, litter |
| `mall_props.py` | The sprites and floors a drawing may use |
| `mall_kit.py` | Places tokens, joins walls and counters, refuses clashes |
| `build_mall.py` | Runs it all, opens closed-off corners, numbers containers, writes the map |
| `preview_mall.py` | Labelled pictures of every level through byond-devtools |

Generate with `python3 -I -B tests/extraction/build_mall.py`; `--rooms` prints how
much of each room is bare floor. Do not edit the map by hand. The generator
stops if furniture stands in a doorway or on a stair landing, or if any open
tile on a raid level cannot be walked to.

Six stair cores (`STAIRS` in the layout) each join the car park to the shops at
(x, y) and the shops to the gallery at (x + 2, y). Every core is human-only and
validates owned raid state, conscious/unrestrained actor, actual adjacency,
source/destination mission level and a clear landing. Cars never use these stairs.

Set dressing is `/obj/structure/extraction_mall_fixture/prop` and its `goods`,
`fitting` and `marking` kinds. The generator gives each a name, an existing sprite
and a density, so a shop can look like anything in the game without that object's
storage, stock, power or materials. Tools, damage and dismantling get nothing
from them, so the loot journal stays the only source of goods. Counters and walls
are joined by the generator. Wrecks in the bays are not garage cars or free loot.
The openings in the gallery are `/turf/floor/broken_floor`: people see the shops
below and fall to them, and bullets do not pass.

Safe house floors keep the type `/turf/floor/plating/extraction_house`, which the
garage and deliveries look for, and only change its sprite. The car bay, terminal,
generator and cable tiles stay clear in all 16 homes.

## Entries and exits

Two road infil markers, (80,14) on the south highway and (182,84) on the east
highway, are the only car arrivals. Four foot markers stand at the service road
door, the delivery yard, the aid checkpoint and the east path. Cars and people
leave by the west highway (9,8) or the north highway (182,150). The rail
embankment (78,151) and the service footgate (171,112) take people on foot. The
storm drain (6,98) refuses backpacks and cars. The existing return journal, fee
checks, vehicle identity, fuel/wear, nested cargo, passengers and private-bay
preflight remain authoritative.

## Loot

62 ordinary containers and two keyed caches: ten on z1 (ids 1-10), 22 plus both
caches on z4 (ids 11-32, 61, 62) and 30 on z5 (ids 33-60, 63, 64). Every room gets
one before any gets a second. Cache 61 is in Transit security and 62 in Foundry
hardware's tool crib; each needs its own key. See
[container keys](extraction-container-keys.md) for the catalog, acquisition rule
and verification boundaries.

Forty surface-source markers reserve places for loose loot: 12 on z1, 20 on z4 and
eight on z5. Eight are on the floor, 22 on shelves, four on tables and six in
registers. They stay disabled until the core service can issue and track their
items (see the last section).

## Automated acceptance checklist

The October 13, 2026 acceptance policy removes blanket human, admin and capture
holds. Automated agent review and meaningful tests can establish acceptance.
An unresolved architectural decision or actual runtime/resource lease remains
an explicit dependency. The checklist below records behavior, not a requirement
for someone to click through a demonstration.

The audit baseline is `71be023f3e6f0f9737b816e11c36668f126e9388`.
Its standard CI compiled production with BYOND 516.1681 and zero errors/warnings;
opt-in native Extraction tests were skipped. The following native assertions
must not be described as passed merely because their fixture compiles.

| Requirement | Existing automated evidence path | Remaining work |
| --- | --- | --- |
| Five equal-sized levels, protected homes/hub, all loot/support locations and walk routes | `test_mall.py` parses the generated map, checks IDs, sprites and home working tiles, and flood-fills every open tile; disconnected-stair control detects loss of upper-floor access | Run unchanged checks on the selected acceptance head; topology is not native movement. |
| Highway clearance | `test_mall.py` checks conservative 3x3 footprints from both road entries to both highway exits and from a bay beside the centre stairs | Execute an assembled car's actual movement/turning through representative mall approaches; static clearance alone does not exercise vehicle callbacks. |
| Floor travel and denied stair use | `mall_probe.dm` requires six distinct cores and 24 unique directed links, exercises every round trip, and checks dense turf, dense/nondense living occupancy and missing/mismatched returns alongside the existing actor restrictions | Compile/run the amended probe and `stair_landing`/`stair_return` omission controls. Authored assertions are not runtime results. |
| First-search loot on all three floors | Counts require 10 parking, 24 retail and 30 upper containers; the native probe claims one ordinary item per floor through the journal and compares actual item and raid-registry identities across repeat refusal/reopening | Compile/run the amended probe and `ordinary_replay` omission control. This is representative ordinary-source coverage; the injected pool tests journal behavior, not random-drop frequency. |
| Exact-map consumable keys and durable extraction | `test_key_maps.py`, shared key probes and `run_mall.py` cover target placement, unlock/retry, remaining uses, nested foreign-map keys, extraction and redeployment | Run normal mall and `key_charge`/`key_construction` controls; core owner covers journal/concurrency/drop-rule assertions. |
| Fixed scenery cannot mint supplies | Native mall probe constructs each fixture and exercises tool, damage and dismantling callbacks with an item-count invariant | Run the existing probe. Nonempty icon/overlay checks are limited appearance evidence, not proof of every rendered pixel. |
| Car arrival and return only through highway-capable points | Mall probe checks actual marker/exit policy and rejects pedestrian exits; its `vehicle` control removes the highway guard | Run the control, then add a positive actual mall car deployment/return with the same IDs, fuel/wear, cargo and garage debit/credit. Reuse core vehicle/party contracts without duplicating their ownership. |
| Crash/restart custody and loose surface loot | Core account, equipment, vehicle and surface recovery suites own these shared contracts | Complete actual missing implementation and native recovery controls. All 40 mall surface markers stay disabled until their dependencies pass. |

Start with the offline launcher/topology/key-map checks. After an authorized
clean positive native run, execute `mission`, `vehicle`, `key_charge`,
`key_construction`, `stair_landing`, `stair_return` and `ordinary_replay`. An
omission control must fail at its expected assertion; a compiler error, timeout
or unrelated runtime failure does not establish detection.

Using a verified Python interpreter, run `-m unittest discover -s
tests/extraction -p "test_mall*.py" -v` for mocked launcher/oracle cases and 21 offline
map/circulation checks. Launcher children are injected fakes; these commands do
not launch BYOND. The independent mall CI step registers these files and all
seven native omission controls. Its `mall_regressions` manual input defaults to
false; select it with `extensive_regressions=false` to avoid unrelated suites.
The step retains synthetic receipts for seven days even after a native failure.
Registration does not establish their execution;
check each selected run's results against the tested commit.

`run_mall.py` requires the pinned BYOND bin directory, uses unique generated
source names and temporary save storage. It runs trusted as required by the
repository, with outbound Export disabled. BYOND may open an ephemeral loopback
listener before `/world/New()`; the runner explicitly binds `127.0.0.1`, and the
fixture immediately closes that listener and refuses reopening. This is not a
claim that no socket ever opens, and it does not start a public game server. `mall_run_support.py` records commands, stage output, failures and
direct-child exit/cleanup results under `data/mall-fixture/`, including compiler
failures before a daemon can launch. Its stage waits share a 240-second budget
(Git up to 10 seconds, compiler up to 120, daemon up to 90), followed by a shared
15-second cleanup allowance. Success prints only after receipt retention and
cleanup complete. Failed retention or uncertain direct-child exit preserves
owned files; runtime removal also checks the original directory identity.
Atomic receipt replacement retries Windows sharing/access denials at most four
times with three 50 ms pauses. Exhaustion retains the previous receipt and
prepared temporary file; other errors propagate without retry.

The helper owns direct child handles, not descendants. Process creation and
filesystem I/O can block outside these wait budgets, and abrupt interpreter
termination can bypass cleanup, so an outer watchdog remains necessary. Run
the injected-process contracts with `test_mall_runner.py` before native use.
No runtime grant is implied by this document.

Required run receipts identify the exact Git head, fixture/control, command,
result and relevant negative assertion. Preserve timeout/runtime diagnostics;
verify the task-owned compiler/daemon exited and generated files were removed.
Do not terminate another task's process. If the positive run fails, diagnose that
failure before spending the queue slot on omission controls. Standard CI, source
review, topology, native assertions and deployment remain distinct evidence.

## Ground and support loot prerequisites

Visible ground and support loot remains an incomplete required feature. Container
counts do not satisfy it. The 40 reserved locations comprise eight ground sources,
22 shelves, four tables and six registers. Staged core paths cover four fuel
sources, four wheel sources and 14 repair-parts sources. Twelve food sources and
six cash sources cannot issue their intended items, even when the service is
explicitly enabled by an isolated fixture. No source is active on this map.

Core owns the service lifecycle, pool/item codecs, currency authority, custody,
durable epoch and complete world/account/shared ownership reconciliation. The
final durable API and actual host provider are not available. The mall owner must
receive that implemented contract before installing the service or enabling any
of these locations. Shared faction persistence work keeps its existing priority.

`test_mall.py` checks connected interaction approaches, with
deliberate blocked-approach controls for ground, shelf, table and register
sources. A source tile must not also carry an independent container source or
unmanaged preplaced item. Native tests must additionally
prove one materialization and claim per source graph, exact root/nested IDs,
unchanged surrounding container journals, and no refill after extraction or
reconciliation. Distinct sources may roll the same item type; duplicate custody
or reward for one graph is the failure. Food/register rejection tests document
the missing implementation and cannot count as positive loot acceptance.

The all-core stair/all-floor ordinary-loot and support-placement amendments are
now integrated with the launcher. The October 15 source-review baseline remains
`71be023f`; later test receipts must identify their own candidate. Offline Python
checks do not compile or execute the DM assertions, establish actual car travel,
or enable any of the forty reserved surface sources.
