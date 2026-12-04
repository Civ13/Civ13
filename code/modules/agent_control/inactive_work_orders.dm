// Workshop orders and live references are runtime-only.
// The slot that designated a chest or installed a saw blade and completed
// ordinary chest contents persist under the existing world-save rules.

/mob/living/human/var/tmp/obj/structure/storage_container/log_chest/inactive_work_chest
/obj/structure/storage_container/log_chest/var/inactive_work_owner
/obj/structure/sawmill/var/inactive_blade_owner

/obj/structure/storage_container/log_chest/update_icon()
	..()
	if (!inactive_work_owner)
		return
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs?[owner_key_account(inactive_work_owner)]
	if (J?.work_chest == src && J.waiting_for_stock && J.still_registered() && J.work_log_stock() < J.log_target)
		J.waiting_for_stock = FALSE
		J.schedule_work(1 SECOND)

/proc/inactive_work_quantity(value, limit)
	return isnum(value) && value == round(value) && value >= 1 && value <= limit

/proc/inactive_work_reachable(mob/living/human/H, atom/movable/target)
	if (!H || !target || QDELETED(target) || !isturf(H.loc) || !isturf(target.loc))
		return FALSE
	var/turf/T = target.loc
	var/turf/origin = H.loc
	return !T.density && T.z == origin.z && abs(T.x - origin.x) + abs(T.y - origin.y) <= 1 && H.TurfAdjacent(T) && target.invisibility <= H.see_invisible && (target in view(1, H)) && inactive_flint_site(H, T) && inactive_flint_site(H, origin)

/proc/inactive_work_chest_ready(mob/living/human/H, obj/structure/storage_container/log_chest/chest)
	return chest && H?.inactive_work_chest == chest && H.persistence_owner_ckey == chest.inactive_work_owner && inactive_work_reachable(H, chest) && !host_lock(chest)

/obj/structure/storage_container/log_chest/verb/designate_inactive_work()
	set name = "Designate Work Chest"
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	var/client/C = H?.client
	if (!istype(H) || !C || H.incapacitated() || !inactive_slot_world_key() || !inactive_work_reachable(H, src))
		return
	var/owner = C.owner_key()
	if (!owner || H.persistence_owner_ckey != owner || agent_player_link_refusal(owner, null, TRUE))
		to_chat(H, SPAN_WARNING("Play the verified character that will use this work chest."))
		return
	if (H.inactive_work_chest == src)
		inactive_work_owner = null
		H.inactive_work_chest = null
		to_chat(H, SPAN_NOTICE("This chest is no longer designated for inactive work."))
		return
	if (host_lock(src) || (inactive_work_owner && inactive_work_owner != owner) || (!inactive_work_owner && length(stored_items())))
		to_chat(H, SPAN_WARNING("Choose your previous unlocked chest or an empty, unlocked hewn log chest that has not been designated."))
		return
	var/obj/structure/storage_container/log_chest/previous = H.inactive_work_chest
	if (previous?.inactive_work_owner == owner)
		previous.inactive_work_owner = null
	inactive_work_owner = owner
	H.inactive_work_chest = src
	to_chat(H, SPAN_NOTICE("This character will use this chest for inactive wood and plank orders. Leave them in reach of the chest and trees. To queue planks, fit a blade in a nearby primitive sawmill while playing this character."))

/datum/agent_character/inactive_slot
	var/obj/structure/storage_container/log_chest/work_chest
	var/turf/work_origin
	var/work_timer
	var/work_backoff = 0
	var/waiting_for_stock = FALSE
	var/log_target
	var/logs_gathered = 0
	var/planks_cut = 0
	var/list/cut_orders
	var/obj/item/stack/material/wood/work_logs
	var/recorded_logs = 0
	var/log_landing_sequence
	var/obj/item/stack/material/woodplank/work_planks
	var/obj/item/stack/bark/work_bark

/datum/agent_character/inactive_slot/proc/stop_work_timer()
	if (work_timer)
		deltimer(work_timer)
		work_timer = null

/datum/agent_character/inactive_slot/proc/schedule_work(delay)
	if (!work_timer && still_registered())
		work_timer = addtimer(CALLBACK(src, PROC_REF(advance_work)), delay, TIMER_STOPPABLE)

/datum/agent_character/inactive_slot/proc/work_detail(reason)
	var/pending = 0
	for (var/count in cut_orders)
		pending += count
	return "[reason] Logs gathered: [logs_gathered]. Planks cut: [planks_cut]. Planks queued: [pending]. Log target: [log_target]."

/datum/agent_character/inactive_slot/proc/queue_planks(quantity)
	if (action != "wood_orders" || !current())
		return "Start wood orders on that slot first."
	if (!inactive_work_quantity(quantity, 40) || length(cut_orders) >= 4)
		return "Queue up to four orders of 1 to 40 planks."
	LAZYINITLIST(cut_orders)
	cut_orders += quantity
	detail = work_detail("Plank order queued.")
	if (status == "waiting")
		waiting_for_stock = FALSE
		stop_work_timer()
		work_backoff = 0
		schedule_work(1 SECOND)
	return null

/datum/agent_character/inactive_slot/proc/work_safety_reason()
	var/mob/living/human/H = body
	if (persistence_admission_blocked())
		return "Waiting for the world save or recovery to finish."
	if (H.loc != work_origin)
		return "Waiting for the assigned character to be back at the work site."
	if (H.resting || !H.in_mood() || H.health < H.maxHealth * 0.75 || H.nutrition < H.max_nutrition * 0.2 || H.water < H.max_water * 0.2 || H.getStat("stamina") < 10 || length(click_route_hostiles_near(H)))
		return "Resting or waiting for safe conditions."
	if (!inactive_work_chest_ready(H, work_chest))
		return "Waiting for the designated chest to be reachable and unlocked."
	return null

/datum/agent_character/inactive_slot/proc/work_storage()
	// A withdrawn or altered log pile loses its production authorization.
	var/obj/item/weapon/storage/internal/holder = work_chest.ensure_storage()
	if (work_logs && (QDELETED(work_logs) || work_logs.loc != holder || work_logs.amount != recorded_logs || work_logs.landing_sequence != log_landing_sequence || work_logs.onfire))
		work_logs = null
		recorded_logs = 0
	return holder

/// Fixed log-chest outputs use normal item sizes and capacity. A spent input still occupies its slot at admission.
/datum/agent_character/inactive_slot/proc/work_has_room(slots_needed, space_needed)
	var/obj/item/weapon/storage/internal/holder = work_storage()
	return holder.shown_contents_count() + slots_needed <= holder.storage_slots && work_chest.storage_used_space() + space_needed <= holder.max_storage_space

/datum/agent_character/inactive_slot/proc/eligible_work_tree(obj/structure/wild/tree/live_tree/tree)
	return tree && (tree.type == /obj/structure/wild/tree/live_tree || tree.type == /obj/structure/wild/tree/live_tree/snow) && tree.anchored && tree.health > 0 && !tree.stored_unit && inactive_work_reachable(body, tree)

/datum/agent_character/inactive_slot/proc/can_store_logs(obj/structure/wild/tree/live_tree/tree)
	work_storage()
	return (work_logs && recorded_logs + tree.log_yield() <= work_logs.max_amount) || work_has_room(1, 4)

/datum/agent_character/inactive_slot/proc/verify_work_commit(generation)
	return !persistence_admission_changed(admission) && verify_custody(generation) && !persistence_admission_changed(admission)

/datum/agent_character/inactive_slot/proc/finish_work_tree(obj/structure/wild/tree/live_tree/tree, generation, obj/item/tool)
	var/mob/living/human/H = body
	if (!verify_work_commit(generation) || QDELETED(tool) || tool.loc != H || (H.l_hand != tool && H.r_hand != tool) || !tree_chopping_tool(tool) || work_safety_reason() || !eligible_work_tree(tree) || !can_store_logs(tree))
		return FALSE
	var/obj/item/weapon/storage/internal/holder = work_storage()
	var/obj/item/stack/material/wood/pile = work_logs && recorded_logs + tree.log_yield() <= work_logs.max_amount ? work_logs : null
	logs_gathered += tree.log_yield()
	tree.health = 0
	work_logs = tree.finish_felling(holder, pile)
	recorded_logs = work_logs.amount
	log_landing_sequence = work_logs.landing_sequence
	storage_note_inserted(work_logs, body)
	holder.update_icon()
	return TRUE

/datum/agent_character/inactive_slot/proc/can_cut_order(obj/structure/sawmill/mill, obj/item/stack/material/wood/logs)
	var/mob/living/human/H = body
	if (!length(cut_orders) || work_safety_reason() || !inactive_work_reachable(H, mill) || !mill.is_primitive_mill() || mill.inactive_blade_owner != owner || (H.l_hand && H.r_hand))
		return FALSE
	var/obj/item/weapon/storage/internal/holder = work_storage()
	if (!logs || work_logs != logs || logs.loc != holder)
		return FALSE
	if (QDELETED(work_planks) || work_planks?.loc != holder || work_planks.onfire || work_planks.amount >= work_planks.max_amount)
		work_planks = null
	if (QDELETED(work_bark) || work_bark?.loc != holder || work_bark.amount >= work_bark.max_amount)
		work_bark = null
	return work_has_room((!work_planks) + (!work_bark), (work_planks ? 0 : 4) + (work_bark ? 0 : 2))

/datum/agent_character/inactive_slot/proc/store_cut_output(wood_color, custom_color, custom_color1, custom_color2, custom_name)
	var/obj/item/weapon/storage/internal/holder = work_chest.storage
	// The sawmill has debited one log and one blade use. Commit both ordinary outputs without yielding.
	recorded_logs--
	if (!recorded_logs)
		work_logs = null
	if (work_planks)
		work_planks.amount++
	else
		work_planks = new /obj/item/stack/material/woodplank(holder, 1, FALSE)
		work_planks.color = wood_color
		work_planks.customcolor = custom_color
		work_planks.customcolor1 = custom_color1
		work_planks.customcolor2 = custom_color2
		work_planks.customname = custom_name
	if (work_bark)
		work_bark.amount++
	else
		work_bark = new /obj/item/stack/bark(holder, 1, FALSE)
	work_planks.update_icon()
	work_planks.update_strings()
	work_bark.update_strings()
	storage_note_inserted(work_planks, body)
	storage_note_inserted(work_bark, body)
	holder.update_icon()
	planks_cut++
	cut_orders[1]--
	if (!cut_orders[1])
		cut_orders.Cut(1, 2)

/datum/agent_character/inactive_slot/proc/work_wait(reason)
	if (!still_registered())
		return
	status = "waiting"
	work_backoff = min(60 SECONDS, max(5 SECONDS, work_backoff * 2))
	detail = work_detail(reason)
	schedule_work(work_backoff)

/datum/agent_character/inactive_slot/proc/mill_wait_reason(obj/structure/sawmill/mill)
	var/mob/living/human/H = body
	if (!mill.anchored)
		return "Waiting for the primitive sawmill to be anchored."
	if (mill.inactive_blade_owner != owner || mill.flint_blade_uses < 1)
		return "The worker needs to fit their own sharpened flint blade in the mill."
	if (!crafting_recipe_allowed(H, "[mill.type]"))
		return "This character needs the research required for the primitive sawmill."
	if (mill.primitive_busy)
		return "Waiting for the primitive sawmill to be free."
	if (H.l_hand && H.r_hand)
		return "The worker needs one free hand to cut planks."
	if (!can_cut_order(mill, work_logs))
		return "Make space for the plank and bark in the designated chest."
	return null

/datum/agent_character/inactive_slot/proc/advance_work()
	work_timer = null
	if (action != "wood_orders" || !current())
		return
	var/reason = work_safety_reason()
	if (reason)
		work_wait(reason)
		return
	admission = persistence_admission_identity
	var/mob/living/human/H = body
	work_storage()
	if (length(cut_orders) && work_logs)
		var/blocked
		for (var/obj/structure/sawmill/mill in view(1, H))
			if (!mill.is_primitive_mill() || !inactive_work_reachable(H, mill))
				continue
			var/mill_reason = mill_wait_reason(mill)
			if (mill_reason)
				blocked = blocked || mill_reason
				continue
			status = "working"
			detail = work_detail("Cutting one plank.")
			if (mill.cut_primitive_log(work_logs, H, TRUE, src))
				work_step_done("Stored one plank and its bark.")
			else
				work_wait("The cut was interrupted or the workshop changed.")
			return
		work_wait(blocked || "Waiting for a reachable primitive sawmill.")
		return
	if (work_log_stock() >= log_target)
		waiting_for_stock = TRUE
		detail = work_detail(length(cut_orders) ? "The chest is stocked, but the remaining logs were not gathered by this assignment." : "The log stock target is met.")
		return
	var/obj/item/weapon/material/tool = H.held_chopping_tool()
	if (!tool)
		work_wait("Waiting for a held chopping tool.")
		return
	for (var/obj/structure/wild/tree/live_tree/tree in view(1, H))
		if (!eligible_work_tree(tree))
			continue
		if (!can_store_logs(tree))
			work_wait("The designated chest is full.")
			return
		status = "working"
		detail = work_detail("Felling one tree.")
		if (tree.chop_with_tool(tool, H, CALLBACK(src, PROC_REF(finish_work_tree), tree, queue_generation, tool)))
			work_step_done("Stored one tree's logs.")
		else
			work_wait("The chop was interrupted or the work site changed.")
		return
	work_wait("Waiting for a reachable tree.")

/datum/agent_character/inactive_slot/proc/work_step_done(reason)
	if (!still_registered())
		return
	status = "waiting"
	work_backoff = 0
	detail = work_detail(reason)
	schedule_work(2 SECONDS)

/datum/agent_character/inactive_slot/proc/work_log_stock()
	var/obj/item/weapon/storage/internal/holder = work_storage()
	. = 0
	for (var/obj/item/stack/material/wood/logs in holder.contents)
		if (!QDELETED(logs) && !logs.onfire && logs.default_type == "wood" && logs.material?.name == "wood")
			. += logs.amount

/// The prompt can yield, so bind the response to the same session, active slot, and job.
/datum/character_slot_window/proc/configure_work_order(client/C, slot, action)
	if (!C || !inactive_slot_world_key() || !inactive_work_quantity(slot, character_slots_max) || slot == C.character_slot)
		return
	var/account = accolade_client_ckey(C)
	var/active = C.character_slot
	var/selection = character_slot_state(account)["selection"]
	var/datum/agent_character/inactive_slot/J = agent_control.inactive_slot_jobs?[account]
	var/local = inactive_slot_local_world()
	if (local && action == "queue_planks" && (J?.slot != slot || J.action != "wood_orders" || !J.current()))
		return
	var/quantity = player_input(C, action == "queue_planks" ? "How many planks should this order cut (1-40)?" : "Keep at least how many logs in the designated chest (1-40)? Felling a tree may put the stock above the target.", "Wood and plank orders", 7, "num", can_cancel = TRUE)
	if (isnull(quantity) || !C || directory[account] != C || C.character_slot != active || character_slot_state(account)["selection"] != selection || !can_use_window(C.mob))
		return
	if (!inactive_work_quantity(quantity, 40))
		to_chat(C, SPAN_WARNING("Choose a whole number from 1 to 40."))
		return
	if (!local)
		dispatch_inactive_job(C, account, slot, action == "queue_planks" ? "queue_planks" : "wood_orders", quantity)
		return
	var/reason
	if (action == "queue_planks")
		if (J != agent_control.inactive_slot_jobs?[account])
			return
		reason = J.queue_planks(quantity)
	else
		reason = agent_control.start_inactive_slot_job(account, active, slot, "wood_orders", C, null, quantity)
	if (reason)
		to_chat(C, SPAN_WARNING(reason))
