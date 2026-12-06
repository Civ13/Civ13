# Wild forage and forest floor probe

```bash
bash scripts/cloud_byond_setup.sh   # once per cloud session
python3 tests/ecology_spawning/run_linux.py . tests/wild_forage/probe.dm
```

On Windows, use `./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/wild_forage/probe.dm`.

Production sources run in the shared constructor fixture with ordinary startup
disabled, on a 60x60 temperate grass level. It checks that each forage patch
grows only where its environment fits (trees close by, a tree overhead, water
beside it, burned ground for fire morels) and in season; picking, bare and
regrowing patches, out-of-season withering; that raw food gives a little and
roasting multiplies it, raw morels carry food poisoning; fire morels coming up
once by a remembered grass fire after a delay and old burns being forgotten;
forest-floor undergrowth growing only among trees and stopping when full; the
grove noise used when seeding fresh maps; named grove sites growing in full
on a fresh map and a tree at a time on a saved world (not in winter), each
climate's grove tree and an expedition land's grove read from its land file;
and the saved/runtime fields.

Not established: client visibility, the live scheduler loop, art in a real
client, or the fill pace on a real map.
