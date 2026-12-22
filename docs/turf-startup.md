# Large-map turf registration

Turf construction registers each tile in the global daylight registry. A list
union searched all previous tiles for every registration, producing quadratic
startup work on large maps. The registry now uses an
associative membership index (`code/game/turfs/turf_registry.dm`), which keeps
duplicate protection and handles native turf replacement retargeting list
references. Destroy removes registry membership.

Run the isolated production-constructor regression with:

```powershell
& '<verified-python>' tests/turf_registration/run.py --byond-bin '<516.1681-bin>'
```

The fixture checks initial counts, repeated constructors and native turf
replacement. It does not prove client rendering or whole-server longevity.
