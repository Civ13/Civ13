# Civ13 inside Discord

A [Discord Activity](https://docs.discord.com/developers/activities/overview): a
page that opens inside Discord. **My character** shows a player the 15x15 tiles
around their own character, live, and **Play** lets them play it from there. Beside the chat line they pick Say, Emote or Command; Command runs one of the
character's own commands by its name (`commands.js`). **Planners** opens every vehicle
and building planner of the game, with or without a character.

```
Discord client -> Discord's proxy -> HTTPS tunnel -> server.mjs (127.0.0.1) -> each land's world/Topic
```

- **Who is asking** comes from Discord. Inside Discord, with proxy
  authentication on, its proxy signs every request with the application's key.
  Opened in a browser, the page asks the visitor to sign in with Discord using
  OAuth2 with PKCE (no client secret) and keeps a signed session cookie; the
  Discord access token is used once to identify them and is not stored. A
  request with neither gets only the page, or a JSON `signed_out` refusal.
- **Who may see what** is decided by the game on every frame: a player sees the
  characters of the BYOND keys verified to their Discord account, nobody else's
  ([docs/agent-control.md](../../docs/agent-control.md), "Discord Activity").
- **Someone without a BYOND key** can make one character here, once the bot vouches for their Discord
  account ([docs/accounts/discord-play.md](../../docs/accounts/discord-play.md)). The page keeps a random device ID in
  a cookie, which bans follow.
- **Its token** (`<group root>/discordplay-token.txt`) can only watch, plan and play for the player who asks. It stays
  on the host and is never sent to the page or logged. A world that refuses it is left
  alone for ten minutes, because five refusals lock the host's other tools out too.
- **Discord's page rules** (the Content-Security-Policy its proxy adds, readable with
  `curl -D - https://<application ID>.discordsays.com/`) run script files and code made
  while running, but no script written inside a page. The game's planner pages are full of
  those, so `page-shim.js` runs their scripts as files and wires up their `onclick`s.
- **The view** is drawn with WebGL 2 (`scene.js` works out what lies where, `paint.js`
  draws it), as smoothly as the device can: walks slide between the game's updates. A
  device without it uses byond-devtools' renderer in a worker (`draw.js`). Each picture is
  sent once, and whole icon files are never sent.
- **Frames**: the page keeps four requests open, each answered with one frame, so frames keep
  coming however long an answer travels. The service asks a land 20 times a second for each
  viewer, so 12 people in one land get the full rate; more share what the land says it can take (`rate`),
  which is half as much while the land is busy.
- **Playing** ([docs/agent-control.md](../../docs/agent-control.md), `discord_play`) works for a
  player's own saved characters while nobody plays them in the game. `play.js` sends clicks,
  steps, the game's own keys, the right-click menu (press and hold on a phone), chat and
  answers, and shows the chat, questions and windows. `keys.js` lists the keys and buttons and
  what each does, and which parts of the game's overlay a phone leaves out because the page has a
  button for them. `choices.js` lays every menu out in columns with number keys, so that few
  need scrolling. `commands.js` sorts the character's commands by topic: add a new command's
  id there, or it shows under "Other". Windows are the game's own pages in a
  sandboxed frame (`game-page.js`), because players can write what stands in them.
- **Moving limbs**: walking, dancing, waving and work move arms and legs as in the game. The land names what somebody
  wears and each movement of a piece ([agent_discord_limbs.dm](../../code/modules/agent_control/agent_discord_limbs.dm));
  `limbs.js` cuts the clothes along the game's masks and moves the pieces. A device without WebGL 2 shows people standing.
- **Tilted view** (a button in the menu, kept by the device; until it is pressed, on where the map has `tilted_view` and off elsewhere): the ground at an angle, walls raised,
  people and things standing up. The land says what stands and what walls are built of
  ([agent_discord_tilt.dm](../../code/modules/agent_control/agent_discord_tilt.dm)); `tilt.js` and `scene.js` lay it on the
  screen. It always looks north. Upper storeys, roofs, hills, car bodies and turning are left out, and railings, stairs and
  vehicles lie flat. It needs WebGL 2.
- **Sound**: frames name the sounds the character hears and what goes on and on (rain, a place's
  ambience); `sound.js` fetches the files from `/sound/` and plays them by distance and side. The
  menu has the volume. Thunder, music and the lobby's tunes are not played yet.
- **Not possible from here**: walking over the edge of a land into the next one, what needs two
  game clients (handing a thing over with Give), the vision cone and the aiming cross.
- **The planners** are the game's own designer pages, and the game checks each
  design (`agent_discord_plan.dm`). `planners.mjs` leads their links to the app
  and says "app" where they say "sheet". A design is kept in the visitor's
  browser and leaves as its design code, which any design sheet in the game can
  import. Nothing is built or pegged from here, the ground is not surveyed, and
  the land's age only applies once the code is imported.

## Run it

Needs Node 22 or newer and a checkout of
[byond-devtools](https://github.com/Civ13/byond-devtools), on the machine that
hosts the group.

```
node tools/discord_activity/server.mjs --config D:/private/discord-activity.json
```

```json
{
  "port": 47302,
  "application_id": "<Discord application ID>",
  "public_key": "<its public key, from General Information>",
  "public_url": "https://discord-app.valzargaming.com",
  "group_root": "D:/Civ13Regions/earth",
  "devtools": "D:/GitHub/byond-devtools",
  "servers": ["<Discord server ID>"]
}
```

- `servers` lists the Discord servers whose members may use it. `players` (user
  IDs) lets single people in anywhere, and `"everyone": true` lets in anyone who
  can open it. With none of them it answers nobody. Browser sign-in asks for the
  `guilds` scope when `servers` is used, so server membership is checked the
  same way as inside Discord.
- `public_url` is the address browsers use to reach it, such as
  `https://discord-app.valzargaming.com`. Discord sign-in returns to
  `<public_url>/auth/callback`. If it is left out, the service derives the
  address from the request's forwarded host and protocol; set it on a host so
  sign-in does not depend on the `Host` header.
- When `games` is omitted, `group_root` is served as the single default game
  `civ13` with slots `[1, 2, 3, 4]` and planners enabled. To host more than one
  game in the same Activity (for example Civ13 and Kepler Station), pass a
  `games` map instead:

```json
{
  "port": 47302,
  "application_id": "<Discord application ID>",
  "public_key": "<its public key, from General Information>",
  "devtools": "D:/GitHub/byond-devtools",
  "servers": ["<Discord server ID>"],
  "games": {
    "civ13": {
      "name": "Civ13",
      "group_root": "D:/Civ13Regions/earth",
      "tgui_dir": "UI/tgui",
      "tgui_regex": "^(civ13-tgui(?:-bootstrap)?)(?:\\.[0-9a-f]{1,32})?\\.(js|css)$",
      "slots": [1, 2, 3, 4],
      "planners": true
    },
    "kepler-station": {
      "name": "Kepler Station",
      "group_root": "D:/KeplerStation",
      "token_file": "D:/KeplerStation/discordplay-token.txt",
      "tgui_dir": "tgui/public",
      "tgui_regex": "^(tgui(?:-common|-panel)?\\.bundle)\\.(js|css)$",
      "slots": [],
      "planners": false,
      "single_world": { "id": "station", "port": 2506 }
    }
  }
}
```

  `single_world` is used only when `launcher-host-status.json` is absent. Window
  assets are served from `/window/<game>/<land>/<name>` (and
  `/window/<land>/<name>` for the first configured game) and restricted to
  `tgui_dir` and `tgui_regex` with symlink-escape checks.
- On a host, the host service keeps it running: put
  `"discord_activity": {"config": "D:/private/discord-activity.json"}` (optional
  `"node"`) in the group file and run `config-apply`, so the worlds accept its
  token. No world restart is needed. `shard_group.py discord-app-status`,
  `discord-app-start` and `discord-app-stop` check, start and stop it, and it
  starts again by itself when an update changes its files. Its log is
  `<group root>/discord-app/service.log`.
- To run it by hand instead, set `"discord_play_agent": true` in the group file.

- **Player records**: `/profile`, `/profile/<name>` and their `/profile/assets/...` and `/profile/images/...`
  files, plus the `/card/<id>` pages they link to, are fetched from `https://civ13.com` and passed through
  unchanged. The same HTTPS tunnel can therefore serve Civ13's player records at
  `https://discord-app.valzargaming.com/profile/valzargaming` without opening ports 80 or 443 on the host.
  They are public GET/HEAD pages and do not use Discord's signature; the Activity's cookies are not sent upstream.

- **All modes**: the page opens on the **All modes** hub when your character is not
  already awake in a world, or when `?view=hub` is in the address. `GET /api/modes`
  lists every live browser mode, page mode (such as Hotel Delphine at `/hotel/`), and
  external BYOND mode with its live status and player count. Pass `--modes-file <file>`
  (or `modes` in the config) to add companion servers; `shard_group.py` writes
  `<group root>/discord-app/modes.json` automatically for active companion games.
- **Hotel Delphine** ([docs/hotel.md](../../docs/hotel.md)) is a page of its own at
  `/hotel/`, linked from the **All modes** hub rather than pinned at the top of the
  Persistence view. It is a prototype and off by default. On a host,
  `game-on --game hotel --apply` runs it as its own standalone `HOTEL` server
  (`hotel.json`) and starts the page service with
  `--hotel <region id> --hotel-root <group root>`; by hand, pass `--hotel <land id>`
  (and `--hotel-root <folder>` if it lives in another group root).

## Browser sign-in

Outside Discord the page shows a **Sign in with Discord** prompt linking to
`/auth/login`. That sends the browser to Discord's OAuth2 authorization page and
returns to `/auth/callback`, where the one-time code is exchanged with S256 PKCE
and no client secret. The service then asks Discord who signed in, checks the
same `everyone`, `servers` and `players` rules, and sets an `HttpOnly` session
cookie for seven days. The Discord token is forgotten after that check. A
service restart signs everyone out.

`GET /api/auth/me` reports whether the visitor is signed in. `POST /api/auth/logout`
and `GET /auth/logout` clear the browser session. The page also handles an
expired session by showing the sign-in prompt again.

On a host, add `https://<public host>/auth/callback` to the application's
**OAuth2 -> Redirects** in the Developer Portal, for example
`https://discord-app.valzargaming.com/auth/callback`. The application ID is the
OAuth2 client ID; no client secret is needed for this code exchange.

## Set up the Discord application

1. In the [Developer Portal](https://discord.com/developers/applications), open
   the application and turn on **Activities**.
2. In the Activities settings, turn on **proxy authentication** and tick the
   platforms it should open on.
3. Under **URL Mappings**, point `/` at the tunnel's host name.
4. Under **OAuth2 -> Redirects**, add `https://<that host>/auth/callback`.
5. Add that host name to the tunnel, pointing at `http://127.0.0.1:47302`.

## Tests

`python3 tests/agent_control/test_discord_watch.py` runs the source contracts
and, where Node is installed,
`tests/discord_activity/activity.test.mjs`.
`tests/discord_activity/browser_login.test.mjs` checks browser sign-in.
`python3 tests/hotel/test_hotel.py` does the same for the hotel. The
native checks are in `tests/faction_work_orders/probe.dm`.
