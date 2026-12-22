# Bank exchange desk

Code: `code/modules/1713/bank_exchange.dm` and `exchange_board.dm`, on the bank counter of `code/modules/1713/banking.dm`
(`docs/banking.md`). Printed currency: `code/modules/1713/fiatcurrency.dm`.
Tests: `python3 tests/bank_exchange/test_source.py`; native probe
`python3 tests/ecology_spawning/run_linux.py . tests/bank_exchange/probe.dm`.

A money changer's table (`docs/money-changers.md`) changes struck coin. A bank counter changes coin
and printed currency, so the money of different factions and nations can be traded against each other.
Rates are set by the keeper and paid from the vault. The real-world price feeds of
`exchange_rates.dm` are not used here.

## Rates

- Money is posted under a key: `coin:<issuer>` (`coin:` is unmarked coin) or `note:<currency id>`.
- A key has a buy rate and a sell rate in silver for 100: 100 silver of weighed worth for coin (so it
  reads as a percentage), 100 notes for printed currency. 0 means the bank doesn't buy, or sell, it.
- The sell rate can't be under the buy rate, so changing money back and forth never costs the bank.
- Printed currency also has a most the bank will hold. Anyone with a printer can make notes, so this
  bounds what a keeper can lose on a currency that turns out to be worthless.
- The keeper can keep an amount of coin back. The desk never pays out coin below it.
- Up to 20 kinds of money. A keeper adds a printed currency by holding a note of it or having one in
  the vault.

## A trade

`exchange_quote()` works out what the vault can pay and how many pieces that costs, rounded up to a
whole piece. The customer hands over only those and keeps the rest, so a nearly empty vault makes a
smaller trade. The quote is worked out again after the prompt and must still match.

A note counts only when its name matches the currency on this land's list, because another land can use
the same id for a different currency. Such notes don't stack together either.

## Rates by wire

A counter within two tiles of a telegraph can read the posted rates of every bank whose telegraph is
on the same line of poles. The wire carries rates, not what a vault holds.

## The exchange board

`code/modules/1713/exchange_board.dm`. A cable network terminal or land data terminal has an
**Exchange board** page. It gathers every bank with a powered terminal within two tiles of its counter
on the same network.

- Rates: for each currency, the market rate and the best bank to sell to and buy from. The market rate
  is the average of the last 3 days' trades weighted by their silver worth. With no trades there is none.
- Past trades: one point a day for up to 14 days. A bank keeps its last 100 trade sides.
- Offers between banks: a keeper at a terminal beside their own counter can post up to 5. They are
  notices only. Banks settle by moving the money, for example with hired hauling
  (`docs/freight-abroad.md`).

## Saved currencies

The list of printed currencies is a global and is not saved. Before this change a restart emptied it,
which left printers and notes without a currency. Each printer now saves its own entry
(`currency_record`), and printers and notes put their currency back on the list in `after_load()`. A
printer from an older save is known by its name until a note of its currency loads.
