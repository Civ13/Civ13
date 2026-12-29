# Hosting Outbreak

Survival among the dead in one shared county, which goes on over restarts. [How it works](../outbreak.md).
[Player guide](https://civ13.github.io/Civ13/wiki/gamemodes/Outbreak.html).

## Setup

1. Have about 2.5 GB of memory free for it.
2. In the Games tab choose **Outbreak** and press **Switch on…**. The main world must be one that saves.
3. Forward its port (1921 unless it was taken).

**Host server > All regions > More > Outbreak server…** does the same but leaves it stopped.

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update it.
- The world writes its own records instead of a save. A stop gives players the countdown, waits until everything is
  written, ends the world and copies the records to its backups.
- It restarts onto an update by itself: at once while nobody is on it, otherwise after a countdown and at most every two
  hours. It has no daily maintenance.

## Configuration

- Game settings and the hub name: **Host settings** and **Hub names** with this game chosen under **Server**.
- `update_quiet_minutes` in `outbreak.json` is how old the newest change to the game must be before the host builds an update,
  so several close together become one restart.
- Leave `persistent` at `false`: the host refuses the group otherwise.
- Admins: the main world's list is copied once. Later changes to one list do not reach the other.

## Troubleshooting

- **A stop fails with "could not write everything down".** The disk is probably full. The world stays up. Free some
  space and switch it off again.
- **"An admin called the stop off in the game".** Somebody cancelled the countdown. Switch it off again.
- **It never finishes starting.** It needs two to five minutes. Below 2.5 GB of free memory it can take far longer.
- Its records are in `map_saves\outbreak` in the world's folder, and the copies in `data\shard-host\backups`.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
