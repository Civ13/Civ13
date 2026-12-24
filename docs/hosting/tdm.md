# Hosting Civ13 Barracks and Battle

Team battles on two worlds. Players arrive in the Barracks, which is always up, and join each battle from there.
[How it works](../tdm-barracks.md). [Player guide](https://civ13.github.io/Civ13/wiki/gamemodes/TDM_Barracks.html).

## Setup

1. In the Games tab choose **Civ13 Barracks and Battle** and press **Switch on…**.
2. Forward both ports: the Barracks' (1961 unless it was taken) and the battle's, which is the next one. Players
   are sent from the first to the second.
3. Start the battle world too: **Host server** tab, choose the game under **Server**, then **Start** on the All regions
   row. After that, joining a battle wakes it.

A `tdm.json` that you already have beside the main world's group file is used as it is.

## Management

- Choose the game under **Server** in the Host server tab to start, stop, restart or update either world.
- Neither world saves. A stop or restart ends a battle at once, without a countdown, so look at the player count first.
- The battle takes an update with its next map. The Barracks does not update by itself: **Stop** it, then press
  **Update** and **Start**.

## Configuration

In `tdm.json`:

| Setting | What it does |
| --- | --- |
| `battle_fixed_map` | A map ID, such as `THE_ART_OF_THE_DEAL`. Every round plays it and no map vote is held. Leave it out for votes. |
| `public` on a region | Lists that world on the BYOND hub. Keep the battle off it: players come through the Barracks. |
| `freeze_idle_minutes` | Leave it at 525600. A sleeping Barracks would hold the battle's reports. |

Game settings go in **Host settings** with this game chosen under **Server**. Records, factions and orders are files in
`data/tdm_barracks/` in the Barracks' folder.

## Troubleshooting

- **Players reach the Barracks but not the battle.** Forward the battle's port as well, and check that the battle runs.
- **The Barracks says no battle is running.** Both worlds need the same `config/tdm-token.txt`. **Set up** on each region
  (while it is stopped) writes it again.
- **The voted map did not come.** Its compile failed and the battle kept the map it had. `data/shard-host/rotation.json`
  in the battle's folder says why.
- Ports, stops and starts: [trouble with any game](README.md#trouble-with-any-game).
