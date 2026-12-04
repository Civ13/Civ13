# Faction work orders verification

`python3 -B -m unittest discover -s tests/faction_work_orders` checks the
board and inactive-slot integration contracts.

`python3 -B tests/faction_work_orders/run.py --byond-bin "$BYOND_BIN"`
uses the pinned Linux compiler and DreamDaemon. The runner needs `strace`
and uses two DreamDaemons in a temporary folder with socket creation
denied. The first creates and fills physical orders and saves the board and
treasury with the production serializer. The second reloads the disk state,
checks balances and stock, and cancels the partially filled order.

The second launch also drives the worker from outside interaction range.
It exercises ordinary walking, reads, delivery and flint gathering. The
fixture supplies the already-admitted slot and steps the job timer directly.
