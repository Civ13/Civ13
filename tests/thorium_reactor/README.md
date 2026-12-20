# Thorium molten-salt reactor

`python3 tests/thorium_reactor/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 6x6 world.
It checks `code/modules/1713/machinery/reactor_molten_salt.dm`:

- a new reactor waits with its salt molten in the drain tank, and filling the
  core needs grid power;
- with radiator panels beside it, it runs near 650 C and burns fuel salt;
- thorium in the salt stretches the uranium;
- xenon builds up without the sparge and chokes power, and the sparge clears it;
- with the coolant pump off, power falls as the salt heats, the freeze plug
  thaws and the salt drains, leaving the vessel whole;
- without grid power the salt freezes and the plug thaws; the trace heaters
  thaw it and the fan freezes the plug again;
- a vessel worn through cracks and spills salt.

`--negative-control no-feedback` removes the negative temperature coefficient
and must fail on the "power falls as the salt heats" check.
`--negative-control no-drain` stops an open plug draining the core and must
fail on the drain check.
