# Room descriptions

Code: `code/modules/1713/room_descriptions.dm` (data, rules, actions) and
`code/modules/1713/room_descriptions_view.dm` (window and chat line layout, by Fable 5.2).
Region texts: `config/region_look_around.json`. Tests: `tests/room_descriptions/`.
Persistent worlds only.

## Rooms

A room is the walkable indoor (roofed) space around a player, bounded by walls,
windows and doors, at most 400 tiles. It is worked out from the tiles each time, so it
follows the building as it is. A roof with an open side is not a closed room.

## Describing

**Describe This Room** (IC verb) gives a room a name (40), a description (400) and up to three
details (name 24, text 200) visitors can look at. Detail names may appear in the description in
`[brackets]`. Builders can also rename the room's exits, never invent one.

Who may describe:

- On a registered plot (`docs/land-registry.md`): the holder of its valid deed (in hand), or the
  registering faction's leader or an office with the registry or works power.
- Elsewhere: anyone in a room nobody has described yet; after that, only the author's house.

The description is one hidden, unclickable `/obj/structure/room_description` standing in the
room. It is an ordinary structure, so it saves and loads with the world. Its cached tile list is
runtime only.

## Reading

**Look Around** (IC verb) opens the room's window: name, description, a button per detail, and
exit buttons. Outside a described room it shows the region's default text from
`config/region_look_around.json` (keyed by shard region id, `default` for the rest).

Walking into a described room prints it once in chat, typed `CHAT_FLAVOR`, which the browser chat
files under a new **Flavor** tab (hidden until the first flavor line; saved tab layouts gain it
once through `ADDED_TYPES`). Steps only look the tile up in `room_description_index`; a
description re-reads its room when edited, after load and when its tiles are over 5 minutes old.

## Exits

Exits are the doors in the room's walls and the ladders and stairs in it (at most six). The chat
line ends with `Exits: [front door] [cellar stairs]`; clicking one, or its window button, walks
there with click-to-move (`click_route.dm`), which still refuses locked doors, walls and danger.
