# Names on ID badges

`python3 tests/badge_names/run.py --byond-bin <BYOND bin>` compiles the
production game with normal startup disabled and runs `probe.dm` on a 12x6
world whose map hides names (`masked_names`). It checks
`code/modules/recognition/recognition_badges.dm` and its readers:

- a crew member reads as the name and post on their badge from the moment they
  join, in hover and examine names, speech and on the radio, masked or not;
- without the badge a stranger is only what can be seen, someone who has read
  the badge under a bare face still knows them, and the name others see changes
  as the badge goes on or off;
- somebody else's badge, or an agent badge, is believed by everyone, and does
  not rename a face already known; a blank badge or one in the hand names
  nobody;
- consoles note the name on the badge while minds and records keep the real one;
- players' ghosts read badges and nothing else;
- raiders without badges know each other and are strangers to the crew;
- a job on the station gives the roster, the badge and the body one name;
- on a persistent world a badge names nobody, and other round maps still show
  real names.

Negative controls: `badge-ignored`, `late-names`, `renamed-faces`, `everywhere`
(badges read on every map) and `two-names` (the roster keeps the lobby name)
must each fail their own check.
