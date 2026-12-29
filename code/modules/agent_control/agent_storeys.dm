// What an agent character sees off the ground (docs/agent-control.md, "Off the ground").
//
// The storeys of a tile share it with the land, so view() alone lists the trees and the goods on
// the ground above someone who stands in a mine, and the ground under someone in a loft. A player's
// client hides those (multiz/storey_sight_filter.dm), blanks what the earth and the walls of the
// storey hide (loft_walls_hidden_turfs) and darkens the rock by the lights down there alone
// (multiz/storey_rock_sight.dm). An agent character has no client, so character_observe asks here
// for the same.

// How lit (0 to 1) a tile of the rock must be to be made out from further than eyes reach in the dark.
#define AGENT_ROCK_LIT 0.1
// How far past the look lights are searched for, as storey_rock_sight.dm does.
#define AGENT_ROCK_LIGHT_REACH 7

/// How a character that stands off the ground sees its storey.
/datum/agent_storey_sight
	var/mob/living/human/viewer // holder: whoever looks; this is made for one look and dropped after it
	var/turf/here
	var/storey = 0
	/// Down in a cellar or the rock: earth all round, and nothing of the land above.
	var/below = FALSE
	var/rock = FALSE
	/// Things out of sight (thing = TRUE).
	var/list/hidden
	/// Tiles out of sight behind the storey's walls or the earth (turf = TRUE).
	var/list/blind = list()
	/// The lights on a rock storey, as rock_sight_lights() gives them.
	var/list/lights
	/// Turf = whether it can be made out in the dark of the rock, for the tiles asked about.
	var/list/made_out = list()

/// Returns how M sees the storey it stands on, within radius tiles, or null on the ground.
/proc/agent_storey_sight(mob/living/M, radius)
	var/list/basis = M.storey_sight_basis()
	var/turf/here = get_turf(M)
	if (!basis || !here || !ishuman(M))
		return null
	var/mob/living/human/H = M
	var/datum/agent_storey_sight/sight = new
	sight.viewer = H
	sight.here = here
	sight.storey = basis[1]
	sight.below = !!basis[2]
	sight.rock = sight.below && rock_storey(sight.storey)
	sight.hidden = storey_view_hidden(H, here, sight.storey, sight.below, radius + 1, H.see_invisible)
	for (var/turf/T in H.loft_walls_hidden_turfs(radius, radius))
		sight.blind[T] = TRUE
	if (sight.rock)
		sight.lights = rock_sight_lights(here, sight.storey, radius + AGENT_ROCK_LIGHT_REACH)
	return sight

/// Returns TRUE when the viewer can make out what is on T: not behind earth or a wall, and in the rock lit or close by.
/datum/agent_storey_sight/proc/sees_tile(turf/T)
	if (T == here)
		return TRUE
	if (blind[T])
		return FALSE
	if (!rock)
		return TRUE
	if (isnull(made_out[T]))
		// 255 is solid rock, or what lies behind it.
		var/open = rock_dark_alpha(T, here, storey, null) < 255
		made_out[T] = open && (get_dist(here, T) <= viewer.see_in_dark || rock_dark_lit(T, storey, lights) >= AGENT_ROCK_LIT)
	return made_out[T]

/// Returns TRUE when the viewer can see AM, which stands on a tile.
/datum/agent_storey_sight/proc/sees(atom/movable/AM)
	if (hidden[AM])
		return FALSE
	// Steps that come down to this storey stand over solid earth: they show where they end.
	var/obj/structure/loft_stairs/S = AM
	return sees_tile(istype(S) && S.storey == storey ? S.top_turf() : get_turf(AM))

/// Returns TRUE when the land's own ground on T is in sight: past the edge of an upper floor, never from below.
/datum/agent_storey_sight/proc/sees_ground(turf/T)
	return !below && !blind[T] && !storey_view_top(T, storey)

/// Returns what T is on the viewer's storey: list(name, type) of its floor, or of what fills it.
/datum/agent_storey_sight/proc/floor_words(turf/T)
	var/obj/structure/loft/floor = loft_at(T, storey)
	if (floor)
		return list(floor.name, "[floor.type]")
	if (rock)
		var/obj/structure/rock_face/F = rock_face_at(T, storey)
		return list(F ? F.name : "rock", "/obj/structure/rock_face")
	return list(below ? "earth" : "open air", null)

/// Returns the row of the next tile T for "surroundings": what it is on this storey, and whether a step there is barred.
/datum/agent_storey_sight/proc/side(turf/T)
	var/list/words = floor_words(T)
	var/list/row = list("turf" = words[1], "type" = words[2], "blocked" = loft_walkable(T, viewer, storey) ? FALSE : TRUE)
	var/water = storey_water_text(storey_water_share(T, storey))
	if (water)
		row["water"] = water
	return row

/// Returns how lit the viewer's own tile is, from 0 to 1. In the rock only the lights down there count.
/datum/agent_storey_sight/proc/light()
	return round(rock ? rock_dark_lit(here, storey, lights) : here.storey_lumcount(viewer), 0.01)

/// Writes where the viewer stands into row, the "here" of its look.
/datum/agent_storey_sight/proc/tell_here(list/row)
	var/list/words = floor_words(here)
	row["storey"] = storey
	row["turf"] = words[1]
	row["type"] = words[2]
	row["light"] = light()
	var/water = storey_water_text(storey_water_share(here, storey))
	if (water)
		row["water"] = water

// Stairs, ladders and hatches: the two storeys they join and the way they lead, as walking up to them shows.
/obj/structure/loft_stairs/agent_work_row()
	return list("from_storey" = from_storey, "to_storey" = storey, "faces" = dir2text(dir))

// A rock face: the warnings examining it gives before anyone breaks it.
/obj/structure/rock_face/agent_work_row()
	if (bedrock)
		return list("bedrock" = 1)
	if (!natural)
		return null
	var/list/row = list()
	var/turf/T = get_turf(src)
	if (rubble)
		row["rubble"] = 1
	else if (rock_roof_warning(T, storey_fitting))
		row["soft"] = 1 // its roof falls in where a gallery gets wider than a tunnel
	if (rock_flood_seeps(T, storey_fitting) || sea_face_weeps(T, storey_fitting))
		row["weeps"] = 1
	if (liquid_lava_behind(T, storey_fitting))
		row["hot"] = 1
	if (rock_gas_cell(T, storey_fitting))
		row["hisses"] = 1
	return row.len ? row : null

#undef AGENT_ROCK_LIT
#undef AGENT_ROCK_LIGHT_REACH
