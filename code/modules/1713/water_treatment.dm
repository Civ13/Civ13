// Water storage and treatment, and sewage works (docs/water-treatment.md).
//
// Water side:
// - A water tower is a large holding tank on a pipe network. Pumps fill it;
//   it feeds the sinks, taps, toilets and showers on its network by gravity
//   even while no pump runs.
// - A slow sand filter bed sits inline on an aqueduct. Foul water that runs
//   through it comes out clean, until the scum on the sand chokes it: scrape
//   it with a shovel.
// - A chlorinator on a pipe network, charged with chlorine or bleach, kills
//   the germs an intake draws from a dirty river before they reach a tap.
//
// Sewage side:
// - A leach field beside a septic tank lets its liquid soak away, so it digests
//   faster, but the ground around a working field fouls wells close by.
// - A trickling filter or an aeration basin on a sewer outfall, beside its
//   settling tank, digests the sludge the tank catches, and even a full tank's
//   overflow then runs out treated instead of fouling the river. The aeration
//   basin works three times as fast but needs power.

#define WATER_TOWER_VOLUME 4000
#define WATER_TOWER_RATE 15
#define SAND_FILTER_CLOG 120
#define CHLORINATOR_VOLUME 100
#define CHLORINE_PER_DOSE 0.2
#define LEACH_FIELD_FOUL_RANGE 2
#define LEACH_FIELD_MAX 2
// Real deciseconds a sewage works takes to digest one load of sludge.
#define SEWAGE_WORKS_DIGEST_TIME 18000

// ---- water tower ----------------------------------------------------------

/obj/structure/fluid_tank/water_tower
	name = "water tower"
	desc = "A riveted tank up on braced legs. Pumps fill it, and it feeds the taps, sinks, toilets and showers on its pipes by its own weight, even while no pump runs."
	icon = 'icons/obj/water_tower.dmi'
	icon_state = "water_tower"
	layer = MOB_LAYER + 0.1
	not_movable = TRUE
	filter_reagent = "water"

/obj/structure/fluid_tank/water_tower/New()
	..()
	reagents.maximum_volume = WATER_TOWER_VOLUME
	update_icon()

/obj/structure/fluid_tank/water_tower/update_icon()
	icon_state = reagents && reagents.get_reagent_amount("water") >= WATER_TOWER_VOLUME / 4 ? "water_tower" : "water_tower_low"

/obj/structure/fluid_tank/water_tower/fluid_receive(id, amount, data)
	. = ..()
	if (.)
		update_icon()

// Runs at the start of every network step, pump or no pump: towers holding
// water feed the sinks on their network, up to WATER_TOWER_RATE each.
/// Feeds the sink-tier members of the network from its water towers by gravity. Returns the units moved.
/datum/fluid_network/proc/water_tower_step()
	. = 0
	for (var/obj/structure/fluid_tank/water_tower/W in members)
		if (!member_ok(W) || !W.anchored || !W.reagents)
			continue
		var/budget = min(WATER_TOWER_RATE, W.reagents.get_reagent_amount("water"))
		if (budget <= 0)
			continue
		for (var/obj/D in members)
			if (budget <= 0)
				break
			if (D == W || !member_ok(D) || D.fluid_demand_tier() != FLUID_TIER_SINK)
				continue
			var/amount = min(budget, D.fluid_demand("water"))
			if (amount <= 0)
				continue
			W.reagents.remove_reagent("water", amount)
			var/taken = D.fluid_receive("water", amount, null)
			if (taken < amount)
				W.reagents.add_reagent("water", amount - taken)
			budget -= taken
			. += taken
		W.update_icon()

// ---- chlorinator ------------------------------------------------------------

/obj/structure/water_chlorinator
	name = "chlorinator"
	desc = "A chlorine cylinder and flow tube rigged to a water pipe. Charged with chlorine or bleach, it kills the germs in river water before they reach a tap. Pour it in, or pipe it from a tank."
	icon = 'icons/obj/water_treatment.dmi'
	icon_state = "chlorinator"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	flags = OPENCONTAINER | NOREACT

/obj/structure/water_chlorinator/New()
	..()
	create_reagents(CHLORINATOR_VOLUME)
	fluid_mark_dirty()

/obj/structure/water_chlorinator/Destroy()
	fluid_mark_dirty()
	return ..()

/// Returns how much disinfectant the chlorinator holds.
/obj/structure/water_chlorinator/proc/charge()
	return reagents ? reagents.get_reagent_amount("chlorine") + reagents.get_reagent_amount("bleach") : 0

/// Spends amount of chlorine and bleach together. Returns FALSE, spending nothing, when it holds less than amount.
/obj/structure/water_chlorinator/proc/dose(amount)
	if (amount <= 0 || charge() < amount)
		return FALSE
	for (var/id in list("chlorine", "bleach"))
		var/part = min(amount, reagents.get_reagent_amount(id))
		if (part > 0)
			reagents.remove_reagent(id, part)
			amount -= part
	update_icon()
	return TRUE

/obj/structure/water_chlorinator/update_icon()
	icon_state = charge() > 0 ? "chlorinator_on" : "chlorinator"

/obj/structure/water_chlorinator/fluid_demand_tier()
	return anchored ? FLUID_TIER_BUFFER : 0

/obj/structure/water_chlorinator/fluid_demand(id)
	if (id != "chlorine" && id != "bleach")
		return 0
	return reagents.get_free_space()

/obj/structure/water_chlorinator/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	. = fluid_add_to(reagents, id, amount, data)
	update_icon()

/obj/structure/water_chlorinator/attackby(obj/item/I, mob/living/user)
	var/obj/item/weapon/reagent_containers/C = I
	if (!istype(C) || !C.is_open_container() || !C.reagents)
		return ..()
	var/moved = 0
	for (var/id in list("chlorine", "bleach"))
		var/amount = min(C.reagents.get_reagent_amount(id), reagents.get_free_space())
		if (amount > 0)
			C.reagents.remove_reagent(id, amount)
			reagents.add_reagent(id, amount)
			moved += amount
	if (moved <= 0)
		to_chat(user, SPAN_WARNING("\The [src] takes only chlorine or bleach[reagents.get_free_space() <= 0 ? ", and it is full" : ""]."))
		return TRUE
	update_icon()
	to_chat(user, SPAN_NOTICE("You charge \the [src] with [round(moved, 0.1)] units."))
	return TRUE

/obj/structure/water_chlorinator/examine(mob/user, distance = -1)
	. = ..()
	if (. && within_reach(src, user, 2))
		to_chat(user, charge() > 0 ? SPAN_NOTICE("It holds [round(charge(), 0.1)] units of disinfectant.") : SPAN_WARNING("It is empty. Charge it with chlorine or bleach."))

// Called by network_step() for every germ it would move: a charged
// chlorinator on the network kills them where they come in.
/// Returns TRUE when a charged chlorinator on the network kills amount units of germs, spending its chlorine.
/datum/fluid_network/proc/kill_germs(amount)
	for (var/obj/structure/water_chlorinator/C in members)
		if (member_ok(C) && C.anchored && C.dose(max(0.05, amount * CHLORINE_PER_DOSE)))
			return TRUE
	return FALSE

// ---- slow sand filter -------------------------------------------------------

/obj/structure/aqueduct/sand_filter
	name = "slow sand filter"
	desc = "A stone bed of sand set into an aqueduct. Water seeps down through the sand and comes out clean, however foul it went in, until a mat of scum chokes the top: scrape it off with a shovel."
	icon = 'icons/obj/water_treatment.dmi'
	icon_state = "sand_filter"
	junction_icon = FALSE
	// Minutes of foul water filtered since it was last scraped.
	var/scum = 0
	var/tmp/last_filtered = -1

/obj/structure/aqueduct/sand_filter/persistence_runtime_var(key)
	return key == "last_filtered" || ..()

/// Returns TRUE when the scum has choked the filter.
/obj/structure/aqueduct/sand_filter/proc/choked()
	return scum >= SAND_FILTER_CLOG

/obj/structure/aqueduct/sand_filter/aqueduct_update_icon()
	..()
	icon_state = choked() ? "sand_filter_clogged" : (wet ? "sand_filter_wet" : "sand_filter")

// A choked bed still passes water, foul as it came.
/obj/structure/aqueduct/sand_filter/treats_water(is_foul)
	if (!is_foul || choked())
		return is_foul
	if (last_filtered != aqueduct_last_flow)
		last_filtered = aqueduct_last_flow
		scum++
		if (choked())
			aqueduct_update_icon()
	return FALSE

/obj/structure/aqueduct/sand_filter/attackby(obj/item/I, mob/living/user)
	if (!is_tool(I, TOOL_SHOVEL))
		return ..()
	if (scum <= 0)
		to_chat(user, SPAN_NOTICE("The sand is clean."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts scraping the scum off \the [src]."), SPAN_NOTICE("You start scraping the scum off the sand."))
	playsound(src, 'sound/effects/shovelling.ogg', 60, TRUE)
	if (!do_after(user, 80, src) || QDELETED(src))
		return TRUE
	scum = 0
	aqueduct_update_icon()
	to_chat(user, SPAN_NOTICE("You scrape \the [src] clean."))
	return TRUE

/obj/structure/aqueduct/sand_filter/examine(mob/user, distance = -1)
	. = ..()
	if (!. || !within_reach(src, user, 2))
		return
	if (choked())
		to_chat(user, SPAN_WARNING("A mat of scum chokes the sand: foul water runs over it unfiltered. Scrape it with a shovel."))
	else if (scum * 2 >= SAND_FILTER_CLOG)
		to_chat(user, SPAN_NOTICE("Scum is building up on the sand."))

/// Returns is_foul as it leaves this piece: a filter can clean it. Pieces carry it unchanged.
/obj/structure/aqueduct/proc/treats_water(is_foul)
	return is_foul

// ---- leach field --------------------------------------------------------------

/obj/structure/septic_leach_field
	name = "leach field"
	desc = "Perforated pipe laid in a gravel trench beside a septic tank. The tank's liquid soaks away through it, so the tank digests faster, but keep wells away: the ground around a working field fouls them."
	icon = 'icons/obj/water_treatment.dmi'
	icon_state = "leach_field"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.02
	not_movable = TRUE
	not_disassemblable = FALSE

/// Returns the septic tank next to the field that holds waste, or null.
/obj/structure/septic_leach_field/proc/working_tank()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	for (var/d in cardinal)
		for (var/obj/structure/sewer_piece/cesspit/septic/S in get_step(T, d)) // any storey: the storey is checked below
			if (QDELETED(S) || storey_of(S) != storey_of(src))
				continue
			S.digest() // count what digested away before asking
			if (S.waste > 0)
				return S
	return null

/obj/structure/septic_leach_field/examine(mob/user, distance = -1)
	. = ..()
	if (!. || !within_reach(src, user, 2))
		return
	var/found = FALSE
	for (var/d in cardinal)
		if (storey_locate(/obj/structure/sewer_piece/cesspit/septic, get_step(src, d), src))
			found = TRUE
	if (!found)
		to_chat(user, SPAN_WARNING("No septic tank lies beside it."))

/// Returns how many times faster this septic tank digests, from the leach fields beside it.
/obj/structure/sewer_piece/cesspit/septic/proc/digest_speed()
	. = 1
	var/turf/T = get_turf(src)
	if (!T)
		return
	var/fields = 0
	for (var/d in cardinal)
		for (var/obj/structure/septic_leach_field/F in get_step(T, d)) // any storey: the storey is checked below
			if (!QDELETED(F) && storey_of(F) == storey_of(src))
				fields++
	return 1 + min(LEACH_FIELD_MAX, fields)

/// Returns TRUE when a working leach field is close enough to foul A.
/proc/leach_field_fouls_near(atom/A)
	for (var/obj/structure/septic_leach_field/F in range(LEACH_FIELD_FOUL_RANGE, A))
		if (storey_of(F) == storey_of(A) && F.working_tank())
			return TRUE
	return FALSE

// ---- sewage works -----------------------------------------------------------

/obj/structure/sewage_works
	icon = 'icons/obj/water_treatment.dmi'
	anchored = TRUE
	density = TRUE
	not_movable = TRUE
	not_disassemblable = FALSE
	var/state_prefix = "trickling_filter"
	// Loads of sludge digested per SEWAGE_WORKS_DIGEST_TIME.
	var/digest_rate = 1

/obj/structure/sewage_works/New()
	..()
	update_icon()

/// Returns TRUE when the works is treating sewage now.
/obj/structure/sewage_works/proc/working()
	return TRUE

/obj/structure/sewage_works/update_icon()
	icon_state = working() ? "[state_prefix]_on" : state_prefix

/// Returns the settling tank this works serves: on its tile or beside it, on an outfall.
/obj/structure/sewage_works/proc/served_tank()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	for (var/turf/N in list(T) + floor_drain_cardinals(T))
		for (var/obj/structure/sewer_settling_tank/S in N) // any storey: the storey is checked below
			if (!QDELETED(S) && storey_of(S) == storey_of(src))
				return S
	return null

/obj/structure/sewage_works/examine(mob/user, distance = -1)
	. = ..()
	if (!. || !within_reach(src, user, 2))
		return
	var/obj/structure/sewer_settling_tank/S = served_tank()
	if (!S)
		to_chat(user, SPAN_WARNING("It treats nothing here. Set it beside the settling tank on a sewer outfall."))
	else if (!working())
		to_chat(user, SPAN_WARNING("It is not running."))
	else
		to_chat(user, SPAN_NOTICE("It digests the sludge in the settling tank beside it, and its outflow leaves the river clean."))

/obj/structure/sewage_works/trickling_filter
	name = "trickling filter"
	desc = "A round tank of broken stone with a turning sprinkler arm. Settled sewage trickles down over the stones, where a living slime eats it. Set it beside the settling tank on a sewer outfall."
	icon_state = "trickling_filter"

/obj/structure/sewage_works/aeration_basin
	name = "aeration basin"
	desc = "A concrete basin where blowers bubble air through the sewage, so the sludge digests three times as fast as on a trickling filter. Set it beside the settling tank on a sewer outfall and lay a powered cable under it."
	icon_state = "aeration_basin"
	state_prefix = "aeration_basin"
	digest_rate = 3
	powerneeded = 20
	var/on = TRUE

/obj/structure/sewage_works/aeration_basin/working()
	return on && draw_cable_power()

// Gives back its share of the grid while the blowers stand still.
/// Releases the basin's power reservation on its cable.
/obj/structure/sewage_works/aeration_basin/proc/release_power()
	var/need = powerneeded
	powerneeded = 0
	draw_cable_power()
	powerneeded = need

/obj/structure/sewage_works/aeration_basin/attackby(obj/item/I, mob/living/user)
	if (!istype(I, /obj/item/stack/cable_coil))
		return ..()
	if (powersource)
		to_chat(user, SPAN_WARNING("There's already a cable connected to \the [src]."))
		return TRUE
	var/obj/item/stack/cable_coil/CC = I
	var/obj/structure/cable/C = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
	if (!C)
		return TRUE
	SET_LAZY(powersource, C)
	C.connections |= src
	C.rebuild_supply()
	update_icon()
	to_chat(user, SPAN_NOTICE("You connect the cable to \the [src]."))
	return TRUE

/obj/structure/sewage_works/aeration_basin/attack_hand(mob/living/user)
	if (!istype(user))
		return ..()
	on = !on
	if (!on)
		release_power()
	update_icon()
	user.visible_message(SPAN_NOTICE("[user] [on ? "starts" : "stops"] the blowers on \the [src]."), SPAN_NOTICE("You [on ? "start" : "stop"] the blowers.[on && !working() ? " Nothing happens: it needs a powered cable under it." : ""]"))

/obj/structure/sewer_settling_tank/var/digested_at = 0

/// Returns the working sewage works beside this settling tank that digests fastest, or null.
/obj/structure/sewer_settling_tank/proc/sewage_works()
	var/turf/T = get_turf(src)
	if (!T)
		return null
	var/obj/structure/sewage_works/best = null
	for (var/turf/N in list(T) + floor_drain_cardinals(T))
		for (var/obj/structure/sewage_works/W in N) // any storey: the storey is checked below
			if (!QDELETED(W) && storey_of(W) == storey_of(src) && W.working() && (!best || W.digest_rate > best.digest_rate))
				best = W
	return best

// Counts what digested since it was last looked at: nothing ticks.
/// Digests the tank's sludge on a working sewage works beside it, by the real time elapsed.
/obj/structure/sewer_settling_tank/proc/sewage_digest()
	var/obj/structure/sewage_works/W = sewage_works()
	if (!W || sludge <= 0)
		digested_at = world.realtime
		return
	var/per = SEWAGE_WORKS_DIGEST_TIME / W.digest_rate
	var/loads = round((world.realtime - digested_at) / per)
	if (loads <= 0)
		return
	sludge = max(0, sludge - loads)
	digested_at += loads * per
	sewer_update_icon()

/// Returns TRUE when a sewage works treats what overflows this tank.
/obj/structure/sewer_settling_tank/proc/treats_overflow()
	return !!sewage_works()

#undef WATER_TOWER_VOLUME
#undef WATER_TOWER_RATE
#undef SAND_FILTER_CLOG
#undef CHLORINATOR_VOLUME
#undef CHLORINE_PER_DOSE
#undef LEACH_FIELD_FOUL_RANGE
#undef LEACH_FIELD_MAX
#undef SEWAGE_WORKS_DIGEST_TIME
