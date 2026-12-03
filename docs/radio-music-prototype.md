# Radio music prototype

With a host catalogue installed, the presenter at the powered radio program
desk uses **Play approved music** and **Stop music**. Other players can listen
from their own receivers.

1. Click the radio box with an empty hand. Use **Frequency → Change** and enter
   the presenter's frequency (150–300 kHz). Turn the **Receiver** on.
2. Choose **Listen to music** in the same box panel, then click **Enable
   playback** in the music window. The browser makes its first media request
   only after this click.
3. Use the music window's volume slider or **Stop listening**. Zero volume
   unloads the track. Closing the window ends the session.

This works on stationary **radio receivers**, **two-way radios**, **tank radios**
and **loudspeakers**, including their numeric-frequency faction variants.
Boxes must be on the ground and need cable power when their type requires it.
The powered **broadcast receiver** from the original draft also supports
listening through its own menu.

The presenter needs an operational desk and adjacent antenna. Each receiver
must be within 60 tiles of the desk on the same level. You can leave the box's
tuning panel after opting in. Stay within the box's normal seven-tile hearing
view, or within three tiles of the dedicated broadcast receiver. Radio jamming
blocks box reception. If multiple desks broadcast music on one frequency,
the receiver uses the first eligible desk.

Retuning a box or switching its receiver off ends the session immediately.
Use **Listen to music** and **Enable playback** again after retuning. The
one-second telecom check retires the session if you leave reception range,
lose hearing or set IC mute, or the box loses power. Ending the presentation
clears its audio from tuned receivers. The dedicated broadcast receiver
continues to follow its own retune control.

## Play your own approved track on a jukebox

1. Give the playtest host your MP3 privately, along with your BYOND account
   name, a title and permission details for both the recording and the song.
   The host checks those rights and stages the file with your account as its
   owner. Ask the host for your approved track ID once it is enabled.
2. Connect an in-game **jukebox** to a live cable or outlet. Click it with an
   empty hand and choose **Play my approved MP3**. If you have more than one
   approved track, pick your ID. The approved submitter starts and stops
   playback at the jukebox.
3. Nearby players click the jukebox and choose **Listen to jukebox** and
   **Enable playback**. They join the current position in the track. Audio
   falls by 12 percentage points per tile relative to their selected volume,
   then stops outside the normal vinyl hearing area (up to seven tiles on
   the same level). Walking back requires opening the window and opting in
   again. The owner can select **Stop approved MP3** at the machine.

The jukebox's **Vinyl records** option uses its built-in records. An approved
MP3 occupies that jukebox until it ends or stops. The local track ends if the
jukebox loses power, is moved or is destroyed.

### Stage a player submission

An operator with FFprobe can stage one privately received local MP3 at a time.
Use a private staging directory that already exists and an ID unused on the
media origin and in the catalogue.

```sh
python3 tools/radio_music/stage_track.py /path/to/submission.mp3 \
  --staging-dir /path/to/private/staging \
  --id alice-study-01 --owner alice12 --title "Study No. 1" \
  --rights "Written and recorded by Alice, approved for in-game streaming" \
  --approval "playtest-review-42"
```

The helper accepts a single MP3 audio stream without cover art, 3–900
seconds long and up to 16 MiB. It creates a local folder containing
`<id>.mp3` and `catalogue-entry.json`. After review, an authorized operator
publishes the MP3 to the approved origin and merges the entry into `tracks`
in the private configuration. Set `jukebox_owner` to the submitter's
canonical BYOND ckey and keep the approval reference with that entry.
The next server start loads the new catalogue. Remove an entry from the
catalogue and remove its file at the approved origin to withdraw it.
Jukebox entries are available for programming only to the named account.

## Host catalogue and media

Without `config/radio-music.json`, the new choices are disabled. Use
`config/radio-music.example.json` as the format. The server loads the catalogue
once per process. Keep the operator-owned file outside public source control.
Only one HTTPS DNS origin and up to 16 IDs are supported. Host each immutable
file at `/civ13-radio/<id>.mp3` on that origin. Use `Content-Type: audio/mpeg`,
byte ranges, a content length and cacheable immutable files. Assign a new ID
when replacing a file. Keep duration metadata accurate. The prototype bounds
each track to 3–900 seconds, four simultaneous desks or jukeboxes in total
and 32 open receiver panels per world. The game log records the account,
ID and sequence for each start, with the frequency for a radio broadcast.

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
