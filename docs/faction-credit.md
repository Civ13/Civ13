# Credit before coin (tally sticks)

Approved by Val on 2026-12-05 ("Build as recommended"). Code: `code/game/objects/structures/faction_credit.dm`; layout in `notice_board_sections_view.dm` (Fable 5.2). Probe: `tests/faction_credit`.

A town with no coin can still pay for work. A faction's work board pays in credit, the way pre-coin towns kept accounts on split tally sticks.

- **Cutting.** A work order can pay in "Credit (tally sticks)". It reserves nothing and needs no strongbox. On delivery the board cuts a stick for the pay: the deliverer gets the stock (`/obj/item/tally_stick`), and the board's credit book (`credit_foils`, tally id -> credits) keeps the foil.
- **Worth.** One credit is a promise of one silver's worth, the treasury's scale.
- **Bearer.** A stick can be traded, given or stolen like any item. Only the issuing faction's board honours it.
- **Honouring.** Officers (treasury power) set a credit price for each work-order good (`credit_prices`). Anyone at the board who holds a stick can hand it in for goods the board holds at those prices. Any change comes back as a new stick. The foil is struck before the goods move, so a stick pays once. A stick whose id and worth don't match a foil pays nothing.
- **Trust.** The board's Credit section shows how many credits the faction owes. Nothing caps what a faction promises.
- **Limits.** 5000 credits on one stick, 500 credits a unit, 500 foils in one book. When the book is full, credit orders refuse deliveries until sticks are honoured.

Nothing creates goods or coin. Sticks, foils and prices save with the world.

Not built yet (plan PR 2): honouring sticks for coin, and officers cutting a stick by hand. Wages and dues stay in coin.
