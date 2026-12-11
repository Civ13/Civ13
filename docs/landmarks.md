# Named landmarks

Code: `code/modules/1713/place_landmarks.dm` (data, rules, actions),
`code/__defines/place_landmarks.dm` (`PLACE_LANDMARK_NEARBY`), and the layout in
`code/modules/1713/room_descriptions_view.dm` (walk-past line, Look Around section) and
`code/game/objects/structures/notice_board_sections_view.dm` (Around town), by Fable 5.2.
Tests: `tests/room_descriptions/` (landmark checks in the same probe). Persistent worlds only.

## Naming a place

**Name This Place** (IC verb), or the button in Look Around, gives the spot on the floor where you are standing a
name (40) and one line (200). The landmark is a hidden marker object that saves with the
world. Standing on a named spot, the same verb renames or clears it.

Who may name: the room describer's rules. On a registered plot, whoever holds its valid deed
in hand, or the registering faction's leader or an office with the registry or works power.
Elsewhere, a character with a house; after that only that house may change it.

Limits: no two landmarks within 5 tiles of each other on the same floor; a house keeps at most 6 on
unregistered land (registered plots are limited only by the spacing).

## Reading

- Walking within 2 tiles on the landmark's floor shows the name and line once, in the Flavor chat tab. Reaches
  never overlap (spacing), so a step is one lookup in `place_landmark_reach`.
- Look Around lists the named places on your floor within 40 tiles, nearest first, with bearing in paces
  and compass words, and a Walk there button (click-to-move) for those within 32 tiles.
- A faction's notice board lists the places on the board's floor within 40 tiles under
  **Around town**, right after Start Here, so a note can say "bring planks to the Old
  Sawmill" and a newcomer can find it.
