# Ballistic armour families

Native probe for `code/game/objects/ballistic_families.dm`: soft, steel and
ceramic gun ratings by bullet kind, the `gun:<kind>` key, pre-modern shot and
fragment protection, loose plates, ceramic cracking and backface bruising.

```bash
python3 tests/ballistic_families/run.py --byond-bin <BYOND bin>
python3 tests/ballistic_families/run.py --byond-bin <BYOND bin> --negative-control no-kind-key
python3 tests/ballistic_families/run.py --byond-bin <BYOND bin> --negative-control no-factors
python3 tests/ballistic_families/run.py --byond-bin <BYOND bin> --negative-control no-premodern
```
