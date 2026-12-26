// Concert gear: speakers, stage lights, truss, video screen, DJ decks and the
// desks that run a show.
//
// Everything that moves or changes colour takes its time from one number, the
// beat (tenths of a second), so a slow or fast song needs one setting and a
// scene can be run at any speed. A lighting desk sets the beat and the look of
// every light in its reach.
//
// The slow looks are made of sweeps and fades that last at least
// CONCERT_FADE_BEATS beats. The fast ones hit the beat, but nothing goes from
// dark to bright more often than once in CONCERT_FLASH_GAP, which is under
// three times a second: faster flashes can bring on fits. Take the time of
// every flash from flash_gap().
//
// Sprites: tests/sprites/create_concert.py.

/// Tenths of a second in a beat when no desk sets one: 140 beats a minute.
#define CONCERT_BEAT 4.286
/// The shortest beat a desk takes: 200 beats a minute.
#define CONCERT_BEAT_MIN 3
/// Fewest beats any sweep or fade lasts.
#define CONCERT_FADE_BEATS 8
/// Fewest tenths of a second from one flash of a lamp to its next.
#define CONCERT_FLASH_GAP 3.5
/// The faintest a lit lamp's beam gets in a slow look, as a share of its brightest.
#define CONCERT_DIMMEST 0.55
/// How far a lamp drops between two beats, and between its turns in a chase.
#define CONCERT_BEAT_LOW 0.3
#define CONCERT_CHASE_LOW 0.12
/// The colour of a panel that is off.
#define CONCERT_DARK "#202024"
/// Beats in which a chase goes once round.
#define CONCERT_CHASE_BEATS 8
/// Tiles from a lighting desk within which it runs the lights.
#define CONCERT_DESK_REACH 24
/// Half of the 320 pixel light pictures, less half a tile: puts their middle on the tile.
#define CONCERT_LIGHT_OFFSET -144

#define CONCERT_LOOK_STILL "Hold still"
#define CONCERT_LOOK_SWEEP "Slow sweep"
#define CONCERT_LOOK_WASH "Colour wash"
#define CONCERT_LOOK_BOTH "Sweep and wash"
#define CONCERT_LOOK_FAST "Fast sweep"
#define CONCERT_LOOK_BEAT "Hit the beat"
#define CONCERT_LOOK_CHASE "Chase"
#define CONCERT_LOOK_STROBE "Strobe"

/// The light of a stage lamp: this turns, and the picture in it changes colour.
/obj/effect/concert_beam
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	mouse_opacity = 0
	plane = CONCERT_LIGHT_PLANE
	// Movables inherit their holder's plane by default, and on the lamp's plane floors and people cover the beam.
	vis_flags = VIS_INHERIT_ID
	appearance_flags = PIXEL_SCALE
	var/obj/effect/concert_glow/glow = null // owned

/obj/effect/concert_beam/New(loc, state, list/lens)
	..(null)
	free_view_plane_used(CONCERT_LIGHT_PLANE)
	glow = new(null)
	glow.icon_state = state
	vis_contents += glow
	// Not pixel_x and pixel_y: the client turns those with the map, and the beam would leave its lamp.
	pixel_w = lens[1]
	pixel_z = lens[2]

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
	pixel_w = CONCERT_LIGHT_OFFSET
	pixel_z = CONCERT_LIGHT_OFFSET
	vis_flags = VIS_INHERIT_PLANE
	appearance_flags = RESET_COLOR | PIXEL_SCALE

/// tilt_icon has the gear drawn from every side for the 2.5D view (tests/sprites/create_concert_solids.py). What is wider than a tile is in a sheet with larger pictures.
/obj/structure/concert
	needs_world_init = TRUE
	name = "stage gear"
	icon = 'icons/obj/concert.dmi'
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	tilt_icon = 'icons/obj/concert_tilt.dmi'
	tilt_foot = 16

// Truss and lamps are moved out over the edge of the floor they were hung from.
/obj/structure/concert/seen_from_below()
	return (pixel_x || pixel_y) && !storey_view_top(get_turf(src), storey_fitting - 1)

// Gear on a map comes with the look of its storey.
/obj/structure/concert/initialize()
	..()
	storey_fitting_show()

// ---- sound -------------------------------------------------------------------

/obj/structure/concert/sub
	name = "subwoofer"
	desc = "A heavy cabinet with one large speaker for the low notes."
	icon_state = "sub"
	tilt_state = "sub"

/obj/structure/concert/wedge
	name = "stage monitor"
	desc = "A wedge-shaped speaker that lets the people on stage hear themselves."
	icon_state = "wedge"
	tilt_state = "wedge"

/obj/structure/concert/tower
	name = "speaker tower"
	desc = "Two speaker cabinets on top of a subwoofer."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "tower"
	tilt_state = "tower"

/obj/structure/concert/line_array
	name = "hanging speakers"
	desc = "Five slim speakers in a line, hung on chains from a truss tower and tilted towards the crowd."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "line_array"
	tilt_state = "line_array"

/obj/structure/concert/amp_rack
	name = "amplifier rack"
	desc = "A tall case of amplifiers that drives the big speakers."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "amp_rack_on"
	tilt_state = "amp_rack"

/obj/structure/concert/decks
	name = "DJ decks"
	desc = "Two turntables with a mixer between them on a draped table."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "dj_decks_on"
	bound_width = 64
	pixel_y = 10
	layer = 4.2
	tilt_state = "dj_decks"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

/obj/structure/concert/sound_desk
	name = "sound desk"
	desc = "A mixing desk with a row of sliders for every microphone and instrument."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "sound_desk_on"
	bound_width = 64
	tilt_state = "sound_desk"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

// ---- the band ----------------------------------------------------------------
// The arms of whoever plays move by themselves (limb_music.dm). The kit and the
// keyboard stand in front of their player, who faces them from the tile behind.

/obj/structure/concert/drum_kit
	name = "drum kit"
	desc = "A bass drum, a snare, three toms and three cymbals. Stand behind it and use it to play a few bars."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "drum_kit"
	pixel_x = -16
	pixel_y = 13
	layer = 4.2
	var/tmp/playing = FALSE
	tilt_state = "drum_kit"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

/obj/structure/concert/drum_kit/attack_hand(mob/living/human/H)
	if (!istype(H) || H.incapacitated() || playing)
		return
	if (get_step(H, H.dir) != loc)
		to_chat(H, SPAN_WARNING("Stand behind the drums, facing them."))
		return
	H.visible_message(SPAN_NOTICE("[H] plays a few bars on \the [src]."), SPAN_NOTICE("You play a few bars on \the [src]."))
	play_bars(H, 16)

/// Has H play this many strokes, one every half beat, as long as they stand at the kit.
/obj/structure/concert/drum_kit/proc/play_bars(mob/living/human/H, strokes)
	set waitfor = FALSE
	playing = TRUE
	for (var/i = 1 to strokes)
		if (QDELETED(src) || QDELETED(H) || limb_music_player(src) != H)
			break
		limb_music_beat(src, CONCERT_BEAT / 2)
		playsound(src, 'sound/effects/doorknock2.ogg', 60, FALSE)
		sleep(CONCERT_BEAT / 2)
	playing = FALSE

/obj/structure/piano/stage_keyboard
	name = "stage keyboard"
	desc = "An electronic keyboard on a crossed stand, light enough for one person to carry on stage."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "stage_keyboard"
	pixel_x = -16
	pixel_y = 15
	layer = 4.2
	flammable = FALSE
	tilt_state = "stage_keyboard"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

/obj/item/shamisen/era/guitar/electric/bass
	name = "electric bass"
	desc = "A long-necked, four-string electric bass. Unplugged it is barely heard; near a live amplifier it fills a hall."
	icon = 'icons/obj/concert.dmi'
	icon_state = "electric_bass"

/obj/structure/concert/mic_stand
	name = "microphone stand"
	desc = "A microphone on a straight stand, set to mouth height."
	icon_state = "mic_stand"
	density = FALSE
	layer = 4.2
	pixel_y = -6

// ---- staging -----------------------------------------------------------------

/// Its dir is the side of the tile it runs along.
/obj/structure/concert/truss
	name = "lighting truss"
	desc = "Black aluminium framework that lamps and speakers hang from."
	icon_state = "truss"
	density = FALSE
	layer = LIGHT_FIXTURE_CEILING_LAYER
	tilt_shape = TILT_SHAPE_OWN

/obj/structure/concert/truss/tilt_faces()
	var/static/list/faces = null
	if (!faces)
		faces = list(list("truss_side", "both", 0, -17, 20), list("truss_lid", "lid", 0, -1, 31), list("truss_side", "both", 0, -6, 20))
	return faces

/obj/structure/concert/truss_leg
	name = "truss tower"
	desc = "An upright of black aluminium framework that holds up a lighting truss."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "truss_leg"
	tilt_state = "truss_leg"

/obj/structure/concert/flight_case
	name = "flight case"
	desc = "A padded case with steel corners for moving stage gear."
	icon_state = "flight_case"
	tilt_state = "flight_case"
	anchored = FALSE // on wheels

/obj/structure/concert/flight_case/open
	name = "open flight case"
	desc = "Coils of cable in the foam, and microphones in the lid."
	icon_state = "flight_case_cables"
	tilt_state = "flight_case_cables"

/obj/structure/concert/flight_case/open/lamps
	desc = "Stage lamps in the foam, and colour filters in the lid."
	icon_state = "flight_case_lamps"
	tilt_state = "flight_case_lamps"

/obj/structure/concert/hazer
	name = "haze machine"
	desc = "Fills a hall with thin haze so that beams of light show."
	icon_state = "hazer_on"
	density = FALSE
	tilt_shape = TILT_SHAPE_BOX

/// Its arm reaches back to the front of a truss in the tile north of it, which is moved half a tile further north.
/obj/structure/concert/mirror_ball
	name = "mirror ball"
	desc = "A ball covered in small mirrors, hung on a chain from an arm on the lighting truss."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "mirror_ball"
	density = FALSE
	layer = LIGHT_FIXTURE_CEILING_LAYER
	tilt_state = "mirror_ball"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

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
	deck_height = 14

/obj/covers/stage_deck/view_covers_floor()
	return TRUE

/obj/covers/stage_deck/lip
	name = "stage edge"
	desc = "The front of the stage, with a black cloth down to the floor."
	icon_state = "stage_lip"
	deck_top = "stage_deck"
	deck_front = 23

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

/obj/covers/dance_floor/view_same_every_way()
	return TRUE

/obj/covers/dance_floor/view_covers_floor()
	return TRUE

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

/obj/covers/club_carpet/view_same_every_way()
	return TRUE

/obj/covers/club_carpet/view_covers_floor()
	return TRUE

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
	tilt_shape = TILT_SHAPE_FACE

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
	/// Degrees the beam rests at, turned clockwise from straight down, and swings to either side.
	var/rest_angle = 0
	var/swing = 0
	/// How long its beam is, as a share of the picture. A lamp that points steeply down has a short one.
	var/beam_length = 1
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
	var/tmp/obj/effect/concert_beam/beam = null // owned
	/// The same light once more, moving in step with the first, for players whose view is turned (free_view/beams.dm).
	var/tmp/obj/effect/concert_beam/spare_beam = null // owned
	/// Raised with each cue, so that only the newest one starts its loops.
	var/tmp/cue_run = 0

/obj/structure/concert/light/New()
	..()
	if (throws)
		set_dir(aim_dir())
	if (on)
		switch_on()
	else
		update_icon()

/obj/structure/concert/light/after_load()
	..()
	if (on)
		switch_on()

/obj/structure/concert/light/persistence_runtime_var(key)
	return key == "beam" || key == "spare_beam" || key == "cue_run" || ..()

/obj/structure/concert/light/Destroy()
	drop_beam()
	return ..()

/// Returns the way the lamp points over the ground. Its picture shows that side of it, from in front or from behind.
/obj/structure/concert/light/proc/aim_dir()
	return angle2dir(rest_angle + 180)

/// Returns where its light starts in each picture, in pixels right of and above the middle of its tile: facing south, south-east,
/// east, north-east and north. A lens that faces away is hidden, so the light starts at the lamp's far edge.
/// These are the numbers of LENS in tests/sprites/create_concert.py, which draws the pictures.
/obj/structure/concert/light/proc/lens_spots()
	return list(0,-4, 4,-4, 5,0, 6,5, 0,8)

/// Returns where its light starts as list(right, up) when it is seen facing this way. A turned view asks for the turned direction.
/obj/structure/concert/light/proc/lens_at(shown = dir)
	var/list/spots = lens_spots()
	var/sideways = shown & (EAST | WEST)
	var/i
	if (shown & SOUTH)
		i = sideways ? 3 : 1
	else if (sideways)
		i = shown & NORTH ? 7 : 5
	else
		i = 9
	return list(shown & WEST ? -spots[i] : spots[i], spots[i + 1])

/obj/structure/concert/light/update_icon()
	icon_state = on ? "[base_state]_on" : base_state

/// Returns the transform that turns its beam this many degrees clockwise from straight down.
/obj/structure/concert/light/proc/aimed(angle)
	return turn(matrix(1, 0, 0, 0, beam_length, 0), angle)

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
		QDEL_NULL(spare_beam)

/// Hangs a new beam in the lamp, starting on its lens.
/obj/structure/concert/light/proc/hang_beam()
	drop_beam()
	beam = new(null, throws, lens_at())
	vis_contents += beam
	spare_beam = new(null, throws, list(0, 0))

/obj/structure/concert/light/view_beam()
	return beam ? list(beam.glow, spare_beam) : null

/obj/structure/concert/light/view_beam_start(shown)
	return lens_at(shown)

/// Returns the time from one flash to the next: a beat, or as many as it takes to keep to CONCERT_FLASH_GAP.
/obj/structure/concert/light/proc/flash_gap()
	return max(beat, CONCERT_BEAT_MIN) * ceil(CONCERT_FLASH_GAP / max(beat, CONCERT_BEAT_MIN))

/// Returns how long the lamp takes to go over to a new look: the slow looks ease in, the fast ones start on the next beat.
/obj/structure/concert/light/proc/lead_in()
	return (look in list(CONCERT_LOOK_FAST, CONCERT_LOOK_BEAT, CONCERT_LOOK_CHASE, CONCERT_LOOK_STROBE)) ? max(beat, CONCERT_BEAT_MIN) : slow(CONCERT_FADE_BEATS)

/// Returns TRUE when the lamp's look moves it from side to side.
/obj/structure/concert/light/proc/sweeps()
	return swing && (look in list(CONCERT_LOOK_SWEEP, CONCERT_LOOK_BOTH, CONCERT_LOOK_FAST))

/// Lights the lamp, coming up over eight beats.
/obj/structure/concert/light/proc/switch_on()
	on = TRUE
	update_icon()
	hang_beam()
	var/list/fade = palette()
	for (var/obj/effect/concert_beam/B in list(beam, spare_beam))
		B.alpha = 0
		B.transform = aimed(rest_angle + start_angle())
		B.glow.color = tint(fade[first_colour()], CONCERT_DIMMEST)
		animate(B, alpha = 255, time = slow(CONCERT_FADE_BEATS), easing = SINE_EASING)
	set_light(lit_range, lit_power, blend_colours(fade))
	begin_loops()

/// Puts the lamp out. Its lens and its beam go dark with its light on the room.
/obj/structure/concert/light/proc/switch_off()
	on = FALSE
	light_out(CALLBACK(src, PROC_REF(gone_dark), ++cue_run))

/// Shows the lamp dark, unless it was given another cue since run.
/obj/structure/concert/light/proc/gone_dark(run)
	if (on || run != cue_run)
		return
	update_icon()
	drop_beam()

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

/// Returns a colour at this share of its brightness.
/obj/structure/concert/light/proc/tint(colour, share)
	return rgb(hex2num(copytext(colour, 2, 4)) * share, hex2num(copytext(colour, 4, 6)) * share, hex2num(copytext(colour, 6, 8)) * share)

/// Returns the angle from its rest that its sweep starts at.
/obj/structure/concert/light/proc/start_angle()
	return sweeps() ? sin(head_start * 360) * swing : 0

/// Returns the place in the palette that its wash starts at.
/obj/structure/concert/light/proc/first_colour()
	return 1 + round(head_start * length(palette())) % length(palette())

/// Moves the lamp to where its look starts, so that a new cue never jumps, then begins the look.
/obj/structure/concert/light/proc/run_look()
	if (!beam)
		return
	var/list/fade = palette()
	var/time = lead_in()
	for (var/obj/effect/concert_beam/B in list(beam, spare_beam))
		animate(B, transform = aimed(rest_angle + start_angle()), alpha = 255, time = time, easing = SINE_EASING)
		animate(B.glow, color = tint(fade[first_colour()], CONCERT_DIMMEST), time = time, easing = SINE_EASING)
	addtimer(CALLBACK(src, PROC_REF(begin_loops), ++cue_run), time)

/// Starts the endless moves and colours of its look from where the lamp stands now. A run that a later cue overtook does nothing.
/obj/structure/concert/light/proc/begin_loops(run = cue_run)
	if (!beam || !on || run != cue_run)
		return
	if (sweeps())
		// Out to one side, across to the other, back to where it began.
		var/start = start_angle()
		var/way = head_start < 0.25 || head_start >= 0.75 ? 1 : -1
		var/quarter = look == CONCERT_LOOK_FAST ? 2 * max(beat, CONCERT_BEAT_MIN) : slow(8)
		for (var/obj/effect/concert_beam/B in list(beam, spare_beam))
			animate(B, transform = aimed(rest_angle + swing * way), time = quarter * abs(way - start / swing), easing = SINE_EASING, loop = -1, flags = ANIMATION_PARALLEL)
			animate(transform = aimed(rest_angle - swing * way), time = quarter * 2, easing = SINE_EASING)
			animate(transform = aimed(rest_angle + start), time = quarter * abs(way + start / swing), easing = SINE_EASING)
	var/list/steps = colour_steps()
	play_steps(beam.glow, steps)
	play_steps(spare_beam.glow, steps)

/// Runs a list of list(colour, time) on A over and over.
/obj/structure/concert/light/proc/play_steps(atom/A, list/steps)
	var/first = TRUE
	for (var/list/step in steps)
		if (first)
			animate(A, color = step[1], time = step[2], easing = SINE_EASING, loop = steps.len > 1 ? -1 : 1)
		else
			animate(color = step[1], time = step[2], easing = SINE_EASING)
		first = FALSE

/// Returns the colours of its look as a list of list(colour, time), which ends as it starts so that the loop has no seam.
/obj/structure/concert/light/proc/colour_steps()
	. = list()
	var/list/fade = palette()
	var/first = first_colour()
	var/tick = max(beat, CONCERT_BEAT_MIN)
	switch (look)
		if (CONCERT_LOOK_STILL, CONCERT_LOOK_SWEEP)
			. += list(list(fade[first], slow(CONCERT_FADE_BEATS)))
		if (CONCERT_LOOK_STROBE)
			// The strobes flash; the other lamps stand back so that they show.
			. += list(list(tint(fade[first], CONCERT_BEAT_LOW), tick))
		if (CONCERT_LOOK_BEAT)
			for (var/i = 1 to fade.len)
				var/c = fade[(first + i - 2) % fade.len + 1]
				. += list(list(c, 0.5), list(tint(c, CONCERT_BEAT_LOW), flash_gap() - 0.5))
		if (CONCERT_LOOK_CHASE)
			// Every lamp has the same turn, begun later the further along it hangs.
			var/round_time = max(CONCERT_CHASE_BEATS * tick, flash_gap())
			var/wait = head_start * (round_time - 3 * tick)
			for (var/c in fade)
				. += list(list(tint(c, CONCERT_CHASE_LOW), wait), list(c, tick / 2), list(tint(c, CONCERT_CHASE_LOW), tick * 2.5), list(tint(c, CONCERT_CHASE_LOW), round_time - 3 * tick - wait))
		if (CONCERT_LOOK_FAST)
			for (var/i = 1 to fade.len)
				. += list(list(fade[(first + i - 1) % fade.len + 1], 4 * tick))
		else
			// From colour to colour, brightest halfway through each.
			for (var/i = 1 to fade.len)
				var/from = fade[(first + i - 2) % fade.len + 1]
				var/onto = fade[(first + i - 1) % fade.len + 1]
				. += list(list(blend_colours(list(from, onto)), slow(8)), list(tint(onto, CONCERT_DIMMEST), slow(8)))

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

/obj/structure/concert/light/mover
	name = "moving light"
	desc = "A lamp in a turning yoke, hung from a truss. It sweeps a soft beam slowly over the crowd."
	icon_state = "mover"
	base_state = "mover"
	throws = "beam"
	swing = 26
	lit_range = 6
	lit_power = 0.8
	layer = LIGHT_FIXTURE_CEILING_LAYER

/obj/structure/concert/light/mover/lens_spots()
	return list(0,-5, 3,-5, 4,-4, 8,-4, 0,4)

/obj/structure/concert/light/stand
	name = "light stand"
	desc = "Two stage lights on a tall stand."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "light_stand"
	base_state = "light_stand"
	density = TRUE

/obj/structure/concert/light/stand/lens_spots()
	return list(0,25, 2,25, 6,26, 9,28, 0,31)

/obj/structure/concert/light/follow_spot
	name = "follow spot"
	desc = "A strong lamp on a stand, aimed by hand at whoever is on stage."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "follow_spot"
	base_state = "follow_spot"
	throws = "beam"
	density = TRUE
	colours = list("#FFE9C4")

/obj/structure/concert/light/follow_spot/lens_spots()
	return list(0,20, 7,21, 10,23, 12,26, 0,33)

/// The steady lamp of a bar, lounge or back room. It has no beam, and a lighting desk leaves it alone.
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
	tilt_state = "house_light"
	tilt_glows = TRUE
	tilt_ceiling = TRUE

/obj/structure/concert/light/house/switch_on()
	on = TRUE
	update_icon()
	set_light(lit_range, lit_power, blend_colours(palette()))

/// A light that is its own lamp: its picture is lit, and its colour takes it from near black to bright. It throws no beam.
/obj/structure/concert/light/panel
	throws = null
	color = CONCERT_DARK
	tilt_glows = TRUE
	/// The same colours once more, in the pictures of it on a tilted screen. It hangs in those only.
	var/tmp/obj/effect/panel_shine/shine = null // owned

/// Has the picture of whatever it hangs in, in a colour of its own.
/obj/effect/panel_shine
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	color = CONCERT_DARK
	vis_flags = VIS_INHERIT_ICON | VIS_INHERIT_ICON_STATE | VIS_INHERIT_DIR | VIS_INHERIT_PLANE | VIS_INHERIT_LAYER | VIS_INHERIT_ID

/obj/structure/concert/light/panel/New()
	shine = new(null)
	..()

/obj/structure/concert/light/panel/Destroy()
	QDEL_NULL(shine)
	return ..()

/obj/structure/concert/light/panel/persistence_runtime_var(key)
	return key == "shine" || ..()

/obj/structure/concert/light/panel/tilt_shine()
	return shine

/obj/structure/concert/light/panel/update_icon()
	return

/obj/structure/concert/light/panel/switch_on()
	on = TRUE
	if (lit_range)
		set_light(lit_range, lit_power, blend_colours(palette()))
	run_look()

/obj/structure/concert/light/panel/gone_dark(run)
	if (!on && run == cue_run)
		fade_to(CONCERT_DARK, 1)

/// Takes the panel, and what shows of it on a tilted screen, to one colour.
/obj/structure/concert/light/panel/proc/fade_to(colour, time)
	for (var/atom/A in list(src, shine))
		animate(A, color = colour, time = time, easing = SINE_EASING)

/obj/structure/concert/light/panel/run_look()
	var/list/fade = palette()
	fade_to(tint(fade[first_colour()], CONCERT_DIMMEST), lead_in())
	addtimer(CALLBACK(src, PROC_REF(begin_loops), ++cue_run), lead_in())

/obj/structure/concert/light/panel/begin_loops(run = cue_run)
	if (!on || run != cue_run)
		return
	var/list/steps = colour_steps()
	for (var/atom/A in list(src, shine))
		play_steps(A, steps)

/obj/structure/concert/light/panel/screen
	name = "video screen"
	desc = "A panel of a large video screen. It fades from one colour to the next."
	icon = 'icons/obj/concert_tall.dmi'
	icon_state = "screen_m"
	tilt_shape = TILT_SHAPE_OWN
	density = TRUE
	lit_range = 3
	lit_power = 0.7

/obj/structure/concert/light/panel/screen/tilt_faces()
	return list(list(icon_state, "front", 0, -3, 0), list("screen_back", "back", 0, 1, 0))

/obj/structure/concert/light/panel/screen/left
	icon_state = "screen_l"

/obj/structure/concert/light/panel/screen/right
	icon_state = "screen_r"

/// A line of small lamps along one edge of a floor. In a chase the head start sets which gallery lights first.
/obj/structure/concert/light/panel/strip
	name = "light strip"
	desc = "A line of small coloured lamps along the front of a gallery."
	icon_state = "led_strip"
	tilt_shape = TILT_SHAPE_OWN
	plane = CONCERT_LIGHT_PLANE
	lit_range = 0

/obj/structure/concert/light/panel/strip/New()
	..()
	free_view_plane_used(CONCERT_LIGHT_PLANE)

/obj/structure/concert/light/panel/strip/tilt_faces()
	var/static/list/faces = null
	if (!faces)
		faces = list(list("led_strip_side", "both", 0, -15, 0))
	return faces

/obj/structure/concert/light/strobe
	name = "strobe light"
	desc = "A wide, very bright flash lamp. It stays dark until the lighting desk calls for it."
	icon_state = "strobe"
	base_state = "strobe"
	colours = list("#FFFFFF")
	layer = LIGHT_FIXTURE_CEILING_LAYER
	tilt_lower = 10

/obj/structure/concert/light/strobe/lens_spots()
	return list(0,-4, 4,-4, 4,-4, 4,2, 0,2)

/obj/structure/concert/light/strobe/update_icon()
	icon_state = on && look == CONCERT_LOOK_STROBE ? "strobe_on" : "strobe"

/obj/structure/concert/light/strobe/switch_on()
	on = TRUE
	update_icon()
	hang_beam()
	beam.glow.color = "#000000"
	spare_beam.glow.color = "#000000"
	begin_loops()

/obj/structure/concert/light/strobe/run_look()
	update_icon()
	return ..()

/// One short flash, then dark until the next is due.
/obj/structure/concert/light/strobe/colour_steps()
	if (look != CONCERT_LOOK_STROBE)
		return list(list("#000000", 1))
	return list(list("#FFFFFF", 0.4), list("#000000", 0.8), list("#000000", flash_gap() - 1.2))

/obj/structure/concert/light/laser
	name = "laser projector"
	desc = "Throws a fan of thin, bright beams over the heads of a crowd."
	icon_state = "laser"
	base_state = "laser"
	throws = "laser"
	swing = 22
	lit_range = 2
	lit_power = 0.4
	colours = list("#3CFF8A", "#38E6FF")
	layer = LIGHT_FIXTURE_CEILING_LAYER
	tilt_lower = 5

/obj/structure/concert/light/laser/lens_spots()
	return list(0,-2, 4,-2, 6,-2, 4,7, 0,7)

/obj/structure/concert/light_desk
	name = "lighting desk"
	desc = "Runs every stage light nearby: how they move, and to what beat."
	icon = 'icons/obj/concert_wide.dmi'
	icon_state = "light_desk_on"
	bound_width = 64
	var/look = CONCERT_LOOK_BOTH
	var/beat = CONCERT_BEAT
	tilt_state = "light_desk"
	tilt_icon = 'icons/obj/concert_tilt_wide.dmi'
	tilt_foot = 32

/// Returns the stage lights this desk runs, on every storey. House lights are not among them: they stay on through the show.
/obj/structure/concert/light_desk/proc/lights()
	. = list()
	for (var/obj/structure/concert/light/L in range(CONCERT_DESK_REACH, get_turf(src)))
		if (!istype(L, /obj/structure/concert/light/house))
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
	var/choice = player_input(H, "What should the lights do?", name, null, "anything", list(CONCERT_LOOK_STILL, CONCERT_LOOK_SWEEP, CONCERT_LOOK_WASH, CONCERT_LOOK_BOTH, CONCERT_LOOK_FAST, CONCERT_LOOK_BEAT, CONCERT_LOOK_CHASE, CONCERT_LOOK_STROBE, "Set the beat", "All on", "All off", "Fire the confetti cannons"), TRUE)
	if (!choice || H.incapacitated() || !Adjacent(H))
		return
	switch (choice)
		if ("Fire the confetti cannons")
			var/fired = 0
			for (var/obj/structure/concert/confetti/C in range(CONCERT_DESK_REACH, get_turf(src)))
				fired += C.fire()
			to_chat(H, SPAN_NOTICE(fired ? "Paper shoots out over the crowd." : "There are no loaded confetti cannons near enough."))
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
#undef CONCERT_DARK
#undef CONCERT_DESK_REACH
#undef CONCERT_LIGHT_OFFSET
#undef CONCERT_LOOK_STILL
#undef CONCERT_LOOK_SWEEP
#undef CONCERT_LOOK_WASH
#undef CONCERT_LOOK_BOTH
#undef CONCERT_LOOK_FAST
#undef CONCERT_LOOK_BEAT
#undef CONCERT_LOOK_CHASE
#undef CONCERT_LOOK_STROBE
#undef CONCERT_FLASH_GAP
#undef CONCERT_BEAT_LOW
#undef CONCERT_CHASE_LOW
#undef CONCERT_CHASE_BEATS
