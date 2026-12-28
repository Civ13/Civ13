// What Civ13's water mirrors in the 2.5D view (core/core/modules/free_view/mirrors.dm). Its water lies on WATER_LAYER.

#define WATER_MIRROR_ALPHA 115

/datum/free_view/civ13/fv_mirror_alpha()
	return !owner.prefs || owner.is_preference_enabled(/datum/client_preference/water_reflections) ? WATER_MIRROR_ALPHA : 0

/datum/free_view/civ13/fv_mirror_foot(atom/A)
	var/mob/living/human/H = A
	return istype(H) && !H.gun_hatch_mask_state() ? water_line_height(H.water_mask_state()) : 0

#undef WATER_MIRROR_ALPHA
