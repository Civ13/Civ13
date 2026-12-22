// ============================================================
// Upkeep for single-object vehicles (docs/vehicle-maintenance.md, part 7)
// ------------------------------------------------------------
// Bicycles, motorcycles, carriages, rafts and boats are one object each, so
// their parts are vars on that object. "Inspect vehicle" on any of them
// opens one window: each part with its condition and a button for the hand
// job that keeps it up. A button walks you to the vehicle, takes the tool
// and spares from your hands, bags or what lies on the vehicle's tile, and
// does the same job a click would do, with the same timer.
//
// New wear, by hand anywhere and with no workshop:
// - Bicycle (and running bike, pedal airship): wheels wear by distance,
//   three times as fast off roads and floors, twice as fast on a bent
//   frame; worn wheels slow the pace and a wrench trues them. The chain
//   wears by distance: under a quarter it slips (the ride stops) until oil
//   is worked into it. Shots bend the frame; a hammer straightens it.
// - Motorcycle (M125, forklift): wheels as a bicycle's (worn out, she will
//   not move); shots dent the frame (its health) and may hole the fuel tank,
//   which then drips fuel each tile until a welder seals it. A hammer beats
//   the frame out.
// - Carriage and chariot: wheels and axle wear by distance, worse off the
//   road; the harness wears too. Worn wheels slow her; a broken wheel, axle
//   or harness stops her. Wood mends wheels, a hammer the axle, and leather
//   or rope the harness.
// Rafts, canoes and boats keep their own upkeep (naval/small_boat_upkeep.dm,
// naval/small_craft_leaks.dm); the window shows it and its buttons call it.
// ============================================================

#define UPKEEP_FULL 100
#define UPKEEP_WORN 60
#define UPKEEP_FAILING 25
#define UPKEEP_MEND 50
#define UPKEEP_TIME 50
#define BIKE_WHEEL_WEAR 0.01
#define BIKE_CHAIN_WEAR 0.008
#define BIKE_CHAIN_SLIP_CHANCE 10
#define BIKE_CHAIN_OIL 2
#define MOTO_WHEEL_WEAR 0.01
#define MOTO_TANK_LEAK 0.5
#define MOTO_LEAK_CHANCE 30
#define CART_WHEEL_WEAR 0.008
#define CART_AXLE_WEAR 0.005
#define CART_HARNESS_WEAR 0.006
#define UPKEEP_ROUGH 3
#define UPKEEP_INSPECT_REACH 1
#define UPKEEP_INSPECT_VIEW 6

/obj/structure/vehicle/bicycle/var/wheel_condition = UPKEEP_FULL
/obj/structure/vehicle/bicycle/var/chain_condition = UPKEEP_FULL
/obj/structure/vehicle/bicycle/var/frame_condition = UPKEEP_FULL
/obj/structure/vehicle/motorcycle/var/wheel_condition = UPKEEP_FULL
/obj/structure/vehicle/motorcycle/var/tank_leak = FALSE
/obj/structure/vehicle/carriage/var/wheel_condition = UPKEEP_FULL
/obj/structure/vehicle/carriage/var/axle_condition = UPKEEP_FULL
/obj/structure/vehicle/carriage/var/harness_condition = UPKEEP_FULL

/// Returns "good", "warn" or "bad" for a part condition.
/proc/upkeep_tone(condition)
	if (condition <= 0)
		return "bad"
	return condition < UPKEEP_WORN ? "warn" : "good"

/// Returns a part condition as text, as "worn (42%)".
/proc/upkeep_value(condition, broken_word = "broken")
	if (condition <= 0)
		return capitalize(broken_word)
	return "[capitalize(vehicle_part_band(condition))] ([round(condition)]%)"

/// Returns the pace multiplier for wheels in this condition.
/proc/upkeep_wheel_pace(condition)
	if (condition < UPKEEP_FAILING)
		return 1.35
	if (condition < UPKEEP_WORN)
		return 1.15
	return 1

// ------------------------------------------------------------ hooks every vehicle answers

/// Called by do_move after the vehicle stepped from start. Wears its parts.
/obj/structure/vehicle/proc/upkeep_step(turf/start)
	return

/// Returns why the vehicle's parts stop it moving, or null.
/obj/structure/vehicle/proc/upkeep_move_refusal()
	return null

/// Returns the pace multiplier from the vehicle's parts.
/obj/structure/vehicle/proc/upkeep_pace_factor()
	return 1

/// Handles W used on the vehicle for upkeep. Returns TRUE when handled.
/obj/structure/vehicle/proc/upkeep_attackby(obj/item/W, mob/living/user)
	return FALSE

/// Tells user how the vehicle's parts are.
/obj/structure/vehicle/proc/upkeep_examine(mob/user)
	return

/// Returns the Inspect window's part rows.
/obj/structure/vehicle/proc/upkeep_rows()
	return list(panel_row("Frame", upkeep_value(health * 100 / max(1, initial(health))), upkeep_tone(health * 100 / max(1, initial(health)))))

/// Returns the job kinds the vehicle needs now.
/obj/structure/vehicle/proc/upkeep_kinds()
	return list()

/// Returns what still stops the vehicle; empty when ready.
/obj/structure/vehicle/proc/upkeep_needs()
	return list()

/// Returns list(main item, other item or null) for job kind from Q's sources, or text saying what is missing.
/obj/structure/vehicle/proc/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	return "nothing to do"

/// Returns a short label for job kind.
/obj/structure/vehicle/proc/upkeep_job_label(kind)
	return replacetext(kind, "_", " ")

/// Returns TRUE when the step from start to the vehicle's tile was off roads and floors.
/obj/structure/vehicle/proc/upkeep_rough(turf/start)
	var/turf/T = get_turf(src)
	return T && !T.terrain_smoothed()

/// Returns the vehicle's worn parts as name = condition, for a region crossing.
/obj/structure/vehicle/proc/upkeep_record()
	. = list()
	for (var/key in upkeep_record_keys())
		var/value = vars[key]
		if (key == "tank_leak")
			if (value)
				.[key] = 1
		else if (isnum(value) && value < UPKEEP_FULL)
			.[key] = round(value, 0.01)

/// Returns the upkeep vars this kind of vehicle carries across a region edge.
/obj/structure/vehicle/proc/upkeep_record_keys()
	return list()

/obj/structure/vehicle/bicycle/upkeep_record_keys()
	return list("wheel_condition", "chain_condition", "frame_condition")

/obj/structure/vehicle/motorcycle/upkeep_record_keys()
	return list("wheel_condition", "tank_leak")

/obj/structure/vehicle/carriage/upkeep_record_keys()
	return list("wheel_condition", "axle_condition", "harness_condition")

/// Returns TRUE when L is a valid upkeep record.
/proc/upkeep_record_ok(list/L)
	if (!islist(L) || L.len > 4)
		return FALSE
	for (var/key in L)
		if (!(key in list("wheel_condition", "chain_condition", "frame_condition", "axle_condition", "harness_condition", "tank_leak")))
			return FALSE
		var/value = L[key]
		if (!isnum(value) || value < 0 || value > UPKEEP_FULL)
			return FALSE
	return TRUE

/// Puts the conditions of upkeep record L back on this vehicle.
/obj/structure/vehicle/proc/upkeep_apply(list/L)
	if (!upkeep_record_ok(L))
		return
	var/list/keys = upkeep_record_keys()
	for (var/key in L)
		if (key in keys)
			vars[key] = key == "tank_leak" ? !!L[key] : L[key]
	refresh_upkeep_overlays()

// ------------------------------------------------------------ bicycles

/obj/structure/vehicle/bicycle/upkeep_step(turf/start)
	var/rough = upkeep_rough(start) ? UPKEEP_ROUGH : 1
	var/bent = frame_condition < UPKEEP_WORN ? 2 : 1
	wheel_condition = max(0, wheel_condition - BIKE_WHEEL_WEAR * rough * bent)
	chain_condition = max(0, chain_condition - BIKE_CHAIN_WEAR)
	refresh_upkeep_overlays()

/obj/structure/vehicle/bicycle/upkeep_pace_factor()
	return upkeep_wheel_pace(wheel_condition)

/// Returns TRUE when the worn chain slips this step.
/obj/structure/vehicle/bicycle/proc/chain_slips()
	return chain_condition < UPKEEP_FAILING && prob(BIKE_CHAIN_SLIP_CHANCE)

/obj/structure/vehicle/bicycle/bullet_act(obj/item/projectile/P, def_zone)
	. = ..()
	if (P && P.damage > 0)
		frame_condition = max(0, frame_condition - P.damage / 2)
		wheel_condition = max(0, wheel_condition - P.damage / 4)
	refresh_upkeep_overlays()

/// Returns the oil the worker can reach for a chain, or null.
/proc/upkeep_oil_container(list/items)
	for (var/obj/item/weapon/reagent_containers/glass/G in items)
		if (!G.is_open_container() || !G.reagents)
			continue
		for (var/id in train_axle_oils)
			if (G.reagents.get_reagent_amount(id) >= BIKE_CHAIN_OIL)
				return G
	return null

/obj/structure/vehicle/bicycle/upkeep_attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && wheel_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "truing the wheels of", "wheel")
	if (is_tool(W, TOOL_HAMMER) && frame_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "straightening the frame of", "frame")
	if (istype(W, /obj/item/weapon/reagent_containers/glass) && chain_condition < UPKEEP_FULL && upkeep_oil_container(list(W)))
		return upkeep_mend(user, W, "oiling the chain of", "chain")
	return FALSE

/obj/structure/vehicle/bicycle/upkeep_examine(mob/user)
	if (wheel_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its wheels are [vehicle_part_band(wheel_condition)] ([round(wheel_condition)]%) and slow it. A wrench trues them."))
	if (chain_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its chain is dry and stretched ([round(chain_condition)]%)[chain_condition < UPKEEP_FAILING ? " and slips" : ""]. Work some oil into it."))
	if (frame_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its frame is bent ([round(frame_condition)]%) and wears the wheels. A hammer straightens it."))

/obj/structure/vehicle/bicycle/upkeep_rows()
	return list(
		panel_row("Frame", upkeep_value(frame_condition, "bent"), upkeep_tone(frame_condition), frame_condition < UPKEEP_FULL ? list(panel_button("Straighten", "job", "frame")) : null),
		panel_row("Wheels", upkeep_value(wheel_condition, "worn out"), upkeep_tone(wheel_condition), wheel_condition < UPKEEP_FULL ? list(panel_button("True", "job", "wheel")) : null),
		panel_row("Chain", upkeep_value(chain_condition, "slipping"), chain_condition < UPKEEP_FAILING ? "bad" : upkeep_tone(chain_condition), chain_condition < UPKEEP_FULL ? list(panel_button("Oil", "job", "chain")) : null))

/obj/structure/vehicle/bicycle/upkeep_kinds()
	. = list()
	if (frame_condition < UPKEEP_WORN)
		. += "frame"
	if (wheel_condition < UPKEEP_WORN)
		. += "wheel"
	if (chain_condition < UPKEEP_WORN)
		. += "chain"

/obj/structure/vehicle/bicycle/upkeep_needs()
	. = list()
	if (chain_condition < UPKEEP_FAILING)
		. += "the chain oiled"

/obj/structure/vehicle/bicycle/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	switch (kind)
		if ("wheel")
			if (wheel_condition >= UPKEEP_FULL)
				return "nothing to true"
			return Q.tool_job(TOOL_WRENCH, "a wrench")
		if ("frame")
			if (frame_condition >= UPKEEP_FULL)
				return "nothing to straighten"
			return Q.tool_job(TOOL_HAMMER, "a hammer")
		if ("chain")
			if (chain_condition >= UPKEEP_FULL)
				return "nothing to oil"
			var/obj/item/O = upkeep_oil_container(Q.sources())
			return O ? list(O, null) : "an open container with a little oil or fat"
	return ..()

/obj/structure/vehicle/bicycle/upkeep_job_label(kind)
	var/list/L = list("wheel" = "truing the wheels", "frame" = "straightening the frame", "chain" = "oiling the chain")
	return L[kind] || ..()

// The pedal airship's gas bag keeps its own rules (pedal_airship_combat.dm).
/obj/structure/vehicle/bicycle/airship/upkeep_rows()
	. = ..()
	. += list(panel_row("Gas bag", bag_holes ? "Holed in [bag_holes] place\s" : "Whole", bag_holes ? "warn" : "good", bag_holes ? list(panel_button("Patch", "job", "bag")) : null))

/obj/structure/vehicle/bicycle/airship/upkeep_kinds()
	. = ..()
	if (bag_holes)
		. += "bag"

/obj/structure/vehicle/bicycle/airship/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	if (kind == "bag")
		if (!bag_holes)
			return "nothing to patch"
		var/obj/item/I = Q.find_item(/obj/item/stack/material/cloth)
		return I ? list(I, null) : "cloth"
	return ..()

/obj/structure/vehicle/bicycle/airship/upkeep_job_label(kind)
	return kind == "bag" ? "patching the gas bag" : ..()

// ------------------------------------------------------------ motorcycles

/obj/structure/vehicle/motorcycle/upkeep_step(turf/start)
	wheel_condition = max(0, wheel_condition - MOTO_WHEEL_WEAR * (upkeep_rough(start) ? UPKEEP_ROUGH : 1))
	if (tank_leak && fueltank && fueltank.reagents && fueltank.reagents.total_volume > 0)
		fueltank.reagents.remove_any(MOTO_TANK_LEAK)
	refresh_upkeep_overlays()

/obj/structure/vehicle/motorcycle/upkeep_move_refusal()
	return wheel_condition <= 0 ? "its wheels are worn out: true them with a wrench" : null

/obj/structure/vehicle/motorcycle/bullet_act(obj/item/projectile/P, def_zone)
	. = ..()
	if (!P || P.damage <= 0)
		return
	health = max(1, health - P.damage / 4)
	wheel_condition = max(0, wheel_condition - P.damage / 4)
	if (fueltank && !tank_leak && prob(MOTO_LEAK_CHANCE))
		tank_leak = TRUE
		visible_message(SPAN_WARNING("Fuel starts dripping from \the [src]'s holed tank!"))
	refresh_upkeep_overlays()

/obj/structure/vehicle/motorcycle/upkeep_attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WELDER) && tank_leak)
		return upkeep_mend(user, W, "sealing the fuel tank of", "tank")
	if (is_tool(W, TOOL_WRENCH) && wheel_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "truing the wheels of", "wheel")
	if (is_tool(W, TOOL_HAMMER) && health < initial(health))
		return upkeep_mend(user, W, "beating out the frame of", "frame")
	return FALSE

/obj/structure/vehicle/motorcycle/upkeep_examine(mob/user)
	if (wheel_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its wheels are [wheel_condition <= 0 ? "worn out" : vehicle_part_band(wheel_condition)] ([round(wheel_condition)]%). A wrench trues them."))
	if (tank_leak)
		to_chat(user, SPAN_WARNING("Its fuel tank is holed and drips. A welder seals it."))
	if (health < initial(health) * UPKEEP_WORN / 100)
		to_chat(user, SPAN_WARNING("Its frame is dented. A hammer beats it out."))

/obj/structure/vehicle/motorcycle/examine(mob/user)
	..()
	upkeep_examine(user)

/obj/structure/vehicle/motorcycle/upkeep_rows()
	var/frame = health * 100 / max(1, initial(health))
	. = list(
		panel_row("Frame", upkeep_value(frame, "wrecked"), upkeep_tone(frame), frame < UPKEEP_FULL ? list(panel_button("Beat out", "job", "frame")) : null),
		panel_row("Wheels", upkeep_value(wheel_condition, "worn out"), upkeep_tone(wheel_condition), wheel_condition < UPKEEP_FULL ? list(panel_button("True", "job", "wheel")) : null))
	if (fueltank)
		. += list(panel_row("Fuel tank", "[tank_leak ? "Holed, dripping. " : ""][round(fueltank.reagents.total_volume)] of [fueltank.reagents.maximum_volume] units", tank_leak ? "bad" : "good", tank_leak ? list(panel_button("Seal", "job", "tank")) : null))
	if (engine)
		. += list(panel_row("Engine", engine.broken ? "Broken" : (engine.on ? "Running" : "Stopped"), engine.broken ? "bad" : "good"))

/obj/structure/vehicle/motorcycle/upkeep_kinds()
	. = list()
	if (tank_leak)
		. += "tank"
	if (wheel_condition < UPKEEP_WORN)
		. += "wheel"
	if (health < initial(health) * UPKEEP_WORN / 100)
		. += "frame"

/obj/structure/vehicle/motorcycle/upkeep_needs()
	. = list()
	if (wheel_condition <= 0)
		. += "the wheels trued"
	if (fueltank && fueltank.reagents.total_volume <= 0)
		. += "fuel"

/obj/structure/vehicle/motorcycle/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	switch (kind)
		if ("wheel")
			if (wheel_condition >= UPKEEP_FULL)
				return "nothing to true"
			return Q.tool_job(TOOL_WRENCH, "a wrench")
		if ("tank")
			if (!tank_leak)
				return "nothing to seal"
			return Q.tool_job(TOOL_WELDER, "a welder")
		if ("frame")
			if (health >= initial(health))
				return "nothing to beat out"
			return Q.tool_job(TOOL_HAMMER, "a hammer")
	return ..()

/obj/structure/vehicle/motorcycle/upkeep_job_label(kind)
	var/list/L = list("wheel" = "truing the wheels", "tank" = "sealing the fuel tank", "frame" = "beating out the frame")
	return L[kind] || ..()

// ------------------------------------------------------------ carriages

/obj/structure/vehicle/carriage/upkeep_step(turf/start)
	var/rough = upkeep_rough(start)
	wheel_condition = max(0, wheel_condition - CART_WHEEL_WEAR * (rough ? UPKEEP_ROUGH : 1))
	axle_condition = max(0, axle_condition - CART_AXLE_WEAR * (rough ? 2 : 1))
	harness_condition = max(0, harness_condition - CART_HARNESS_WEAR)
	if (!wheel_condition || !axle_condition || !harness_condition)
		visible_message(SPAN_DANGER("\The [src] lurches to a stop: its [!harness_condition ? "harness parts" : (!axle_condition ? "axle cracks" : "wheel breaks")]!"))
	refresh_upkeep_overlays()

/obj/structure/vehicle/carriage/upkeep_move_refusal()
	if (harness_condition <= 0)
		return "\The [src]'s harness has parted: mend it with leather or rope."
	if (axle_condition <= 0)
		return "\The [src]'s axle is cracked: mend it with a hammer."
	if (wheel_condition <= 0)
		return "\The [src] has a broken wheel: mend it with wood."
	return null

/obj/structure/vehicle/carriage/upkeep_pace_factor()
	return upkeep_wheel_pace(wheel_condition)

/obj/structure/vehicle/carriage/bullet_act(obj/item/projectile/P, def_zone)
	. = ..()
	if (!P || P.damage <= 0)
		return
	health = max(1, health - P.damage / 4)
	if (prob(30))
		wheel_condition = max(0, wheel_condition - P.damage / 2)
	refresh_upkeep_overlays()

/obj/structure/vehicle/carriage/upkeep_attackby(obj/item/W, mob/living/user)
	if ((istype(W, /obj/item/stack/material/wood) || istype(W, /obj/item/stack/material/woodplank)) && wheel_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "mending the wheels of", "wheel")
	if (is_tool(W, TOOL_HAMMER) && axle_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "mending the axle of", "axle")
	if ((istype(W, /obj/item/stack/material/leather) || istype(W, /obj/item/stack/material/rope)) && harness_condition < UPKEEP_FULL)
		return upkeep_mend(user, W, "mending the harness of", "harness")
	return FALSE

/obj/structure/vehicle/carriage/upkeep_examine(mob/user)
	if (wheel_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its wheels are [wheel_condition <= 0 ? "broken" : vehicle_part_band(wheel_condition)] ([round(wheel_condition)]%). Wood mends them."))
	if (axle_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its axle is [axle_condition <= 0 ? "cracked" : vehicle_part_band(axle_condition)] ([round(axle_condition)]%). A hammer mends it."))
	if (harness_condition < UPKEEP_WORN)
		to_chat(user, SPAN_WARNING("Its harness is [harness_condition <= 0 ? "parted" : "fraying"] ([round(harness_condition)]%). Leather or rope mends it."))

/obj/structure/vehicle/carriage/upkeep_rows()
	return list(
		panel_row("Wheels", upkeep_value(wheel_condition), upkeep_tone(wheel_condition), wheel_condition < UPKEEP_FULL ? list(panel_button("Mend", "job", "wheel")) : null),
		panel_row("Axle", upkeep_value(axle_condition, "cracked"), upkeep_tone(axle_condition), axle_condition < UPKEEP_FULL ? list(panel_button("Mend", "job", "axle")) : null),
		panel_row("Harness", upkeep_value(harness_condition, "parted"), upkeep_tone(harness_condition), harness_condition < UPKEEP_FULL ? list(panel_button("Mend", "job", "harness")) : null),
		panel_row("Body", upkeep_value(health * 100 / max(1, initial(health))), upkeep_tone(health * 100 / max(1, initial(health)))))

/obj/structure/vehicle/carriage/upkeep_kinds()
	. = list()
	if (wheel_condition < UPKEEP_WORN)
		. += "wheel"
	if (axle_condition < UPKEEP_WORN)
		. += "axle"
	if (harness_condition < UPKEEP_WORN)
		. += "harness"

/obj/structure/vehicle/carriage/upkeep_needs()
	var/why = upkeep_move_refusal()
	return why ? list(lowertext(why)) : list()

/obj/structure/vehicle/carriage/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	switch (kind)
		if ("wheel")
			if (wheel_condition >= UPKEEP_FULL)
				return "nothing to mend"
			var/obj/item/I = Q.find_item(/obj/item/stack/material/wood) || Q.find_item(/obj/item/stack/material/woodplank)
			return I ? list(I, null) : "wood or planks"
		if ("axle")
			if (axle_condition >= UPKEEP_FULL)
				return "nothing to mend"
			return Q.tool_job(TOOL_HAMMER, "a hammer")
		if ("harness")
			if (harness_condition >= UPKEEP_FULL)
				return "nothing to mend"
			var/obj/item/I = Q.find_item(/obj/item/stack/material/leather) || Q.find_item(/obj/item/stack/material/rope)
			return I ? list(I, null) : "leather or rope"
	return ..()

/obj/structure/vehicle/carriage/upkeep_job_label(kind)
	var/list/L = list("wheel" = "mending the wheels", "axle" = "mending the axle", "harness" = "mending the harness")
	return L[kind] || ..()

// ------------------------------------------------------------ the shared mend

/// User mends part ("wheel", "chain", "frame", "tank", "axle", "harness") with W. Returns TRUE (handled).
/obj/structure/vehicle/proc/upkeep_mend(mob/living/user, obj/item/W, doing, part)
	if (!user)
		return TRUE
	if (driver || length(ontop))
		to_chat(user, SPAN_WARNING("Everyone has to get off \the [src] first."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts [doing] \the [src]."), SPAN_NOTICE("You start [doing] \the [src]..."))
	if (!do_after(user, UPKEEP_TIME, src) || QDELETED(src) || QDELETED(W) || driver || length(ontop))
		return TRUE
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		if (!S.use(1))
			return TRUE
	else if (istype(W, /obj/item/weapon/reagent_containers/glass))
		var/obj/item/weapon/reagent_containers/glass/G = W
		var/used = FALSE
		for (var/id in train_axle_oils)
			if (G.reagents.get_reagent_amount(id) >= BIKE_CHAIN_OIL)
				G.reagents.remove_reagent(id, BIKE_CHAIN_OIL)
				used = TRUE
				break
		if (!used)
			return TRUE
	upkeep_restore(part)
	to_chat(user, SPAN_NOTICE("You finish [doing] \the [src]."))
	return TRUE

/// Puts back what one mend of part restores.
/obj/structure/vehicle/proc/upkeep_restore(part)
	return

/obj/structure/vehicle/bicycle/upkeep_restore(part)
	switch (part)
		if ("wheel")
			wheel_condition = min(UPKEEP_FULL, wheel_condition + UPKEEP_MEND)
		if ("frame")
			frame_condition = min(UPKEEP_FULL, frame_condition + UPKEEP_MEND)
		if ("chain")
			chain_condition = UPKEEP_FULL
	refresh_upkeep_overlays()

/obj/structure/vehicle/motorcycle/upkeep_restore(part)
	switch (part)
		if ("wheel")
			wheel_condition = min(UPKEEP_FULL, wheel_condition + UPKEEP_MEND)
		if ("tank")
			tank_leak = FALSE
		if ("frame")
			health = min(initial(health), health + initial(health) / 4)
	refresh_upkeep_overlays()

/obj/structure/vehicle/carriage/upkeep_restore(part)
	switch (part)
		if ("wheel")
			wheel_condition = min(UPKEEP_FULL, wheel_condition + UPKEEP_MEND)
		if ("axle")
			axle_condition = min(UPKEEP_FULL, axle_condition + UPKEEP_MEND)
		if ("harness")
			harness_condition = UPKEEP_FULL
	refresh_upkeep_overlays()

// ------------------------------------------------------------ rafts, canoes and boats: shown and called

/obj/structure/vehicle/raft/upkeep_rows()
	var/hull = health * 100 / max(1, initial(health))
	. = list(panel_row("Hull", leaky() ? "Leaking ([round(hull)]%)" : upkeep_value(hull), leaky() ? "bad" : upkeep_tone(hull), hull < UPKEEP_FULL ? list(panel_button("Mend", "job", "mend")) : null))
	if (has_lashings())
		. += list(panel_row("Lashings", lash_wear >= BOAT_LASH_LOOSE ? "Loose, letting water in" : (lash_wear >= BOAT_LASH_SLACK ? "Slack" : (lash_wear >= 10 ? "Fair" : "Tight")), lash_wear >= BOAT_LASH_LOOSE ? "bad" : (lash_wear >= BOAT_LASH_SLACK ? "warn" : "good"), lash_wear >= 10 ? list(panel_button("Re-lash", "job", "lash")) : null))
	if (soaks())
		. += list(panel_row("Hull soak", soak >= BOAT_SOAK_LOGGED ? "Waterlogged" : (soak >= BOAT_SOAK_HEAVY ? "Heavy" : "Dry enough"), soak >= BOAT_SOAK_LOGGED ? "bad" : (soak >= BOAT_SOAK_HEAVY ? "warn" : "good"), soak > 0 ? list(panel_button("Dress", "job", "dress")) : null))
	if (bilge > 0)
		. += list(panel_row("Bilge", "Water in her", "warn", list(panel_button("Bail", "job", "bail"))))

/obj/structure/vehicle/raft/dugout/outrigger/upkeep_rows()
	. = ..()
	if (mast)
		. += list(panel_row("Sail", sail_torn ? "Torn" : (sail_set ? "Set" : "Furled"), sail_torn ? "bad" : "good", sail_torn ? list(panel_button("Mend", "job", "sail")) : null))

/obj/structure/vehicle/raft/upkeep_kinds()
	. = list()
	if (health < initial(health))
		. += "mend"
	if (has_lashings() && lash_wear >= BOAT_LASH_SLACK)
		. += "lash"
	if (soaks() && soak >= BOAT_SOAK_HEAVY)
		. += "dress"
	if (bilge > 0)
		. += "bail"

/obj/structure/vehicle/raft/dugout/outrigger/upkeep_kinds()
	. = ..()
	if (mast && sail_torn)
		. += "sail"

/obj/structure/vehicle/raft/upkeep_needs()
	. = list()
	if (leaky())
		. += "the hull mended"

/obj/structure/vehicle/boat/upkeep_rows()
	var/hull = health * 100 / max(1, initial(health))
	. = list(panel_row("Hull", leaky() ? "Leaking ([round(hull)]%)" : upkeep_value(hull), leaky() ? "bad" : upkeep_tone(hull), hull < UPKEEP_FULL ? list(panel_button("Mend", "job", "mend")) : null))
	if (bilge > 0)
		. += list(panel_row("Bilge", "Water in her", "warn", list(panel_button("Bail", "job", "bail"))))
	if (fueltank)
		. += list(panel_row("Fuel", "[round(fueltank.reagents.total_volume)] of [fueltank.reagents.maximum_volume] units", fueltank.reagents.total_volume > 0 ? "good" : "warn"))
	if (engine)
		. += list(panel_row("Motor", engine.broken ? "Broken" : (engine.on ? "Running" : "Stopped"), engine.broken ? "bad" : "good"))

/obj/structure/vehicle/boat/upkeep_kinds()
	. = list()
	if (health < initial(health))
		. += "mend"
	if (bilge > 0)
		. += "bail"

/obj/structure/vehicle/boat/upkeep_needs()
	. = list()
	if (leaky())
		. += "the hull mended"

/// Returns list(item, null) for a small craft job, or text saying what is missing.
/obj/structure/vehicle/proc/small_craft_job(kind, datum/vehicle_jobs/single/Q)
	switch (kind)
		if ("mend")
			if (health >= initial(health))
				return "nothing to mend"
			for (var/obj/item/I in Q.sources())
				if (mends_with(I))
					return list(I, null)
			return lowertext(mend_name())
		if ("bail")
			if (bilge <= 0)
				return "nothing to bail"
			for (var/obj/item/weapon/reagent_containers/glass/bucket/B in Q.sources())
				if (small_craft_bucket_ready(B))
					return list(B, null)
			return "an empty bucket"
	return null

/obj/structure/vehicle/raft/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	var/res = small_craft_job(kind, Q)
	if (res)
		return res
	switch (kind)
		if ("lash")
			var/obj/item/I = Q.find_item(/obj/item/stack/material/rope)
			return I ? list(I, null) : "rope"
		if ("dress")
			var/obj/item/I = Q.find_item(/obj/item/weapon/reagent_containers/food/snacks/animalfat) || Q.find_item(/obj/item/stack/tarred_oakum)
			return I ? list(I, null) : "animal fat or tarred oakum"
		if ("sail")
			for (var/obj/item/stack/S in Q.sources())
				if ((istype(S, /obj/item/stack/material/cloth) || istype(S, /obj/item/stack/material/woolcloth)) && S.amount >= BOAT_SAIL_CLOTH)
					return list(S, null)
			return "[BOAT_SAIL_CLOTH] pieces of cloth"
	return ..()

/obj/structure/vehicle/boat/upkeep_job(kind, datum/vehicle_jobs/single/Q)
	var/res = small_craft_job(kind, Q)
	return res ? res : ..()

/obj/structure/vehicle/raft/upkeep_job_label(kind)
	var/list/L = list("mend" = "mending the hull", "bail" = "bailing", "lash" = "re-lashing", "dress" = "dressing the hull", "sail" = "mending the sail")
	return L[kind] || ..()

/obj/structure/vehicle/boat/upkeep_job_label(kind)
	var/list/L = list("mend" = "mending the hull", "bail" = "bailing")
	return L[kind] || ..()

// ------------------------------------------------------------ the window

/// Returns how far user stands from the vehicle.
/obj/structure/vehicle/proc/upkeep_distance(mob/user)
	if (!user || !isturf(loc) || user.z != z)
		return 1000
	. = get_dist(user, src)
	for (var/turf/T in locs)
		. = min(., get_dist(user, T))

/obj/structure/vehicle/verb/inspect_upkeep()
	set category = null
	set name = "Inspect vehicle"
	set desc = "See this vehicle's parts and queue repairs."
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H))
		return
	ui_interact(H)

/datum/topic_state/vehicle_upkeep/can_use_topic(src_object, mob/user)
	var/obj/structure/vehicle/V = src_object
	if (!istype(V) || !isliving(user) || user.stat != CONSCIOUS)
		return STATUS_CLOSE
	var/best = V.upkeep_distance(user)
	if (best <= UPKEEP_INSPECT_REACH)
		return STATUS_INTERACTIVE
	if (best <= UPKEEP_INSPECT_VIEW)
		return STATUS_UPDATE
	return STATUS_CLOSE

/obj/structure/vehicle/ui_actions(ui_key)
	return list("job", "all", "stop")

/obj/structure/vehicle/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	var/datum/topic_state/vehicle_upkeep/state = new
	open_panel(user, "Inspect: [name]", 480, 520, upkeep_sections(user), ui = ui, force_open = force_open, state = state, auto_update = TRUE)

/// Returns the Inspect window's sections as user sees them.
/obj/structure/vehicle/proc/upkeep_sections(mob/user)
	var/mob/living/human/H = user
	var/list/needs = upkeep_needs()
	var/list/top = list(panel_row("Ready to go", needs.len ? "No" : "Yes", needs.len ? "warn" : "good"))
	if (needs.len)
		top += list(panel_row("Still needs", english_list(needs), "warn"))
	var/datum/vehicle_jobs/single/Q = istype(H) ? H.vehicle_jobs : null
	var/working = istype(Q) && Q.vehicle == src && Q.busy()
	var/list/notes = list("Each button walks you to the vehicle. Tools and spares are taken from your hands, bags or what lies on it. Everyone has to be off it for most jobs.")
	if (working)
		notes += "Working on: [Q.current_label]. [Q.queue.len] more queued."
	var/list/buttons = list(panel_button("Fix everything I can", "all"))
	if (working)
		buttons += list(panel_button("Stop", "stop"))
	return list(panel_section("Condition", notes = notes, rows = top, buttons = buttons), panel_section("Parts", rows = upkeep_rows()))

/obj/structure/vehicle/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	var/mob/living/human/H = viewer
	if (!istype(H) || upkeep_distance(H) > UPKEEP_INSPECT_REACH)
		return TRUE
	var/datum/vehicle_jobs/single/Q = H.vehicle_jobs
	switch (action)
		if ("stop")
			if (Q)
				Q.stop("you stop working")
		if ("all")
			var/list/jobs = upkeep_doable(H)
			if (!jobs.len)
				to_chat(H, SPAN_NOTICE("There is nothing here you have the tools and parts for."))
			else
				upkeep_jobs_for(H).add(jobs)
		if ("job")
			var/kind = params ? params["value"] : null
			if (istext(kind) && length(kind) <= 16)
				upkeep_jobs_for(H).add(list(list(kind, src, null)))
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

/// Returns H's job queue on this vehicle, making a new one when needed.
/obj/structure/vehicle/proc/upkeep_jobs_for(mob/living/human/H)
	var/datum/vehicle_jobs/single/Q = H.vehicle_jobs
	if (!istype(Q) || Q.vehicle != src || QDELETED(Q))
		if (H.vehicle_jobs)
			H.vehicle_jobs.stop()
		H.vehicle_jobs = new /datum/vehicle_jobs/single(H, null, src)
	return H.vehicle_jobs

/// Returns the jobs H has the tools and parts for now.
/obj/structure/vehicle/proc/upkeep_doable(mob/living/human/H)
	. = list()
	var/datum/vehicle_jobs/single/probe = new(H, null, src)
	for (var/kind in upkeep_kinds())
		if (islist(upkeep_job(kind, probe)))
			. += list(list(kind, src, null))
	qdel(probe)

// ------------------------------------------------------------ the job queue

/datum/vehicle_jobs/single
	var/obj/structure/vehicle/vehicle

/datum/vehicle_jobs/single/New(mob/living/human/H, obj/structure/vehicleparts/axis/A, obj/structure/vehicle/V)
	..(H, null)
	vehicle = V

/datum/vehicle_jobs/single/Destroy()
	vehicle = null
	return ..()

/// Returns list(tool, null) for a job needing a tool with quality tool, or text naming it.
/datum/vehicle_jobs/single/proc/tool_job(tool, name)
	var/obj/item/I = find_item(null, tool)
	return I ? list(I, null) : name

/datum/vehicle_jobs/single/work()
	running = TRUE
	while (!stopped && queue && queue.len && worker && vehicle && !QDELETED(vehicle) && worker.stat == CONSCIOUS)
		if (vehicle.upkeep_distance(worker) > UPKEEP_INSPECT_VIEW)
			stop("you have left the vehicle")
			break
		var/list/job = queue[1]
		queue.Cut(1, 2)
		current_label = job_label(job)
		do_job(job)
		if (vehicle && GLOB.nanomanager)
			GLOB.nanomanager.update_uis(vehicle)
	running = FALSE
	current_label = ""
	if (vehicle && GLOB.nanomanager)
		GLOB.nanomanager.update_uis(vehicle)

/datum/vehicle_jobs/single/job_label(list/job)
	return vehicle ? vehicle.upkeep_job_label(job[1]) : job[1]

/datum/vehicle_jobs/single/sources()
	. = list()
	if (!worker)
		return
	var/obj/item/A = worker.get_active_hand()
	var/obj/item/B = worker.get_inactive_hand()
	if (A)
		. += A
	if (B)
		. += B
	. |= worker.get_contents()
	if (!vehicle)
		return
	for (var/turf/T in vehicle.locs)
		for (var/obj/item/I in storey_contents(T, worker))
			. |= I

/datum/vehicle_jobs/single/missing(list/job)
	if (!vehicle)
		return "the vehicle is gone"
	var/res = vehicle.upkeep_job(job[1], src)
	return istext(res) ? res : null

/datum/vehicle_jobs/single/do_job(list/job)
	var/res = vehicle.upkeep_job(job[1], src)
	if (istext(res))
		to_chat(worker, SPAN_WARNING("You can't get on with [job_label(job)]: you need [res]."))
		return FALSE
	if (!reach(vehicle))
		to_chat(worker, SPAN_WARNING("You can't reach \the [vehicle]."))
		return FALSE
	var/list/items = res
	if (!ready_hands(items[1], items[2]))
		return FALSE
	vehicle.attackby(items[1], worker)
	return TRUE

// ------------------------------------------------------------ worn looks

/obj/structure/vehicle/var/tmp/list/upkeep_worn_overlays
/obj/structure/vehicle/var/tmp/upkeep_worn_key

/// Returns the worn-part overlay states this vehicle should show now.
/obj/structure/vehicle/proc/upkeep_worn_states()
	return null

/// Returns the icon holding this vehicle's worn-part overlays.
/obj/structure/vehicle/proc/upkeep_worn_icon()
	return 'icons/obj/vehicles/vehicle_upkeep.dmi'

/obj/structure/vehicle/bicycle/upkeep_worn_states()
	. = list()
	if (wheel_condition < UPKEEP_WORN)
		. += "bike_wheels_worn"
	if (chain_condition < UPKEEP_WORN)
		. += "bike_chain_worn"
	if (frame_condition < UPKEEP_WORN)
		. += "bike_frame_worn"

/obj/structure/vehicle/motorcycle/upkeep_worn_states()
	. = list()
	if (wheel_condition < UPKEEP_WORN)
		. += "moto_wheels_worn"
	if (tank_leak)
		. += "moto_tank_leak"

/obj/structure/vehicle/carriage/upkeep_worn_icon()
	return 'icons/obj/vehicles/vehicle_upkeep96.dmi'

/obj/structure/vehicle/carriage/upkeep_worn_states()
	. = list()
	if (wheel_condition < UPKEEP_WORN || axle_condition < UPKEEP_WORN)
		. += "carriage_wheels_worn"
	if (harness_condition < UPKEEP_WORN)
		. += "carriage_harness_worn"

/// Shows worn tyres, chains, frames, leaks and harness on the vehicle itself.
/// force redraws even when nothing changed (after something cut the overlays).
/obj/structure/vehicle/proc/refresh_upkeep_overlays(force = FALSE)
	var/list/states = upkeep_worn_states()
	var/key = length(states) ? jointext(states, ",") : ""
	if (!force && key == (upkeep_worn_key || ""))
		return
	upkeep_worn_key = key
	if (upkeep_worn_overlays)
		overlays -= upkeep_worn_overlays
	upkeep_worn_overlays = null
	if (!length(states))
		return
	upkeep_worn_overlays = list()
	var/worn_icon = upkeep_worn_icon()
	for (var/state in states)
		upkeep_worn_overlays += image(worn_icon, state)
	overlays += upkeep_worn_overlays

#undef UPKEEP_FULL
#undef UPKEEP_WORN
#undef UPKEEP_FAILING
#undef UPKEEP_MEND
#undef UPKEEP_TIME
#undef BIKE_WHEEL_WEAR
#undef BIKE_CHAIN_WEAR
#undef BIKE_CHAIN_SLIP_CHANCE
#undef BIKE_CHAIN_OIL
#undef MOTO_WHEEL_WEAR
#undef MOTO_TANK_LEAK
#undef MOTO_LEAK_CHANCE
#undef CART_WHEEL_WEAR
#undef CART_AXLE_WEAR
#undef CART_HARNESS_WEAR
#undef UPKEEP_ROUGH
#undef UPKEEP_INSPECT_REACH
#undef UPKEEP_INSPECT_VIEW
