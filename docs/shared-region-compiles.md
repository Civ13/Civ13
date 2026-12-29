# Migrate region groups to a shared compile checkout

## Invariants

- Gateway version authority (Val, 2026-12-15): mainland syncing is
  deprecated. In a group with a Gateway, every region compiles exactly the
  Gateway's installed build, and maintenance updates the Gateway first. The
  `compile_source_region` lines below describe groups without a Gateway and
  the shared checkout itself, which the key still turns on.
- Aurora / Earth: `"compile_source_region": "gaia"`. Gaia is the mainland.
  Gaia advances through its existing update flow. Other regions build at
  Gaia's verified commit, or an explicitly pinned compatible Match Gaia /
  maintenance commit. Preserve existing ocean ordering and Gateway's
  explicit-only restart policy. A staged but not installed Gaia build is not
  authority for other regions.
- TDM: `"compile_source_region": "barracks"`. Update Barracks first. Battle
  follows the installed Barracks commit at a round boundary, including voted
  map compiles, and Gateway follows it when explicitly updated. A missing or
  inconsistent Barracks build record defers a follower rather than building
  upstream HEAD. If a newer voted build fails, Battle keeps its existing
  executable and map; it does not compile a new map against a stale commit.
- Only one source worktree per group compiles, under the existing compile
  lock. This is a disposable checkout of the approved commit, **not** the
  running Gaia or Barracks directory. Each compile still selects its own map
  and applies its own overlays. A staged region stores only its own DMB/RSC
  pair under `<group root>/.staging/.artifacts/<region>`. Its readiness record
  verifies both files. Staging never publishes into a live slot.
- Region runtime directories, their checked-out files, live and rollback
  slots, config, native libraries, SQL queues, logs, saves and transfer
  records remain separate. Do not remove or junction runtime files as part
  of this migration. Removing live source copies is a separate change
  requiring an inventory of host and runtime file reads.

## Rollout

1. Use an approved maintenance window. Back up each group JSON and snapshot
   its normal configuration and persistence backups. Record active commit,
   game process IDs, slots and readiness for Gaia / Barracks and one follower
   on each host. Inventory existing legacy staging/rotation worktrees with
   `git worktree list --porcelain`; record their sizes. Wait for existing
   compiles, Battle rotation, handovers and region updates to finish.
2. Update the host-management code by the normal host procedure. TDM's
   between-round script is read from Battle's own checkout; install the new
   code on Battle once **before** enabling the key. First get Barracks and
   Battle onto the same approved bootstrap commit by the normal maintenance
   flow. Never copy the Persistence checkout or its private overlays to TDM.
3. Add the key to the applicable group JSON. Use the normal launcher / host
   controls to reload or restart only the host service if necessary to load
   the new scripts. Adding the setting does not itself require a world
   restart, a rebuild, or a second setup of the group.
4. Canary at the next approved build: on Earth, stage Gaia, then let Gaia
   install and verify its new commit. Stage an offline region with a different
   map (for example Rail Yard); inspect its stage status, the two artifacts,
   and their recorded commit, then install/start only that canary. On TDM,
   advance Barracks first, then check a Battle round boundary with a different
   voted map. Observe that both used the single group compile directory.
   Check unchanged game PIDs during staging, the expected active map and
   commit after cutover, save/load and travel on Earth, and Battle return to
   Barracks on TDM. Keep Gateway on its existing manual update schedule.
5. Let other regions take the update normally; do not bounce the whole group.
   After all old stage/rotation workers and consumers have drained, inventory
   old folders again. Preserve non-reproducible files, then remove only
   verified, unneeded registered worktrees at `.staging/<region>` and
   `.rotation/<region>` using normal Git worktree removal. Do not force removal
   of an unexpectedly dirty worktree; inspect it and handle it separately.
   Keep the shared source, new artifact directories, and all live region
   paths. Measure freed space separately from normal save/backup growth.

## Rollback

Wait for compile/rotation/install jobs to drain and restore the previous
group JSON (remove `compile_source_region`). Switch the host service back
through its normal controls if needed. Stage again with the legacy layout
if an older host script cannot recognize the staged artifacts. Do not
downgrade a running world simply to revert the compile layout: installed
worlds and their saves/rollback files remain in their original locations.
If a canary cannot start or load, stop rollout and use the existing recovery
procedure for that region and its matching save rather than mixing binaries
or saves from different revisions.

## One build for every land

`"shared_build": true` in the group file (default `false`) makes the compile
checkout build all of a saving group's lands at once. It needs
`compile_source_region`.

A land's own build differs from the others only by the map compiled into it.
Here `scripts/shard-group/region_maps.py` writes each land's map as DM code (the
kinds of cell, which the compiler must know) and a grid file in the `.rsc`, and
the compiled map is one cell. `lay_region_map()`
(`code/modules/region_maps/region_maps.dm`) lays the land that `REGION_MAP` in
the region's `config/config.txt` names, at the start of `world/New()` and in the
order the engine makes a compiled map. The host writes that line for every
region of a saving group, with or without the key. A build with one map
compiled in ignores it. A shared build ends at once when the line names no land
it holds.

The first region that needs a revision compiles it. The result stays in
`<group root>/.staging/.artifacts/.shared-build`, and the next regions copy it
into their own artifact folder and check it as they check a build of their own.
A copy is taken only when the revision, the overlay files that enter a compile
and, for a map outside the repository, that map's text are still the same.
Otherwise the region compiles again, for all lands.

These keep a build of their own:

- An expedition slot that holds a land or a mine: its map can change without a
  new revision. A free slot shares.
- A land whose map has several levels, an area with settings of its own, or a
  cell with two turfs. `own_build` in `.shared-build/build.json` gives the
  reason for each.
- Regions of a group that doesn't save, such as TDM, where Battle compiles the
  map that was voted.
- A revision from before `region_maps.dm`.

A world on a shared build logs `BUG: Finished erasure with refcount=1` for
`region_maps.dm` once per start. That is expected: the start-up code deletes the
empty default area of the one-cell map, and BYOND itself keeps a reference to
any area that has had ground. A build of a land's own never logs it.

Saves are the same in both kinds of build, so a land can move between them at
any update, and a rollback slot of the other kind still starts. To turn the
shared build on or off, change the key: the next build of each region follows
it, and no world has to restart for it. `tests/region_maps/run.py` compares both
kinds on the engine.
