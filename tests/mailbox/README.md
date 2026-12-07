# Sending a letter through a closed mailbox

The isolated BYOND probe checks that posting moves the exact letter from the
sender's hand, leaves the other hand alone, and respects a full box, an open
envelope, and a letter the sender cannot release.

```sh
python3 tests/ecology_spawning/run_linux.py . tests/mailbox/held_letter_probe.dm
```
