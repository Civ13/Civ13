// The cupola and cast iron (docs/agent-guides/crafting-resources/README.md, "Cupola and cast iron").
//
// A cupola melts pig iron and iron scrap in bulk and keeps it molten for a while. It is tapped into a ladle, and the
// ladle fills any sand mold (sand_casting.dm). It is one of the steel works (steel_works.dm): charge, fuel, firing and save all work as they do there.

#define PIG_IRON "pig iron"
#define CUPOLA_KEEPS 0.95 // of the charge; the rest goes into the slag
#define CUPOLA_BLAST_TIME 900 // deciseconds one pumping of hand bellows blows for
#define MOLTEN_STEP 5 SECONDS
#define CUPOLA_HOLD 6000 // deciseconds the iron stays molten in the cupola
#define LADLE_HOLD 1200 // and in a ladle
#define LADLE_SIZE 20
#define CAST_PIPE_UNITS 0.6 // pig iron a cast pipe melts into

/// Hard and brittle: it runs into any shape, wears faster than steel and cracks where wrought iron bends.
/material/cast_iron
	name = "cast iron"
	icon_base = "metal"
	icon_colour = "#6E6E78"
	hardness = 55
	weight = 21
	hitsound = 'sound/weapons/smash.ogg'
	integrity = 150
	resilience = 0.7
	processing_only = TRUE
	density = 92
	firmness = 90
	toughness = 45
	wear = 55
	heat_limit = 1100
	corrosion = 45
	conductivity = 12
	spring = 5
	flammable = FALSE
	magnetic = TRUE
	shaping = SHAPE_CAST

/// Returns how many units of pig iron this cast iron thing melts into, or 0 when it isn't cast iron.
/proc/cast_iron_units(obj/item/I)
	if (istype(I, /obj/item/stack/ore/iron_pig) || istype(I, /obj/item/stack/ore/casting_scrap/iron))
		var/obj/item/stack/S = I
		return S.amount
	var/obj/item/stack/pipe_lengths/L = I
	if (istype(L))
		return L.pipe_material == "cast iron" ? round(L.amount * CAST_PIPE_UNITS) : 0
	var/obj/item/machine_part/P = I
	if (istype(P))
		return P.part_material == "cast iron" ? 1 : 0
	return I && I.type == /obj/item/cannon_ball ? 3 : 0

//////////////////////////////////////////////////////////////////////////////
// The cupola

/obj/structure/steel_works/cupola
	name = "cupola furnace"
	desc = "A tall stone shaft bound with iron, for melting pig iron. Load pig iron, broken castings or cast iron parts with coke, give it a blast and light it. Tap the molten iron into a foundry ladle."
	icon = 'icons/obj/casting.dmi'
	icon_state = "cupola"
	base_state = "cupola"
	charge_name = "pig iron or iron scrap"
	charge_limit = 60
	charge_min = 10
	fuel_base = 4
	fuel_per_charge = 0.25
	burn_time = 1800
	output_type = /obj/item/stack/ore/iron_pig
	output_ratio = CUPOLA_KEEPS
	drive_draw = 2
	drive_torque_min = 600
	/// Units of molten iron at the tap hole.
	var/molten = 0
	/// Deciseconds until the molten iron sets. Saved.
	var/hold_left = 0
	var/tmp/hold_epoch = 0
	/// world.time that the blast from hand bellows lasts to.
	var/tmp/blast_until = 0

/obj/structure/steel_works/cupola/persistence_runtime_var(key)
	return key == "hold_epoch" || key == "blast_until" || ..()

/obj/structure/steel_works/cupola/update_icon()
	..()
	if (!burning && molten > 0)
		icon_state = "cupola_molten"
		set_light(2)

/obj/structure/steel_works/cupola/fuel_rates()
	return list("coke" = 1)

/obj/structure/steel_works/cupola/fuel_needed()
	return fuel_base + CEILING(charge * fuel_per_charge, 1)

/obj/structure/steel_works/cupola/accepts_charge(obj/item/I)
	return cast_iron_units(I) > 0

/obj/structure/steel_works/cupola/charge_units(obj/item/I)
	return cast_iron_units(I)

/obj/structure/steel_works/cupola/load_charge(obj/item/I, mob/living/human/H)
	if (istype(I, /obj/item/stack/ore))
		return ..()
	// A part goes in whole and is scrap from then on.
	var/units = charge_units(I)
	if (units > charge_limit - charge)
		to_chat(H, SPAN_WARNING("There is no room for \the [I] in \the [src]."))
		return
	H.visible_message(SPAN_NOTICE("[H] throws \the [I] into \the [src]."), SPAN_NOTICE("You throw \the [I] into \the [src]. It melts into [units] pig iron."))
	H.remove_from_mob(I)
	qdel(I)
	note_loaded(/obj/item/stack/ore/casting_scrap/iron, units)

/// Returns TRUE while bellows, a wheel or an engine blows air into it.
/obj/structure/steel_works/cupola/proc/has_blast()
	if (world.time < blast_until || mechanical_drive_factor(src) < 1)
		return TRUE
	for (var/obj/structure/workshop_machine/bellows/B in range(1, src))
		if (storey_same_actual_floor(src, B) && B.driven())
			return TRUE
	return FALSE

/// Hand bellows beside it blow for a minute and a half (clay_lime_fire.dm).
/obj/structure/steel_works/cupola/proc/take_blast()
	blast_until = world.time + CUPOLA_BLAST_TIME

/obj/structure/steel_works/cupola/start_problem()
	if (molten > 0)
		return "Tap the molten iron first."
	. = ..()
	if (!. && !has_blast())
		return "It needs a blast of air. Work bellows beside it, or drive it with a water wheel or an engine."

/obj/structure/steel_works/cupola/examine(mob/user, distance)
	..(user, distance)
	if (molten > 0)
		to_chat(user, SPAN_NOTICE("It holds [molten] molten iron, which sets in about [max(1, round(hold_left / 600, 1))] minute\s. Click it with a foundry ladle to tap it."))

/obj/structure/steel_works/cupola/produce(turf/T)
	molten = round(charge * output_ratio)
	visible_message(SPAN_NOTICE("The iron in \the [src] has melted: [molten] molten iron stands ready to be tapped."))
	. = molten
	start_holding(CUPOLA_HOLD)
	run_into_foundries()

/// Lets its molten iron run into casting foundries right beside it that are set to an iron casting (casting_foundry.dm).
/obj/structure/steel_works/cupola/proc/run_into_foundries()
	for (var/obj/structure/component_workbench/toolsmith/foundry/F in range(1, src))
		if (molten <= 0)
			return
		if (storey_same_actual_floor(src, F))
			F.draw_iron()

/// Keeps the iron molten for this many deciseconds more.
/obj/structure/steel_works/cupola/proc/start_holding(time_left)
	hold_left = time_left
	addtimer(CALLBACK(src, PROC_REF(hold_step), ++hold_epoch), MOLTEN_STEP)

/// Lets one step of time pass over the molten iron.
/obj/structure/steel_works/cupola/proc/hold_step(epoch)
	if (QDELETED(src) || epoch != hold_epoch || molten <= 0)
		return
	hold_left -= MOLTEN_STEP
	if (hold_left > 0)
		addtimer(CALLBACK(src, PROC_REF(hold_step), epoch), MOLTEN_STEP)
		return
	visible_message(SPAN_WARNING("Nobody tapped \the [src]. The iron runs out and sets as pig iron."))
	run_out()

/// Lets the molten iron out as pig iron.
/obj/structure/steel_works/cupola/proc/run_out()
	hold_epoch++
	hold_left = 0
	var/obj/item/stack/pigs = spawn_stack(output_type, get_turf(src), molten)
	if (pigs && storey_of(src))
		storey_load_set(pigs, storey_of(src))
	molten = 0
	update_icon()

/// Takes up to this many units of molten iron out of it. Returns how many came.
/obj/structure/steel_works/cupola/proc/tap(units)
	if (burning)
		return 0
	. = min(units, molten)
	if (. <= 0)
		return 0
	molten -= .
	if (molten <= 0)
		hold_epoch++
		hold_left = 0
	update_icon()

/obj/structure/steel_works/cupola/attackby(obj/item/I, mob/living/human/H)
	var/obj/item/weapon/foundry_ladle/L = I
	if (istype(L) && istype(H))
		if (molten <= 0 || burning)
			to_chat(H, SPAN_WARNING("There is no molten iron in \the [src] yet."))
			return
		var/took = tap(L.room())
		if (!took)
			to_chat(H, SPAN_WARNING("\The [L] is full."))
			return
		L.fill(took)
		H.visible_message(SPAN_NOTICE("[H] taps [took] molten iron from \the [src]."), SPAN_NOTICE("You tap [took] molten iron into \the [L]. It holds [L.held] of [LADLE_SIZE], and \the [src] has [molten] left."))
		playsound(loc, 'sound/effects/extinguish.ogg', 40, TRUE)
		return
	if (is_tool(I, TOOL_WRENCH) && molten > 0)
		to_chat(H, SPAN_WARNING("Tap the molten iron first."))
		return
	return ..()

/obj/structure/steel_works/cupola/can_dismantle_with_hammer(mob/user)
	if (burning || molten > 0 || charge > 0)
		to_chat(user, SPAN_WARNING("Empty \the [src] first."))
		return FALSE
	return ..()

/obj/structure/steel_works/cupola/empty_works()
	if (molten > 0 && !burning && istype(usr, /mob/living/human))
		usr.visible_message(SPAN_NOTICE("[usr] lets the iron out of \the [src]."), SPAN_NOTICE("You let the iron out of \the [src]. It sets as pig iron."))
		run_out()
		return
	..()

/obj/structure/steel_works/cupola/after_load()
	..()
	hold_epoch = 0
	if (molten > 0)
		start_holding(max(hold_left, MOLTEN_STEP))

/obj/structure/steel_works/cupola/Destroy()
	hold_epoch++
	if (isturf(loc) && molten > 0)
		run_out()
	return ..()

/obj/structure/steel_works/cupola/factory_accepts(obj/item/I, from_dir = 0)
	return molten > 0 || !istype(I, /obj/item/stack/ore) ? 0 : ..()

/obj/structure/steel_works/cupola/agent_work_row()
	var/list/row = ..()
	row["molten"] = molten
	var/problem = burning ? null : start_problem()
	if (problem)
		row["refusal"] = problem
	return row

//////////////////////////////////////////////////////////////////////////////
// The ladle

/obj/item/weapon/foundry_ladle
	name = "foundry ladle"
	desc = "A clay-lined iron bucket on a long bar. Fill it with molten iron at a cupola and pour it into a sand mold or a casting foundry."
	icon = 'icons/obj/casting.dmi'
	icon_state = "ladle"
	w_class = ITEM_SIZE_LARGE
	force = 7
	throwforce = 7
	flags = CONDUCT
	/// Units of molten iron in it.
	var/held = 0
	/// Deciseconds until that sets. Saved.
	var/hold_left = 0
	var/tmp/hold_epoch = 0

/obj/item/weapon/foundry_ladle/persistence_runtime_var(key)
	return key == "hold_epoch" || ..()

/obj/item/weapon/foundry_ladle/update_icon()
	icon_state = held > 0 ? "ladle_full" : "ladle"
	set_light(held > 0 ? 1 : 0)

/obj/item/weapon/foundry_ladle/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE(held > 0 ? "It holds [held] of [LADLE_SIZE] molten iron. Pour it within about [max(1, round(hold_left / 600, 1))] minute\s, or use it in your hand to pour it out as pig iron." : "It holds up to [LADLE_SIZE] molten iron."))

/// Returns how much more it holds.
/obj/item/weapon/foundry_ladle/proc/room()
	return LADLE_SIZE - held

/// Puts this much molten iron in it. A fresh pour heats up what is there.
/obj/item/weapon/foundry_ladle/proc/fill(units)
	held = min(LADLE_SIZE, held + units)
	start_holding(LADLE_HOLD)
	update_icon()

/// Takes this much iron out of it.
/obj/item/weapon/foundry_ladle/proc/pour_out(units)
	held = max(0, held - units)
	if (!held)
		hold_epoch++
		hold_left = 0
	update_icon()

/obj/item/weapon/foundry_ladle/proc/start_holding(time_left)
	hold_left = time_left
	addtimer(CALLBACK(src, PROC_REF(hold_step), ++hold_epoch), MOLTEN_STEP)

/// Lets one step of time pass over the iron in it.
/obj/item/weapon/foundry_ladle/proc/hold_step(epoch)
	if (QDELETED(src) || epoch != hold_epoch || held <= 0)
		return
	hold_left -= MOLTEN_STEP
	if (hold_left > 0)
		addtimer(CALLBACK(src, PROC_REF(hold_step), epoch), MOLTEN_STEP)
		return
	var/turf/T = get_turf(src)
	T?.visible_message(SPAN_WARNING("The iron in \the [src] sets and drops out in a lump."))
	drop_pigs()

/// Leaves its iron beside it as pig iron.
/obj/item/weapon/foundry_ladle/proc/drop_pigs()
	var/obj/item/stack/pigs = spawn_stack(/obj/item/stack/ore/iron_pig, get_turf(src), held)
	if (pigs && storey_of(src))
		storey_load_set(pigs, storey_of(src))
	pour_out(held)

/obj/item/weapon/foundry_ladle/attack_self(mob/user)
	if (held <= 0)
		to_chat(user, SPAN_NOTICE("\The [src] is empty."))
		return
	user.visible_message(SPAN_NOTICE("[user] pours \the [src] out on the ground."), SPAN_NOTICE("You pour the iron out. It sets as [held] pig iron."))
	drop_pigs()

/obj/item/weapon/foundry_ladle/after_load()
	..()
	hold_epoch = 0
	if (held > 0)
		start_holding(max(hold_left, MOLTEN_STEP))
	update_icon()

/obj/item/weapon/foundry_ladle/Destroy()
	hold_epoch++
	return ..()

/// Pours what the mold still needs from ladle L.
/obj/structure/molding_box/proc/pour_from_ladle(obj/item/weapon/foundry_ladle/L, mob/living/human/H)
	if (L.held <= 0)
		to_chat(H, SPAN_WARNING("\The [L] is empty. [next_step()]"))
		return FALSE
	var/amount = take_metal(PIG_IRON, L.held)
	if (!amount)
		to_chat(H, SPAN_WARNING(next_step()))
		return FALSE
	L.pour_out(amount)
	H.visible_message(SPAN_NOTICE("[H] pours [amount] molten iron into \the [src]."), SPAN_NOTICE("You pour in [amount] molten iron. [next_step()]"))
	return TRUE

//////////////////////////////////////////////////////////////////////////////
// Cast iron things

/obj/structure/oven/woodstove/cast
	name = "cast iron stove"
	desc = "A stove bolted together from cast iron plates and fueled with wood logs. Its oven fires shaped clay, including bowls, casting molds and written clay tablets."
	color = "#b4b4bc"

/obj/structure/oven/woodstove/cast/melts_into()
	return list(PIG_IRON = melted_share(casting_units(type, PIG_IRON)))

/obj/structure/oven/woodstove/cast/melting_refusal()
	return on ? "Put \the [src] out first." : ..()

/// Loose pipes. Each lays one tile of pipe.
/obj/item/stack/pipe_lengths
	name = "cast iron pipes"
	singular_name = "pipe"
	desc = "Lengths of cast iron pipe. Click the ground beside you to lay one, or use them in your hand to lay one where you stand."
	icon = 'icons/obj/casting.dmi'
	icon_state = "pipe_lengths"
	can_stack = TRUE
	w_class = ITEM_SIZE_LARGE
	max_amount = 20
	force = 6
	throwforce = 6
	flags = CONDUCT
	/// The pipe it lays, and the material of that pipe.
	var/pipe_type = /obj/structure/fluid_pipe/plain
	var/pipe_material = "cast iron"

/obj/item/stack/pipe_lengths/stack_compatible(obj/item/stack/S)
	return S && S.type == type && ..()

/obj/item/stack/pipe_lengths/update_icon()
	icon_state = initial(icon_state)

/obj/item/stack/pipe_lengths/attack_self(mob/user)
	lay_pipe(get_turf(user), user)

/obj/item/stack/pipe_lengths/resolve_attack_turf(atom/A, mob/user, icon_x, icon_y)
	if (!isturf(A) || !within_reach(user, A))
		return ..()
	lay_pipe(A, user)
	return TRUE

/// Returns why user can't lay a pipe on T, or null.
/obj/item/stack/pipe_lengths/proc/lay_problem(turf/T, mob/user)
	if (!istype(T, /turf/floor) || T.density)
		return "You can't lay a pipe there."
	for (var/obj/structure/fluid_pipe/P in T) // any storey: the storey is checked here
		if (storey_of(P) == storey_of(user))
			return "There is already a pipe there."
	return null

/// Lays one length on T for user.
/obj/item/stack/pipe_lengths/proc/lay_pipe(turf/T, mob/user)
	var/problem = lay_problem(T, user)
	if (problem)
		to_chat(user, SPAN_WARNING(problem))
		return FALSE
	if (!do_after(user, 1 SECOND, T) || QDELETED(src) || amount < 1 || lay_problem(T, user) || !within_reach(user, T))
		return FALSE
	var/kind = pipe_type
	var/material_name = pipe_material
	if (!use(1))
		return FALSE
	var/obj/structure/fluid_pipe/P = new kind(T, material_name)
	storey_fitting_settle(P, user)
	playsound(T, 'sound/items/Ratchet.ogg', 40, TRUE)
	user.visible_message(SPAN_NOTICE("[user] lays a pipe."), SPAN_NOTICE("You lay a pipe."))
	return TRUE

#undef PIG_IRON
#undef CUPOLA_KEEPS
#undef CUPOLA_BLAST_TIME
#undef MOLTEN_STEP
#undef CUPOLA_HOLD
#undef LADLE_HOLD
#undef LADLE_SIZE
#undef CAST_PIPE_UNITS
