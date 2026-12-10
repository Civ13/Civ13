# Silk

On Linux, load the pinned BYOND libraries first:

```bash
source '<pinned BYOND bin directory>/byondsetup'
```

```powershell
./tests/resource_extraction/run.ps1 -ByondBin '<pinned BYOND bin directory>' -Probe tests/silk/probe.dm
```

The probe runs `code/modules/1713/silk.dm` in the shared resource-extraction fixture. The lid cases use the real reeling wait. The fixture stands in for some other waits, the egg roll and placing output in hands.

It checks the following:

- **Mulberries:** in Asia a broadleaf tree is a mulberry. Grab intent picks 2 mulberry leaves; help intent and an interrupted pick give nothing; sometimes the leaves carry silkworm eggs; a stripped tree gives no more. A pine is no mulberry, Gaia has none, and a land that is not a continent keeps its mulberries.
- **Rearing:** a silkworm tray refuses ordinary leaves, takes six mulberry leaves, and starts a batch once it has eggs. The batch gives six cocoons and keeps the eggs, which can be taken out again.
- **Reeling:** cold water reels nothing, and no reeling finishes during a world save. Cooling the water or closing the bucket during reeling leaves the cocoons intact. An open bucket of hot water lets the player reel five cocoons into five silk threads.
- **Material:** silk cloth is the `silk` material.
