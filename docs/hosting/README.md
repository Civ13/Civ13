# Hosting guides

A host runs one main world and can run any of the games below beside it, on the same machine. The launcher's
**Games** tab lists them all: it switches each one on and off and opens its guide at the part you need.

| Game | Guide | How it runs |
| --- | --- | --- |
| Main world | [main-world.md](main-world.md) | The world the **Host server** tab runs. The Games tab does not switch it. |
| Civ13 Barracks and Battle | [tdm.md](tdm.md) | A server of its own with two worlds |
| Pocket Stronghold 13 | [pocket-stronghold.md](pocket-stronghold.md) | A server of its own with one world |
| Fortress Mode | [fortress.md](fortress.md) | A server of its own: a lobby, and a world for each running fortress |
| Hotel Delphine | [hotel.md](hotel.md) | A server of its own with one world, on the page in Discord |
| Deep Crew | [deep-crew.md](deep-crew.md) | A server of its own with one world |
| Sol Zero | [sol-zero.md](sol-zero.md) | A server of its own with one world |
| Outbreak | [outbreak.md](outbreak.md) | A server of its own with one world |
| Extended Station | [station.md](station.md) | A server of its own with one world |
| Kepler Station | [kepler-station.md](kepler-station.md) | A server of its own with one world |
| Extraction Survival (EFT) | [extraction.md](extraction.md) | A server of its own with one world, saved safehouses, and shared warzone Black Market/reserves |
| Titanfall Frontier | [titanfall.md](titanfall.md) | A server of its own with one world, saved Dagger shuttles, and shared warzone Black Market/reserves |

For how Extraction Survival and Titanfall Frontier overlap in one combined
warzone (dual careers, NPC faction skirmishes, Titan avenues vs. Scav stealth
lanes, shared Black Market, and Water/Power reserves), see
[forever-winter-unified-plan.md](../forever-winter-unified-plan.md).

## Switching a game on

Choose it in the Games tab and press **Switch on…**. The launcher shows what it will do and asks first. The first time,
it writes the game's group file beside the main world's, makes its folders, adds it to the host service and restarts
that service, which leaves running worlds alone. Then it starts the game, which compiles for several minutes first.

Forward the game's port on your router. The tab shows the port.

## Switching a game off

Press **Switch off…**. The launcher says how many people are playing and what happens to them, and asks first. Every
world of the game is told to stop as **Save and stop** does, and nothing starts it again until you switch it on: not a
restart, a player or daily maintenance. Its folder, settings, saves and records stay where they are.

Games that save give players a countdown (two minutes unless you changed **Players' warning**) and save first. Games
that keep nothing between rounds end at once. The question says which it is.

## Where things are

For a main world whose group file is `D:\Civ13Regions\earth.json` with the root `D:\Civ13Regions\earth`:

| What | Where |
| --- | --- |
| A game's group file | `D:\Civ13Regions\<game>.json` |
| Its worlds | `D:\Civ13Regions\<game>\<world>` |
| Its own settings | `D:\Civ13Regions\overlay\<game>\config\config.local.txt` |
| A world's log | `logs\world.log` in the world's folder |
| Its last action, and why it failed | `data\shard-host\operation.json` in the world's folder |
| The host service's log | `host-service.log` in the main world's root |

`<game>` is the guide's file name without `.md`.

## Without the launcher

```
python scripts/shard-group/shard_group.py --config earth.json games
python scripts/shard-group/shard_group.py --config earth.json game-on --game deep-crew [--port N] [--apply]
python scripts/shard-group/shard_group.py --config earth.json game-off --game deep-crew [--apply]
```

`game-on` and `game-off` print the plan and change nothing without `--apply`. When `game-on --apply` answers
`"restart_host": true`, restart the host service (`restart-host.bat`). It keeps answering that until the service has
loaded the game, so running it again after a switch-on that broke off is safe.

## Trouble with any game

- **It says it is switched off but still runs.** Its stop failed, usually because the world could not save. The tab
  shows why. Put that right and press **Switch off…** again. A world that hangs can be ended with **Force stop** in the
  Host server tab, which loses what was played since its last save.
- **"Port N is both ..."** Two games want the same port. Switch the other one off, or give this one another port in
  **Host server > All regions > More > Front door and ports…** with this game chosen under **Server**.
- **It stays on "Starting".** It is compiling. Choose the game under **Server** in the Host server tab to see the step
  it is at. If the compile fails, the reason is on that board.
- **"The host service does not watch it."** Its restart did not finish when the game was first switched on. The game runs,
  but nothing restarts it after a crash or updates it. Use **Restart host service** in the Host server tab. Running
  worlds keep running.
- **"Its setup did not finish."** The game's folder was made, but its settings and the key the host talks to it with were
  not. It runs, but shows no players and takes no updates. End it with **Force stop** in the Host server tab, then press
  **Switch on…** again, which finishes the setup. Its records in `data/` stay.
- **Players cannot join, but it runs.** The port is not forwarded on the router, or the firewall blocks it.
- **It is missing from the Server list.** Restart the launcher once after switching a game on for the first time from
  the command line.

## Adding a game

Add it to `BESIDE` in `scripts/shard-group/shard_group.py` and `GAMES` in `scripts/shard-group/host_games.py`, and
write `docs/hosting/<id>.md` with the headings **Setup**, **Management**, **Configuration** and **Troubleshooting**,
which the launcher's links open. The launcher needs no change: it lists what the script answers.
`tests/gaia_host/test_host_games.py` checks that every game has its guide.

## Free cloud hosting (Oracle Cloud Always Free and Cloudflare)

To run the main world and all companion games on headless Ubuntu 24.04 LTS at $0/month with unattended auto-updates,
`civ13-core` asset streaming on Cloudflare R2, and Cloudflare Tunnel ingress, see [free-cloud.md](free-cloud.md).
