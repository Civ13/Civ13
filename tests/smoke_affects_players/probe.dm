// Full-source probe: smoke screens, sleeping smoke and mustard gas work on
// people (effect_system.dm). A gas mask keeps all three out of the lungs, a
// suit keeps mustard gas off the skin, overlapping clouds count once a second,
// a smoke screen never chokes anyone past 20 breath loss, and a cloud on the
// ground leaves people up on a loft alone.

/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/smoke_affects_players_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/smoke_affects_players_probe/New()
	map = src
	persistence = TRUE

/turf/floor/plating/smoke_affects_players_probe

/mob/living/human/smoke_affects_players_probe/human_subtile_authority(client/owner)
	return TRUE

var/smoke_affects_players_probe_checks = 0

/proc/smoke_affects_players_probe_assert(ok, label)
	smoke_affects_players_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/smoke_affects_players_probe_actor(tx, ty)
	var/mob/living/human/smoke_affects_players_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	return H

/proc/smoke_affects_players_probe_ready(mob/living/human/H)
	H.smoke_hit_at = -100
	H.coughedtime = FALSE

/proc/smoke_affects_players_probe_run()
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
	map = new /obj/map_metadata/smoke_affects_players_probe
	smoke_affects_players_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// Smoke screen: chokes a bare face, not a gas mask.
	var/mob/living/human/smoke_affects_players_probe/bare = smoke_affects_players_probe_actor(5, 5)
	var/obj/effect/effect/smoke/bad/screen = new(locate(5, 5, 1))
	smoke_affects_players_probe_ready(bare)
	smoke_affects_players_probe_assert(screen.affect(bare) && bare.getOxyLoss() == 1, "smoke_screen_chokes")
	smoke_affects_players_probe_assert(!screen.affect(bare) && bare.getOxyLoss() == 1, "overlapping_smoke_counts_once_a_second")
	bare.adjustOxyLoss(30)
	smoke_affects_players_probe_ready(bare)
	screen.affect(bare)
	smoke_affects_players_probe_assert(bare.getOxyLoss() == 31, "smoke_screen_never_knocks_out")
	bare.adjustOxyLoss(-bare.getOxyLoss())

	var/mob/living/human/smoke_affects_players_probe/masked = smoke_affects_players_probe_actor(6, 5)
	masked.equip_to_slot_or_del(new /obj/item/clothing/mask/gas(masked), slot_wear_mask)
	smoke_affects_players_probe_assert(masked.blocks_chemical_smoke(), "gas_mask_worn")
	smoke_affects_players_probe_ready(masked)
	smoke_affects_players_probe_assert(!screen.affect(masked) && !masked.getOxyLoss(), "gas_mask_blocks_smoke")

	// Coloured signal smoke stays harmless.
	var/obj/effect/effect/smoke/red/signal = new(locate(5, 5, 1))
	smoke_affects_players_probe_ready(bare)
	signal.affect(bare)
	smoke_affects_players_probe_assert(!bare.getOxyLoss() && bare.smoke_hit_at == -100, "signal_smoke_harmless")

	// Sleeping smoke: five breaths put a bare face to sleep; a mask stays awake.
	var/obj/effect/effect/smoke/sleepy/sleeper = new(locate(5, 5, 1))
	for (var/i in 1 to 5)
		smoke_affects_players_probe_ready(bare)
		sleeper.affect(bare)
	smoke_affects_players_probe_assert(bare.drowsyness == 10 && bare.sleeping >= 5, "sleeping_smoke_puts_to_sleep")
	smoke_affects_players_probe_ready(masked)
	smoke_affects_players_probe_assert(!sleeper.affect(masked) && !masked.drowsyness && !masked.sleeping, "gas_mask_blocks_sleeping_smoke")

	// Mustard gas: burns bare skin and lungs; mask alone still blisters skin; mask and suit are safe.
	var/mob/living/human/smoke_affects_players_probe/victim = smoke_affects_players_probe_actor(7, 5)
	var/obj/effect/effect/smoke/mustard/mustard = new(locate(7, 5, 1))
	smoke_affects_players_probe_ready(victim)
	smoke_affects_players_probe_assert(mustard.affect(victim) && victim.getBurnLoss() > 0 && victim.getOxyLoss() == 1 && victim.eye_blurry, "mustard_burns_bare_person")
	var/burned = masked.getBurnLoss()
	smoke_affects_players_probe_ready(masked)
	smoke_affects_players_probe_assert(mustard.affect(masked) && masked.getBurnLoss() > burned && !masked.getOxyLoss(), "mask_alone_still_blisters_skin")
	masked.equip_to_slot_or_del(new /obj/item/clothing/suit/storage/coat/modern_winter(masked), slot_wear_suit)
	smoke_affects_players_probe_assert(masked.wear_suit, "suit_worn")
	burned = masked.getBurnLoss()
	smoke_affects_players_probe_ready(masked)
	smoke_affects_players_probe_assert(!mustard.affect(masked) && masked.getBurnLoss() == burned, "mask_and_suit_are_safe")

	// The dead are left alone.
	victim.stat = DEAD
	smoke_affects_players_probe_ready(victim)
	smoke_affects_players_probe_assert(!screen.affect(victim), "dead_left_alone")

	// Storeys: a cloud on the ground leaves people on the loft above alone.
	var/turf/T = locate(10, 10, 1)
	var/obj/structure/loft/L = new(T)
	L.storey = 1
	L.hide_level = storey_hide_level(1)
	var/mob/living/human/smoke_affects_players_probe/upstairs = smoke_affects_players_probe_actor(10, 10)
	upstairs.loft_board(loft_at(T, 1))
	smoke_affects_players_probe_assert(storey_of(upstairs) == 1, "upstairs_on_storey_one")
	var/obj/effect/effect/smoke/bad/low = new(T)
	smoke_affects_players_probe_assert(low.smoke_storey == 0, "ground_cloud")
	smoke_affects_players_probe_ready(upstairs)
	smoke_affects_players_probe_assert(!low.affect(upstairs) && !upstairs.getOxyLoss(), "ground_smoke_leaves_loft_alone")
	low.smoke_storey = 1
	smoke_affects_players_probe_ready(upstairs)
	smoke_affects_players_probe_assert(low.affect(upstairs) && upstairs.getOxyLoss() == 1, "loft_smoke_reaches_loft")

/world/New()
	OpenPort("none")
	var/error = null
	try
		smoke_affects_players_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = smoke_affects_players_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
