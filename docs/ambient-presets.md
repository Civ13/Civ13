# Ambient presets

Small sounds made by real things in a building, so a place feels kept even when nobody is
at the counter. Lines go to the Flavor chat tab (CHAT_FLAVOR) with room descriptions; the
sounds themselves are ordinary sounds and carry through walls.

- **Door chime** (`code/game/objects/structures/door_features.dm`): a door feature
  (`/obj/item/door_feature/door_chime`, brass, bronze working) fitted with a screwdriver in
  the other hand like the peep-hole. Each time the door finishes opening
  (`door_opened()` -> `door_chime_ring()`) it jingles, at most once every 3 seconds, and
  everyone within 9 tiles who can hear gets "The chime over the door jingles." A screwdriver
  from the fitted side takes it off; taking the door down returns it.
- **Service bell** (`code/modules/1713/ambient_presets.dm`): `/obj/item/weapon/service_bell`
  (brass, bronze working). Set down, an empty hand on any intent but grab rings it; grab
  intent picks it up; in hand, use it to ring. At most once every 2 seconds. People who can
  see it read "X rings the service bell."; those within 12 tiles who only hear it get
  "A service bell rings in <room name>." (the described room it stands in) or "nearby".

Art by Fable 5.2: `icons/obj/service_bell.dmi`, `door_chime` and `item_door_chime` in
`icons/obj/doors/door_features.dmi` (generators in `tests/sprites/`).
Tests: `tests/door_features/` (native probe).
