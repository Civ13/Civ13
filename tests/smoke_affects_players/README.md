# Smoke affects players

Native probe for the smoke clouds in `code/game/objects/effects/effect_system.dm`:
smoke screens choke (up to 20 breath loss), sleeping smoke puts people to sleep,
mustard gas burns skin, eyes and lungs, a gas mask and a suit protect as each
cloud describes, overlapping clouds count once a second, and a cloud stays on
its storey.

```bash
bash scripts/cloud_byond_setup.sh
source /root/byond-516.1694/byond/bin/byondsetup
python3 tests/smoke_affects_players/run.py --byond-bin /root/byond-516.1694/byond/bin
```

The runner compiles the committed sources (`git archive HEAD`), so commit first.
