# Telephone switchboard

With the repository's pinned BYOND:

```sh
python3 tests/ecology_spawning/run_linux.py . tests/telephone_exchange/probe.dm 240
```

The native fixture builds two pole lines that do not touch with a switchboard
between their end poles, and a third line out of its reach. It checks that the
board serves the phones on both lines and no other, that the operator answers
a caller, refuses the caller's own number and phones on unserved lines, rings
the far phone while the caller holds, allows one patch at a time, joins the
two phones when the far one answers and frees itself, that hanging up ends the
joined call, that with no answer the operator gets the caller back, that a
caller hanging up while holding drops the patch, and that an unfastened board
serves nothing. Timers are not running in the probe, so it calls the board's
check directly.

For client acceptance, build a switchboard (Utilities research) within two
tiles of the end poles of two separate communications pole lines, with a
telephone by each line. Ring the board's number (examine it) from one phone,
answer at the board, Alt-click it and enter the other phone's number.
