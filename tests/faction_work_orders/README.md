# Faction work orders verification

`python3 -B -m unittest discover -s tests/faction_work_orders` checks the
board and inactive-slot integration contracts.

`python3 -B tests/faction_work_orders/run.py --byond-bin "$BYOND_BIN"`
uses the pinned Linux compiler and DreamDaemon. The runner needs `strace`
and uses two DreamDaemons in a temporary folder with socket creation
denied. The first creates and fills physical orders and saves the board and
treasury with the production serializer. The second reloads the disk state,
checks balances and stock, and cancels the partially filled order.

The research fixture audits the catalog against the current era bills,
prototype nodes, gated atlas routes, explicit recipe alternatives and bench
sample and reaction tables. It posts through the noticeboard action and
checks exact materials, staged components, wrong sample composition,
whole-vessel delivery, partial payment, repeat delivery, membership changes,
worker exclusion and recovery of the physical goods and escrow after restart.

The second launch also drives the worker from outside interaction range.
It exercises ordinary walking, reads, delivery and flint gathering. The
flint fixture supplies the admitted slot and steps the timer directly.
The funded plank case grants the exact slot through the production
assignment, drives it through ordinary felling and milling, checks the
return and payout, and reclaims the grant at the saved-body claim boundary.

`python3 -B tests/agent_observe/run.py --byond-bin "$BYOND_BIN" --sharded-faction-orders`
uses both region agents to dispatch the same order to the exact home slot,
observe the home scheduler's payout, and remotely reclaim during the next
felling wait. `--sharded-custody` also runs the other custody scenarios.
