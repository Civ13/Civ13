# Hosting Deep Crew

A crew takes a submarine out on jobs from four sea outposts, in rounds of up to 90 minutes.
[How the mode works](../deep-crew-mode.md). [Player guide](https://civ13.github.io/Civ13/wiki/gamemodes/Deep_Crew.html).

It is also a map in the PvE map vote of an ordinary server. This is a server that plays nothing else.

## Setup

1. In the Games tab choose **Deep Crew** and press **Switch on…**.
2. Forward its port (1941 unless it was taken).

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update it.
- Each round starts from the ordinary lobby and countdown. When it ends, the server restarts onto the same map without
  a map vote.
- Rounds are not saved. A stop ends the round at once, without a countdown.
- It restarts onto an update by itself: at once while nobody is on it, otherwise at the end of a round, after a short
  countdown and at most every two hours.

## Configuration

- **Two crews racing each other:** set `"map": "maps/EFT/deep_crew_rival.dmm"` on the region in `deep-crew.json`, then
  stop it, **Update** and start it.
- Game settings and the hub name: **Host settings** and **Hub names** with this game chosen under **Server**. The host
  itself turns saving off and allows every game mode.
- Admins: the main world's list is copied once, to `front-door\SQL\admins.txt` in the game's root. Later changes to one
  list do not reach the other.

## Troubleshooting

- **"The host's copy of the game has no deep-crew map yet".** Your Civ13 checkout is older than the mode. Use **Save, update
  and restart** on the main world, then switch it on.
- **A map vote comes at the end of a round, or the world refuses its region settings.** The build is from before
  this kind of server. Update it.
- **The round does not start.** Somebody has to be ready in the lobby.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
