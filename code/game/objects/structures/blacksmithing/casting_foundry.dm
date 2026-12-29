// The casting foundry's iron castings, and how it works by itself (docs/agent-guides/crafting-resources/README.md, "Casting foundry").
//
// Beside its tools (dedicated_workbenches.dm) the foundry casts gear sets, wheels and pipes from molten iron. The iron
// comes from a ladle, or runs in from a cupola right beside it. Someone who may cast can set it to cast by itself: it
// then works while an engine or wheel turns beside it, and belts and arms feed it and take the pieces away.

#define FOUNDRY_IRON_LIMIT 40
#define FOUNDRY_IRON_HOLD 6000 // deciseconds its iron stays molten
#define FOUNDRY_IRON_STEP 5 SECONDS
#define FOUNDRY_IDLE_WAIT 5 SECONDS // between looks for metal, wood or drive
#define FOUNDRY_PILE_LIMIT 12 // finished things beside it before it waits

/obj/structure/component_workbench/toolsmith/foundry
	/// Units of molten iron in it.
	var/iron = 0
	/// Deciseconds until that sets. Saved.
	var/iron_left = 0
	/// TRUE while it casts by itself.
	var/by_itself = FALSE
	var/tmp/iron_epoch = 0
	var/tmp/line_epoch = 0

/obj/structure/component_workbench/toolsmith/foundry/persistence_runtime_var(key)
	return key == "iron_epoch" || key == "line_epoch" || ..()

/// Returns what it casts from molten iron: name => list(result, metal, count, max_age, iron).
/obj/structure/component_workbench/toolsmith/foundry/proc/iron_castings()
	return list(
		"Cast iron gear set" = list("result" = /obj/item/machine_part/gear, "metal" = 2, "count" = 1, "max_age" = 8, "iron" = TRUE),
		"Cast iron wheel" = list("result" = /obj/item/machine_part/wheel, "metal" = 2, "count" = 1, "max_age" = 8, "iron" = TRUE),
		"Cast iron pipes" = list("result" = /obj/item/stack/pipe_lengths, "metal" = 8, "count" = 10, "max_age" = 8, "iron" = TRUE))

/obj/structure/component_workbench/toolsmith/foundry/tool_recipes()
	return ..() + iron_castings()

/// Returns TRUE while it is set to an iron casting.
/obj/structure/component_workbench/toolsmith/foundry/proc/casts_iron()
	return !isnull(iron_castings()[selected_tool])

//////////////////////////////////////////////////////////////////////////////
// Molten iron

/// Adds this much molten iron. A fresh pour heats up what is there. Returns how much went in.
/obj/structure/component_workbench/toolsmith/foundry/proc/take_iron(units)
	. = min(units, FOUNDRY_IRON_LIMIT - iron)
	if (. <= 0)
		return 0
	iron += .
	hold_iron(FOUNDRY_IRON_HOLD)

/// Takes this much iron out of it for a casting.
/obj/structure/component_workbench/toolsmith/foundry/proc/use_iron(units)
	iron = max(0, iron - units)
	if (!iron)
		iron_epoch++
		iron_left = 0

/// Keeps its iron molten for this many deciseconds more.
/obj/structure/component_workbench/toolsmith/foundry/proc/hold_iron(time_left)
	iron_left = time_left
	addtimer(CALLBACK(src, PROC_REF(iron_step), ++iron_epoch), FOUNDRY_IRON_STEP)

/// Lets one step of time pass over its iron.
/obj/structure/component_workbench/toolsmith/foundry/proc/iron_step(epoch)
	if (QDELETED(src) || epoch != iron_epoch || iron <= 0)
		return
	iron_left -= FOUNDRY_IRON_STEP
	if (iron_left > 0)
		addtimer(CALLBACK(src, PROC_REF(iron_step), epoch), FOUNDRY_IRON_STEP)
		return
	visible_message(SPAN_WARNING("The iron in \the [src] sets and is raked out as pig iron."))
	drop_iron()

/// Leaves its iron beside it as pig iron.
/obj/structure/component_workbench/toolsmith/foundry/proc/drop_iron()
	var/obj/item/stack/pigs = spawn_stack(/obj/item/stack/ore/iron_pig, get_turf(src), iron)
	if (pigs && storey_of(src))
		storey_load_set(pigs, storey_of(src))
	use_iron(iron)

/// Fills it with the iron of cupolas right beside it, while it is set to an iron casting. Returns how much ran in.
/obj/structure/component_workbench/toolsmith/foundry/proc/draw_iron()
	. = 0
	if (!anchored || !casts_iron())
		return
	for (var/obj/structure/steel_works/cupola/C in range(1, src))
		if (iron >= FOUNDRY_IRON_LIMIT)
			return
		if (storey_same_actual_floor(src, C))
			. += take_iron(C.tap(FOUNDRY_IRON_LIMIT - iron))

/// Pours what fits from ladle L into it.
/obj/structure/component_workbench/toolsmith/foundry/proc/pour_in(obj/item/weapon/foundry_ladle/L, mob/living/human/H)
	if (!can_use(H))
		return FALSE
	if (L.held <= 0)
		to_chat(H, SPAN_WARNING("\The [L] is empty."))
		return FALSE
	var/amount = take_iron(L.held)
	if (!amount)
		to_chat(H, SPAN_WARNING("\The [src] is full of iron."))
		return FALSE
	L.pour_out(amount)
	H.visible_message(SPAN_NOTICE("[H] pours [amount] molten iron into \the [src]."), SPAN_NOTICE("You pour in [amount] molten iron. \The [src] holds [iron] of [FOUNDRY_IRON_LIMIT]."))
	return TRUE

/// Returns what its iron and its work stand at, for the status line.
/obj/structure/component_workbench/toolsmith/foundry/proc/iron_status()
	return "Loaded: [iron] of [FOUNDRY_IRON_LIMIT] molten iron[iron > 0 ? ", which sets in about [max(1, round(iron_left / 600, 1))] minute\s" : ""]. Pour it from a foundry ladle, or build a cupola beside it. [ready_count(selected_tool)] ready. [work_status()]"

/// Returns whether it works, and what it waits for while it casts by itself.
/obj/structure/component_workbench/toolsmith/foundry/proc/work_status()
	if (busy)
		return "Working."
	if (!by_itself)
		return "Idle."
	var/problem = line_problem()
	return problem ? "It is set to cast by itself, but [problem]." : "It is casting by itself."

/obj/structure/component_workbench/toolsmith/foundry/batch_text(made, metal_kind, choice)
	var/list/R = iron_castings()[choice]
	if (!R)
		return ..()
	var/pieces = made * R["count"]
	return "You cast [pieces] [pieces == 1 || R["count"] > 1 ? lowertext(choice) : "[lowertext(choice)]s"]. [pieces == 1 ? "It is" : "They are"] beside \the [src]."

/// Makes what one pour gives, beside the foundry. Returns it.
/obj/structure/component_workbench/toolsmith/foundry/proc/make_cast(choice, metal_kind)
	var/list/R = tool_recipes()[choice]
	var/result_type = R["result"]
	var/obj/item/made
	if (ispath(result_type, /obj/item/stack))
		made = spawn_stack(result_type, get_turf(src), R["count"])
	else
		made = new result_type(get_turf(src), R["iron"] ? "cast iron" : metal_kind)
	if (made && storey_of(src))
		storey_load_set(made, storey_of(src))
	return made

//////////////////////////////////////////////////////////////////////////////
// Casting by itself

/obj/structure/component_workbench/toolsmith/foundry/extra_actions(mob/living/human/H)
	. = list(by_itself ? "Stop casting by itself" : "Cast by itself")
	if (iron > 0 && !busy)
		. += "Let the iron out"

/obj/structure/component_workbench/toolsmith/foundry/take_extra_action(mob/living/human/H, action)
	switch (action)
		if ("Cast by itself")
			return start_line(H)
		if ("Stop casting by itself")
			stop_line()
			to_chat(H, SPAN_NOTICE("\The [src] stops casting by itself."))
			return TRUE
		if ("Let the iron out")
			if (iron <= 0 || busy)
				return FALSE
			H.visible_message(SPAN_NOTICE("[H] lets the iron out of \the [src]."), SPAN_NOTICE("You let the iron out of \the [src] as [iron] pig iron."))
			drop_iron()
			return TRUE
	return FALSE

/// Sets it to cast its choice by itself, when H knows how to cast it. Returns TRUE when it was set.
/obj/structure/component_workbench/toolsmith/foundry/proc/start_line(mob/living/human/H)
	if (busy || by_itself || !can_use(H))
		return FALSE
	var/refusal = smith_refusal(H)
	if (!refusal && (!recipe_available(selected_tool) || !recipe_research_allowed(H, selected_tool)))
		refusal = "You don't know how to make that."
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	by_itself = TRUE
	draw_iron()
	run_line()
	to_chat(H, SPAN_NOTICE("You set \the [src] to cast by itself. [work_status()]"))
	return TRUE

/// Stops it casting by itself.
/obj/structure/component_workbench/toolsmith/foundry/proc/stop_line()
	by_itself = FALSE
	line_epoch++

/// Returns why it can't cast by itself right now, or null.
/obj/structure/component_workbench/toolsmith/foundry/proc/line_problem()
	if (!anchored || !isturf(loc))
		return "it isn't fastened down"
	if (ready_count(selected_tool) < 1)
		return casts_iron() ? "it needs molten iron" : "it needs molten metal and wood"
	if (pieces_beside() >= FOUNDRY_PILE_LIMIT)
		return "too much lies beside it"
	if (mechanical_drive_factor(src) >= 1)
		return "no engine or wheel turns beside it"
	return null

/// Returns how many things that it makes lie beside it.
/obj/structure/component_workbench/toolsmith/foundry/proc/pieces_beside()
	. = 0
	for (var/obj/item/I in storey_contents(get_turf(src), src))
		if (is_product(I))
			.++

/// Returns TRUE when item I is a thing that it makes.
/obj/structure/component_workbench/toolsmith/foundry/proc/is_product(obj/item/I)
	var/list/recipes = tool_recipes()
	for (var/choice in recipes)
		if (I.type == recipes[choice]["result"])
			return TRUE
	return FALSE

/// Starts the next piece, or looks again a little later when it can't.
/obj/structure/component_workbench/toolsmith/foundry/proc/run_line()
	var/list/R = tool_recipes()[selected_tool]
	var/wait = FOUNDRY_IDLE_WAIT
	var/ready = !busy && !line_problem()
	if (ready)
		wait = max(10, round((assembly_time + 15 * R["metal"]) * mechanical_drive_factor(src)))
	addtimer(CALLBACK(src, PROC_REF(line_step), ++line_epoch, ready), wait)

/// Finishes the piece that was started, and goes on.
/obj/structure/component_workbench/toolsmith/foundry/proc/line_step(epoch, started)
	if (QDELETED(src) || epoch != line_epoch || !by_itself)
		return
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		run_line()
		return
	draw_iron()
	if (started && !busy && !line_problem())
		var/metal_kind = casts_iron() ? null : metal_name(stored_metal())
		if (pay_for_cast(selected_tool, metal_kind))
			make_cast(selected_tool, metal_kind)
			playsound(loc, 'sound/effects/extinguish.ogg', 25, TRUE)
	run_line()

/obj/structure/component_workbench/toolsmith/foundry/select_recipe(mob/living/human/H, choice)
	var/before = selected_tool
	. = ..()
	if (. && selected_tool != before)
		stop_line()

/obj/structure/component_workbench/toolsmith/foundry/retrieve(mob/living/human/H)
	. = ..()
	if (.)
		stop_line()

/obj/structure/component_workbench/toolsmith/foundry/assemble(mob/living/human/H)
	draw_iron()
	return ..()

/obj/structure/component_workbench/toolsmith/foundry/examine(mob/user, distance)
	..()
	if (iron > 0)
		to_chat(user, SPAN_NOTICE("It holds [iron] molten iron."))
	if (by_itself)
		to_chat(user, SPAN_NOTICE(work_status()))

/obj/structure/component_workbench/toolsmith/foundry/after_load()
	..()
	iron_epoch = 0
	line_epoch = 0
	if (iron > 0)
		hold_iron(max(iron_left, FOUNDRY_IRON_STEP))
	if (by_itself)
		run_line()

/obj/structure/component_workbench/toolsmith/foundry/Destroy()
	iron_epoch++
	stop_line()
	if (isturf(loc) && iron > 0)
		drop_iron()
	return ..()

/obj/structure/component_workbench/toolsmith/foundry/agent_work_row()
	var/list/row = list("lit" = busy || by_itself ? 1 : 0, "makes" = selected_tool, "ready" = ready_count(selected_tool), "molten" = iron)
	var/problem = by_itself ? line_problem() : null
	if (problem)
		row["refusal"] = problem
	return row

//////////////////////////////////////////////////////////////////////////////
// Belts and arms (factory_ports.dm): soft wood and vessels of molten metal in; pieces and empty vessels out.

/obj/structure/component_workbench/toolsmith/foundry/factory_accepts(obj/item/I, from_dir = 0)
	if (!anchored || busy || casts_iron() || !factory_movable_item(I))
		return 0
	if (metal_name(I))
		return stored_pot() ? 0 : 1
	if (!is_wood(I))
		return 0
	var/obj/item/stack/S = I
	var/obj/item/stack/stored = stored_wood()
	return min(S.amount, S.max_amount - (stored ? stored.amount : 0))

/obj/structure/component_workbench/toolsmith/foundry/factory_insert(obj/item/I, from_dir = 0)
	var/amount = factory_accepts(I, from_dir)
	return amount > 0 ? factory_move_units(I, src, amount) : 0

/obj/structure/component_workbench/toolsmith/foundry/factory_offer(to_dir = 0, filter_type = null)
	if (busy)
		return null
	var/obj/item/pot = stored_pot()
	if (pot && !metal_name(pot) && (!filter_type || istype(pot, filter_type)))
		return pot
	for (var/obj/item/I in storey_contents(get_turf(src), src))
		if (is_product(I) && (!filter_type || istype(I, filter_type)) && factory_movable_item(I))
			return I
	return null

/obj/structure/component_workbench/toolsmith/foundry/factory_take(obj/item/I, atom/destination)
	if (I.loc != src)
		return factory_take_tile_output(src, I, destination)
	if (!destination || busy || I != stored_pot() || metal_name(I))
		return FALSE
	I.forceMove(destination)
	return I.loc == destination

#undef FOUNDRY_IRON_LIMIT
#undef FOUNDRY_IRON_HOLD
#undef FOUNDRY_IRON_STEP
#undef FOUNDRY_IDLE_WAIT
#undef FOUNDRY_PILE_LIMIT
