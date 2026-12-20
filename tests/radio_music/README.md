# Radio music prototype verification

`python3 -B -m unittest discover -s tests/radio_music`
checks the in-game entry points, cleanup hooks and stage-package validation
without network, media tools or BYOND.

`python3 -B tests/radio_music/native_probe.py --byond-bin "$BYOND_BIN"`
compiles the full sources without production startup, the skin or maps. The CGI fixture
uses `strace` to deny socket creation. It starts at the real two-way radio
and loudspeaker attack-hand procs, captures the generated panels and calls
their typed actions for two player mobs. The fixture substitutes connected
client and window transport. It covers authorization, the ordinary tuning
prompt and receiver switch, power, hearing range and station shutdown.
It also drives the existing jukebox's attack-hand menu for the submitter
and a second listener, checks local distance gain and verifies that the
regional radios cannot receive the local track.
The runner requires the pinned Linux DreamMaker/DreamDaemon and `strace`.

`python3 -B tests/radio_music/browser_probe.py` uses Playwright, Chromium
at `/usr/bin/chromium`, OpenSSL and FFmpeg. It renders the production HTML
and JS in two Chromium contexts with simulated BYOND callbacks. Synthetic CC0
MP3s are served only through a loopback HTTPS range server. It checks
explicit opt-in, start and late join, retuning into a new window, distance
gain, mute and stop. It reports measured browser playback positions and media response
bytes. Dream Seeker and its embedded browser are outside this fixture.

`python3 -B tests/radio_music/listen_world.py --byond-bin "$BYOND_BIN" --open-seeker`
is a manual Dream Seeker check, not a CI suite. It builds the same isolated
sources with `tests/radio_music/listen_world.dm`, runs DreamDaemon with
`-safe` on 127.0.0.1 only and opens Dream Seeker through
`tests/probe_support/client_desktop.py` (off-screen by default; add
`--client-desktop visible` to see the window and click **Enable playback**).
The world plays the
CC0 calibration tones from `https://civ13.github.io/civ13-radio/` through a
powered loudspeaker and jukebox. The **Music test** tab has **Listen to
radio**, **Use jukebox**, **Stand away from jukebox** and restart controls.
Ordinary login, preferences and the skin are left out, so the radio's panel is
replaced by a verb that calls the same `open_receiver()`. The world stops after
`--minutes` (default 30) and removes its temporary build.
