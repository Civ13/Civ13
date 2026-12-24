# Hosting the Extended Station

The space station, kept for good: no antagonists and no shift end. [How it works](../persistent-station.md).
[Player guide](https://civ13.github.io/Civ13/wiki/gamemodes/Station_Crew.html).

## Setup

1. In the Games tab choose **Extended Station** and press **Switch on…**. The main world must be one that saves.
2. Forward its port (1901 unless it was taken).

**Host server > All regions > More > Station server…** does the same but leaves it stopped.

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update it.
- It saves every hour and whenever it stops. A stop gives players the countdown first.
- Its time only runs while somebody plays, so an empty station loses nothing.
- Daily maintenance runs an hour after the main world's.

## Configuration

- `save_minutes`, `maintenance` and the other keys of `station.json` are in
  [Hosting](../persistent-station.md#hosting).
- Game settings and the hub name: **Host settings** and **Hub names** with this game chosen under **Server**.
- Admins: the main world's list is copied once. Later changes to one list do not reach the other.

## Troubleshooting

- **It refuses to load a save of another size.** The map must stay 144 x 100. Go back to a build with that map.
- **"Restart the server to load this save."** A save only loads into a world that has just started.
- **A stop fails while saving.** Check the disk's free space, then switch it off again. The last complete save is in
  `map_saves`, and copies are in `data\shard-host\backups` in the world's folder.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
