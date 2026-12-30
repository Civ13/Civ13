# Hosting Fortress Mode

Pocket Stronghold 13 with a lobby. Each party embarks on a fortress of its own, which is saved, sleeps when it is empty
and can be woken again. [Player guide to the lobby](https://valgorithms.github.io/Pocket-Stronghold-13/wiki/getting-started/lobby.html).

## Setup

1. In the Games tab choose **Fortress Mode** and press **Switch on…**. Pocket Stronghold is downloaded beside your Civ13
   checkout if it is not there yet.
2. Forward three ports: the lobby's (2001 unless it was taken) and the next two, for the two fortress worlds.
3. Join the lobby as an admin and open **Fortress Hosting** to set how many fortresses may run at once. It shows how
   many fit in this machine's memory, at about 180 MB each.

## Management

- The lobby is always up. The host lends a fortress world to the first party waiting for one, and gives it back once the
  fortress has been empty for 10 minutes and is saved. While a party waits and a world is free, the host looks every
  5 seconds.
- Switching off gives each running fortress its countdown and saves it. The lobby ends at once. Saved fortresses come
  back when the mode is switched on again.
- The lobby does not update by itself, and the fortresses follow its version: **Stop** the lobby, then
  press **Update** and **Start**. After that a fortress takes the update by itself, with players on it after
  a countdown: it saves, stops and starts on the new build.

## Configuration

- **More fortresses at once:** add regions of the kind `PS13_FORT` to `fortress.json`, copying `fort2` with a new `id`,
  `name`, `port` and `standby_port`. Then use **Set up** on each and restart the host service.
- **A fixed fortress:** a `"site"` on a `PS13_FORT` region keeps that world for one fortress.
- **The world:** make and choose one in the
  [World Designer](https://valgorithms.github.io/Pocket-Stronghold-13/wiki/getting-started/worlds.html), from the lobby.
- **Private fortresses, limits per player:** `ALLOW_PRIVATE_FORTRESSES`, `FORTRESSES_PER_OWNER` and
  `MAX_RUNNING_FORTRESSES` in **Host settings**.
- Admins: `cfg\admins.txt` in the overlay folder `overlay\fortress`, then **Apply host settings**.

[Fortress slots](../../scripts/shard-group/README.md#fortress-slots-fortress-mode) explains how worlds are lent. A small
host can let players vote between this and TDM with [`switch_to`](../../scripts/shard-group/README.md#one-game-at-a-time-switch-game).

## Troubleshooting

- **A party waits and no fortress starts.** Every world is lent, the limit in **Fortress Hosting** is reached, or a
  fortress did not come up in 20 minutes and went back in the queue. The Host server tab shows each world.
- **Players are sent on and cannot connect.** Forward the fortress worlds' ports too, and check `public_host` in
  `fortress.json`: it is the address players are sent to.
- **A stop fails with "its world save did not change".** The fortress could not save. Check the disk's free space, then
  switch it off again.
- The download and first build: [Pocket Stronghold's guide](pocket-stronghold.md#troubleshooting).
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
