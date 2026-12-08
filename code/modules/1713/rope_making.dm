// An optional dressed-fibre/yarn/laid-rope route. Quantities and times are game tuning.
// Existing grass twine, tow twine and raw-plant recipes remain independent.
/// Returns TRUE when user can reach target and no save is running, so rope work may continue.
/proc/rope_worker_ready(mob/user, atom/target)
	return !persistence_save_in_progress && !persistence_active_operation && flax_worker_can_reach(user, target) && !QDELETED(target) && !QDELETED(user)

/// Returns TRUE when user is a human holding item I in either hand.
/proc/rope_held(mob/user, obj/item/I)
	return ishuman(user) && I && I.loc == user && (user:l_hand == I || user:r_hand == I)

/// Moves held item I from user into target. Returns TRUE if it ended up there.
/proc/rope_transfer_held(mob/user, obj/item/I, atom/target)
	var/mob/living/H = user
	return istype(H) && H.transfer_held_item_to(I, target) && I.loc == target

/// Waits for delay while this mob works on target. Returns TRUE if not interrupted.
/mob/proc/rope_making_wait(delay, atom/target)
	return do_after(src, delay, target)

/obj/item/stack/material/hemp/verb/tie_hemp_bundle()
	set name = "Tie Hemp Bundle"
	set category = "Object"
	set src in usr
	tie_rope_bundle(usr)

/// Ties hemp into a rope bundle for user. Returns TRUE on success.
/obj/item/stack/material/hemp/proc/tie_rope_bundle(mob/user)
	if (!crafting_node_allowed(user, "basic_tools")) return FALSE
	if (!rope_worker_ready(user, src) || !rope_held(user, src) || amount < 2)
		return FALSE
	var/turf/T = get_turf(user)
	if (!use(2))
		return FALSE
	var/obj/item/hemp_rope_bundle/B = new(T)
	user.put_in_any_hand_if_possible(B)
	return TRUE

/obj/item/hemp_rope_bundle
	name = "hemp rope-making bundle"
	desc = "Two paid portions of hemp. Use on fresh water to ret; then load into a hemp dressing bench to dry, break, scutch and comb. Right-click a submerged bundle and choose Recover Hemp Bundle with a free hand to recover it and cancel retting, even in unsuitable water."
	icon = 'icons/obj/materials.dmi'
	icon_state = "hemp"
	w_class = ITEM_SIZE_NORMAL
	var/stage = 0
	var/tmp/working = FALSE
	var/tmp/retting_epoch = 0

/obj/item/hemp_rope_bundle/persistence_runtime_var(key)
	if (key == "retting_epoch")
		return TRUE
	return key == "working" || ..()

/// Returns TRUE when the bundle's stage is a valid whole number from 0 to 4.
/obj/item/hemp_rope_bundle/proc/valid_stage()
	return isnum(stage) && stage == round(stage) && stage >= 0 && stage <= 4

/obj/item/hemp_rope_bundle/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !rope_held(user, src) || !rope_worker_ready(user, target) || !istype(target, /turf/floor/beach/water))
		return
	var/turf/floor/beach/water/W = target
	if (working || stage != 0 || W.salty || W.radiation > 0 || !is_liquid_water(W))
		return
	if (!rope_transfer_held(user, src, W))
		return
	ret(user, W)

/obj/item/hemp_rope_bundle/attack_hand(mob/user)
	if (stage == 0 && istype(loc, /turf/floor/beach/water))
		return ret(user, loc)
	return ..()

/obj/item/hemp_rope_bundle/verb/recover_hemp_bundle()
	set name = "Recover Hemp Bundle"
	set category = "Object"
	set src in view(1)
	recover_bundle(usr)

/// Lets user recover the bundle from the water into their hand. Returns TRUE on success.
/obj/item/hemp_rope_bundle/proc/recover_bundle(mob/user)
	if (!ishuman(user) || !rope_worker_ready(user, src) || !user.canmove || !user.can_use_hands() || !istype(loc, /turf/floor/beach/water))
		return FALSE
	if (!user.put_in_any_hand_if_possible(src, prioritize_active_hand = TRUE) || !rope_held(user, src))
		to_chat(user, SPAN_WARNING("You need a free, usable hand to recover the bundle."))
		return FALSE
	// Recovery retires this wait even if the bundle is returned to the same water.
	// A stale waiter must not clear a replacement wait's working lock.
	retting_epoch++
	working = FALSE
	to_chat(user, SPAN_NOTICE("You recover the hemp bundle and cancel its retting work. Completed preparation is retained."))
	return TRUE

/// Rets the bundle in fresh water W for user. Returns TRUE on success.
/obj/item/hemp_rope_bundle/proc/ret(mob/user, turf/floor/beach/water/W)
	if (!crafting_node_allowed(user, "basic_tools")) return FALSE
	if (working || !valid_stage() || stage != 0 || !rope_worker_ready(user, src) || !is_liquid_water(W) || loc != W || W.salty || W.radiation > 0)
		return FALSE
	working = TRUE
	var/epoch = ++retting_epoch
	var/datum/admission = persistence_admission_identity
	var/completed = user.rope_making_wait(300, src)
	if (QDELETED(src))
		return FALSE
	if (retting_epoch != epoch)
		return FALSE
	working = FALSE
	if (!completed || !crafting_node_allowed(user, "basic_tools") || !rope_worker_ready(user, src) || admission != persistence_admission_identity || loc != W || !is_liquid_water(W) || W.salty || W.radiation > 0 || stage != 0)
		return FALSE
	stage = 1
	to_chat(user, SPAN_NOTICE("The hemp is retted. Recover it for drying and dressing at a hemp dressing bench."))
	return TRUE

/obj/item/hemp_rope_bundle/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("Completed preparation stages: [stage]/5 (retting, drying, breaking, scutching, combing)."))

/obj/structure/hemp_dressing_bench
	name = "hemp dressing bench"
	desc = "A hand-worked brake, scutching board and comb. Load a retted hemp bundle; use by hand to dry, break woody stems, scutch away shives, then comb the fibres. Drag onto yourself to recover the batch."
	icon = 'icons/obj/hemp_bench.dmi'
	icon_state = "hemp_bench"
	anchored = TRUE
	density = TRUE
	var/tmp/working = FALSE

/obj/structure/hemp_dressing_bench/persistence_runtime_var(key)
	return key == "working" || ..()

// Shows the loaded bundle by its finished stages (hemp_bench_1 to hemp_bench_4) and the stage being worked.
/obj/structure/hemp_dressing_bench/update_icon()
	icon = initial(icon)
	var/obj/item/hemp_rope_bundle/B = locate() in contents
	if (!B || QDELETED(B))
		icon_state = "hemp_bench"
	else
		icon_state = "hemp_bench_[max(1, min(4, round(B.stage)))][working ? "_work" : ""]"

/obj/structure/hemp_dressing_bench/after_load()
	..()
	update_icon()

/obj/structure/hemp_dressing_bench/Entered(atom/movable/AM, atom/old_loc, special_event)
	..()
	update_icon()

/obj/structure/hemp_dressing_bench/Exited(atom/movable/AM, atom/new_loc)
	..()
	update_icon()

/obj/structure/hemp_dressing_bench/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/hemp_rope_bundle))
		return ..()
	var/obj/item/hemp_rope_bundle/B = W
	if (working || contents.len || !rope_worker_ready(user, src) || !rope_held(user, B) || B.working || !B.valid_stage() || B.stage < 1)
		return
	rope_transfer_held(user, B, src)

/obj/structure/hemp_dressing_bench/attack_hand(mob/user)
	return dress(user)

/// Lets user dress the hemp bundle on the bench. Returns TRUE on success.
/obj/structure/hemp_dressing_bench/proc/dress(mob/user)
	if (!crafting_node_allowed(user, "basic_tools")) return FALSE
	var/obj/item/hemp_rope_bundle/B = locate() in contents
	if (working || !B || B.working || !B.valid_stage() || B.stage < 1 || !isturf(loc) || !anchored || !rope_worker_ready(user, src))
		return FALSE
	working = TRUE
	var/old_stage = B.stage
	var/turf/site = loc
	var/datum/admission = persistence_admission_identity
	update_icon()
	var/completed = user.rope_making_wait(100, src)
	if (!completed || !crafting_node_allowed(user, "basic_tools") || !rope_worker_ready(user, src) || admission != persistence_admission_identity || loc != site || !anchored || !B || QDELETED(B) || B.loc != src || B.stage != old_stage)
		working = FALSE
		update_icon()
		return FALSE
	B.stage++
	if (B.stage == 5)
		qdel(B)
		new /obj/item/stack/dressed_hemp(site, 2, FALSE)
	else
		var/list/steps = list("retted", "dried", "broken", "scutched")
		to_chat(user, SPAN_NOTICE("The hemp has been [steps[B.stage]]. Use the bench again for the next stage."))
	working = FALSE
	update_icon()
	return TRUE

/obj/structure/hemp_dressing_bench/MouseDrop(atom/over_object)
	var/mob/user = usr
	if (over_object == user && !working && rope_worker_ready(user, src))
		release_rope_material()

/// Releases the bench's rope material onto the ground.
/obj/structure/hemp_dressing_bench/proc/release_rope_material()
	rope_release_material(src, /obj/item/hemp_rope_bundle)

/obj/structure/hemp_dressing_bench/Destroy()
	release_rope_material()
	return ..()

/obj/structure/hemp_dressing_bench/Del()
	release_rope_material()
	return ..()

/obj/item/stack/dressed_hemp
	name = "dressed hemp fibres"
	desc = "Retted, dried, broken, scutched and combed hemp. Hold this and a hand spindle; use the spindle on the fibres to spin rope yarn."
	icon = 'icons/obj/materials.dmi'
	icon_state = "hemp"
	singular_name = "portion of dressed hemp"
	max_amount = 20

/obj/item/rope_spindle
	name = "hand spindle"
	desc = "Spins one portion of dressed hemp or flax tow into one bundle of rope yarn. Hold the spindle and fibres in opposite hands and use it on the fibres."
	icon = 'icons/obj/items.dmi'
	icon_state = "dropspindle"
	w_class = ITEM_SIZE_SMALL
	var/tmp/spinning = FALSE

/obj/item/rope_spindle/persistence_runtime_var(key)
	return key == "spinning" || ..()

/obj/item/rope_spindle/afterattack(atom/target, mob/user, proximity)
	if (proximity && istype(target, /obj/item/stack))
		spin(user, target)

/// Spins fibre F into rope yarn for user. Returns TRUE on success.
/obj/item/rope_spindle/proc/spin(mob/user, obj/item/stack/F)
	if (!crafting_node_allowed(user, "basic_tools")) return FALSE
	var/product
	if (F && F.type == /obj/item/stack/dressed_hemp)
		product = /obj/item/stack/rope_yarn/hemp
	else if (F && F.type == /obj/item/stack/flax_tow)
		product = /obj/item/stack/rope_yarn/flax
	else
		return FALSE
	if (spinning || !rope_worker_ready(user, src) || !rope_held(user, src) || !rope_held(user, F) || F.amount < 1)
		return FALSE
	spinning = TRUE
	var/datum/admission = persistence_admission_identity
	var/completed = user.rope_making_wait(50, F)
	if (!completed || !crafting_node_allowed(user, "basic_tools") || !rope_worker_ready(user, src) || admission != persistence_admission_identity || !rope_held(user, src) || !rope_held(user, F) || QDELETED(F) || F.amount < 1)
		spinning = FALSE
		return FALSE
	var/turf/T = get_turf(user)
	spinning = FALSE
	if (!F.use(1))
		return FALSE
	new product(T, 1, FALSE)
	return TRUE

/obj/item/stack/rope_yarn
	name = "rope yarn"
	desc = "Spun fibre for laid rope. Combine at least four matching yarn bundles into one held stack, then use that stack on an empty ropewalk."
	icon = 'icons/obj/materials.dmi'
	icon_state = "rope"
	singular_name = "bundle of rope yarn"
	max_amount = 20

/obj/item/stack/rope_yarn/hemp
	name = "hemp rope yarn"
	color = "#A3946E"

/obj/item/stack/rope_yarn/flax
	name = "flax rope yarn"
	color = "#C0AA74"

/obj/item/laid_rope_work
	name = "loaded rope-making batch"
	desc = "Four equal yarn bundles. Resume in an empty ropewalk. Completed strand-twisting survives removal; final laying twists in the opposite direction."
	icon = 'icons/obj/materials.dmi'
	icon_state = "rope"
	var/stage = 0

/obj/item/laid_rope_work/hemp
	name = "hemp rope-making batch"

/obj/item/laid_rope_work/flax
	name = "flax rope-making batch"

/// Returns TRUE when this laid rope work has a valid type and stage.
/obj/item/laid_rope_work/proc/valid_stage()
	return (type == /obj/item/laid_rope_work/hemp || type == /obj/item/laid_rope_work/flax) && isnum(stage) && stage == round(stage) && stage >= 0 && stage <= 1

/obj/item/laid_rope_work/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("[stage == 1 ? "Strands twisted under tension; ready for counter-laying." : "Four yarn bundles loaded; strands await twisting."]"))

/obj/structure/ropewalk
	name = "hand ropewalk"
	desc = "A hand-powered rope-making frame with a tensioned movable end. Combine four matching hemp or flax yarn bundles into one held stack, then use that stack on the empty frame. Use once to twist the four strands under tension, then again to lay them together in the opposite direction. Drag onto yourself to recover unfinished work."
	icon = 'icons/obj/rope_tools.dmi'
	icon_state = "ropewalk"
	anchored = TRUE
	density = TRUE
	var/tmp/working = FALSE

/obj/structure/ropewalk/persistence_runtime_var(key)
	return key == "working" || ..()

/obj/structure/ropewalk/update_icon()
	icon = initial(icon)
	var/obj/item/laid_rope_work/B = locate() in contents
	if (!B || QDELETED(B))
		icon_state = "ropewalk"
	else if (B.stage == 1)
		icon_state = working ? "ropewalk_lay" : "ropewalk_twisted"
	else
		icon_state = working ? "ropewalk_twist" : "ropewalk_loaded"

/obj/structure/ropewalk/after_load()
	..()
	update_icon()

/obj/structure/ropewalk/Entered(atom/movable/AM, atom/old_loc, special_event)
	..()
	update_icon()

/obj/structure/ropewalk/Exited(atom/movable/AM, atom/new_loc)
	..()
	update_icon()

/obj/structure/ropewalk/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/rope_yarn) || istype(W, /obj/item/laid_rope_work))
		return load_yarn(user, W)
	return ..()

/// Loads yarn W into the ropewalk for user. Returns TRUE on success.
/obj/structure/ropewalk/proc/load_yarn(mob/user, obj/item/W)
	if (working || contents.len || !anchored || !isturf(loc) || !rope_worker_ready(user, src) || !rope_held(user, W))
		return FALSE
	if (istype(W, /obj/item/laid_rope_work))
		var/obj/item/laid_rope_work/B = W
		return B.valid_stage() && rope_transfer_held(user, B, src)
	var/batch_type
	if (W.type == /obj/item/stack/rope_yarn/hemp)
		batch_type = /obj/item/laid_rope_work/hemp
	else if (W.type == /obj/item/stack/rope_yarn/flax)
		batch_type = /obj/item/laid_rope_work/flax
	else
		return FALSE
	var/obj/item/stack/rope_yarn/Y = W
	if (Y.amount < 4 || !Y.use(4))
		return FALSE
	new batch_type(src)
	update_icon()
	return TRUE

/obj/structure/ropewalk/attack_hand(mob/user)
	return lay_rope(user)

/// Lays the loaded yarn into rope on the ropewalk for user. Returns TRUE on success.
/obj/structure/ropewalk/proc/lay_rope(mob/user)
	var/obj/item/laid_rope_work/B = locate() in contents
	if (working || !B || !B.valid_stage() || !anchored || !isturf(loc) || !rope_worker_ready(user, src))
		return FALSE
	working = TRUE
	var/old_stage = B.stage
	var/turf/site = loc
	var/datum/admission = persistence_admission_identity
	update_icon()
	var/completed = user.rope_making_wait(100, src)
	if (!completed || !rope_worker_ready(user, src) || admission != persistence_admission_identity || loc != site || !anchored || !B || QDELETED(B) || B.loc != src || B.stage != old_stage)
		working = FALSE
		update_icon()
		return FALSE
	if (B.stage == 0)
		B.stage = 1
		to_chat(user, SPAN_NOTICE("You twist four strands under tension. Use the ropewalk again to lay them together in the opposite direction."))
	else
		// Retire the paid batch before output; no callback can replay it.
		qdel(B)
		new /obj/item/stack/material/rope(site, 4, FALSE)
		to_chat(user, SPAN_NOTICE("You counter-lay the strands into four usable coils of rope."))
	working = FALSE
	update_icon()
	return TRUE

/obj/structure/ropewalk/MouseDrop(atom/over_object)
	var/mob/user = usr
	if (over_object == user && !working && rope_worker_ready(user, src))
		release_rope_material()

/// Releases the ropewalk's rope material onto the ground.
/obj/structure/ropewalk/proc/release_rope_material()
	rope_release_material(src, /obj/item/laid_rope_work)

/obj/structure/ropewalk/Destroy()
	release_rope_material()
	return ..()

/obj/structure/ropewalk/Del()
	release_rope_material()
	return ..()

/// Moves batches of batch_type from the rope station onto its tile.
/proc/rope_release_material(obj/structure/station, batch_type)
	var/turf/site = get_turf(station)
	if (!site)
		return
	for (var/obj/item/batch in station.contents)
		if (istype(batch, batch_type))
			batch.forceMove(site)
