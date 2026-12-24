# Hosting Hotel Delphine

A hotel to meet, dance and furnish a room in, played on the Civ13 page inside Discord or, after signing in with Discord, in a browser. It is a prototype.
[How it works](../hotel.md).

It is not a server: it has no port and no world of its own. It opens inside the tutorial region, which is always up and
never saves, and needs nothing of that world.

## Setup

1. Set up [Civ13 inside Discord](../../tools/discord_activity/README.md#run-it) and name its config in the main group
   file (`discord_activity`).
2. Have a tutorial region (kind `TUTORIAL`) in the main group, and start it.
3. In the page's private config list who may come in (`servers` and `players`) and leave `everyone` off. The hotel's chat
   has no moderation yet, so let in only people you know.
4. In the Games tab choose **Hotel Delphine** and press **Switch on…**. The page starts again within a minute and has a
   **Hotel** link. No world restarts.

## Management

- **Switch off…** takes the link and the way in away. Guests are sent out, and the tutorial and the game's page keep
  running.
- Nothing in the hotel is saved. Rooms go back to their plan when the tutorial restarts.
- Who may come in is read when the page starts: after a change run these from the Civ13 checkout, with your main
  group file:

  ```
  python scripts/shard-group/shard_group.py --config earth.json discord-app-stop
  python scripts/shard-group/shard_group.py --config earth.json discord-app-start
  ```

## Configuration

`"hotel"` under `discord_activity` in the main group file names the region it opens in. The tab writes the tutorial's id.
Another region that is always up and never saves works too: write its id there and use **Apply host settings** on the
old and the new region.

## Troubleshooting

- **"This host has not set up" the page, or "has none" for the tutorial.** Do steps 1 and 2 above.
- **"The Discord page is open to everyone".** Turn `everyone` off in the page's config, then start the page again.
- **"The Discord page was stopped by hand".** Run the second command under [Management](#management).
- **The tab says to switch it on or off again.** The tutorial region's settings could not be written the last time. The
  answer said why. Put that right and press the button again.
- **The link is there but the hotel does not open.** The tutorial region is not running, or it runs a build from before
  the hotel. Update it.
- The page's own log is `discord-app\service.log` in the main group's root.
