# Hosting Kepler Station

Kepler Station Close Combat 13 (KSCC13): a round-based sci-fi outpost with faction skirmishes and sociostatic stability.

## Setup

1. In the Games tab choose **Kepler Station** and press **Switch on…**. The game has a repository of its own:
   it is downloaded to `Kepler-Station-13` beside your Civ13 checkout if it is not there yet.
2. The first start builds the game's TGUI 5 bundles (`tools/build/build tgui`) before it compiles. That needs an internet
   connection and takes longer than later starts.
3. Forward its port (1925 unless it was taken).

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update it.
- Rounds are not saved. A stop ends the round at once, without a countdown.
- It restarts onto an update by itself: at once while nobody is on it, otherwise at the end of a round, after a short
  countdown and at most every two hours.

## Configuration

- **Host settings**, with this game chosen under **Server**, edits the lines you change in the game's `config/config.txt`.
  The hub name is `SERVERNAME` there. Civ13's own settings and shared overlay are not used.
- Admins: put `config\admins.txt` in the game's overlay folder (`overlay\kepler-station`), then **Apply host settings**.
  Civ13's admin list is not copied.
- The host enables `discord_play_agent` by default so Discord Activity play and watch work alongside the main world.

## Troubleshooting

- **The download fails.** Run `git clone https://github.com/valzargaming/kepler-station Kepler-Station-13` beside your Civ13 checkout
  yourself, then switch the game on.
- **"Build step tgui failed".** The first build could not fetch its packages. Check the connection and start it again.
- **"Folder is there but is not a copy of Kepler Station".** Something else has that name. Move it away.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
