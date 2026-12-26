# Shared preferences and account files

Every region of a shard group reads and writes one preferences file per account,
`<group root>/shared-prefs/<k>/<ckey>.txt`
(`code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm`), so
settings and tutorial progress travel with the player. A lone server keeps
`SQL/charprefs.txt`. The other account files (ship sketches, the sticker album,
nomad reputation, god names, rites and customs, bed loss notices) live in
`<group root>/shared-accounts/` the same way (`code/modules/persistence/account_files.dm`).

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
reloads what another region wrote and keeps its mute and last address; a
toggle that is off by default stays on once turned on, and one turned back on
in another region comes back on; the cursor loads as a file; the gateway reads
and writes. Sketches, the album, nomad reputation and god
names are seeded from the mainland's copies and then written to the shared
folder; a returning player's sketches and reputation are read again; a changed
god file is read again; a bed notice waits in the shared folder and names the
land. No client joins, so `client/New` and the real
handover are not driven.
