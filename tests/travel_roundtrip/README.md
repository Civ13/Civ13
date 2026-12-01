# Region travel round trip

An item that crosses to another region is written into a generic record
(`code/modules/persistence/region_travel_generic.dm`) and rebuilt from it the
way a world load rebuilds a saved item. Anything the record cannot carry (a
list of types, a list of datums, an image) or that the item does not set again
after a load is lost on the way. That is how gunsmithed pistols stopped
taking magazines (#8256).

```sh
bash scripts/cloud_byond_setup.sh   # once per container
source ~/byond-516.1689/byond/bin/byondsetup
python3 tests/travel_roundtrip/run.py --byond-bin ~/byond-516.1689/byond/bin --output /fresh/dir
```

`run.py` boots the game headless with a small map and `native_probe.dm`
appended. The probe makes every `/obj/item` type the record accepts, and every
gunsmithed gun (each receiver with each feeding system, set to its second fire
mode), and items carrying hidden magic state (a worn repository with keepers,
ties and day counters, each item enchantment, a blessing, an attuned
material), sends each through `region_travel_generic_kind()` and
`region_travel_make_generic()`, and compares every saved field before and after.
A magic item must also rejoin the repository or enchantment index it belongs
to. Fields that only point at things outside the item are left out, and a field
may come back as `before_save()` wrote it. A run takes about ten minutes.

Each difference is written to `losses.txt` in the output directory as
`<type> <field>: before -> after`. `known_losses.txt` lists the `<type> <field>`
pairs that differ today and why that is accepted. The run fails when:

- a pair differs that the list does not hold (a new loss: fix it, or add it
  with its reason when the arriving value is the right one);
- a listed pair no longer differs (remove it);
- an item fails to rebuild, or a runtime error comes from region travel or
  gunsmithing.

`--only <text>` checks only labels containing the text, prints the differences
and writes each record to `records.txt`, for debugging one type. `--write`
rewrites the list from a run; restore the reason comments by hand afterwards.

CI runs it in the building-levels job on extensive runs and on persistence
integration runs, and the weekly native sweep runs it too.
