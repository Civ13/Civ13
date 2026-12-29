# Hosting Titanfall Frontier

Titanfall Frontier runs high-mobility Pilot raids aboard the four-deck Dagger
shuttle safehouse with XCOM and Republic Commando tactical squad gameplay:
cover evaluation, flanking bonuses, Overwatch reaction fire, suppression,
downed/revive bleedout, an auto-filled 4-Pilot Commando fireteam with
persistent ranks and orders (`Form Up`, `Search & Destroy`, `Hold / Overwatch`,
`Revive`, and contextual maneuver spots), enemy pod activation with scamper-to-cover
AI, structured mission contracts (`sabotage`, `intel_slice`, `vip_rescue`,
`titan_hunt`), Jumpkits, orbital Titanfall call-ins, three Titan chassis
archetypes, anti-Titan weapons, and timed dropship evacuation.

On unified warzone maps (`frontier_angel_city.dmm` and `frontier_kodai.dmm`),
wide exterior Titan avenues with opposing IMC and Militia/Raider drop-pods sit
beside tight 1-tile indoor Scav/Pilot stealth lanes and manhole exits that
Titans cannot enter. Both safehouses connect to [Extraction Survival](extraction.md)
through dual-career switching, a shared Black Market for battlefield salvage,
and Water/Power reserve counters. See
[forever-winter-unified-plan.md](../forever-winter-unified-plan.md) for details.

## Setup

Enable `titanfall` from the launcher Games tab or run:

```sh
python scripts/shard-group/shard_group.py --config group.json game-on --game titanfall --apply
```

The default port is `2081` and the default starting map is
`maps/EFT/train_raid.dmm` (with `frontier_angel_city.dmm` and
`frontier_kodai.dmm` available in rotation). When the main group runs a
Gateway, players connect through the Gateway using `?mode=titanfall` or from
the Discord Activity mode selector.

## Management

Use `game-off --game titanfall --apply` to stop the Titanfall Frontier server.
Active Frontier raids end immediately while persistent Dagger shuttle
safehouse leases and Water/Power reserve counters remain stored.

## Configuration

Override the starting map or port in `titanfall.json` beside `group.json`,
or set `SERVER_NAME` in `overlay/titanfall/config/config.local.txt`.

## Troubleshooting

- **"Map not found"**: Ensure `maps/EFT/train_raid.dmm` and
  `icons/obj/titanfall.dmi` are present in the checkout.
- **Gateway does not list Titanfall Frontier**: Confirm `titanfall.json` is in
  `also_serve` on the main group and reload the Gateway.
