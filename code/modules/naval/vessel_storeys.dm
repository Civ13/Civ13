// Decks above the surface of a turf-built vessel as storeys
// (docs/storey-migration.md, "Aircraft carriers").
//
// A vessel's deck above its surface deck (the carrier's island) used to lie
// on the open-air level above the sea. On a map whose houses go up in storeys
// (storeys_replace_levels), or wherever there is no level above, it is a
// storey of the surface deck instead, like a built hull's upper deck
// (hull_storeys.dm):
//   - each of its cells is a floor of its storey on the surface deck cell
//     under it, and what stands there (the helm, the radar set, the
//     searchlights) is a fitting of that storey;
//   - the ladder between the two decks is a ladder up from the surface deck
//     onto that storey on the same tile;
//   - all of it is on the ship's own tiles, so it hops, turns and is saved with
//     her as any other cargo does; removing the ship takes it away.

/// Returns TRUE when a vessel based on level z lays its upper decks as storeys of z.
/proc/vessel_storey_decks(z)
	if (storeys_replace_levels())
		return TRUE
	var/up = multiz_level_above(z)
	return !up || underground_depth_of(up)

// The floor of a vessel's storey deck.
/obj/structure/loft/upper_deck/vessel
	name = "island deck"
	desc = "The deck of the carrier's island, above the flight deck."
	icon = 'icons/turf/floors.dmi'
	label_text = "On the island - take the ladder down"
	climb_text = "You climb up onto the island."
	edge_text = "The island deck ends here. Take the ladder down."
	reach_out_text = "You can't reach the flight deck from up here."
	reach_in_text = "You can't reach up onto the island."
	not_disassemblable = TRUE

// The ladder from the surface deck up onto a storey deck, on its own tile.
/obj/structure/loft_stairs/upper_ladder/vessel
	name = "island ladder"
	desc = "A ladder up to the island. Stand on it and click it to climb."
	not_disassemblable = TRUE

/// Lays the floors, fittings and ladders of this vessel's storey decks on its surface cells.
/datum/vessel/proc/lay_storey_decks()
	for (var/datum/vessel_level/L in levels)
		if (L.storey)
			lay_storey_deck(L)

/// Lays storey deck L on her surface cells: a deck over them (the island), or one under them (vessel_lower_storeys.dm).
/datum/vessel/proc/lay_storey_deck(datum/vessel_level/L)
	if (L.storey < 0)
		lay_lower_storey_deck(L)
		return
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			var/list/spec = L.spec_at(u, v)
			if (!spec)
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G)
				continue
			var/obj/structure/loft/upper_deck/vessel/F = new(G)
			F.storey = L.storey
			F.hide_level = storey_hide_level(L.storey)
			F.invisibility = F.hide_level
			var/turf/look = spec["turf"]
			if (look)
				F.icon = initial(look.icon)
				F.icon_state = initial(look.icon_state)
			F.loft_ghost_show()
			for (var/path in spec["spawn"])
				if (ispath(path, /obj/structure/multiz/ladder))
					// The top of the ladder from the deck below: one ladder up onto this storey.
					for (var/obj/structure/multiz/M in G)
						qdel(M)
					var/obj/structure/loft_stairs/upper_ladder/vessel/up = new(G)
					up.from_storey = L.storey - 1
					up.storey = L.storey
					if (up.from_storey > 0)
						up.storey_fitting_put(up.from_storey)
					continue
				var/obj/O = new path(G)
				O.storey_fitting_put(L.storey)

/// Returns TRUE when a floor or wall of storey deck L stands on one of her cells.
/datum/vessel/proc/storey_deck_laid(datum/vessel_level/L)
	for (var/v = 0, v < beam, v++)
		for (var/u = 0, u < length, u++)
			if (!L.spec_at(u, v))
				continue
			var/turf/G = cell_turf(L, u, v, ox, oy, dir)
			if (!G)
				continue
			for (var/obj/structure/loft/F in G)
				if (F.storey == L.storey && vessel_storey_piece(F))
					return TRUE
	return FALSE

/// Takes the floors, fittings and ladders of this vessel's storey decks off its surface cells.
/datum/vessel/proc/clear_storey_decks()
	for (var/datum/vessel_level/L in levels)
		if (!L.storey)
			continue
		if (L.storey < 0)
			clear_lower_storey_deck(L)
			continue
		for (var/v = 0, v < beam, v++)
			for (var/u = 0, u < length, u++)
				if (!L.spec_at(u, v))
					continue
				var/turf/G = cell_turf(L, u, v, ox, oy, dir)
				if (!G)
					continue
				for (var/obj/structure/loft/upper_deck/vessel/F in G)
					if (F.storey == L.storey)
						qdel(F)
				for (var/obj/structure/loft_stairs/upper_ladder/vessel/up in G)
					if (up.storey == L.storey)
						qdel(up)
