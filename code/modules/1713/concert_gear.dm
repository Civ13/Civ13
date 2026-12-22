// Concert gear: speakers, stage lights, truss, video screen, DJ decks and the
// desks that run a show.
//
// Everything that moves or changes colour takes its time from one number, the
// beat (tenths of a second), so a slow or fast song needs one setting and a
// scene can be run at any speed. A lighting desk sets the beat and the look of
// every light in its reach.
//
// Lights never flash. Every look is made of sweeps and fades that last at least
// CONCERT_FADE_BEATS beats, a lamp that is on never falls under
// CONCERT_DIMMEST, and the beat can't be set under CONCERT_BEAT_MIN. Keep it so
// when adding a look: quick changes of light can bring on migraines and fits.
//
// Sprites: tests/sprites/create_concert.py.

/// Tenths of a second in a beat when no desk sets one: 140 beats a minute.
#define CONCERT_BEAT 4.286
/// The shortest beat a desk takes: 200 beats a minute.
#define CONCERT_BEAT_MIN 3
/// Fewest beats any sweep or fade lasts.
#define CONCERT_FADE_BEATS 8
/// The faintest a lit lamp's beam gets, as a share of its brightest.
#define CONCERT_DIMMEST 0.55
/// Tiles from a lighting desk within which it runs the lights.
#define CONCERT_DESK_REACH 24
/// Half of the 320 pixel light pictures, less half a tile: puts their middle on the tile.
#define CONCERT_LIGHT_OFFSET -144

#define CONCERT_LOOK_STILL "Hold still"
#define CONCERT_LOOK_SWEEP "Slow sweep"
#define CONCERT_LOOK_WASH "Colour wash"
#define CONCERT_LOOK_BOTH "Sweep and wash"

/// The light of a stage lamp: this turns, and the picture in it changes colour.
/obj/effect/concert_beam
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	plane = CONCERT_LIGHT_PLANE
	appearance_flags = PIXEL_SCALE
	var/obj/effect/concert_glow/glow = null

/obj/effect/concert_beam/New(loc, state, x_shift, y_shift)
	..(null)
	glow = new(null)
	glow.icon_state = state
	vis_contents += glow
	pixel_x = x_shift
	pixel_y = y_shift

/obj/effect/concert_beam/Destroy()
	vis_contents.Cut()
	QDEL_NULL(glow)
	return ..()

/obj/effect/concert_glow
	icon = 'icons/effects/concert_light.dmi'
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	blend_mode = BLEND_ADD
	pixel_x = CONCERT_LIGHT_OFFSET
	pixel_y = CONCERT_LIGHT_OFFSET
	vis_flags = VIS_INHERIT_PLANE
	appearance_flags = RESET_COLOR | PIXEL_SCALE

/obj/structure/concert
	name = "stage gear"
	icon = 'icons/obj/concert.dmi'
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

// ---- sound -------------------------------------------------------------------

/obj/structure/concert/sub
	name = "subwoofer"
	desc = "A heavy cabinet with one large speaker for the low notes."
	icon_state = "sub"

/obj/structure/concert/wedge
	name = "stage monitor"
	desc = "A wedge-shaped speaker that lets the people on stage hear themselves."
	icon_state = "wedge"
	density = FALSE

/obj/structure/concert/tower
	name = "speaker tower"
	desc = "Two speaker cabinets on top of a subwoofer."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "tower"

/obj/structure/concert/line_array
	name = "hanging speakers"
	desc = "Six slim speaker cabinets hung in a line, tilted towards the crowd."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "line_array"
	density = FALSE
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/structure/concert/amp_rack
	name = "amplifier rack"
	desc = "A tall case of amplifiers that drives the big speakers."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "amp_rack_on"

/obj/structure/concert/decks
	name = "DJ decks"
	desc = "Two turntables with a mixer between them on a draped table."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "dj_decks_on"
	bound_width = 64

/obj/structure/concert/sound_desk
	name = "sound desk"
	desc = "A mixing desk with a row of sliders for every microphone and instrument."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "sound_desk_on"
	bound_width = 64

// ---- staging -----------------------------------------------------------------

/obj/structure/concert/truss
	name = "lighting truss"
	desc = "Black aluminium framework that lamps and speakers hang from."
	icon_state = "truss"
	density = FALSE
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/structure/concert/truss/vertical
	icon_state = "truss_v"

/obj/structure/concert/truss/corner
	icon_state = "truss_corner"

/obj/structure/concert/truss_leg
	name = "truss tower"
	desc = "An upright of black aluminium framework that holds up a lighting truss."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "truss_leg"

/obj/structure/concert/flight_case
	name = "flight case"
	desc = "A padded case with steel corners for moving stage gear."
	icon_state = "flight_case"

/obj/structure/concert/hazer
	name = "haze machine"
	desc = "Fills a hall with thin haze so that beams of light show."
	icon_state = "hazer_on"
	density = FALSE

/obj/structure/concert/confetti
	name = "confetti cannon"
	desc = "A short tube on a stand that throws paper over a crowd."
	icon_state = "confetti"

/obj/structure/concert/mirror_ball
	name = "mirror ball"
	desc = "A ball covered in small mirrors, hung from the ceiling."
	icon_state = "mirror_ball"
	density = FALSE
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/covers/stage_deck
	name = "stage deck"
	desc = "Matt black boards that don't throw light back."
	icon = 'icons/obj/concert.dmi'
	icon_state = "stage_deck"
	material = "Wood"
	passable = TRUE
	not_movable = TRUE
	amount = 0
	layer = 1.99

/obj/covers/stage_deck/lip
	name = "stage edge"
	desc = "The front of the stage, with a black cloth down to the floor."
	icon_state = "stage_lip"

/obj/covers/dance_floor
	name = "dance floor"
	desc = "A smooth, dark floor made for dancing."
	icon = 'icons/obj/concert.dmi'
	icon_state = "dance_floor"
	material = "Stone"
	passable = TRUE
	not_movable = TRUE
	amount = 0
	layer = 1.99

/// Short, plain carpet. It has no pattern on purpose: a woven lattice is hard on some eyes.
/obj/covers/club_carpet
	name = "charcoal carpet"
	desc = "Short, hard-wearing carpet in one plain colour."
	icon = 'icons/obj/concert.dmi'
	icon_state = "club_carpet"
	color = "#3E3E48"
	material = "Cloth"
	passable = TRUE
	not_movable = TRUE
	amount = 0
	layer = 1.99

/obj/covers/club_carpet/plum
	name = "plum carpet"
	color = "#4E3A66"

/obj/covers/club_carpet/navy
	name = "navy carpet"
	color = "#33436B"

/obj/covers/club_carpet/wine
	name = "wine carpet"
	color = "#63343F"

/obj/covers/club_carpet/umber
	name = "brown carpet"
	color = "#4A3A33"

/obj/covers/club_carpet/teal
	name = "teal carpet"
	color = "#2F565C"

/obj/structure/concert/barrier
	name = "stage barrier"
	desc = "A steel barrier with a solid front and a padded top, for a crowd to lean on."
	icon_state = "crowd_barrier"

/// The front of a gallery. It is one plain panel: glass panes with a glint each, or bars, make stripes along a whole hall.
/obj/structure/railing/built/gallery_front
	name = "gallery front"
	desc = "A solid, waist-high panel with a steel rail on top along the edge of a gallery."
	icon = 'icons/obj/concert.dmi'
	icon_state = "gallery_front"
	railing_style = "gallery_front"
	railing_post_width = 4
	material_name = "steel"
	health = 300
	maxhealth = 300
	flammable = FALSE

/obj/structure/concert/cable_ramp
	name = "cable ramp"
	desc = "A low rubber ramp that covers cables so that nobody trips on them."
	icon_state = "cable_ramp"
	density = FALSE
	layer = 2.1

// ---- light -------------------------------------------------------------------

/obj/structure/concert/light
	name = "stage light"
	desc = "A stage light. A lighting desk nearby can run it."
	density = FALSE
	/// TRUE while it is lit; the picture is icon_state with "_on" added.
	var/on = FALSE
	var/base_state = "par"
	/// The state of concert_light.dmi it throws.
	var/throws = "pool"
	/// Where the light leaves the lamp, in pixels from the middle of the tile.
	var/lamp_x = 0
	var/lamp_y = 0
	/// Degrees the beam rests at, turned clockwise from straight down, and swings to either side.
	var/rest_angle = 0
	var/swing = 0
	/// How far through its sweep and wash it starts, 0 to 1, so that lamps in a row don't move alike.
	var/head_start = 0
	/// The colours it fades through.
	var/list/colours = null
	/// Light it gives the room.
	var/lit_range = 4
	var/lit_power = 0.8
	var/look = CONCERT_LOOK_BOTH
	/// Tenths of a second in a beat.
	var/beat = CONCERT_BEAT
	var/tmp/obj/effect/concert_beam/beam = null
	/// Raised with each cue, so that only the newest one starts its loops.
	var/tmp/cue_run = 0

/obj/structure/concert/light/New()
	..()
	if (on)
		switch_on()
	else
		update_icon()

/obj/structure/concert/light/after_load()
	..()
	if (on)
		switch_on()

/obj/structure/concert/light/persistence_runtime_var(key)
	return key == "beam" || key == "cue_run" || ..()

/obj/structure/concert/light/Destroy()
	drop_beam()
	return ..()

/obj/structure/concert/light/update_icon()
	icon_state = on ? "[base_state]_on" : base_state

/// Returns the colours this light fades through.
/obj/structure/concert/light/proc/palette()
	return length(colours) ? colours : list("#6A5CFF", "#22A6C8", "#C64B9A")

/// Returns the length of a sweep or fade of this many beats, never shorter than the rule at the top allows.
/obj/structure/concert/light/proc/slow(beats)
	return max(beats, CONCERT_FADE_BEATS) * max(beat, CONCERT_BEAT_MIN)

/obj/structure/concert/light/proc/drop_beam()
	if (beam)
		vis_contents -= beam
		QDEL_NULL(beam)

/// Lights the lamp, coming up over eight beats.
/obj/structure/concert/light/proc/switch_on()
	on = TRUE
	update_icon()
	drop_beam()
	var/list/fade = palette()
	beam = new(null, throws, lamp_x, lamp_y)
	vis_contents += beam
	beam.alpha = 0
	beam.transform = turn(matrix(), rest_angle + start_angle())
	beam.glow.color = fade[first_colour()]
	beam.glow.alpha = 255 * CONCERT_DIMMEST
	animate(beam, alpha = 255, time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)
	set_light(lit_range, lit_power, blend_colours(fade))
	begin_loops()

/// Puts the lamp out, going down over eight beats.
/obj/structure/concert/light/proc/switch_off()
	on = FALSE
	cue_run++
	update_icon()
	set_light(0)
	if (beam)
		animate(beam, alpha = 0, time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)

/// Returns the middle of a list of colours, for the light on the floor and walls.
/obj/structure/concert/light/proc/blend_colours(list/L)
	var/r = 0
	var/g = 0
	var/b = 0
	for (var/c in L)
		r += hex2num(copytext(c, 2, 4))
		g += hex2num(copytext(c, 4, 6))
		b += hex2num(copytext(c, 6, 8))
	return rgb(r / L.len, g / L.len, b / L.len)

/// Returns the angle from its rest that its sweep starts at.
/obj/structure/concert/light/proc/start_angle()
	return swing && (look == CONCERT_LOOK_SWEEP || look == CONCERT_LOOK_BOTH) ? sin(head_start * 360) * swing : 0

/// Returns the place in the palette that its wash starts at.
/obj/structure/concert/light/proc/first_colour()
	return 1 + round(head_start * length(palette())) % length(palette())

/// Moves the lamp to where its look starts over eight beats, so that a new cue never jumps, then begins the look.
/obj/structure/concert/light/proc/run_look()
	if (!beam)
		return
	var/list/fade = palette()
	var/time = slow(CONCERT_FADE_BEATS)
	animate(beam, transform = turn(matrix(), rest_angle + start_angle()), alpha = 255, time = time, easing = SINE_EASING)
	animate(beam.glow, color = fade[first_colour()], alpha = 255 * CONCERT_DIMMEST, time = time, easing = SINE_EASING)
	addtimer(CALLBACK(src, PROC_REF(begin_loops), ++cue_run), time)

/// Starts the endless sweep and wash of its look from where the lamp stands now. A run that a later cue overtook does nothing.
/obj/structure/concert/light/proc/begin_loops(run = cue_run)
	if (!beam || !on || run != cue_run)
		return
	var/list/fade = palette()
	if (swing && (look == CONCERT_LOOK_SWEEP || look == CONCERT_LOOK_BOTH))
		// Out to one side, across to the other, back to where it began.
		var/start = start_angle()
		var/way = head_start < 0.25 || head_start >= 0.75 ? 1 : -1
		animate(beam, transform = turn(matrix(), rest_angle + swing * way), time = slow(8 * abs(way - start / swing)), easing = SINE_EASING, loop = -1, flags = ANIMATION_PARALLEL)
		animate(transform = turn(matrix(), rest_angle - swing * way), time = slow(16), easing = SINE_EASING)
		animate(transform = turn(matrix(), rest_angle + start), time = slow(8 * abs(way + start / swing)), easing = SINE_EASING)
	var/obj/effect/concert_glow/glow = beam.glow
	if (fade.len < 2 || (look != CONCERT_LOOK_WASH && look != CONCERT_LOOK_BOTH))
		animate(glow, alpha = 255, time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)
		return
	// From colour to colour, brightest halfway through each. It ends as it starts, so the loop has no seam.
	var/first = first_colour()
	for (var/i = 1 to fade.len)
		var/from = fade[(first + i - 2) % fade.len + 1]
		var/onto = fade[(first + i - 1) % fade.len + 1]
		var/halfway = blend_colours(list(from, onto))
		if (i == 1)
			animate(glow, color = halfway, alpha = 255, time = slow(8), easing = SINE_EASING, loop = -1)
		else
			animate(color = halfway, alpha = 255, time = slow(8), easing = SINE_EASING)
		animate(color = onto, alpha = 255 * CONCERT_DIMMEST, time = slow(8), easing = SINE_EASING)

/// Sets the beat and look, as a lighting desk does.
/obj/structure/concert/light/proc/take_cue(new_look, new_beat)
	look = new_look
	beat = max(new_beat, CONCERT_BEAT_MIN)
	if (on)
		run_look()

/obj/structure/concert/light/attack_hand(mob/living/human/H)
	if (!istype(H) || H.incapacitated())
		return
	if (on)
		switch_off()
	else
		switch_on()
	to_chat(H, SPAN_NOTICE("You switch \the [src] [on ? "on" : "off"]."))

/obj/structure/concert/light/par
	name = "floor light"
	desc = "A round stage light on a low bracket. It washes the wall or the people in front of it with colour."
	icon_state = "par"
	lamp_y = 10

/obj/structure/concert/light/mover
	name = "moving light"
	desc = "A lamp in a turning yoke, hung from a truss. It sweeps a soft beam slowly over the crowd."
	icon_state = "mover"
	base_state = "mover"
	throws = "beam"
	lamp_y = -4
	swing = 26
	lit_range = 6
	lit_power = 0.8
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/structure/concert/light/stand
	name = "light stand"
	desc = "Two stage lights on a tall stand."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "light_stand"
	base_state = "light_stand"
	density = TRUE
	lamp_y = 27

/obj/structure/concert/light/follow_spot
	name = "follow spot"
	desc = "A strong lamp on a stand, aimed by hand at whoever is on stage."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "follow_spot"
	base_state = "follow_spot"
	throws = "beam"
	density = TRUE
	lamp_y = 20
	colours = list("#FFE9C4")

/// The steady lamp of a bar, lounge or back room. It has no beam, so a desk's cues leave it alone.
/obj/structure/concert/light/house
	name = "house light"
	desc = "A soft, warm lamp hung from the ceiling. It stays on through the show, so that people can find the bar."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "electric_pendant"
	base_state = "electric_pendant"
	throws = null
	lit_range = 6
	lit_power = 0.7
	colours = list("#FFD9AE")
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA

/obj/structure/concert/light/house/switch_on()
	on = TRUE
	update_icon()
	set_light(lit_range, lit_power, blend_colours(palette()))

/obj/structure/concert/light/screen
	name = "video screen"
	desc = "A panel of a large video screen. It fades from one colour to the next."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "screen_m"
	base_state = "screen_m"
	density = TRUE
	throws = null
	lit_range = 3
	lit_power = 0.7

/obj/structure/concert/light/screen/left
	icon_state = "screen_l"
	base_state = "screen_l"

/obj/structure/concert/light/screen/right
	icon_state = "screen_r"
	base_state = "screen_r"

// A screen is its own lamp: the panel's picture is tinted, coming up from near black.
/obj/structure/concert/light/screen/switch_on()
	on = TRUE
	color = "#202024"
	update_icon()
	set_light(lit_range, lit_power, blend_colours(palette()))
	run_look()

/obj/structure/concert/light/screen/switch_off()
	on = FALSE
	set_light(0)
	animate(src, color = "#202024", time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)
	addtimer(CALLBACK(src, PROC_REF(go_dark), ++cue_run), slow(CONCERT_FADE_BEATS))

/// Shows the dead panel once the picture has faded.
/obj/structure/concert/light/screen/proc/go_dark(run)
	if (on || run != cue_run)
		return
	color = null
	update_icon()

/obj/structure/concert/light/screen/run_look()
	var/list/fade = palette()
	animate(src, color = fade[first_colour()], time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)
	addtimer(CALLBACK(src, PROC_REF(begin_loops), ++cue_run), slow(CONCERT_FADE_BEATS))

/obj/structure/concert/light/screen/begin_loops(run = cue_run)
	var/list/fade = palette()
	if (!on || run != cue_run || fade.len < 2 || look == CONCERT_LOOK_STILL || look == CONCERT_LOOK_SWEEP)
		return
	var/first = first_colour()
	animate(src, color = fade[first % fade.len + 1], time = slow(16), easing = SINE_EASING, loop = -1)
	for (var/i = 2 to fade.len)
		animate(color = fade[(first + i - 1) % fade.len + 1], time = slow(16), easing = SINE_EASING)

/obj/structure/concert/light_desk
	name = "lighting desk"
	desc = "Runs every stage light nearby: how they move, and to what beat."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "light_desk_on"
	bound_width = 64
	var/look = CONCERT_LOOK_BOTH
	var/beat = CONCERT_BEAT

/// Returns the stage lights this desk runs, on every storey.
/obj/structure/concert/light_desk/proc/lights()
	. = list()
	for (var/obj/structure/concert/light/L in range(CONCERT_DESK_REACH, get_turf(src)))
		. += L

/// Gives every light the look and the beat. Returns how many there were.
/obj/structure/concert/light_desk/proc/cue(new_look, new_beat)
	look = new_look
	beat = max(new_beat, CONCERT_BEAT_MIN)
	. = 0
	for (var/obj/structure/concert/light/L in lights())
		L.take_cue(look, beat)
		.++

/obj/structure/concert/light_desk/attack_hand(mob/living/human/H)
	if (!istype(H) || H.incapacitated())
		return
	var/choice = player_input(H, "What should the lights do?", name, null, "anything", list(CONCERT_LOOK_STILL, CONCERT_LOOK_SWEEP, CONCERT_LOOK_WASH, CONCERT_LOOK_BOTH, "Set the beat", "All on", "All off"), TRUE)
	if (!choice || H.incapacitated() || !Adjacent(H))
		return
	switch (choice)
		if ("Set the beat")
			var/pace = player_input(H, "Beats a minute, 60 to 200:", name, round(600 / beat), "num", null, TRUE)
			if (!pace || H.incapacitated() || !Adjacent(H))
				return
			cue(look, 600 / clamp(pace, 60, 200))
			to_chat(H, SPAN_NOTICE("You set the lights to [clamp(pace, 60, 200)] beats a minute."))
		if ("All on", "All off")
			for (var/obj/structure/concert/light/L in lights())
				if (choice == "All on" && !L.on)
					L.switch_on()
				else if (choice == "All off" && L.on)
					L.switch_off()
			to_chat(H, SPAN_NOTICE("You bring the lights [choice == "All on" ? "up" : "down"]."))
		else
			to_chat(H, SPAN_NOTICE(cue(choice, beat) ? "The lights change." : "There are no stage lights near enough."))

#undef CONCERT_BEAT
#undef CONCERT_BEAT_MIN
#undef CONCERT_FADE_BEATS
#undef CONCERT_DIMMEST
#undef CONCERT_DESK_REACH
#undef CONCERT_LIGHT_OFFSET
#undef CONCERT_LOOK_STILL
#undef CONCERT_LOOK_SWEEP
#undef CONCERT_LOOK_WASH
#undef CONCERT_LOOK_BOTH
