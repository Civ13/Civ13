// Moving limbs: dances, walking, crawling and work.
//
// The rig that draws a person as moving pieces is the shared core's (core/core/modules/limbs, docs in core/docs/limbs.md):
// it cuts the pieces, turns poses into transforms, plays routines and gaits, and keeps a rig for every turned view.
// This file is Civ13's own kind of it: what a person looks like, and dancing alone, in couples and in groups.
//
// One rig does one thing at a time: a dance (dance_steps.dm, dance_moves.dm,
// dance_crews.dm), a way of moving (limb_gaits.dm), work (limb_work.dm) or music (limb_music.dm).
// Players whose map is turned see it through rigs of their own (dance_views.dm), so what
// moves the limbs loops over rigs() and picks each pose for that rig's own facing.
//
// The numbers of a pose are listed in the core's limb_poses.dm. The steps of each dance are in dance_steps.dm.

/mob/living/human
	/// limb_rig as Civ13's own kind: the pieces this person is drawn with while their limbs move, or null.
	var/tmp/obj/effect/dance_rig/dance_rig = null // owned

/obj/effect/limb_piece
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/obj/effect/limb_source
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/obj/effect/limb_body
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/obj/effect/limb_shadow
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/obj/effect/limb_rig
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

/obj/effect/dance_rig
	parent_type = /obj/effect/limb_rig
	name = "dancer"
	linger = 15
	/// The owner as a person.
	var/tmp/mob/living/human/dancer = null // holder
	var/dance = null
	/// The dancer's own front, from which the steps count every turn, and the dir it was taken from.
	var/home = SOUTH
	var/home_dir = 0
	/// The other half of a couple, and whether this one leads.
	var/tmp/obj/effect/dance_rig/partner = null
	var/leads = TRUE
	/// The group this dancer is in, and their place in it, from 1.
	var/datum/dance_crew/crew = null
	var/slot = 1
	/// Where the dancer stands.
	var/turf/spot = null
	var/spot_x = 0
	var/spot_y = 0
	/// Set while the dance itself moves the dancer to the next tile.
	var/striding = FALSE
	/// The dance that carries on while its dancer walks (dance_walks).
	var/manner = null
	/// Tiles the dance has walked away from where it began.
	var/strut_out = 0
	/// Cached dance_seated / dance_lounging flags for dance, refreshed in dance_on().
	var/tmp/dance_is_seated = FALSE
	var/tmp/dance_is_lounging = FALSE

/obj/effect/dance_rig/New(loc, mob/living/human/H, datum/limb_state/state = null, turned = 0, hang_now = TRUE)
	dancer = H
	..()

/obj/effect/dance_rig/Destroy(force = FALSE)
	act_run++
	hold_run++
	leave_group()
	. = ..()
	dancer = null

/obj/effect/dance_rig/take_over()
	..()
	dancer.dance_rig = src
	dancer.creature_depth_hid()

/obj/effect/dance_rig/give_back()
	var/mob/living/human/H = dancer
	..()
	H.dance_rig = null
	if (H.creature_depth_hidden && !H.render_target)
		H.render_target = "*creature-\ref[H]"
		H.appearance_flags |= KEEP_TOGETHER
	if (H.limbs_grouped)
		H.limbs_grouped = FALSE
		H.creature_depth_keep_together(TRUE)
	H.creature_depth_retarget()

// ---- What a person looks like (the core's hooks) ----

/datum/core_hooks/civ13/limb_rig_type(mob/M)
	return /obj/effect/dance_rig

/datum/core_hooks/civ13/limb_mask_icon(mob/M)
	return ishuman(M) ? 'icons/effects/dance_masks.dmi' : null

/datum/core_hooks/civ13/limb_state(mob/living/human/H)
	if (!istype(H))
		return null
	var/datum/limb_state/state = new
	state.body = H.stand_icon
	var/list/worn = list("body" = list(), "head" = list(), "l_fore" = list(), "r_fore" = list())
	// In water the figure is cut at the water line as a whole, not picture by picture: an arm can come up out of it.
	var/icon/water = limb_water_mask(H.water_mask_state(), H)
	for (var/n = 1 to H.overlays_standing.len)
		var/image/I = H.overlays_standing[n]
		if (!I)
			continue
		if (water)
			var/mutable_appearance/dry = new(I)
			dry.filters = null
			worn[dance_overlay_part(n)] += dry
		else
			worn[dance_overlay_part(n)] += I
	state.worn = worn["body"]
	state.head = worn["head"]
	state.l_held = worn["l_fore"]
	state.r_held = worn["r_fore"]
	state.skirts = H.dance_skirt_overlays()
	state.strapped = list()
	if (istype(H.r_hand, /obj/item/weapon/shield))
		state.strapped += "r"
	if (istype(H.l_hand, /obj/item/weapon/shield))
		state.strapped += "l"
	if (water)
		state.filters = filter(type = "alpha", icon = water, flags = MASK_INVERSE)
	return state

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

/obj/effect/dance_rig/body_layer()
	return creature_depth_true_layer(dancer)

// A dance no player can see keeps its time, unseen.
/obj/effect/dance_rig/watched()
	return dancer.limbs_seen()

/obj/effect/dance_rig/can_show()
	return dancer && dancer.limbs_can()

/obj/effect/dance_rig/hides_held()
	if (mode != LIMBS_DANCE)
		return FALSE
	if (dance == "freeze")
		return null // it holds the dance before it as it was, hands and all
	return !crew && (dance in dance_free_hands())

/obj/effect/dance_rig/level_hand()
	if (!dancer || (!dancer.r_hand && !dancer.l_hand))
		return null
	switch (mode)
		if (LIMBS_DANCE, LIMBS_ONCE, LIMBS_SEAT)
			return cup_side()
		if (LIMBS_GAIT)
			return cup_side() || light_side()
	return null

/obj/effect/dance_rig/held_turn(s, list/P, fore, sign)
	if (s == level_hand())
		return ..() - (dancer.lying ? 90 : 0)
	if (mode == LIMBS_ONCE && !(facing & (EAST | WEST)))
		// The wrist keeps a blade up and away from the face as the arm rises. A blow at the shield brings it across.
		return fore * -0.3
	return ..()

/obj/effect/dance_rig/more_joints(list/out, list/fists)
	if (!pieces["tune"])
		return
	var/playing = playing_music()
	for (var/s in fists)
		out["[s]_stick"] = playing ? stick_matrix(s, fists[s]) : matrix()
	out["tune"] = playing ? music_matrix(out) : matrix()

/obj/effect/dance_rig/place_more()
	place_music()

// Of a couple, whoever stands nearer the viewer is drawn a little above the other.
/obj/effect/dance_rig/pose_depth(list/P)
	return ..() + (partner ? partner_middle() : 0)

/obj/effect/dance_rig/pose_holder_key(list/P, list/other)
	. = ..()
	if (!. || (!holds.len && !dancer.lying && !pieces["tune"]))
		return
	if (holds.len)
		for (var/s in list("r", "l"))
			if (holds[s] && (P?["[s]_aim"] || other?["[s]_aim"]))
				var/obj/item/thing = s == "r" ? dancer.r_hand : dancer.l_hand
				var/image/I = held_images[s]
				if (!thing || !istype(I) || !isfile(I.icon))
					return null
				. += "[thing.type] [I.icon] [I.icon_state] [I.pixel_x],[I.pixel_y] "
	if (dancer.lying)
		. += "lying "
	// The instrument's piece stays on the rig once it has been played.
	if (pieces["tune"])
		. += "tune[playing_music() ? "[dancer.limb_music][limb_music_lie(dancer.limb_music_from)]" : ""] "

/obj/effect/dance_rig/start(new_mode, hold = 1, new_wrist = null, datum/limb_routine/what = null)
	if (new_mode != LIMBS_DANCE)
		leave_group()
	return ..()

/obj/effect/dance_rig/rest(time = 1.5)
	manner = null
	still_hammock()
	..()

// The pieces are see-through proof (RESET_ALPHA), which also keeps them out of the
// person's own hidden picture: on a turned view they would be drawn a second time, leaning.
/// Draws the pieces to a hidden picture of their own while depth images show this person.
/mob/living/human/creature_depth_hid()
	if (!dance_rig)
		return
	if (creature_depth_hidden)
		if (limbs_grouped)
			creature_depth_loose = FALSE
			limbs_grouped = FALSE
	else if (appearance_flags & KEEP_TOGETHER)
		// Kept in one piece with their own picture, which is see-through now, the limbs would not be seen either, as upstairs (loft_draw_together()).
		appearance_flags &= ~KEEP_TOGETHER
		limbs_grouped = TRUE
	dance_rig.to_picture(creature_depth_hidden)
	if (creature_depth_hidden)
		dance_rig.release_mob_target()
	else if (!dance_rig.hung)
		dance_rig.hang(TRUE)
		dance_rig.catch_up()
	creature_depth_retarget()

/mob/living/human/limbs_can_direct()
	if (lying || prone || buckled || color || (limb_rig ? limb_rig.kept_alpha : alpha) != 255 || world.time < body_motion_until)
		return FALSE
	var/matrix/T = transform
	if (T && (T.a != 1 || T.b != 0 || T.c != 0 || T.d != 0 || T.e != 1 || T.f != 0))
		return FALSE
	if (dance_rig?.crew && dance_rig.mode == LIMBS_DANCE)
		return FALSE // drawn directly, their place in the group shows, up to ten tiles off, and it doesn't turn or tilt with the floor
	return TRUE

/mob/living/human/creature_depth_view(d, direct = FALSE)
	if (!dance_rig || !dance_rig.is_picture)
		return null
	var/want_direct = direct && limbs_can_direct()
	return dance_rig.seen_from(dir2angle(d), TRUE, want_direct)

/mob/living/human/creature_depth_source(d)
	if (!dance_rig || !dance_rig.is_picture)
		return ..()
	var/obj/effect/dance_rig/seen = dance_rig.seen_from(dir2angle(d), TRUE, FALSE)
	return seen ? seen.render_target : ..()

/// Lets go of the rig and the controls when this person is deleted.
/mob/living/human/proc/limb_rig_drop()
	SET_WEAK(limb_helm, null)
	if (dance_rig)
		qdel(dance_rig)

/// Takes the dancer out of their couple or group.
/obj/effect/dance_rig/proc/leave_group()
	if (by)
		// The rig of a turned view lets go without breaking them up.
		SET_WEAK(partner, null)
		crew = null
		return
	if (partner)
		SET_WEAK_ON(partner, partner, null)
		SET_WEAK(partner, null)
	if (crew)
		crew.rigs -= src
		crew = null

/// Returns list(right, up) in tiles on the screen from this dancer to their partner.
/obj/effect/dance_rig/proc/partner_off()
	return partner ? free_view_screen_offset(partner.owner.x - dancer.x, partner.owner.y - dancer.y, by) : list(0, 0)

/// Returns how many pixels above this dancer's spot the middle of the couple is.
/obj/effect/dance_rig/proc/partner_middle()
	var/list/off = partner_off()
	return off[2] * 16

/// Returns TRUE while the dancer can go on.
/obj/effect/dance_rig/proc/can_go_on()
	if (QDELETED(src) || !dancer || !dancer.dance_can(dance_is_seated, dance_is_lounging))
		return FALSE
	// Their own steps end a dance; those the dance takes do not, nor the way of whatever carries them.
	// Walking off has started a gait by now (limb_moved), so a dancer found elsewhere on a craft was carried.
	if (dancer.loc == spot && dancer.step_x == spot_x && dancer.step_y == spot_y)
		return TRUE
	if (!dancer.limb_carried())
		return FALSE
	mark_spot()
	return TRUE

/// Returns TRUE when this person is aboard something that can carry them along: a seat, a hull, a deck or a roof.
/mob/living/human/proc/limb_carried()
	return buckled || (locate(/obj/structure/vehicleparts/frame) in loc) || (locate(/obj/structure/trains) in loc) // any storey: a ship carries its upper decks too

/// Remembers where the dancer stands, so that walking off ends the dance.
/obj/effect/dance_rig/proc/mark_spot()
	spot = dancer.loc
	spot_x = dancer.step_x
	spot_y = dancer.step_y

/// What the core plays when somebody dances. The rig itself knows the dance, the couple and the group.
/datum/limb_routine/dance
	hold = 0.45
	wrist = 0.3

/// Returns the routine all dancers share.
/proc/dance_routine()
	var/static/datum/limb_routine/dance/shared = null
	if (!shared)
		shared = new
	return shared

/datum/limb_routine/dance/new_round(obj/effect/dance_rig/R)
	if (R.crew)
		R.home = R.crew.home
	else if (R.home_dir != R.dancer.dir)
		// Someone who turns goes on dancing the new way.
		R.home_dir = R.dancer.dir
		R.home = limb_facing(R.home_dir)
	if (!R.rounds && !R.crew && R.dance == "crowd surf")
		R.surf_above()

/datum/limb_routine/dance/round_for(obj/effect/dance_rig/R)
	if (R.crew)
		return R.crew.steps_for(R)
	if (R.rounds && (R.dance in dance_single()))
		return null
	return dance_steps(R.dance, R)

/datum/limb_routine/dance/can_go_on(obj/effect/dance_rig/R)
	return R.can_go_on()

/datum/limb_routine/dance/on_cue(obj/effect/dance_rig/R, cue)
	R.dance_cue(cue)

/// Dances until something stops it. Rounds start from start_at, or join in with whoever nearby does the same dance.
/obj/effect/dance_rig/proc/dance_on(start_at = 0)
	manner = null
	strut_out = 0
	home_dir = 0
	dance_is_seated = (dance in dance_seated())
	dance_is_lounging = (dance in dance_lounging())
	mark_spot()
	dancer.human_tile_slide_claim() // before the first step of a dance that walks, which would jump otherwise
	perform(dance_routine(), beat, start_at || (!crew && !partner ? join_clock() : 0))

/mob/living/human/limbs_revealed()
	limbs_seen_checked = -100
	return ..()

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
	rise_from_ground(TRUE)
	if (dance_name == "crowd surf" && !dance_hands_on(loc, src) && !dance_hands_on(get_step(src, limb_facing(dir)), src))
		return FALSE // nobody to carry them
	var/obj/effect/dance_rig/R = limbs()
	R.leave_group()
	R.dance = dance_name
	R.beat = beat || initial(R.beat)
	if (dance_name in dance_couples())
		for (var/mob/living/human/H in range(1, src))
			var/obj/effect/dance_rig/other = H.dance_rig
			if (H != src && other && other.mode == LIMBS_DANCE && other.dance == dance_name && !other.partner && !other.crew)
				R.pair_with(other)
				break
	R.dance_on(start_at || (R.partner ? world.time : 0))
	return TRUE

/// Makes a couple of two people dancing a couple's dance beside each other: the first one leads, and both start again together.
/obj/effect/dance_rig/proc/pair_with(obj/effect/dance_rig/other)
	SET_WEAK(partner, other)
	SET_WEAK_ON(other, partner, src)
	other.leads = TRUE
	leads = FALSE
	other.pose = list()
	other.dance_on(world.time)
