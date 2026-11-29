# Fax machine

With the repository's pinned BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/fax_machine/probe.dm 240
```

The native fixture checks the random four-digit number, dialling on the pole
line (same line only, never the sender), blank-paper loading, a facsimile of a
written page printed through the printing press copy rules on the receiver's
paper while the original stays with the sender, the out-of-paper and no-power
answers, refusal of a page changed after scanning, and a save and load of a
fax machine with its number and paper through the production exporter and
loader.

For client acceptance, build two fax machines (Automation research) within two
tiles of connected communications poles, power each with an adjacent laid
cable (drag it onto the machine), load blank paper into one, then use a
written page on the other and dial the first machine's number (examine it).
