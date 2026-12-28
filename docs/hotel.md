# Hotel Delphine (prototype)

A separate social server on Civ13's code, played in the page inside Discord or, after signing in with Discord, in a browser. This is the look and crowd prototype: a
lobby and one furnished room. It is off until a host sets it up.

## Open it on a host

Hotel Delphine runs as its own standalone server (`hotel.json`, kind `HOTEL`, like Deep Crew or Outbreak), leaving the
tutorial region for practice rooms. It stays off the BYOND hub and saves nothing.

Switch it on from the launcher's Games tab or run:

```
python scripts/shard-group/shard_group.py --config earth.json game-on --game hotel --apply
```

That sets up `hotel.json` (on port 2021 unless taken), gives the page's token only the `hotel` scope in that world,
adds it to `also_serve` and starts it. Once the host service is running with it, it starts the Discord page again with
`--hotel hotel --hotel-root <hotel root>`, adding the hotel at `/hotel/` and a link to it. The world opens the hotel at
the first request. To close it, run `game-off --game hotel --apply`.

- A legacy `"hotel"` key under `discord_activity` is ignored so existing group files still load; it never grants the
  `hotel` scope to a tutorial or Persistence region.
- A page stopped by hand stays stopped: `discord-app-status` tells, `discord-app-start` starts it.
- By hand against a standalone folder, start the page service with `--hotel <region id> --hotel-root <group root>`.

Access follows the page's private config (`servers`, `players`, and `everyone`) for the game and the hotel alike. The
hotel's chat does not have moderation wired yet. After a change there run `discord-app-stop` and `discord-app-start`.

## How it works

```
page (tools/discord_activity/hotel/) -> hotel.mjs in the page's service -> the world (code/modules/hotel/)
```

- **A guest is a datum**, not a mob (`/datum/hotel_guest`): where they are, what they do and what they wear. Someone
  who leaves is gone from the world's memory. Rooms are lists in `hotel_plans()`; there is no map.
- **Clothes, dances and gestures are the game's own.** One body nobody sees (`hotel.model`) wears each outfit once,
  the moving limbs cut it into pieces ([limbs](../core/docs/limbs.md)), and `hotel.move()` lists the poses of a movement.
  A new dance only has to be added to `hotel_dances()`.
- **A room's changes are numbered events.** The service reads each room ten times a second, however many pages are in
  it, and gives every waiting page what is new. A walk is one event with its whole path.
- **The page moves everybody itself** at the device's own frame rate: `limbs.js` works out poses as
  `work_out_pose()` does, `room.js` knows who is where and in what order things are drawn, `paint.js` draws it all with
  WebGL 2 in one go, `app.js` is the interface.
- **People face the way the room goes.** Somebody who faces along a wall is seen from halfway between two of the
  game's four views. `quarter.js` makes that view from those two, as the game does at such an angle: a limb gets the
  outline of something round and the colours of the front or back alone, and the joints go where both views together
  place them. So every outfit and movement has it without a sprite of its own.
- **Answers to the page should not sleep**, as each holds one of the service's connections until it is there. So outfits
  are cut in the background and asked for again until they are ready.
- **Furniture** is drawn for its four directions by `tests/sprites/create_hotel_models.py`. `hotel_kinds()` says how
  each is used, with the movements of [the game's furniture](../code/game/objects/furniture_use.dm): its own from the
  front, a plain reach from elsewhere. A seat must face into the room, both in a plan and when a guest arranges theirs.

## Keys

Enter chat, WASD or arrows walk, G dances, H chat, R rooms, E arrange, T turn, 1 to 0 the first ten dances or
gestures, Escape closes. They follow the picture: up is away from the viewer.

## Try it

```
python3 tests/hotel/world.py --byond-bin <BYOND bin> --stage <folder>
```

compiles and runs a small world that is only the hotel. Point the page's service at that folder as its `group_root`
and start it with `--hotel gaia`; the hotel is then at `/hotel/`.

`python3 tests/hotel/test_hotel.py` checks the rooms and the page's code. After a change to the moving limbs run
`world.py` with `--poses`, which writes afresh what the page's limbs are held against.

## Not in the prototype

- **Chat has no moderation**, only a length and a rate limit. Moderation is not wired yet (switching the hotel on warns
  about this rather than refusing an open Discord page).
- Nothing is saved: a new visit gets new clothes, and rooms go back to their plan with the world.
- No friends, catalogue, own rooms, sound or games.
