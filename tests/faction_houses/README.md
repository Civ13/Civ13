# Player houses in factions

`code/game/mob/groups/faction_houses.dm`: factions take houses, not single
characters. A house is the account behind a character (character slots taken
off the owner key), so every character an account plays in a land belongs to
it.

- Rosters are keyed by house; a house holds one place.
- Joining, leaving and the 24-hour rejoin cooldown move the whole house. A
  captive character of the house blocks joining, and a house with a character
  in another faction must leave it first unless the switch is a consenting
  invite.
- The leader seat is held by the house: any of its characters in the faction
  exercises it. Faction permissions are granted to the house. Titles and
  research roles stay per character.
- Older saves: roster rows under a character-slot key merge into the house's
  row, a house on several rosters keeps the one it played most recently, and a
  character whose house is pledged elsewhere follows it when next played. A
  lone character is a house of one, so existing members keep their places.

Offline: `python3 -m unittest discover -s tests/faction_houses -v`.

Native: `python3 tests/faction_houses/run.py --byond-bin <pinned bin>` (source
`byondsetup` first on Linux). It reuses the faction recruitment fixture
(production recruitment, membership, roster, owner-key and leaving code with
stubs), adds `faction_houses.dm` and runs this folder's scenarios with
DreamDaemon `-trusted` on port 0, printing `PASS`. Each
`--negative-control` (`kin`, `one-roster`, `slot-merge`, `shared-seat`,
`captive`, `house-cooldown`, `follow`) breaks one rule and must report its
failure. It does not run the full game or a save/load.
