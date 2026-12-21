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

## Stockpiles and hauling

A faction leader or an officer with works, treasury or registry power can
mark out rectangular stockpiles from the **Stockpiles** IC verb. Stand on the
south-west tile, choose the goods kind and dimensions up to 10 by 10, and name
the stockpile. A faction can keep up to 20 stockpiles. Floor tiles show a tint
for the stockpile's goods kind, and stockpiles cannot overlap.

Stockpiles count items lying on their tiles and up to one level inside items or
structures there. **Stockpiles** shows each stockpile's counts and the loose
goods outside stockpiles on the current level. Loose hauling goods exclude fixed
or special items, tables, and anything already inside a stockpile.

An officer with works, treasury or registry power can post unpaid hauling
orders from the verb or the board's **Post hauling orders** button. A stockpile
gets an order only when at least five matching loose units lie on the board's
level and no open hauling order already names it. Hauling orders share the
board's eight-order limit and never reserve coins. Marked hauling goods still
count as goods for paid orders if someone brings them to the board.

## Offline work controls

Members at a faction work board can see its **Offline work** section. The
leader or an officer can pause all offline faction work orders, or allow a
member house to rest while away. A house's own member can also choose whether
their house rests. These controls apply to **Complete Work Orders** only.
Personal study, flint and workshop jobs keep their own rules. Paused work waits
until the faction or house allows it again.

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
and travel effort. When no paid order is feasible, the worker carries loose
hauling goods to a named stockpile, sets them down, and reports the units to
the hauling order. The worker keeps checking for new orders during its
two-minute assignment and waits before retrying a full, empty, or out-of-sight
board. Low health, hunger, thirst, or a blocked route pauses work. Equip a
backpack with room for the worker to put away its pay and free a hand for
later trips. The board accepts only the units still requested on return.
Any goods it cannot accept stay with the worker.

## Server integration

Use `work_orders_read(H)` on a physical noticeboard after the character
reaches it. Unauthorized reads return null, while an empty list means the
board has no open work. Each row is a detached list with `id`, `item`,
`remaining`, `pay`, `coin`, `urgent`, `kind`, and `stockpile`. Hauling rows
use `kind = "haul"`, `coin = "haul"`, `pay = 0`, and the target stockpile's
name. A job may choose from this
snapshot and then collect or craft through its ordinary authorized actions.

After returning to the board, call `work_orders_deliver(H, id, held_item)`.
It rechecks membership, reach, the held item, space, remaining quantity and
funds immediately before exchange. Its return value is the count delivered
or zero. Route planning and stock custody stay with the job that produced
the goods. Standalone and sharded assignments use this same contract.
