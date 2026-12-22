# Authored rooms, indoor topology and deterministic generation

Profile: INDOOR_LIMINAL. This is separate from geographic SURFACE, OCEANIC and
UNDERGROUND_CAVERN terrain semantics. Indoor cells model walls, solid authored
props, floor and sealed void, with room identity, typed connections and shared
progression. Native turf types, items, assets and z IDs belong to an adapter.

## Room families

The rooms, their furniture and their pictures are in [ROOMS.md](ROOMS.md). Every
family has an original authored mask, role/zone, anchors, typed sockets and light/
sound/rarity/material intent. No game/show room raster or third-party sprite is used.
Masks are collision plans, not an image or a native visual acceptance result. The
[version-1 asset-mask previews](ROOM-PREVIEWS.md) are rejected historical evidence,
not accepted room-layout examples.

The current canonical catalog is liminal-authored-rooms/0.3.0 (0.1.0 and 0.2.0 are
historical); its hash is pinned in `tests/liminal_maps/test_topology.py`.
Changing any geometry, socket, anchor or intent requires a new content version
and reviewed goldens. Rarity is a positive bounded integer selection weight,
not a promise of exact percentages in one small chapter.

## Grammar and zoning

The recipe has exact roles: ARRIVAL -> HUB x `hub_count` -> TRANSITION ->
LOWER x `lower_count` -> SERVICE -> EXIT, with an ALCOVE on every HUB when
`branch_alcove` is set. The upper row runs east to the stairs and the lower row comes
back west beneath it. Hubs are all different; the first lower room is the twin of one
of them. Discovery is in one of the alcoves when present, otherwise in a hub. The
service action requires discovery; the final connection and exit require service done.
All room instances must be reachable, including the detour. This is a deliberate
finite authored chapter, not a random spanning maze relabelled as rooms.

Cross-zone links are limited to OFFICE<->BUFFER, BUFFER<->UTILITY and
UTILITY<->EGRESS; same-zone links are allowed. A direct OFFICE<->UTILITY shortcut
is invalid. Entry/exit role counts, bounded work and progression are mandatory.
Later chapters may introduce repeated modules, return loops or another threshold
under a new recipe/version; those extensions must retain explicit room programs.
A walking graph may have loops. Surface river drainage rules do not apply.

## Typed sockets and portal contracts

Each socket declares stable ID, facing, center offset, aperture width, clearance
class, connection kind and native-admission state. All unused sockets must be
explicitly sealed; every used physical socket has exactly one mate. The baseline
prototype implements HUMAN_DOOR only, width 3, with opposing aligned apertures.
It rejects unknown sockets, multiple mates, mismatched facings/widths and implicit
cross-room openings. Sockets are walls in the mask until an approved link opens
both mating apertures. Solid furniture never fills a reserved approach.

Other kinds are implementation contracts, not working features:

| Kind | Required contract | Current prototype |
| --- | --- | --- |
| HUMAN_DOOR | Paired physical apertures, actor clearance, explicit gate flags | Implemented as abstract traversal edge |
| SERVICE_SOCKET | Power/audio/utility relationship, not a movement shortcut | Unsupported; reject |
| MAINTENANCE_HATCH | Audited actor class/size and access policy | Unsupported; reject |
| LEVEL_PORTAL | Exact paired logical destination, safe landing, unique IDs and lifetime/round checks | Unsupported; reject |

No native door lock, power connection or teleporter is implied by these data.
The initial finite round does not require level portals. A future portal graph
must prove destinations and return/egress behavior; it cannot invent an external
level or bypass a lock because two socket names look compatible.

## Geometry, clearance and progression

The blueprint has V=sealed void, W=wall intent, B=solid authored prop intent and
F=floor. An independent reconstruction from catalog+placements+sockets must
equal the stored blueprint. Rectangles cannot overlap. Rooms keep authored
anchor sites; geometry cannot smuggle an undeclared floor seam between modules.
The small proof supports rotation 0 only. Future quarter turns must transform
mask, anchors, footprint, offsets and facing together, with new fixtures; native
sprite directions are a separate audited mapping.

The point graph is insufficient. For actor radius r, navigable centers require
the entire (2r+1) x (2r+1) floor footprint. Authored room interiors and all their
inward socket approaches must connect at default r=0 (a person fills one tile). This is conservative
abstract tile clearance, not proof of current pixel/sub-tile actor collision.
Native collision/pathfinding must be validated against the chosen target source.

State search uses(position, monotone shared flags). Discovery grants FOUND_MARKER;
the service action requires it and grants SERVICE_DONE. The exit requires the
service flag and every required objective. Search starts independently at every
spawn, checks gate predicates on every aperture crossing, and requires all rooms,
required objectives and at least one final exit to be reachable. Keys behind
their own lock, cyclic prerequisites, unproduced flags and blocked anchors fail.
Items are not consumed or dropped in this proof; any future such mechanics need
a different native/state model. Extraction time, health and AI are not simulated.

## Determinism, controls and bounded failure

The prototype reuses verbatim existing stable_u64/canonical_hash helpers from
Civ13 commit 8f819a586484dadc66cb8b330df56922b699b7ff and the strict JSON/new-output
helpers. Geometry generation never loads DM code or an asset. Seed, exact config,
algorithm, content/catalog digest and profile version frame each random choice.
No wall clock, traversal-order RNG or process hash seed selects content.

The versioned configuration exposes:

| Control | Small-proof bounds/meaning |
| --- | --- |
| seed | ASCII 1-128 characters, explicit default liminal-0 |
| hub_allowlist | Nonempty unique subset of the authored hub families |
| hub_count | 1-4 different main-floor rooms, default 3 |
| lower_count | 1-4 lower-floor rooms, default 2 |
| branch_alcove | Whether each hub has a side room |
| actor_radius_tiles | 0 or 1; native capability remains unverified |
| min_spawn_exit_tiles |1-256 completed progression-route steps |
| max_rooms |6-16 resource cap; the default recipe has 12 rooms |
| max_blueprint_tiles |256-16384 finite cell cap |
| max_candidates |1-4; each attempt retained in the manifest ledger |
| max_search_states |1-100000; total exploration bound, never a partial pass |

Full configuration is part of the seed frame, including budgets. Changing it
can change selected content; replay requires the exact manifest. The larger mode
will add bounded room recipes/mix, group start sites and an approved native palette
version, rather than silently accepting unsupported controls. These caps are
engineering limits for an offline proof, not measured native host capacity.

Authoring catalog checks run first. Each bounded candidate assembles the chapter,
then validates graph, raster, clearance, zoning and progression independently.
A failed candidate is recorded with its reason; no invariant is relaxed. Candidate
or state budget exhaustion rejects the seed/config, without an accepted output.
No repair, global search, runtime mutation or overwrite of an existing file/save
is performed. Config, catalog, plan and output hashes bind a complete bundle.

The narrow proof writes JSON plan/manifest/proof/complete files only. It does not
emit a DMM, native assets, screenshots or a game-mode registration. Native export
is a separate source-backed slice, specified in SOURCE-AND-ACCEPTANCE.md.
