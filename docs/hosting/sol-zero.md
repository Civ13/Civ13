# Hosting Sol Zero

A landing party comes down on Mars together in one Kettle lander, prints a sealed habitat with the Loom, survives Martian
hazards, and either launches back to orbit or builds a self-sustaining colony.
[How the mode works](../landing-party.md). [Player guide](https://civ13.github.io/Civ13/wiki/gamemodes/Sol_Zero.html).

This server plays Sol Zero (`maps/landing_party/landing_party.dmm`) round after round.

## Setup

1. In the Games tab choose **Sol Zero** and press **Switch on…**.
2. Forward its port (2041 unless it was taken).

## Management

- Choose **Sol Zero** under **Server** in the Host server tab to start, stop, restart or update it.
- Each round starts from the ordinary lobby and countdown. When it ends, the server restarts onto Sol Zero without a map
  vote.
- Rounds are not saved. A stop ends the round at once, without a countdown.
- It restarts onto an update by itself: at once while nobody is on it, otherwise at the end of a round, after a short
  countdown and at most every two hours.

## Configuration

- Game settings and the hub name: **Host settings** and **Hub names** with this game chosen under **Server**. The host
  itself turns saving off and allows every game mode.
- Admins: the main world's list is copied once, to `front-door\SQL\admins.txt` in the game's root. Later changes to one
  list do not reach the other.

## Troubleshooting

- **"The host's copy of the game has no sol-zero map yet".** Your Civ13 checkout is older than the mode. Use **Save,
  update and restart** on the main world, then switch it on.
- **A map vote comes at the end of a round, or the world refuses its region settings.** The build is from before this
  kind of server. Update it.
- **The round does not start.** Somebody has to be ready in the lobby.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
