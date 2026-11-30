# VMPK to BYOND 516 MIDI check (about 10 minutes)

Result (2026-11-30, BYOND 516.1689): FAIL B, the browser refuses MIDI with no prompt. The launcher reads the keyboard instead; see ../README.md.

This checks one thing: can a page in the BYOND 516 client's built-in browser hear a MIDI keyboard? If it can, VMPK (or a real keyboard) can play Civ13 instruments live later. The probe is a tiny standalone world with no game code and no saves.

## What you need

- **loopMIDI** (a free virtual MIDI cable for Windows): https://www.tobias-erichsen.de/software/loopmidi.html
- **VMPK** (Virtual MIDI Piano Keyboard): https://vmpk.sourceforge.io/ (Windows installer on the SourceForge download page)
- BYOND 516 (already installed), and these two files from this folder: `midi_probe.dme` and `midi_probe.html`. Put them together in a new empty folder, for example `D:\midi-probe`.

## Steps

1. Install and start **loopMIDI**. Click **+** to add a port. It will be called something like "loopMIDI Port". Leave loopMIDI running.
2. Install and start **VMPK**. Open **Edit > MIDI Connections**. Set **MIDI OUT Driver** to **Windows MM**, set **Output MIDI Connection** to **loopMIDI Port**, and click OK.
3. Open `midi_probe.dme` in **Dream Maker** and press **Ctrl+K** to compile. The result should say 0 errors, 0 warnings.
4. Press **Ctrl+R** (Build > Run). Dream Seeker opens the probe world, and a window called **MIDI probe** opens.
5. If Windows or the window asks whether to allow MIDI devices, click **Allow**.
6. Read the green or red line in the MIDI probe window. Then click VMPK and play a few keys (click them, or press keys on the computer keyboard while VMPK is focused).

## Reading the result

| What you see | Meaning |
| --- | --- |
| Green **STEP 1 PASS** naming loopMIDI Port, then **Last note** changes as you play, and the chat shows **Server received note 60 velocity 100** and so on | **Full pass.** Live play from VMPK can be built. |
| STEP 1 PASS and notes show in the window, but nothing appears in the chat | Partial pass: the browser hears MIDI, but sending notes back to the world needs another route. Still buildable. |
| **FAIL A**: no Web MIDI API | The 516 browser cannot do MIDI. We would need a small helper program instead. |
| **FAIL B**: access refused | The browser blocks MIDI. Copy the error text. |
| **FAIL C**: no inputs | MIDI works but cannot see the keyboard. Check that loopMIDI has a port and that VMPK's output is set to it, then use **Reopen MIDI Probe** in the probe's verbs. |

## What to send back

Copy two lines from the chat: the **Window reports: Page address...** line and the PASS or FAIL line. If notes arrived, also say whether the note numbers matched the keys you played (middle C is 60).

Close Dream Seeker when done. Nothing is saved, and the probe never connects to any Civ13 server.
