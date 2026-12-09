# Land oil fields

Val (2026-12-06): land oil is a gameplay loop. Players prospect, drill, pump a
site until it runs dry, then prospect again. Oil is not a fixed stock found at
a few map spots. Code: `code/modules/1713/land_oil_fields.dm`.

## Fields

- On the continents each 8x8 tile cell may hold a hidden field, laid out from
  the map seed with the offshore hash (`offshore_rig.dm`). Lands that are not
  continents keep endless springs.
- A cell's ground is its most common natural ground over five sample tiles on
  the surface level: desert (3), dry dirt or sand (2), other natural ground (1),
  water or rock (0). Built floors are ignored.
- Odds of a field, in percent:

  | Ground | Africa, the Desert | Gaia, Asia, the Americas | Other lands |
  | --- | --- | --- | --- |
  | Desert | 45 | 25 | 8 |
  | Dry dirt or sand | 12 | 6 | 2 |
  | Other natural | 4 | 2 | 1 |

- Richness 1 to 3. Desert fields on the oil lands are richest. Rich fields are
  desert-only.
- Each field holds 10,000 units per richness level, shared by every spring and
  well in its cell. A wooden well pumps 600 units an hour, so a good field lasts
  about 33 hours of one well.

## Depth

Phase 2c of the underground storeys plan: each live field lies some storeys
under the ground (`land_oil_cell_depth`), seeded per cell and field generation.
Richer fields lie deeper: thin 4-12 storeys down, good 8-20, rich 14-30.

- A new bore aims for the field's depth, or the rig's reach when there is no
  field or it lies deeper (`bore_aim`). Each storey is 150 seconds of hand work
  (a rotary rig's strokes count three times). A cable-tool derrick reaches 12
  storeys, a rotary rig 33, so rich fields need a rotary rig.
- A bore that stops short of the field comes up dry but says the cuttings smell
  of oil. Bores begun before depth existed (`bore_depth` 0) finish as before.
- The seismic survey gives each field's depth. The prospector's kit does not.
- In the rock storeys (`storey_rock.dm`), a rock face within a storey of a live
  field's depth over that field seeps oil on examine.

## The loop

- When a field is pumped out its cell is spent. A new field of the same
  richness forms 4 to 12 cells away on the same kind of ground, inside the same
  province where the map has provinces (relaxed after half the tries).
- After four real days a spent cell is laid out again from its next
  generation, so it may hold oil again.
- A spring over a cell that never had a field gets a thin one the first time
  it is checked, so springs players already used keep oil.

## State

One saved `/obj/structure/land_oil_field` per touched cell at the cell anchor on
the surface level: generation, richness, petroleum left and when it was spent.
Untouched cells cost nothing. A field belongs to its surface column, so a well on
a dug level below draws on the same cell. Nothing is judged while a save or load
is in progress.

## Prospecting

Code: `code/modules/1713/prospecting.dm`.

- Seeps: examining natural ground within two tiles over a good or rich field
  sometimes shows oily stains (about one tile in ten over a good field, one in
  four over a rich one). Which tiles show them is fixed per field.
- Prospector's kit (Steam Power; 2 iron, a shaft and a piece of leather): about
  20 seconds of augering on open natural ground reports the field under the
  tile and the direction of the best field within three cells (24 tiles).

## Drilling

Code: `code/modules/1713/oil_drilling.dm`.

- Cable-tool derrick (Steam Power; 30 soft wood, a drive belt and a shaft,
  hammer). Built on open natural ground. Someone works its spring pole: each
  5-second stroke bores 5 seconds of a 30-minute bore, more when a prime mover
  drives it (`mechanical_drive_factor`). Progress is saved.
- When the bore is done over a live field it leaves a wellhead
  (`/obj/structure/oil_spring/wellhead`), which wells and buckets use like a
  spring but which never claims a free field. Over no field it is a dry hole.
- Striking a rich field gushes: a minute of spray, 1,000 units lost from the
  field, oil on the tiles around, and fire if a flame is within two tiles.
- Take the derrick down (hammer) and build a wooden oil well on the wellhead.

- Rotary drilling rig (Combustion Engine; 20 steel, a gear set, a shaft and
  two bearings, all metal, wrench): bores three times as fast. Using 5 steel
  sheets on it runs a casing pipe down the bore, so a rich strike does not
  gush.
- Pump jack (Combustion Engine; 15 steel, a gear set, a shaft and a bearing,
  all metal, wrench): a well for a wellhead or spring that pumps 30 units a
  batch (900 an hour) on cable power (2) and nothing without it.

## Seismic survey

Code: `code/modules/1713/prospecting.dm`.

- Seismic survey set (Electricity; 3 steel, 2 copper and two springs, wrench).
  Used in hand on open natural ground, it records for 30 seconds and lists up
  to eight fields within three cells (about 24 tiles), richest and nearest
  first, each with its direction and the tile near its centre.
