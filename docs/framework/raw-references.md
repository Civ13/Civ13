# Raw references and lazy fields

A raw reference is a field that points straight at another object in the world. It breaks when
the two end up in different saves (another level, another region) and it keeps deleted objects
alive. The goal is that every such field is a lazy field, a weak field, or marked carried.

| Field points at | Use |
| --- | --- |
| Something saved elsewhere in the world (a door, a ladder's other end, a vehicle) | `LAZY_VAR(/obj/type, name)` to declare, `SET_LAZY(name, value)` (or `SET_LAZY_ON(obj, name, value)`) to set |
| Something only this round cares about (`tmp`, or a type with `should_save = FALSE`) | A plain field set with `SET_WEAK(name, value)`, cleared when the target is deleted |
| Something the holder carries in its contents | A plain field with a `// carried` comment |
| Something the holder makes and deletes itself (a HUD panel, a drawn overlay) | A plain field with an `// owned` comment |
| Whatever carries or made this one (an organ's body, a button's action) | A plain field with a `// holder` comment |
| A turf | Leave it; turfs are found again by place |

Reading a lazy field is plain `name`: it holds the object while it is loaded, and comes back on
its own when the target loads. The macros live in `code/__defines/lazy_refs.dm`; the code is
`code/datums/lazy_fields.dm` and `code/datums/lazy_ref.dm`. Both mirror the civ13-core files
until Civ13 builds on the core submodule.

## At save time

The saver no longer drops a cross-level field to null. When a saved field points at a movable on
another level, `cross_level_field_ref()` saves a lazy reference instead, the loader binds it when
the target loads (`lazy_ref_guard_restore_fields`), and the field is listed in
`data/logs/raw_refs.json`. A target saved before it had a persistent id is found again on its last
turf. List members that cross levels still save as null.

## Converting a saved field

A save made before the change holds the field itself and no `name_ref`. The loader still reads it
and gives it a lazy reference when the load ends (`lazy_fields_adopt()`), so existing worlds keep
their links. Before converting a field, check these by hand:

- **Only saved because of the pointer.** A target in nullspace (`new/obj/x` without a place) is
  saved only through the raw pointer. Move it into the holder and mark it carried instead.
- **Saved lists.** A type that saves only its `map_storage_saved_vars` needs `name_ref` there.
- **Region travel.** Code that copies fields by name (`vehicle_codec.dm`) must set a lazy field with
  `set_link_field(name, value)`.
- **Clearing.** The field is cleared the moment its target is deleted. Code that still needs the
  target then (a fall when a tree is cut down) must run on the deletion itself.
- **The user of a window** or anything else that only matters this round is `tmp`, not lazy.

## In CI

`tools/refs/check_refs.py` reads `civ13.dme` and lists raw references.
`tools/refs/refs-baseline.json` holds the ones Civ13 already had; it only shrinks.

    python3 tools/refs/check_refs.py check --dme civ13.dme --config tools/refs/refs.json --baseline tools/refs/refs-baseline.json
    python3 tools/refs/check_refs.py fix --new --dme civ13.dme --config tools/refs/refs.json --baseline tools/refs/refs-baseline.json
    python3 tools/refs/check_refs.py fix --prefix code/modules/multiz ...   # convert a folder of baseline fields
    python3 tools/refs/check_refs.py fix --from-report data/logs/raw_refs.json ...   # fields a save found

The `Raw references` workflow (`.github/workflows/raw-refs.yml`) runs on pull requests that touch
DM code. It checks with the base branch's tool and baseline, so a pull request can't add to the
baseline. When it finds new raw references:

1. It runs `fix --new`. On a branch of this repository, when the fixed tree compiles, it pushes a
   fix commit to the pull request. Set the `REFS_FIX_TOKEN` secret to a token that can push, so
   that commit gets its own CI run; the workflow token works but starts no new run.
2. Anything it can't push (a fork, a fix that doesn't compile, a rewrite it can't make with
   certainty) becomes a review from `raw-refs-review.yml`: suggestions on the changed lines, the
   rest in the review's body.

The check also catches a plain write to a field that is already lazy, such as `engine = E` where
`engine` is a `LAZY_VAR`: it compiles and works until the next save, which then loses the link.
`fix --new` rewrites it as `SET_LAZY`. Writes inside an expression, through `vars[]` or on a receiver
whose type the tool can't confirm are not reported.

The fixer converts a field whole or not at all: a field with any write it can't rewrite with
certainty (inside an expression, through `vars[]`, or on a receiver whose type it can't confirm)
is left as it was and listed for a person. `fix --new`, `--prefix` and `--from-report` convert only
lazy fields: a weak field they find is listed too, because `SET_WEAK` forgets a value that is being
deleted (a room once lost a life support unit that was being removed). Convert one by hand with
`fix --field owner.name` after checking its uses. Pull request code runs only in the read-only `tests`
and `compile` jobs; the scan, fix and push jobs use the base branch's tool on an untouched
checkout, and the push applies only the fixer's diff.

Tests: `tools/refs/test_check_refs.py`, `tools/refs/test_ci_review.py`, and the save/load probe
`tests/lazy_refs/run.py` (controls `no-save-guard`, `no-last-place`, `no-restore-registration`).
