# Radio music prototype

This draft adds music to the powered 1903 radio program desk and broadcast
receiver. With a host catalogue installed, the presenter's desk gains **Play
approved music** and **Stop music**. A listener at a powered receiver chooses
**Listen to music**, then enables playback in the radio window. The window has
its own volume control. Zero volume unloads the media. Stop Listening or
closing the window ends the listening session.

The station still needs its presenter, power and adjacent antenna. A listener
needs a working, tuned receiver on the station's level within 60 tiles and
needs to be in its three-tile hearing view. The receiver follows a retune; if
multiple desks transmit music on the same frequency, it takes the first
available desk in the active list. Music stays local to the region. Desk stop,
power and frequency controls retire the broadcast or reception immediately.
The existing one-second telecom process handles changes in physical
eligibility, cable power and presenter disconnects. Music sessions are
transient. The MIDI instrument, live speech and radio lesson paths retain
their existing delivery.

## Host catalogue and media

Without `config/radio-music.json`, the new choices are disabled. Use
`config/radio-music.example.json` as the format. The server loads the catalogue
once per process. Keep the operator-owned file outside public source control.
Only one HTTPS DNS origin and up to 16 IDs are supported. Host each immutable
file at `/civ13-radio/<id>.mp3` on that origin. Use `Content-Type: audio/mpeg`,
byte ranges, a content length and cacheable immutable files. Assign a new ID
when replacing a file. Keep duration metadata accurate. The prototype bounds
each track to 3-900 seconds, four simultaneous desks and 32 open receiver
panels per world. The game log records the presenter, ID, frequency and
broadcast sequence for each start.

The operator chooses and verifies the HTTPS media origin, including public
DNS, certificates and the absence of redirects to other destinations. Players
choose approved IDs, and media is hosted outside the game. BYOND sends the
track ID, start time and clock snapshots, and the browser plays or seeks
directly over HTTP. A stable session sends one small clock snapshot every
15 seconds while on air. The browser uses at most two corrective seeks in a
continuous reception, spaced by at least 30 seconds, for drift over one
second. It aborts a stalled lease after at most 45 seconds. MP3 support and
autoplay behavior depend on the embedded browser. The player can press Play
again after a browser blocks playback.

The isolated fixture generates CC0 synthetic tones. Before real use, choose
an operator-managed origin and authorize each recording and composition for
this distribution and in-game playback, including territory or attribution
requirements where applicable. Record that approval in the host catalogue.
Consider HTTPS egress, log retention and range performance for the chosen
host. Ordinary licensed files and YouTube have separate playback and rights
requirements.

A possible YouTube follow-up would need a visible, user-initiated official
video embed and its standard playback experience. The YouTube API Developer
Policies prohibit isolating audio and using a background YouTube player.
See the [official policy](https://developers.google.com/youtube/terms/developer-policies).
