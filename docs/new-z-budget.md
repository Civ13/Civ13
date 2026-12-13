# Dynamic level allocation budget

Mines are separate small worlds, not levels of the land's world
([deep mines](multi-depth-mining.md)). A land's own underground is rock storeys
of its surface ([rock storeys](rock-storeys.md)), which add no level.

Production refuses new native grid growth with an explicit `UNMEASURED`
reason, before native allocation, with two exceptions. A mine world
(`underground_compiled_z`, see `code/modules/multiz/dug_underground.dm` and
`code/modules/persistence/mine_world.dm`) may add, and restore, its deeper
floors under its compiled first floor, up to its `underground_depth`. As
unformed rock (about 14 bytes a cell until dug) they are left out of the
charged cells and the total-cell ceiling (`underground_admitted`,
`free_planes`) while a plane stays within `DUG_UNFORMED_MEASURED_CELLS`. A
map that opts into open-air building levels (`building_levels = N`, see `code/modules/multiz/building_admission.dm`;
Gaia, Europe, Asia, Jungle and Desert set 6, the storeys concrete walls carry;
the Americas keep 4 for memory) may add, and restore, up to N roof-added levels, at most six, while
the world stays within 1,400,000 cells (`NEW_Z_BUILDING_MEASURED_CELLS`, Gaia's
500 x 350 x 8). A level is added only when a roof is built on the highest
existing one, so the world grows only as high as something stands.
A mine's added floors count as ground planes (`ground_planes`), so they never
use up a roof level, and a restore counts every floor the mine may have
(`building_admitted`). Lands used to add one dug cave level under the same
rule (Europe, measured 2026-11-15: +106 MB); that was retired with the cave
levels.
A one-level map with `building_level_standing` (the Americas regions) may also
add, and restore, its one standing open-air level while the two planes stay
within 2,100,000 cells (`NEW_Z_STANDING_MEASURED_CELLS`); nothing above that
level is admitted there.
Those levels are saved sparsely: a file keeps only the cells that differ from
open air in the level's area (see the persistence guide), so an extra plane
adds kilobytes to a save instead of a full level file. Every other purpose
still has no validated incremental/player/save/address-space headroom profile.
Roof construction can still consume its roofing item and provide shelter
without adding a plane or an upper floor. Existing planes remain usable. No
host configuration can opt out.
The arithmetic limits below are additional bounds, not memory-admission evidence.

All production native z growth goes through `building_allocate_level` and the
runtime `world_z_budget` reservation controller. The budget counts the entire
native grid: `world.maxx * world.maxy * target_z`, including compiled levels,
existing additions and configured unused reservations. A small room on another
z still allocates a full world plane. BYOND does not provide a sparse grid here.

The provisional default and inclusive hard ceiling is **2,100,000 total cells**
(1,400,000 until 2026-11-15; raised so a one-level map of up to 1,050,000 cells
can keep its one standing open-air level, see below), with at most **six
roof-added planes** above the actual compiled maximum (and only as many as the
map's `building_levels`). Existing limits of 32
absolute levels and 8 added levels remain. A host may lower these settings in
`config.txt`; this patch provides no higher override:

```text
NEW_Z_CELL_BUDGET 2100000
NEW_Z_ROOF_LEVELS 6
NEW_Z_INSTANCE_RESERVE 0
NEW_Z_SAFEHOUSE_RESERVE 0
```

The first two accept decimal integers in 0..2100000 and 0..6 respectively. Zero
disables the corresponding arithmetic permission; no value enables the missing
production memory admission. The reservation counts accept
integers in 0..8 and reserve whole planes for future explicit consumers. Unknown
purposes and instance/safehouse requests without a configured reservation fail
closed. Invalid configuration retains the preceding policy. Policy changes are
refused while a reservation owns allocation; reservations cannot be lowered
below committed usage. The configuration datum mirrors the accepted settings;
the controller is the allocation authority. Raw admin edits of world maxx,
maxy or maxz are refused for every input type.

Europe's shipped 375x447x1 grid contains 167,625 cells; one addition totals 335,250.
The shipped Gaia map has two 500x350 coordinate blocks: 350,000 cells, then 525,000
after one addition. A generated one-z 500x350 Gaia profile instead starts at 175,000
and grows to 350,000. The controller records actual compiled dimensions before
startup yields; map names do not determine the initial z count. Compiled worlds
already exceeding the budget remain intact and playable, with new growth denied.

Roof eligibility still checks support, save/allocation ownership and existing
upper terrain or construction. Final allocation rechecks admission before
resizing. Refused growth leaves the grid unchanged; a successful roof without an
upper floor consumes one roofing item normally. Failed or cancelled roof
construction preserves the item. An available upper plane receives the linked
walkable floor without consuming growth capacity.

The inclusive tile ceiling is checked for the complete candidate target, with
unused reservations also charged. With no reservations, a 1,050,000-cell plane
may grow from one to two levels (2,100,000 cells) by arithmetic, but one more
cell above that total is refused. Sequential requests recheck the full total,
not merely the new plane. Division bounds each plane before multiplication;
the intermediate product stays at or below 2,100,000, exactly representable by
the native numeric type. Passing arithmetic still requires memory admission.

When admitted by an independently validated profile (or an explicitly isolated
fixture adapter), an allocation reserves its complete target without yielding. Each sequential
claim rechecks ownership and prospective demand immediately before the native
resize; initialization retains the reservation through its tick yields. Other
growth and save/load admission are excluded until the whole interval finishes.
Native failures after a resize retain the failed ownership/recovery guard;
shrinking the world is not a rollback mechanism.

Saved-world restoration reserves the whole target before prospective validation
and before its first resize. If a target exceeds the budget or lacks memory admission, it enters a
non-destructive admission hold: no grid expansion or save-file truncation occurs,
the original refusal remains in `map_storage.last_error`, and further save/load
and roof growth remain blocked. This also prevents the legacy automatic restore
caller, which ignores a false return, from later saving a fresh world over the
held generation. Preserve `map_saves` and its backups. Restart from the original
map only after reviewing the profile/settings within the ceiling or a separately
reviewed recovery change. There is no automatic grandfathered overcap expansion.
Matching already-allocated dimensions do not request new memory through this
allocator and continue through existing import validation.

The current merged game has no Dagger/safehouse native allocator. Its future
owner must reserve the entire instance interval under purpose `instance` or
`safehouse`, pass the same reservation to every sequential allocation, and finish
it only after all levels initialize. Unused reserved instance/home planes count
against roof admission. A four-deck Dagger requires four full planes and can
therefore be refused on a full-size Gaia profile even when its placed rooms are
small. Even a compact extraction profile remains refused until a separately reviewed
calibrated memory policy exists; this patch does not silently take reserved capacity or invent that
integration. Runtime reservations/usage are unsaved; a future durable instance
owner must explicitly reconcile restored leases before enabling new requests.

This is an **uncalibrated allocation throttle**, not a heap/headroom test or an
OOM guarantee. It does not query current private bytes, reserve actual memory
for players or saving, measure fragmentation, or establish the process address
space. A busy world can still run out of memory within this grid limit. Before
any positive production admission or raising policy is reviewed, compare sequential fresh-process runs at the
same map dimensions, save generation, population, client state and lighting
settlement, including peak save/import allocation. Establish explicit current-use,
player, save and address-space headroom with documented measurement semantics.
Europe and Gaia observations from different states do not establish bytes/cell.

The empty-sky lighting optimization is separate. This patch does not change
world defaults, sky appearance, corners/overlays, daylight, weather, ordinary
falling, roof geometry, or generic turf lifecycle.

## Verification boundaries

`tests/new_z_budget/prepare.py --output <new-directory>` prepares a full production
fixture and checks source bindings without invoking BYOND. Its
`memory-admission`, `cell-limit` and `roof-ceiling` controls mutate generated
copies only. A tests-only subclass in `tests/new_z_budget/fixture_admission.dm` deliberately
permits tiny accepted paths; it returns no measurements, is never included by
`civ13.dme`, and must never be described as a calibrated profile. The production
controller is tested first for real paid-builder refusal, then again for
existing-plane reuse. The DM probe exercises real
configuration loading, controller admission, roofbuilder debit ordering and
sequential native allocation when later run by an authorized trusted launcher.
Large Europe/Gaia and exact-limit cases call the production arithmetic helper
without allocating those large grids. The actual admin guard has a source-binding
check; connected-client admin input is separate acceptance.

`tests/world_save/run-dimension-bootstrap.py --prepare-only` prepares real disk
writer/import cases, including valid one-level and multi-level saved targets
refused before any allocation and unchanged completion/round metadata. The
ordinary building support-tier fixture uses seven compiled planes, so it can
continue checking support semantics without raising the new growth limit.
First-roof growth is checked by the separate budget and lighting fixtures with
their explicit test adapter. The disk suite also checks single/multi-level
unmeasured refusal and preserved intent. The full durable dimension fixture
uses the actual `resume_startup()` state machine with a valid round-v2 intent,
asserting a pre-import hold and unchanged original generation bytes.

Prepared source, unique mutation targets and whitespace checks do not establish
compilation, native assertions, connected-client rendering, memory improvement,
or deployment acceptance. Native and full-game evidence must be recorded
separately against the exact reviewed commit.

`tests/new_z_budget/run.py` is the bounded native launcher for the authorized
executor: it verifies source hashes and exact commit, pinned compiler/runtime
516.1681, closed fixture port, zero exit status, strict diagnostics and complete
positive results. Each omission control must fail at its named assertion and
allocation boundary. Preparation and offline oracle checks do not execute it.
The new suite has its own existing-selector workflow guard; editing the workflow
does not dispatch CI or establish acceptance.

## Operational policy and exact CI selection

This is a deliberate fail-closed policy, not a claim that 2,100,000 cells are safe.
In particular, a save containing additional levels beyond the compiled world's
current maximum is refused even if those levels existed before this patch and
fit every arithmetic limit. Such a save enters the non-destructive hold described
above. There is no grandfathering, host toggle, memory allowance, or automatic
recovery route. Reusing an already allocated plane remains permitted. Review
save dimensions against the actual compiled map before adopting this policy.

The `Verify centralized z admission and unmeasured controls` workflow
step is selected by extensive regressions, introduction of `tests/new_z_budget`,
or `persistence_integration_regressions`. Ordinary edits to an existing test
suite do not independently select it. The step runs:

- Offline `tests/new_z_budget/test_*.py` checks.
- Native `tests/new_z_budget/run.py` positive case, then `memory-admission`,
  `cell-limit` and `roof-ceiling` generated-source controls.
- Native disk `run-dimension-bootstrap.py` positive case, then
  `memory-admission` and `budget-hold` controls.
- Native `run-durable-world.py --dimension-bootstrap --profile europe`.

The runner is pinned to BYOND 516.1681 and the workflow's exact head commit;
artifacts are retained under `new-z-budget-<head>`. The tiny fixture's explicit
admission subclass is test-only. Neither the Europe-named durable fixture nor
the arithmetic Gaia cases measure a live map's memory or authorize production
allocation. CI success must be reported against its actual commit and selected
steps; source preparation or a skipped step does not establish native success.
