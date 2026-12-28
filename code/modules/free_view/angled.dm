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
	if (M?.limb_rig)
		M.limb_rig.sync_viewed_rigs()

/datum/free_view/civ13/fv_bed_lying(mob/M)
	return tilt_bed_lying(M) ? M.buckled : null

/// Returns TRUE when this mob's limb view can render directly via I.vis_contents (no render_target FBO).
/mob/living/proc/limbs_can_direct()
	return FALSE

/mob/living/human/limbs_view_changed()
	creature_depth_retarget()

/mob/living/human/set_dir()
	. = ..()
	if (limb_stills || limb_rig?.breathing)
		limbs_turned()
