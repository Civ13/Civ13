# Raw chemical feedstocks

Offline source checks, run by the `chemical_feedstocks` suite in `scripts/ci_baseline.py`:

    python3 -m unittest discover -s tests/chemical_feedstocks

The brine cell and the gasbag pour on the pinned engine, without a client:

    python3 tests/ecology_spawning/run_linux.py . tests/chemical_feedstocks/probe.dm 300

- Salt water poured into a brine cell gives its salt and its water; each
  powered step turns 2 salt and 2 water into 1 hydrogen, 1 chlorine and
  2 sodium hydroxide. Pipes carry the products out and salt in.
- An empty glass container draws chlorine or sodium hydroxide from the cell.
- A gasbag pours ten units at a time into a reaction bench's secured beaker,
  and the bench then makes hydrogen chloride from the cell's products.
- The quicklime split (Galvanic Cells, one lump per kit use) is covered from
  source because it needs a character and a timed action.
