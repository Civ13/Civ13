# Safe room records

A safe room record holds what a player keeps in their safe room. The TDM
Barracks writes them today (`code/modules/tdm_barracks/barracks_safe_rooms.dm`,
[the Barracks guide](tdm-barracks.md#safe-rooms)). The format does not depend
on the Barracks map, so another world, such as a Persistence region, can load
the same records later without a conversion (Val, 2026-12-06).

## Where they live

One JSON file per account: `<dir><ckey>.json`. `<dir>` is `data/safe_rooms/`
unless `config/safe_rooms_dir.txt` names another folder on its first line
(relative to the world folder, or absolute). Point several worlds at one
shared folder, or let a sync job copy the files between hosts the way the
verified list (`SQL/approved.txt`) reaches every world: worlds read a record
afresh at every claim and never cache it.

A world writes a record through `<file>.new` and replaces the file only after
reading the new text back. A record that cannot be read, or fails the checks
below, is never loaded and never overwritten: the claim is refused and the
file is left for an admin.

## Fields

| Field | Meaning |
| --- | --- |
| `schema` | `1` |
| `kind` | `"civ13_safe_room"` |
| `ckey` | the owner; must match the file name |
| `revision` | bumped by every write; a sync job keeps the higher one |
| `updated` | unix time of the last write, as a digit string |
| `origin` | `"<group>:<region>"` of the world that wrote it (`local:<port>` without a shard group) |
| `lease` | `null`, or `{"origin", "until"}` while a world has the room loaded |
| `party` | up to 8 ckeys the owner invited; they may enter the room |
| `items` | up to 64 entries `{"x", "y", "equipment"}` |

`x` and `y` are offsets from the room's south-west floor tile; a world with a
smaller room clamps them into its room. `equipment` is an equipment codec
graph (`/datum/extraction_equipment_codec`, schema 2, at most 2,048 items in
all): guns with their magazines and attachments, ammunition, clothing,
storage with what it holds, melee weapons and tools, and the common
materials. Anything else is cleared away when the room unloads, and the
owner is told how many things were lost.

## The lease

Claiming a room writes a lease of 15 minutes; a loaded room renews it on
every save (every 2 minutes and on every party change). Unloading writes the
record with no lease. A world refuses to load a record leased by another
origin until the lease runs out, so a room is never open on two worlds at
once, even when one stopped without unloading. The same world may always
take back its own lease after a restart.

## Syncing between hosts

`tools/safe_rooms/sync.py` brings two record folders into agreement, so a
room follows its owner between servers on different hosts:

```bash
python3 tools/safe_rooms/sync.py --local data/safe_rooms --remote civ13@host:/path/to/world/data/safe_rooms
python3 tools/safe_rooms/sync.py --local data/safe_rooms --remote /mnt/other/safe_rooms --dry-run
```

A remote written as `user@host:path` goes over `ssh`/`scp` in batch mode
(key sign-in, no prompts); anything else is a folder, such as a mounted
share. Run it from one host on a schedule, every minute or two. Per account:

- a record only one side has is copied across;
- otherwise the higher revision wins (then the later `updated`); equal
  revisions with different contents are a conflict and both stay as they are;
- a record whose room is loaded on the side that would be overwritten (a live
  lease there) is held until it unloads; the winner's lease travels with it,
  so the other world refuses to open a room that is loaded elsewhere;
- a file that is not a valid record is never used or overwritten.

It writes through `<name>.new` and a rename, like the game, and never
deletes. Exit status 1 means a conflict or an invalid file needs a look
(`--json` for a machine-readable report), 2 means a host could not be
reached. Between two runs both worlds could open the same room; the lease
closes that window once the next run carries it across, so keep the
interval short. Tests: `tests/safe_room_sync/`.
