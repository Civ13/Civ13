// Trenches on a tilted screen (tilt.dm, solid.dm).
//
// A trench shows its floor and the sides of it that face the viewer, which hang from its far edges. They are drawn with
// the trench under the ordinary ground (UNDERFLOOR_PLANE), so the ground in front hides what it should.

#define PIT_DRY 11 // pixels a trench is deep,
#define PIT_FLOODED 4 // to the water in it,
#define PIT_CUT 3 // and for each step it has been dug deeper
#define PIT_LAYER 0.02 // over the trench's own floor

/// Returns how many pixels deep trench T is to its floor or water, or 0 where it is bridged.
/proc/tilt_pit_depth(turf/floor/trench/T)
	if (!T.trench_climb_level())
		return 0
	return T.flooded ? PIT_FLOODED : PIT_DRY + PIT_CUT * T.trench_cut

/// Returns how far down A stands because it is in a trench.
/proc/tilt_in_pit(atom/A)
	if (!ismovable(A) || !istype(A.loc, /turf/floor/trench) || storey_of(A) || istype(A, /obj/structure/vehicleparts))
		return 0
	return tilt_pit_depth(A.loc)

/// Returns what the sides of trench T go by besides where it is.
/proc/pit_key(turf/floor/trench/T)
	. = ",[tilt_pit_depth(T)][T.trench_lining]"
	for (var/way in cardinal)
		. += istype(get_step(T, way), /turf/floor/trench) ? "1" : "0"

/// Returns the sides of trench T that face the viewer.
/datum/free_view/proc/pit_pieces(turf/floor/trench/T, seen)
	. = list()
	var/deep = tilt_pit_depth(T)
	if (!deep)
		return
	var/colour = T.trench_lining == "stone" ? "#8a8a84" : T.trench_lining == "timber" ? "#8a6238" : "#6e4a2e"
	for (var/way in cardinal)
		// The far sides are those whose outer face is turned away.
		if (!(seen & turn(way, 180)) || istype(get_step(T, way), /turf/floor/trench))
			continue
		var/x = way == EAST ? 16 : way == WEST ? -16 : 0
		var/y = way == NORTH ? 16 : way == SOUTH ? -16 : 0
		var/list/piece = solid_piece(T, 'icons/effects/effects.dmi', "white", way & (NORTH | SOUTH) ? colour : side_view_blend(colour, "#000000", 0.18), upright_place(x, y, y / 16, -x / 16), -deep, deep, 0, 0)
		piece[3] = -deep // the hill bends this plane, and the sides with it
		var/image/I = piece[1]
		I.plane = T.plane
		I.layer = T.layer + PIT_LAYER
		I.color = piece[7] // the ground's own light falls on it
		piece[8] = null
		. += list(piece)

#undef PIT_DRY
#undef PIT_FLOODED
#undef PIT_CUT
#undef PIT_LAYER
