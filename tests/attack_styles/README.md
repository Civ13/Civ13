# Attack styles

Native probe for `code/game/objects/attack_styles.dm`: style hit kinds (swing
cuts, thrust pierces, bash bludgeons), force costs (thrust 0.85, bash 0.7),
halberd and naginata styles, and the Measured stance leaving the swing against
mail but keeping it against no armour.

```bash
python3 tests/attack_styles/run.py --byond-bin <BYOND bin>
python3 tests/attack_styles/run.py --byond-bin <BYOND bin> --negative-control no-style-kind
python3 tests/attack_styles/run.py --byond-bin <BYOND bin> --negative-control no-force-cost
python3 tests/attack_styles/run.py --byond-bin <BYOND bin> --negative-control no-measured-pick
```
