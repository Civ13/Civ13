// Steam fire engine and fire hydrants (docs/fire-engines.md).
//
// The steam fire engine is the hand pump fire engine (firefighting_pump.dm)
// with a boiler: stoke its firebox with coal, charcoal or wood and, while the
// fire lasts, its pump throws jets further from a longer hose and keeps going
// without a crew at the handles. With the firebox cold it does not pump.
//
// A fire hydrant is a standpipe on the water main. Opened, it feeds any fire
// engine or hose reel standing beside it: endlessly when it is set beside
// running water (a river, a wet aqueduct, a tap, a fountain or a sink), or
// from the water pumped pipes have filled it with.
//
// Steam Power (1873) makes both.

#define FIRE_ENGINE_FUEL_LIMIT 20 // minutes of steam a full firebox holds
#define FIRE_ENGINE_REACH 8
#define FIRE_ENGINE_HOSE 6
#define FIRE_ENGINE_TUB 800
#define HYDRANT_STORE 600

// ---- Fire hydrant ----

/obj/structure/fire_hydrant
	name = "fire hydrant"
	desc = "An iron standpipe on the water main with a valve on top. Open it and a fire engine or hose reel beside it draws its water here."
	icon = 'icons/obj/fire_engine.dmi'
	icon_state = "fire_hydrant"
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	water_capacity = HYDRANT_STORE // pumped pipes fill it (station_water.dm)
	var/open = FALSE

/obj/structure/fire_hydrant/after_load()
	..()
	update_icon()

/obj/structure/fire_hydrant/update_icon()
	icon_state = open ? "fire_hydrant_open" : "fire_hydrant"

// What feeds it endlessly, as a phrase, or null.
/// Returns TRUE when the hydrant is connected to a running water feed.
/obj/structure/fire_hydrant/proc/main_feed()
	return running_water_feed(src)

// Water it can give now: a huge amount on a running main.
/// Returns how much water the hydrant can supply, zero when closed.
/obj/structure/fire_hydrant/proc/hydrant_water()
	if (!open)
		return 0
	if (main_feed())
		return 1000000
	return water_store

// Takes amount; TRUE when it was all there.
/// Takes amount of water from the hydrant. Returns TRUE when enough was available.
/obj/structure/fire_hydrant/proc/hydrant_draw(amount)
	if (hydrant_water() < amount)
		return FALSE
	if (!main_feed())
		water_store -= amount
	return TRUE

/obj/structure/fire_hydrant/attack_hand(mob/living/human/user)
	if (!istype(user) || !user.Adjacent(src))
		return ..()
	open = !open
	update_icon()
	playsound(get_turf(src), 'sound/effects/watersplash.ogg', 40, TRUE)
	user.visible_message(SPAN_NOTICE("[user] [open ? "opens" : "shuts"] the valve of \the [src]."), SPAN_NOTICE("You [open ? "open" : "shut"] the valve of \the [src]."))

/obj/structure/fire_hydrant/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_WRENCH))
		wrench_action(user)
		return TRUE
	return ..()

/obj/structure/fire_hydrant/examine(mob/user, distance = -1)
	..()
	var/feed = main_feed()
	if (feed)
		to_chat(user, SPAN_NOTICE("It is fed by [feed] and never runs dry. The valve is [open ? "open" : "shut"]."))
	else
		to_chat(user, SPAN_NOTICE("It holds [round(water_store)] of [water_capacity] units of piped water. Set it beside running water, or pipe water to it. The valve is [open ? "open" : "shut"]."))

// The open hydrants beside A.
/// Returns the open, anchored fire hydrants beside A.
/proc/fire_hydrants_beside(atom/A)
	. = list()
	for (var/obj/structure/fire_hydrant/H in range(1, get_turf(A)))
		if (H.open && H.anchored)
			. += H

// Every engine and reel also draws on an open hydrant beside it.
/// Returns the total water available from hydrants next to the pump.
/obj/structure/fire_pump/proc/hydrant_water_left()
	. = 0
	for (var/obj/structure/fire_hydrant/H in fire_hydrants_beside(src))
		. += H.hydrant_water()

/// Draws amount of water from a hydrant beside the pump. Returns TRUE when one supplied it.
/obj/structure/fire_pump/proc/hydrant_draw(amount)
	for (var/obj/structure/fire_hydrant/H in fire_hydrants_beside(src))
		if (H.hydrant_draw(amount))
			return TRUE
	return FALSE

// Used only after the total available volume has been checked, when no
// single hydrant can supply the full jet. Return how much was drawn.
/obj/structure/fire_pump/proc/draw_partial_hydrants(amount)
	. = 0
	for (var/obj/structure/fire_hydrant/H in fire_hydrants_beside(src))
		var/take = min(amount - ., H.hydrant_water())
		if (take > 0 && H.hydrant_draw(take))
			. += take
		if (. >= amount)
			break

// ---- Steam fire engine ----

/obj/structure/fire_pump/steam
	name = "steam fire engine"
	desc = "A brass boiler and a steam pump on a wheeled frame with a big water tub. Stoke the firebox, fill the tub or set it beside an open hydrant, and its long hose throws water far."
	icon = 'icons/obj/fire_engine.dmi'
	icon_state = "steam_fire_engine"
	flammable = FALSE
	max_water = FIRE_ENGINE_TUB
	hose_length = FIRE_ENGINE_HOSE
	var/fuel = 0 // minutes of steam left
	var/tmp/last_burn = 0

/obj/structure/fire_pump/steam/persistence_runtime_var(key)
	return key == "last_burn" || ..()

/obj/structure/fire_pump/steam/after_load()
	. = ..()
	update_icon()

// Burns the fuel used since it was last asked.
/// Burns fuel for the time passed since the last burn.
/obj/structure/fire_pump/steam/proc/burn()
	var/minutes = last_burn ? (world.time - last_burn) / 600 : 0
	last_burn = world.time
	if (minutes > 0 && fuel > 0)
		fuel = max(0, fuel - minutes)

/// Burns fuel and returns TRUE when the steam pump still has fuel.
/obj/structure/fire_pump/steam/proc/steam_up()
	burn()
	return fuel > 0

/obj/structure/fire_pump/steam/update_icon()
	icon_state = steam_up() ? "steam_fire_engine_on" : "steam_fire_engine"

/obj/structure/fire_pump/steam/jet_reach()
	return FIRE_ENGINE_REACH

/obj/structure/fire_pump/steam/jet_refusal()
	if (!steam_up())
		update_icon()
		return "\The [src]'s firebox is cold. Stoke it with coal, charcoal or wood to raise steam."
	return null

/obj/structure/fire_pump/steam/water_left()
	return water + hydrant_water_left()

/obj/structure/fire_pump/steam/draw_water(amount)
	if (hydrant_draw(amount))
		return TRUE
	if (water_left() < amount)
		return FALSE
	return ..(amount - draw_partial_hydrants(amount))

/obj/structure/fire_pump/steam/dry_message()
	return "\The [src] is out of water. Fill the tub with a bucket, or set it beside an open fire hydrant."

/obj/structure/fire_pump/steam/attackby(obj/item/O, mob/user, icon_x, icon_y)
	var/obj/item/stack/S = O
	var/each = istype(S) ? solid_fuel_unit_value(S, steam_hammer_fuel_rates) : 0
	if (!each)
		return ..()
	burn()
	var/moved = min(S.amount, round((FIRE_ENGINE_FUEL_LIMIT - fuel) / each))
	if (moved <= 0)
		to_chat(user, SPAN_WARNING("\The [src]'s firebox is full."))
		return TRUE
	fuel += moved * each
	S.use(moved)
	update_icon()
	if (user)
		user.visible_message(SPAN_NOTICE("[user] stokes \the [src]."), SPAN_NOTICE("You stoke \the [src]. Steam is up."))
	return TRUE

/obj/structure/fire_pump/steam/examine_water(mob/user)
	..()
	burn()
	if (fuel > 0)
		to_chat(user, SPAN_NOTICE("Steam is up: fuel for about [max(1, round(fuel))] of [FIRE_ENGINE_FUEL_LIMIT] minutes."))
	else
		to_chat(user, SPAN_WARNING("The firebox is cold. Stoke it with coal, charcoal or wood."))
	if (hydrant_water_left() > 0)
		to_chat(user, SPAN_NOTICE("It draws on an open fire hydrant beside it."))

#undef FIRE_ENGINE_FUEL_LIMIT
#undef FIRE_ENGINE_REACH
#undef FIRE_ENGINE_HOSE
#undef FIRE_ENGINE_TUB
#undef HYDRANT_STORE
