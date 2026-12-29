# Hosting Extraction Survival (EFT)

Extraction Survival runs tactical raid maps (Factory, Customs, Woods, Reserve,
The Lab, Interchange Mall, Industrial District, and Modern City) with
persistent private safehouses, trader loyalty levels, barter trades, black
market escrow, insurance returns, and free Scav runs.

## Setup

Enable `extraction` from the launcher Games tab or run:

```sh
python scripts/shard-group/shard_group.py --config group.json game-on --game extraction --apply
```

The default port is `2061` and the default starting map is
`maps/extraction/extraction_factory.dmm`. When the main group runs a Gateway,
players connect through the Gateway using `?mode=extraction` or from the
Discord Activity mode selector.

## Management

Use `game-off --game extraction --apply` to stop the Extraction server cleanly.
Active raids end immediately, while account profiles, stashes, hideout rooms,
and insurance mail remain persisted in account storage.

## Configuration

Override the starting map or port in `extraction.json` beside `group.json`,
or set `SERVER_NAME` in `overlay/extraction/config/config.local.txt`.

## Troubleshooting

- **"Map not found"**: Rebuild or pull the latest Civ13 checkout so
  `maps/extraction/extraction_factory.dmm` is present.
- **Gateway does not list Extraction**: Confirm `extraction.json` is listed in
  `also_serve` on the main group and reload the Gateway.
