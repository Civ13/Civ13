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
- Names: `masked_names = TRUE` on a round map's metadata (Station Crew and
  Extended) turns on character recognition there, and
  `recognition/recognition_badges.dm` adds what a badge does to it. A badge in
  the ID slot names its wearer to everyone, face covered or not: `badge_name()`
  is read by `known_name_of`, `voice_name_of`, `recognition_speaker_name`, the
  shared `name` and `GetVoice()`; `known_title_of()` adds the job and is what
  hover text and examine show. Without a badge the usual rules hold: a face you
  know, else how they look. `read_badge()` puts the badge's name to a bare face
  the first time someone looks at or listens to its wearer, and never renames a
  face already known. Ghosts of players see the same names; admin ghosts see
  real ones.
- `badge_signature(user)` is the name to put on an order or record a person
  makes at a console. The roster, manifest, Messenger, security records and the
  end of shift report use the mind's name, which is the real one.
- `recognition_acquaint(people)` makes an outside crew with no badges (the
  raiders) know each other.
- All of it answers null or does nothing where `masked_names` is off, so
  persistent worlds never read a name off a badge.
- Sprites: `icons/obj/structures/station_access.dmi` from
  `tests/sprites/create_station_access.py`.
- Probes: `tests/access/run.py` (doors, roster, console) and
  `tests/badge_names/run.py` (names).
