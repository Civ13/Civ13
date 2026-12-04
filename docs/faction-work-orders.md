# Faction work orders

A faction leader or member with treasury power can designate one existing,
fastened noticeboard as the faction's work board. Stand beside the noticeboard
and use **Designate as faction work board**. Its ordinary paper notices keep
their original access rules.

## Post and deliver

1. Keep funds in the faction's designated, closed strongbox on the board's
   level. At the board, select logs, sawmill planks, or unworked flint, enter
   1–100 units, and set the per-unit pay in whole copper, silver, or gold
   coins of one denomination. Choose **Urgent** to raise its priority.
2. **Reserve coins and post** moves the full budget out of the strongbox
   into the board's escrow. The selected denomination must be available in
   the strongbox. The board supports eight open orders.
3. A member holding the correct goods stands beside the board and chooses
   **Deliver held goods** on the desired order. It accepts up to the amount
   still wanted, leaves excess in hand, and pays the agreed amount from
   escrow. If both hands are occupied the coins drop at the worker's feet.
4. Officers use **Collect one delivery** with a free hand. They can use
   **Cancel and refund** to return the unused coins to the faction's closed
   strongbox. Completed deliveries and their payouts stand.

The normal world save records the physical orders, escrow coins, delivered
goods and debited treasury. Destroying a board spills its escrow and
deliveries on its tile. Account membership comes from the character's faction.
Company supply-stall permissions and balances are separate.

## Complete Work Orders

On an opted-in standalone persistent world, open **Characters** and choose
**Complete Work Orders** for an eligible inactive slot that belongs to a
faction. Start the worker within sight of its faction's work board. The worker
walks to the board, reads it within normal interaction range and turns in
actual goods. **Reclaim AI control** ends the assignment, as does taking
control of the slot.

This draft checks for logs and planks held by the worker and can gather
unworked flint from a reachable, stocked rock using the game's ordinary
action. It prioritizes feasible urgent orders, then the amount already held
and travel effort. Unavailable materials, a full hand, unsafe movement,
health, hunger and thirst can pause work. Assignments expire after two
minutes. The worker stays on its current level and leaves other players'
stock and containers alone.

## Server integration

Use `work_orders_read(H)` on a physical noticeboard after the character
reaches it. Unauthorized reads return null, while an empty list means the
board has no open work. Each row is a detached list with `id`, `item`,
`remaining`, `pay`, `coin`, and `urgent`. A job may choose from this
snapshot and then collect or craft through its ordinary authorized actions.

After returning to the board, call `work_orders_deliver(H, id, held_item)`.
It rechecks membership, reach, the held item, space, remaining quantity and
funds immediately before exchange. Its return value is the count delivered
or zero. Route planning and stock custody stay with the job that produced
the goods. Workshop and sharded assignment support can use this same
contract when available.
