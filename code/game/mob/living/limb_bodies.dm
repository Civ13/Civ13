// What any living body drawn with moving limbs needs from Civ13, a person (carbon/human/dancing.dm) or one of the
// Outbreak's dead (code/modules/outbreak/walker_limbs.dm): the rig's pictures on turned and tilted screens, and what the
// play-in-Discord page is told of it (code/modules/agent_control/agent_discord_limbs.dm).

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

/mob/living
	/// The kind of rig a body other than a person's has, or null for one without moving limbs.
	var/tmp/limb_rig_type = null

/// Returns what a body other than a person's looks like, for its rig, or null.
/mob/living/proc/limbs_look()
	return null

/// Returns TRUE when a turned view may show this body from an angle between two quarters.
/mob/living/proc/limbs_turnable()
	return FALSE

/mob/living/human/limbs_turnable()
	return icon && (!lying || tilt_bed_lying(src))

/// Returns the hidden picture of this mob for a screen turned to bearing, whose map is turned to quarter, for player who, or null when it only has those for the quarters.
/mob/living/proc/creature_depth_between(bearing, quarter, who)
	return limbs_turnable() ? limbs_seen_between(bearing, quarter, who) : null

/// Returns the between-quarter view atom for bearing, or null.
/mob/living/proc/creature_depth_between_view(bearing, quarter, who, direct = FALSE)
	return limbs_turnable() ? limbs_between_view(bearing, quarter, who, direct) : null

/// Returns TRUE when nothing but its limbs changes how this body is drawn: no colour, see-through or turn of its own.
/mob/living/proc/limbs_drawn_plain()
	if (color || (limb_rig ? limb_rig.kept_alpha : alpha) != 255)
		return FALSE
	var/matrix/T = transform
	return !T || (T.a == 1 && T.b == 0 && T.c == 0 && T.d == 0 && T.e == 1 && T.f == 0)

/mob/living/limbs_revealed()
	limbs_seen_checked = -100
	return ..()

// The pieces are see-through proof (RESET_ALPHA), which also keeps them out of the
// body's own hidden picture: on a turned view they would be drawn a second time, leaning.
/// Draws the pieces to a hidden picture of their own while depth images show this body.
/mob/living/creature_depth_hid()
	if (!limb_rig)
		return
	if (creature_depth_hidden)
		if (limbs_grouped)
			creature_depth_loose = FALSE
			limbs_grouped = FALSE
	else if (appearance_flags & KEEP_TOGETHER)
		// Kept in one piece with their own picture, which is see-through now, the limbs would not be seen either, as upstairs (loft_draw_together()).
		appearance_flags &= ~KEEP_TOGETHER
		limbs_grouped = TRUE
	limb_rig.to_picture(creature_depth_hidden)
	if (creature_depth_hidden)
		limb_rig.release_mob_target()
	else if (!limb_rig.hung)
		limb_rig.hang(TRUE)
		limb_rig.catch_up()
	creature_depth_retarget()

/// Draws this body with its own picture again, once its rig has gone.
/mob/living/proc/limbs_given_back()
	if (creature_depth_hidden && !render_target)
		render_target = "*creature-\ref[src]"
		appearance_flags |= KEEP_TOGETHER
	if (limbs_grouped)
		limbs_grouped = FALSE
		creature_depth_keep_together(TRUE)
	creature_depth_retarget()

/// Returns the active limb view atom for quarter direction d, or null.
/mob/living/proc/creature_depth_view(d, direct = FALSE)
	if (!limb_rig || !limb_rig.is_picture)
		return null
	var/want_direct = direct && limbs_can_direct()
	return limb_rig.seen_from(dir2angle(d), TRUE, want_direct)

/mob/living/creature_depth_source(d)
	if (!limb_rig || !limb_rig.is_picture)
		return ..()
	var/obj/effect/limb_rig/seen = limb_rig.seen_from(dir2angle(d), TRUE, FALSE)
	return seen ? seen.render_target : ..()

/mob/living/human/limbs_can_direct()
	if (lying || prone || buckled || world.time < body_motion_until || !limbs_drawn_plain())
		return FALSE
	if (dance_rig?.crew && dance_rig.mode == LIMBS_DANCE)
		return FALSE // drawn directly, their place in the group shows, up to ten tiles off, and it doesn't turn or tilt with the floor
	return TRUE

/// Drops the unused *creature render target on the body itself while a cut-up depth-hidden rig draws its own *limb-rig target or direct vis_contents.
/obj/effect/limb_rig/proc/release_mob_target()
	if (by || !owner || !cut_up || (!render_target && !direct_vis) || !owner.creature_depth_hidden)
		return
	owner.render_target = null
	owner.appearance_flags &= ~KEEP_TOGETHER

/// Restores the body's *creature render target if it is still depth-hidden.
/obj/effect/limb_rig/proc/restore_mob_target()
	if (by || !owner || !owner.creature_depth_hidden || owner.render_target)
		return
	owner.render_target = "*creature-\ref[owner]"
	owner.appearance_flags |= KEEP_TOGETHER
