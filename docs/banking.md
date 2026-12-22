# Banks: deposits, loans and marine insurance

Code: `code/modules/1713/banking.dm`; loss hook in `code/modules/naval/hull_ledger.dm` (`sink()`).
Tests: `python3 tests/banking/test_source.py`; native probe
`python3 tests/ecology_spawning/run_linux.py . tests/banking/probe.dm`.

The 1713-1899 gap audit found no banks, credit or insurance: money stopped at coin, the fiat printer,
money changers (`docs/money-changers.md`), the stock market and faction strongboxes. Banks are
player-run like the money changer's table. Nothing pays coin a player did not put in.

## The bank counter

10 wood, economy & production, gated on the Printing Press (`printing_currency`, 1713), like the
stock market. Reuses the `good_desk` sprite. The first player to use an unclaimed counter can keep
it; a kept counter locks its vault. The keeper stocks the vault by using coin on the closed counter,
names the bank, and sets its terms. A keeper can give the bank up only with clear books.

Every bank has an id written on its papers, so a note is good only at the counter that wrote it.
Days are real days (`world.realtime`), so terms run across restarts. The books are a few lists of
plain numbers and text on the counter, saved with it.

The counter also changes coin and printed currency at rates the keeper posts: `docs/bank-exchange.md`.

## Deposits and bank notes

- Anyone uses struck metal coin on the counter and picks Deposit. The coin goes in the vault and they
  get a bank note for its weighed worth.
- A note earns the deposit rate the bank set when it was written (0 to 2 percent a day, simple
  interest), for at most 90 days.
- A note is a bearer paper: whoever brings it to the counter is paid its worth today, largest coins
  first. When the vault can't make up the sum in coin, the note stays good and on the books.

## Loans

- The keeper picks Lend coin, chooses someone standing at the counter, the sum, a rate (0 to 10
  percent a day) and a term (1 to 60 days). The borrower must accept; both must still be at the
  counter and the vault must still hold the sum.
- The loan is on the books under the borrower's character name and account. What they owe is the
  sum plus simple interest, never more than twice the sum.
- The borrower repays by using coin on the counter and picking Repay my loan. Payments go to their
  oldest loan first; a payment over what they owe comes back as a note.
- Anyone can examine the counter to read the books, including every loan and how overdue it is.
  Nothing collects a debt but the keeper: a bad debtor's name is public.

## Marine insurance

- A keeper who sets a premium rate (percent of the cover a day, up to 20) and a largest cover writes
  policies. Anyone picks Insure a ship, chooses a ship afloat registered to their party, a cover and
  1 to 30 days, and pays the premium from the coin in their hand. Change the vault can make comes back
  in coin; the rest comes back as a note. One policy per ship per bank at a time.
- When a hull goes down on deep water (`/datum/hull_ledger/proc/sink()`), every bank marks the
  policies in force on a ship of that name and party (`marine_insurance_loss()`).
- The holder brings the policy to the counter: a lost ship's claim pays the full cover, a lapsed policy
  is torn up, a policy still in force is read back. A claim the vault can't meet stays on the books,
  where everyone can see it.
