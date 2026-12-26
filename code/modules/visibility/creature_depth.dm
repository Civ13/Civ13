// Civ13 adapter for shared per-screen creature depth ordering (core/core/modules/free_view/creature_depth.dm).
// Core owns depth keys, hidden-mob lifecycle, client refreshes, and creature_depth_update().
// Civ13 supplies band/fit helpers, save cleanup, and mob/client hooks here and in core_hooks_civ13.dm.

/// Returns the layer around which creatures on layer own are ordered: people up on a storey are over its floor, those on top of a vehicle over that, everyone else on the ground.
/proc/creature_depth_band(own)
	return core_hooks().creature_depth_band(own)

/// Returns TRUE when M can be drawn through depth images.
/proc/creature_depth_fits(mob/living/M)
	return core_hooks().creature_depth_fits(M)

/// Returns the direction at the top of this client's screen, to the nearest quarter.
/client/proc/creature_depth_top()
	return free_view ? angle2dir(free_view.quarter) : dir

/// Returns the hidden picture this mob is drawn to while depth images show it, as players see it who have d at the top of their screen.
/mob/proc/creature_depth_source(d = NORTH)
	return render_target

/// Called when this mob has just begun to be drawn through depth images, or has just stopped.
/mob/proc/creature_depth_hid()
	return

// A save keeps the creature as it draws itself; the next pass hides it again.
/mob/before_save()
	. = ..()
	creature_depth_show()
