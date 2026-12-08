# Instrument player

The shared note player in `code/game/objects/items/devices/instrument_song.dm`:
one earshot scan per instrument per beat, at most 10 notes sounding together,
and `instrument_live_note`, the single rate-limited entry point (20 notes a
second per player) for notes played live, for example from a MIDI keyboard.

Offline checks (the `instrument_player` suite in `scripts/ci_baseline.py`):

    python3 -m pytest tests/instrument_player

On the pinned engine, without a client:

    python3 tests/ecology_spawning/run_linux.py . tests/instrument_player/probe.dm 300

The probe plays a written song and a real MIDI file (`ode_to_joy.mid`) on a
piano and records every note where it reaches each listener: pitch, time,
count, earshot, the 10-note chord cap and the 20 notes a second limit.
`midi_song.py --write` regenerates the MIDI file and `song_events.dm`, the
note-on events read back from it; the offline suite fails if either is stale.

## MIDI keyboards

BYOND 516's built-in browser refuses Web MIDI (`NotAllowedError`, no prompt;
checked 2026-11-30 on Windows with `midi_probe/`). The launcher reads the
keyboard instead (`tools/opendream-client/native/MidiKeyboard.cs`):

- When the computer has a MIDI input, each join gets a random key in the join
  link (`civ13_midi=`) and a helper copy of the launcher (`--midi`, key on
  stdin) that opens every MIDI input and closes with the game.
- Each note or chord is a world topic `civ13_midi=<sha1 of "civ13-midi:" +
  key>&n=60,64,67`, handled in `code/game/objects/items/devices/instrument_midi.dm`
  before the generic topic cooldown, at most 30 a second per key.
- Notes play on the instrument the player holds, or an anchored one within a
  tile, through `instrument_live_note`. A player with no instrument is
  reminded once a minute.
- VMPK works through a virtual cable such as loopMIDI.
- After travelling to another region the helper stops (the old world answers
  `-1`); joining again from the launcher reconnects the keyboard.

The probe's section 6 checks the join key, the hash, note parsing and the
topic route. The launcher tests check the join link, the helper's arguments,
the topic text and frame, and note-on decoding.

## Piano casters

`piano_casters_probe.dm` loosens and retightens a piano between two notes.
The old song must stay stopped; a new performance must still play.

```
python3 tests/ecology_spawning/run_linux.py . tests/instrument_player/piano_casters_probe.dm 240
```
