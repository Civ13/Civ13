# Radio music prototype verification

`python3 -B -m unittest discover -s tests/radio_music -p test_sources.py`
checks the live entry points and cleanup hooks without network or BYOND.

`python3 -B tests/radio_music/native_probe.py --byond-bin "$BYOND_BIN"`
compiles the full sources without production startup or maps. The CGI fixture
uses `strace` to deny socket creation and checks the normal station and
receiver procs, including authorization, retuning, range, and transmitter
shutdown. Human connection status is simulated. The runner requires the
pinned Linux DreamMaker/DreamDaemon and `strace`.

`python3 -B tests/radio_music/browser_probe.py` uses Playwright, Chromium
at `/usr/bin/chromium` and FFmpeg. It renders the production HTML and JS
in two Chromium contexts, with the BYOND callback transport simulated.
It generates two synthetic CC0 MP3s and serves them only via a local
loopback range server. It reports measured browser playback positions
and fixture media response bytes. It leaves no generated media in the
repository. This is not a Dream Seeker test.
