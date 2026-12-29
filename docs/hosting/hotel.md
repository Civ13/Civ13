# Hosting Hotel Delphine

A social hotel to meet, chat, dance, furnish personal rooms, and play table minigames on the Civ13 page inside Discord
or, after signing in with Discord, in a browser. [How it works](../hotel.md).

It is a server of its own (`hotel.json`, kind `HOTEL`) with one small world that stays off the BYOND hub. It runs
beside the main world and leaves the tutorial region for practice rooms. Guest profiles, personal rooms, and moderation
records are saved as JSON under `data/hotel/` in the hotel's server folder.

## Setup

1. Set up [Civ13 inside Discord](../../tools/discord_activity/README.md#run-it) and name its config in the main group
   file (`discord_activity`).
2. In the Games tab choose **Hotel Delphine** and press **Switch on...**. The first time it sets up `hotel.json`,
   compiles and starts the hotel world, and restarts the host service. The page starts again within a minute and has a
   **Hotel** link. No port forwarding is needed on the router because players reach it through the Discord page.

Access follows the Discord page's private config (`servers`, `players`, and `everyone`).

## Moderation

Hotel Delphine includes built-in chat filtering (word and link filter), guest reporting, and moderator actions (mute,
unmute, kick, ban, unban, and `/api/hotel/modlog`).

- Add moderator Discord user IDs to `hotel_moderators` in the Discord Activity config JSON (an array of Discord ID
  strings), or set the comma-separated `HOTEL_MODERATORS` environment variable on the Discord Activity service.
- Moderator status is checked and injected server-side by the Node bridge; clients cannot grant themselves moderator
  permissions.
- Active mutes, bans, and the moderation audit log persist in `data/hotel/moderation.json`.

## Management

- Choose **Hotel Delphine** under **Server** in the Host server tab to start, stop, restart or update it.
- **Switch off...** stops the hotel world and keeps it off; guests are sent out at once without a countdown. The main
  world, the tutorial and the game's page keep running, and the **Hotel** link is taken off the page.
- Public rooms reset to their plans on restart, while guest profiles (`data/hotel/profiles.json`), personal rooms
  (`data/hotel/rooms.json`), and moderation state (`data/hotel/moderation.json`) persist across restarts.
- It restarts onto an update by itself: at once while nobody is inside, otherwise after a countdown and at most every two
  hours.
- Access lists and `hotel_moderators` are read when the page starts: after a change run these from the Civ13 checkout,
  with your main group file:

  ```
  python scripts/shard-group/shard_group.py --config earth.json discord-app-stop
  python scripts/shard-group/shard_group.py --config earth.json discord-app-start
  ```

## Configuration

- The hotel runs on port 2021 by default (`hotel.json`), or the next free port if 2021 is taken. Use **Front door and
  ports...** with **Hotel Delphine** chosen under **Server** (or `game-on --game hotel --port N` before first setup) to
  choose another port.
- It stays off the BYOND hub (`"public": false`), and the host service only passes its address to the Discord page while
  it is switched on.
- Game settings: **Host settings** with **Hotel Delphine** chosen under **Server**.

## Troubleshooting

- **"This host has not set up" the page.** Do step 1 above.
- **"The Discord page was stopped by hand".** Run the second command under [Management](#management).
- **The link is there but the hotel does not open.** The hotel world is still starting or stopped. Choose it under
  **Server** in the Host server tab to check its state and log (`logs\world.log` in its folder).
- **Moderators do not see Mute/Kick/Ban buttons.** Check that their Discord user IDs are listed in `hotel_moderators`
  (or `HOTEL_MODERATORS`) and restart the Discord page service.
- **The host service does not watch it.** Use **Restart host service** in the Host server tab. Running worlds keep
  running.
- The page's own log is `discord-app\service.log` in the main group's root.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
