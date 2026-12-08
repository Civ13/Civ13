# Furniture joinery checks

Run the table-frame payment regression with the repository's pinned BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/furniture_joinery/table_frame_payment_probe.dm 180
```

The native fixture runs the timed iron, glass, and wood construction actions.
If the input can no longer pay for the tabletop at the end of the wait, the
frame must stay intact. A normal retry spends one sheet or log and finishes
the frame.
