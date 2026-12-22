# Lazy references across a world save/load

`python3 tests/lazy_refs/run.py --byond-bin <BYOND bin>` compiles the production
game with normal startup disabled and runs Save_World, ClearMap and Load_World on
a 6x4x2 world. It checks the lazy references in `core/core/datums/lazy_ref.dm`:

- a mutual pair on one level, a link from the upper level down, and a link to an
  item on the other level all bind to the restored objects after load;
- a link to an object deleted before the save stays empty, reads as gone and
  leaves nothing waiting once the load ends;
- an animal leash (`following_mob`) and a ladder pair across the two levels
  (`target`) come back to the exact restored partner;
- a ladder pair saved before lazy references (no saved link) finds its partner
  once every level is loaded, and `set_target()` drops the old link's binding;
- with a fixture `/datum/unloaded_store`, a target that left the world but is
  kept by the store reads as unloaded, and read, write and proc calls go to its
  saved copy; a bind waits and completes the moment the target is loaded again.

`--negative-control no-restore-registration` stops the loader registering
restored objects and must fail on the first pair. `--negative-control no-wake`
stops waiting links from binding when their target arrives and must fail on the
ladder whose partner loads with the later level.
`--negative-control no-legacy-rederive` skips finding the partner of a ladder
saved before lazy references and must fail on that pair.
