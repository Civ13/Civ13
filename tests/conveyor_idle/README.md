# Conveyor idle

Belts and switches find each other through `conveyor_belts()` and
`conveyor_switches()` instead of scanning the object loop. A belt joins the
object loop in `setmove()` only while it runs and leaves once stopped or broken.
Switches are never on the loop: flipping one applies its position to the line
at once, and placement and reload apply it after a short settle.

- `python3 -B -m unittest discover -s tests/conveyor_idle`
- `python3 tests/ecology_spawning/run_linux.py . tests/conveyor_idle/probe.dm 120`
