# Hosting Pocket Stronghold 13

The dwarf fortress game with everybody in one fortress, round after round. For parties with a saved fortress each, host
[Fortress Mode](fortress.md) instead or as well. [Player wiki](https://valgorithms.github.io/Pocket-Stronghold-13/wiki/).

## Setup

1. In the Games tab choose **Pocket Stronghold 13** and press **Switch on…**. The game has a repository of its own:
   it is downloaded to `Pocket-Stronghold-13` beside your Civ13 checkout if it is not there yet.
2. The first start builds the game's windows and maps before it compiles. That needs an internet connection and
   takes longer than later starts.
3. Forward its port (1981 unless it was taken).

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update it.
- Rounds are not saved. A stop ends the round at once, without a countdown.
- It restarts onto an update by itself: at once while nobody is on it, otherwise at the end of a round, after a short
  countdown and at most every two hours.

## Configuration

- **Host settings**, with this game chosen under **Server**, edits the lines you change in the game's `cfg/config.txt`.
  The hub name is `SERVERNAME` there. Civ13's own settings and shared overlay are not used.
- Admins: put `cfg\admins.txt` in the game's overlay folder (`overlay\pocket-stronghold`), then **Apply host settings**.
  Civ13's admin list is not copied.
- The host sets `FORTRESS_ROLE round` and `ENABLE_GENERATION` itself.

## Troubleshooting

- **The download fails.** Run `git clone https://github.com/Valgorithms/Pocket-Stronghold-13` beside your Civ13 checkout
  yourself, then switch the game on.
- **"Build step tgui storeys failed".** The first build could not fetch its packages or the map converter. Check the
  connection and start it again.
- **"Folder is there but is not a copy of Pocket Stronghold 13".** Something else has that name. Move it away.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
