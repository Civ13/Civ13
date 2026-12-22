# Shop tills, clerks and company jobs

Code: `code/modules/1713/shop_till.dm` (till, clerks, paying in) and
`code/game/objects/structures/company_jobs.dm` (jobs), hooked from `vending_sales.dm`,
`fuel_pump.dm`, `marketplace.dm` and `noticeboard.dm`. Tests: `python3 tests/shop_till/test_source.py`;
native probe `python3 tests/ecology_spawning/run_linux.py . tests/shop_till/probe.dm`; whole-world
save/load in `tests/vending_load`.

## The till

A stall or fuel pump owned by a company keeps the coins themselves. A customer's coins wait in a
tray (`/obj/item/shop_tray`) and move to the locked drawer (`/obj/item/shop_till`) when something
is sold. Both are items in the stall's contents and save with it. `moneyin` only mirrors the tray.

- Change comes from the tray and the drawer. When those coins can't make it, nothing is sold.
  Operators put a float in by using coins on the stall.
- Prices round up to a whole copper, or a whole note of a printed currency.
- Sales tax leaves the drawer in whole coins and is credited to the buyer's faction. What the
  coins can't make yet stays in `tax_owed` and is taken at a later sale.
- The drawer has a fitted warded lock (`fitted_locks.dm`). The first operator who opens it gets its
  one key. After that the key decides, not the shareholder list: keys can be copied, lent or
  stolen, and the lock picked, forced with a crowbar on harm intent, taken off or replaced.
- Destroying the stall spills the coins.
- Using coins on a stock market pays them into a company's undistributed profits. Distribute and
  Withdraw then work as before. Company balances from before the change are untouched.

Money an old stall had counted becomes coins once, when its till is first used. A company pump's old
payments, which nothing could reach, move into its till the same way. Stalls owned by "Global" and
The Art of the Deal, Gulag 13, Pepelsibirsk and Kandahar keep the counted till.

## Stacks on a stall

A stall keeps the stacks themselves (`product_item`), so stone keeps its land, seed its strain and
cloth its colour. A sale splits off what was bought. A stack joins a listing only when the two could
be piled together (`stack_compatible`); otherwise it gets its own listing.
A sold-out listing keeps a one-unit `sample`, never sold, so the same goods can restock it. Listings saved before this
are only a count: those goods still come out as new, after any stacks added since.

## Clerks

A stock key, cut from Manage, lets whoever carries it add to goods already on sale. It opens nothing
else. Changing the stock lock makes old keys useless.

Wages are coins set aside in the stall (`/obj/item/shop_wages`). Stocking goods with the key earns one
day's pay per real day, drawn from Manage. Taking wages back leaves what was already earned.

## Company jobs

A company operator posts a job on any fastened notice board: logs, planks, flint, or more of what they
hold (same type and name). The whole pay moves from their hands and pockets into the job
(`/obj/item/company_job`). Anyone at the board can hand goods in and is paid at once. The company
collects the goods. Taking a job down returns the unspent pay. An officer of the faction whose
work board it is can take one down too, and the company then collects its coins there.

Limits: 4 jobs per company and 12 in all on a board, 100 units, 50 coins each. A board can't be
unfastened while it holds company coins or goods, and spills them if destroyed.
