// Walking and running animals.
//
// Each animal's sprite sheet has a twin in icons/mob/gaits/ with the same states
// drawn in motion: "cow" walks, "cow-run" runs. They are made from the standing
// sprites by tests/sprites/create_animal_gaits.py. While an animal moves it wears
// the twin's picture, and it goes back to its own when it stops. That is one change
// of picture for a whole walk, so a herd costs the clients no more than standing.
//
// Anything that gives an animal another icon_state calls gait_stop() first, or
// the new state would be looked up in the twin.

/// Pixels per tenth of a second from which a walking animal runs, and under which a running one walks again.
#define GAIT_RUN_SPEED 8
#define GAIT_WALK_SPEED 6.5
/// Tenths of a second after the last move before the legs stop.
#define GAIT_LINGER 1.5

/// Sheet with moving animals = its states, read when first needed.
var/global/list/animal_gait_states = null

/mob/living/simple_animal
	/// The state being shown from the gaits sheet, or null when standing.
	var/tmp/gait_state = null
	/// The animal's own icon and icon_state, given back when it stops.
	var/tmp/gait_own_icon = null
	var/tmp/gait_own_state = null
	/// world.time at which the legs stop unless the animal moves again.
	var/tmp/gait_until = 0

/// Returns the sheet with the moving twins of an animal sheet, or null.
/proc/animal_gait_sheet(sheet)
	switch ("[sheet]")
		if ("icons/mob/animal.dmi")
			return 'icons/mob/gaits/animal.dmi'
		if ("icons/mob/animal_64.dmi")
			return 'icons/mob/gaits/animal_64.dmi'
		if ("icons/mob/animal_big.dmi")
			return 'icons/mob/gaits/animal_big.dmi'
		if ("icons/mob/animal_128.dmi")
			return 'icons/mob/gaits/animal_128.dmi'
		if ("icons/mob/animal_192.dmi")
			return 'icons/mob/gaits/animal_192.dmi'
		if ("icons/mob/animals_32x64.dmi")
			return 'icons/mob/gaits/animals_32x64.dmi'
		if ("icons/mob/critter.dmi")
			return 'icons/mob/gaits/critter.dmi'
	return null

/// Returns TRUE when a gaits sheet has this state.
/proc/animal_gait_has(sheet, state)
	LAZYINITLIST(animal_gait_states)
	var/key = "[sheet]"
	if (!animal_gait_states[key])
		var/list/known = list()
		for (var/name in icon_states(sheet))
			known[name] = TRUE
		animal_gait_states[key] = known
	return animal_gait_states[key][state]

/// Moves the legs for a move of dx, dy pixels drawn over time. Called before the move's slide starts, since a change of picture can cut a running slide short.
/mob/living/simple_animal/proc/gait_moved(dx, dy, time)
	if ((!dx && !dy) || time <= 0)
		return
	if (stat != CONSCIOUS || !isturf(loc) || body_motion_level() < BODY_MOTION_FULL)
		gait_stop()
		return
	if (gait_state && icon_state != gait_state)
		gait_stop() // something else changed the picture meanwhile
	var/own_icon = gait_state ? gait_own_icon : icon
	var/own_state = gait_state ? gait_own_state : icon_state
	var/sheet = animal_gait_sheet(own_icon)
	if (!sheet || !animal_gait_has(sheet, own_state))
		return
	var/running = gait_state && gait_state != own_state
	// The first step after a rest is a walk: a grazing animal that takes one quick step doesn't gallop for it.
	running = gait_state && sqrt(dx * dx + dy * dy) / time >= (running ? GAIT_WALK_SPEED : GAIT_RUN_SPEED)
	var/new_state = running ? "[own_state]-run" : own_state
	gait_until = world.time + time + GAIT_LINGER
	if (gait_state == new_state)
		return
	var/starting = !gait_state
	gait_own_icon = own_icon
	gait_own_state = own_state
	gait_state = new_state
	icon = sheet
	icon_state = new_state
	gait_cover(sheet, "[own_state]_riding[running ? "-run" : ""]")
	if (starting)
		gait_wait()

/// Waits for the last move, then stands the animal still.
/mob/living/simple_animal/proc/gait_wait()
	set waitfor = FALSE
	while (gait_state && !isDeleted(src))
		if (world.time >= gait_until)
			gait_stop()
			return
		sleep(max(world.tick_lag, gait_until - world.time))

/// Gives the animal its own standing picture back.
/mob/living/simple_animal/proc/gait_stop()
	if (!gait_state)
		return
	icon = gait_own_icon
	if (icon_state == gait_state)
		icon_state = gait_own_state
	gait_state = null
	gait_cover(gait_own_icon, icon_riding)

/// Redraws the part of a ridden mount that covers its rider's legs from another sheet.
/mob/living/simple_animal/proc/gait_cover(sheet, state)
	if (!cover_overlay)
		return
	overlays -= cover_overlay
	cover_overlay = image("icon" = sheet, "icon_state" = state, "layer" = RIDER_LAYER + 0.01)
	if (ride && rider)
		overlays += cover_overlay

/mob/living/simple_animal/before_save()
	gait_stop()
	return ..()

#undef GAIT_RUN_SPEED
#undef GAIT_WALK_SPEED
#undef GAIT_LINGER
