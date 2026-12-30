// How a Titan looks: which picture it shows, how its steps, dashes and fall are drawn, and what it gives off.
//
// titans.dm moves a Titan by whole tiles and decides what happens to it. Nothing here changes that: a tile is taken at
// once, and only the picture slides there. The pictures come from tests/sprites/create_titan_sprites.py, whose walks are
// drawn for each Titan's move_delay, and tests/sprites/create_frontier_effects.py.

#define TITAN_DASH_TIME 5
#define TITAN_KNEEL_TIME 12
#define TITAN_FALL_TIME 9
#define TITAN_FALL_HEIGHT 640 // pixels, more than half a screen
#define TITAN_SLIDE_BUFFER 2 // ticks a slide runs longer than its step, so that a walk doesn't halt between two

/obj/structure/titan
	icon = 'icons/obj/frontier/titan_atlas.dmi'
	layer = MOB_LAYER
	pixel_w = -40
	pixel_z = -18
	animate_movement = NO_STEPS
	tilt_icon = 'icons/obj/frontier/titan_atlas.dmi'
	tilt_state = "="
	tilt_foot = 34
	tilt_turns = TRUE
	/// What its picture shows it doing: "walk", "dash", "fire", "kneel", or null when it stands.
	var/tmp/doing = null
	/// The slide of its picture that began last: list(pixels off its tile to the east, to the north, start, start_tod, time).
	var/tmp/list/slide = null
	/// What goes along with it, such as its dome: name = thing. Lazy.
	var/tmp/list/given_off = null

/obj/structure/titan/stryder
	icon = 'icons/obj/frontier/titan_stryder.dmi'
	tilt_icon = 'icons/obj/frontier/titan_stryder.dmi'

/obj/structure/titan/ogre
	icon = 'icons/obj/frontier/titan_ogre.dmi'
	tilt_icon = 'icons/obj/frontier/titan_ogre.dmi'

/obj/structure/titan/tilt_model_hung()
	return list(-40, -18)

/// Shows it doing something for time tenths of a second, then standing.
/obj/structure/titan/proc/look_as(what, time)
	if (what == "fire" && doing) // its gun fires as it walks, too
		return
	addtimer(CALLBACK(src, PROC_REF(look_over)), time, TIMER_UNIQUE | TIMER_OVERRIDE)
	if (what != doing)
		doing = what
		icon_state = "[chassis_kind]-[what]"
	free_views_changed(src) // it may have turned as well

/// Stands it still again.
/obj/structure/titan/proc/look_over()
	if (!doing)
		return
	doing = null
	icon_state = chassis_kind
	free_views_changed(src)

/// Slides its picture over time from tile from to the one it stands on, carrying on from a slide that hasn't ended.
/obj/structure/titan/proc/slide_from(turf/from, time)
	if (!isturf(from) || !isturf(loc) || from == loc || from.z != z)
		return
	var/dx = (x - from.x) * 32
	var/dy = (y - from.y) * 32
	var/lag_x = -dx
	var/lag_y = -dy
	var/list/last = slide
	if (last)
		var/left = 1 - slide_elapsed(last[3], last[4]) / last[5]
		if (left > 0)
			lag_x += last[1] * left
			lag_y += last[2] * left
	slide = list(lag_x, lag_y, world.time, world.timeofday, time)
	tile_slide_draw(src, dx, dy, lag_x, lag_y, time)
	for (var/name in given_off)
		var/atom/movable/thing = given_off[name]
		if (QDELETED(thing))
			given_off -= name
			continue
		thing.forceMove(loc)
		tile_slide_draw(thing, dx, dy, lag_x, lag_y, time)
	if (pilot)
		pilot.glide_seen(slide)

/// Draws a step it has taken from tile from.
/obj/structure/titan/proc/step_drawn(turf/from)
	var/time = move_delay + TITAN_SLIDE_BUFFER * world.tick_lag
	look_as("walk", time + 1)
	slide_from(from, time)

/// Draws a dash it has made from tile from.
/obj/structure/titan/proc/dash_drawn(turf/from)
	if (from == loc)
		return
	new /obj/effect/frontier/dust(from)
	look_as("dash", TITAN_DASH_TIME + 1)
	slide_from(from, TITAN_DASH_TIME)

/// Draws it settling on one knee with its cockpit open, as it lands and as its pilot climbs in or out.
/obj/structure/titan/proc/kneel_drawn()
	look_as("kneel", TITAN_KNEEL_TIME)

/// Hangs an effect of this type on it for time tenths of a second, or until it is gone when time is 0.
/obj/structure/titan/proc/give_off(kind, time = 0)
	if (!isturf(loc))
		return
	var/obj/effect/frontier/thing = given_off?["[kind]"]
	if (QDELETED(thing))
		thing = new kind(loc)
		LAZYSET(given_off, "[kind]", thing)
	if (time)
		thing.last_for(time)

/// Takes all that hangs on it away.
/obj/structure/titan/proc/give_nothing_off()
	for (var/name in given_off)
		var/atom/movable/thing = given_off[name]
		if (!QDELETED(thing))
			qdel(thing)
	given_off = null

/// Draws its reactor letting go.
/obj/structure/titan/proc/blast_drawn()
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/datum/effect/system/explosion/E = new
	E.set_up(T)
	E.start(FALSE)
	new /obj/effect/frontier/dust(T)
	new /obj/effect/frontier/ground/scorch(T)

/// Sends the ring of its core out over the ground.
/obj/structure/titan/proc/core_drawn()
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/obj/effect/frontier/ground/wave/W = new(T)
	W.color = chassis_kind == "stryder" ? "#8fdcf0" : (chassis_kind == "ogre" ? "#f09a5c" : "#f4c878")
	look_as("fire", 6)

// ---- What machines of the Frontier give off ----

/// Something that is only seen: nobody can touch it, and it goes by itself.
/obj/effect/frontier
	name = ""
	icon = 'icons/effects/frontier_large.dmi'
	anchored = TRUE
	mouse_opacity = FALSE
	should_save = FALSE
	layer = MOB_LAYER + 0.3
	pixel_w = -72
	pixel_z = -36
	animate_movement = NO_STEPS
	/// How many pixels up its picture the middle of its tile is.
	var/foot = 52
	/// Tenths of a second it stays, or 0 when whatever made it takes it away.
	var/lasts = 0
	/// Whether it gives its own light, and keeps its colour in the dark.
	var/glows = FALSE
	/// What is seen where it was once it is gone, or null.
	var/ends_in = null

/obj/effect/frontier/New()
	..()
	if (lasts)
		last_for(lasts)
	if (isturf(loc) && tilt_own_model())
		free_views_show(src) // at once: many are gone before the next look round

/obj/effect/frontier/Destroy()
	if (ends_in && isturf(loc))
		new ends_in(loc)
	return ..()

/// Takes it away after time tenths of a second.
/obj/effect/frontier/proc/last_for(time)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(qdel), src), time, TIMER_UNIQUE | TIMER_OVERRIDE)

/obj/effect/frontier/tilt_own_model()
	return list(icon, "=", null, foot)

/obj/effect/frontier/tilt_model_hung()
	return list(initial(pixel_w), initial(pixel_z))

/obj/effect/frontier/dome
	icon_state = "dome"
	glows = TRUE

/obj/effect/frontier/smoke
	icon_state = "smoke"
	lasts = 60

/obj/effect/frontier/burning
	icon_state = "burning"

/obj/effect/frontier/dust
	icon_state = "dust"
	lasts = 8

/// What lies on the ground, and turns and shortens with it.
/obj/effect/frontier/ground
	icon = 'icons/effects/frontier_ground.dmi'
	layer = TURF_LAYER + 0.45
	pixel_w = 0
	pixel_z = 0
	pixel_x = -32
	pixel_y = -32

/obj/effect/frontier/ground/tilt_own_model()
	return null

/obj/effect/frontier/ground/tilt_model_hung()
	return null

/obj/effect/frontier/ground/scorch
	icon_state = "scorch"
	lasts = 600

/obj/effect/frontier/ground/scorch/New()
	..()
	animate(src, alpha = 255, time = 500)
	animate(alpha = 0, time = 100)

/obj/effect/frontier/ground/wave
	icon_state = "wave"
	lasts = 10
	glows = TRUE
	/// How many times as big as its picture it is.
	var/size = 3.4

/obj/effect/frontier/ground/wave/New()
	..()
	transform = matrix() * size

/obj/effect/frontier/ground/wave/arc
	color = "#8fdcf0"
	size = 2.1

/obj/effect/frontier/ground/ping
	icon_state = "ping"
	lasts = 10

/obj/effect/frontier/ground/ping/New()
	..()
	transform = matrix() * 5

// ---- The drop from orbit ----

/// A Titan on its way down, before it is there.
/obj/effect/frontier/falling
	icon = 'icons/obj/frontier/titan_atlas.dmi'
	icon_state = "atlas-fall"
	pixel_w = -40
	pixel_z = -18
	foot = 34
	lasts = TITAN_FALL_TIME + 5

/obj/effect/frontier/falling/stryder
	icon = 'icons/obj/frontier/titan_stryder.dmi'
	icon_state = "stryder-fall"

/obj/effect/frontier/falling/ogre
	icon = 'icons/obj/frontier/titan_ogre.dmi'
	icon_state = "ogre-fall"

/obj/effect/frontier/falling/view_overhead()
	return TRUE

/obj/effect/frontier/falling/New()
	..()
	var/rest = pixel_z
	pixel_z = rest + TITAN_FALL_HEIGHT
	animate(src, pixel_z = rest, time = TITAN_FALL_TIME, easing = SINE_EASING | EASE_OUT)

/// Shows the Titan this beacon calls coming down, to land as it arrives in delay tenths of a second.
/obj/effect/titanfall_beacon/proc/fall_in(delay)
	addtimer(CALLBACK(src, PROC_REF(fall_drawn)), max(0, delay - TITAN_FALL_TIME))

/obj/effect/titanfall_beacon/proc/fall_drawn()
	var/turf/T = get_turf(src)
	if (!T)
		return
	switch (chassis_kind)
		if ("stryder")
			new /obj/effect/frontier/falling/stryder(T)
		if ("ogre")
			new /obj/effect/frontier/falling/ogre(T)
		else
			new /obj/effect/frontier/falling(T)

/// Draws it hitting the ground, in place of the picture that fell.
/obj/structure/titan/proc/landing_drawn()
	for (var/obj/effect/frontier/falling/F in loc) // any storey: the fall ends on this tile
		qdel(F)
	new /obj/effect/frontier/dust(loc)
	new /obj/effect/frontier/ground/scorch(loc)
	kneel_drawn()

#undef TITAN_DASH_TIME
#undef TITAN_KNEEL_TIME
#undef TITAN_FALL_TIME
#undef TITAN_FALL_HEIGHT
#undef TITAN_SLIDE_BUFFER
