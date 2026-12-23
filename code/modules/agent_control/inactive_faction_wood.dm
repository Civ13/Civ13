// Gather commissioned logs or make a plank using ordinary felling and the
// primitive sawmill. Only the actor's axe, freshly felled stock and blade
// belonging to the exact inactive slot can be used.

#define FACTION_WOOD_RETRY (5 SECONDS)
#define FACTION_WOOD_SIGHT 7
#define FACTION_WOOD_ROUTE 96
#define FACTION_WOOD_SCAN 8

/datum/agent_character/inactive_slot
	var/datum/faction_wood_work/faction_wood_plan

/proc/faction_work_handover(mob/user)
	if (!user || user.client || !agent_control.inactive_slot_jobs?.len)
		return null
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_job_for(user)
	return J?.faction_wood_plan?.wait_target ? J : null

// The ordinary timed-action boundary captures this assignment at entry and
// calls it again immediately before committing world effects.
/datum/agent_character/inactive_slot/handover_current(generation, force = FALSE)
	if (action != "complete_work_orders")
		return ..()
	var/datum/faction_wood_work/plan = faction_wood_plan
	return generation == queue_generation && plan?.wait_target && (force ? plan.allow_commit() : plan.still_authorized())

/datum/faction_wood_work
	should_save = FALSE
	var/datum/agent_character/inactive_slot/job
	var/obj/structure/noticeboard/board
	var/obj/structure/wild/tree/live_tree/tree
	var/obj/structure/sawmill/mill
	var/obj/item/weapon/material/axe
	var/obj/item/weapon/flint/blade
	var/obj/item/stack/material/wood/log
	var/atom/wait_target
	var/turf/wait_origin
	var/turf/wait_site
	var/generation
	var/order_id
	var/log_units = 1
	var/make_plank = FALSE
	var/epoch
	var/blade_uses
	var/estimated_travel
	var/ready_at_commit = FALSE
	var/phase = "fell"

/datum/faction_wood_work/proc/reachable(mob/living/human/H, atom/movable/target)
	return target && !QDELETED(target) && isturf(target.loc) && target.z == H.z && !storey_blocks(H, target) && H.Adjacent(target) && (target in view(1, H))

/datum/faction_wood_work/proc/safe_site(mob/living/human/H, turf/T)
	return isturf(T) && !T.density && inactive_flint_site(H, T)

/datum/faction_wood_work/proc/clean_yield_tile(atom/target, path)
	if (!target || !isturf(target.loc))
		return FALSE
	return !(locate(path) in target.loc)

/datum/faction_wood_work/proc/can_fell(mob/living/human/H)
	return !QDELETED(tree) && tree.invisibility <= H.see_invisible && tree.anchored && tree.health > 0 && !tree.stored_unit && safe_site(H, tree.loc) && clean_yield_tile(tree, /obj/item/stack/material/wood)

/datum/faction_wood_work/proc/mill_usable(mob/living/human/H)
	return !QDELETED(mill) && mill.invisibility <= H.see_invisible && mill.anchored && mill.is_primitive_mill() && safe_site(H, mill.loc) && crafting_recipe_allowed(H, "[mill.type]")

/datum/faction_wood_work/proc/own_blade()
	return !QDELETED(mill) && mill.inactive_blade_owner == job.owner && blade_uses > 0 && mill.flint_blade_uses == blade_uses && mill.primitive_epoch == epoch

/datum/faction_wood_work/proc/still_authorized()
	var/mob/living/human/H = job.body
	return H && !H.client && job.faction_wood_plan == src && job.queue_generation == generation && !QDELETED(board) && board.work_order_faction == H.civilization && !persistence_admission_changed(job.admission)

/datum/faction_wood_work/proc/allow_commit()
	if (!still_authorized() || !job.verify_custody(generation) || !still_authorized() || !job.work_order_survival_ready())
		return FALSE
	var/mob/living/human/H = job.body
	if (H.loc != wait_origin || !reachable(H, wait_target) || wait_target.loc != wait_site || !safe_site(H, H.loc))
		return FALSE
	if (wait_target == tree)
		ready_at_commit = can_fell(H) && (!make_plank || own_blade()) && H.get_active_hand() == axe && H.has_empty_hand()
	else if (wait_target == mill)
		ready_at_commit = mill_usable(H) && mill.inactive_blade_owner == job.owner && mill.primitive_busy && mill.primitive_epoch == epoch + 1 && mill.flint_blade_uses == blade_uses && log?.loc == H && H.item_is_in_hands(log) && log.amount == 1 && !log.onfire && clean_yield_tile(mill, /obj/item/stack/material/woodplank)
	return ready_at_commit

/datum/faction_wood_work/proc/backoff(reason)
	job.work_order_wait(generation, FACTION_WOOD_RETRY, reason)

/datum/faction_wood_work/proc/next_stage(stage, reason)
	phase = stage
	job.work_order_wait(generation, 1, reason)

/datum/faction_wood_work/proc/advance()
	var/mob/living/human/H = job.body
	var/atom/movable/target = phase == "fell" ? tree : mill
	if (!still_authorized() || (make_plank && (!mill_usable(H) || (phase != "fit" && !own_blade()))) || QDELETED(target) || target.invisibility > H.see_invisible || target.z != H.z || storey_blocks(H, target))
		job.faction_wood_plan = null
		backoff("The commissioned mill, blade, or work site changed. Checking orders again.")
		return
	if (!reachable(H, target))
		var/list/path = agent_route_search(H.loc, target.loc, 1, FALSE, FACTION_WOOD_ROUTE)
		if (path?.len >= 2 && job.work_order_route_step(path[2]))
			job.work_order_wait(generation, max(1, job.next_action - world.time), phase == "fell" ? "Walking to fell a tree for the order." : "Walking to the primitive mill.")
		else
			job.faction_wood_plan = null
			backoff("No safe route to the commissioned work site.")
		return

	switch (phase)
		if ("fit")
			if (!job.verify_custody(generation))
				return
			if (!still_authorized() || !job.work_order_survival_ready() || !can_fell(H) || !mill_usable(H) || !reachable(H, mill) || mill.flint_blade_uses || !mill.install_flint(blade, H))
				job.faction_wood_plan = null
				backoff("The mill needs an empty mount and the worker's own sharpened flint.")
				return
			epoch = mill.primitive_epoch
			blade_uses = mill.flint_blade_uses
			next_stage("fell", "Fitted the worker's flint blade.")
		if ("fell")
			fell(H)
		if ("cut")
			saw(H)

/datum/faction_wood_work/proc/fell(mob/living/human/H)
	if (!can_fell(H) || H.get_active_hand() != axe || !H.has_empty_hand())
		job.faction_wood_plan = null
		backoff("Felling needs a clear tree site, the axe in the active hand, and a free hand.")
		return
	job.status = "working"
	job.detail = "Felling a tree for the funded order."
	var/turf/site = tree.loc
	wait_target = tree
	wait_origin = H.loc
	wait_site = site
	ready_at_commit = FALSE
	H.use_by_hand(tree, axe)
	wait_target = null
	if (!still_authorized() || !job.current())
		return
	// The checked tile had no logs at the end of the wait. The ordinary
	// felling action places its yield before returning, without another wait.
	var/obj/item/stack/material/wood/yielded = storey_locate(/obj/item/stack/material/wood, site, H)
	if (!ready_at_commit || !QDELETED(tree) || !yielded || yielded.amount < 1)
		job.faction_wood_plan = null
		backoff("Felling was interrupted. No stock was collected.")
		return
	log = yielded.amount <= log_units ? yielded : yielded.split(log_units)
	if (!log || !H.put_in_hands(log))
		job.faction_wood_plan = null
		backoff("The log could not be picked up.")
		return
	log.update_icon()
	log.update_strings()
	if (!QDELETED(yielded))
		yielded.update_icon()
		yielded.update_strings()
	if (make_plank)
		next_stage("cut", "Carrying one log from the fell to the mill.")
	else
		job.faction_wood_plan = null
		next_stage("return", "Carrying the felled logs back to recheck the order.")

/datum/faction_wood_work/proc/saw(mob/living/human/H)
	if (log?.loc != H || !H.item_is_in_hands(log) || log.amount != 1 || !clean_yield_tile(mill, /obj/item/stack/material/woodplank))
		job.faction_wood_plan = null
		backoff("The primitive mill needs the commissioned log in hand and a clear collection tile.")
		return
	job.status = "working"
	job.detail = "Sawing the commissioned plank."
	var/turf/site = mill.loc
	wait_target = mill
	wait_origin = H.loc
	wait_site = site
	ready_at_commit = FALSE
	var/cut = mill.cut_primitive_log(log, H, TRUE)
	wait_target = null
	if (!still_authorized() || !job.current())
		return
	var/obj/item/stack/material/woodplank/plank = storey_locate(/obj/item/stack/material/woodplank, site, H)
	if (!cut || !ready_at_commit || !plank || plank.amount != 1 || !H.put_in_hands(plank))
		job.faction_wood_plan = null
		backoff("The cut was interrupted or its plank could not be picked up.")
		return
	job.faction_wood_plan = null
	next_stage("return", "Carrying the finished plank back to recheck the order.")

/datum/agent_character/inactive_slot/proc/plan_faction_wood(obj/structure/noticeboard/B, commodity = "planks")
	var/mob/living/human/H = body
	var/obj/item/weapon/material/axe = H.get_active_hand()
	if (!istype(axe) || !tree_chopping_tool(axe))
		return null
	var/datum/faction_wood_work/plan = new
	plan.job = src
	plan.board = B
	plan.generation = queue_generation
	plan.axe = axe
	var/scanned = 0
	var/mill_walk = 0
	plan.make_plank = commodity == "planks"
	if (plan.make_plank)
		mill_walk = plan.choose_mill(H)
		if (!mill_walk)
			return null
	else if (!H.has_empty_hand())
		return null
	var/tree_walk = 1e6
	for (var/obj/structure/wild/tree/live_tree/tree in view(FACTION_WOOD_SIGHT, H))
		if (++scanned > FACTION_WOOD_SCAN)
			break
		var/obj/structure/wild/tree/live_tree/previous = plan.tree
		plan.tree = tree
		var/list/path = plan.can_fell(H) ? agent_route_search(H.loc, tree.loc, 1, FALSE, FACTION_WOOD_ROUTE) : null
		if (path?.len && path.len < tree_walk)
			tree_walk = path.len
		else
			plan.tree = previous
	if (!plan.tree)
		return null
	plan.estimated_travel = tree_walk + (plan.mill ? mill_walk + get_dist(plan.mill, plan.tree) : 0)
	return plan

/datum/faction_wood_work/proc/choose_mill(mob/living/human/H)
	var/obj/item/weapon/flint/held_blade = H.get_inactive_hand()
	var/has_flint = istype(held_blade) && held_blade.sharpened
	var/scanned = 0
	var/nearest = 1e6
	var/obj/structure/sawmill/best
	var/reuse_blade = FALSE
	for (var/obj/structure/sawmill/candidate in view(FACTION_WOOD_SIGHT, H))
		if (++scanned > FACTION_WOOD_SCAN)
			break
		mill = candidate
		if (!mill_usable(H) || mill.primitive_busy || !clean_yield_tile(mill, /obj/item/stack/material/woodplank))
			continue
		var/can_reuse = H.has_empty_hand() && mill.inactive_blade_owner == job.owner && mill.flint_blade_uses > 0
		if (!can_reuse && (!has_flint || mill.flint_blade_uses))
			continue
		var/list/path = agent_route_search(H.loc, mill.loc, 1, FALSE, FACTION_WOOD_ROUTE)
		if (path?.len && path.len < nearest)
			best = candidate
			nearest = path.len
			reuse_blade = can_reuse
	mill = best
	if (!mill)
		return 0
	if (reuse_blade)
		epoch = mill.primitive_epoch
		blade_uses = mill.flint_blade_uses
	else
		blade = held_blade
		phase = "fit"
	return nearest

#undef FACTION_WOOD_RETRY
#undef FACTION_WOOD_SIGHT
#undef FACTION_WOOD_ROUTE
#undef FACTION_WOOD_SCAN
