# Crafting quality

`code/game/objects/crafting_quality.dm`. Who makes a thing matters: the
maker's crafting skill sets how good it is and how long it lasts.

## Numbers on every crafted item

| Var | Meaning |
| --- | --- |
| `crafting_quality` | Overall quality. Hand weapons scale damage by it; armour scales protection by half of its distance from 1, at most 10% either way. Fine steel, the quench tub, case-hardening and clay-hardening raise it. |
| `maker_quality` | The maker's (or assembler's) skill factor. `apply_wear` divides wear by `1 + 2 x (maker_quality - 1)`. Hardening steps that set quality to a fixed level multiply by it. |
| `crafted_by` | The maker's character name, shown on examine. |
| `masterwork` | A top crafter's exceptional roll. |

All four are numbers or text, so world saves and the generic region-travel
record carry them. The narrow hand-weapon travel record (`region_travel_gear.dm`)
steps aside for marked items so nothing is lost.

## The maker's roll

- Coefficient: the effective crafting coefficient (`getStatCoeff("crafting")`), clamped to 0.5-2.5.
- Factor: `0.9 + 0.1 x coefficient` (0.95 to 1.15; an ordinary crafter is 1.0), plus or minus 5% at random.
- Masterwork: from a coefficient of 1.75, a `(coefficient - 1.5) x 20` percent chance, adding 0.1.

`crafting_skill_factor(H)` is the factor without the spread, for fits that
must not be random (machine parts fitted by hand).

## Where it applies

- Hand crafting (`produce_recipe`), the anvil (`finish_forged_piece`, before
  the quench), the toolsmith's bench, the bowyer's bench and the armor
  assembly workbench take a maker's roll with `apply_maker_quality(H, item)`.
- Assembly from parts (the tool assembly workbench, armour from fitted
  components) uses `apply_assembly_quality(H, item, parts)`: the parts' mean
  maker quality, nudged by the assembler's roll at half strength. A masterwork
  part makes a masterwork piece.
- Stacks never take a mark.
- Hatchets keep their own head/handle wear (`misc.dm`) and do not yet divide
  wear by maker quality.

Tests: `tests/crafting_quality` (native probe with negative controls).
