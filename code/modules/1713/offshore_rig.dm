// Offshore drilling rigs (persistent-zones "offshore rigs" roadmap item).
//
// Survey deep saltwater before committing a kit. A fixed shelf platform
// carries a powered wellhead. Rigs in old saves still work on their bridge
// deck, but production now shares the same persistent field reserve.

#define OFFSHORE_FIELD_CELL 8
#define OFFSHORE_FIELD_ODDS 3
#define OFFSHORE_FIELD_HASH_MOD 65521
#define OFFSHORE_RIG_YIELD_PER_RICHNESS 10
#define OFFSHORE_RESERVE_PER_RICHNESS 10000
#define OFFSHORE_LOADING_BATCH 100
#define OFFSHORE_STORM_WIND 25
#define OFFSHORE_COAST_SEARCH 6

// A stable number for the current map. Every step stays below 2^24, so the
// float arithmetic is exact and matches tests/offshore_rig/model.py.
/proc/offshore_map_seed()
	var/id = (map && map.ID) ? "[map.ID]" : ""
	var/seed = 7
	for (var/i = 1, i <= length(id), i++)
		seed = (seed * 31 + text2ascii(id, i)) % OFFSHORE_FIELD_HASH_MOD
	return seed

/proc/offshore_field_hash(seed, cell_x, cell_y, z)
	var/h = seed % OFFSHORE_FIELD_HASH_MOD
	h = (h * 31 + cell_x) % OFFSHORE_FIELD_HASH_MOD
	h = (h * 31 + cell_y) % OFFSHORE_FIELD_HASH_MOD
	h = (h * 31 + z) % OFFSHORE_FIELD_HASH_MOD
	for (var/i = 1, i <= 3, i++)
		h = (h * 251 + 17) % OFFSHORE_FIELD_HASH_MOD
	return h

// Richness 0-3 of the field under deep saltwater coordinates.
/proc/offshore_field_richness_at(seed, x, y, z)
	var/h = offshore_field_hash(seed, offshore_field_cell(x), offshore_field_cell(y), z)
	if (h % OFFSHORE_FIELD_ODDS)
		return 0
	return 1 + (round(h / OFFSHORE_FIELD_ODDS) % 3)

/// Returns the grid cell number that a map coordinate falls in.
/proc/offshore_field_cell(coordinate)
	return round((coordinate - 1) / OFFSHORE_FIELD_CELL)

/// Returns the anchor turf of the offshore field cell containing T, or null if T is not open sea.
/proc/offshore_field_anchor(turf/T)
	if (!offshore_sea_turf(T))
		return null
	return locate(1 + offshore_field_cell(T.x) * OFFSHORE_FIELD_CELL, 1 + offshore_field_cell(T.y) * OFFSHORE_FIELD_CELL, T.z)

// A normal saved object at a stable field coordinate. It belongs to the field,
// not to a rig or its deck, and is deliberately kept even at zero reserve.
/obj/structure/offshore_field_reserve
	name = "offshore oil field reserve"
	invisibility = INVISIBILITY_MAXIMUM
	mouse_opacity = 0
	anchored = TRUE
	density = FALSE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = TRUE
	var/petroleum_remaining = 0
	var/max_reserve = 0
	var/last_drawn_at = 0

/obj/structure/offshore_field_reserve/craft_cargo()
	return FALSE // A hull crossing this tile must leave the geology behind.

/obj/structure/offshore_field_reserve/ex_act(severity)
	return FALSE

/obj/structure/offshore_field_reserve/fire_act(temperature)
	return FALSE

/// Returns the oil reserve marker of the field at T, creating it when create is set and the field has oil.
/proc/offshore_field_reserve(turf/T, create = FALSE)
	var/turf/A = offshore_field_anchor(T)
	if (!A)
		return null
	var/obj/structure/offshore_field_reserve/F = locate() in A // any storey: a hidden record, not something standing on a storey
	if (F)
		if (F.max_reserve <= 0)
			F.max_reserve = max(F.petroleum_remaining, offshore_oil_richness(T) * OFFSHORE_RESERVE_PER_RICHNESS)
			F.last_drawn_at = world.realtime
		else if (F.petroleum_remaining < F.max_reserve && F.last_drawn_at && (world.realtime - F.last_drawn_at >= NPC_OFFSHORE_RECOVERY_DS))
			F.petroleum_remaining = min(F.max_reserve, F.petroleum_remaining + round(F.max_reserve * 0.25))
			F.last_drawn_at = world.realtime
		return F
	if (!create || persistence_admission_blocked())
		return null
	var/richness = offshore_oil_richness(T)
	if (!richness)
		return null
	F = new(A)
	F.petroleum_remaining = richness * OFFSHORE_RESERVE_PER_RICHNESS
	F.max_reserve = F.petroleum_remaining
	F.last_drawn_at = world.realtime
	return F

/// Returns TRUE when T lies over the continental shelf, where offshore rigs can be built.
/proc/offshore_on_shelf(turf/T)
	if (!offshore_sea_turf(T) || !map)
		return FALSE
	// On the water storeys the platform's piles and the drill go down to the
	// bottom storey under it: the shelf is where that bottom lies shallow
	// (multiz/storey_sea_columns.dm).
	if (sea_storey_diving_on())
		return sea_zone_for_storey(sea_seabed_storey(T)) == SEA_ZONE_SHELF
	// Ocean maps without seabed simulation can still have a coastal shelf.
	// Look only within the same surface radius; map edges are not land.
	for (var/dx = -OFFSHORE_COAST_SEARCH, dx <= OFFSHORE_COAST_SEARCH, dx++)
		var/radius_y = OFFSHORE_COAST_SEARCH - abs(dx)
		for (var/dy = -radius_y, dy <= radius_y, dy++)
			var/turf/shore = locate(T.x + dx, T.y + dy, T.z)
			if (istype(shore, /turf/floor) && !shore.density && !istype(shore, /turf/floor/beach/water) && sea_zone_for_distance(abs(dx) + abs(dy)) == SEA_ZONE_SHELF)
				return TRUE
	return FALSE

/// Returns the built vessel at T if there is one afloat there, otherwise null.
/proc/offshore_vessel(turf/T)
	var/datum/craft/C = craft_holding(T)
	return C && C.ledger && istype(C.body, /datum/craft_body/built) && !hull_depth_underwater(T) ? C : null

/// Returns TRUE when the boat H is on is anchored and holding still.
/proc/offshore_boat_stationary(mob/H)
	if (!H)
		return FALSE
	var/datum/craft/C = offshore_vessel(get_turf(H))
	if (C)
		return C.anchored && !C.making_way() && C.ledger.held() && !C.turning_to
	var/turf/T = get_turf(H)
	var/obj/structure/vehicle/boat/seat = istype(H.loc, /obj/structure/vehicle/boat) ? H.loc : H.buckled
	if (istype(seat) && seat.anchored && get_turf(seat) == T)
		return TRUE
	for (var/obj/structure/vehicle/boat/B in T) // any storey: the boat is matched by its rider
		if (B.anchored && (B.driver == H || (H in B.ontop)))
			return TRUE
	return FALSE

/obj/item/weapon/offshore_survey_kit
	name = "offshore survey kit"
	desc = "Survey an adjacent tile from a stopped, anchored boat. The report identifies oil, the shelf and depleted fields."
	icon = 'icons/obj/offshore_survey_kit.dmi'
	icon_state = "offshore_survey_kit"
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/offshore_survey_kit/attack_self(mob/H)
	offshore_survey(get_step(H, H.dir), H)

/obj/item/weapon/offshore_survey_kit/resolve_attack_turf(atom/A, mob/H, icon_x, icon_y)
	var/turf/T = A
	if (!istype(T) || !H.Adjacent(T))
		return ..()
	offshore_survey(T, H)
	return TRUE

/// Surveys the water turf T from an anchored boat and reports shelf and oil richness to H. Returns TRUE on success.
/obj/item/weapon/offshore_survey_kit/proc/offshore_survey(turf/T, mob/H)
	if (!T || !H || loc != H || T.z != H.z || !within_reach(T, H) || !offshore_boat_stationary(H))
		if (H)
			to_chat(H, SPAN_WARNING("Anchor your boat beside the water you want to survey."))
		return FALSE
	var/richness = offshore_oil_richness(T)
	var/obj/structure/offshore_field_reserve/F = offshore_field_reserve(T)
	to_chat(H, SPAN_NOTICE("[T.x], [T.y]: [offshore_on_shelf(T) ? "shelf" : "not buildable shelf"]; [F && F.petroleum_remaining <= 0 ? "depleted" : offshore_richness_text(richness)] oil field."))
	// On the water storeys the sounding line reads the depth too.
	if (sea_storey_diving_on())
		var/depth = sea_depth_text(T)
		if (depth)
			to_chat(H, SPAN_NOTICE(depth))
	return TRUE

/obj/covers/bridge/offshore
	name = "fixed offshore platform"
	desc = "A steel working deck supported by piles on the continental shelf. Build a drilling rig here and connect it to power."
	span_type = /obj/item/weapon/bridge_span/offshore

/obj/item/weapon/bridge_span/offshore
	name = "offshore platform kit"
	desc = "Lower this platform onto a surveyed oil field on the shelf from an anchored workboat."
	deck_type = /obj/covers/bridge/offshore

/obj/item/weapon/bridge_span/offshore/span_problem(turf/T, mob/H)
	if (!T || !H || T.z != H.z || get_dist(T, H) != 1 || !(get_dir(H, T) in cardinal) || !offshore_boat_stationary(H))
		return "Anchor your workboat beside the platform site."
	if (!offshore_on_shelf(T) || !offshore_oil_richness(T))
		return "The platform needs an oil field on the continental shelf. Survey the site first."
	if (persistence_admission_blocked())
		return "Wait for world saving or restoration to finish."
	if (locate(/obj/covers) in T)
		return "Something already covers that water."
	for (var/atom/movable/A in T) // any storey: the bridge deck spans the whole tile
		if (A.density || istype(A, /obj/structure/vehicleparts) || istype(A, /obj/structure/vehicle))
			return "There is not enough room for the platform."
	return null

// Open-sea surface water: deep saltwater, not the seabed layer.
/// Returns TRUE when T is open sea.
/proc/offshore_sea_turf(turf/T)
	return is_open_sea(T)

/proc/offshore_oil_richness(turf/T)
	if (!offshore_sea_turf(T))
		return 0
	return offshore_field_richness_at(offshore_map_seed(), T.x, T.y, T.z)

/// Returns a word such as thin, good or rich describing a richness level.
/proc/offshore_richness_text(richness)
	switch (richness)
		if (1)
			return "a thin"
		if (2)
			return "a good"
		if (3)
			return "a rich"
	return "no"

// Null when user may build result_type where they stand, otherwise why not.
/// Returns the reason user cannot build an offshore rig where they stand, or null when they can.
/proc/offshore_rig_build_refusal(mob/user, result_type)
	if (!ispath(result_type, /obj/structure/oilwell/offshore))
		return null
	var/turf/T = user ? user.loc : null
	if (!isturf(T) || !offshore_on_shelf(T) || !istype(bridge_deck_at(T), /obj/covers/bridge/offshore))
		return "Stand on a fixed offshore platform on the shelf to build an offshore rig."
	if (storey_locate(/obj/structure/oilwell, T, user))
		return "There is already a well on this deck."
	for (var/obj/O in storey_contents(T, user))
		if (O.density)
			return "There is no room for a rig on this deck."
	if (!offshore_oil_richness(T))
		return "Your soundings find no oil beneath this stretch of sea. Try another spot further out."
	return null

/obj/structure/oilwell/offshore
	name = "offshore drilling rig"
	desc = "A steel derrick on a bridge deck, drilling into an oil field under the seabed. Connect a tank or barrel and supply power on fixed platforms."
	icon_state = "oilwell_metal"
	flammable = FALSE
	powerneeded = 4
	var/fixed_platform_required = FALSE

/obj/structure/oilwell/offshore/New()
	if (!persistence_saved_atom_construction && istype(bridge_deck_at(get_turf(src)), /obj/covers/bridge/offshore))
		fixed_platform_required = TRUE
	. = ..()

/// Returns the oil richness of the turf the rig stands on.
/obj/structure/oilwell/offshore/proc/richness()
	return isturf(loc) ? offshore_oil_richness(loc) : 0

// No spring: the seabed field is the source.
/obj/structure/oilwell/offshore/link_to_spring(load_floor_barrel = FALSE)
	base = null
	load_barrel(load_floor_barrel)
	start_extraction()

/// Returns TRUE when the rig stands on sea with a supporting bridge deck platform.
/obj/structure/oilwell/offshore/proc/offshore_supported()
	var/turf/T = get_turf(src)
	if (!isturf(loc) || !offshore_sea_turf(T))
		return FALSE
	var/obj/covers/bridge/B = bridge_deck_at(T)
	return B && !QDELETED(B) && (!fixed_platform_required || istype(B, /obj/covers/bridge/offshore))

/obj/structure/oilwell/offshore/has_source()
	if (!offshore_supported() || !richness())
		return FALSE
	var/obj/structure/offshore_field_reserve/F = offshore_field_reserve(get_turf(src))
	return !F || F.petroleum_remaining > 0

/// Returns TRUE when severe weather or storm winds force the rig to shut in.
/obj/structure/oilwell/offshore/proc/offshore_storm_hold()
	var/turf/T = get_turf(src)
	return weather_at(T) == WEATHER_EXTREME || weather_wind_ms_at(T) >= OFFSHORE_STORM_WIND

/// Returns a text describing why the rig is or is not producing.
/obj/structure/oilwell/offshore/proc/offshore_status()
	if (!offshore_supported())
		return "No supporting platform."
	if (!has_source())
		return "The oil field is dry or depleted."
	if (offshore_storm_hold())
		return "Shut in for severe weather. Production resumes after it passes."
	if (!work_barrel || !work_barrel.reagents || work_barrel.loc != src)
		return "No receiving tank or barrel."
	if (work_barrel.reagents.get_free_space() < MINIMUM_CHEMICAL_VOLUME)
		return "The receiving tank is full."
	if (fixed_platform_required && work_barrel.reagents.total_volume != work_barrel.reagents.get_reagent_amount("petroleum"))
		return "Empty the incompatible liquid from the receiving tank."
	if (fixed_platform_required && !offshore_power_available())
		return "The pump has no power."
	return "Ready to pump."

/// Returns TRUE when the rig is connected to a powered cable network with power flowing.
/obj/structure/oilwell/offshore/proc/offshore_power_available()
	return powersource && !smart_power_cut() && (src in powersource.connections) && cable_reach(powersource) && powersource.powerflow > 0

// A fixed rig keeps its pump reservation on the grid for as long as it is
// pumping, and lets it go when it idles, shuts in or stops.
/// Releases the power the rig was drawing from its power source.
/obj/structure/oilwell/offshore/proc/offshore_release_power()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)

/obj/structure/oilwell/offshore/stop_extraction()
	..()
	offshore_release_power()

/obj/structure/oilwell/offshore/pump_batch()
	if (!has_source() || persistence_admission_blocked() || offshore_storm_hold() || !work_barrel || work_barrel.loc != src || !work_barrel.reagents)
		return offshore_release_power()
	var/turf/T = get_turf(src)
	var/datum/reagents/R = work_barrel.reagents
	var/amount = min(R.get_free_space(), OFFSHORE_RIG_YIELD_PER_RICHNESS * richness())
	if (amount < MINIMUM_CHEMICAL_VOLUME)
		return offshore_release_power()
	var/draw = fixed_platform_required
	if (draw && R.total_volume != R.get_reagent_amount("petroleum"))
		return offshore_release_power()
	if (draw && !draw_cable_power())
		return offshore_release_power()
	var/obj/structure/offshore_field_reserve/F = offshore_field_reserve(T, TRUE)
	var/list/accepted = list()
	if (F && F.petroleum_remaining > 0)
		if (R.add_reagent("petroleum", min(amount, F.petroleum_remaining), accepted_amount = accepted))
			F.petroleum_remaining = max(0, F.petroleum_remaining - accepted["amount"])
			F.last_drawn_at = world.realtime
	if (!draw)
		offshore_release_power()

// Offshore rigs report their own seabed field.
/obj/structure/oilwell/offshore/field_examine_text()
	return null

/obj/structure/oilwell/offshore/fluid_supply_holder()
	return offshore_supported() ? ..() : null

/obj/structure/oilwell/offshore/examine(mob/user)
	..()
	var/richness = richness()
	var/obj/structure/offshore_field_reserve/F = offshore_field_reserve(get_turf(src))
	var/remaining = F ? F.petroleum_remaining : richness * OFFSHORE_RESERVE_PER_RICHNESS
	to_chat(user, "Field: [offshore_richness_text(richness)] oil field; [round(remaining, 0.1)] units remain. [offshore_status()]")
	if (work_barrel && work_barrel.loc == src && work_barrel.reagents)
		to_chat(user, "The connected tank or barrel holds [work_barrel.reagents.total_volume] of [work_barrel.reagents.maximum_volume] units.")

/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore
	name = "offshore oil tank"
	desc = "A large steel tank. Fit it to a rig as its buffer, or place it on an anchored cargo vessel to ship crude."
	volume = 1000
	collects_rain = FALSE

// Manual ship loading uses the same crude already present in the wellhead
// buffer. No hose crosses regions and no loading from inside other containers.
/// Returns TRUE when barrel B is beside the rig and a ready, anchored vessel can take its cargo.
/obj/structure/oilwell/offshore/proc/offshore_cargo_ready(obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/B)
	if (!B || QDELETED(B) || !isturf(B.loc) || B.z != z || storey_blocks(src, B) || get_dist(src, B) > 1 || !B.reagents)
		return FALSE
	var/datum/craft/C = offshore_vessel(get_turf(B))
	return C && C.anchored && !C.making_way() && C.ledger.held() && !C.turning_to

/// Moves a batch of petroleum from the rig's work barrel into the cargo barrel B. Returns the amount moved.
/obj/structure/oilwell/offshore/proc/offshore_load_cargo(obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/B)
	if (persistence_admission_blocked() || !offshore_supported() || offshore_storm_hold() || !offshore_cargo_ready(B) || !work_barrel || work_barrel.loc != src || !work_barrel.reagents)
		return 0
	var/datum/reagents/R = work_barrel.reagents
	if (B.reagents.total_volume != B.reagents.get_reagent_amount("petroleum"))
		return 0
	var/amount = min(OFFSHORE_LOADING_BATCH, R.get_reagent_amount("petroleum"), B.reagents.get_free_space())
	var/list/accepted = list()
	if (amount < MINIMUM_CHEMICAL_VOLUME || !B.reagents.add_reagent("petroleum", amount, accepted_amount = accepted))
		return 0
	amount = accepted["amount"]
	R.remove_reagent("petroleum", amount)
	start_extraction()
	return amount

/obj/structure/oilwell/offshore/verb/load_offshore_cargo()
	set name = "Load Offshore Oil Cargo"
	set category = "IC"
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !Adjacent(H))
		return
	var/list/options = list()
	for (var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/B in range(1, src))
		if (offshore_cargo_ready(B) && !storey_out_of_reach(H, B))
			options += B
	if (!options.len)
		to_chat(H, SPAN_WARNING("Put an offshore oil tank on an anchored ship beside the rig."))
		return
	var/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore/B = WWinput(H, "Which deck tank should take the crude?", "Offshore Oil Cargo", "Cancel", options + list("Cancel"))
	if (QDELETED(src) || QDELETED(H) || H.incapacitated() || H.z != z || storey_blocks(H, src) || !Adjacent(H) || !(B in options))
		return
	var/amount = offshore_load_cargo(B)
	to_chat(H, amount ? SPAN_NOTICE("You load [amount] units of crude petroleum.") : SPAN_WARNING("Loading stopped. Check the tank, rig, ship and weather."))

/obj/structure/oilwell/offshore/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return
	if (is_tool(W, TOOL_HAMMER))
		hammer_action(user, W, 400, list("/obj/item/stack/material/steel"), list(34))
		return
	..(W, user)

#undef OFFSHORE_FIELD_CELL
#undef OFFSHORE_FIELD_ODDS
#undef OFFSHORE_FIELD_HASH_MOD
#undef OFFSHORE_RIG_YIELD_PER_RICHNESS
#undef OFFSHORE_RESERVE_PER_RICHNESS
#undef OFFSHORE_LOADING_BATCH
#undef OFFSHORE_STORM_WIND
#undef OFFSHORE_COAST_SEARCH

// Stack recipe guard: the deck is checked again after the wait.
/datum/craft_guard/offshore_rig
	order = 70
	after_wait = TRUE

/datum/craft_guard/offshore_rig/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	var/message = offshore_rig_build_refusal(H, R.result_type)
	return message ? SPAN_WARNING(message) : null
