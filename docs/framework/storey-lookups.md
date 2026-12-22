# Storey lookups

On a storey map one turf holds several floors. `locate(/obj/structure/bed) in T` and
`for (var/mob/M in T)` see what stands on every storey of T, so a bed in the loft above, or a
body in the cellar below, answers for the tile beside someone. This is where most storey bugs
come from: items landing on the ground under an upper floor, bodies on another storey acting as
walls, water or fire passing through floors.

Ask about one storey instead (the shared core's core/core/datums/places.dm):

| Instead of | Use |
| --- | --- |
| `locate(type) in T` | `storey_locate(type, T, who)` |
| `for (var/x in T)` | `for (var/x in storey_contents(T, who))` |
| a known storey number | `storey_locate_at(type, T, storey)` |

`who` is whoever asks, usually `src`; a held item counts as being on its holder's storey. With
no loft pieces in the world these cost the same as the plain lookup. A lookup that must see every
storey (an explosion that breaks every floor, clearing a tile, map generation) says so with
`// any storey` on its line.

Some things belong to the whole tile, not one storey: roofs, floor covers, vehicle frames, the
storey pieces themselves, lighting overlays and map markers. A mob on a vehicle's upper deck still
stands in its frame, and a cover is the tile's floor. They are listed under `any_storey_types` in
`tools/storeys/storeys.json` and never flagged. A lookup on another z-level (the level below a
falling wall, a building's paired floor) is not about the asker's storey either, so it also gets
`// any storey`. Review every line `fix` rewrites before committing it.

## The check

`tools/storeys/check_storey_lookups.py` (from civ13-core) flags `locate(type) in X` and
`for (... in X)` when X is a tile: `get_turf()`, `get_step()` and their kin,
`locate(x, y, z)`, a typed turf variable or field (the variable of a loop over tiles included),
`loc` in a mob, structure or machinery proc, or `M.loc` of one of those.
`tools/storeys/storey-baseline.json` lists the lookups Civ13 already had; it only shrinks. Its
`next` part lists what only a newer tool sees: an older check ignores it. CI checks
that both parts hold only lookups the base branch already has.
An entry whose lookup is already gone is a note, not a failure: two merges that cross can leave
one on master. `fix --new` drops it.
Settings are in `tools/storeys/storeys.json`.

    python3 tools/storeys/check_storey_lookups.py check --dme civ13.dme --config tools/storeys/storeys.json --baseline tools/storeys/storey-baseline.json
    python3 tools/storeys/check_storey_lookups.py fix --new --dme civ13.dme --config tools/storeys/storeys.json --baseline tools/storeys/storey-baseline.json
    python3 tools/storeys/check_storey_lookups.py fix --prefix code/modules/naval ...   # sweep a folder of baseline lookups

`fix` rewrites lookups in object and mob procs to ask about src's storey. A lookup in a global,
turf or datum proc is listed for a person, who picks whose storey it means.

The `Storey lookups` workflow (`.github/workflows/storey-lookups.yml`) works like the raw
reference check (docs/framework/raw-references.md): the tool and baseline decide as they were
where the branch forked from or last merged master, a
fix commit is pushed to branches of this repository when the fixed tree compiles, and anything
else becomes a review posted by `raw-refs-review.yml`.

Tests: `tools/storeys/test_check_storey_lookups.py`.
