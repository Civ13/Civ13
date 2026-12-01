//Most of these are defined at this level to reduce on checks elsewhere in the code.
//Having them here also makes for a nice reference list of the various overlay-updating procs available

/// Rebuilds all of this mob's icons. Does nothing by default.
/mob/proc/regenerate_icons(refresh_hud = TRUE)		//TODO: phase this out completely if possible
	return

/// Rebuilds this mob's appearance without refreshing the HUD.
/mob/proc/regenerate_appearance()
	regenerate_icons(FALSE)

/// Updates this mob's icons. Does nothing by default.
/mob/proc/update_icons()
	return

/// Updates this mob's HUD. Does nothing by default.
/mob/proc/update_hud()
	return

/// Updates the overlay for the handcuffs. Does nothing by default.
/mob/proc/update_inv_handcuffed()
	return

/// Updates the overlay for the leg cuffs. Does nothing by default.
/mob/proc/update_inv_legcuffed()
	return

/// Updates the overlay for the back item. Does nothing by default.
/mob/proc/update_inv_back()
	return

/// Updates the overlay for the left hand item. Does nothing by default.
/mob/proc/update_inv_l_hand()
	return

/// Updates the overlay for the right hand item. Does nothing by default.
/mob/proc/update_inv_r_hand()
	return

/// Updates the overlay for the mask. Does nothing by default.
/mob/proc/update_inv_wear_mask()
	return

/// Updates the overlay for the suit. Does nothing by default.
/mob/proc/update_inv_wear_suit()
	return

/// Updates the overlay for the uniform. Does nothing by default.
/mob/proc/update_inv_w_uniform()
	return

/// Updates the overlay for the belt. Does nothing by default.
/mob/proc/update_inv_belt()
	return

/// Updates the overlay for the head item. Does nothing by default.
/mob/proc/update_inv_head()
	return

/// Updates the overlay for the eyewear. Does nothing by default.
/mob/proc/update_inv_eyes()
	return
/// Updates the overlay for the shoulder item. Does nothing by default.
/mob/proc/update_inv_shoulder()
	return
/// Updates the overlay for the gloves. Does nothing by default.
/mob/proc/update_inv_gloves()
	return

/// Updates the mutation overlays. Does nothing by default.
/mob/proc/update_mutations()
	return

/// Updates the overlay for the ID. Does nothing by default.
/mob/proc/update_inv_wear_id()
	return

/// Updates the overlay for the shoes. Does nothing by default.
/mob/proc/update_inv_shoes()
	return

/// Updates the overlay for the pocket items. Does nothing by default.
/mob/proc/update_inv_pockets()
	return

/// Updates the overlay for the ear items. Does nothing by default.
/mob/proc/update_inv_ears()
	return

/// Updates the targeting display. Does nothing by default.
/mob/proc/update_targeted()
	return
