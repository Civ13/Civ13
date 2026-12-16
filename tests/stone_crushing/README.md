# Stone crushing

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/stone_crushing/probe.dm
```

Production sources run in the shared resource-extraction constructor fixture with ordinary game startup disabled. Only the hand crusher's action wait is replaced, through a probe subtype, so the production crushing loop runs unchanged. A real cable/engine reservation powers the stamp mill.

The probe checks the per-age odds tables and weighted roll, one-stone payment per roll, output congestion refusing before any stone is spent, the worked loop and its distance and anchoring guards, the stamp mill hopper limit, start/stop/toggle callbacks, the four-second stamping interval, power release, empty-hopper stop, the inherited load hook, unloading, research gates and the actual recipe catalog, the reused DMI states, and the blast quarry sheet: every cluster, ore streak and rubble state the code can ask for, the rubble pile sizes and the cluster's drawn stages.

Both machines reuse existing art: the grindstone state in `icons/obj/structures.dmi` and the industrial drill states in `icons/obj/machines/mining_drill.dmi`. Runtime fixture checks do not establish graphical interaction, full-world persistence or live balance.

Hold stone blocks or quarry rubble and select **Prospect** to see the possible
crusher yields per piece. The probe checks that the action leaves the stack
and the next random roll intact and reports the same profiles used by both
machines, including age gates and the land each stone block was found on (`stone_origin.dm`): unknown blocks use Gaia's rates.
