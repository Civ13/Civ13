// Civ13 adapter for arbitrary-angle live mob views (core/core/modules/free_view/angled.dm).
// Core owns person_bearing(), aim_people(), and aim_person(); Civ13 provides mob limb hooks
// and bed-lying posture detection here.

/datum/free_view/civ13/fv_can_direct(mob/M)
	if (isliving(M))
		var/mob/living/L = M
		return L.limbs_can_direct()
	return FALSE

/datum/free_view/civ13/fv_person_view(mob/M, d, direct = FALSE)
	if (isliving(M))
		var/mob/living/L = M
		return L.creature_depth_view(d, direct)
	return null

/datum/free_view/civ13/fv_person_between_view(mob/M, bearing, q, who, direct = FALSE)
	if (isliving(M))
		var/mob/living/L = M
		return L.creature_depth_between_view(bearing, q, who, direct)
	return null

/datum/free_view/civ13/fv_person_left_between(mob/M, who)
	if (M)
		M.limbs_left_between(who)

/datum/free_view/civ13/fv_sync_mob_rigs(mob/M)
	if (ishuman(M))
		var/mob/living/human/H = M
		if (H.dance_rig)
			H.dance_rig.sync_viewed_rigs()

/datum/free_view/civ13/fv_bed_lying(mob/M)
	return tilt_bed_lying(M) ? M.buckled : null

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
