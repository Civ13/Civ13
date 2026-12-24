# Hosting the main world

The world, or group of regions, that `host.json` names. The launcher's **Host server** tab runs it.

## Setup

1. Put `host.json` in the launcher's data folder (`%LOCALAPPDATA%\Civ13`). The
   [launcher's README](https://github.com/valzargaming/byond-server-manager/blob/main/tools/launcher/native/README.md#local-dreamdaemon-hosting-operators)
   has an example of every part.
2. For a group of regions, follow the [Windows host scripts](../../scripts/windows/host/README.md) from settings to first
   start. The [region group guide](../../scripts/shard-group/README.md) covers Linux and every group setting.
3. Forward the public port on the router.

The Games tab needs a region group (`control.group` in `host.json`), because each game is a group beside it.

## Management

Use the Host server tab: **Start**, **Save and stop**, **Restart**, and **Save, update and restart**, for every region or
the chosen one. The [launcher's README](https://github.com/valzargaming/byond-server-manager/blob/main/tools/launcher/native/README.md#reading-the-host-server-tab)
explains the board. The Games tab does not switch the main world, since the host service, the bot and the other games
hang on its group file.

## Configuration

- **Host settings** edits `config.local.txt`, which holds only the lines this host changes in `config/config.txt`.
- **Hub names** sets the name each world shows on the BYOND hub.
- **Daily maintenance…** sets when every region restarts onto one build.
- **Front door and ports…** moves ports and the front door.

[Host config settings](../../scripts/shard-group/README.md#host-config-settings) has the details.

## Troubleshooting

- A region that needs you has a red edge on the board, what is wrong, and a **Next** step with buttons.
- [When a start fails](../../scripts/gaia-host/README.md) and the other host service messages are in the host service's guide.
- The [guide for every game](README.md#trouble-with-any-game) covers ports and stops that fail.
