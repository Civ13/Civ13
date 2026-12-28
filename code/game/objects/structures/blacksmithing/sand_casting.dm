// Sand casting (docs/agent-guides/crafting-resources/README.md, "Sand casting"): big pieces poured in one go.
//
// A wooden pattern gives the shape. It is laid in a molding box, sand is shovelled round it and rammed hard, and
// the pattern comes out again for the next mold. Molten metal from fired blacksmith pots and jugs fills the
// hollow, cools, and is broken out with a hammer. The box and its sand stay for the next casting.
// A mold that waits too long half full sets as scrap, and a casting can come out flawed. Both give the metal back
// as broken pieces that melt in a pot again.

#define MOLD_STEP 5 SECONDS
#define MOLD_POUR_GAP 60 SECONDS // the longest wait between two pours
#define MOLD_RAM_TIME 8 SECONDS
#define MOLD_BREAK_TIME 4 SECONDS
#define MOLD_SAND_MAX 30
#define FLAW_NOVICE 15 // percent of an ordinary crafter's molds that spoil the casting
#define FLAW_MASTER 2 // and of the best crafters'
#define FLAW_MASTER_AT 1.8 // the crafting coefficient that takes

#define MOLD_OPEN 0 // empty, or a pattern and sand lie in it loose
#define MOLD_READY 1 // rammed, the pattern is out
#define MOLD_POURING 2 // some metal is in, and more is needed
#define MOLD_COOLING 3
#define MOLD_SET 4 // cold, a hammer breaks it open

/// Returns what can be cast in sand: key -> its result, metal, units of metal, units of sand and cooling time. "recipe" is the material the plain bar recipe for the same thing supplies.
/proc/sand_castings()
	var/static/list/castings
	if (!castings)
		castings = list(
			"bell" = list("result" = /obj/structure/bell, "metal" = "bronze", "units" = 8, "sand" = 5, "cool" = 1200, "recipe" = null),
			"cannon" = list("result" = /obj/structure/cannon, "metal" = "bronze", "units" = 35, "sand" = 15, "cool" = 3000, "recipe" = "bronze"))
	return castings

/// Returns the chance in percent that a mold rammed with this crafting coefficient spoils its casting.
/proc/casting_flaw_chance(coeff)
	var/skill = clamp((coeff - 1) / (FLAW_MASTER_AT - 1), 0, 1)
	return round(FLAW_NOVICE + (FLAW_MASTER - FLAW_NOVICE) * skill, 0.1)

// In a lasting world these have to be cast. A round is too short to run a foundry, so there the bar recipes stay.
/datum/craft_guard/must_be_cast
	order = 30
	hides_recipe = TRUE

/datum/craft_guard/must_be_cast/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	if (!map || !map.persistence)
		return null
	for (var/key in sand_castings())
		var/list/row = sand_castings()[key]
		if (row["result"] == R.result_type && row["recipe"] == R.use_material)
			return SPAN_WARNING("Cast this in sand: carve a [key] pattern from wood, and pack it in a molding box.")
	return null

//////////////////////////////////////////////////////////////////////////////
// Patterns

/obj/item/weapon/casting_pattern
	name = "casting pattern"
	desc = "A wooden model of something to be cast in metal. Lay it in a molding box."
	icon = 'icons/obj/casting.dmi'
	icon_state = "pattern_bell"
	w_class = ITEM_SIZE_LARGE
	flammable = TRUE
	/// Its key in sand_castings().
	var/casting = "bell"

/obj/item/weapon/casting_pattern/examine(mob/user)
	..()
	var/list/row = sand_castings()[casting]
	if (row)
		to_chat(user, SPAN_NOTICE("Casting from it takes [row["sand"]] sand and [row["units"]] molten [row["metal"]]. The pattern can be used again."))

/obj/item/weapon/casting_pattern/bell
	name = "bell pattern"
	desc = "A bell carved from wood, full size. Lay it in a molding box to cast a bronze bell."

/obj/item/weapon/casting_pattern/cannon
	name = "cannon pattern"
	desc = "A cannon barrel carved from wood, full size. Lay it in a molding box to cast a cannon."
	icon_state = "pattern_cannon"
	w_class = ITEM_SIZE_HUGE
	casting = "cannon"

//////////////////////////////////////////////////////////////////////////////
// Broken castings

/obj/item/stack/ore/casting_scrap
	name = "broken bronze casting"
	desc = "Pieces of a bronze casting that went wrong. They melt again in a blacksmith pot or jug."
	icon = 'icons/obj/casting.dmi'
	icon_state = "scrap_bronze"
	singular_name = "piece"
	value = 5
	flags = CONDUCT
	/// The metal it melts into.
	var/scrap_metal = "bronze"

/// Returns the type of scrap that a casting in this metal breaks into.
/proc/casting_scrap_type(metal)
	for (var/path in typesof(/obj/item/stack/ore/casting_scrap))
		var/obj/item/stack/ore/casting_scrap/S = path
		if (initial(S.scrap_metal) == metal)
			return path
	return /obj/item/stack/ore/casting_scrap

//////////////////////////////////////////////////////////////////////////////
// The molding box

/obj/structure/molding_box
	name = "molding box"
	desc = "A heavy wooden box for casting in sand. Lay a pattern in it, shovel in sand and ram it down, then pour in molten metal."
	icon = 'icons/obj/casting.dmi'
	icon_state = "molding_box"
	density = TRUE
	anchored = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/stage = MOLD_OPEN
	/// The key in sand_castings() of the hollow in the sand, or null.
	var/casting = null
	var/sand = 0
	/// Units of metal poured in.
	var/poured = 0
	/// Deciseconds left to pour on, or to cool. Saved, so a load goes on from there.
	var/wait_left = 0
	/// TRUE when the metal set before the mold was full.
	var/spoiled = FALSE
	/// The crafting coefficient of whoever rammed the sand.
	var/packer_skill = 1
	var/tmp/step_epoch = 0

/obj/structure/molding_box/persistence_runtime_var(key)
	return key == "step_epoch" || ..()

/obj/structure/molding_box/New()
	..()
	update_icon()

/obj/structure/molding_box/after_load()
	..()
	step_epoch = 0
	if (stage == MOLD_POURING || stage == MOLD_COOLING)
		start_steps()
	update_icon()

/obj/structure/molding_box/Destroy()
	step_epoch++
	if (isturf(loc))
		give_back()
		if (poured > 0)
			give_scrap()
	return ..()

/// Returns the pattern that lies in the box, or null.
/obj/structure/molding_box/proc/pattern()
	return locate(/obj/item/weapon/casting_pattern) in contents

/// Returns the sand_castings() row of the mold, or of the pattern that lies in it, or null.
/obj/structure/molding_box/proc/casting_row()
	var/obj/item/weapon/casting_pattern/P = pattern()
	var/key = casting || P?.casting
	return key ? sand_castings()[key] : null

/// Returns the name of what the mold is for, such as "bell".
/obj/structure/molding_box/proc/casting_name()
	var/obj/item/weapon/casting_pattern/P = pattern()
	return casting || P?.casting

/obj/structure/molding_box/update_icon()
	overlays.Cut()
	switch (stage)
		if (MOLD_READY)
			icon_state = "molding_box_packed"
		if (MOLD_POURING)
			icon_state = "molding_box_pouring"
		if (MOLD_COOLING)
			icon_state = "molding_box_cooling"
		if (MOLD_SET)
			icon_state = "molding_box_set"
		else
			icon_state = sand > 0 ? "molding_box_sand" : "molding_box"
			var/obj/item/weapon/casting_pattern/P = pattern()
			if (P)
				overlays += image(icon, "laid_[P.casting]")
	set_light(stage == MOLD_POURING ? 2 : 0)

/// Returns what the box needs next, in words for a player.
/obj/structure/molding_box/proc/next_step()
	var/list/row = casting_row()
	switch (stage)
		if (MOLD_READY)
			return "The sand is rammed round the shape of a [casting]. Pour in [row["units"]] molten [row["metal"]] from a blacksmith pot or jug."
		if (MOLD_POURING)
			return "It holds [poured] of [row["units"]] [row["metal"]]. Pour in the rest before it sets."
		if (MOLD_COOLING)
			return "The metal is cooling. About [max(1, round(wait_left / 600, 1))] minute\s left."
		if (MOLD_SET)
			return spoiled ? "The metal set before the mold was full. Break it out with a hammer and melt it again." : "The metal is cold. Break the [casting] out with a hammer."
	if (!row)
		return "Lay a pattern in it.[sand > 0 ? " It still holds [sand] sand." : ""]"
	if (sand < row["sand"])
		return "It holds a [casting_name()] pattern and [sand] of [row["sand"]] sand. Add more sand."
	return "The pattern is covered. Ram the sand down with an empty hand."

/obj/structure/molding_box/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE(next_step()))

/obj/structure/molding_box/may_shift(mob/user)
	if (poured > 0)
		to_chat(user, SPAN_WARNING("There is metal in \the [src]."))
		return FALSE
	return ..()

/obj/structure/molding_box/can_dismantle_with_hammer(mob/user)
	if (stage != MOLD_OPEN || sand > 0 || pattern())
		to_chat(user, SPAN_WARNING("Empty \the [src] first."))
		return FALSE
	return ..()

/obj/structure/molding_box/attackby(obj/item/I, mob/living/human/H)
	if (!I || !istype(H))
		return ..()
	if (istype(I, /obj/item/weapon/casting_pattern))
		lay_pattern(I, H)
		return
	if (istype(I, /obj/item/stack/ore/glass))
		add_sand(I, H)
		return
	if (istype(I, /obj/item/weapon/clay/mold))
		pour_from(I, H)
		return
	if (is_tool(I, TOOL_HAMMER) && poured > 0)
		if (stage == MOLD_SET)
			break_out(H)
		else
			to_chat(H, SPAN_WARNING(next_step()))
		return
	if (is_tool(I, TOOL_WRENCH) && poured > 0)
		to_chat(H, SPAN_WARNING("There is metal in \the [src]."))
		return
	return ..()

/// Lays pattern P in the empty box for H.
/obj/structure/molding_box/proc/lay_pattern(obj/item/weapon/casting_pattern/P, mob/living/human/H)
	if (stage != MOLD_OPEN || pattern())
		to_chat(H, SPAN_WARNING("[stage == MOLD_OPEN ? "There is already a pattern in \the [src]." : next_step()]"))
		return
	if (!sand_castings()[P.casting] || !H.transfer_held_item_to(P, src))
		return
	to_chat(H, SPAN_NOTICE("You lay \the [P] in \the [src]. [next_step()]"))
	update_icon()

/// Shovels sand from stack S into the box: as much as the pattern needs, or as much as fits without one.
/obj/structure/molding_box/proc/add_sand(obj/item/stack/S, mob/living/human/H)
	if (stage != MOLD_OPEN)
		to_chat(H, SPAN_WARNING(next_step()))
		return
	var/list/row = casting_row()
	var/amount = min(S.amount, (row ? row["sand"] : MOLD_SAND_MAX) - sand)
	if (amount <= 0)
		to_chat(H, SPAN_NOTICE("\The [src] holds enough sand. [next_step()]"))
		return
	if (!S.use(amount))
		return
	sand += amount
	playsound(loc, 'sound/effects/shovelling.ogg', 50, TRUE)
	to_chat(H, SPAN_NOTICE("You shovel [amount] sand into \the [src]. [next_step()]"))
	update_icon()

/obj/structure/molding_box/attack_hand(mob/living/human/H)
	if (!istype(H))
		return ..()
	var/list/row = casting_row()
	if (stage != MOLD_OPEN || !row || sand < row["sand"])
		to_chat(H, SPAN_NOTICE(next_step()))
		return
	ram(H)

/// Whether H may ram the sand now.
/obj/structure/molding_box/proc/can_ram(mob/living/human/H)
	var/list/row = casting_row()
	return !QDELETED(src) && stage == MOLD_OPEN && pattern() && sand >= row["sand"] && !H.incapacitated() && within_reach(H, src)

/// H rams the sand hard and lifts the pattern out.
/obj/structure/molding_box/proc/ram(mob/living/human/H)
	var/list/row = casting_row()
	var/result = "[row["result"]]"
	if (in_use)
		to_chat(H, SPAN_WARNING("Someone is working at \the [src]."))
		return FALSE
	if (!crafting_recipe_allowed(H, result))
		to_chat(H, crafting_recipe_refusal(H, result))
		return FALSE
	in_use = TRUE
	H.visible_message(SPAN_NOTICE("[H] starts ramming the sand in \the [src]."), SPAN_NOTICE("You start ramming the sand down round the pattern."))
	var/done = do_after(H, reference_build_time(H, result, trade_time(H, MOLD_RAM_TIME, "smith")), src)
	in_use = FALSE
	if (!done || !can_ram(H))
		return FALSE
	var/obj/item/weapon/casting_pattern/P = pattern()
	casting = P.casting
	stage = MOLD_READY
	packer_skill = crafting_skill_coeff(H)
	P.forceMove(get_turf(src))
	if (storey_of(src))
		storey_load_set(P, storey_of(src))
	if (!H.get_active_hand())
		H.put_in_active_hand(P)
	to_chat(H, SPAN_NOTICE("You lift \the [P] out. [next_step()]"))
	update_icon()
	return TRUE

/// Pours what the mold still needs from vessel M.
/obj/structure/molding_box/proc/pour_from(obj/item/weapon/clay/mold/M, mob/living/human/H)
	if (stage != MOLD_READY && stage != MOLD_POURING)
		to_chat(H, SPAN_WARNING(next_step()))
		return FALSE
	if (!M.fired || M.capacity <= 0 || !M.current_material || M.pouring)
		to_chat(H, SPAN_WARNING("There is no molten metal in \the [M]."))
		return FALSE
	var/list/row = casting_row()
	if (M.current_material != row["metal"])
		to_chat(H, SPAN_WARNING("The [casting] is cast in [row["metal"]], and \the [M] holds [M.current_material]."))
		return FALSE
	var/amount = min(M.capacity, row["units"] - poured)
	M.capacity -= amount
	if (M.capacity <= 0)
		M.capacity = 0
		M.current_material = null
	M.update_icon()
	poured += amount
	playsound(loc, 'sound/effects/extinguish.ogg', 50, TRUE)
	if (poured >= row["units"])
		stage = MOLD_COOLING
		wait_left = row["cool"]
	else
		stage = MOLD_POURING
		wait_left = MOLD_POUR_GAP
	H.visible_message(SPAN_NOTICE("[H] pours [amount] molten [row["metal"]] into \the [src]."), SPAN_NOTICE("You pour in [amount] molten [row["metal"]]. [next_step()]"))
	start_steps()
	update_icon()
	return TRUE

/// Starts the timer loop that cools the metal.
/obj/structure/molding_box/proc/start_steps()
	addtimer(CALLBACK(src, PROC_REF(mold_step), ++step_epoch), MOLD_STEP)

/// Lets one step of time pass in the mold.
/obj/structure/molding_box/proc/mold_step(epoch)
	if (QDELETED(src) || epoch != step_epoch || (stage != MOLD_POURING && stage != MOLD_COOLING))
		return
	wait_left -= MOLD_STEP
	if (wait_left > 0)
		addtimer(CALLBACK(src, PROC_REF(mold_step), epoch), MOLD_STEP)
		return
	wait_left = 0
	spoiled = stage == MOLD_POURING
	stage = MOLD_SET
	visible_message(spoiled ? SPAN_WARNING("The metal in \the [src] sets before the mold is full.") : SPAN_NOTICE("The metal in \the [src] has cooled."))
	update_icon()

/// H breaks the cold casting out of the sand.
/obj/structure/molding_box/proc/break_out(mob/living/human/H)
	if (in_use)
		to_chat(H, SPAN_WARNING("Someone is working at \the [src]."))
		return FALSE
	in_use = TRUE
	H.visible_message(SPAN_NOTICE("[H] starts breaking the mold in \the [src]."), SPAN_NOTICE("You start breaking the sand away from the casting."))
	playsound(loc, 'sound/effects/pickaxe.ogg', 60, TRUE)
	var/done = do_after(H, trade_time(H, MOLD_BREAK_TIME, "smith"), src)
	in_use = FALSE
	if (!done || QDELETED(src) || stage != MOLD_SET || !within_reach(H, src))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required)
		return FALSE
	var/list/row = casting_row()
	var/called = casting
	var/result = row["result"]
	var/flawed = spoiled || prob(casting_flaw_chance(packer_skill)) || trial_craft_ruined(H, "[result]")
	if (flawed)
		give_scrap()
		to_chat(H, SPAN_WARNING(spoiled ? "You break up the half-filled casting." : "The [called] is cracked right through and falls to pieces. Melt them in a pot to cast it again."))
	else
		var/obj/structure/made = new result(casting_place(), row["metal"])
		if (storey_of(src))
			storey_load_set(made, storey_of(src))
		made.anchored = FALSE
		made.anchor_toggled()
		note_craft_practice(H, "[result]")
		H.need_note_crafting() // needs_focus.dm
		to_chat(H, SPAN_NOTICE("You break \the [made] out of the sand. The sand stays in the box for the next mold."))
	stage = MOLD_OPEN
	casting = null
	poured = 0
	spoiled = FALSE
	update_icon()
	return TRUE

/// Returns a free tile beside the box for the finished piece, or its own tile.
/obj/structure/molding_box/proc/casting_place()
	var/turf/here = get_turf(src)
	if (storey_of(src))
		return here // the boards beside it may end there
	for (var/way in list(SOUTH, EAST, WEST, NORTH))
		var/turf/T = get_step(here, way)
		if (!T || T.density || istype(T, /turf/floor/beach/water))
			continue
		var/free = TRUE
		for (var/atom/movable/A in storey_contents(T, src))
			if (A.density)
				free = FALSE
				break
		if (free)
			return T
	return here

/// Puts the poured metal beside the box as broken pieces.
/obj/structure/molding_box/proc/give_scrap()
	var/list/row = casting_row()
	var/obj/item/stack/pieces = row ? spawn_stack(casting_scrap_type(row["metal"]), get_turf(src), poured) : null
	if (pieces && storey_of(src))
		storey_load_set(pieces, storey_of(src))
	poured = 0

/// Puts the pattern and the sand beside the box.
/obj/structure/molding_box/proc/give_back()
	var/turf/T = get_turf(src)
	var/list/out = list()
	var/obj/item/weapon/casting_pattern/P = pattern()
	if (P)
		P.forceMove(T)
		out += P
	if (sand > 0)
		out += spawn_stack(/obj/item/stack/ore/glass, T, sand)
		sand = 0
	if (storey_of(src))
		for (var/obj/item/I in out)
			storey_load_set(I, storey_of(src))

/obj/structure/molding_box/verb/empty_box()
	set category = null
	set name = "Empty"
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	if (poured > 0 || in_use)
		to_chat(H, SPAN_WARNING(poured > 0 ? next_step() : "Someone is working at \the [src]."))
		return
	if (stage == MOLD_OPEN && sand <= 0 && !pattern())
		to_chat(H, SPAN_NOTICE("\The [src] is empty."))
		return
	give_back()
	stage = MOLD_OPEN
	casting = null
	H.visible_message(SPAN_NOTICE("[H] empties \the [src]."), SPAN_NOTICE("You empty \the [src]."))
	update_icon()

/obj/structure/molding_box/agent_work_row()
	var/list/row = list("lit" = poured > 0 && stage != MOLD_SET ? 1 : 0, "holds" = next_step())
	if (stage == MOLD_COOLING)
		row["minutes_left"] = agent_minutes_left(wait_left)
	return row

#undef MOLD_STEP
#undef MOLD_POUR_GAP
#undef MOLD_RAM_TIME
#undef MOLD_BREAK_TIME
#undef MOLD_SAND_MAX
#undef FLAW_NOVICE
#undef FLAW_MASTER
#undef FLAW_MASTER_AT
#undef MOLD_OPEN
#undef MOLD_READY
#undef MOLD_POURING
#undef MOLD_COOLING
#undef MOLD_SET
