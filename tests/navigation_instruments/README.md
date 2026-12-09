# Navigation instrument checks

Run the source checks with `python3 -m unittest discover -s tests/navigation_instruments`.

Run the full-source BYOND probe with
`python3 tests/ecology_spawning/run_linux.py . tests/navigation_instruments/probe.dm 150`.
It checks voyage factors and a real timed sextant action. A daytime sight with
a chronometer reports latitude and longitude; nightfall during the sight
prevents a reading and explains why. A lean-to added during a sight also
prevents a reading. A loft blocks the view from below while a character on
its open top can still take a sight from the same map tile.
