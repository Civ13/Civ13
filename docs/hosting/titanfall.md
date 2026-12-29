# Hosting Titanfall Frontier

Titanfall Frontier runs high-mobility Pilot raids aboard the four-deck Dagger
shuttle safehouse with Jumpkits, Pilot tacticals, orbital Titanfall call-ins,
three Titan chassis archetypes, anti-Titan weapons, Frontier AI drop-pods,
and timed dropship evacuation.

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
safehouse leases remain stored.

## Configuration

Override the starting map or port in `titanfall.json` beside `group.json`,
or set `SERVER_NAME` in `overlay/titanfall/config/config.local.txt`.

## Troubleshooting

- **"Map not found"**: Ensure `maps/EFT/train_raid.dmm` and
  `icons/obj/titanfall.dmi` are present in the checkout.
- **Gateway does not list Titanfall Frontier**: Confirm `titanfall.json` is in
  `also_serve` on the main group and reload the Gateway.
