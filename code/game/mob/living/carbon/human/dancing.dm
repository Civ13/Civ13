// Moving limbs (experimental prototype): dances, walking, crawling and work.
//
// A person is drawn once, dressed as they are, onto a hidden picture (a render
// target), and shown through masks (icons/effects/dance_masks.dmi) as separate
// pieces: trunk, head, two-part arms and two-part legs. Each piece only has its
// transform animated, so any body, clothes, hair or held thing moves with no new
// sprites. Hats and hair go with the head, held things with the hand.
//
// The pieces hang on the person (vis_contents), so steps, slides, falls and the
// whole-body motions of body_motion.dm carry them along. Meanwhile the person's
// own picture is see-through (alpha 0), which the pieces do not inherit.
//
// One rig does one thing at a time: a dance (dance_steps.dm, dance_moves.dm,
// dance_crews.dm), a way of moving (limb_gaits.dm), work (limb_work.dm) or music (limb_music.dm).
// Players whose map is turned see it through rigs of their own (dance_views.dm), so what
// moves the limbs loops over rigs() and picks each pose for that rig's own facing.
//
// A pose is a list of numbers, all 0 when standing still; see DANCE_POSE below.
// The steps of each dance are in dance_steps.dm.

/// Screen pixels from the middle of the tile, for a person facing south.
#define DANCE_WAIST_Y -4
#define DANCE_NECK_Y 6.5
#define DANCE_SHOULDER_Y 3.5
#define DANCE_ELBOW_Y -0.5
#define DANCE_HIP_Y -5
#define DANCE_KNEE_Y -10
#define DANCE_FOOT_Y -16
#define DANCE_HAND_Y -7
/// The middle of the closed hand, where things are held.
#define DANCE_FIST_Y -4
#define DANCE_CROWN_Y 14
/// Tenths of a second in a beat when nobody sets a tempo.
#define DANCE_BEAT 4
/// Most degrees a piece turns in one straight tween; longer turns are split so joints stay together.
#define DANCE_TWEEN_DEGREES 30

/mob/living/human
	/// The pieces this person is drawn with while their limbs move, or null.
	var/tmp/obj/effect/dance_rig/dance_rig = null // owned

/// One moving piece of a dancer.
/obj/effect/dance_piece
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
	appearance_flags = KEEP_TOGETHER | PIXEL_SCALE
	/// Which joint moves it: a mask name, or "gear" and "held" pieces that share one. Null for the body and the shadow.
	var/joint = null
	/// Its masks, without the skirt cut: a state of dance_masks.dmi, or null for a piece with its own pictures.
	var/mask = null

/// The hidden picture the pieces are cut from.
/obj/effect/dance_source
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	mouse_opacity = 0
	// Without this the clothes, which carry layers of their own, are drawn beside the picture instead of into it.
	appearance_flags = KEEP_TOGETHER | RESET_ALPHA | RESET_COLOR | RESET_TRANSFORM
	vis_flags = VIS_INHERIT_PLANE

// Holds every piece, so that a flip, a spin on the floor or a hop moves them all at once.
/obj/effect/dance_body
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE

/// The spot of shade under a dancer who is off the ground.
/obj/effect/dance_shadow
	icon = 'icons/effects/dance_masks.dmi'
	icon_state = "shadow"
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	mouse_opacity = 0
	alpha = 0
	color = "#000000"
	vis_flags = VIS_INHERIT_PLANE

/obj/effect/dance_rig
	name = "dancer"
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	should_save = FALSE
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
	appearance_flags = KEEP_TOGETHER | RESET_ALPHA | PIXEL_SCALE
	var/mob/living/human/owner = null // holder
	var/obj/effect/dance_source/source = null // owned
	/// A second picture without the garment, for the forearms of someone whose skirt covers their hands.
	var/obj/effect/dance_source/bare_source = null // owned
	var/obj/effect/dance_body/body = null // owned
	var/obj/effect/dance_shadow/shadow = null // owned
	/// Piece name = /obj/effect/dance_piece
	var/list/pieces = list()
	var/dance = null
	var/facing = SOUTH
	/// The dancer's own front, from which the steps count every turn, and the dir it was taken from.
	var/home = SOUTH
	var/home_dir = 0
	/// The dancer's own layer; of a couple, whoever stands nearer the viewer is drawn a little above it.
	var/base_layer = MOB_LAYER
	/// The last pose sent to the players.
	var/list/pose = list()
	/// Piece name = the transform it was last sent to.
	var/list/struck = list()
	/// First icon row (from the top) under the hem of a skirt or long coat, or 0 for trousers.
	var/hem = 0
	/// Whether the skirt is so wide that it covers the hands.
	var/wide = FALSE
	/// The other half of a couple, and whether this one leads.
	var/tmp/obj/effect/dance_rig/partner = null
	var/leads = TRUE
	/// The person's own alpha, given back when the rig goes.
	var/kept_alpha = 255
	/// How far clockwise the map is turned for the players this rig is for, in degrees, and the rigs for those it is turned for (dance_views.dm).
	var/by = 0
	var/list/views = null // owned
	/// Set while no player can see the dancer: the pieces stay where they are, and face_due is the way they should face by now.
	var/unseen = FALSE
	var/face_due = null
	/// What the rig is doing: a LIMBS_ define.
	var/mode = LIMBS_IDLE
	/// Raised to end the running loop when a new dance starts.
	var/run = 0
	/// Length of one beat in tenths of a second, which need not be a whole number of server ticks.
	var/beat = DANCE_BEAT
	/// When the round going on now began, and how many beats it has.
	var/round_start = 0
	var/round_beats = 0
	/// The group this dancer is in, and their place in it, from 1.
	var/datum/dance_crew/crew = null
	var/slot = 1
	/// Where the dancer stands.
	var/turf/spot = null
	var/spot_x = 0
	var/spot_y = 0
	/// How far a held thing turns with the forearm: 1 fully (tools), less in a dance seen from the side. From the
	/// front the wrist turns it the other way (pose_matrices), so a sword never lies across the face. -1 leaves it where the body has it: a wheel or reins in front of the driver.
	var/grip = 1
	/// "r" and "l" = list(x, y) of where the held thing is taken hold of, for the way the dancer faces; none for an empty hand.
	var/list/holds = list()
	/// Set while the dance itself moves the dancer to the next tile.
	var/striding = FALSE
	/// The dance that carries on while its dancer walks (dance_walks), and how many rounds of a dance are done.
	var/manner = null
	var/rounds = 0
	/// Tiles the dance has walked away from where it began.
	var/strut_out = 0
	/// The steps of the round going on, and which of them it is at.
	var/list/steps = null
	var/step_now = 0

/obj/effect/dance_rig/New(loc, mob/living/human/H, turned = 0)
	..(null)
	owner = H
	by = turned
	name = H.name
	facing = turn(dance_facing(H.dir), by)
	base_layer = creature_depth_true_layer(H)
	layer = base_layer
	source = new(null)
	source.render_target = "*dance-\ref[src]"
	bare_source = new(null)
	bare_source.render_target = "*dance-bare-\ref[src]"
	body = new(null)
	shadow = new(null)
	shadow.layer = base_layer - 0.001
	vis_contents += list(shadow, body)
	for (var/part in list("fill", "torso", "l_skirt", "r_skirt", "head", "gear", "r_upper", "r_fore", "r_held", "l_upper", "l_fore", "l_held", "r_thigh", "r_shin", "l_thigh", "l_shin"))
		var/obj/effect/dance_piece/P = new(null)
		P.joint = part
		switch (part)
			if ("gear")
				P.joint = "head"
			if ("r_held", "l_held")
				P.joint = part
			if ("l_skirt", "r_skirt")
				P.mask = "lower"
			else
				P.mask = part
		if (P.mask)
			P.render_source = source.render_target
		pieces[part] = P
		body.vis_contents += P
	H.vis_contents += list(source, bare_source, src)
	if (by)
		return // seen_from() does the rest
	dress()
	face(facing)
	H.dance_rig = src
	kept_alpha = H.alpha
	H.alpha = 0
	H.creature_depth_hid()

/obj/effect/dance_rig/Destroy()
	run++
	act_run++
	hold_run++
	leave_group()
	for (var/obj/effect/dance_rig/view/V in views)
		qdel(V)
	views = null
	if (owner)
		owner.vis_contents -= list(source, bare_source, src)
		if (owner.dance_rig == src)
			owner.dance_rig = null
			owner.alpha = kept_alpha
			owner.creature_depth_retarget()
		owner = null
	vis_contents.Cut()
	body.vis_contents.Cut()
	for (var/part in pieces)
		qdel(pieces[part])
	pieces = null
	qdel(body)
	qdel(shadow)
	body = null
	shadow = null
	qdel(source)
	qdel(bare_source)
	source = null
	bare_source = null
	return ..()

/// Returns the way a four-way sprite shows for a direction.
/proc/dance_facing(direction)
	if (direction & (EAST | WEST))
		return direction & (EAST | WEST)
	return direction || SOUTH

// The pieces are see-through proof (RESET_ALPHA), which also keeps them out of the
// person's own hidden picture: on a turned view they would be drawn a second time, leaning.
/// Draws the pieces to a hidden picture of their own while depth images show this person.
/mob/living/human/creature_depth_hid()
	if (!dance_rig)
		return
	dance_rig.to_picture(creature_depth_hidden)
	creature_depth_retarget()

/// Draws this rig to a hidden picture of its own, or as a part of its person again.
/obj/effect/dance_rig/proc/to_picture(hidden)
	render_target = hidden ? "*dancer-\ref[src]" : null
	// Without this the picture leaves out how the person themselves lies or leans.
	if (hidden)
		appearance_flags |= KEEP_APART
	else
		appearance_flags &= ~KEEP_APART

/mob/living/human/creature_depth_source(d)
	if (!dance_rig || !dance_rig.render_target)
		return ..()
	var/obj/effect/dance_rig/seen = dance_rig.seen_from(dir2angle(d))
	return seen.render_target

/// Returns this person's rig, made now if need be.
/mob/living/human/proc/limb_rig()
	if (!dance_rig)
		new /obj/effect/dance_rig(null, src)
	return dance_rig

/// Lets go of the rig and the controls when this person is deleted.
/mob/living/human/proc/limb_rig_drop()
	SET_WEAK(limb_helm, null)
	if (dance_rig)
		qdel(dance_rig)

/// Puts the limbs back at rest and drops the rig a little later, unless something else moves them first.
/obj/effect/dance_rig/proc/rest(time = 1.5)
	set waitfor = FALSE
	manner = null
	still_hammock()
	var/me = ++run
	mode = LIMBS_IDLE
	leave_group()
	find_holds()
	strike_all(list(), time, "out")
	sleep(time)
	if (run == me && !QDELETED(src))
		held_again()
	for (var/i = 1 to LIMBS_LINGER)
		if (run != me)
			return
		if (owner && facing != dance_facing(owner.dir))
			face_all(dance_facing(owner.dir))
		sleep(1)
	if (run == me)
		qdel(src)

/// Takes the dancer out of their couple or group.
/obj/effect/dance_rig/proc/leave_group()
	if (partner)
		SET_WEAK_ON(partner, partner, null)
		SET_WEAK(partner, null)
	if (crew)
		crew.rigs -= src
		crew = null

/// Draws the hidden picture and the hat, hair and held pieces again from what the dancer wears now, for every side they are seen from or only for the rig of one.
/obj/effect/dance_rig/proc/dress(obj/effect/dance_rig/one = null)
	if (!owner || !source)
		return
	if (!one && base_layer != creature_depth_true_layer(owner))
		face_all(facing, FALSE)
	var/list/worn = list("body" = list(), "head" = list(), "l_fore" = list(), "r_fore" = list())
	// In water the figure is cut at the water line as a whole, not picture by picture: an arm can come up out of it.
	var/icon/water = limb_water_mask(owner.water_mask_state(), owner)
	for (var/n = 1 to owner.overlays_standing.len)
		var/image/I = owner.overlays_standing[n]
		if (!I)
			continue
		if (water)
			var/mutable_appearance/dry = new(I)
			dry.filters = null
			worn[dance_overlay_part(n)] += dry
		else
			worn[dance_overlay_part(n)] += I
	var/list/garments = owner.dance_skirt_overlays()
	var/new_hem = dance_hem(garments)
	var/list/over_hands = dance_over_hands(garments)
	for (var/obj/effect/dance_rig/R in one ? list(one) : rigs())
		R.filters = water ? filter(type = "alpha", icon = water, flags = MASK_INVERSE) : null
		R.put_on(worn, over_hands, new_hem)

/// Draws the hidden picture, the hat and hair and the held pieces from these overlays, sorted by dance_overlay_part(). Those in over_hands cover the hands.
/obj/effect/dance_rig/proc/put_on(list/worn, list/over_hands, new_hem)
	source.icon = owner.stand_icon
	source.overlays = worn["body"]
	var/obj/effect/dance_piece/P = pieces["gear"]
	P.overlays = worn["head"]
	P = pieces["l_held"]
	P.overlays = worn["l_fore"]
	P = pieces["r_held"]
	P.overlays = worn["r_fore"]
	note_holds()
	bare_source.icon = over_hands.len ? source.icon : null
	bare_source.overlays = over_hands.len ? worn["body"] - over_hands : null
	if (new_hem != hem || wide != !!over_hands.len)
		hem = new_hem
		wide = !!over_hands.len
		cut()
		if (hem)
			var/list/at = pose_matrices(pose)
			for (var/part in list("r_skirt", "l_skirt"))
				place_piece(pieces[part], part, at[part])

/// Water mask state = the same mask three tiles wide and high.
var/global/list/limb_water_masks = null

/// Returns the picture of what the water hides, wide enough for arms held out, or null on dry ground.
/proc/limb_water_mask(state, mob/living/human/H)
	if (!state)
		return null
	LAZYINITLIST(limb_water_masks)
	if (!limb_water_masks[state])
		var/icon/one = H.get_water_mask_icon()
		var/icon/wide = icon(one, , SOUTH, 1)
		wide.Crop(-31, -31, 64, 64)
		for (var/x in list(1, 65))
			wide.Blend(icon(one, , SOUTH, 1), ICON_OVERLAY, x, 33)
		// Everything under the water line, feet that hang lower than usual too.
		wide.DrawBox("#ffffff", 1, 1, 96, 32)
		limb_water_masks[state] = wide
	return limb_water_masks[state]

/// Icon and state = the row its hem ends at, or 0 when it leaves a gap between the legs.
var/global/list/dance_hem_cache = null

// Trousers show a gap between the legs, a skirt, robe or long coat does not. The
// rows between the knees are read from the garment's own south picture, so no
// list of garments is needed.
/// Returns the first icon row from the top under the longest skirt among these overlays, or 0 for none.
/proc/dance_hem(list/garments)
	. = 0
	for (var/image/I in garments)
		if (!I.icon)
			continue
		var/key = "\ref[I.icon]-[I.icon_state]"
		LAZYINITLIST(dance_hem_cache)
		if (isnull(dance_hem_cache[key]))
			var/icon/garment = icon(I.icon, I.icon_state, SOUTH, 1)
			var/found = 0
			for (var/row = 23 to 31)
				if (!garment.GetPixel(15, 32 - row) || !garment.GetPixel(16, 32 - row))
					break
				found = row + 1
			dance_hem_cache[key] = found
		. = max(., dance_hem_cache[key])

/// Returns those of these overlays that cover both hands of someone standing, which only a wide skirt does.
/proc/dance_over_hands(list/garments)
	. = list()
	for (var/image/I in garments)
		if (!I.icon)
			continue
		var/key = "hands-\ref[I.icon]-[I.icon_state]"
		LAZYINITLIST(dance_hem_cache)
		if (isnull(dance_hem_cache[key]))
			var/icon/garment = icon(I.icon, I.icon_state, SOUTH, 1)
			dance_hem_cache[key] = garment.GetPixel(9, 12) && garment.GetPixel(23, 12) ? TRUE : FALSE
		if (dance_hem_cache[key])
			. += I

/// Icon, state, facing and hand = list(x, y) of the held picture's nearest spot to the hand.
var/global/list/dance_hold_cache = null

// Side on, the thing in the far hand is drawn up to nine pixels from that hand, so
// it has to be turned about its own handle and brought to the hand as the arm moves.
/// Returns list(x, y) from the middle of the tile of where a held picture is held: the hand at hand_x, hand_y if it reaches that, else its nearest spot, or null.
/proc/dance_hold(image/I, facing, hand_x, hand_y)
	if (!I.icon)
		return null
	var/key = "\ref[I.icon]-[I.icon_state]-[facing]-[hand_x]-[I.pixel_x]-[I.pixel_y]"
	LAZYINITLIST(dance_hold_cache)
	if (isnull(dance_hold_cache[key]))
		var/icon/held = icon(I.icon, I.icon_state, facing, 1)
		var/at_x = round(hand_x + 16.5 - I.pixel_x)
		var/at_y = round(hand_y + 16.5 - I.pixel_y)
		var/best = 1000
		var/list/found = list()
		for (var/ring = 0 to 12)
			if (ring * ring >= best)
				break
			for (var/dx = -ring to ring)
				for (var/dy = -ring to ring step (abs(dx) == ring ? 1 : max(1, ring * 2)))
					var/far = dx * dx + dy * dy
					if (far < best && at_x + dx > 0 && at_y + dy > 0 && held.GetPixel(at_x + dx, at_y + dy))
						best = far
						found = list(at_x + dx - 16.5 + I.pixel_x, at_y + dy - 16.5 + I.pixel_y)
		// Pictures leave out the part of the handle inside the fist, so one this near is held right where the hand is.
		if (best <= 12)
			found = list(hand_x, hand_y)
		dance_hold_cache[key] = found
	var/list/found = dance_hold_cache[key]
	return found.len ? found : null

// A shield is strapped to the forearm behind its middle, so it is carried by that
// and not by its rim, which is what lies nearest the hand.
/// Returns list(x, y) from the middle of the tile of the middle of a held picture, or null.
/proc/dance_hold_middle(image/I, facing)
	if (!I.icon)
		return null
	var/key = "middle-\ref[I.icon]-[I.icon_state]-[facing]-[I.pixel_x]-[I.pixel_y]"
	LAZYINITLIST(dance_hold_cache)
	if (isnull(dance_hold_cache[key]))
		var/icon/held = icon(I.icon, I.icon_state, facing, 1)
		var/sum_x = 0
		var/sum_y = 0
		var/many = 0
		for (var/px = 1 to 32)
			for (var/py = 1 to 32)
				if (held.GetPixel(px, py))
					sum_x += px
					sum_y += py
					many++
		dance_hold_cache[key] = many ? list(round(sum_x / many, 0.5) - 16.5 + I.pixel_x, round(sum_y / many, 0.5) - 16.5 + I.pixel_y) : list()
	var/list/found = dance_hold_cache[key]
	return found.len ? found : null

/// Returns TRUE when a shield is on this arm, "r" or "l".
/obj/effect/dance_rig/proc/shield_on(s)
	return istype(s == "r" ? owner.r_hand : owner.l_hand, /obj/item/weapon/shield)

/// Notes afresh what is in the hands, for every side the dancer is seen from.
/obj/effect/dance_rig/proc/find_holds()
	for (var/obj/effect/dance_rig/R in rigs())
		R.note_holds()

/// Notes where each held thing is taken hold of, for the way the dancer faces, and hides what a dance needs the hands free of.
/obj/effect/dance_rig/proc/note_holds()
	holds = list()
	if (!owner)
		return
	var/away = mode == LIMBS_DANCE && !crew && (dance in dance_free_hands())
	// A freeze holds the dance before it as it was, hands and all.
	if (mode != LIMBS_DANCE || dance != "freeze")
		for (var/s in list("r", "l"))
			var/obj/effect/dance_piece/P = pieces["[s]_held"]
			P.alpha = away ? 0 : 255
	for (var/s in list("r", "l"))
		var/image/I = owner.dance_held_overlay(s == "r")
		var/look = held_look(s)
		var/obj/effect/dance_piece/held = pieces["[s]_held"]
		held.dir = turn(look, -by)
		if (istype(I))
			var/mirror = (look == NORTH || look == WEST) ? -1 : 1
			holds[s] = shield_on(s) ? dance_hold_middle(I, look) : dance_hold(I, look, (look & (EAST | WEST)) ? -3 * mirror : -0.5 + (s == "r" ? -6.5 : 6.5) * mirror, DANCE_FIST_Y)
			if (held_over(s) && holds[s])
				var/list/hold = holds[s]
				holds[s] = list(-hold[1], hold[2])
		if (holds[s] && struck["[s]_held"] == 0)
			// Just taken up: into the hand, wherever the arm is.
			var/list/at = pose_matrices(pose)
			place_piece(held, "[s]_held", at["[s]_held"])
	place_music()

/// Piece, facing and the skirt = the filters that cut it out, worked out once each.
var/global/list/dance_cuts_kept = null

/// Returns the filters that cut a piece out of the hidden picture. hem and wide are the rig's.
/proc/dance_cuts(part, mask, facing, hem, wide)
	LAZYINITLIST(dance_cuts_kept)
	var/key = "[part] [facing] [hem] [wide]"
	if (dance_cuts_kept[key])
		return dance_cuts_kept[key]
	var/icon/from = 'icons/effects/dance_masks.dmi'
	var/skirt = part == "r_skirt" || part == "l_skirt"
	var/list/cuts = list(filter(type = "alpha", icon = icon(from, skirt && wide ? "lower_wide" : mask, facing), x = dance_fill_shift(part, facing)))
	// Legs show under the hem, the skirt over it.
	if (skirt)
		cuts += filter(type = "alpha", icon = icon(from, "solid", SOUTH), y = 32 - hem)
	else if (hem && (part == "r_thigh" || part == "l_thigh" || part == "r_shin" || part == "l_shin"))
		cuts += filter(type = "alpha", icon = icon(from, "solid", SOUTH), y = -hem)
	else if (part == "torso" && wide)
		// The skirt piece has everything from the hands down.
		cuts += filter(type = "alpha", icon = icon(from, "solid", SOUTH), y = 11)
	dance_cuts_kept[key] = cuts
	return cuts

// Side on, the near arm's gap in the trunk is filled from the clothes just in front of it.
/// Returns how many pixels to the right the picture of a piece is taken from.
/proc/dance_fill_shift(part, facing)
	if (part != "fill" || !(facing & (EAST | WEST)))
		return 0
	return facing == EAST ? 4 : -4

/// Sets every piece's masks for the way the dancer faces.
/obj/effect/dance_rig/proc/cut()
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		if (!P.mask)
			continue
		if (part == "r_skirt" || part == "l_skirt")
			P.render_source = hem ? source.render_target : null
			P.filters = hem ? dance_cuts(part, P.mask, facing, hem, wide) : null
			continue
		if (part == "r_fore" || part == "l_fore")
			P.render_source = wide ? bare_source.render_target : source.render_target
		P.pixel_w = -dance_fill_shift(part, facing)
		P.filters = dance_cuts(part, P.mask, facing, hem, wide)

/// Turns the dancer, for every side they are seen from, and with settled puts the limbs at the last pose as it looks now.
/obj/effect/dance_rig/proc/face_all(new_dir, settled = TRUE)
	for (var/obj/effect/dance_rig/R in rigs())
		if (settled || new_dir != facing)
			R.face_due = null
		R.face(turn(new_dir, R.by))
		if (settled)
			R.settle()

/// Turns the dancer on this side only: picks the masks, the pictures and which pieces lie in front.
/obj/effect/dance_rig/proc/face(new_dir)
	if (new_dir == face_due)
		face_due = null
	facing = new_dir
	// Up on a roof, or down again.
	base_layer = creature_depth_true_layer(owner)
	layer = base_layer
	shadow.layer = base_layer - 0.001
	// The client turns these with the map.
	var/drawn = turn(new_dir, -by)
	source.dir = drawn
	bare_source.dir = drawn
	note_holds()
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		if (part != "r_held" && part != "l_held") // note_holds() turned those
			P.dir = drawn
	var/list/order
	switch (new_dir)
		if (NORTH)
			order = list("r_held", "l_held", "r_fore", "l_fore", "r_upper", "l_upper", "r_thigh", "l_thigh", "r_shin", "l_shin", "fill", "torso", "l_skirt", "r_skirt", "head", "gear")
		if (EAST)
			order = list("l_thigh", "l_shin", "l_held", "l_upper", "l_fore", "r_thigh", "r_shin", "fill", "torso", "l_skirt", "r_skirt", "head", "gear", "r_upper", "r_fore", "r_held")
		if (WEST)
			order = list("r_thigh", "r_shin", "r_held", "r_upper", "r_fore", "l_thigh", "l_shin", "fill", "torso", "r_skirt", "l_skirt", "head", "gear", "l_upper", "l_fore", "l_held")
		else
			order = list("r_thigh", "l_thigh", "r_shin", "l_shin", "fill", "torso", "l_skirt", "r_skirt", "head", "gear", "r_upper", "l_upper", "r_fore", "l_fore", "r_held", "l_held")
	for (var/i = 1 to order.len)
		var/obj/effect/dance_piece/P = pieces[order[i]]
		P.layer = base_layer + i * 0.0001
		// Side on, the far arm and leg are copies of the near ones, a little darker.
		P.color = (new_dir & (EAST | WEST)) && i <= 5 && P.mask ? "#c4c4c4" : null
		if (order[i] == (new_dir == EAST ? "l_skirt" : (new_dir == WEST ? "r_skirt" : null)))
			P.color = "#dcdcdc"
	cut()
	place_music()

/// Turns point x, y clockwise by degrees about 0, 0 and returns list(x, y).
/proc/dance_turned(x, y, degrees)
	return list(x * cos(degrees) + y * sin(degrees), y * cos(degrees) - x * sin(degrees))

/// Returns a transform that takes the joint at x, y to the point target, turned by degrees.
/proc/dance_joint_matrix(x, y, list/target, degrees, scale_x = 1, scale_y = 1)
	var/matrix/M = matrix()
	M.Translate(-x, -y)
	if (scale_x != 1 || scale_y != 1)
		M.Scale(scale_x, scale_y)
	M.Turn(degrees)
	M.Translate(target[1], target[2])
	return M

// DANCE_POSE. Every number is 0 at rest.
//   hip     pixels the hips swing to the right of the screen, feet planted
//   lean    degrees the trunk leans clockwise from the hips
//   head    degrees the head tilts clockwise; nod: pixels it drops
//   r_arm, l_arm      degrees an arm is raised away from the body (forward, side on); 180 is straight up
//   r_elbow, l_elbow  degrees the forearm bends further the same way
//   r_leg, l_leg      degrees a thigh is raised, the same way
//   r_knee, l_knee    degrees the shin bends further; minus folds it back under
//   hop     pixels off the ground; flare: how far a skirt spreads, 0 to 1
//   x, y    pixels the whole dancer stands from their spot
//   spin    degrees the whole body turns clockwise about the waist: 90 lies on its side, 180 stands on its hands or head
//   r_short, l_short, r_ashort, l_ashort   pixels a leg or an arm is drawn shorter, pointing at the viewer or away
//   r_lift, l_lift    from the front, pixels a knee comes up towards the viewer, with the shin hanging from it
//   steady  1 keeps the trunk level however the legs bend, with the legs stretched to reach the ground
//   swish   degrees the skirt swings
//   r_aim, l_aim      1 points a held thing where the angle says, instead of along the forearm (limb_acts.dm)
//   r_angle, l_angle  where it points: 0 the way the person faces, 90 straight up side on or out to that hand's side from the front, minus the other way
//   tip     degrees a drink in the hand is tipped towards the mouth
//   float   1 turns about the waist in mid-air instead of being set down on the ground
//   squash  how much shorter the whole body is, 0 to 1
// The body drops by itself when both legs bend, so the lowest foot stays on the ground.
/// Returns joint name = transform for a pose, for the way the dancer faces. The list is shared: nobody may change it.
/obj/effect/dance_rig/proc/pose_matrices(list/P)
	var/key = pose_holder_key(P)
	if (!key)
		return work_out_pose(P)
	key += dance_pose_key(P)
	var/list/kept = dance_kept_poses()
	return kept[key] || (kept[key] = work_out_pose(P))

/// Works out joint name = transform for a pose.
/obj/effect/dance_rig/proc/work_out_pose(list/P)
	var/side = facing & (EAST | WEST)
	var/mirror = (facing == NORTH || facing == WEST) ? -1 : 1
	var/mid = side ? 0 : -0.5
	var/cup = mode == LIMBS_DANCE || mode == LIMBS_GAIT || mode == LIMBS_ONCE || mode == LIMBS_SEAT ? cup_side() : null
	if (!cup && mode == LIMBS_GAIT)
		cup = light_side()
	// Clockwise raises the limb on the left of the screen, and a limb pointing west.
	var/list/sign = side ? list("r" = -mirror, "l" = -mirror) : list("r" = mirror, "l" = -mirror)
	var/list/out = list()
	var/sway = P["hip"]
	var/sway_turn = arcsin(max(-0.9, min(0.9, sway / 11)))
	var/list/legs = list()
	var/low = 1000
	for (var/s in list("r", "l"))
		var/hip_x = side ? -0.5 * mirror : mid + (s == "r" ? -2.5 : 2.5) * mirror
		var/thigh = sign[s] * P["[s]_leg"] + sway_turn
		var/shin = thigh + sign[s] * P["[s]_knee"]
		var/length = 1 - P["[s]_short"] / (DANCE_HIP_Y - DANCE_FOOT_Y)
		if (P["steady"] == 1)
			length *= min(1.12, 1 / max(0.8, cos(thigh)))
		var/thigh_length = side ? length : length + P["[s]_lift"] / (DANCE_KNEE_Y - DANCE_HIP_Y)
		var/list/knee = dance_turned(0, (DANCE_KNEE_Y - DANCE_HIP_Y) * thigh_length, thigh)
		knee[1] += hip_x + sway
		knee[2] += DANCE_HIP_Y
		var/list/foot = dance_turned(0, (DANCE_FOOT_Y - DANCE_KNEE_Y) * length, shin)
		low = min(low, knee[2] + foot[2])
		legs[s] = list(hip_x, thigh, shin, knee, list(knee[1] + foot[1], knee[2] + foot[2]), length, max(0.2, thigh_length))
	var/drop = P["steady"] ? 0 : (DANCE_FOOT_Y - low) * (1 - P["float"])
	var/list/ends = list()
	for (var/s in legs)
		var/list/L = legs[s]
		ends += list(list(L[5][1], L[5][2] + drop), list(L[4][1], L[4][2] + drop))
		var/list/knee = L[4]
		out["[s]_thigh"] = dance_joint_matrix(L[1], DANCE_HIP_Y, list(L[1] + sway, DANCE_HIP_Y + drop), L[2], 1, L[7])
		out["[s]_shin"] = dance_joint_matrix(L[1], DANCE_KNEE_Y, list(knee[1], knee[2] + drop), L[3], P["[s]_lift"] && !side ? max(1, L[6]) : 1, L[6]) // a boot lifted at the viewer is nearer
	var/list/waist = list(mid + sway, DANCE_WAIST_Y + drop)
	var/lean = P["lean"]
	out["torso"] = dance_joint_matrix(mid, DANCE_WAIST_Y, waist, lean)
	out["fill"] = out["torso"]
	// A skirt is drawn twice, one over each leg: the waist stays put and the hem goes the way that leg does, so a stride spreads it.
	for (var/s in legs)
		var/list/L = legs[s]
		var/hang = tan(lean * 0.3 + P["swish"])
		if (hem)
			var/list/knee = L[4]
			var/list/foot = L[5]
			var/slope = (L[1] + sway - knee[1]) / max(2, DANCE_HIP_Y - knee[2])
			if (hem > 27)
				// Down to the ankles it hangs from the knee and is pushed by the foot.
				slope = (slope + (L[1] + sway - foot[1]) / max(4, DANCE_HIP_Y - foot[2])) / 2
			hang += max(-0.8, min(0.8, slope)) * (wide ? 0.3 : 0.9)
		var/matrix/M = matrix()
		M.Translate(-mid, -DANCE_WAIST_Y)
		M.Scale(1 + P["flare"] * 0.35, 1)
		M.Multiply(matrix(1, hang, 0, 0, 1, 0))
		M.Translate(waist[1], waist[2])
		out["[s]_skirt"] = M
	var/list/neck = dance_turned(0, DANCE_NECK_Y - DANCE_WAIST_Y, lean)
	var/list/crown = dance_turned(0, DANCE_CROWN_Y - DANCE_NECK_Y, lean + P["head"])
	ends += list(list(neck[1] + waist[1] + crown[1], neck[2] + waist[2] + crown[2]))
	out["head"] = dance_joint_matrix(mid, DANCE_NECK_Y, list(neck[1] + waist[1], neck[2] + waist[2] - P["nod"]), lean + P["head"])
	for (var/s in list("r", "l"))
		var/shoulder_x = side ? -3 * mirror : mid + (s == "r" ? -6 : 6) * mirror
		var/elbow_x = side ? shoulder_x : mid + (s == "r" ? -6.5 : 6.5) * mirror
		var/arm_length = 1 - P["[s]_ashort"] / (DANCE_SHOULDER_Y - DANCE_HAND_Y)
		var/upper = lean + sign[s] * P["[s]_arm"]
		var/fore = upper + sign[s] * P["[s]_elbow"]
		var/list/shoulder = dance_turned(shoulder_x - mid, DANCE_SHOULDER_Y - DANCE_WAIST_Y, lean)
		shoulder[1] += waist[1]
		shoulder[2] += waist[2]
		out["[s]_upper"] = dance_joint_matrix(shoulder_x, DANCE_SHOULDER_Y, shoulder, upper, 1, arm_length)
		var/list/elbow = dance_turned(elbow_x - shoulder_x, (DANCE_ELBOW_Y - DANCE_SHOULDER_Y) * arm_length, upper)
		out["[s]_fore"] = dance_joint_matrix(elbow_x, DANCE_ELBOW_Y, list(elbow[1] + shoulder[1], elbow[2] + shoulder[2]), fore, 1, arm_length)
		var/list/hand = dance_turned(0, (DANCE_HAND_Y - DANCE_ELBOW_Y) * arm_length, fore)
		if (grip < 0)
			out["[s]_held"] = out["torso"]
		else
			var/list/hold = holds[s] || list(elbow_x, DANCE_FIST_Y)
			// At rest it hangs where the standing picture has it, and is in the hand once the arm has moved a little.
			var/apart = max(0, 1 - (abs(P["[s]_arm"]) + abs(P["[s]_elbow"])) / 40)
			if (shield_on(s))
				// It stays upright, its middle on the forearm, wherever the arm goes.
				var/list/strap = dance_turned((hold[1] - elbow_x) * apart, (DANCE_FIST_Y - DANCE_ELBOW_Y) * (1 - apart) + (hold[2] - DANCE_ELBOW_Y) * apart, fore)
				out["[s]_held"] = dance_joint_matrix(hold[1], hold[2], list(elbow[1] + shoulder[1] + strap[1], elbow[2] + shoulder[2] + strap[2]), 0)
			else
				var/turn = fore * grip
				if (!side && (mode == LIMBS_DANCE || mode == LIMBS_ONCE))
					// The wrist keeps a blade or a cup up and away from the face as the arm rises. A blow at the shield brings it across.
					turn = mode == LIMBS_DANCE && sign[s] * fore < 0 ? 0 : fore * -0.3
				if (cup == s)
					// A drink stays level, except when it's drunk.
					turn = (owner.lying ? -90 : 0) + P["tip"] * (side ? -mirror : -sign[s])
				var/list/fist = dance_turned(0, (DANCE_FIST_Y - DANCE_ELBOW_Y) * arm_length, fore)
				var/list/at = list(elbow[1] + shoulder[1] + fist[1] + (hold[1] - elbow_x) * apart, elbow[2] + shoulder[2] + fist[2] + (hold[2] - DANCE_FIST_Y) * apart)
				out["[s]_held"] = P["[s]_aim"] ? held_pointed(s, hold, at, turn, P["[s]_aim"], P["[s]_angle"], sign[s]) : dance_joint_matrix(hold[1], hold[2], at, turn)
			if (held_over(s))
				out["[s]_held"] = matrix(-1, 0, 0, 0, 1, 0) * out["[s]_held"]
		if (pieces["tune"])
			var/list/at = dance_turned(0, (DANCE_FIST_Y - DANCE_ELBOW_Y) * arm_length, fore)
			out["[s]_stick"] = playing_music() ? stick_matrix(s, list(elbow[1] + shoulder[1] + at[1], elbow[2] + shoulder[2] + at[2])) : matrix()
		ends += list(shoulder, list(elbow[1] + shoulder[1] + hand[1], elbow[2] + shoulder[2] + hand[2]))
	if (pieces["tune"])
		out["tune"] = playing_music() ? music_matrix(out) : matrix()
	// The whole body: turned about the waist, then set down so whatever is lowest touches the ground.
	var/spin = P["spin"]
	var/tall = 1 - P["squash"]
	var/ground = DANCE_FOOT_Y
	if (spin % 360)
		ground = 1000
		for (var/list/end in ends)
			var/list/at = dance_turned(end[1] - waist[1], end[2] - waist[2], spin)
			ground = min(ground, at[2] + waist[2])
	ground += (DANCE_FOOT_Y - ground) * P["float"]
	var/matrix/whole = matrix()
	whole.Translate(-waist[1], -waist[2])
	whole.Turn(spin)
	whole.Translate(waist[1], waist[2] - ground)
	whole.Scale(1 + P["squash"] * 0.6, tall)
	whole.Translate(0, DANCE_FOOT_Y + P["hop"])
	out["body"] = whole
	return out

/// Returns how far along a move is, 0 to 1, for an even share of its time.
/proc/dance_ease(t, kind)
	switch (kind)
		if ("in")
			return t * t
		if ("out")
			return 1 - (1 - t) * (1 - t)
		if ("line")
			return t
	return (1 - cos(t * 180)) / 2

// Working out a move costs far more than showing it, and a crowd makes the same few
// moves again and again, so poses and moves are kept and shared by everybody.
#define DANCE_KEPT_MOST 3000
/// How full a tick, in percent, may be before a dancer waits for the next, and how many ticks they wait at most.
#define DANCE_BUSY 60
#define DANCE_LATE_TICKS 4
/// How far, in pixels, a piece may stray from its true path to be sent as one movement instead of several.
#define DANCE_STRAY 0.7
/// Who and pose = joint name = transform.
var/global/list/dance_poses_kept = null
/// Who, pose, next pose and easing = joint name = list of list(transform, share of the time), one for a piece that goes straight there.
var/global/list/dance_moves_kept = null

/// Returns the poses worked out so far, starting afresh when there are very many.
/proc/dance_kept_poses()
	LAZYINITLIST(dance_poses_kept)
	if (dance_poses_kept.len > DANCE_KEPT_MOST)
		dance_poses_kept.Cut()
	return dance_poses_kept

/// Returns the moves worked out so far, starting afresh when there are very many.
/proc/dance_kept_moves()
	LAZYINITLIST(dance_moves_kept)
	if (dance_moves_kept.len > DANCE_KEPT_MOST)
		dance_moves_kept.Cut()
	return dance_moves_kept

/// Returns a text that is the same for two poses that look the same.
/proc/dance_pose_key(list/P)
	return "[P["hip"]] [P["lean"]] [P["head"]] [P["nod"]] [P["r_arm"]] [P["r_elbow"]] [P["l_arm"]] [P["l_elbow"]] [P["r_leg"]] [P["r_knee"]] [P["l_leg"]] [P["l_knee"]] [P["hop"]] [P["flare"]] [P["x"]] [P["y"]] [P["spin"]] [P["squash"]] [P["r_short"]] [P["l_short"]] [P["r_ashort"]] [P["l_ashort"]] [P["r_lift"]] [P["l_lift"]] [P["steady"]] [P["swish"]] [P["float"]] [P["tip"]] [P["r_aim"]] [P["l_aim"]] [P["r_angle"]] [P["l_angle"]]"

/// Returns a text for all that shapes this person's poses besides the pose itself, or null when theirs can't be shared.
/obj/effect/dance_rig/proc/pose_holder_key(list/P, list/other)
	if (pieces["tune"] || !owner)
		return null
	var/key = "[facing] [mode] [grip] [hem ? (hem > 27 ? "long" : "short") : null][wide] "
	for (var/s in list("r", "l"))
		var/list/hold = holds[s]
		if (!hold)
			continue
		key += "[s][hold[1]],[hold[2]] [shield_on(s)] [held_over(s)] "
		if (P["[s]_aim"] || other?["[s]_aim"])
			var/obj/item/thing = s == "r" ? owner.r_hand : owner.l_hand
			var/image/I = owner.dance_held_overlay(s == "r")
			if (!thing || !istype(I) || !isfile(I.icon))
				return null
			key += "[thing.type] [I.icon] [I.icon_state] [I.pixel_x],[I.pixel_y] "
	var/cup = cup_side()
	var/light = cup || light_side()
	if (light)
		key += "cup[cup]light[light]lying[owner.lying] "
	return key

/// Moves the pieces to one pose for every side the dancer is seen from.
/obj/effect/dance_rig/proc/strike_all(list/target, time, kind, only = null)
	for (var/obj/effect/dance_rig/R in rigs())
		R.strike(target, time, kind, only)

/// Moves every piece from the last pose to a new one over time, or only the "upper" or "lower" half of the body.
/obj/effect/dance_rig/proc/strike(list/target, time, kind, only = null)
	if (!target)
		return // a held pose
	if (only)
		target = half_pose(target, only)
	if (unseen)
		if (mode == LIMBS_DANCE)
			// The dance keeps its time.
			pose = target
			return
		catch_up()
	var/list/from = pose
	// A finished flip starts the next move from upright instead of unwinding.
	if (abs(from["spin"]) >= 360)
		from = pose.Copy()
		from["spin"] %= 360
	var/key = pose_holder_key(from, target)
	var/list/tracks
	if (key)
		key += "[dance_pose_key(from)]>[dance_pose_key(target)] [kind]"
		var/list/kept = dance_kept_moves()
		tracks = kept[key] || (kept[key] = work_out_move(from, target, kind))
	else
		tracks = work_out_move(from, target, kind)
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		if ((part == "r_held" && !holds["r"]) || (part == "l_held" && !holds["l"]))
			struck[part] = 0 // an empty hand: find_holds() places what it takes up
			continue
		if (!hem && (part == "r_skirt" || part == "l_skirt"))
			struck[part] = 0
			continue
		if (!only || limb_upper(P.joint) == (only == "upper"))
			play_track(P, part, tracks[P.joint], time, kind)
	if (only == "upper")
		pose = target
		return
	play_track(body, "body", tracks["body"], time, kind)
	if (from["hop"] || target["hop"])
		animate(shadow, alpha = target["hop"] > 3 ? 90 : 0, transform = matrix() * max(0.5, 1 - target["hop"] * 0.012), time = time)
	if (from["x"] != target["x"] || from["y"] != target["y"])
		animate(src, pixel_w = target["x"], pixel_z = target["y"], time = time)
	layer = base_layer - (partner ? (target["y"] - partner_middle()) * 0.0001 : target["y"] * 0.0001)
	pose = target

/// Notes whether any player can see the dancer. The pieces of one that nobody saw are put where the dance has got to.
/obj/effect/dance_rig/proc/note_seen()
	if (!owner.limbs_seen())
		unseen = TRUE
	else if (unseen)
		catch_up()

/// Puts the pieces of a dancer that nobody saw where the dance has got to.
/obj/effect/dance_rig/proc/catch_up()
	unseen = FALSE
	if (face_due)
		face(face_due)
	settle()
	animate(src)
	pixel_w = pose["x"]
	pixel_z = pose["y"]
	animate(shadow)
	shadow.alpha = pose["hop"] > 3 ? 90 : 0
	layer = base_layer - pose["y"] * 0.0001

/// Works out joint name = list of list(transform, share of the time) for a move from one pose to another.
/obj/effect/dance_rig/proc/work_out_move(list/from, list/target, kind)
	var/list/keys = list("hip", "lean", "head", "nod", "r_arm", "r_elbow", "l_arm", "l_elbow", "r_leg", "r_knee", "l_leg", "l_knee", "hop", "flare", "x", "y", "spin", "squash", "r_short", "l_short", "r_ashort", "l_ashort", "r_lift", "l_lift", "steady", "swish", "float", "tip", "r_aim", "l_aim", "r_angle", "l_angle")
	var/widest = 0
	for (var/s in list("r", "l"))
		widest = max(widest, abs(target["[s]_arm"] - from["[s]_arm"]), abs(target["[s]_arm"] + target["[s]_elbow"] - from["[s]_arm"] - from["[s]_elbow"]))
		widest = max(widest, abs(target["[s]_leg"] - from["[s]_leg"]), abs(target["[s]_leg"] + target["[s]_knee"] - from["[s]_leg"] - from["[s]_knee"]))
	widest = max(widest, abs(target["spin"] - from["spin"]))
	var/steps = max(kind == "line" ? 1 : 4, round(widest / DANCE_TWEEN_DEGREES) + 1)
	var/list/first = pose_matrices(from)
	var/list/stages = list()
	for (var/i = 1 to steps)
		if (i == steps)
			stages += list(pose_matrices(target))
			break
		var/t = dance_ease(i / steps, kind)
		var/list/between = list()
		for (var/k in keys)
			between[k] = from[k] + (target[k] - from[k]) * t
		stages += list(work_out_pose(between))
	var/list/tracks = list()
	var/list/last = stages[steps]
	for (var/joint in last)
		var/list/track = list()
		if (dance_goes_straight(first[joint], stages, joint, kind))
			track += list(list(last[joint], 1))
		else
			// As few straight stretches as follow the curve.
			var/matrix/at = first[joint]
			var/done = 0
			while (done < steps)
				var/upto = steps
				while (upto > done + 1 && !dance_goes_straight(at, stages.Copy(done + 1, upto + 1), joint, "line"))
					upto--
				var/list/stage = stages[upto]
				at = stage[joint]
				track += list(list(at, (upto - done) / steps))
				done = upto
		tracks[joint] = track
	return tracks

/// Returns TRUE when a piece's path is so nearly straight, or its turn so small, that one eased movement shows it.
/proc/dance_goes_straight(matrix/first, list/stages, joint, kind)
	var/list/end = stages[stages.len]
	var/matrix/last = end[joint]
	if (!first || !last)
		return FALSE
	for (var/i = 1 to stages.len - 1)
		var/list/stage = stages[i]
		var/matrix/M = stage[joint]
		var/t = dance_ease(i / stages.len, kind)
		// The parts of a piece reach 16 pixels from its middle.
		if (abs(first.c + (last.c - first.c) * t - M.c) + 16 * (abs(first.a + (last.a - first.a) * t - M.a) + abs(first.b + (last.b - first.b) * t - M.b)) > DANCE_STRAY)
			return FALSE
		if (abs(first.f + (last.f - first.f) * t - M.f) + 16 * (abs(first.d + (last.d - first.d) * t - M.d) + abs(first.e + (last.e - first.e) * t - M.e)) > DANCE_STRAY)
			return FALSE
	return TRUE

/// Moves one piece through its transforms, unless it is where it should be already.
/obj/effect/dance_rig/proc/play_track(atom/movable/P, part, list/track, time, kind)
	var/list/stretch = track[track.len]
	var/matrix/goal = stretch[1]
	if (track.len == 1)
		var/matrix/now = struck[part]
		if (now && (now == goal || (now.a == goal.a && now.b == goal.b && now.c == goal.c && now.d == goal.d && now.e == goal.e && now.f == goal.f)))
			return
		switch (kind)
			if ("line")
				animate(P, transform = goal, time = time)
			if ("in")
				animate(P, transform = goal, time = time, easing = QUAD_EASING | EASE_IN)
			if ("out")
				animate(P, transform = goal, time = time, easing = QUAD_EASING | EASE_OUT)
			else
				animate(P, transform = goal, time = time, easing = SINE_EASING)
	else
		for (var/i = 1 to track.len)
			stretch = track[i]
			if (i == 1)
				animate(P, transform = stretch[1], time = time * stretch[2])
			else
				animate(transform = stretch[1], time = time * stretch[2])
	struck[part] = goal

/// Puts one piece at a transform at once.
/obj/effect/dance_rig/proc/place_piece(atom/movable/P, part, matrix/at)
	animate(P)
	P.transform = at
	struck[part] = at

/// Returns list(right, up) in tiles on the screen from this dancer to their partner.
/obj/effect/dance_rig/proc/partner_off()
	return partner ? free_view_screen_offset(partner.owner.x - owner.x, partner.owner.y - owner.y, by) : list(0, 0)

/// Returns how many pixels above this dancer's spot the middle of the couple is.
/obj/effect/dance_rig/proc/partner_middle()
	var/list/off = partner_off()
	return off[2] * 16

/// Puts every piece at the last pose at once, after a turn.
/obj/effect/dance_rig/proc/settle()
	var/list/at = pose_matrices(pose)
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		place_piece(P, part, at[P.joint])
	place_piece(body, "body", at["body"])

/// Returns TRUE while the dancer can go on.
/obj/effect/dance_rig/proc/can_go_on()
	if (QDELETED(src) || !owner || !owner.dance_can(dance in dance_seated(), dance in dance_lounging()))
		return FALSE
	// Their own steps end a dance; those the dance takes do not, nor the way of whatever carries them.
	// Walking off has started a gait by now (limb_moved), so a dancer found elsewhere on a craft was carried.
	if (owner.loc == spot && owner.step_x == spot_x && owner.step_y == spot_y)
		return TRUE
	if (!owner.limb_carried())
		return FALSE
	mark_spot()
	return TRUE

/// Returns TRUE when this person is aboard something that can carry them along: a seat, a hull, a deck or a roof.
/mob/living/human/proc/limb_carried()
	return buckled || (locate(/obj/structure/vehicleparts/frame) in loc) || (locate(/obj/structure/trains) in loc) // any storey: a ship carries its upper decks too

/// Remembers where the dancer stands, so that walking off ends the dance.
/obj/effect/dance_rig/proc/mark_spot()
	spot = owner.loc
	spot_x = owner.step_x
	spot_y = owner.step_y

/// Dances until something stops it. Rounds start from start_at, or join in with whoever nearby does the same dance.
/obj/effect/dance_rig/proc/perform(start_at = 0)
	set waitfor = FALSE
	var/me = ++run
	mode = LIMBS_DANCE
	grip = 0.45
	strut_out = 0
	rounds = 0
	manner = null
	home_dir = 0
	find_holds()
	mark_spot()
	owner.human_tile_slide_claim() // before the first step of a dance that walks, which would jump otherwise
	// Every move ends at a time counted from the start, so a beat that is not a whole number of ticks never drifts.
	var/at = start_at || (!crew && !partner ? join_clock() : 0) || world.time
	if (!crew && dance == "crowd surf")
		surf_above()
	while (run == me)
		if (crew)
			home = crew.home
		else if (owner && home_dir != owner.dir)
			// Someone who turns goes on dancing the new way.
			home_dir = owner.dir
			home = dance_facing(home_dir)
		for (var/obj/effect/dance_rig/R in rigs())
			R.plan_round()
		var/list/steps = src.steps
		round_start = at
		round_beats = 0
		for (var/list/move in steps)
			round_beats += move[1]
		// A server that fell far behind starts afresh instead of rushing to catch up.
		if (world.time > at + round_beats * beat)
			at = world.time
			round_start = at
		for (var/i = 1 to steps.len)
			var/list/move = steps[i]
			step_now = i
			var/end = at + move[1] * beat
			at = end
			if (end <= world.time)
				continue
			while (world.time < end - move[1] * beat - world.tick_lag / 2)
				sleep(world.tick_lag)
				if (run != me)
					return
			// A big crowd takes a few ticks over it. Whoever starts late moves faster, so they all end on the beat.
			for (var/late = 1 to DANCE_LATE_TICKS)
				// The room that other work, which stops short of it, leaves in a tick beside the map's.
				if (world.tick_usage < max(DANCE_BUSY, 100 - world.map_cpu) || end - world.time < 2 * world.tick_lag)
					break
				sleep(world.tick_lag)
				if (run != me)
					return
			if (!can_go_on())
				rest()
				return
			for (var/obj/effect/dance_rig/R in rigs())
				var/list/seen = R.steps[i]
				R.note_seen()
				if (R.unseen)
					R.face_due = seen[3] || R.face_due
				else if (seen[3] && seen[3] != R.facing)
					R.face(seen[3])
					R.settle()
				R.strike(seen[4], end - world.time, seen[2])
			if (move.len > 4 && move[5])
				dance_cue(move[5])
			sleep(end - world.time)
			if (run != me)
				return
		rounds++
		if (!crew && (dance in dance_single()))
			rest()
			return

/// Works out the steps of the next round, for the side this rig shows.
/obj/effect/dance_rig/proc/plan_round()
	steps = crew ? crew.steps_for(src) : dance_steps(dance, src)

/// Returns TRUE when this person can dance here and now, sitting down when seated is set, or lying in a hammock when lounging is.
/mob/living/human/proc/dance_can(seated = FALSE, lounging = FALSE)
	if (lounging)
		return lying && !handcuffed && istype(buckled, /obj/structure/bed/hammock) && limbs_can()
	if (!seated && (buckled || riding))
		return FALSE
	if (lying || prone || handcuffed || legcuffed || weakened || stunned || paralysis || pulledby || pulling)
		return FALSE
	return limbs_can()

/// Returns TRUE when this person can be drawn with moving limbs here and now.
/mob/living/human/proc/limbs_can()
	if (stat || !isturf(loc) || free_diving || water_slide_state || !stand_icon)
		return FALSE
	return body_motion_level() >= BODY_MOTION_FULL && (!render_target || creature_depth_hidden)

/// Starts a dance by name, or stops the one going on when dance_name is null. Returns TRUE when a dance started.
/mob/living/human/proc/start_dance(dance_name, beat = 0, start_at = 0)
	if (!dance_name && dancing())
		dance_rig.rest()
	if (!dance_name || !(dance_name in dance_names()) || !dance_can(dance_name in dance_seated(), dance_name in dance_lounging()))
		return FALSE
	if (dance_name == "crowd surf" && !dance_hands_on(loc, src) && !dance_hands_on(get_step(src, dance_facing(dir)), src))
		return FALSE // nobody to carry them
	var/obj/effect/dance_rig/R = limb_rig()
	R.leave_group()
	R.dance = dance_name
	R.beat = beat || initial(R.beat)
	if (dance_name in dance_couples())
		for (var/mob/living/human/H in range(1, src))
			var/obj/effect/dance_rig/other = H.dance_rig
			if (H != src && other && other.mode == LIMBS_DANCE && other.dance == dance_name && !other.partner && !other.crew)
				R.pair_with(other)
				break
	R.perform(start_at || (R.partner ? world.time : 0))
	return TRUE

/// Makes a couple of two people dancing a couple's dance beside each other: the first one leads, and both start again together.
/obj/effect/dance_rig/proc/pair_with(obj/effect/dance_rig/other)
	SET_WEAK(partner, other)
	SET_WEAK_ON(other, partner, src)
	other.leads = TRUE
	leads = FALSE
	other.pose = list()
	other.perform(world.time)

#undef DANCE_WAIST_Y
#undef DANCE_NECK_Y
#undef DANCE_SHOULDER_Y
#undef DANCE_ELBOW_Y
#undef DANCE_HIP_Y
#undef DANCE_KNEE_Y
#undef DANCE_FOOT_Y
#undef DANCE_HAND_Y
#undef DANCE_CROWN_Y
#undef DANCE_BEAT
#undef DANCE_TWEEN_DEGREES
#undef DANCE_KEPT_MOST
#undef DANCE_BUSY
#undef DANCE_LATE_TICKS
#undef DANCE_STRAY
