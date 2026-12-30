# Hotel Delphine

A standalone social server built on Civ13's code, played inside Discord or in a browser after signing in with Discord.
Guests check in, customize their look, visit six public rooms or create and furnish their own suites, chat and
whisper, listen to synthesized lounge audio or play the piano, and play room minigames. It is off until a host switches
it on.

## Open it on a host

Hotel Delphine runs as its own standalone server (`hotel.json`, kind `HOTEL`, like Deep Crew or Outbreak), leaving the
tutorial region for practice rooms. It stays off the BYOND hub and saves hotel profiles, personal rooms, and moderation
records under `data/hotel/`.

Switch it on from the launcher's Games tab or run:

```
python scripts/shard-group/shard_group.py --config earth.json game-on --game hotel --apply
```

That sets up `hotel.json` (on port 2021 unless taken), gives the page's token only the `hotel` scope in that world,
adds it to `also_serve` and starts it. Once the host service is running with it, it starts the Discord page again with
`--hotel hotel --hotel-root <hotel root>`, adding the hotel at `/hotel/` and a link to it. The world opens the hotel
while it starts and tries on every outfit once, so the first guest doesn't wait for a busy disk. To close it, run `game-off --game hotel --apply`.

- A legacy `"hotel"` key under `discord_activity` is ignored so existing group files still load; it never grants the
  `hotel` scope to a tutorial or Persistence region.
- A page stopped by hand stays stopped: `discord-app-status` tells, `discord-app-start` starts it.
- By hand against a standalone folder, start the page service with `--hotel <region id> --hotel-root <group root>`.

Access follows the page's private config (`servers`, `players`, and `everyone`) for the game and the hotel alike.
Moderators are configured via `hotel_moderators` (a list of Discord user IDs in the Discord Activity config) or the
`HOTEL_MODERATORS` environment variable. After a config change, run `discord-app-stop` and `discord-app-start`.

## Features

- **Public rooms**: Lobby, Room 204 (arrangeable demo suite), Rooftop Bar, Dance Hall, Delphine Cafe & Library,
  and the Rave Hall.
- **Rave Hall**: the concert hall of the rave film with its bars, back rooms, two galleries and roof terrace, as one room
  with stairs in it. Guests play the drums, the DJ decks and the keyboard, sing at the microphone, change the lights at the
  light desk and turn the music on and off at the sound desk. The dance floor takes part in the dance challenges.
- **Wardrobe & Character Studio (`L` and Check-In)**: Live WebGL character preview mirror (`preview.js`) right on the
  check-in card and inside the two-column studio, with 8-direction rotation, face close-up zoom, pose/walk/gesture/dance
  and held-drink testing, and three lighting backdrops (`Warm Lobby`, `Rooftop Night`, `Dance Hall`). Customize body
  frame, 12 skin tones, eye color, 88 hair styles (including 3-zone custom haircut mixing), 31 facial hair styles,
  custom hex colors, 28 preset outfits, modular outerwear/headwear/circlets/eyewear/neckwear/jewellery/gloves/footwear,
  multi-panel tailored garments with `C13CLOTH/` design code import/export, `C13LOOK/` share codes, and up to 8 saved
  wardrobe looks in `data/hotel/profiles.json`.
- **Moderation & safety**: Server-side word and link filtering, rate-limited guest reporting, and moderator controls
  (mute, unmute, kick, ban, unban, and `/api/hotel/modlog`) backed by `data/hotel/moderation.json`. Moderator status is
  always injected server-side by `hotel.mjs`.
- **Personal rooms & furniture catalogue**: Guests can create up to two personal suites (small, medium, or large) with
  custom wall colors, floor styles, rugs, capacity, and access modes (`open`, `doorbell`, `locked`). Owners can accept
  or decline doorbells, kick guests back to the lobby, and add, move, rotate, or remove furniture from the catalogue
  (up to 60 pieces per room). Personal rooms persist in `data/hotel/rooms.json`.
- **Web Audio soundscape**: Zero-dependency synthesizer (`audio.js`) with header mute/volume controls, brass reception
  bell, ambient radio stations (`Lounge Jazz`, `Coastal Ambient`, `Synthwave`, `Club House`), drink sip/footstep/chat foley, and
  a playable piano keyboard when sitting at a piano.
- **Social tools**: Private whispers via the guest card or `/w Name message` (delivered through a per-user inbox at
  `/api/hotel/whispers`, never broadcast to the room), live `...` typing indicators, and a Friends list (`F`) with online
  room status and one-click Join.
- **Minigames & Civ13 crossover**: Game tables support dice rolls (`d6`, `d20`) and live 2-player Tic-Tac-Toe; Art Deco
  jukeboxes support room track queues; the Dance Hall runs synchronized dance challenges with streaks; Civ13 accolades
  and hotel milestones unlock badges, outfits, and the trophy case.
- **Card game**: Card and game tables open MTGPocket Arena (`mtg.mjs`, where the host has it) in a window over the room. The
  card game's server holds the games; the hotel only keeps which one was begun at a table (`cards_sit`) and tells the room,
  so that others there can join or watch. The window tells the page which game is on by a message, and guests go by their
  hotel names in it (`guest_names.mjs`).

## How it works

```
page (tools/discord_activity/hotel/) -> hotel.mjs in the page's service -> the world (code/modules/hotel/)
```

- **A guest is a datum**, not a mob (`/datum/hotel_guest`): where they are, what they do and what they wear. Someone
  who leaves is removed from memory while their profile remains in `data/hotel/profiles.json`. Public rooms are plans
  in `hotel_plans()`; personal rooms are saved in `data/hotel/rooms.json`.
- **Clothes, dances and gestures are the game's own.** One body nobody sees (`hotel.model`) wears each outfit once,
  the moving limbs cut it into pieces ([limbs](../core/docs/limbs.md)), and `hotel.move()` lists the poses of a movement.
  A new dance only has to be added to `hotel_dances()`.
- **A room's changes are numbered events.** The service reads each room ten times a second, however many pages are in
  it, and gives every waiting page what is new. Private events (whispers and doorbell alerts) stay in a separate
  per-player inbox (`hotel_read` `whispers`) and are never placed in room events.
- **A room can have several storeys.** `hotel_hall.dm` keeps the Rave Hall as text, a character for a tile, the way
  [the film's map](../tests/rave_venue/build_map.py) does; `hotel_hall_plan()` makes the plan of it. Guests and things have
  a storey `z`, 0 on the ground, and somebody on a flight of stairs is half a storey up. The room's news brings the look
  of the building with it, so the page knows no hall by name. Nobody can move furniture in a room with storeys.
- **The page shows the storey the guest is on and those below it**, and of the ones above only the galleries across the
  hall that hide nobody (`hall.js`; `view.js` has the angle everything is seen from). Walls stand up behind the room the
  guest is in and are cut low in front of it.
- **The hall's lights stay calm.** No strobe, no flash, and no floor or screen with a hard pattern: some people get ill
  from those. Colours take seconds to change, and with the device's reduced motion setting they stand still.
  `tests/hotel/hall.test.mjs` fails when a light changes faster.
- **The page moves everybody itself** at the device's own frame rate: `limbs.js` works out poses as
  `work_out_pose()` does, `room.js` tracks guests, furniture, and draw order, `preview.js` drives the interactive
  check-in and studio character mirror via `/api/hotel/preview`, `paint.js` draws with WebGL 2 in one go, `audio.js`
  synthesizes room audio, and `app.js` runs the interface.
- **People face the way the room goes.** Somebody who faces along a wall is seen from halfway between two of the
  game's four views. `quarter.js` makes that view from those two, as the game does at such an angle: a limb gets the
  outline of something round and the colours of the front or back alone, and the joints go where both views together
  place them. So every outfit and movement has it without a sprite of its own.
- **Answers to the page should not sleep**, as each holds one of the service's connections until it is there. So outfits
  are cut in the background and asked for again until they are ready.
- **Furniture** is drawn for its four directions by `tests/sprites/create_hotel_models.py` into
  `icons/effects/hotel_models.dmi` and `icons/effects/hotel_walls.dmi`. `hotel_kinds()` says how each is used, with the
  movements of [the game's furniture](../code/game/objects/furniture_use.dm): its own from the front, a plain reach
  from elsewhere. What only the Rave Hall has is in `hotel_hall_kinds()` and is drawn by
  `tests/sprites/create_hotel_hall_models.py` into `icons/effects/hotel_hall.dmi`; the page gets that file as one picture
  from `/api/hotel/hall` when somebody first enters a hall. A seat must face into the room, both in a plan and when a
  guest arranges theirs.

## Keys

- `Enter`: focus chat (use `/w Name message` to whisper)
- `WASD` or arrow keys: walk (directions follow the view: up is away from the viewer)
- `H`: Chat history
- `G`: Dances and gestures (`1` to `0` trigger the first ten in the active tab)
- `F`: Friends list
- `R`: Rooms list and personal room creation
- `L`: Look Editor
- `E`: Arrange mode and Furniture Catalogue (in Room 204 or your own room)
- `T`: Turn selected or placing furniture
- `Z` to `M` and `,` (plus `S`, `D`, `G`, `H`, `J` sharps): Play piano keys while sitting at a piano
- `Esc`: Close panels, overlays, or cancel furniture placement

## Try it

```
python3 tests/hotel/world.py --byond-bin <BYOND bin> --stage <folder>
```

compiles and runs a small world that is only the hotel. Point the page's service at that folder as its `group_root`
and start it with `--hotel gaia`; the hotel is then at `/hotel/`.

After a change to a room's plan, run it with `--rooms`: it walks from the door to every tile and everything of use in every
room and tells what is out of reach.

`python3 tests/hotel/test_hotel.py` checks the rooms, DMI sprites, DM conventions, bridge security, and the page's
code. After a change to the moving limbs run `world.py` with `--poses`, which writes afresh what the page's limbs are
held against.
