# Freight to other lands

Hired hauling between the lands of a shard group. Code:
`code/modules/naval/freight_abroad.dm`. Probe: `tests/freight_abroad/probe.dm`.
Freight within one land is [separate](craft-core.md#contracts-and-freight).

## How it works

"Freight for other lands" in the freight menu of a freight depot or mooring
post. The row shows when the group has another land in `land_stages`, or when the
board already holds such freight.

1. **Send.** The goods are the item in the sender's other hand or what a closed,
   unlocked crate within 2 tiles holds: up to 20 things and 28 size units, one person's
   load. The item in the active hand is the pay. The sender names the land, the
   person or faction it is for, a deposit in coins (0 to 500) and 3, 7 or 14
   days. Goods and pay are sealed in one `/obj/item/freight_bale`, which waits in
   an `/obj/craft_contract/abroad` at the board.
2. **Take.** Anyone holding the deposit may take the bale. No registered craft is
   needed.
3. **Carry.** The bale is an ordinary item with the real goods in its contents,
   so it crosses with a walker, a cart, a carriage, a vehicle, a ship or a train
   through the existing travel records. The offer is refused unless
   `region_travel_generic_kind()` can record the whole bale.
4. **Deliver.** At any board of that land, or by clicking the addressee with the
   bale, who must accept. The carrier gets the pay and a signed
   `/obj/item/weapon/paper/freight_receipt`. A board keeps the bale for the
   addressee or the sender.
5. **Settle.** The receipt, handed in at the board the bale left from, gives its
   bearer the deposit and ends the contract. It is a sheet of paper, so a homing
   pigeon can carry it.

The sender may withdraw a bale nobody has taken. A bale brought back whole
returns the deposit and goes back on offer. Once the time is up the sender may
keep the deposit; until they do, a late receipt still settles it.

## Why it is built this way

- **No messages between worlds.** The origin learns of a delivery only from the
  receipt, as it would before the telegraph. Nothing here uses the transfer
  relay, so host agents need no update.
- **The deposit is the security.** A thief who breaks the seal has the goods and
  the pay, and the deposit is lost. No list says who may haul.
- **The address is a label.** It is matched against the person's name or their
  faction's (`freight_addressed_to()`), so the sender must write it right.
- **The receipt cannot be written by hand.** It carries the bale's `seal_code`,
  which nobody is shown.

A land that reloads an older save forgets what happened after it, as with
anything else a traveller carried.
