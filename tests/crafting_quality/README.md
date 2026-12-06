# Crafting quality

`python3 tests/crafting_quality/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and checks, on a 6x4x1 world
(`code/game/objects/crafting_quality.dm`):

- The skill factor follows the crafting coefficient (0.9 + 0.1 x coefficient,
  clamped to 0.5-2.5), a master's is higher and capped at 1.15, and anyone
  who is not a human crafts at 1.
- A maker's roll stays within 5% of the factor; only a crafter at 1.75 or
  more rolls a masterwork, which adds 0.1.
- A made weapon takes the factor as its quality and maker quality, records
  the maker and updates its force. Stacks and uncrafted items stay at 1.
- Wear is divided by 1 + 2 x (maker quality - 1), through `apply_wear`.
- Assembly averages the parts' maker quality, nudges it by the assembler at
  half strength, and a masterwork part makes a masterwork piece.
- Armour protection follows quality at half strength, at most 10% either way.
- The quench tub hardens to 1.2 x grade x the smith's factor.
- Examine bands, including Masterwork.

Negative controls restore one old behaviour each and must fail:
`--negative-control no-wear`, `no-armor-swing` and `quench-wipes-skill`.
