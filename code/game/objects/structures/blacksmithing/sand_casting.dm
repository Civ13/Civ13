// Sand casting (docs/agent-guides/crafting-resources/README.md, "Sand casting"): big pieces poured in one go.
//
// A wooden pattern gives the shape. It is laid in a molding box, sand is shovelled round it and rammed hard, and
// the pattern comes out again for the next mold. Molten metal from fired blacksmith pots and jugs, or pig iron
// that a blast furnace beside the box taps into it or a ladle brings from a cupola (cupola.dm), fills the hollow, cools, and is broken out with a hammer. The box and its sand stay for the next casting.
// A mold that waits too long half full sets as scrap, and a casting can come out flawed. Both give the metal back
// as broken pieces that melt again: bronze in a pot, iron in a blast furnace.

#define MOLD_STEP 5 SECONDS
#define MOLD_POUR_GAP 60 SECONDS // the longest wait between two pours
#define MOLD_RAM_TIME 8 SECONDS
#define MOLD_BREAK_TIME 4 SECONDS
#define MOLD_SAND_MAX 30
#define FLAW_NOVICE 15 // percent of an ordinary crafter's molds that spoil the casting
#define FLAW_MASTER 2 // and of the best crafters'
#define FLAW_MASTER_AT 1.8 // the crafting coefficient that takes

#define CASTING_IRON "pig iron" // the metal of an iron casting

#define MOLD_OPEN 0 // empty, or a pattern and sand lie in it loose
#define MOLD_READY 1 // rammed, the pattern is out
#define MOLD_POURING 2 // some metal is in, and more is needed
#define MOLD_COOLING 3
#define MOLD_SET 4 // cold, a hammer breaks it open

/// Returns what can be cast in sand: key -> its pattern, result, metal, units of metal, units of sand and cooling time.
/// Rows that share a pattern share their sand and result. "recipe" is the material the plain bar recipe
/// for the same thing supplies, which a lasting world refuses, or "kept" when that recipe stays. "count" is how many come out of one mold, 1 when it is left out.
/proc/sand_castings()
	var/static/list/castings
	if (!castings)
		castings = list(
			"bell" = list("pattern" = "bell", "result" = /obj/structure/bell, "metal" = "bronze", "units" = 8, "sand" = 5, "cool" = 1200, "recipe" = null),
			"cannon" = list("pattern" = "cannon", "result" = /obj/structure/cannon, "metal" = "bronze", "units" = 35, "sand" = 15, "cool" = 3000, "recipe" = "bronze"),
			"iron cannon" = list("pattern" = "cannon", "result" = /obj/structure/cannon, "metal" = "pig iron", "units" = 40, "sand" = 15, "cool" = 3000, "recipe" = "iron"),
			"anvil" = list("pattern" = "anvil", "result" = /obj/structure/anvil/cast, "metal" = "pig iron", "units" = 24, "sand" = 8, "cool" = 1800, "recipe" = null),
			"machine frame" = list("pattern" = "machine frame", "result" = /obj/item/machine_frame, "metal" = "pig iron", "units" = 12, "sand" = 6, "cool" = 1200, "recipe" = "kept"),
			"stove" = list("pattern" = "stove", "result" = /obj/structure/oven/woodstove/cast, "metal" = "pig iron", "units" = 12, "sand" = 8, "cool" = 1200, "recipe" = null),
			"lamp post" = list("pattern" = "lamp post", "result" = /obj/structure/gas_lamp, "metal" = "pig iron", "units" = 6, "sand" = 6, "cool" = 900, "recipe" = "kept"),
			"pipes" = list("pattern" = "pipe", "result" = /obj/item/stack/pipe_lengths, "metal" = "pig iron", "units" = 8, "sand" = 5, "cool" = 900, "recipe" = "kept", "count" = 10),
			"cannon balls" = list("pattern" = "cannon ball", "result" = /obj/item/cannon_ball, "metal" = "pig iron", "units" = 16, "sand" = 5, "cool" = 900, "recipe" = "kept", "count" = 4),
			"gear sets" = list("pattern" = "gear", "result" = /obj/item/machine_part/gear, "metal" = "pig iron", "units" = 8, "sand" = 4, "cool" = 600, "recipe" = "kept", "count" = 4),
			"wheels" = list("pattern" = "wheel", "result" = /obj/item/machine_part/wheel, "metal" = "pig iron", "units" = 8, "sand" = 5, "cool" = 600, "recipe" = "kept", "count" = 4))
	return castings

/// Returns the sand_castings() keys that this pattern can shape, one for each metal.
/proc/castings_from(pattern)
	. = list()
	for (var/key in sand_castings())
		if (sand_castings()[key]["pattern"] == pattern)
			. += key

/// Returns the words with "a" or "an" before them.
/proc/article_for(words)
	return "[findtext("aeiou", copytext(words, 1, 2)) ? "an" : "a"] [words]"

/// Returns how many units of metal casting one of path takes, or 0 when it is not cast in that metal.
/proc/casting_units(path, metal)
	for (var/key in sand_castings())
		var/list/row = sand_castings()[key]
		if (row["result"] == path && row["metal"] == metal)
			return row["units"]
	return 0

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
			return SPAN_WARNING("Cast this in sand: carve a [row["pattern"]] pattern from wood, and pack it in a molding box.")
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
	/// The "pattern" of its rows in sand_castings().
	var/casting = "bell"

/obj/item/weapon/casting_pattern/examine(mob/user)
	..()
	var/list/ways = list()
	var/sand = 0
	for (var/key in castings_from(casting))
		var/list/row = sand_castings()[key]
		ways += "[row["units"]] molten [row["metal"]]"
		sand = row["sand"]
	if (ways.len)
		to_chat(user, SPAN_NOTICE("Casting from it takes [sand] sand and [english_list(ways, and_text = " or ")]. The pattern can be used again."))

/obj/item/weapon/casting_pattern/bell
	name = "bell pattern"
	desc = "A bell carved from wood, full size. Lay it in a molding box to cast a bronze bell."

/obj/item/weapon/casting_pattern/cannon
	name = "cannon pattern"
	desc = "A cannon barrel carved from wood, full size. Lay it in a molding box to cast a cannon."
	icon_state = "pattern_cannon"
	w_class = ITEM_SIZE_HUGE
	casting = "cannon"

/obj/item/weapon/casting_pattern/anvil
	name = "anvil pattern"
	desc = "An anvil carved from wood, full size. Lay it in a molding box to cast an iron anvil."
	icon_state = "pattern_anvil"
	casting = "anvil"

/obj/item/weapon/casting_pattern/machine_frame
	name = "machine frame pattern"
	desc = "The bed and uprights of a machine, carved from wood. Lay it in a molding box to cast an iron machine frame."
	icon_state = "pattern_machine_frame"
	casting = "machine frame"

/obj/item/weapon/casting_pattern/stove
	name = "stove pattern"
	desc = "The plates of a stove, carved from wood. Lay it in a molding box to cast an iron stove."
	icon_state = "pattern_stove"
	casting = "stove"

/obj/item/weapon/casting_pattern/lamp_post
	name = "lamp post pattern"
	desc = "A street lamp's post, carved from wood. Lay it in a molding box to cast an iron gas lamp."
	icon_state = "pattern_lamp_post"
	w_class = ITEM_SIZE_HUGE
	casting = "lamp post"

/obj/item/weapon/casting_pattern/pipe
	name = "pipe pattern"
	desc = "Ten lengths of pipe carved from wood on one board. Lay it in a molding box to cast iron pipes."
	icon_state = "pattern_pipe"
	casting = "pipe"

/obj/item/weapon/casting_pattern/cannon_ball
	name = "cannon ball pattern"
	desc = "Four balls carved from wood on one board. Lay it in a molding box to cast iron cannon balls."
	icon_state = "pattern_cannon_ball"
	casting = "cannon ball"

/obj/item/weapon/casting_pattern/gear
	name = "gear pattern"
	desc = "Four gear sets carved from wood on one board. Lay it in a molding box to cast iron gears."
	icon_state = "pattern_gear"
	casting = "gear"

/obj/item/weapon/casting_pattern/wheel
	name = "wheel pattern"
	desc = "Four spoked wheels carved from wood on one board. Lay it in a molding box to cast iron wheels."
	icon_state = "pattern_wheel"
	casting = "wheel"

//////////////////////////////////////////////////////////////////////////////
// Cast iron things

// The heavy bed that engines, mills, hammers, lathes and presses are bolted to (config/craft_needs.json).
/obj/item/machine_frame
	name = "machine frame"
	desc = "A heavy iron bed with uprights. Steam engines, rolling mills, steam hammers, lathes and presses are built on one."
	icon = 'icons/obj/casting.dmi'
	icon_state = "machine_frame"
	w_class = ITEM_SIZE_HUGE
	force = 8
	throwforce = 8
	flags = CONDUCT

/obj/structure/anvil/cast
	name = "cast iron anvil"
	desc = "An anvil cast in one piece. It does the work of a forged iron anvil, but a steel face will not weld to it."
	color = "#a4a4ac"

/obj/structure/anvil/cast/melts_into()
	return list(CASTING_IRON = melted_share(casting_units(type, CASTING_IRON)))

/obj/structure/cannon
	/// TRUE when it was cast from pig iron, so it melts back into pig iron and not into wrought bars.
	var/cast_iron = FALSE

/obj/structure/cannon/proc/cast_iron_melts_into()
	return list(CASTING_IRON = melted_share(casting_units(type, CASTING_IRON)))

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

/obj/item/stack/ore/casting_scrap/iron
	name = "broken iron casting"
	desc = "Pieces of an iron casting that went wrong. A blast furnace melts them into pig iron again."
	icon_state = "scrap_iron"
	scrap_metal = CASTING_IRON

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
	/// The key in sand_castings() of the hollow in the sand, or null. The first pour settles it when a pattern serves two metals.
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
	var/key = casting
	if (!key && P)
		var/list/keys = castings_from(P.casting)
		key = keys.len ? keys[1] : null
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
			var/list/row = casting_row()
			icon_state = row && row["metal"] == CASTING_IRON ? "molding_box_set_iron" : "molding_box_set"
		else
			icon_state = sand > 0 ? "molding_box_sand" : "molding_box"
			var/obj/item/weapon/casting_pattern/P = pattern()
			if (P)
				overlays += image(icon, "laid_[replacetext(P.casting, " ", "_")]")
	set_light(stage == MOLD_POURING ? 2 : 0)

/// Returns what the box needs next, in words for a player.
/obj/structure/molding_box/proc/next_step()
	var/list/row = casting_row()
	switch (stage)
		if (MOLD_READY)
			var/list/ways = list()
			for (var/key in castings_from(row["pattern"]))
				var/list/way = sand_castings()[key]
				ways += way["metal"] == CASTING_IRON ? "[way["units"]] pig iron from a ladle or a blast furnace beside it" : "[way["units"]] molten [way["metal"]] from a blacksmith pot or jug"
			return "The sand is rammed round the shape of [article_for(row["pattern"])]. Pour in [english_list(ways, and_text = " or ")]."
		if (MOLD_POURING)
			return "It holds [poured] of [row["units"]] [row["metal"]]. Pour in the rest before it sets."
		if (MOLD_COOLING)
			return "The metal is cooling. About [max(1, round(wait_left / 600, 1))] minute\s left."
		if (MOLD_SET)
			return spoiled ? "The metal set before the mold was full. Break it out with a hammer and melt it again." : "The metal is cold. Break the [casting] out with a hammer."
	if (!row)
		return "Lay a pattern in it.[sand > 0 ? " It still holds [sand] sand." : ""]"
	if (sand < row["sand"])
		return "It holds [article_for(casting_name())] pattern and [sand] of [row["sand"]] sand. Add more sand."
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
	if (istype(I, /obj/item/weapon/foundry_ladle))
		pour_from_ladle(I, H) // cupola.dm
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
	if (!length(castings_from(P.casting)) || !H.transfer_held_item_to(P, src))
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
	casting = castings_from(P.casting)[1]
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
	var/metal = M.current_material
	var/amount = take_metal(metal, M.capacity)
	if (!amount)
		to_chat(H, SPAN_WARNING("[next_step()] \The [M] holds [metal]."))
		return FALSE
	M.capacity -= amount
	if (M.capacity <= 0)
		M.capacity = 0
		M.current_material = null
	M.update_icon()
	H.visible_message(SPAN_NOTICE("[H] pours [amount] molten [metal] into \the [src]."), SPAN_NOTICE("You pour in [amount] molten [metal]. [next_step()]"))
	return TRUE

/// Fills the mold with up to this many units of the metal. Returns how many it took, 0 when it can't take any.
/obj/structure/molding_box/proc/take_metal(metal, units)
	if (stage != MOLD_READY && stage != MOLD_POURING)
		return 0
	var/key = casting
	if (!poured)
		for (var/way in castings_from(casting_row()["pattern"]))
			if (sand_castings()[way]["metal"] == metal)
				key = way
	var/list/row = sand_castings()[key]
	if (!row || row["metal"] != metal)
		return 0
	. = min(units, row["units"] - poured)
	if (. <= 0)
		return 0
	casting = key
	poured += .
	playsound(loc, 'sound/effects/extinguish.ogg', 50, TRUE)
	if (poured >= row["units"])
		stage = MOLD_COOLING
		wait_left = row["cool"]
	else
		stage = MOLD_POURING
		wait_left = MOLD_POUR_GAP
	start_steps()
	update_icon()

/// Taps pig iron from the furnace into the rammed molds beside it. Returns how many units they took.
/obj/structure/furnace/blast_furnace/proc/tap_into_molds(units)
	. = 0
	for (var/turf/T in range(1, src))
		for (var/obj/structure/molding_box/B in storey_contents(T, src))
			var/took = B.take_metal(CASTING_IRON, units - .)
			if (took)
				. += took
				visible_message(SPAN_NOTICE("[took] molten pig iron runs from \the [src] into \the [B]."))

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
		to_chat(H, SPAN_WARNING(spoiled ? "You break up the half-filled casting." : "The casting is cracked right through and falls to pieces. The metal can be melted again."))
	else
		var/count = row["count"] || 1
		var/turf/place = casting_place()
		var/atom/movable/made
		if (ispath(result, /obj/item/stack))
			made = spawn_stack(result, place, count)
			if (storey_of(src))
				storey_load_set(made, storey_of(src))
		else
			for (var/i in 1 to count)
				made = cast_piece(H, result, place, row["metal"])
		note_craft_practice(H, "[result]")
		H.need_note_crafting() // needs_focus.dm
		to_chat(H, SPAN_NOTICE("You break [count > 1 ? "[count] [called]" : "\the [made]"] out of the sand. The sand stays in the box for the next mold."))
	stage = MOLD_OPEN
	casting = null
	poured = 0
	spoiled = FALSE
	update_icon()
	return TRUE

/// Makes one piece of type result, cast in the metal by H, on turf place.
/obj/structure/molding_box/proc/cast_piece(mob/living/human/H, result, turf/place, metal)
	var/iron = metal == CASTING_IRON
	var/atom/movable/made = new result(place, !iron ? metal : ispath(result, /obj/item/machine_part) ? "cast iron" : "iron")
	if (storey_of(src))
		storey_load_set(made, storey_of(src))
	var/obj/structure/S = made
	if (istype(S))
		S.anchored = FALSE
		S.anchor_toggled()
	var/obj/structure/cannon/gun = made
	if (istype(gun))
		gun.cast_iron = iron
	if (istype(made, /obj/item))
		apply_maker_quality(H, made) // crafting_quality.dm
	return made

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
#undef CASTING_IRON
#undef MOLD_OPEN
#undef MOLD_READY
#undef MOLD_POURING
#undef MOLD_COOLING
#undef MOLD_SET
