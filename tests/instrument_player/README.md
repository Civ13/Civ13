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
