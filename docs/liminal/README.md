# Liminal Facility design milestone

Read [mode loop and decisions](MODE-DESIGN.md), [authored room contracts](ROOM-GENERATION.md)
and [source, export and acceptance plan](SOURCE-AND-ACCEPTANCE.md).
The [early-1990s and shared-level policy](ERA-AND-SCENARIOS.md) separates the
escape scenario from the independently designed powered-gateway expedition.
The [version-1 previews](ROOM-PREVIEWS.md) are rejected historical evidence,
not accepted room designs. The rooms in use are drawn in
[Rooms](ROOMS.md). The separate [renderer fidelity study](RENDERER-FIDELITY-STUDY.md)
audits connected walls, open hall context and semantic furniture without revising
the catalog or claiming native acceptance.
The original [room catalog](room-archetypes-v1.json) is the historical design input.
The [topology tool](../../tools/liminal_maps/README.md) uses the rooms in
[`rooms.py`](../../tools/liminal_maps/rooms.py).

This design precedes implementation commits. It chooses a finite offline-generated
map, existing Civ13 assets first, explicit authored progression and independently
validated room/door/clearance topology. It does not approve third-party asset
ports, native execution, live server selection, merge or deployment.

Design audit baseline: Civ13 commit
`10d264e5896221b34949ee4b67c0fd2b94bde249`. Existing surface/oceanic/cavern
profiles retain their own versions and evidence. The indoor backend must remain
separate from the Nomads terrain palette and its native mapping.
