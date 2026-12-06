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
