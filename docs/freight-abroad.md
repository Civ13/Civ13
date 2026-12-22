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

## Carried by away members

Code: `code/modules/agent_control/faction_away_travel.dm`. Probe:
`tests/faction_away_travel/probe.dm`.

An officer with the stockpiles power picks an open bale ("Ask a member to carry
one"), which sets `ordered_by` on the contract. An
[away worker](agent-control.md#away-workers) of that faction then takes it by day,
if their player chose Travel (shared record `away_travel`, off by default) and work
details let them haul.

- **Same rules as a player.** They call `take()`, `hand_in_bale()`,
  `hand_in_receipt()` and `region_edge_step()`. The deposit comes from the coins
  in their hands or pockets, and they walk every tile.
- **The trip is on the body.** `away_errand` is saved and travels in the character
  record. `travel_errand()` reads what to do next from the land they are in and
  whether they still hold the bale or the receipt, so a restart, a crossing or a
  visit by their player needs no repair.
- **A player always comes first.** The crossing moves the account's home, so a
  player who joins is sent to the land their character is in. Someone in the lobby
  takes their own arrival.
- **Both lands need it.** A land that reads `away_errand` says `away_travel` in its
  shard group description. Nobody sets off for an awake land that does not.
- **The land stays awake.** `gaia_host.py` does not freeze an empty land while its
  snapshot counts `away_travellers`; each counts for at most 6 hours after they
  start or arrive. A host still running the older script freezes the land, and the
  trip goes on when it next wakes.
- **Turning back.** Twelve walks in a row that fail, or Travel turned off, set
  `turned`: they bring the bale back whole and get the deposit.

They cross at edges `region_edge_destinations()` lists.

### By truck

Code: `code/modules/agent_control/faction_away_haulage.dm`. Probe:
`tests/faction_away_travel/truck_probe.dm`.

The officer chooses **On foot** or **By truck** (`by_truck` on the contract). The
worker takes one of the faction's trucks, as for a
[trip for goods](agent-control.md#away-workers), and up to `AWAY_HAUL_BALES` bales
bound for the same land that were asked for by truck, as far as their coins cover
the deposits.

- **Before anything is taken** the key, the fuel, a clear way to the depot and to the
  border are all found. The key comes from a stockpile and goes back to it.
- **The errand names the truck** by its `keyed_vehicle_id`, so the trip goes on after a
  restart, a crossing or a visit by their player.
- **Bales** too big for a cargo hold lie on an open tile of the truck. Receipts they
  have no hand for go in a hold.
- **The crossing** is a player's: `drive_over()` drives off the edge and
  `ground_crossing.dm` does the rest. A refusal is logged and tried again.
- **Stuck.** After three failed drives the truck is left where it stands, and they
  finish on foot with what they can carry.
- **Both lands need it.** A land says `away_truck` in its shard group description.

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
