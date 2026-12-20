# Station cargo

`python3 tests/station_cargo/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 6x6 world.
It checks `code/modules/station_cargo/station_cargo.dm`:

- every crate pack holds real items and has a price;
- pads and budget displays join the cargo office;
- anyone can ask for a crate, at no cost and without calling the freighter;
- approving pays from the budget and calls the freighter; a request the budget
  can't cover is refused, and a request can be turned down;
- the freighter leaves each approved crate on a pad with stacks at full amount,
  buys what is left on the pads (an empty crate and building sheets), leaves
  what it can't sell, and goes home with nothing left to bring;
- the budget display shows the budget.

`--negative-control free-orders` stops approval charging the budget and must
fail on the payment check. `--negative-control no-sales` stops the freighter
taking what it buys and must fail on the sale check.
