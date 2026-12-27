// What someone down in the rock sees (docs/rock-storeys.md): their own dark.
//
// A rock storey shares its tiles with the land over it, and so their lighting,
// their roofs and their weather: at noon the sun would light a gallery thirty
// storeys down, and the rain would fall in it. Daylight is part of each tile's
// light and cannot be taken out for one viewer, so it is covered instead.
//
// Each person on a rock storey (rock_storey(storey), storey -3 and deeper) has,
// for them alone, a black picture on every tile of their view, on
// STOREY_DARK_PLANE, over the world, its roofs and its weather. A picture on a
// tile is clicked as the tile itself, whatever its own mouse_opacity (BYOND
// gives an image the mouse_opacity of the atom it is on), so on the game plane
// it would take every click in the gallery and nothing there could be used.
// The plane's master has mouse_opacity 0, so clicks go through to what is
// under the dark:
//
// - solid black (alpha 255) on rock: every tile that is neither dug on their
//   storey, nor a rock face of it, nor the tile they stand on;
// - on the gallery and its faces, black at an alpha set by the lights on their
//   own storey, and by nothing else. A light counts when the thing that holds
//   it (the lamp on the floor, the fitting, the person carrying a torch) is on
//   that storey, and when the straight line from it to the tile is dug all the
//   way: it does not shine through rock, nor down from the land or a cellar.
//
// How much a light of range R and power P lights a tile at distance d:
//     ROCK_LIGHT_GAIN * P * (1 - d / (R + 1)), nothing past R,
// summed over the lights and capped at 1. The gain of 2 leaves a power 1 light
// fully clear over the near half of its range and fading over the far half
// (the tile's real lighting fades there as well, so a gain of 1 would fade it
// twice). The alpha is ROCK_DARK_MAX * (1 - lit): 245 with no light, so pitch
// dark is near black with the faces just made out. One's own tile is never
// darker than ROCK_DARK_SELF (0.25 lit, alpha 184), so one's own body is seen.
//
// Roofs are pictures each client holds (roof_stuff.dm). Over the gallery's
// tiles they would cover it wherever it is lit, so those are taken off the
// person's client while they are down there and given back after.
//
// Weather is drawn on LIGHTING_PLANE; the person's own plane master for it is
// set to alpha 0 while they are in the rock, with the copy a root tree scene
// makes of it (root_tree_presenter.dm), and both are restored after.
//
// The pictures are worked out again when the person moves, changes storey or
// view, and otherwise about once a second, and then only if the lights near
// or the rock dug have changed. Called from loft_wall_sight_update and
// loft_check (loft_storeys.dm).
//
// Lamps in the rock light their tiles at full range (lighting_source.dm cuts
// only the storeys above the rock), so a gallery is lit at night as well.
//
// tests/storey_rock/probe.dm checks the lights found and the alphas.

#define ROCK_DARK_LAYER 12

/// The plane the dark of a rock storey is drawn on: never clicked.
/obj/screen/plane_master/storey_dark
	name = "storey dark plane master"
	plane = STOREY_DARK_PLANE
	mouse_opacity = 0
#define ROCK_DARK_MAX 245
#define ROCK_DARK_SELF 0.25
#define ROCK_LIGHT_GAIN 2
// How far past the view lights are looked for, in tiles.
#define ROCK_LIGHT_REACH 7
// Standing still, the lights are looked at again this often.
#define ROCK_SIGHT_REFRESH 10
// Roofs built since are picked up at least this often.
#define ROCK_SIGHT_FULL 50
// The cell size lights are filed by (ROCK_INDEX_CELL in storey_rock_index.dm).
#define ROCK_LIGHT_CELL 16

// Turf = the dark picture on it.
/mob/living/human/var/tmp/list/rock_dark_images = null
// The client holding the pictures (they stay on a client that leaves the body).
/mob/living/human/var/tmp/client/rock_dark_client = null
// Where, on which storey and with which view the dark was last looked at, and what it was worked out from.
/mob/living/human/var/tmp/rock_dark_key = null
/mob/living/human/var/tmp/rock_dark_keyed_at = 0
/mob/living/human/var/tmp/rock_dark_made_from = null
// The weather plane master and scene copies hidden for this person.
/mob/living/human/var/tmp/list/rock_weather_hidden = null
// While a storey step is drawn, its time: changes to the dark fade in over it (loft_step).
/mob/living/human/var/tmp/rock_dark_fade = 0
// Roof picture = TRUE, for the roofs taken off their client.
/mob/living/human/var/tmp/list/rock_roofs_lifted = null

//////// Lights ////////

/// Returns the lights on storey within reach tiles of here, each as list(turf, range, power).
/proc/rock_sight_lights(turf/here, storey, reach)
	. = list()
	if (!here || !rock_light_cells)
		return
	// Lights are filed by cell where their holder last stood (storey_rock_index.dm).
	// A holder moved since is looked at where it is now, so one cell more is searched.
	var/margin = reach + ROCK_LIGHT_CELL
	var/list/seen = null
	for (var/cx in round((max(1, here.x - margin) - 1) / ROCK_LIGHT_CELL) to round((min(world.maxx, here.x + margin) - 1) / ROCK_LIGHT_CELL))
		for (var/cy in round((max(1, here.y - margin) - 1) / ROCK_LIGHT_CELL) to round((min(world.maxy, here.y + margin) - 1) / ROCK_LIGHT_CELL))
			var/list/cell = rock_light_cells["[here.z]:[cx]:[cy]"]
			if (!cell)
				continue
			for (var/datum/light_source/L in cell)
				// A lamp's own light, and the lights of what a person carries, count from the thing standing on the tile.
				var/atom/movable/A = L.top_atom
				var/atom/from = L.source_atom
				if (L.destroyed || !ismovable(A) || !isturf(A.loc) || !from || !from.light_range || !from.light_power)
					continue
				var/turf/at = A.loc
				if (at.z != here.z || abs(at.x - here.x) > reach || abs(at.y - here.y) > reach)
					continue
				if (storey_of(A) != storey)
					continue
				if (!seen)
					seen = list()
				if (seen[L])
					continue
				seen[L] = TRUE
				. += list(list(at, from.light_range, from.light_power))

/// Returns a line naming lights (as rock_sight_lights gives them), to tell when they change.
/proc/rock_sight_lights_text(list/lights)
	. = ""
	for (var/list/light in lights)
		var/turf/at = light[1]
		. += "[at.x],[at.y],[light[2]],[light[3]];"

/// Returns TRUE when the straight line from from_turf to T is dug on storey all the way (T itself may be a face).
/// hi and mask (rock_index_hi, rock_index_mask) may be given by a caller that works out many lines.
/proc/rock_light_reaches(turf/from_turf, turf/T, storey, hi = null, mask = null)
	if (!from_turf || !T || from_turf.z != T.z)
		return FALSE
	if (abs(from_turf.x - T.x) <= 1 && abs(from_turf.y - T.y) <= 1)
		return TRUE
	if (isnull(mask))
		var/bit = rock_index_bit(storey)
		hi = rock_index_hi(bit)
		mask = rock_index_mask(bit)
	var/turf/at = from_turf
	var/steps = 0
	while (at && at != T && steps++ < 64)
		at = get_step_towards(at, T)
		if (!at)
			return FALSE
		// The dug bit of the storey (storey_rock_index.dm), read straight off the turf.
		if (at != T && !((hi ? at.rock_dug_hi : at.rock_dug_lo) & mask))
			return FALSE
	return at == T

/// Returns how lit (0 to 1) lights (as rock_sight_lights gives them) leave T on storey.
/proc/rock_dark_lit(turf/T, storey, list/lights, hi = null, mask = null)
	. = 0
	if (!length(lights))
		return
	if (isnull(mask))
		var/bit = rock_index_bit(storey)
		hi = rock_index_hi(bit)
		mask = rock_index_mask(bit)
	for (var/list/light in lights)
		var/turf/at = light[1]
		var/reach = light[2]
		if (!at || at.z != T.z)
			continue
		var/dx = at.x - T.x
		var/dy = at.y - T.y
		if (abs(dx) > reach || abs(dy) > reach)
			continue
		var/dist = 0
		if (dx || dy)
			var/dist2 = dx * dx + dy * dy
			if (dist2 > reach * reach || !rock_light_reaches(at, T, storey, hi, mask))
				continue
			dist = sqrt(dist2)
		. += ROCK_LIGHT_GAIN * light[3] * (1 - dist / (reach + 1))
		if (. >= 1)
			return 1

/// Returns the alpha of the dark over an open tile that is lit this much (0 to 1).
/proc/rock_dark_alpha_of(lit)
	return round(ROCK_DARK_MAX * (1 - min(1, max(0, lit))))

/// Returns the alpha (0 clear, 255 solid rock) of the dark someone standing at here on storey has over T, given lights.
/// hi and mask (rock_index_hi, rock_index_mask) may be given by a caller that works out a whole view.
/proc/rock_dark_alpha(turf/T, turf/here, storey, list/lights, hi = null, mask = null)
	if (isnull(mask))
		var/bit = rock_index_bit(storey)
		hi = rock_index_hi(bit)
		mask = rock_index_mask(bit)
	if (T != here && !((hi ? (T.rock_dug_hi | T.rock_face_hi) : (T.rock_dug_lo | T.rock_face_lo)) & mask))
		return 255
	// Nothing past the rock: only what a straight dug line from here reaches.
	if (T != here && !rock_light_reaches(here, T, storey, hi, mask))
		return 255
	var/lit = rock_dark_lit(T, storey, lights, hi, mask)
	if (T == here)
		lit = max(lit, ROCK_DARK_SELF)
	return rock_dark_alpha_of(lit)

/// Returns turf = alpha of the dark for each tile within half_x and half_y of this human, on their rock storey, given lights.
/mob/living/human/proc/rock_storey_dark_alphas(half_x, half_y, list/lights)
	. = list()
	var/turf/here = get_turf(src)
	if (!here || !loft_floor)
		return
	var/storey = loft_floor.storey
	var/bit = rock_index_bit(storey)
	var/hi = rock_index_hi(bit)
	var/mask = rock_index_mask(bit)
	for (var/turf/T in block(locate(max(1, here.x - half_x), max(1, here.y - half_y), here.z), locate(min(world.maxx, here.x + half_x), min(world.maxy, here.y + half_y), here.z)))
		// Rock (neither dug nor a face) is solid black without more work.
		if (T != here && !((hi ? (T.rock_dug_hi | T.rock_face_hi) : (T.rock_dug_lo | T.rock_face_lo)) & mask))
			.[T] = 255
		else
			.[T] = rock_dark_alpha(T, here, storey, lights, hi, mask)

//////// The viewer ////////

/// Returns the human whose rock storey this client sees (someone watched remotely, or src).
/mob/living/human/proc/rock_storey_sight_seer()
	var/atom/watched = storey_remote_eye()
	if (watched)
		return ishuman(watched) ? watched : null
	return src

/// Returns TRUE when this human (or the person they watch remotely) is down on a rock storey with a client to show it to.
/mob/living/human/proc/rock_storey_sight_wanted()
	if (!client)
		return FALSE
	var/mob/living/human/seer = rock_storey_sight_seer()
	return seer && seer.loft_floor && !QDELETED(seer.loft_floor) && seer.loft_floor.earth_bound && isturf(seer.loc) && rock_storey(seer.loft_floor.storey)

/// Darkens the rock storey this human is on for their client, by the lights on it; clears it when they are not on one.
/mob/living/human/proc/rock_storey_sight_update()
	if (!rock_storey_sight_wanted())
		if (rock_dark_images || rock_weather_hidden || rock_roofs_lifted || rock_dark_key)
			rock_storey_sight_clear()
		return
	// A client that took the body over starts clean.
	if (rock_dark_client && rock_dark_client != client)
		rock_storey_sight_clear()
	rock_dark_client = client
	rock_weather_hide()
	var/mob/living/human/seer = rock_storey_sight_seer()
	var/turf/here = seer.loc
	var/storey = seer.loft_floor.storey
	var/list/half = loft_sight_half(client.view, client.pixel_x, client.pixel_y)
	var/key = "[here.x],[here.y],[here.z],[storey],[half[1]]x[half[2]]"
	if (key == rock_dark_key && world.time < rock_dark_keyed_at + ROCK_SIGHT_REFRESH)
		return
	rock_dark_key = key
	rock_dark_keyed_at = world.time
	var/half_x = half[1]
	var/half_y = half[2]
	var/list/lights = rock_sight_lights(here, storey, max(half_x, half_y) + ROCK_LIGHT_REACH)
	// Same place, rock and lights as last time: the pictures still stand.
	// The rock dug near (storey_rock_index.dm), not all over the world: the view and
	// as far again as a light in reach of it shines, so a face opened on a light's path counts.
	var/epochs = rock_sight_epochs_text(here.z, here.x - half_x - ROCK_LIGHT_REACH, here.x + half_x + ROCK_LIGHT_REACH, here.y - half_y - ROCK_LIGHT_REACH, here.y + half_y + ROCK_LIGHT_REACH)
	var/made_from = "[key],[epochs],[round(world.time / ROCK_SIGHT_FULL)],[rock_sight_lights_text(lights)]"
	if (made_from == rock_dark_made_from && rock_dark_images)
		rock_roofs_lift(null)
		return
	rock_dark_made_from = made_from
	var/list/alphas = seer.rock_storey_dark_alphas(half_x, half_y, lights)
	if (!rock_dark_images)
		rock_dark_images = list()
		var/obj/screen/plane_master/SD = hud_used ? hud_used.plane_masters["[STOREY_DARK_PLANE]"] : null
		if (SD && SD.invisibility)
			SD.invisibility = 0
		if (client.free_view)
			client.free_view.sync_plane_masters()
	var/list/gone = null
	for (var/turf/T as anything in rock_dark_images)
		if (!T || isnull(alphas[T]))
			var/image/old_dark = rock_dark_images[T]
			if (old_dark)
				LAZYADD(gone, old_dark)
			rock_dark_images -= T
	if (gone)
		client.images -= gone
	var/list/roofs = list()
	for (var/turf/T in alphas)
		var/alpha_wanted = alphas[T]
		var/image/dark = rock_dark_images[T]
		if (!dark)
			dark = image('icons/effects/effects.dmi', T, "white", ROCK_DARK_LAYER)
			dark.plane = STOREY_DARK_PLANE
			dark.color = "#000000"
			dark.mouse_opacity = 0
			dark.appearance_flags = RESET_COLOR | RESET_ALPHA | RESET_TRANSFORM
			dark.alpha = alpha_wanted
			rock_dark_images[T] = dark
			client.images += dark
		else if (dark.alpha != alpha_wanted)
			// During a step the dark shifts over the step's time with the body, not at its start.
			if (rock_dark_fade > 0)
				animate(dark, alpha = alpha_wanted, time = rock_dark_fade)
			else
				dark.alpha = alpha_wanted
		if (alpha_wanted < 255)
			for (var/obj/roof/R in T)
				if (R.roof_overlay)
					roofs[R.roof_overlay] = TRUE
	rock_roofs_lift(roofs)

/// Takes the roof pictures in roofs (picture = TRUE) off this human's client and gives back those lifted before that are not among them. With null, only takes the lifted ones off again.
/mob/living/human/proc/rock_roofs_lift(list/roofs)
	if (!client)
		return
	if (isnull(roofs))
		if (rock_roofs_lifted)
			client.images -= rock_roofs_lifted
		return
	if (rock_roofs_lifted)
		for (var/image/I in rock_roofs_lifted)
			if (!roofs[I])
				rock_roof_give_back(I)
	if (roofs.len)
		client.images -= roofs
	rock_roofs_lifted = roofs.len ? roofs : null

/// Shows roof picture I to this human's client again, unless the roof is gone or hidden from them as the house they stand in.
/mob/living/human/proc/rock_roof_give_back(image/I)
	if (!client || client != roofs_client || roofs_removed)
		return
	if (roofs_hidden && roofs_hidden[I])
		return
	if (I in roofs_list)
		client.images |= I

/// Hides the weather from this human's client: their own plane master for it, and a root tree scene's copy of it.
/mob/living/human/proc/rock_weather_hide()
	#if LIGHTING_COMPOSITION_V2
	if (!client || !hud_used)
		return
	var/obj/screen/plane_master/W = hud_used.plane_masters["[LIGHTING_PLANE]"]
	if (W && W.alpha)
		W.alpha = 0
		LAZYDISTINCTADD(rock_weather_hidden, W)
	// Seen again on each call, since the scene makes and drops its copies as it goes.
	if (client.root_tree_presenter)
		for (var/obj/screen/root_scene_relay/R in client.screen)
			if (R.plane == ROOT_WEATHER_PLANE && R.alpha)
				R.alpha = 0
				LAZYDISTINCTADD(rock_weather_hidden, R)
	#endif

/// Shows the weather to this human again.
/mob/living/human/proc/rock_weather_show()
	if (!rock_weather_hidden)
		return
	for (var/obj/screen/S in rock_weather_hidden)
		if (!QDELETED(S))
			S.alpha = 255
	rock_weather_hidden = null

/// Takes this human's rock storey dark away: the pictures, the hidden weather and the lifted roofs.
/mob/living/human/proc/rock_storey_sight_clear()
	rock_dark_key = null
	rock_dark_made_from = null
	var/client/held_by = rock_dark_client
	rock_dark_client = null
	if (rock_dark_images)
		if (held_by)
			for (var/turf/T in rock_dark_images)
				held_by.images -= rock_dark_images[T]
		rock_dark_images = null
		var/obj/screen/plane_master/SD = hud_used ? hud_used.plane_masters["[STOREY_DARK_PLANE]"] : null
		if (SD && SD.invisibility != 101)
			SD.invisibility = 101
		if (held_by && held_by.free_view)
			held_by.free_view.sync_plane_masters()
	rock_weather_show()
	if (rock_roofs_lifted)
		var/list/lifted = rock_roofs_lifted
		rock_roofs_lifted = null
		for (var/image/I in lifted)
			if (held_by == client)
				rock_roof_give_back(I)
			else if (held_by && (I in roofs_list))
				// The client went on to another body, which holds every roof until it settles its own.
				held_by.images |= I

#undef ROCK_DARK_LAYER
#undef ROCK_DARK_MAX
#undef ROCK_DARK_SELF
#undef ROCK_LIGHT_GAIN
#undef ROCK_LIGHT_REACH
#undef ROCK_SIGHT_REFRESH
#undef ROCK_SIGHT_FULL
#undef ROCK_LIGHT_CELL
