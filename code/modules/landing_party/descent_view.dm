// What a crew sees on the way down (docs/landing-party.md, "What the crew see").
//
// Everything is on their screens, on DESCENT_PLANE, over the map:
//   the ground      a picture of the whole map from above (tests/sprites/create_descent_ground.py), scaled for the height and squashed
//                   as the Tilted View squashes it, with the point under the lander always at the same place
//   the shadow      at that point, as large as the lander, so the gap between the two is the height
//   the lander      leaning as it is flown, with its flame as long as the engine is hard at work
//   the dust        under the flame, close to the ground
// Between DESCENT_FADE_FROM and DESCENT_FADE_TO metres up the picture fades. Under it lies the real map, seen from where the craft is
// (descent.dm, follow()), at the same scale. Dust covers the moment in which the real Kettle takes the place of the drawn one.

/// Pixels of the ground's picture a tile is wide, and tiles of made-up ground round the map in it (create_descent_ground.py).
#define DESCENT_TILE 4
#define DESCENT_PAD 48
/// Pixels of that picture a level of height raises the ground.
#define DESCENT_RISE (TILT_HILL / TILT_SQUASH * DESCENT_TILE / 32)
#define DESCENT_GROUND 'icons/landing/landing_party_ground.dmi'
#define DESCENT_FX 'icons/landing/descent_fx.dmi'
/// Up to this many metres the ground is as large as on the map.
#define DESCENT_NEAR 40
/// How fast it shrinks above that: at DESCENT_NEAR plus this many metres it is half as large.
#define DESCENT_SHRINK 60
#define DESCENT_FADE_FROM 40
#define DESCENT_FADE_TO 30
/// Metres over which the dust in the air thins out, down to DESCENT_NEAR.
#define DESCENT_CLEAR 260
/// Pixels between the lander and its shadow when it is high up, and the height at which it is half of that.
#define DESCENT_GAP 170
#define DESCENT_GAP_HALF 6.8
/// The part of the gap that lies under the middle of the screen.
#define DESCENT_GAP_LOW 0.65
#define DESCENT_DUST_FROM 18
#define DESCENT_CRAFT_FOOT 40
#define DESCENT_SOUND 781

/// Returns the pixels a metre of ground takes on the screen from height metres up.
/proc/descent_scale(height)
	return 32 * DESCENT_SHRINK / (DESCENT_SHRINK + max(0, height - DESCENT_NEAR))

/// Returns the pixels between the lander and its shadow at height metres up.
/proc/descent_gap(height)
	return DESCENT_GAP * height / (height + DESCENT_GAP_HALF)

/// Returns how many pixels under the middle of the screen the point under the lander is, at height metres up.
/proc/descent_ground_drop(height)
	return DESCENT_GAP_LOW * descent_gap(height)

/obj/screen/descent
	name = ""
	icon = DESCENT_FX
	plane = DESCENT_PLANE
	mouse_opacity = 0
	screen_loc = "CENTER,CENTER"
	should_save = FALSE

/obj/screen/descent/New()
	return

/obj/screen/descent/ground
	name = "the ground"
	icon = DESCENT_GROUND
	icon_state = ""
	layer = 2
	mouse_opacity = 1

/// A click on the ground marks it as the place to land.
/obj/screen/descent/ground/Click(location, control, params)
	var/obj/structure/descent_craft/C = usr?.loc
	if (!istype(C))
		return
	var/list/P = params2list(params)
	var/x = text2num(P["icon-x"]) / DESCENT_TILE - DESCENT_PAD
	var/y = text2num(P["icon-y"]) / DESCENT_TILE - DESCENT_PAD
	// The picture shows high ground further up: the tile whose raised middle is nearest to the click.
	var/best = null
	var/nearest = INFINITY
	for (var/down in 0 to 12)
		var/turf/T = locate(clamp(CEILING(x, 1), 1, world.maxx), clamp(CEILING(y, 1) - down, 1, world.maxy), C.z)
		var/off = abs(T.y - 0.5 + terrain_height_at(T) * DESCENT_RISE / DESCENT_TILE - y)
		if (off < nearest)
			nearest = off
			best = T
	C.mark_place(best, usr)

/datum/descent_view
	var/obj/structure/descent_craft/craft // holder
	var/mob/living/human/watcher // holder
	var/client/owner // holder
	var/obj/screen/descent/haze // owned
	var/obj/screen/descent/ground/ground // owned
	var/obj/screen/descent/ring // owned
	var/obj/screen/descent/shadow // owned
	var/obj/screen/descent/dust // owned
	var/obj/screen/descent/plume // owned
	var/obj/screen/descent/lander // owned
	/// The height of the ground under the lander, evened out so that the picture doesn't jump from tile to tile.
	var/level = null
	/// How far up and down the flame flickers now.
	var/flicker = 0
	/// Panels and buttons (descent_stations.dm).
	var/list/panel = list()
	/// Currently displayed panel subset for diff-based screen updates.
	var/list/last_shown = list()
	/// Last tile coordinates drawn on the callers' slope chart.
	var/last_chart_x = -1
	var/last_chart_y = -1
	/// Cached nearby feature note for the callers' ground chart (keyed per 8-tile cell).
	var/last_feature_cell = null
	var/last_feature_note = ""
	var/tab = "height"
	var/loudness = 0

/datum/descent_view/New(obj/structure/descent_craft/C, mob/living/human/H)
	if (!C || !H?.client)
		return
	craft = C
	watcher = H
	owner = H.client
	owner.tilt_view(TRUE)
	owner.free_view?.turn_to(0)
	haze = part("haze", 1, 'icons/landing/descent_fx.dmi')
	haze.color = "#8a5f46"
	haze.transform = matrix(14, 0, 0, 0, 14, 0)
	haze.mouse_opacity = 1
	ground = new
	owner.screen += ground
	ring = part("mark", 3)
	shadow = part("shadow", 4)
	dust = part("dust", 5)
	plume = part("plume", 6)
	lander = part(craft.legs ? "down" : "up", 7, 'icons/landing/descent_craft.dmi')
	make_panels()
	show(0)

/datum/descent_view/Destroy()
	hide()
	last_shown = null
	pages = null
	parts = null
	craft = null
	watcher = null
	owner = null
	return ..()

/// Returns a new picture on the watcher's screen.
/datum/descent_view/proc/part(state, layer, icon = DESCENT_FX)
	var/obj/screen/descent/S = new
	S.icon = icon
	S.icon_state = state
	S.layer = layer
	owner.screen += S
	return S

/// Returns everything it drew for the scene, without the panels.
/datum/descent_view/proc/scene()
	. = list(haze, ground, ring, shadow, dust, plume, lander)
	. -= null

/// Takes everything off the screen.
/datum/descent_view/proc/hide()
	owner?.screen -= scene() + panel
	owner << sound(null, channel = DESCENT_SOUND)
	QDEL_NULL(haze)
	QDEL_NULL(ground)
	QDEL_NULL(ring)
	QDEL_NULL(shadow)
	QDEL_NULL(dust)
	QDEL_NULL(plume)
	QDEL_NULL(lander)
	for (var/obj/screen/S in panel)
		qdel(S)
	panel = list()
	last_shown = list()
	last_chart_x = -1
	last_chart_y = -1

/// Moves S to matrix M in time deciseconds.
/datum/descent_view/proc/glide(obj/screen/S, matrix/M, time, alpha = 255)
	if (time)
		animate(S, transform = M, alpha = alpha, time = time)
	else
		S.transform = M
		S.alpha = alpha

/// Returns where on the ground's picture the point (x, y) of the map at this level lies, from the picture's middle.
/datum/descent_view/proc/on_picture(x, y, level)
	var/half_x = (world.maxx / 2 + DESCENT_PAD) * DESCENT_TILE
	var/half_y = (world.maxy / 2 + DESCENT_PAD) * DESCENT_TILE
	return list((x - 0.5 + DESCENT_PAD) * DESCENT_TILE - half_x, (y - 0.5 + DESCENT_PAD) * DESCENT_TILE + level * DESCENT_RISE - half_y)

/// Draws the scene as the lander is now, reaching it in time deciseconds.
/datum/descent_view/proc/show(time)
	if (!owner || !ground)
		return
	var/height = craft.height
	var/scale = descent_scale(height)
	var/squash = TILT_SQUASH
	var/gap = descent_gap(height)
	var/low = -descent_ground_drop(height)
	var/under = terrain_height_at(craft.ground_turf())
	level = isnull(level) ? under : level + (under - level) * 0.2
	// The ground: its picture is far larger than a tile, and is laid out from its own middle.
	var/k = scale / DESCENT_TILE
	var/list/here = on_picture(craft.ground_x, craft.ground_y, level)
	var/off_x = 16 - (world.maxx / 2 + DESCENT_PAD) * DESCENT_TILE
	var/off_y = 16 - (world.maxy / 2 + DESCENT_PAD) * DESCENT_TILE
	var/seen = 255 * clamp((height - DESCENT_FADE_TO) / (DESCENT_FADE_FROM - DESCENT_FADE_TO), 0, 1)
	// Sunlit dust hangs between them and the ground. Further down its own, darker colours show.
	var/deep = 1 - clamp((height - DESCENT_NEAR) / DESCENT_CLEAR, 0, 1)
	var/tint = rgb(255 - deep * 138, 255 - deep * 144, 255 - deep * 175)
	glide(ground, matrix(k, 0, off_x - k * here[1], 0, k * squash, off_y + low - k * squash * here[2]), time, seen)
	ground.mouse_opacity = seen > 0
	if (time)
		animate(ground, color = tint, time = time, flags = ANIMATION_PARALLEL)
		animate(haze, alpha = seen, time = time)
	else
		ground.color = tint
		haze.alpha = seen
	// Its shadow, five tiles across, and the callers' mark.
	var/across = max(0.22, scale * 5 / 128)
	glide(shadow, matrix(across, 0, -48, 0, across * squash, low - 48), time, clamp(190 - height * 0.1, 140, 190))
	if (craft.marked)
		var/list/there = on_picture(craft.marked[1], craft.marked[2], terrain_height_at(locate(craft.marked[1], craft.marked[2], craft.z)))
		var/large = max(0.25, scale * 6 / 128)
		glide(ring, matrix(large, 0, k * (there[1] - here[1]) - 48, 0, large * squash, low + k * squash * (there[2] - here[2]) - 48), time, 235)
	else
		ring.alpha = 0
	// The lander: its feet are the point it is placed by, and it leans about its middle.
	lander.icon_state = craft.legs ? "down" : "up"
	var/size = descent_craft_size(height)
	var/up = low + gap
	var/matrix/M = matrix(size, 0, 0, 0, size, 0)
	M.Turn(craft.lean_x * 0.8)
	M.Translate(-48, 16 - 60 + (60 - DESCENT_CRAFT_FOOT) * size + up)
	glide(lander, M, time)
	flicker = rand(-6, 6) / 100
	var/work = craft.thrust / 9
	var/matrix/F = matrix(size * (0.9 + work * 0.5), 0, 0, 0, size * (work * 1.9 + flicker * min(1, work * 4)), 0)
	F.Translate(0, -14 * size)
	F.Turn(craft.lean_x * 0.8)
	F.Translate(-48, -48 + (60 - DESCENT_CRAFT_FOOT) * size + up)
	glide(plume, F, time, craft.thrust > 0.3 ? 255 : 0)
	// Dust, blown out from under the flame.
	var/blown = clamp(1 - height / DESCENT_DUST_FROM, 0, 1) * min(1, craft.thrust / 3)
	var/cloud = 1.6 + blown * 3.4
	glide(dust, matrix(cloud, 0, -48, 0, cloud * squash, low - 48), time, blown * 210)
	engine_sound()
	fit_panels()
	show_panels()

/// Returns how much larger than its picture the lander is drawn: at the ground it is as large as the landed one.
/proc/descent_craft_size(height)
	return 1 + DESCENT_SHRINK / (DESCENT_SHRINK + max(0, height - DESCENT_NEAR))

/// Has the engine sound as hard as it works.
/datum/descent_view/proc/engine_sound()
	var/wanted = craft.phase == DESCENT_FLYING ? round(12 + craft.thrust * 5, 4) : 0
	if (wanted == loudness || !owner)
		return
	var/sound/S = sound('sound/machines/atomic_turbine_exterior_loop.ogg', repeat = TRUE, wait = FALSE, channel = DESCENT_SOUND, volume = wanted)
	if (loudness)
		S.status = SOUND_UPDATE
	loudness = wanted
	owner << S

/// Fills the screen with dust as the lander touches the ground.
/datum/descent_view/proc/cover()
	if (!owner || !haze)
		return
	owner << sound(null, channel = DESCENT_SOUND)
	owner << sound(craft.landed_as >= DESCENT_HARD ? 'sound/effects/bang.ogg' : 'sound/effects/clang.ogg', volume = craft.landed_as >= DESCENT_HARD ? 70 : 35)
	haze.layer = 10
	haze.color = "#7d563f"
	animate(haze, alpha = 255, time = 8)
	animate(dust, transform = matrix(9, 0, -48, 0, 9, -48), alpha = 255, time = 5)
	animate(plume, alpha = 0, time = 2)

/// Lets the dust settle over the landed Kettle, and says how the landing went.
/datum/descent_view/proc/lift(grade)
	owner?.screen -= panel
	for (var/obj/screen/S in scene())
		if (S != haze)
			animate(S)
			S.alpha = 0
	if (haze)
		haze.mouse_opacity = 0
		animate(haze, alpha = 255, time = 4)
		animate(alpha = 0, time = 25, easing = SINE_EASING)
	if (watcher)
		to_chat(watcher, "<font size=3>[descent_verdict(grade)]</font>")
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(qdel), src), 32)

/// Returns what a landing of this grade is called and what it did.
/proc/descent_verdict(grade)
	switch (grade)
		if (DESCENT_SOFT) return SPAN_NOTICE("Soft landing: the Kettle stands level.")
		if (DESCENT_FIRM) return SPAN_NOTICE("Firm landing: the Kettle is sound.")
		if (DESCENT_HARD) return SPAN_WARNING("Hard landing. A leg has buckled and your cargo lies strewn about.")
	return SPAN_DANGER("The Kettle has crashed. Its hull is holed and leaking: put your helmets on and find the hull patch kits.")

#undef DESCENT_TILE
#undef DESCENT_PAD
#undef DESCENT_RISE
#undef DESCENT_GROUND
#undef DESCENT_FX
#undef DESCENT_NEAR
#undef DESCENT_SHRINK
#undef DESCENT_FADE_FROM
#undef DESCENT_FADE_TO
#undef DESCENT_CLEAR
#undef DESCENT_GAP
#undef DESCENT_GAP_HALF
#undef DESCENT_GAP_LOW
#undef DESCENT_DUST_FROM
#undef DESCENT_CRAFT_FOOT
#undef DESCENT_SOUND
