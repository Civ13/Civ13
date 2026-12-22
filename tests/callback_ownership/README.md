# Callback ownership

Run `run.py --byond-bin <516.1681-bin>` using a verified Python interpreter.
Compiles the shared core's callback source (`core/core/datums/callback.dm`) in a
closed-port isolated world. Checks reusable targets, global procs, stored and
call-time arguments, overlapping sleeping asynchronous calls, and that a destroyed
target is never called. `--baseline` checks the committed older Civ13 source, which
still called a destroyed target and must fail those two assertions. This establishes callback semantics, not whole-game memory bounds.

The baseline source is pinned to commit f556e39b93fc97f41020b2d8c5f2abed63fab497.
With --baseline, exit success means the exact expected ownership failures were
detected without compiler warnings or runtime errors; the old production code
is still defective. Optional --evidence-dir <directory> retains compile/runtime
logs, tested production/fixture sources and JSON provenance with source hashes,
HEAD, dirty-tree status and expected/observed control failures. Dirty checkout
results are source-hashed evidence rather than an exact clean-commit claim.
