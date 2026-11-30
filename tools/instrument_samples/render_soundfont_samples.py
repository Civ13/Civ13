"""Render per-note Ogg Vorbis samples for the era instruments from a SoundFont.

The lyre, lute, harp, guitar, banjo and cornet play through the shared song
player (code/game/objects/items/devices/instrument_song.dm), which retunes the
nearest sample for a note that has none of its own. Each instrument here gets
one sample every three semitones (C, Eb, Gb, A in each octave), so no note is
retuned by more than one semitone inside its range.

The notes are rendered once with FluidSynth from the FluidR3 General MIDI
SoundFont (MIT licence, see sound/instruments-credits.txt) and committed.

Usage: python3 render_soundfont_samples.py <sound dir> [instrument ...]
Needs fluidsynth, ffmpeg (with libvorbis) and FluidR3_GM.sf2.
"""
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

SOUNDFONT = '/usr/share/sounds/sf2/FluidR3_GM.sf2'
STEPS = (('Cn', 0), ('Eb', 3), ('Gb', 6), ('An', 9))

# folder: (bank, program, velocity, lowest octave, highest note, held seconds, kept seconds,
#          extra ffmpeg filter)
INSTRUMENTS = {
    'harp': (0, 46, 96, 1, 'Cn7', 2.0, 2.2, ''),      # Harp: the harp and the lyre
    'lute': (16, 25, 96, 2, 'An6', 1.4, 1.6, ''),     # Mandolin: bright double courses
    'guitar': (0, 24, 96, 2, 'An6', 1.6, 1.8, ''),    # Nylon String Guitar: gut strings
    'banjo': (0, 105, 100, 3, 'Cn7', 1.2, 1.4, ''),   # Banjo
    # Trumpet, played softly and darkened: the cornet's conical bore is mellower.
    'cornet': (0, 56, 72, 3, 'An6', 0.9, 1.1, 'lowpass=f=2200,'),
}


def notes(lowest_octave, highest):
    for octave in range(lowest_octave, 10):
        for name, offset in STEPS:
            note = f'{name}{octave}'
            yield note, (octave + 1) * 12 + offset
            if note == highest:
                return


def varlen(value):
    out = [value & 0x7F]
    value >>= 7
    while value:
        out.insert(0, (value & 0x7F) | 0x80)
        value >>= 7
    return bytes(out)


def midi_note(bank, program, key, velocity, held):
    ticks = 480  # per beat, at the default 120 bpm: 960 ticks a second
    events = bytes([0x00, 0xB0, 0x00, bank, 0x00, 0xB0, 0x20, 0x00, 0x00, 0xC0, program,
                    0x00, 0x90, key, velocity])
    events += varlen(int(held * 960)) + bytes([0x80, key, 0x00])
    events += varlen(960 * 3) + bytes([0xFF, 0x2F, 0x00])
    return (b'MThd' + struct.pack('>IHHH', 6, 0, 1, ticks)
            + b'MTrk' + struct.pack('>I', len(events)) + events)


def render(bank, program, key, velocity, held, kept, extra, ogg):
    with tempfile.TemporaryDirectory() as tmp:
        midi = Path(tmp) / 'note.mid'
        midi.write_bytes(midi_note(bank, program, key, velocity, held))
        wav = Path(tmp) / 'note.wav'
        subprocess.run(['fluidsynth', '-ni', '-g', '1.0', '-r', '44100', '-R', '0', '-C', '0',
                        '-F', str(wav), SOUNDFONT, str(midi)], check=True, capture_output=True)
        fade = kept - 0.3
        subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(wav), '-af',
                        'silenceremove=start_periods=1:start_threshold=-60dB,' + extra
                        + f'atrim=0:{kept},afade=t=out:st={fade:.2f}:d=0.3,'
                        'loudnorm=I=-20:TP=-6:LRA=7', '-ac', '1', '-ar', '44100',
                        '-c:a', 'libvorbis', '-q:a', '2', str(ogg)], check=True)


def main(sound_dir, *only):
    for folder, (bank, program, velocity, low, high, held, kept, extra) in INSTRUMENTS.items():
        if only and folder not in only:
            continue
        target = Path(sound_dir) / folder
        target.mkdir(parents=True, exist_ok=True)
        for note, key in notes(low, high):
            render(bank, program, key, velocity, held, kept, extra, target / f'{note}.ogg')


if __name__ == '__main__':
    main(*sys.argv[1:])
