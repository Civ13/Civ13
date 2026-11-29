# Train edge crossing checks

- `python3 -B -m unittest discover -s tests/train_edge -v`: offline source
  contracts (payload fields, arrival and replay hooks, railhead advertisement,
  whole-party departure order).
- `python3 tests/train_edge/native_probe.py --byond-bin <pinned bin> --output <fresh dir>`:
  one headless world (crossroads mall map) lays a line to the east edge,
  captures a locomotive with a rider and a loaded crate, makes the driver's
  real travel payload, strips the train, arrives the payload on the west
  line and rebuilds a turned-back trip. No transfer agent or second world.
- `python3 tests/train_transfer_codec/run.py --byond-bin <pinned bin> --evidence-dir <fresh dir>`:
  the `edge_*` checks (landing strips, fresh track, rider collection, record
  and payload validation).

Not covered: a live trip between two running worlds, real clients, save/load
of an arrived train.
