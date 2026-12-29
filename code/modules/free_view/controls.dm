// Walking on a view turned between the quarters: a key goes whichever of the eight ways lies nearest to where it points on
// the screen, so up at 45 degrees walks a diagonal. A walk held through a turn bends with the screen. Clicks need nothing:
// the client finds what is under the pointer on the turned map itself.

/datum/free_view
	var/walk_keys = 0 // The movement keys held, as directions on the screen,
	var/walk_way = 0 // the world direction they were last made into,
	var/walk_top = 0 // and the bearing at the top of the screen for that, one of eight.
	var/obj/screen/free_view_north/north = null // owned: a needle that shows which way north is,
	var/obj/screen/free_view_north/letter/north_letter = null // owned: and the N at its end
	var/north_told = FALSE // the player could tell north
	var/north_asked = -20 // when that was last looked into

/// Returns whichever of the eight bearings lies nearest to bearing.
/proc/free_view_eighth(bearing)
	return orbit_heading_normal(round(bearing, 45))

/// Returns the world direction, of eight, nearest to screen direction key on a view with bearing at its top.
/proc/free_view_world_dir(key, bearing)
	return key ? angle2dir(orbit_heading_normal(dir2angle(key) + free_view_eighth(bearing))) : 0

/// Returns TRUE when the player's movement keys walk their own body: not steering, flying a drone or on a click-to-move route.
/datum/free_view/proc/walks()
	var/mob/M = owner ? owner.mob : null
	if (!M || M.using_drone || M.click_route || camera_drives_free(M))
		return FALSE
	if (ishuman(M))
		var/mob/living/human/H = M
		if (H.driver && H.driver_vehicle)
			return FALSE
	return TRUE

/// Takes up what M's held keys are doing when something else set or dropped them: keys pressed before the view turned, or a walk stopped at a tree.
/datum/free_view/proc/walk_take(mob/M)
	var/way = (M.movement_northsouth || 0) | (M.movement_eastwest || 0)
	if (way == walk_way)
		return
	// Stopped one way by a tree or rock, a diagonal slides on along the other with the same keys down.
	var/slides = way && (way & walk_way) == way
	walk_way = way
	if (slides)
		return
	walk_keys = way ? angle2dir(orbit_heading_normal(dir2angle(way) - walk_top)) : 0

/// Sets M walking the way the held keys point on the screen now.
/datum/free_view/proc/walk_set(mob/M)
	walk_way = free_view_world_dir(walk_keys, walk_top)
	M.movement_northsouth = (walk_way & (NORTH | SOUTH)) || null
	M.movement_eastwest = (walk_way & (EAST | WEST)) || null

/// Bends a held walk with the screen once another of the eight ways is nearer. Returns TRUE when the keys walk the player's body.
/datum/free_view/proc/walk_turned()
	if (!walks())
		walk_keys = 0
		walk_way = 0
		walk_top = free_view_eighth(bearing_now())
		return FALSE
	var/mob/M = owner.mob
	walk_take(M)
	var/top = free_view_eighth(bearing_now())
	if (top != walk_top)
		walk_top = top
		if (walk_way)
			walk_set(M)
	return TRUE

/// Adds screen direction key to those held, letting go of its opposite. Returns the world direction they make.
/datum/free_view/proc/walk_add(key)
	walk_keys = (walk_keys & ~turn(key, 180)) | key
	walk_set(owner.mob)
	return walk_way

/// Works movement key key (a direction on the screen) for a player on foot. Returns FALSE when the key does something else, which the caller sees to.
/datum/free_view/proc/walk_key(key, press)
	// A key takes over from a route.
	if (press && owner && owner.mob)
		owner.mob.click_route_cancel()
	if (!walk_turned())
		return FALSE
	var/mob/M = owner.mob
	if (!press)
		// A walk already stopped at a tree stays stopped.
		if (walk_way)
			walk_keys &= ~key
			walk_set(M)
		return TRUE
	walk_add(key)
	M.movement_fine = FALSE
	if (walk_way)
		owner.Move(get_step(M, walk_way), walk_way, !!(walk_way & (walk_way - 1)), M.held_fine_step(), human_input = FALSE)
	if (ishuman(M) && owner && owner.mob == M)
		var/mob/living/human/H = M
		if (H.football && H.football.owner == H)
			H.football.update_movement()
		if (H.prone)
			H.dir = prone_facing_dir(H.dir)
			H.update_posture_transform()
	return TRUE

// ---- Putting the view straight ----
/// Turns this client's view straight at once: north up, or the bow up while it goes round with a vehicle.
/client/proc/view_straighten()
	if (!free_view)
		return
	var/bow = free_view.follow ? free_view.fv_follow_bearing() : null
	if (isnull(bow) && !free_view.north_known())
		free_view_square() // north is not to be given away here
		return
	free_view.held = 0
	free_view.own_turn = TRUE
	free_view.turn_to(bow || 0)

/client/verb/view_straighten_verb()
	set name = "Reset View Rotation"
	set category = "OOC"
	set desc = "Turn your view back to north, or to the front of the vehicle it follows."
	if (!free_view_allowed(src))
		to_chat(src, SPAN_NOTICE("You can't turn the view here."))
		return
	view_straighten()
	to_chat(src, SPAN_NOTICE(view_turn_keys()))

/// Returns a line naming the player's own keys for turning the view.
/client/proc/view_turn_keys()
	var/list/bindings = prefs ? prefs.action_keybinding_map(prefs.action_keybindings) : null
	var/list/keys = list()
	for (var/action in list("view_left", "view_right", "view_square"))
		var/list/bound = bindings ? bindings["hotkeymode/[action]"] : action_keybinding_defaults("hotkeymode", action)
		if (!length(bound))
			return "Set keys for turning the view under OOC > Keybindings."
		keys += bound[1]
	return "Hold [keys[1]] or [keys[2]] to turn your view, and press [keys[3]] to straighten it."

// ---- Which way north is ----
/// A needle at the top of a turned view whose red end points north. Clicking it straightens the view.
/obj/screen/free_view_north
	name = "north"
	icon = 'icons/mob/screen/orbit_sky_small.dmi'
	icon_state = "compass_needle"
	plane = HUD_PLANE
	layer = HUD_LAYER
	mouse_opacity = 2
	should_save = FALSE
	screen_loc = "CENTER:-16,CENTER:-16"
	alpha = 220

/obj/screen/free_view_north/Click()
	if (usr && usr.client)
		usr.client.view_straighten()
	return TRUE

/obj/screen/free_view_north/letter
	icon = null
	mouse_opacity = 0
	screen_loc = "CENTER,CENTER"
	maptext = "<span style='font-family: Arial; font-size: 8pt; font-weight: bold; color: #ffffff; text-align: center; vertical-align: middle; -dm-text-outline: 1px #000000'>N</span>"

/// Shows the needle, top middle of the player's own view, and turns it through the leg in hand with the map.
/datum/free_view/proc/draw_north(list/angles, each)
	// A pod or suit in orbit has a compass of its own there.
	if (!owner || orbit_world())
		return
	if (!north_known())
		drop_north()
		return
	if (!north)
		north = new
		north_letter = new
	owner.screen |= north
	owner.screen |= north_letter
	var/list/seen = getviewsize(owner.shown_view())
	var/up = seen[2] * 16 - 42
	var/list/needle = list()
	var/list/letter = list()
	for (var/off in angles)
		var/a = -(quarter + off)
		var/matrix/A = turn(matrix(), a)
		A.Translate(0, up)
		needle += A
		// The letter goes round with the red end and stays upright.
		var/matrix/B = matrix()
		B.Translate(sin(a) * 32, up + cos(a) * 32)
		letter += B
	// On a view that ends up straight there is nothing to click for, and it lets clicks through to the ground.
	north.mouse_opacity = quarter || angles[angles.len] ? 2 : 0
	free_view_run(north, needle, each)
	free_view_run(north_letter, letter, each)

/// Returns TRUE when the player can tell which way north is: always, but on maps that hide it at sea (naval/sea_bearings.dm).
/datum/free_view/proc/north_known()
	if (!sea_bow_up_rule() || !owner || !isliving(owner.mob))
		return TRUE
	// Looking through their things and the deck's takes a while, and a leaning ship asks at every degree.
	if (world.time >= north_asked + 20)
		north_asked = world.time
		north_told = sea_heading_known_to(owner.mob)
	return north_told

/// Takes the needle off the screen.
/datum/free_view/proc/drop_north()
	if (north && owner)
		owner.screen -= north
		owner.screen -= north_letter
	QDEL_NULL(north)
	QDEL_NULL(north_letter)
