# Era medicine

Offline checks, run by the `era_medicine` suite in `scripts/ci_baseline.py`:

    python3 -m unittest discover -s tests/era_medicine

The treatment matrix on the pinned engine:

    python3 tests/ecology_spawning/run_linux.py . tests/era_medicine/probe.dm 300

- The matrix loads from the compiled resource and every remedy names a real
  research node.
- Handbook advice follows the epoch: no aspirin or penicillin in 5000 B.C.,
  never penicillin for flu, found-only remedies listed apart.
- First-epoch routes are supplied with no research: wild herbs steep, and
  salt, sugar and water mix into saline glucose.
- Fluids give cholera a slow supportive course and do nothing for plague.
- The centrifuge blood report names the donor, the poison and its dose, and
  confirms the illness.

Render the wiki table: `python3 scripts/medicine_matrix.py` (`--check` validates).
See [docs/era-medicine.md](../../docs/era-medicine.md).
- Phase 2: handbook first-aid lines follow the epoch (washing from the start;
  wine rinses and bone setting at 313 B.C.), and five units of wine count as
  a spirits rinse while water alone does not.
- Phase 3: a sickroom (a bed under a roof with another bed within two tiles)
  gives a severe illness a slow course of care once Field Surgery is known,
  and not with one bed, in the open, or for flu.
- Phase 3c: a break under a deep cut or puncture is an open fracture; it
  mends at half pace until set, and only a Surgical Theory surgeon sets it,
  once the wound is clean.
- Phase 3d: with Sanitation, a sickroom with a washed sheet on the bed and
  no filth within two tiles cares faster; vomit or a bloodied sheet spoils it.
  A sheet on another storey does not count toward sanitation.
- Phase 6e: the handbook on a bag, box or open crate, with blank paper in
  the other hand, writes a supply manifest of dressings and doses inside.
