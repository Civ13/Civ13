// People on a turned screen, seen from the bearing it is turned to and not only from the nearest quarter.
//
// A person's icon has four ways, and the client picks the one for the quarter its map is turned to. For what lies between, the
// shared core puts a body together from the two ways beside it (core/core/modules/limbs/limb_between.dm): standing still it is
// one picture, moving it is limbs of its own. Every player's picture of a person is pointed at the one for their bearing.
// Animals, people lying down and clothes that can't be cut into limbs keep the quarter.

#define PERSON_STEP 22.5 // degrees between the ways people are drawn
#define PERSON_STEP_QUICK 45 // and while the view turns faster than PERSON_QUICK degrees a decisecond
#define PERSON_QUICK 2
#define PERSON_BUSY 70 // how full a tick, in percent, may be before the rest of a crowd waits for the next
#define PERSON_LEAST 8 // and how many of it each tick takes all the same
#define PERSON_OUT "out" // in person_sources: this player doesn't see them now, and the picture is empty

/datum/free_view
	var/list/person_sources = list() // creature = the hidden picture (render_target text) or direct view atom this player's picture of it shows, or PERSON_OUT
	var/person_way = null // the bearing people were last shown from
	var/person_turning = FALSE // whether the view was actively turning at that update
	var/person_run = 0 // which going over them is the last,
	var/person_busy = FALSE // and whether it is still under way

/// Returns the bearing people are shown from now.
/datum/free_view/proc/person_bearing()
	if (flat())
		return quarter
	var/quick = turn_time > 0 && rate > PERSON_QUICK && world.time < turn_start + turn_time
	return round(bearing_now(), quick ? PERSON_STEP_QUICK : PERSON_STEP) %% 360

/// Shows everybody from where the view has turned to, a crowd over several ticks. Called at every look.
/datum/free_view/proc/aim_people()
	set waitfor = FALSE
	var/turning = (turn_time > 0 && world.time < turn_start + turn_time) || !!leg_timer || abs(orbit_map_turn_fold(goal - bearing_now())) > 0.5
	var/way = "[person_bearing()] [quarter] [owner.mob?.see_invisible]" // the last says which storeys they see
	if (way == person_way && (person_busy || looks % 3))
		return // now and then all the same: a view that is not asked for is given up
	person_way = way
	person_turning = turning
	person_busy = TRUE
	var/run = ++person_run
	for (var/mob/M in person_sources)
		if (!creatures[M])
			person_sources -= M
			if (owner)
				M.limbs_left_between(owner.ckey)
	var/done = 0
	var/is_diag = !!(person_bearing() %% 90)
	for (var/mob/living/L in creatures)
		if (!(++done % PERSON_LEAST) && world.tick_usage > PERSON_BUSY)
			sleep(world.tick_lag)
			if (!owner || run != person_run)
				return
		if (creatures[L])
			aim_person(L, creatures[L])
			if (is_diag && L.limb_rig)
				var/ps = person_sources[L]
				if (istype(ps, /obj/effect/limb_between) || (istext(ps) && findtext(ps, "*limb-between-") == 1))
					L.limb_rig.sync_viewed_rigs()
	person_busy = FALSE

/// Returns whether creature L is kept out of this player's sight: on a storey they don't see, or behind a wall.
/datum/free_view/proc/person_hidden(mob/living/L)
	var/mob/M = owner.mob
	if (!M || L == M)
		return FALSE
	if (L.invisibility > M.see_invisible || owner.los_presenter?.images?[L])
		return TRUE
	if (!ishuman(M))
		return FALSE
	var/mob/living/human/H = M
	return !!H.loft_under_blanks?[L]

/// Empties the picture of creature L, which is out of this player's sight now. The client leaves out a hidden thing with its images, but not what hangs in the vis_contents of those, as limbs do that are drawn directly. One that fades has no such limbs.
/datum/free_view/proc/person_out(mob/living/L)
	var/image/I = creatures?[L]
	if (!I || fades[I] || person_sources[L] == PERSON_OUT)
		return
	person_sources[L] = PERSON_OUT
	I.overlays = null
	I.vis_contents = null
	if (owner)
		L.limbs_left_between(owner.ckey)

/// Shows creature L again if its picture was emptied: it has just come into sight.
/datum/free_view/proc/person_back(mob/living/L)
	if (creatures?[L] && person_sources[L] == PERSON_OUT)
		aim_person(L, creatures[L])

/// Points picture I of creature L at how L looks from here. The picture is in the middle of a movement while the view turns, and the client takes up what it draws then only with its next one, but what lies on it at once.
/datum/free_view/proc/aim_person(mob/living/L, image/I)
	if (!fades[I] && person_hidden(L))
		person_out(L)
		return
	var/bearing = person_bearing()
	var/want_direct = !fades[I] && L.limbs_can_direct()
	if (want_direct && clients.len > 1)
		for (var/client/C as anything in clients)
			if (C == owner)
				continue
			if (C.free_view)
				if (C.free_view.fades.len)
					var/image/CI = C.free_view.creatures[L]
					if (CI && C.free_view.fades[CI])
						want_direct = FALSE
						break
			else if (C.creature_depth_shown && C.creature_depth_shown[L])
				want_direct = FALSE
				break
	var/was_bed_between = owner.view_squash != 1 && tilt_bed_lying(L) && creature_is_between_limb(L)
	var/atom/movable/view = null
	if (bearing %% 90)
		view = L.creature_depth_between_view(bearing, quarter, owner.ckey, want_direct)
	else
		L.limbs_left_between(owner.ckey)
	if (!view)
		view = L.creature_depth_view(owner.creature_depth_top(), want_direct)
	var/is_direct = FALSE
	if (istype(view, /obj/effect/limb_rig))
		var/obj/effect/limb_rig/R = view
		is_direct = R.direct_vis
	else if (istype(view, /obj/effect/limb_between))
		var/obj/effect/limb_between/B = view
		is_direct = B.direct_vis
	else if (istype(view, /obj/effect/limb_still))
		var/obj/effect/limb_still/S = view
		is_direct = S.direct_vis
	if (is_direct)
		if (person_sources[L] == view)
			return
		person_sources[L] = view
		I.overlays = null
		I.vis_contents = list(view)
		if (clients.len > 1)
			for (var/client/C as anything in clients)
				if (C != owner && C.free_view)
					var/image/CI = C.free_view.creatures[L]
					if (CI && istext(C.free_view.person_sources[L]))
						C.free_view.aim_person(L, CI)
		if ((owner.view_squash != 1 && tilt_bed_lying(L) && creature_is_between_limb(L)) != was_bed_between)
			var/list/angles = leg_angles()
			run_creature(L, I, angles, leg_each(angles), list())
		return
	var/source = view ? view.render_target : null
	if (!source)
		source = L.creature_depth_source(owner.creature_depth_top())
	if (person_sources[L] == source)
		return
	person_sources[L] = source
	if (I.vis_contents.len)
		I.vis_contents = null
	var/mutable_appearance/seen = new
	seen.render_source = source
	seen.plane = FLOAT_PLANE
	seen.layer = FLOAT_LAYER
	seen.appearance_flags = PIXEL_SCALE
	I.overlays = list(seen, creature_depth_after())
	if ((owner.view_squash != 1 && tilt_bed_lying(L) && creature_is_between_limb(L)) != was_bed_between)
		var/list/angles = leg_angles()
		run_creature(L, I, angles, leg_each(angles), list())

/// Returns TRUE when this mob's limb view can render directly via I.vis_contents (no render_target FBO).
/mob/living/proc/limbs_can_direct()
	return FALSE

/// Returns the active limb view atom for quarter direction d, or null.
/mob/living/proc/creature_depth_view(d, direct = FALSE)
	return null

/// Returns the between-quarter view atom for bearing, or null.
/mob/living/proc/creature_depth_between_view(bearing, quarter, who, direct = FALSE)
	return null

/// Returns the hidden picture of this mob for a screen turned to bearing, whose map is turned to quarter, for player who, or null when it only has those for the quarters.
/mob/living/proc/creature_depth_between(bearing, quarter, who)
	return null

/mob/living/human/creature_depth_between(bearing, quarter, who)
	if ((lying && !tilt_bed_lying(src)) || !icon)
		return null
	return limbs_seen_between(bearing, quarter, who)

/mob/living/human/creature_depth_between_view(bearing, quarter, who, direct = FALSE)
	if ((lying && !tilt_bed_lying(src)) || !icon)
		return null
	return limbs_between_view(bearing, quarter, who, direct)

/mob/living/human/limbs_view_changed()
	creature_depth_retarget()

/mob/living/human/set_dir()
	. = ..()
	if (limb_stills)
		limbs_turned()

/obj/effect/limb_between
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	/// world.time until which lean_views() moves this view apart from the body it hangs on.
	var/tmp/lean_until = 0

/obj/effect/limb_still
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE

#undef PERSON_STEP
#undef PERSON_STEP_QUICK
#undef PERSON_QUICK
#undef PERSON_BUSY
#undef PERSON_LEAST
#undef PERSON_OUT
