// Full-source probe: cellar windows (storey_extreme_weather_gear.dm): build rules,
// the window well on the ground outside, and the ground seen through the
// window from the cellar, cut short by walls up on the ground.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/extreme_weather_gear_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/extreme_weather_gear_probe/New()
	map = src

/turf/floor/plating/extreme_weather_gear_probe
	is_diggable = TRUE

/mob/living/human/extreme_weather_gear_probe/human_subtile_authority(client/owner)
	return TRUE

var/extreme_weather_gear_probe_checks = 0

/proc/extreme_weather_gear_probe_assert(ok, label)
	extreme_weather_gear_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/extreme_weather_gear_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/extreme_weather_gear_probe
	extreme_weather_gear_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")
	var/mob/living/human/extreme_weather_gear_probe/H = new(locate(10, 10, 1))
	H.stat = CONSCIOUS
	H.cold_wetness = 0
	extreme_weather_gear_probe_assert(H.polar_coverage() == 0 && H.polar_cold_protection(0.5) == 0.5, "nothing_polar_changes_nothing")

	// Ordinary coat: capped at 90%.
	var/obj/item/clothing/suit/storage/coat/C = new(H.loc)
	H.equip_to_slot_or_del(C, slot_wear_suit)
	extreme_weather_gear_probe_assert(H.wear_suit == C, "coat_worn")
	var/coat = H.polar_cold_protection(H.get_cold_protection(230))
	extreme_weather_gear_probe_assert(coat <= 0.9, "coat_at_most_ninety")
	H.drop_from_inventory(C)
	qdel(C)

	// Full polar set.
	var/obj/item/clothing/suit/storage/polar_suit/P = new(H.loc)
	H.equip_to_slot_or_del(P, slot_wear_suit)
	H.equip_to_slot_or_del(new /obj/item/clothing/gloves/polar_mittens(H.loc), slot_gloves)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/polar_boots(H.loc), slot_shoes)
	extreme_weather_gear_probe_assert(H.wear_suit == P && istype(H.gloves, /obj/item/clothing/gloves/polar_mittens) && istype(H.shoes, /obj/item/clothing/shoes/polar_boots), "polar_set_worn")
	extreme_weather_gear_probe_assert(abs(H.polar_coverage() - 1) < 0.001, "polar_set_covers_everything")
	var/dry = H.polar_cold_protection(H.get_cold_protection(230))
	extreme_weather_gear_probe_assert(dry > 0.97 && dry <= 1, "polar_dry_[dry]")
	H.cold_wetness = 1
	var/wet = H.polar_cold_protection(H.get_cold_protection(230))
	extreme_weather_gear_probe_assert(wet > 0.95 && wet < dry, "polar_soaked_[wet]")
	H.cold_wetness = 0
	extreme_weather_gear_probe_assert(P.flags_inv & BLOCKHAIR, "hood_hides_hair")

	// Body heat trapped in the suit when it is warm.
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(-20) == -20, "no_trap_in_the_cold")
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(8) == 11, "some_trap_when_cool")
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(25) == 37, "full_trap_when_warm")
	H.drop_from_inventory(P)
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(25) == 25, "no_trap_without_the_suit")

	// Cooling vest on the uniform.
	var/obj/item/clothing/under/U = new /obj/item/clothing/under/firefighter(H.loc)
	H.equip_to_slot_or_del(U, slot_w_uniform)
	var/obj/item/clothing/accessory/cooling_vest/V = new(H.loc)
	extreme_weather_gear_probe_assert(U.can_attach_accessory(V), "vest_fits_uniform")
	U.accessories += V
	V.on_attached(U, H)
	extreme_weather_gear_probe_assert(H.worn_cooling_vest() == V, "vest_found")
	var/full = V.cold_left
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(26) == 26 && V.cold_left == full, "vest_idle_when_mild")
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(45) == 33 && V.cold_left == full - 1, "vest_cools_heat")
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(30) == 24, "vest_floor")
	V.cold_left = 0
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(45) == 45, "thawed_vest_does_nothing")
	extreme_weather_gear_probe_assert(H.extreme_gear_felt_c(-5) == -5 && V.cold_left == 2, "frost_refreezes")
	var/obj/item/weapon/snowwall/snow = new(H.loc)
	extreme_weather_gear_probe_assert(V.try_refill(snow, H) && QDELETED(snow) && V.cold_left == 602, "snow_refills_some")
	var/obj/item/weapon/ice_block/ice = new(H.loc)
	extreme_weather_gear_probe_assert(V.try_refill(ice, H) && QDELETED(ice) && V.cold_left == full, "ice_refills_all")
	var/obj/item/weapon/ice_block/spare = new(H.loc)
	extreme_weather_gear_probe_assert(V.try_refill(spare, H) && !QDELETED(spare), "full_vest_keeps_the_ice")

	// Fire proximity suit and hood.
	H.equip_to_slot_or_del(new /obj/item/clothing/suit/fire_proximity(H.loc), slot_wear_suit)
	H.equip_to_slot_or_del(new /obj/item/clothing/head/fire_proximity_hood(H.loc), slot_head)
	var/hottest = H.get_heat_protection_flags(2.25 * FIRESUIT_MAX_HEAT_PROTECTION_TEMPERATURE)
	extreme_weather_gear_probe_assert((hottest & (HEAD|UPPER_TORSO|LOWER_TORSO|LEGS|ARMS)) == (HEAD|UPPER_TORSO|LOWER_TORSO|LEGS|ARMS), "proximity_covers_in_the_hottest_fire")
	extreme_weather_gear_probe_assert(H.get_heat_protection(2000) >= 0.899, "proximity_blocks_most_heat")

/world/New()
	OpenPort("none")
	spawn(1)
		var/error = null
		try
			extreme_weather_gear_probe_run()
		catch (var/exception/probe_error)
			error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
		text2file(error ? "FAIL [error]" : "PASS", "result.txt")
		text2file(json_encode(list("checks" = extreme_weather_gear_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
		del(world)
