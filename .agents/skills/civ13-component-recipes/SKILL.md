---
name: civ13-component-recipes
description: Make or change Civ13 crafting recipes so tools, machines, weapons and furniture are built from reusable parts (heads, handles, bindings, machine parts) at the right bench, with the Atlas, tests and wiki follow-ups. Use when adding or reworking any crafting recipe.
---

# Component-based recipes

The maintainer's design direction: items are built from parts, not from piles
of raw material. Read the current files below before writing code; these
notes can go stale.

## Principles

1. **Build from parts.** A crafted item takes shaped parts (head, handle,
   binding, gear set, shaft, bushings, springs, drive chain) plus a small
   amount of bulk material.
2. **Reuse existing parts.** Search `config/craft_needs.json` and the
   component benches before inventing a part. A new part needs a use in at
   least one other recipe, or a clear future one.
3. **Primitive tools follow the same rule.** Stone and flint tools need a
   shaped head and a wood handle, plus a binding (sinew, cord or similar)
   where the head is lashed on.
4. **Benches assemble, but never replace field crafting.** Assembly uses or
   extends a `/obj/structure/component_workbench`
   (`code/game/objects/structures/blacksmithing/component_workbench.dm`). Where
   hand crafting in the field is feasible, keep it.
5. **Keep research gates and eras.** A rework changes inputs, not who can make
   the item. Parts must be reachable in every era and recipe list that uses
   them.

## Where things live

- Part lists: `config/craft_needs.json`. `"metal_parts": true` makes
  `craft_need_items()` count only parts where `part_is_metal()` is true.
- Handles: the title lists in `code/game/objects/items/stacks/craft_needs.dm`
  (`crafting_handle_title_words`, `crafting_handle_titles`,
  `crafting_handle_title_exclusions`). Add a new hafted tool there, not to
  `produce_recipe`. `apply_tool_handle()` in
  `code/game/objects/items/weapons/material/material_weapons.dm` applies the
  handle's stats.
- Tool heads: `code/game/objects/structures/blacksmithing/tool_heads.dm`
  (`work_tool_head_parts`, `fit_tool_components`, `recover_tool_head`); stone
  heads are in `material_recipes_global.txt`.
- Bench state is stored as text or numbers, with derived lists rebuilt in
  `after_load()`. List-of-type vars are dropped when a character travels.

## Gotchas

- Some tests transpile slices of `produce_recipe` to Python, so declare new
  locals at the top of the proc.
- Player Help caps Atlas recipe conditions at 500 characters. Put "metal ..."
  in input names, not in conditions.
- New globals must be lazy (`civ13-global-init-limit`).
- New sprites follow `civ13-art-and-ui`.

## Checklist

1. Grep for existing parts and recipes that use the item.
2. Change the recipe, the bench and the guard text in the Crafting window.
3. Regenerate the Crafting Atlas in the same PR:
   `python3 scripts/agent_preflight.py generated --write`.
4. Compile with 0 errors, run the focused tests (`agent_preflight.py pins`
   lists them) and preflight (`civ13-pr-preflight`).
5. Fill the PR's player-facing `Changelog:` line (`civ13-merge-and-changelog`).
6. Update the wiki guide (usually `wiki/src/guides/Guide_to_Crafting.md`) in
   the same PR or right after the merge (`civ13-wiki-guides`).
7. Report which other recipes could reuse the new parts.
