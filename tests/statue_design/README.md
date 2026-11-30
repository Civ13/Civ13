# Designed statues and figurines

Statues are carved in a pose (standing, seated, one arm raised, kneeling, on
horseback) with an inscription and the carver's name; small figurines in the
same poses stand on tables and count as art when set down
(`code/modules/1713/statue_design.dm`, docs/statue-design.md).

- `test_statue_design.py`: offline contracts, including that every pose has
  its art in `icons/obj/statue_poses.dmi`. CI suite `statue_design`.
- `probe.dm`: native probe of the pose icon, drape overlay, material tint,
  inscription cleaning, figurine design and the art rule:

```
python3 tests/ecology_spawning/run_linux.py . tests/statue_design/probe.dm 300
```
