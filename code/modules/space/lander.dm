// ============================================================
// Crewed flight (space settlement phase 2)
// ------------------------------------------------------------
// A launch pad is a player-built trail marker that only leads to worlds with
// a survey map (config/space/survey/<region>.json), orbit or home. Unlike a
// trail, the player who uses it picks where it flies and it is ready at once:
// no admin approval. A crewed lander built beside the pad
// is filled with rocket propellant; crew strap in on its tile and one of them
// launches. Each crew member then travels as an ordinary region traveller
// (region_travel.dm) with what they wear and carry, and the payload also says
// which lander they rode in and where it set down. The lander itself does not
// travel: the first arrival of a flight builds a landed lander at the chosen
// survey cell, and the rest of the crew join it there.
//
// A landed lander is a 3x3 deck of sealed floor around a small life-support
// core. The deck turfs ask the core for air through the outside-air hooks in
// barren_world.dm, so the cabin is one habitat ledger: no per-tile gas. Its
// oxygen, scrubber and power reserves last a few hours, enough to set up the
// first habitat module (phase 3), and one bunk on the deck can be claimed so
// the crew can make the new world home at once.
//
// Rules from docs/space-settlement-roadmap.md: no saved world.time (the
// reserves are plain amounts), the cabin ticks only while the world has
// players, and a late tick never replays a backlog.
// ============================================================

#define LANDER_PROPELLANT 300
#define LANDER_SEATS 4
// Item entries the cargo hold carries on one flight.
#define LANDER_CARGO_MAX 20
#define LANDER_CONSOLE_RANGE 7
#define LANDER_DECK_RADIUS 1
// Seconds of power for lights, heat and air at the start.
#define LANDER_POWER_SECONDS 10800
#define LANDER_OXYGEN_KPA 21
#define LANDER_INERT_KPA 79
#define LANDER_CO2_TARGET_KPA 0.4
#define LANDER_CABIN_C 20
// Buffer gas (kPa-tiles/s) a sealed powered lander filters back in after a patched breach.
#define LANDER_INERT_REPRESS_RATE 12
// Chance in percent of a rough landing on a surveyed or an unsurveyed site.
#define LANDER_ROUGH_SURVEYED 5
#define LANDER_ROUGH_UNSURVEYED 50
#define LANDER_ROUGH_BRUTE 15
// Flights home remembered at once, so one flight's crew land together.
#define LANDER_HOME_LANDINGS_MAX 50
// How far from its cell a wide craft looks for clear ground.
#define LANDER_DRIFT_TILES 6

// ---------------------------------------------------------------- propellant

/datum/reagent/rocket_propellant
	name = "Rocket propellant"
	id = "rocket_propellant"
	description = "A volatile two-part rocket fuel. Keep it away from flame and skin."
	taste_description = "burning metal"
	reagent_state = LIQUID
	color = "#c9d6a3"

/datum/reagent/rocket_propellant/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.adjustToxLoss(6 * removed)

/datum/reagent/rocket_propellant/touch_mob(var/mob/living/L, var/amount)
	if (istype(L))
		L.adjust_fire_stacks(amount / 2)

/datum/chemical_reaction/rocket_propellant
	name = "Rocket propellant"
	id = "rocket_propellant"
	result = "rocket_propellant"
	required_reagents = list("hydrazine" = 2, "nitric_acid" = 1)
	result_amount = 3

// ---------------------------------------------------------------- launch pad

/obj/structure/region_gate/trail_marker/launch_pad
	name = "launch pad"
	desc = "A blast-scarred steel apron for a crewed lander. It can only lead to a world a probe can map, to orbit, or home to the mainland from one. Use it to choose where it flies."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "steel_grid"
	layer = TURF_LAYER + 0.1
	// A pad flies off this world, so it is not held to same-world trails.
	crosses_worlds = TRUE
	// The flight being sent, while its crew depart (see travel_extra()).
	var/tmp/list/pending_flight = null
	// The lander's hold, sent with the next crew member to depart.
	var/tmp/list/pending_cargo = null

// TRUE when a survey map of region id ships with the game and the epoch has
// reached that world (survey_region_open: the Moon from 1969, Mars from
// 2026), when id is an orbit region a rocket can reach (orbital_flight.dm),
// or when id is the mainland and this world is one a lander can reach
// (a flight home, never closed by the epoch).
/// Returns TRUE when id is a place a lander can fly to: a surveyed region, the mainland or an orbit.
/proc/space_flight_destination_ok(id)
	return (survey_region_ok(id) && !!get_space_survey_map(id) && survey_region_open(id)) || space_flight_return_ok(id) || space_flight_orbit_ok(id)

// TRUE when a pad here may fly back to region id: the mainland, from a
// mapped world or an orbit world that is not the mainland itself.
/// Returns TRUE when id is the mainland and a lander may fly back to it from the current region.
/proc/space_flight_return_ok(id)
	return istext(id) && istext(shard_group.mainland) && id == shard_group.mainland && istext(shard_group.region) && shard_group.region != id && (!!get_space_survey_map(shard_group.region) || orbit_world())

// Unlike a trail, a pad may lead to orbit.
/obj/structure/region_gate/trail_marker/launch_pad/peer_choices()
	var/list/choices = list()
	if (!shard_group.enabled)
		return choices
	for (var/id in shard_group.peers)
		var/list/peer = shard_group.peers[id]
		if (peer["kind"] == "RAILYARD" || !space_flight_destination_ok(id))
			continue
		choices["[peer["name"]] ([id])"] = id
	return choices

// Players set a pad themselves: no admin approval (Val, 2026-11-15).
// Opens the pad toward region id. Returns TRUE when it did.
/obj/structure/region_gate/trail_marker/launch_pad/approve(id, by)
	if (!shard_group.enabled || !istext(id) || !(id in shard_group.peers) || !space_flight_destination_ok(id))
		return FALSE
	destination = id
	requested_destination = id
	approved = TRUE
	approved_by = by
	log_game("Launch pad at [x],[y],[z] set for [id] by [by].")
	return TRUE

/obj/structure/region_gate/trail_marker/launch_pad/pending_reason()
	return "Use the pad to choose where it should fly."

/obj/structure/region_gate/trail_marker/launch_pad/closed_reason()
	if (!approved)
		return pending_reason()
	if (destination && !space_flight_destination_ok(destination))
		return "The pad cannot fly to [destination_name()] from here. Use it to choose another destination."
	return ..()

// Crew arrive in their landed lander, never on the pad.
/obj/structure/region_gate/trail_marker/launch_pad/accepts_arrivals()
	return FALSE

/obj/structure/region_gate/trail_marker/launch_pad/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.client)
		return
	if (approved && destination)
		var/choice = WWinput(user, "The pad is set for [destination_name()]. Build a crewed lander or rocket beside it, fill it with propellant and strap in to fly.", "Launch pad", "OK", list("OK", "Change destination"))
		if (choice != "Change destination" || QDELETED(src) || !user.client || !Adjacent(user))
			return
	choose_destination(user)

// The player picks where this pad flies; it is ready at once.
/// Asks user where the launch pad should fly and sets its destination if allowed.
/obj/structure/region_gate/trail_marker/launch_pad/proc/choose_destination(mob/living/human/user)
	var/list/choices = peer_choices()
	if (!length(choices))
		to_chat(user, SPAN_WARNING("No world is within reach of a rocket from here yet."))
		return
	var/choice = player_input(user, "Where should this pad fly?", "Launch pad", null, "anything", choices, TRUE)
	if (!choice || QDELETED(src) || !user.client || !Adjacent(user) || user.incapacitated())
		return
	if (approve(choices[choice], user.ckey))
		to_chat(user, SPAN_NOTICE("The pad is set for [destination_name()]. Build a crewed lander or rocket beside it, fill it with propellant and strap in to fly."))
	else
		to_chat(user, SPAN_WARNING("The pad cannot fly there from here."))

/obj/structure/region_gate/trail_marker/launch_pad/travel_extra(mob/living/human/H)
	if (!pending_flight || !length(pending_cargo))
		return pending_flight
	var/list/flight = pending_flight.Copy()
	flight["cargo"] = pending_cargo
	return flight

// ---------------------------------------------------------------- crewed lander

/obj/structure/crewed_lander
	name = "crewed lander"
	desc = "A squat craft with seats for four and a small sealed cabin. Fill it with rocket propellant beside a launch pad that is set for its destination, strap in on its tile and launch."
	icon = 'icons/obj/rocket_ships.dmi' // tests/sprites/create_rocket_ships.py
	icon_state = "lander"
	pixel_x = -32
	pixel_y = -26
	tilt_icon = 'icons/obj/rocket_ships_tilt.dmi'
	tilt_state = "lander"
	tilt_foot = 42
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	flammable = FALSE
	var/propellant = 0
	// The docking port a flight to orbit was pointed at while it launches (orbit_docking.dm).
	var/tmp/launch_port = null
	var/propellant_needed = LANDER_PROPELLANT
	// Propellant kept for one ascent home on a sortie to a surface world.
	var/ascent_propellant = LANDER_PROPELLANT / 2
	var/seats = LANDER_SEATS
	var/cargo_max = LANDER_CARGO_MAX
	// Reagent ids the tank takes. One kind fills it at a time; fuel_kind is
	// the kind in it while it holds any (methalox.dm adds methane-oxygen).
	var/list/fuels = list("rocket_propellant")
	var/fuel_kind = null
	// Which craft sets down on a surface world (space_lander_crafts()), or null for the plain lander.
	var/craft = null
	// ckeys of the crew who strapped in; they must stay on the lander's tile.
	var/tmp/list/strapped = list()

/obj/structure/crewed_lander/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("[fuel_kind == "methalox" ? "Methalox" : "Propellant"]: [propellant]/[propellant_needed].[seats ? " Crew strapped in: [length(crew())]/[seats]." : ""] Cargo hold: [length(hold())]/[cargo_max]."))
	if (ascent_propellant)
		to_chat(user, SPAN_NOTICE("Fill it to [propellant_needed + ascent_propellant] for a sortie: it keeps enough for the ascent home after landing."))

/obj/structure/crewed_lander/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents && fuel_offered(W.reagents))
		var/took = add_propellant(W.reagents)
		if (took > 0)
			to_chat(user, SPAN_NOTICE("You fill \the [src] ([propellant]/[propellant_needed])."))
		else if (propellant >= propellant_needed + ascent_propellant)
			to_chat(user, SPAN_WARNING("\The [src] is already full."))
		else if (fuel_kind && propellant > 0)
			to_chat(user, SPAN_WARNING("\The [src]'s tank already holds [fuel_kind == "methalox" ? "methalox" : "rocket propellant"]. Fly it before you change fuel."))
		else
			to_chat(user, SPAN_WARNING("\The [src] burns only rocket propellant."))
		return
	// A hose coupled at its other end fills the tank (tank_transfer.dm).
	var/obj/item/transfer_hose/hose = W
	if (istype(hose) && hose.source)
		return
	if (istype(W))
		var/reason = stow_refusal(W)
		if (reason)
			to_chat(user, SPAN_WARNING(reason))
			return
		if (!user.drop_from_inventory(W, src))
			return
		to_chat(user, SPAN_NOTICE("You stow \the [W] in the cargo hold ([length(hold())]/[cargo_max])."))
		return
	return ..()

// ---------------------------------------------------------------- lunar kit

// Everything two people need for a short sortie on the surface, packed to fly
// in the hold. Use it to unpack it where you stand.
/obj/item/lunar_kit
	name = "lunar surface kit"
	desc = "A packed crate for a short surface sortie: two pressure suits, four air tanks, a suit patch, a rover battery and food and water for two people for three days. Use it to unpack it."
	icon = 'icons/obj/storage.dmi'
	icon_state = "densecrate"
	w_class = ITEM_SIZE_HUGE

/// Returns the packed contents of a lunar surface kit as path = count.
/proc/lunar_kit_contents()
	var/static/list/contents
	if (!contents)
		contents = list(
			/obj/item/clothing/suit/pressure_suit = 2,
			/obj/item/clothing/head/pressure_helmet = 2,
			/obj/item/pressure_tank = 4,
			/obj/item/pressure_suit_patch = 1,
			/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery = 1,
			/obj/item/weapon/reagent_containers/food/snacks/MRE/generic = 6,
			/obj/item/weapon/reagent_containers/food/drinks/bottle/canteen = 4)
	return contents

/obj/item/lunar_kit/attack_self(mob/user)
	var/turf/T = get_turf(user)
	if (!T)
		return
	var/list/contents = lunar_kit_contents()
	for (var/path in contents)
		for (var/i in 1 to contents[path])
			new path(T)
	to_chat(user, SPAN_NOTICE("You unpack \the [src]."))
	qdel(src)

// ---------------------------------------------------------------- cargo hold

/// Returns the space gear types the hold carries besides ordinary traveller items.
/proc/space_cargo_types()
	var/static/list/types
	if (!types)
		types = list(
			/obj/item/habitat_kit,
			/obj/item/lunar_kit,
			/obj/item/habitat_sealant,
			/obj/item/pressure_tank,
			/obj/item/pressure_suit_patch,
			/obj/item/space_probe,
			/obj/item/rover_kit,
			/obj/item/transfer_hose,
			/obj/item/weapon/reagent_containers/glass/barrel/fueltank/rover_battery)
	return types

/// Returns the building stacks the hold carries by kind = exact stack type.
/proc/space_cargo_stacks()
	var/static/list/stacks
	if (!stacks)
		stacks = list(
			"glass" = /obj/item/stack/material/glass,
			"plastic" = /obj/item/stack/material/plastic,
			"electronics" = /obj/item/stack/material/electronics,
			"water_ice" = /obj/item/stack/ore/ice)
	return stacks

// How an item flies in the hold, as region_travel_item_kind(), or null.
/// Returns the cargo kind text for item I if it can ride a lander flight, or null.
/proc/space_cargo_kind(obj/item/I)
	if (!istype(I))
		return null
	var/kind = region_travel_item_kind(I)
	if (kind)
		return kind
	if (istype(I, /obj/item/stack))
		var/list/stacks = space_cargo_stacks()
		for (var/good in stacks)
			if (I.type == stacks[good])
				return "stack:[good]"
		return null
	if (!length(I.contents) && space_cargo_type_allowed(I.type))
		return "type"
	return null

/// Returns TRUE when items of type path may be carried as lander cargo.
/proc/space_cargo_type_allowed(path)
	for (var/family in space_cargo_types())
		if (ispath(path, family))
			return TRUE
	return FALSE

// The path a cargo entry rebuilds, or null when it is not allowed.
/// Returns the item type for a cargo kind and amount, or null when invalid.
/proc/space_cargo_path(kind, amount)
	if (!istext(kind) || !isnum(amount))
		return null
	var/path = region_travel_item_path(kind, amount)
	if (path)
		return path
	if (copytext(kind, 1, 7) == "stack:")
		var/obj/item/stack/S = space_cargo_stacks()[copytext(kind, 7)]
		if (!S || amount < 1 || amount != round(amount) || amount > initial(S.max_amount))
			return null
		return S
	path = text2path(kind)
	if (!path || amount != 1 || !space_cargo_type_allowed(path))
		return null
	return path

// One cargo entry, list(kind, amount), for an item, or null.
/// Returns the cargo entry (kind and amount) for item I, or null when it cannot be carried.
/proc/space_cargo_entry(obj/item/I)
	var/kind = space_cargo_kind(I)
	if (!kind)
		return null
	if (kind == "type")
		return list("[I.type]", 1)
	if (copytext(kind, 1, 6) == "ammo:")
		return list(kind, region_travel_ammo_count(I))
	var/obj/item/stack/S = I
	return list(kind, S.amount)

// Rebuilds cargo entries in a crate at T. Returns the crate, or null.
/// Unpacks the cargo list into a crate at turf T and returns the crate, or null.
/proc/space_cargo_unpack(list/cargo, turf/T)
	if (!length(cargo) || !isturf(T))
		return null
	var/obj/structure/closet/crate/C = new /obj/structure/closet/crate(T)
	C.name = "lander cargo"
	for (var/list/entry in cargo)
		var/path = space_cargo_path(entry[1], entry[2])
		if (!path)
			continue
		stone_arriving_origin = region_travel_stone_origin(entry[1])
		var/obj/item/I = ispath(path, /obj/item/stack) ? new path(C, entry[2]) : new path(C)
		stone_arriving_origin = null
		if (istype(I, /obj/item/ammo_magazine))
			region_travel_fill_magazine(I, entry[2])
		else if (istype(I, /obj/item/weapon/gun/projectile))
			region_travel_unload_gun(I)
	return C

/// Returns the list of items in the lander's cargo hold.
/obj/structure/crewed_lander/proc/hold()
	var/list/found = list()
	for (var/obj/item/I in contents)
		found += I
	return found

// Null when W can go in the hold, otherwise why not.
/// Returns a text reason item W cannot be stowed in the hold, or null when it can.
/obj/structure/crewed_lander/proc/stow_refusal(obj/item/W)
	if (length(hold()) >= cargo_max)
		return "The cargo hold is full."
	if (!space_cargo_kind(W))
		return "\The [W] will not survive the flight. The hold takes building materials, space gear, tools, packaged food and medicine, and empty containers."
	return null

/// Unloads every item from the cargo hold onto the lander's tile. Returns how many were unloaded.
/obj/structure/crewed_lander/proc/unload(mob/user)
	var/turf/T = get_turf(src)
	var/count = 0
	for (var/obj/item/I in hold())
		I.forceMove(T)
		count++
	if (user)
		to_chat(user, SPAN_NOTICE(count ? "You unload [count] item\s from the cargo hold." : "The cargo hold is empty."))
	return count

// The hold as cargo entries; anything that can no longer fly is set down.
/// Packs the hold's items into a cargo list for flight, dropping any that cannot travel.
/obj/structure/crewed_lander/proc/pack_cargo()
	var/list/cargo = list()
	for (var/obj/item/I in hold())
		var/list/entry = space_cargo_entry(I)
		if (entry && space_cargo_path(entry[1], entry[2]))
			cargo += list(entry)
		else
			I.forceMove(get_turf(src))
	return cargo

// TRUE when the tank holds the flight and an ascent home.
/// Returns TRUE when the lander has enough propellant for the trip down and the ascent.
/obj/structure/crewed_lander/proc/sortie_ready()
	return ascent_propellant > 0 && propellant >= propellant_needed + ascent_propellant

// TRUE when R holds any fuel this craft burns.
/// Returns TRUE when the reagents R contain a fuel this lander can use.
/obj/structure/crewed_lander/proc/fuel_offered(datum/reagents/R)
	for (var/id in fuels)
		if (R && R.get_reagent_amount(id) > 0)
			return TRUE
	return FALSE

// The fuel id in R this tank can take now, or null: the kind already in the
// tank, or the first of fuels that R holds.
/// Returns the id of the fuel in reagents R that the lander would take, or null.
/obj/structure/crewed_lander/proc/fuel_in(datum/reagents/R)
	if (!R)
		return null
	if (propellant > 0 && fuel_kind)
		return R.get_reagent_amount(fuel_kind) > 0 ? fuel_kind : null
	for (var/id in fuels)
		if (R.get_reagent_amount(id) > 0)
			return id
	return null

/// Moves propellant from reagents R into the lander tank. Returns the amount added.
/obj/structure/crewed_lander/proc/add_propellant(datum/reagents/R)
	var/id = fuel_in(R)
	if (!id)
		return 0
	var/amount = min(propellant_needed + ascent_propellant - propellant, R.get_reagent_amount(id))
	if (amount <= 0)
		return 0
	R.remove_reagent(id, amount)
	propellant += amount
	fuel_kind = id
	return amount

// Strapped-in crew still on the lander's tile, conscious and connected.
/// Returns the strapped-in, conscious players standing on the lander.
/obj/structure/crewed_lander/proc/crew()
	var/list/found = list()
	for (var/mob/living/human/H in get_turf(src)) // any storey: strapped crew are found by ckey
		if (H.client && H.stat == CONSCIOUS && (H.client.ckey in strapped))
			found += H
	return found

/// Returns the launch pad next to the lander, or null.
/obj/structure/crewed_lander/proc/find_pad()
	for (var/obj/structure/region_gate/trail_marker/launch_pad/P in range(1, src))
		if (!QDELETED(P))
			return P
	return null

/obj/structure/crewed_lander/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (!istype(H) || !H.client)
		return
	var/strapped_in = (H.client.ckey in strapped) && get_turf(H) == get_turf(src)
	var/list/options = list(strapped_in ? "Unstrap" : "Strap in", "Launch")
	if (length(hold()))
		options += "Unload hold"
	options += "Cancel"
	var/choice = WWinput(H, "Propellant [propellant]/[propellant_needed], crew [length(crew())]/[seats], cargo [length(hold())]/[cargo_max]. Use an item on it to stow it in the hold.", capitalize(name), "Cancel", options)
	if (QDELETED(src) || !H.client || !in_range(src, H) || H.incapacitated())
		return
	switch (choice)
		if ("Strap in")
			strap_in(H)
		if ("Unstrap")
			strapped -= H.client.ckey
			to_chat(H, SPAN_NOTICE("You unstrap from \the [src]."))
		if ("Launch")
			launch_prompt(H)
		if ("Unload hold")
			unload(H)

/// Straps H into the lander if there is a free seat. Returns TRUE on success.
/obj/structure/crewed_lander/proc/strap_in(mob/living/human/H)
	if (get_turf(H) != get_turf(src))
		to_chat(H, SPAN_WARNING("Stand on \the [src] to strap in."))
		return FALSE
	if (length(crew()) >= seats)
		to_chat(H, SPAN_WARNING("Every seat is taken."))
		return FALSE
	strapped |= H.client.ckey
	to_chat(H, SPAN_NOTICE("You strap into \the [src]. Stay on its tile: you fly when a crewmate launches."))
	return TRUE

// Null when the lander may fly now, otherwise why not.
/// Returns a text reason H cannot launch the lander now, or null when it can launch.
/obj/structure/crewed_lander/proc/launch_refusal(mob/living/human/H)
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = find_pad()
	if (!pad)
		return "\The [src] must stand beside a launch pad."
	var/reason = pad.closed_reason()
	if (reason)
		return reason
	if (propellant < propellant_needed)
		return "\The [src] needs [propellant_needed] units of rocket propellant ([propellant] loaded)."
	if (!(H in crew()))
		return "Strap in before you launch."
	reason = vehicle_refusal(pad.destination)
	if (reason)
		return reason
	// Orbit needs no survey map (orbital_flight.dm).
	if (space_flight_orbit_ok(pad.destination))
		return null
	if (!space_flight_return_ok(pad.destination) && !get_space_survey_map(pad.destination))
		return "There is no survey map of [pad.destination_name()] to land by."
	if (!space_flight_return_ok(pad.destination))
		var/closed = survey_region_closed_reason(pad.destination)
		if (closed)
			return closed
	return null

// Extra fields a craft adds to its flight to orbit (orbit_reusable.dm).
/// Hook for adding extra data to the flight list. Does nothing by default.
/obj/structure/crewed_lander/proc/flight_extras(list/flight)
	return

// Null when this craft can fly to destination, otherwise why not. A lander
// cannot reach orbit; a two-stage rocket flies nowhere else.
/// Returns a text reason this vehicle cannot fly to destination, or null.
/obj/structure/crewed_lander/proc/vehicle_refusal(destination)
	if (space_flight_orbit_ok(destination))
		return "\The [src] cannot reach orbit. Build a two-stage rocket for that."
	return null

// Surveyed landing sites a nearby mission console holds for region, as
// list(label = list(x, y)).
/// Returns the landing sites in region that nearby survey consoles have surveyed.
/obj/structure/crewed_lander/proc/surveyed_sites(region)
	var/list/sites = list()
	var/datum/survey_map/M = get_space_survey_map(region)
	if (!M)
		return sites
	for (var/obj/structure/survey_console/C in range(LANDER_CONSOLE_RANGE, src))
		for (var/site in C.landing_sites_for(region))
			var/list/parts = splittext(site, ",")
			if (parts.len != 2)
				continue
			var/sx = text2num(parts[1])
			var/sy = text2num(parts[2])
			if (survey_landing_cell(M, sx, sy, 0))
				sites["Surveyed site [sx],[sy]"] = list(sx, sy)
	return sites

/// Checks launch conditions for H, asks where to land and launches the lander.
/obj/structure/crewed_lander/proc/launch_prompt(mob/living/human/H)
	var/reason = launch_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/obj/structure/region_gate/trail_marker/launch_pad/pad = find_pad()
	var/region = pad.destination
	// A flight home lands beside a launch pad on the mainland, or at its usual
	// arrival point when no pad is clear, and a flight to orbit at its capsule
	// (orbital_flight.dm).
	var/orbital = space_flight_orbit_ok(region)
	if (orbital)
		orbit_launch_prompt(H, pad, region)
		return
	if (space_flight_return_ok(region))
		var/home = WWinput(H, "Fly everyone strapped in home to [pad.destination_name()], with what they wear and carry?", "Launch", "Cancel", list("Launch", "Cancel"))
		if (home != "Launch" || QDELETED(src) || !H.client || !in_range(src, H))
			return
		reason = launch_refusal(H)
		if (!reason && (find_pad() != pad || pad.destination != region))
			reason = "The launch pad changed."
		if (!reason)
			reason = launch(pad, null, null, H)
		if (reason)
			to_chat(H, SPAN_WARNING(reason))
		return
	var/list/sites = surveyed_sites(region)
	var/unsurveyed = "Anywhere flat (unsurveyed, rough landings likely)"
	var/list/options = list()
	for (var/label in sites)
		options += label
	options += unsurveyed
	var/choice = player_input(H, "Where should the lander set down on [pad.destination_name()]? Everyone strapped in flies, with what they wear and carry. [sortie_ready() ? "It keeps propellant for the ascent home." : "It cannot fly home again: fill it to [propellant_needed + ascent_propellant] for a sortie."]", "Launch", null, "anything", options, TRUE)
	if (!choice || QDELETED(src) || !H.client || !in_range(src, H))
		return
	// The prompt slept: check everything again.
	reason = launch_refusal(H)
	if (!reason && (find_pad() != pad || pad.destination != region))
		reason = "The launch pad changed."
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/list/site = sites[choice]
	var/result = launch(pad, site ? site[1] : null, site ? site[2] : null, H)
	if (result)
		to_chat(H, SPAN_WARNING(result))

// Sends every strapped-in crew member to the pad's world, landing at survey
// cell lx,ly (or any flat cell when null). Returns null once anyone left, or
// the reason nobody did.
/// Launches the lander from pad, holding the crew still during the flight. Returns a message when it fails.
/obj/structure/crewed_lander/proc/launch(obj/structure/region_gate/trail_marker/launch_pad/pad, lx = null, ly = null, mob/living/human/notify = null)
	// The crew are held still and the lander guarded until it flies or stays (travel_hold.dm).
	var/datum/travel_hold/held = travel_hold_begin(crew(), pad.destination_name(), list(src, pad), list(get_turf(src)))
	. = launch_on(pad, lx, ly, notify)
	travel_hold_end(held)

// A flight to orbit: dock at a free berth that welcomes the crew, or (while
// a lot is free) fly a capsule of their own (orbital_flight.dm).
/// Asks H which station berth or open orbit to fly to, then launches into orbit.
/obj/structure/crewed_lander/proc/orbit_launch_prompt(mob/living/human/H, obj/structure/region_gate/trail_marker/launch_pad/pad, region)
	var/party = party_train_party_of(H)
	var/list/berths = orbit_docking_berth_choices(region, party)
	var/open = "Open orbit: a capsule of your own"
	var/list/options = list()
	for (var/label in berths)
		options += label
	if (!space_flight_orbit_full(region))
		options += open
	if (!options.len)
		to_chat(H, SPAN_WARNING("No station in [pad.destination_name()] has a free docking port for you, and there is no free space left there."))
		return
	var/choice = player_input(H, "Where should the capsule go in [pad.destination_name()]? Everyone strapped in flies, with what they wear and carry. A capsule shelters you for a few hours; docked at a station port, its crew walk aboard through the hatch.", "Launch", null, "anything", options, TRUE)
	if (!choice || QDELETED(src) || !H.client || !in_range(src, H))
		return
	var/reason = launch_refusal(H)
	if (!reason && (find_pad() != pad || pad.destination != region))
		reason = "The launch pad changed."
	var/port = null
	if (!reason && choice != open)
		port = berths[choice]
		// The berth must still be free when the rocket goes.
		if (!orbit_docking_berth_listed(region, port, party_train_party_of(H)))
			reason = "That docking port is no longer free. Choose another."
	else if (!reason && space_flight_orbit_full(region))
		reason = "There is no free space left in [pad.destination_name()]; choose a free docking port."
	if (!reason)
		launch_port = port
		reason = launch(pad, null, null, H)
		if (!QDELETED(src))
			launch_port = null
	if (reason)
		to_chat(H, SPAN_WARNING(reason))

/// Carries out the launch from pad to its destination, optionally to the landing cell lx, ly. Returns a message when it fails.
/obj/structure/crewed_lander/proc/launch_on(obj/structure/region_gate/trail_marker/launch_pad/pad, lx, ly, mob/living/human/notify)
	var/port = launch_port
	var/destination = pad.destination
	var/homeward = space_flight_return_ok(destination)
	var/orbital = space_flight_orbit_ok(destination)
	var/surveyed = !isnull(lx)
	var/list/cell = null
	if (!homeward && !orbital)
		var/datum/survey_map/M = get_space_survey_map(pad.destination)
		if (!M)
			return "There is no survey map of [pad.destination_name()] to land by."
		cell = surveyed ? survey_landing_cell(M, lx, ly, 0) : survey_landing_cell(M, null, null, 0)
		if (!cell)
			return "There is no flat ground to land on there."
	// A sleeping world is woken first; that can take a while.
	if (shard_group.enabled && shard_group.peers[pad.destination] && shard_group.peers[pad.destination]["state"] != "UP")
		var/woke = shard_group.wake_peer(pad.destination, notify)
		if (woke)
			return woke
		if (QDELETED(src) || QDELETED(pad) || pad.destination != destination || !pad.approved)
			return "The launch was called off."
	var/lander_id = "[shard_group.region || "world"]-[num2text(world.realtime, 20)]-[rand(1000, 9999)]"
	var/list/flight
	if (homeward)
		flight = list("lander" = lander_id, "return" = 1)
	else if (orbital)
		flight = list("lander" = lander_id, "orbit" = 1)
		if (orbit_docking_valid_id(port))
			flight["port"] = port
		flight_extras(flight)
	else
		flight = list(
			"lander" = lander_id,
			"landing" = list(cell[1], cell[2]),
			"surveyed" = surveyed ? 1 : 0,
			"rough" = prob(surveyed ? LANDER_ROUGH_SURVEYED : LANDER_ROUGH_UNSURVEYED) ? 1 : 0)
		// A sortie keeps one ascent's propellant to fly the crew home again.
		if (sortie_ready())
			flight["sortie"] = 1
		if (craft)
			flight["craft"] = craft
	var/departed = 0
	var/list/refusals = list()
	pad.pending_flight = flight
	// The hold flies with the first crew member who departs.
	var/list/cargo = pack_cargo()
	var/cargo_sent = 0
	for (var/mob/living/human/H in crew())
		pad.pending_cargo = (length(cargo) && !cargo_sent) ? cargo : null
		// Departures can wait on escrow, so the pad is checked for each one.
		var/reason = (QDELETED(pad) || pad.destination != destination || !pad.approved) ? "The launch pad changed." : pad.travel_refusal(H)
		if (!reason)
			var/list/items = H.region_travel_items()
			if (istext(items))
				reason = items
		if (!reason)
			H.record_persistence_owner()
			reason = pad.depart(H)
		if (reason == "departed")
			departed++
			if (pad.pending_cargo)
				cargo_sent = length(cargo)
				for (var/obj/item/I in hold())
					qdel(I)
		else
			refusals += "[H.real_name]: [reason]"
			to_chat(H, SPAN_WARNING("You stay behind: [reason]"))
	pad.pending_flight = null
	pad.pending_cargo = null
	if (!departed)
		return refusals.len ? "Nobody could fly. [jointext(refusals, " ")]" : "Nobody is strapped in."
	if (homeward)
		log_game("Crewed flight: [departed] crew left [x],[y],[z] for home at [pad.destination] (lander [flight["lander"]]).")
	else if (orbital)
		log_game("Crewed flight: [departed] crew left [x],[y],[z] for orbit at [pad.destination] (capsule [flight["lander"]][flight["port"] ? ", docking at port [flight["port"]]" : ""]).")
	else
		log_game("Crewed flight: [departed] crew left [x],[y],[z] for [pad.destination] (lander [flight["lander"]], cell [cell[1]],[cell[2]], [surveyed ? "surveyed" : "unsurveyed"][flight["rough"] ? ", rough" : ""]).")
	if (cargo_sent)
		log_game("Crewed flight: lander [flight["lander"]] carried [cargo_sent] cargo item\s.")
	// Whatever did not fly stays on the pad.
	unload()
	visible_message(SPAN_DANGER("\The [src] roars off the pad on a column of fire!"))
	qdel(src)
	return null

// ---------------------------------------------------------------- payload

// TRUE when a travel payload's flight fields are absent or well formed.
/// Returns TRUE when the flight payload list P is well formed.
/proc/space_flight_payload_ok(list/P)
	if (isnull(P["lander"]))
		return isnull(P["landing"]) && isnull(P["surveyed"]) && isnull(P["rough"]) && isnull(P["return"]) && isnull(P["orbit"]) && isnull(P["cargo"]) && isnull(P["sortie"]) && isnull(P["seats"]) && isnull(P["port"]) && isnull(P["capsule"]) && isnull(P["craft"])
	// A modular rocket's capsule record rides a flight to orbit and home (rocket_reuse.dm).
	if (!isnull(P["capsule"]) && ((isnull(P["orbit"]) && isnull(P["return"])) || !rocket_capsule_record_ok(P["capsule"])))
		return FALSE
	// Only a flight to orbit docks at a station's port (orbit_docking.dm).
	if (!isnull(P["port"]) && (isnull(P["orbit"]) || !orbit_docking_valid_id(P["port"])))
		return FALSE
	var/id = P["lander"]
	if (!istext(id) || !length(id) || length(id) > 64)
		return FALSE
	if (!isnull(P["cargo"]))
		var/list/cargo = P["cargo"]
		if (!islist(cargo) || !cargo.len || cargo.len > LANDER_CARGO_MAX)
			return FALSE
		for (var/list/entry in cargo)
			if (entry.len != 2 || !space_cargo_path(entry[1], entry[2]))
				return FALSE
		for (var/entry in cargo)
			if (!islist(entry))
				return FALSE
	// Only a landing on a surface world says which craft sets down.
	if (!isnull(P["craft"]) && (!istext(P["craft"]) || !space_lander_crafts()[P["craft"]] || !isnull(P["return"]) || !isnull(P["orbit"])))
		return FALSE
	// A flight home carries no landing: the crew arrive like any traveller.
	if (!isnull(P["return"]))
		return P["return"] == 1 && isnull(P["orbit"]) && isnull(P["landing"]) && isnull(P["surveyed"]) && isnull(P["rough"]) && isnull(P["sortie"]) && isnull(P["seats"])
	// A flight to orbit arrives in its capsule (orbital_flight.dm).
	if (!isnull(P["orbit"]))
		return P["orbit"] == 1 && isnull(P["landing"]) && isnull(P["surveyed"]) && isnull(P["rough"]) && isnull(P["sortie"]) && (isnull(P["seats"]) || space_flight_seats_ok(P["seats"]))
	var/list/cell = P["landing"]
	if (!islist(cell) || cell.len != 2)
		return FALSE
	for (var/v in cell)
		if (!isnum(v) || v < 1 || v > 1000 || v != round(v))
			return FALSE
	for (var/flag in list("surveyed", "rough"))
		if (!(P[flag] in list(0, 1)))
			return FALSE
	if (!isnull(P["sortie"]) && P["sortie"] != 1)
		return FALSE
	return TRUE

// ---------------------------------------------------------------- landed lander

/// Returns craft id = the landed lander type it sets down as.
/proc/space_lander_crafts()
	return list("kettle" = /obj/structure/landed_lander/kettle)

var/global/list/landed_landers = list()

/turf/floor/lander_deck
	name = "lander deck"
	desc = "The sealed floor of a landed craft's cabin."
	icon = 'icons/obj/machines/submarine.dmi'
	icon_state = "steel_grid"

/// Returns the landed lander near this deck floor, or null.
/turf/floor/lander_deck/proc/lander()
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (!QDELETED(L) && L.z == z && abs(L.x - x) <= LANDER_DECK_RADIUS && abs(L.y - y) <= LANDER_DECK_RADIUS)
			return L
	return null

/turf/floor/lander_deck/tilt_walls()
	var/obj/structure/landed_lander/L = lander()
	return L ? L.hull_panels() : null

/turf/floor/lander_deck/outside_air_breathable()
	var/obj/structure/landed_lander/L = lander()
	return L ? L.cabin().breathable() : FALSE

/turf/floor/lander_deck/outside_ambient_c()
	var/obj/structure/landed_lander/L = lander()
	return L ? L.cabin().temperature : (orbit_world() ? orbit_ambient_c() : barren_ambient_c())

/obj/structure/bed/lander_bunk
	name = "lander bunk"
	desc = "A fold-down bunk in the lander's cabin. Sleep here to make this world your home."
	icon = 'icons/obj/bed_chair.dmi'
	icon_state = "bunk_bed"
	material = "steel"
	applies_material_colour = FALSE

/obj/structure/landed_lander
	name = "landed lander"
	desc = "A crewed lander resting on its legs. Its core keeps the cabin around it sealed, warm and breathable for a few hours."
	icon = 'icons/obj/rocket_ships.dmi' // tests/sprites/create_rocket_ships.py
	icon_state = "lander"
	pixel_x = -32
	pixel_y = -26
	tilt_icon = 'icons/obj/rocket_ships_tilt.dmi'
	tilt_state = "lander"
	tilt_foot = 42
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	flammable = FALSE
	var/lander_id = null
	// Cabin air as plain numbers (habitat_ledger.dm), and what is left of the
	// reserves. Nothing here is a world.time stamp.
	var/cabin_oxygen = 0
	var/cabin_co2 = 0
	var/cabin_inert = 0
	var/cabin_temperature = LANDER_CABIN_C
	var/oxygen_reserve = 0
	var/scrubber_reserve = 0
	var/power_seconds = LANDER_POWER_SECONDS
	// A sortie lander kept enough propellant for one ascent home (1 or 0).
	var/ascent_ready = 0
	var/lift_seats = LANDER_SEATS
	var/lift_word = "lift off"
	/// How far its outermost parts stand from its middle, in tiles.
	var/hull_radius = LANDER_DECK_RADIUS
	// ckeys of the crew strapped in for the flight home. Runtime only.
	var/tmp/list/strapped = list()
	var/tmp/datum/habitat_ledger/air = null

/obj/structure/landed_lander/New()
	..()
	landed_landers |= src
	barren_hazards_clock()

/obj/structure/landed_lander/after_load()
	..()
	rocket_ship_look(src)

/obj/structure/landed_lander/Destroy()
	landed_landers -= src
	air = null
	return ..()

// Reserves for a full crew over the power time.
/// Fills the landed lander's cabin air, oxygen and power reserves to their starting values.
/obj/structure/landed_lander/proc/fill_reserves()
	var/volume = deck_volume()
	cabin_oxygen = LANDER_OXYGEN_KPA * volume
	cabin_co2 = 0
	cabin_inert = LANDER_INERT_KPA * volume
	cabin_temperature = LANDER_CABIN_C
	oxygen_reserve = reserve_cap()
	scrubber_reserve = oxygen_reserve
	power_seconds = LANDER_POWER_SECONDS
	air = new /datum/habitat_ledger(volume)
	air.from_list(list("volume" = volume, "oxygen" = cabin_oxygen, "co2" = cabin_co2, "inert" = cabin_inert, "temperature" = cabin_temperature))
	air.settled_at = world.time

/// Returns the cabin volume in tiles.
/obj/structure/landed_lander/proc/deck_volume()
	return (LANDER_DECK_RADIUS * 2 + 1) ** 2

/// Returns the cabin's air ledger, creating it from stored gas values when needed.
/obj/structure/landed_lander/proc/cabin()
	if (!air)
		air = new /datum/habitat_ledger(deck_volume())
		if (!air.from_list(list("volume" = deck_volume(), "oxygen" = cabin_oxygen, "co2" = cabin_co2, "inert" = cabin_inert, "temperature" = cabin_temperature)))
			air.temperature = BARREN_AMBIENT_C
	settle_cabin()
	return air

// Nothing ticks: reading the cabin air settles it for the time since it was last read.
/// Brings the cabin air up to date for the time owed since it was last settled.
/obj/structure/landed_lander/proc/settle_cabin()
	var/seconds = air.owed_seconds()
	if (!seconds)
		return
	air.settling = TRUE
	var/occupants = breathers()
	var/steps = air.owed_steps(seconds)
	for (var/i in 1 to steps)
		life_support(seconds / steps, occupants)
	air.settling = FALSE

/// Copies the cabin air ledger's gas values back into the stored values.
/obj/structure/landed_lander/proc/store_cabin()
	cabin_oxygen = air.oxygen
	cabin_co2 = air.co2
	cabin_inert = air.inert
	cabin_temperature = air.temperature

// Living people on the deck.
/// Returns the number of living people on the lander deck.
/obj/structure/landed_lander/proc/breathers()
	. = 0
	for (var/mob/living/human/H in range(LANDER_DECK_RADIUS, src))
		if (H.stat != DEAD && istype(get_turf(H), /turf/floor/lander_deck))
			.++

/// Returns TRUE when the lander stands where the barren world hazards roll.
/obj/structure/landed_lander/proc/rolls_hazards()
	return TRUE

// The cold outside the cabin.
/// Returns the outside temperature around the lander.
/obj/structure/landed_lander/proc/ambient_c()
	return barren_ambient_c()

/// Returns the parts of it that a tilted screen seen from bearing leaves out for a player on T, or null.
/obj/structure/landed_lander/proc/tilt_cut(turf/T, bearing)
	return null

/// Returns the hull panels standing round its deck, each facing out.
/obj/structure/landed_lander/proc/hull_panels()
	return list()

/// Returns how many holes let the cabin's air out.
/obj/structure/landed_lander/proc/hull_breaches()
	return 0

/// Returns TRUE when the cabin system with this id is switched on.
/obj/structure/landed_lander/proc/system_on(id)
	return TRUE

/// Returns how many seconds of battery a second of running takes.
/obj/structure/landed_lander/proc/power_draw()
	return 1

/// Returns the most oxygen the core's own reserve holds.
/obj/structure/landed_lander/proc/reserve_cap()
	return LANDER_SEATS * HABITAT_BREATH_PER_SECOND * LANDER_POWER_SECONDS

// One bounded step: the crew breathe and the cabin cools, then, while there
// is power, the core tops the oxygen back up, repressurises inert buffer gas
// when sealed, scrubs CO2 and heats the cabin.
/// Advances the cabin air by seconds for the occupants, using up reserves. Returns FALSE when the air could not advance.
/obj/structure/landed_lander/proc/life_support(seconds, occupants)
	var/datum/habitat_ledger/L = cabin()
	var/holes = hull_breaches()
	if (!L.advance(seconds, occupants, holes, ambient_c()))
		return FALSE
	var/dt = habitat_clamp(seconds, 0, HABITAT_MAX_STEP_SECONDS)
	if (power_seconds > 0)
		var/draw = dt * power_draw()
		var/share = draw > 0 ? min(1, power_seconds / draw) : 1
		power_seconds = max(0, power_seconds - draw)
		var/active_dt = dt * share
		var/give = system_on("oxygen") ? min(max(0, LANDER_OXYGEN_KPA * L.volume - L.oxygen), oxygen_reserve) : 0
		if (give > 0)
			oxygen_reserve -= give
			L.add_gas(give)
		if (!holes && system_on("oxygen") && active_dt > 0)
			var/inert_need = max(0, LANDER_INERT_KPA * L.volume - L.inert)
			if (inert_need > 0)
				L.add_gas(0, 0, min(inert_need, LANDER_INERT_REPRESS_RATE * active_dt))
		var/excess = system_on("scrubber") ? min(max(0, L.co2 - LANDER_CO2_TARGET_KPA * L.volume), scrubber_reserve) : 0
		if (excess > 0)
			scrubber_reserve -= L.scrub_co2(excess)
		if (system_on("heater") && share > 0)
			L.temperature = LANDER_CABIN_C
	store_cabin()
	L.mark_settled()
	return TRUE

/obj/structure/landed_lander/examine(mob/user)
	..()
	var/datum/habitat_ledger/L = cabin()
	var/hours = round(power_seconds / 3600, 0.1)
	to_chat(user, SPAN_NOTICE("Cabin: [round(L.pressure_kpa())] kPa, [round(L.oxygen_kpa(), 0.1)] kPa oxygen, [round(L.temperature)] C. Power for about [hours] hour\s."))
	if (power_seconds <= 0)
		to_chat(user, SPAN_WARNING("The core is out of power: the cabin is no longer refreshed or heated."))

// Lays the deck and bunk around the core and fills the cabin.
/// Lays out the lander deck floor and bunk around it and fills its reserves. Returns FALSE when it has no turf.
/obj/structure/landed_lander/proc/deploy()
	var/turf/center = get_turf(src)
	if (!center)
		return FALSE
	for (var/turf/T in block(locate(max(1, center.x - LANDER_DECK_RADIUS), max(1, center.y - LANDER_DECK_RADIUS), center.z), locate(min(world.maxx, center.x + LANDER_DECK_RADIUS), min(world.maxy, center.y + LANDER_DECK_RADIUS), center.z)))
		if (!istype(T, /turf/floor/lander_deck))
			T.ChangeTurf(/turf/floor/lander_deck, FALSE, FALSE)
	var/turf/bunk = locate(max(1, center.x - LANDER_DECK_RADIUS), center.y, center.z)
	if (bunk && bunk != center)
		var/obj/structure/bed/lander_bunk/B = new(bunk)
		B.anchored = TRUE
	fill_reserves()
	return TRUE

// ---------------------------------------------------------------- lift-off

// TRUE when this lander can fly its crew home: a sortie lander keeps one
// ascent's propellant (orbital capsules always can, orbital_flight.dm).
/// Returns TRUE when the lander has propellant ready for the flight home.
/obj/structure/landed_lander/proc/can_lift_off()
	return ascent_ready == 1

/// Returns the message shown when the lander lifts off for home.
/obj/structure/landed_lander/proc/lift_off_message()
	return "\The [src] lifts off on a column of fire, bound for home!"

// What the deck becomes once the lander is spent.
/// Returns the turf type left behind when the lander deck is removed.
/obj/structure/landed_lander/proc/spent_turf()
	return moon_world() ? /turf/floor/dirt/dust/regolith/lunar : /turf/floor/dirt/dust/regolith

/// Returns the strapped-in, conscious players standing on the lander.
/obj/structure/landed_lander/proc/crew()
	var/list/found = list()
	for (var/mob/living/human/H in get_turf(src)) // any storey: strapped crew are found by ckey
		if (H.client && H.stat == CONSCIOUS && (H.client.ckey in strapped))
			found += H
	return found

/obj/structure/landed_lander/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (!istype(H) || !H.client)
		return
	if (!can_lift_off())
		to_chat(H, SPAN_NOTICE("\The [src] has no propellant left for the flight home. Build a launch pad and a lander here to leave."))
		return
	var/strapped_in = (H.client.ckey in strapped) && get_turf(H) == get_turf(src)
	var/word = capitalize(lift_word)
	var/choice = WWinput(H, "Crew strapped in for home: [length(crew())]/[lift_seats]. [word] spends \the [src].", capitalize(name), "Cancel", list(strapped_in ? "Unstrap" : "Strap in", word, "Cancel"))
	if (QDELETED(src) || !H.client || !in_range(src, H) || H.incapacitated())
		return
	if (choice == "Strap in")
		if (get_turf(H) != get_turf(src))
			to_chat(H, SPAN_WARNING("Stand on \the [src] to strap in."))
		else if (length(crew()) >= lift_seats)
			to_chat(H, SPAN_WARNING("Every seat is taken."))
		else
			strapped |= H.client.ckey
			to_chat(H, SPAN_NOTICE("You strap into \the [src]. Stay on its tile: you fly home when a crewmate gives the word."))
	else if (choice == "Unstrap")
		strapped -= H.client.ckey
		to_chat(H, SPAN_NOTICE("You unstrap from \the [src]."))
	else if (choice == word)
		deorbit_prompt(H)

/// Returns TRUE when this lander lifts off into standalone Sol Zero orbital ascent victory instead of travelling to a mainland shard.
/obj/structure/landed_lander/proc/sol_zero_ascent_mode()
	return istype(map, /obj/map_metadata/nomads/barren/landing_party) && (!istext(shard_group.mainland) || !space_flight_return_ok(shard_group.mainland))

// Null when the crew may fly home now, otherwise why not.
/// Returns a text reason H cannot fly the lander home now, or null when it can.
/obj/structure/landed_lander/proc/deorbit_refusal(mob/living/human/H)
	if (!can_lift_off())
		return "\The [src] has no propellant left for the flight home."
	// Buckled legs or a cracked bell keep it down (lander_upkeep.dm).
	var/worn = upkeep_lift_refusal()
	if (worn)
		return worn
	if (!sol_zero_ascent_mode() && (!istext(shard_group.mainland) || !space_flight_return_ok(shard_group.mainland)))
		return "There is no way home from here."
	if (persistence_save_active())
		return "The world is saving. Try again in a moment."
	if (H && !(H in crew()))
		return "Strap in first."
	var/list/aboard = crew()
	var/list/crew_keys = list()
	for (var/mob/living/human/C in aboard)
		crew_keys += C.client.owner_key()
	for (var/mob/living/human/other in range(LANDER_DECK_RADIUS, src))
		if (other.stat != DEAD && !(other in aboard) && istype(get_turf(other), /turf/floor/lander_deck))
			return "Everyone in the cabin must strap in or leave it first."
	for (var/obj/structure/bed/lander_bunk/B in range(LANDER_DECK_RADIUS, src))
		if (B.persistence_bed_owner_ckey && !(B.persistence_bed_owner_ckey in crew_keys))
			return "Someone who is not strapped in keeps the bunk here as their home."
	return null

/// Checks that H can fly home, asks for confirmation and lifts off.
/obj/structure/landed_lander/proc/deorbit_prompt(mob/living/human/H)
	var/reason = deorbit_refusal(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))
		return
	var/standalone = sol_zero_ascent_mode()
	var/home = shard_group.mainland
	var/prompt = standalone ? "Lift off for orbit with everyone strapped in and end the expedition?" : "[capitalize(lift_word)] and fly everyone strapped in home to [region_trail_name(home)], with what they wear and carry? \The [src] is spent."
	if (WWinput(H, prompt, capitalize(lift_word), "Cancel", list("Go", "Cancel")) != "Go")
		return
	if (QDELETED(src) || !H.client || !in_range(src, H))
		return
	// The prompt slept: check everything again.
	reason = deorbit_refusal(H) || deorbit(H)
	if (reason)
		to_chat(H, SPAN_WARNING(reason))

// Sends every strapped-in crew member home. Returns null once anyone left (the
// lander is then spent), or the reason nobody did.
/// Flies the lander's crew home, holding them still during the flight. Returns a message when it fails.
/obj/structure/landed_lander/proc/deorbit(mob/living/human/notify = null)
	// The crew are held still and the lander guarded until it lifts off or stays (travel_hold.dm).
	var/dest_label = sol_zero_ascent_mode() ? "orbit" : region_trail_name(shard_group.mainland)
	var/datum/travel_hold/held = travel_hold_begin(crew(), dest_label, list(src), list(get_turf(src)))
	. = deorbit_on(notify)
	travel_hold_end(held)

// Extra fields for the flight home (a modular rocket's capsule, rocket_reuse.dm).
/// Hook for adding extra data to the flight home. Does nothing by default.
/obj/structure/landed_lander/proc/flight_home_extras(list/flight)
	return

/// Carries out the flight home, waking the home world if needed. Returns a message when it fails.
/obj/structure/landed_lander/proc/deorbit_on(mob/living/human/notify)
	if (sol_zero_ascent_mode())
		var/list/riders = crew()
		if (!riders.len)
			return "Nobody is strapped in."
		var/obj/map_metadata/nomads/barren/landing_party/M = map
		if (istype(M) && M.sol_zero_ascent_victory(src, riders))
			log_game("Sol Zero: [riders.len] crew lifted off for orbit in [lander_id] from [x],[y],[z].")
			visible_message(SPAN_DANGER(lift_off_message()))
			return null
		return "The ascent could not start."
	var/home = shard_group.mainland
	if (shard_group.enabled && shard_group.peers[home] && shard_group.peers[home]["state"] != "UP")
		var/woke = shard_group.wake_peer(home, notify)
		if (woke)
			return woke
		if (QDELETED(src))
			return "The flight home was called off."
	var/obj/structure/region_gate/capsule_hatch/hatch = new(get_turf(src))
	hatch.destination = home
	hatch.pending_flight = list("lander" = lander_id, "return" = 1)
	flight_home_extras(hatch.pending_flight)
	var/departed = 0
	var/list/refusals = list()
	for (var/mob/living/human/H in crew())
		var/reason = QDELETED(hatch) ? "The hatch jammed." : hatch.travel_refusal(H)
		if (!reason)
			var/list/items = H.region_travel_items()
			if (istext(items))
				reason = items
		if (!reason)
			H.record_persistence_owner()
			reason = hatch.depart(H)
		if (reason == "departed")
			departed++
		else
			refusals += "[H.real_name]: [reason]"
			to_chat(H, SPAN_WARNING("You stay behind: [reason]"))
	if (!QDELETED(hatch))
		qdel(hatch)
	if (!departed)
		return refusals.len ? "Nobody could leave. [jointext(refusals, " ")]" : "Nobody is strapped in."
	log_game("Crewed flight: [departed] crew left in [lander_id] from [x],[y],[z] for home at [home].")
	visible_message(SPAN_DANGER(lift_off_message()))
	spend()
	return null

// The lander is gone: its deck turns back to the ground and its bunk goes.
/// Removes the lander, its bunks and deck floor, leaving ground behind.
/obj/structure/landed_lander/proc/spend()
	var/turf/center = get_turf(src)
	if (center)
		for (var/obj/structure/bed/lander_bunk/B in range(LANDER_DECK_RADIUS, center))
			qdel(B)
		var/ground = spent_turf()
		for (var/turf/floor/lander_deck/T in range(LANDER_DECK_RADIUS, center))
			T.ChangeTurf(ground, FALSE, FALSE)
	qdel(src)

/// Returns the landed lander with the given id, or null.
/proc/space_landed_lander(id)
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (L.lander_id == id && !QDELETED(L))
			return L
	return null

// The level a lander sets down on: the top level whose ground there is
// barren (a generated barren region keeps its surface on top), else the top.
/// Returns the z level a lander landing at x and y should use.
/proc/space_landing_z(x, y)
	for (var/z = world.maxz, z >= 1, z--)
		var/turf/T = locate(x, y, z)
		if (T && istype(T.loc, /area/caribbean/nomads/barren))
			return z
	return multiz_top_z()

// The centre tile for survey cell cx,cy: the first spot in the cell whose
// whole deck is clear, else the cell's middle.
/// Returns a clear turf in or near landing cell cx, cy where a lander reaching radius tiles from its middle can land, or null.
/proc/space_landing_turf(cx, cy, radius = LANDER_DECK_RADIUS)
	// The size the world's own survey map gives a cell (tools/procedural_maps/survey.py).
	var/datum/survey_map/M = shard_group ? get_space_survey_map(shard_group.region) : null
	var/cell_tiles = M ? M.cell_tiles : 5
	var/x0 = (cx - 1) * cell_tiles + 1
	var/y0 = (cy - 1) * cell_tiles + 1
	var/mid_x = clamp(x0 + round(cell_tiles / 2), 1 + radius, world.maxx - radius)
	var/mid_y = clamp(y0 + round(cell_tiles / 2), 1 + radius, world.maxy - radius)
	if (mid_x < 1 || mid_y < 1)
		return null
	var/z = space_landing_z(mid_x, mid_y)
	for (var/y = y0 + radius, y <= y0 + cell_tiles - 1 - radius, y++)
		for (var/x = x0 + radius, x <= x0 + cell_tiles - 1 - radius, x++)
			if (space_deck_clear(x, y, z, radius))
				return locate(x, y, z)
	// A wide craft hardly fits a cell, so it drifts to the nearest clear ground around it.
	if (radius > LANDER_DECK_RADIUS)
		for (var/out in 1 to LANDER_DRIFT_TILES)
			for (var/turf/T in orange(out, locate(mid_x, mid_y, z)))
				if (get_dist(T, locate(mid_x, mid_y, z)) == out && space_deck_clear(T.x, T.y, z, radius))
					return T
	return locate(mid_x, mid_y, z)

/// Returns TRUE when the area around x, y, z is clear and inside the map for a lander deck.
/proc/space_deck_clear(x, y, z, radius = LANDER_DECK_RADIUS)
	if (x - radius < 1 || y - radius < 1 || x + radius > world.maxx || y + radius > world.maxy)
		return FALSE
	for (var/turf/T in block(locate(x - radius, y - radius, z), locate(x + radius, y + radius, z)))
		if (T.density)
			return FALSE
		for (var/atom/movable/A in T) // any storey: a lander comes down through every storey
			if (A.density)
				return FALSE
	return TRUE

// Where an arriving crew member of a flight appears: their flight's lander,
// built by the first arrival, or beside a launch pad for a flight home. Null
// for any other traveller, and for a flight refused back at its source (it
// comes back at the pad).
/// Returns the turf where an incoming flight with payload P arrives, creating the landed lander if needed, or null.
/proc/space_flight_arrival_turf(list/P, incoming)
	if (!incoming || !islist(P) || !istext(P["lander"]))
		return null
	// A flight home sets down beside a launch pad here, when one is clear.
	if (P["return"])
		return space_flight_home_turf(P)
	if (P["orbit"])
		return orbit_capsule_arrival_turf(P)
	var/obj/structure/landed_lander/L = space_landed_lander(P["lander"])
	if (!L)
		var/list/cell = P["landing"]
		var/path = (istext(P["craft"]) && space_lander_crafts()[P["craft"]]) || /obj/structure/landed_lander
		var/obj/structure/landed_lander/plan = path
		var/turf/T = space_landing_turf(cell[1], cell[2], initial(plan.hull_radius))
		if (!T)
			return null
		L = new path(T)
		L.lander_id = P["lander"]
		L.ascent_ready = P["sortie"] == 1 ? 1 : 0
		L.deploy()
		// The landing wears its legs and engine bell, a rough one badly (lander_upkeep.dm).
		L.landing_wear(P["rough"] == 1)
		log_game("Crewed flight: lander [L.lander_id] set down at [T.x],[T.y],[T.z] (survey cell [cell[1]],[cell[2]]).")
	return get_turf(L)

// ---------------------------------------------------------------- landing home

// A flight home (a capsule's deorbit, a lander's lift-off or a launch from a
// pad set for the mainland) sets down beside a launch pad on the mainland:
// first a pad set to fly back to the world the crew came from, then any other
// pad. The first arrival picks the spot and the rest of the crew join it.
// With no pad, or every pad hemmed in, the crew arrive at the usual arrival
// point as before.

// Flights home that have set down, as lander id = turf, made at first use.
// Runtime only: a flight's crew arrive together, never across a restart.
var/global/list/space_home_landings

/// Returns the turf beside a launch pad where the flight home with payload P sets down, or null to use the usual arrival point.
/proc/space_flight_home_turf(list/P)
	if (!islist(P) || P["return"] != 1 || !istext(P["lander"]))
		return null
	var/id = P["lander"]
	var/turf/T = LAZYACCESS(space_home_landings, id)
	if (isturf(T) && !T.density)
		return T
	LAZYREMOVE(space_home_landings, id)
	for (var/obj/structure/region_gate/trail_marker/launch_pad/pad in space_flight_home_pads(P["from"]))
		T = space_flight_pad_spot(pad)
		if (T)
			LAZYSET(space_home_landings, id, T)
			if (length(space_home_landings) > LANDER_HOME_LANDINGS_MAX)
				space_home_landings.Cut(1, 2)
			log_game("Crewed flight: [id] set down beside the launch pad at [pad.x],[pad.y],[pad.z].")
			return T
	return null

// Pads on this world in the order a flight home tries them.
/// Returns the launch pads here, those set to fly back to region from first.
/proc/space_flight_home_pads(from)
	var/list/first = list()
	var/list/rest = list()
	for (var/obj/structure/region_gate/trail_marker/launch_pad/pad in region_gates)
		if (QDELETED(pad) || !isturf(pad.loc))
			continue
		if (istext(from) && pad.approved && pad.destination == from)
			first += pad
		else
			rest += pad
	return first + rest

// A clear tile beside the pad, never the pad's own tile, so the crew stand
// off the apron. Null when the pad is hemmed in.
/// Returns a clear turf next to launch pad pad, or null when every tile around it is blocked.
/proc/space_flight_pad_spot(obj/structure/region_gate/trail_marker/launch_pad/pad)
	var/turf/center = get_turf(pad)
	if (!center)
		return null
	for (var/turf/T in orange(1, center))
		if (T.density || istype(T, /turf/floor/space))
			continue
		var/blocked = FALSE
		for (var/atom/movable/A in storey_contents_at(T, 0))
			if (A.density)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return null

// The hold is unpacked beside whoever carried it (in the landed lander,
// beside the mainland's launch pad or at its arrival point, or back at the
// pad for a refused flight),
// and a rough landing shakes up the crew.
/// Handles H arriving by flight with payload P: unpacks cargo and applies rough landing damage.
/proc/space_flight_arrived(mob/living/human/H, list/P, incoming)
	if (!istype(H) || !islist(P) || !istext(P["lander"]))
		return
	if (incoming && P["return"] && istext(P["lander"]) && LAZYACCESS(space_home_landings, P["lander"]) == get_turf(H))
		to_chat(H, SPAN_NOTICE("You come down beside the launch pad."))
	if (length(P["cargo"]))
		space_cargo_unpack(P["cargo"], get_turf(H))
	if (incoming && P["rough"])
		H.take_overall_damage(LANDER_ROUGH_BRUTE, 0, "rough landing")
	// A modular rocket's capsule comes down near its crew (rocket_reuse.dm).
	if (incoming && P["return"] && islist(P["capsule"]))
		rocket_capsule_recover(P, get_turf(H))

// A departure replayed after a reload: the save still holds the lander with
// the hold that flew, so the carrier's lander goes too.
/// Handles H's flight payload P being replayed: clears the crewed lander and its contents on their turf.
/proc/space_flight_replayed(mob/living/human/H, list/P)
	if (!istype(H) || !islist(P) || !length(P["cargo"]))
		return
	for (var/obj/structure/crewed_lander/L in storey_contents(get_turf(H), H))
		for (var/obj/item/I in L.hold())
			qdel(I)
		qdel(L)

#undef LANDER_INERT_REPRESS_RATE
