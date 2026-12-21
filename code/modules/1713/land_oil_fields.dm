// Land oil fields (Val, 2026-12-06): land oil is a loop, not a fixed stock.
//
// On the continents every 8x8 tile cell may hold a hidden oil field, laid out
// from the map seed like the offshore fields (offshore_rig.dm). Desert ground
// holds the most and richest fields, the oil lands (Africa, the Desert) most of
// all. A field holds LAND_OIL_RESERVE_PER_RICHNESS units per richness level,
// shared by every spring and well in its cell. When it is pumped out:
//
// - the cell is spent for LAND_OIL_RECOVERY of real time, then laid out again
//   from the next field generation, so it may hold oil again;
// - a new field of the same richness forms 4-12 cells away on the same kind of
//   ground, inside the same province where the map has provinces.
//
// So each well site runs dry while the land as a whole keeps producing.
// Players find new fields by prospecting (prospecting.dm) and seeps.
//
// State: one saved /obj/structure/land_oil_field per touched cell, at the
// cell's anchor tile on the surface level. Untouched cells cost nothing. A
// field belongs to its surface column, so a well on a dug level below draws on
// the same cell. Lands that are not continents keep endless springs.

#define LAND_OIL_CELL 8
#define LAND_OIL_RESERVE_PER_RICHNESS 10000
#define LAND_OIL_RECOVERY 3456000 // four days, in world.realtime tenths
#define LAND_OIL_MIGRATE_MIN 4
#define LAND_OIL_MIGRATE_MAX 12
#define LAND_OIL_MIGRATE_TRIES 32
#define LAND_OIL_SALT 4099
#define LAND_OIL_DEPTH_SALT 7621

/// Returns TRUE when this land uses land oil fields (the continents).
/proc/land_oil_enabled()
	return !!continent_home() // continent_resources.dm

/// Returns the seed the land field layout hashes from.
/proc/land_oil_seed()
	return (offshore_map_seed() * 31 + LAND_OIL_SALT) % 65521

/// Returns the land field cell number a map coordinate falls in.
/proc/land_oil_cell(coordinate)
	return round((coordinate - 1) / LAND_OIL_CELL)

/// Returns TRUE when cell cx, cy lies on the map.
/proc/land_oil_cell_on_map(cx, cy)
	return cx >= 0 && cy >= 0 && 1 + cx * LAND_OIL_CELL <= world.maxx && 1 + cy * LAND_OIL_CELL <= world.maxy

/// Returns the anchor turf of cell cx, cy on the surface level.
/proc/land_oil_anchor(cx, cy)
	if (!land_oil_cell_on_map(cx, cy))
		return null
	return locate(1 + cx * LAND_OIL_CELL, 1 + cy * LAND_OIL_CELL, underground_surface_z()) // dug_underground.dm

// 3 desert, 2 dry dirt or sand, 1 other natural ground, 0 water or rock,
// -1 for built floors, which say nothing about the ground under them.
/// Returns the oil ground class of turf T.
/proc/land_oil_ground_class(turf/T)
	if (!T)
		return -1
	if (continent_desert_ground(T)) // continent_resources.dm
		return 3
	if (T.density || istype(T, /turf/floor/beach/water))
		return 0
	if (istype(T, /turf/floor/dirt/underground))
		return -1
	if (istype(T, /turf/floor/dirt) || istype(T, /turf/floor/beach/sand))
		return 2
	if (istype(T, /turf/floor/grass) || istype(T, /turf/floor/winter) || istype(T, /turf/floor/gravel) || istype(T, /turf/floor/rocky) || istype(T, /turf/floor/beach))
		return 1
	return -1

// The cell's most common natural ground over five sample tiles on the surface.
/// Returns the oil ground class of cell cx, cy.
/proc/land_oil_cell_ground(cx, cy)
	if (!land_oil_cell_on_map(cx, cy))
		return 0
	var/z = underground_surface_z()
	var/x0 = cx * LAND_OIL_CELL
	var/y0 = cy * LAND_OIL_CELL
	var/list/counts = list(0, 0, 0, 0)
	// Offsets 1,1 6,1 1,6 6,6 and 3,3 inside the cell, written as x + 8y.
	for (var/offset in list(9, 14, 49, 54, 27))
		var/turf/T = locate(min(world.maxx, x0 + 1 + offset % 8), min(world.maxy, y0 + 1 + round(offset / 8)), z)
		var/class = land_oil_ground_class(T)
		if (class >= 0)
			counts[class + 1]++
	var/best = 0
	var/best_count = 0
	for (var/class = 3, class >= 0, class--)
		if (counts[class + 1] > best_count)
			best = class
			best_count = counts[class + 1]
	return best

/// Returns how well this land is endowed with oil: 3 the oil lands, 2 the middling lands, 1 the rest.
/proc/land_oil_land_tier()
	if (!map)
		return 1
	if (map.ID in continent_oil_lands()) // continent_resources.dm
		return 3
	if (map.continent_map_id() in list(MAP_NOMADS_GAIA, MAP_NOMADS_ASIA, MAP_NOMADS_AMERICAS_NORTH, MAP_NOMADS_AMERICAS_SOUTH))
		return 2
	return 1

// Percent chance that a cell of ground class holds a field on a land of tier.
/// Returns the percent odds of a field for a ground class and land tier.
/proc/land_oil_odds(ground, tier)
	switch (ground)
		if (3)
			return tier == 3 ? 45 : (tier == 2 ? 25 : 8)
		if (2)
			return tier == 3 ? 12 : (tier == 2 ? 6 : 2)
		if (1)
			return tier == 3 ? 4 : (tier == 2 ? 2 : 1)
	return 0

// Richness 0-3 that the seed lays out in cell cx, cy for field generation gen.
/// Returns the laid-out richness of cell cx, cy in generation gen.
/proc/land_oil_layout_richness(cx, cy, gen = 0)
	var/ground = land_oil_cell_ground(cx, cy)
	if (!ground)
		return 0
	var/tier = land_oil_land_tier()
	var/h = offshore_field_hash(land_oil_seed(), cx, cy, gen) // offshore_rig.dm
	if (h % 100 >= land_oil_odds(ground, tier))
		return 0
	var/roll = round(h / 100) % 10
	if (ground == 3 && tier == 3)
		return roll < 3 ? 1 : (roll < 7 ? 2 : 3)
	if (ground == 3)
		return roll < 5 ? 1 : (roll < 9 ? 2 : 3)
	return roll < 7 ? 1 : 2

// A saved record of a cell's field once anything has drawn on it, been spent,
// or had a field move in. It belongs to the cell, not to any well.
/obj/structure/land_oil_field
	name = "land oil field"
	invisibility = INVISIBILITY_MAXIMUM
	mouse_opacity = 0
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = TRUE
	var/generation = 0
	var/richness = 0 // the live field's richness, 0 while spent
	var/petroleum_remaining = 0
	var/spent_at = 0 // world.realtime the field ran dry, 0 while live

/obj/structure/land_oil_field/craft_cargo()
	return FALSE

/obj/structure/land_oil_field/ex_act(severity)
	return FALSE

/obj/structure/land_oil_field/fire_act(temperature)
	return FALSE

/// Returns the record of cell cx, cy, creating it from the layout when create is set.
/proc/land_oil_record(cx, cy, create = FALSE)
	var/turf/A = land_oil_anchor(cx, cy)
	if (!A)
		return null
	var/obj/structure/land_oil_field/F = locate() in A // any storey: a hidden record, not something standing on a storey
	if (F || !create || persistence_admission_blocked())
		return F
	F = new(A)
	F.richness = land_oil_layout_richness(cx, cy, 0)
	F.petroleum_remaining = F.richness * LAND_OIL_RESERVE_PER_RICHNESS
	return F

// A spent field that has waited out the recovery is laid out again from its
// next generation.
/// Recovers record F if its recovery time has passed.
/proc/land_oil_recover(obj/structure/land_oil_field/F)
	if (!F || !F.spent_at || world.realtime < F.spent_at + LAND_OIL_RECOVERY || persistence_admission_blocked())
		return
	var/turf/A = get_turf(F)
	var/cx = land_oil_cell(A.x)
	var/cy = land_oil_cell(A.y)
	F.spent_at = 0
	F.richness = land_oil_layout_richness(cx, cy, F.generation)
	F.petroleum_remaining = F.richness * LAND_OIL_RESERVE_PER_RICHNESS

/// Returns the live field richness 0-3 of cell cx, cy.
/proc/land_oil_cell_richness(cx, cy)
	var/obj/structure/land_oil_field/F = land_oil_record(cx, cy)
	if (!F)
		return land_oil_layout_richness(cx, cy, 0)
	land_oil_recover(F)
	return F.spent_at || F.petroleum_remaining <= 0 ? 0 : F.richness

/// Returns the live field richness 0-3 under turf T.
/proc/land_oil_richness_at(turf/T)
	if (!T)
		return 0
	return land_oil_cell_richness(land_oil_cell(T.x), land_oil_cell(T.y))

/// Returns the petroleum left in the field under turf T.
/proc/land_oil_remaining_at(turf/T)
	if (!T)
		return 0
	var/cx = land_oil_cell(T.x)
	var/cy = land_oil_cell(T.y)
	var/richness = land_oil_cell_richness(cx, cy)
	if (!richness)
		return 0
	var/obj/structure/land_oil_field/F = land_oil_record(cx, cy)
	return F ? F.petroleum_remaining : richness * LAND_OIL_RESERVE_PER_RICHNESS

// A spring that players have always used keeps a field: the first time a
// spring is checked over a cell with no field and no record, it gets a thin one.
/// Gives the cell under spring turf T a thin field if it never had one.
/proc/land_oil_claim_spring(turf/T)
	if (!T || persistence_admission_blocked())
		return
	var/cx = land_oil_cell(T.x)
	var/cy = land_oil_cell(T.y)
	if (land_oil_record(cx, cy) || land_oil_layout_richness(cx, cy, 0))
		return
	var/obj/structure/land_oil_field/F = land_oil_record(cx, cy, TRUE)
	if (F)
		F.richness = 1
		F.petroleum_remaining = LAND_OIL_RESERVE_PER_RICHNESS

// Takes up to amount from the field under T; returns what it took.
/// Draws up to amount of petroleum from the field under turf T and returns the amount drawn.
/proc/land_oil_draw(turf/T, amount)
	if (!T || amount <= 0 || persistence_admission_blocked())
		return 0
	var/cx = land_oil_cell(T.x)
	var/cy = land_oil_cell(T.y)
	if (!land_oil_cell_richness(cx, cy))
		return 0
	var/obj/structure/land_oil_field/F = land_oil_record(cx, cy, TRUE)
	if (!F || F.petroleum_remaining <= 0)
		return 0
	var/drawn = min(amount, F.petroleum_remaining)
	F.petroleum_remaining -= drawn
	if (F.petroleum_remaining <= 0)
		land_oil_spend(F, cx, cy)
	return drawn

/// Marks record F of cell cx, cy spent and forms a new field elsewhere.
/proc/land_oil_spend(obj/structure/land_oil_field/F, cx, cy)
	var/richness = F.richness
	F.petroleum_remaining = 0
	F.richness = 0
	F.spent_at = world.realtime
	F.generation++
	land_oil_migrate(cx, cy, richness, F.generation)

// The new field forms 4-12 cells away on the same kind of ground, inside the
// same province when the map has provinces (relaxed for the later tries).
/// Forms a field of richness on a free cell 4-12 cells from cx, cy and returns its record.
/proc/land_oil_migrate(cx, cy, richness, gen)
	if (richness <= 0)
		return null
	var/ground = land_oil_cell_ground(cx, cy)
	var/datum/province_map/P = map ? map.province_map() : null
	var/province = P ? P.char_at(1 + cx * LAND_OIL_CELL + 3, 1 + cy * LAND_OIL_CELL + 3) : null
	var/seed = land_oil_seed()
	for (var/i = 1, i <= LAND_OIL_MIGRATE_TRIES, i++)
		var/h = offshore_field_hash(seed, cx * 131 + i, cy * 137 + i, gen)
		var/dist = LAND_OIL_MIGRATE_MIN + h % (LAND_OIL_MIGRATE_MAX - LAND_OIL_MIGRATE_MIN + 1)
		var/dx = (round(h / 16) % (2 * dist + 1)) - dist
		var/dy = (dist - abs(dx)) * ((round(h / 4096) % 2) ? 1 : -1)
		var/tx = cx + dx
		var/ty = cy + dy
		if (!land_oil_cell_on_map(tx, ty) || land_oil_cell_ground(tx, ty) != ground)
			continue
		if (province && i <= LAND_OIL_MIGRATE_TRIES / 2 && P.char_at(1 + tx * LAND_OIL_CELL + 3, 1 + ty * LAND_OIL_CELL + 3) != province)
			continue
		if (land_oil_cell_richness(tx, ty))
			continue
		var/obj/structure/land_oil_field/N = land_oil_record(tx, ty, TRUE)
		if (!N)
			return null
		N.spent_at = 0
		N.richness = richness
		N.petroleum_remaining = richness * LAND_OIL_RESERVE_PER_RICHNESS
		return N
	return null

// Reservoirs at depth (phase 2c of the underground storeys plan): each field
// lies some storeys under the ground, seeded per cell and generation. Richer
// fields lie deeper: thin 4-12 storeys down, good 8-20, rich 14-30. A rig must
// bore that deep to strike it (oil_drilling.dm), the seismic survey reads the
// depth, and rock faces at that depth over the field seep oil (storey_rock.dm).
/// Returns how many storeys under the ground the live field of cell cx, cy lies, or 0 with no field.
/proc/land_oil_cell_depth(cx, cy)
	var/richness = land_oil_cell_richness(cx, cy)
	if (!richness)
		return 0
	var/obj/structure/land_oil_field/F = land_oil_record(cx, cy)
	var/h = offshore_field_hash(land_oil_seed() + LAND_OIL_DEPTH_SALT, cx, cy, F ? F.generation : 0)
	switch (richness)
		if (1)
			return 4 + h % 9
		if (2)
			return 8 + h % 13
	return 14 + h % 17

/// Returns how many storeys under turf T its live field lies, or 0 with no field.
/proc/land_oil_depth_at(turf/T)
	if (!T)
		return 0
	return land_oil_cell_depth(land_oil_cell(T.x), land_oil_cell(T.y))

/// TRUE when the rock of storey at T lies in a live field's reservoir: oil seeps from it.
/proc/land_oil_reservoir_storey(turf/T, storey)
	if (!T || storey >= 0 || !land_oil_enabled())
		return FALSE
	var/depth = land_oil_depth_at(T)
	return depth && abs(-storey - depth) <= 1

/// Returns a word such as thin, good or rich for a land field richness.
/proc/land_oil_richness_word(richness)
	switch (richness)
		if (1)
			return "thin"
		if (2)
			return "good"
		if (3)
			return "rich"
	return "no"

/// Returns the line a well's examine shows about the field under it, or null off the continents.
/obj/structure/oilwell/proc/field_examine_text()
	if (!land_oil_enabled() || !isturf(loc))
		return null
	var/richness = land_oil_richness_at(loc)
	if (!richness)
		return "The oil field under this well is spent. New fields form elsewhere on this land, and spent ground fills again after a few days."
	return "It draws on a [land_oil_richness_word(richness)] oil field with about [round(land_oil_remaining_at(loc))] units left."

// Called from the well's examine (materials/machine_slots.dm).
/// Tells user about the field under well W.
/proc/oilwell_field_examine(obj/structure/oilwell/W, mob/user)
	var/text = W.field_examine_text()
	if (text)
		to_chat(user, SPAN_NOTICE(text))

#undef LAND_OIL_CELL
#undef LAND_OIL_RESERVE_PER_RICHNESS
#undef LAND_OIL_RECOVERY
#undef LAND_OIL_MIGRATE_MIN
#undef LAND_OIL_MIGRATE_MAX
#undef LAND_OIL_MIGRATE_TRIES
#undef LAND_OIL_SALT
#undef LAND_OIL_DEPTH_SALT
