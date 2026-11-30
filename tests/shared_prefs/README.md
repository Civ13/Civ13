# Shared preferences

Every region of a shard group reads and writes one preferences file per account,
`<group root>/shared-prefs/<k>/<ckey>.txt`
(`code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm`), so
settings and tutorial progress travel with the player. A lone server keeps
`SQL/charprefs.txt`.

```sh
python3 -B -m unittest discover -s tests/shared_prefs -v
python3 tests/shared_prefs/run.py --byond-bin <pinned bin> --evidence-dir <fresh dir>
```

`run.py` compiles the full DME without maps and runs `probe.dm` in
`<evidence>/group/europe`, with `gaia` (the mainland), `asia` and a gateway beside
it: a lone server reads `SQL/charprefs.txt`; before an account has its shared file
the mainland's row wins, then this region's, then another land's, never the
gateway's; the file is created with its folder and replaced in place with no temp
file left; once it exists it wins over every regional row; a cached datum
reloads what another region wrote and keeps its mute and last address; the
gateway reads but never writes. No client joins, so `client/New` and the real
handover are not driven.
