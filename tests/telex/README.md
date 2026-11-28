# Telex

With the repository's pinned BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/telex/probe.dm 240
```

The native fixture checks the teleprinter character set and length cap, the
pole-line walk (a branch line, an unwired machine and the sender itself),
blank-paper loading, printing with header, the five-message holder without
paper, no answer-back from an unpowered machine, held messages printing oldest
first when paper is loaded, and a save and load of a telex with its station
name and held messages through the production exporter and loader.

For client acceptance, build two telex machines and a few communications
poles three tiles apart, set each machine within two tiles of a pole, power
each with an adjacent laid cable (drag it onto the machine), name both
stations, load blank paper in one and send it a message from the other.

Radiotelex: the same probe checks that a long-range relay beside a pole on the
line serves the telex (one off the line does not), that a send queues one
envelope on the reserved `telex` channel with station, address and text, and
that an arrival prints once at the addressed station (or every station for
ALL), names the far station and land, and keeps to teleprinter characters.
The fixture has no transfer agent, so its relay counts as on the air.

For client acceptance across lands, key a powered relay with an antenna on a
telex line in each of two lands with the same key, then choose
**Another land (radiotelex)** when sending.
