# Rave venue

`build_map.py` generates a concert hall for filming: `maps/WIP/rave_venue_levels.dmm`
(street, two galleries and roof as z-levels) and `maps/WIP/rave_venue.dmm` (the same
folded onto storeys by byond-devtools). Each gallery stands three tiles further back than
the one below, so every storey's front row shows at once, from above and in a tilted view.
It is a candidate: no vote list or round mode uses it.

```text
python3 tests/rave_venue/build_map.py --fold ../byond-devtools --byond <BYOND bin>
python3 -I -B tests/rave_venue/test_rave_venue.py
python3 tests/sprites/create_concert.py --check
python3 tests/sprites/create_concert_solids.py --check
python3 tests/sprites/create_glowsticks_held.py --check
```

- The back rig and the two sides hang at the height of the second gallery, the front rig one
  storey lower, over the dance floor: a tilted view draws high things further up the picture,
  and a higher front rig would hide the singer. Every truss has a catwalk or a gallery beside it.
- The band has a drum kit, stage keyboard, guitars, violin, cornet, microphone and DJ decks.
  Its players' hands follow `limb_music.dm`.
- The lighting desk has eight looks, from "Hold still" to "Strobe". No light flashes more
  than three times a second at the beat it is set to. When a scene is filmed in slow motion,
  set each light's `beat` to the slow beat, or it flashes too fast once the film is sped up.
- Two confetti cannons stand at the stage front. They fire by hand or from the lighting desk, and
  take a blank sheet of paper for each shot. The client alone moves the paper (`concert_paper.dm`), so a shot costs the
  server nothing while it falls.
- `create_concert_solids.py` draws the gear from sixteen sides for the 2.5D view. New gear needs
  a picture there, or a `tilt_shape`, or it lies flat; the suite says which.
- Cases and racks stand only where their job shows: cases unloaded in the yard and the dock, waiting beside the stage and put
  away in the gear store, with one open in every group; racks behind the speakers and in the dimmer room. No light hangs on
  the wall behind something two tiles high, which would cover it.
- Floors are plain and trusses dark, because checks and bold stripes can bring on migraines.

The suite checks the floors, the flash rate, the walkways and that the band can play. It
does not check movement, storeys or how the lights look in play.
