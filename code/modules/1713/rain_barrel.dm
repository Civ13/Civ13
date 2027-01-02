// Open barrels left outside catch rain, and dew on clear nights.
// Collection uses the existing object scheduler. No offline or lag catch-up.
#define BARREL_IDLE_RECHECK 600

/obj/item/weapon/reagent_containers/glass/barrel
	var/collects_rain = TRUE
	var/tmp/collection_seconds = 0
	var/tmp/collection_mode = 0
	var/tmp/last_collection_tick = 0

/obj/item/weapon/reagent_containers/glass/barrel/jerrycan
	collects_rain = FALSE

/obj/item/weapon/reagent_containers/glass/barrel/fueltank
	collects_rain = FALSE

/obj/item/weapon/reagent_containers/glass/barrel/New()
	..()
	start_rain_collection()

/obj/item/weapon/reagent_containers/glass/barrel/persistence_runtime_var(key)
	return (key in list("collection_seconds", "collection_mode", "last_collection_tick")) || ..()

// Registration is cheap and idempotent; the first tick drops closed barrels.
/obj/item/weapon/reagent_containers/glass/barrel/proc/start_rain_collection()
	reset_rain_collection()
	object_wake_cancel(src)
	if (collects_rain && !QDELETED(src))
		processing_objects |= src

// An open barrel with nothing to catch (dry day, full, under cover, carried)
// leaves the 2 s loop and looks again once a minute from the object wake
// queue (object_wake.dm).
/obj/item/weapon/reagent_containers/glass/barrel/deadline_wake()
	if (!collects_rain || QDELETED(src) || !is_open_container())
		return
	if (reagents && reagents.total_volume < reagents.maximum_volume && collection_rate())
		start_rain_collection()
	else
		object_wake_at(src, world.time + BARREL_IDLE_RECHECK)

/obj/item/weapon/reagent_containers/glass/barrel/proc/reset_rain_collection()
	collection_seconds = 0
	collection_mode = 0
	last_collection_tick = world.time

/obj/item/weapon/reagent_containers/glass/barrel/attack_self(mob/user)
	. = ..()
	if (is_open_container())
		start_rain_collection()
	else
		reset_rain_collection()

// Values are game balance, using the existing area/time/temperature model.
// A wet enum alone also covers snow: use the visible rain/monsoon state.
/obj/item/weapon/reagent_containers/glass/barrel/proc/collection_rate()
	if (!collects_rain || QDELETED(src) || !is_open_container() || !isturf(loc) || radiation > 0)
		return 0
	var/turf/T = loc
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || A.is_void_area || T.radiation > 0 || (locate(/obj/roof) in T) || under_canopy(T, src) || storey_covered(src)) // a loft or balcony over it (loft_storeys.dm)
		return 0
	var/temp = get_temp(src)
	var/falling = weather_look_at(T)
	if (temp <= 0 || weather_heat_at(T) || falling == "snow_storm" || falling == "sandstorm")
		return 0
	if (findtext(falling, "rain") || falling == "monsoon")
		return 10
	if (weather_at(T) != WEATHER_NONE || temp > 30)
		return 0
	// Dew on the open ground (weather_fog.dm) once the air grid is up, and a
	// little more out of fog; before that, any clear night.
	if (weather_air)
		if (weather_fog_level(T) == "fog")
			return 3
		return weather_dew_at(T) ? 2 : 0
	if (time_of_day in list("Night", "Dark Night", "Early Morning"))
		return 2
	return 0

/obj/item/weapon/reagent_containers/glass/barrel/process_interval(configured_seconds = 2)
	if (!collects_rain || QDELETED(src) || !is_open_container())
		reset_rain_collection()
		return PROCESS_KILL
	// Credit at most one normal object interval, and never twice in one tick.
	var/elapsed = min(2, max(0, configured_seconds), max(0, (world.time - last_collection_tick) / 10))
	last_collection_tick = world.time
	var/has_room = reagents && reagents.total_volume < reagents.maximum_volume
	var/rate = has_room ? collection_rate() : 0
	if (!rate)
		collection_seconds = 0
		collection_mode = 0
		object_wake_at(src, world.time + BARREL_IDLE_RECHECK)
		return PROCESS_KILL
	if (rate != collection_mode)
		collection_seconds = 0
		collection_mode = rate
	collection_seconds += elapsed
	if (collection_seconds >= 60)
		collection_seconds = 0
		var/add_vol = min(rate, reagents.maximum_volume - reagents.total_volume)
		if (rate >= 10 && weather_acid_rain_at(loc))
			var/acid_vol = max(1, round(add_vol * 0.2))
			reagents.add_reagent("water", max(0, add_vol - acid_vol))
			reagents.add_reagent("sacid", acid_vol)
		else
			reagents.add_reagent("water", add_vol)

/obj/item/weapon/reagent_containers/glass/barrel/examine(mob/user)
	..()
	if (collects_rain && is_open_container())
		to_chat(user, SPAN_NOTICE("With the lid off and nothing overhead, it catches rain outdoors, and dew on clear nights."))
		if (isturf(loc) && weather_acid_rain_at(loc))
			to_chat(user, SPAN_WARNING("Acid rain is falling here; open barrels will collect tainted water."))

// Legacy dew collectors from older saves and maps turn into open (or closed)
// wood barrels with their water on the first object tick, outside any load.
/obj/structure/reagent_dispensers/dew_collector
	name = "dew collector"
	desc = "An old collecting barrel."
	icon = 'icons/obj/barrel.dmi'
	icon_state = "barrel_wood"
	anchored = TRUE
	not_movable = TRUE
	max_capacity = 200
	var/collecting = TRUE

/obj/structure/reagent_dispensers/dew_collector/New()
	..()
	verbs -= /obj/structure/reagent_dispensers/verb/switch_mode
	processing_objects |= src

/obj/structure/reagent_dispensers/dew_collector/process_interval(configured_seconds = 2)
	if (QDELETED(src) || !isturf(loc))
		return PROCESS_KILL
	convert_to_barrel()
	return PROCESS_KILL

/obj/structure/reagent_dispensers/dew_collector/proc/convert_to_barrel()
	var/obj/item/weapon/reagent_containers/glass/barrel/B = new /obj/item/weapon/reagent_containers/glass/barrel(loc)
	if (reagents && B.reagents)
		reagents.trans_to_holder(B.reagents, reagents.total_volume)
	if (!collecting)
		B.flags &= ~OPENCONTAINER
	B.dir = dir
	B.update_icon()
	B.start_rain_collection()
	qdel(src)
	return B

#undef BARREL_IDLE_RECHECK
