# Handover while the old world saves, on the engine

`run.py` hands a real map from an old world to a standby in the same folder, over the same
lifecycle requests as the host, while the old world still saves
(`code/modules/persistence/stream/live_handoff.dm`). It compares everything that stands in the
new world with two ordinary loads of the same save, then kills the old world part-way, kills
the standby part-way, and hands over again after that. About four minutes on Linux; it is run
by hand, not by CI.

`--only time --map maps/nomads/nomads_gaia.dmm --things 30000` times it against an ordinary
handover on Gaia, in about 15 minutes. The host's side is tested in
`tests/gaia_host/test_shard_group.py` (`HandoverTests`).
