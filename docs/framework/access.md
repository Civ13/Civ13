# ID badges and door access

`code/modules/access/access.dm`, game-neutral; the game declares the words.

- `/datum/department` gains `access` (every member) and `head_access` (its
  head). `crew_access_for(member)` adds `personnel` for the personnel head and
  every department's words for the top department's head.
- `/obj/item/weapon/id_badge` holds `registered_name`, `assignment`, a stripe
  in the department colour and `access`. `access_badge_of(mob)` looks in both
  hands, then the ID slot.
- Doors: `req_access` on `/obj/structure/simple_door`; `canOpen` calls
  `access_refuses(user)`, which needs any one of the words. A reader overlay is
  drawn on doors with `req_access`.
- The roster (`crew_round/crew_roster.dm`) calls `crew_issue_badge` on joining
  and `crew_access_refresh` after joining, assigning, taking away and moving a
  post, so heads change access by assigning people.
- `/obj/structure/id_console`: insert a badge and register it to a crew member.
  The personnel and top heads may write anyone's; other heads their own
  department's (`may_register`, `register_inserted`).
- Sprites: `icons/obj/structures/station_access.dmi` from
  `tests/sprites/create_station_access.py`.
