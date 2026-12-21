// Container temperature and stirring (chemistry and explosives upgrade, phase 1b).
//
// - A holder's temperature is worked out when it is read: it eases back to
//   room temperature on its own, so nothing processes a cooling pot.
// - Hold a container over an open flame (campfire, brazier, oven, furnace,
//   torch, fire) on grab intent to heat it. Hold it against snow, ice, a
//   block of ice or open water on grab intent to cool it.
// - A secured beaker on a heated reaction bench sits at a boil.
// - Stir an open container with a stirring rod or a spoon.
// - Reactions may ask for a temperature range or stirring. Above max_temp_c
//   a reaction runs away instead (on_overheat).

/datum/reagents/var/tmp/set_temp_c = REAGENT_ROOM_TEMP_C
/datum/reagents/var/tmp/temp_set_at = 0
/datum/reagents/var/tmp/stirred_until = 0

/// Returns the holder's temperature in degrees Celsius, eased back toward room temperature since it was last set.
/datum/reagents/proc/temperature_c()
	if (!temp_set_at)
		return REAGENT_ROOM_TEMP_C
	// A beaker on a reaction bench stays at a boil while the burner keeps the
	// bench hot (laboratory.dm), and only starts to cool once it goes out.
	var/heat_until = bench_heated_until()
	if (heat_until > temp_set_at && set_temp_c >= REAGENT_BENCH_BOIL_C)
		if (world.time < heat_until)
			return set_temp_c
		temp_set_at = heat_until
	var/elapsed = world.time - temp_set_at
	if (elapsed <= 0)
		return set_temp_c
	var/offset = (set_temp_c - REAGENT_ROOM_TEMP_C) * (0.5 ** (elapsed / REAGENT_TEMP_HALF_LIFE))
	if (abs(offset) < 0.5)
		temp_set_at = 0
		set_temp_c = REAGENT_ROOM_TEMP_C
		return REAGENT_ROOM_TEMP_C
	return REAGENT_ROOM_TEMP_C + offset

/// Returns when the reaction bench holding this beaker stops being heated, or 0 when it isn't in a bench's collector slot.
/datum/reagents/proc/bench_heated_until()
	var/obj/item/I = my_atom
	if (!istype(I))
		return 0
	var/obj/structure/reaction_bench/B = I.loc
	if (!istype(B) || B.collector != I)
		return 0
	return B.heated_until

/// Sets the holder's temperature to temp (Celsius) and lets any reaction it allows run.
/datum/reagents/proc/set_temperature_c(temp)
	set_temp_c = clamp(temp, REAGENT_MIN_TEMP_C, REAGENT_MAX_TEMP_C)
	temp_set_at = max(1, world.time)
	handle_reactions()

/// Moves the holder's temperature by delta (Celsius), never past limit. Returns the new temperature.
/datum/reagents/proc/change_temperature_c(delta, limit)
	var/now = temperature_c()
	var/target = delta > 0 ? min(now + delta, max(now, limit)) : max(now + delta, min(now, limit))
	set_temperature_c(target)
	return temperature_c()

/// Returns TRUE while the holder has been stirred recently.
/datum/reagents/proc/is_stirred()
	return stirred_until > world.time

/// Stirs the holder for a few seconds and lets any reaction that needs stirring run.
/datum/reagents/proc/stir()
	stirred_until = world.time + REAGENT_STIR_TIME
	handle_reactions()

/// Returns a plain word for how hot or cold the holder feels, or null at room temperature.
/datum/reagents/proc/temperature_word()
	var/temp = temperature_c()
	if (temp < 5)
		return "ice cold"
	if (temp < 15)
		return "cold"
	if (temp < 35)
		return null
	if (temp < 60)
		return "warm"
	if (temp < 95)
		return "hot"
	return "boiling hot"

// ---- Reaction conditions ----

/datum/chemical_reaction/var/min_temp_c = null
/datum/chemical_reaction/var/max_temp_c = null
/datum/chemical_reaction/var/needs_stirring = FALSE

/// Returns TRUE when holder's temperature and stirring suit this reaction.
/datum/chemical_reaction/proc/conditions_met(datum/reagents/holder)
	if (needs_stirring && !holder.is_stirred())
		return FALSE
	if (!isnull(min_temp_c) && holder.temperature_c() < min_temp_c)
		return FALSE
	return TRUE

/// Runs the overheat outcome when holder holds this reaction's inputs above max_temp_c. Returns TRUE when it ran.
/datum/chemical_reaction/proc/check_runaway(datum/reagents/holder)
	if (isnull(max_temp_c) || holder.temperature_c() <= max_temp_c)
		return FALSE
	if (!holder.has_all_reagents(required_reagents))
		return FALSE
	on_overheat(holder)
	return TRUE

/// What happens when this reaction's inputs get too hot. By default the mixture boils over and half of each input is lost.
/datum/chemical_reaction/proc/on_overheat(datum/reagents/holder)
	for (var/reactant in required_reagents)
		holder.remove_reagent(reactant, holder.get_reagent_amount(reactant) / 2, safety = TRUE)
	var/atom/container = holder.my_atom
	if (container && !ismob(container))
		container.visible_message(SPAN_WARNING("\The [container] froths and boils over!"))
		chemistry_effect_on(container, /obj/effect/chemistry_effect/boil_over)

// ---- Things seen at a container ----

/// A short animation played once on whatever carries or holds a container. Art: tests/sprites/create_chemistry_held.py.
/obj/effect/chemistry_effect
	// Blank until its animation is played once with flick().
	icon_state = null
	anchored = TRUE
	mouse_opacity = 0
	should_save = FALSE
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
	/// The state flicked once, and how long it runs.
	var/played_state = null
	var/play_time = 0

/obj/effect/chemistry_effect/Destroy()
	for (var/atom/movable/carrier in vis_locs)
		carrier.vis_contents -= src
	return ..()

/// Froth welling over the rim, running down and steaming.
/obj/effect/chemistry_effect/boil_over
	name = "froth"
	icon = 'icons/effects/boil_over.dmi'
	played_state = "boil_over"
	play_time = REAGENT_BOIL_OVER_TIME

/// Dust thrown up from a barrel's mouth when powder or ore is tipped in. Grey, tinted by what went in.
/obj/effect/chemistry_effect/powder_puff
	name = "dust"
	icon = 'icons/effects/powder_puff.dmi'
	played_state = "powder_puff"
	play_time = REAGENT_POWDER_PUFF_TIME

/// Plays effect_type once on container: over the person holding it, the bench it stands in, or the container itself on the ground.
/proc/chemistry_effect_on(atom/movable/container, effect_type, tint = null)
	var/atom/movable/shown_on = container
	while (shown_on && !isturf(shown_on.loc) && ismovable(shown_on.loc))
		shown_on = shown_on.loc
	if (!shown_on || !isturf(shown_on.loc))
		return null
	// It rides in the carrier's vis_contents, so it moves with them and is seen exactly where they are.
	var/obj/effect/chemistry_effect/shown = new effect_type(null)
	if (tint)
		shown.color = tint
	shown_on.vis_contents += shown
	flick(shown.played_state, shown)
	QDEL_IN(shown, shown.play_time)
	return shown

// ---- Heating and cooling by hand ----

/// Returns TRUE when A can cool a held container: snow, ice, an ice block or open water.
/proc/reagent_cooling_source(atom/A)
	return istype(A, /obj/item/weapon/ice_block) || istype(A, /obj/item/stack/ore/ice) || istype(A, /turf/floor/winter) || istype(A, /turf/floor/blue_ice) || istype(A, /turf/floor/beach/water)

/// Returns TRUE when A can heat a held container right now: an open flame, or a lit brazier or working oven, stove, griddle or fryer.
/proc/reagent_heating_source(atom/A)
	return isflamesource(A) || pour_heat_source_lit(A)

/// Heats container over flame A, or cools it against A, for user on grab intent. Returns TRUE when the click was used.
/proc/reagent_heat_or_cool(obj/item/weapon/reagent_containers/container, atom/A, mob/user)
	if (!user || user.a_intent != I_GRAB || !container || !container.reagents || !A)
		return FALSE
	var/heating = reagent_heating_source(A)
	if (!heating && !reagent_cooling_source(A))
		return FALSE
	if (!container.reagents.total_volume)
		to_chat(user, SPAN_NOTICE("\The [container] is empty."))
		return TRUE
	to_chat(user, SPAN_NOTICE(heating ? "You hold \the [container] over \the [A]..." : "You hold \the [container] against \the [A]..."))
	if (!do_after(user, REAGENT_HEAT_ACTION_TIME, A) || QDELETED(container) || !container.reagents || user.get_active_hand() != container)
		return TRUE
	if (heating && !reagent_heating_source(A))
		// It burned out or was switched off during the hold.
		to_chat(user, SPAN_WARNING("\The [A] has gone out."))
		return TRUE
	if (heating)
		container.reagents.change_temperature_c(REAGENT_HEAT_STEP_C, REAGENT_FLAME_LIMIT_C)
	else
		container.reagents.change_temperature_c(-REAGENT_COOL_STEP_C, 0)
	// A mixture brought to the boil scalds when poured, and stops once cooled (castle_pour.dm).
	container.pour_heat_from_temperature()
	var/word = container.reagents.temperature_word()
	to_chat(user, SPAN_NOTICE("\The [container] is now [word ? word : "about room temperature"]."))
	return TRUE

// ---- Stirring ----

/obj/item/weapon/stirring_rod
	name = "stirring rod"
	desc = "A thin glass rod for stirring a mixture. Use it on an open container."
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "stirring_rod"
	// Carried art: tests/sprites/create_chemistry_held.py.
	item_state = "stirring_rod"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
	w_class = ITEM_SIZE_TINY
	value = 2

/// Stirs open container target with tool for user. Returns TRUE when the click was used.
/proc/reagent_stir(obj/item/tool, atom/target, mob/user)
	if (!istype(target, /obj/item/weapon/reagent_containers/glass))
		return FALSE
	var/obj/item/weapon/reagent_containers/glass/container = target
	if (!container.reagents || !container.is_open_container())
		return FALSE
	if (!container.reagents.total_volume)
		to_chat(user, SPAN_NOTICE("\The [container] is empty."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] stirs \the [container] with \the [tool]."), SPAN_NOTICE("You stir \the [container] with \the [tool]."))
	container.reagents.stir()
	return TRUE

/obj/item/weapon/stirring_rod/attack_obj(obj/attacked, mob/user, icon_x, icon_y)
	if (reagent_stir(src, attacked, user))
		return TRUE
	return ..()

/obj/item/weapon/material/kitchen/utensil/spoon/attack_obj(obj/attacked, mob/user, icon_x, icon_y)
	if (reagent_stir(src, attacked, user))
		return TRUE
	return ..()
