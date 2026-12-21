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

## Research orders

Officers can use **Post a research order** on the same board. Enter part of
the good's name, choose the quantity and pay, and select **Find good and post**.
If several goods match, choose the exact material, sample, or item from the
results. Try `copper ingots`, `bronze working`, or `salty water`. Orders larger
than 100 units can be posted in batches.

The catalog uses the era bills, registered prototypes, research-linked
crafting routes and alternatives, and the supplies for working demonstrations
and bench investigations. Keep using the research bench or the relevant
station to conduct the research after collecting goods from the board.

- Stacks pay by unit. A prototype or individual component pays by item.
  Where a recipe needs a particular material or assembly state, deliver that
  version of the item.
- Fluids pay by whole measured unit. Bring a pure fluid in an ordinary open
  vessel or a gas in its charged gas vessel. For a water sample, match the
  bench's requested water quality. For molten casting material, bring the
  matching fired casting pot. The vessel and its contents transfer together.
  If it holds more than the order still needs, prepare a smaller dose before
  delivering. Water samples need at least two units per vessel and cannot
  leave a one-unit remainder. Officers collect the original vessel with its
  contents.
- Research orders are fulfilled by players. **Complete Work Orders** continues
  to handle its existing logs, planks and unworked flint orders.

Terrain, fixed stations, character knowledge and legacy research points have
no inventory delivery. Optional bench boosts lack a required material bill.

## Hauling orders

The leader, or an officer with **stores** power, can post an unpaid order at
the board for 1 to 100 units to be carried to one of the faction's
stockpiles. A stockpile has one hauling order at a time, and hauling orders
share the board's eight-order limit. Removing the stockpile removes its order.

Units count when a member picks goods up off the ground outside the faction's
stockpiles and sets them down inside the named one, if the stockpile takes
that kind. The same hook counts goods brought by players, away workers
(`faction_away_work.dm`) and Complete Work Orders
(`inactive_faction_haul.dm`). Moving goods about inside the stockpiles, or
taking them out of a chest, counts nothing. The Discord order list leaves
hauling orders out.

## Complete Work Orders

On an opted-in persistent world, open **Characters** and choose
**Complete Work Orders** for an eligible inactive slot that belongs to a
faction. Start the worker within sight of its faction's work board. The worker
walks to the board, reads it within normal interaction range and turns in
actual goods. **Reclaim AI control** ends the assignment, as does taking
control of the slot.

On sharded worlds, Characters sends the assignment to the inactive slot's
home through the existing dispatch and custody service. Check and reclaim
the assignment from Characters.

The worker can deliver held goods, gather unworked flint from a stocked
rock, or fell a reachable live tree for logs. For logs, give it an axe in the
active hand and leave the other hand free. For planks, it also needs ordinary
sawmill research and an accessible, anchored primitive sawmill. Either fit
a blade in that mill while playing the exact slot or leave sharpened flint
in the worker's other hand and an empty mount. The worker takes one freshly
felled log per plank trip and can reuse the blade for later commissions.
Spare logs and bark stay at the work sites.

Feasible urgent orders take priority, followed by the amount already held
and travel effort. With no paid order it can fill, the worker carries loose
goods near a stockpile to fill a hauling order, if the faction's work details
let it haul (`faction_work_details.dm`); it needs a free hand and a
stockpile on the ground floor. The worker keeps checking for new orders during its
two-minute assignment and waits before retrying a full, empty, or out-of-sight
board. Low health, hunger, thirst, or a blocked route pauses work. Equip a
backpack with room for the worker to put away its pay and free a hand for
later trips. The board accepts only the units still requested on return.
Any goods it cannot accept stay with the worker.

When the faction's leader chooses **Members rest** (While Away, or the
gateway's Characters desk), new assignments are refused and a running worker
pauses until members may work again. A member's own Work or Rest choice only
covers working while logged off.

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
the goods. Standalone and sharded assignments use this same contract.
