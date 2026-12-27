// Native probe for the type checks fixed from the 2026-12-22 audit: Type 89 mortar
// rounds, ancient guns, wood ship walls, the chameleon stamp and starving animals.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/type_guards/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/type_guard_probe/New()
	map = src
/mob/living/human/type_guard_probe
	var/hand_free = TRUE
/mob/living/human/type_guard_probe/New()
	icon_update = FALSE
	return
/mob/living/human/type_guard_probe/has_empty_hand(both = FALSE)
	return hand_free
var/type_guard_failures = 0
var/type_guard_runtime_error = FALSE
/proc/type_guard_check(condition, label)
	if (!condition)
		type_guard_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	type_guard_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.name_set_event = new
		GLOB.stat_set_event = new
		movementMachine = new
		processes.callproc = new
		processes.explosion = new
		new /obj/map_metadata/type_guard_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		type_guard_items()
		type_guard_hunting()
		type_guard_magazines()
		type_guard_dark_vision()
		type_guard_ammo_box()
		type_guard_reversed_tracks()
		type_guard_quick_reload()
		type_guard_magazine_lists()
		type_guard_light_desk()
		type_guard_raider_boat_hatch()
		type_guard_discord_service()
		type_guard_frame_registry()
		type_guard_region_wake()
	catch(var/exception/e)
		type_guard_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = type_guard_failures + type_guard_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/type_guard_gun(gun_type, mob/user, lighted)
	var/obj/item/weapon/gun/projectile/ancient/G = new gun_type(user.loc)
	G.gunpowder = TRUE
	G.bullet = TRUE
	G.lighted = lighted
	return G.special_check(user)

/proc/type_guard_items()
	var/turf/T = locate(5, 5, 1)
	var/obj/structure/cannon/mortar/foldable/type89/M = new(T)
	var/obj/item/weapon/grenade/ww2/type91/G = new(T)
	type_guard_check(M.accepts_round(new /obj/item/cannon_ball/mortar_shell/type89(T)), "the Type 89 takes its own shell")
	type_guard_check(M.accepts_round(G), "the Type 89 takes a Type 91 grenade")
	type_guard_check(!M.accepts_round(new /obj/item/weapon/grenade/ww2/mk2(T)), "the Type 89 refuses other grenades")
	G.active = TRUE
	type_guard_check(!M.accepts_round(G), "the Type 89 refuses a burning grenade")
	G.active = FALSE
	var/obj/structure/cannon/mortar/foldable/generic/plain = new(T)
	type_guard_check(!plain.accepts_round(G), "other mortars refuse grenades")
	G.loc = M
	M.loaded += G
	M.max_distance = 20
	M.target_x = 15
	M.target_y = 0
	M.discharge(null)
	type_guard_check(!M.loaded.len, "a loaded grenade is fired")
	sleep(20)
	type_guard_check(processes.callproc.queue.len > 0, "and explodes where it lands")
	type_guard_check(!type_guard_runtime_error, "the grenade lands and goes off without a runtime error")

	var/mob/living/human/type_guard_probe/H = new(T)
	var/guns = "/obj/item/weapon/gun/projectile/ancient"
	type_guard_check(!type_guard_gun(text2path("[guns]/handcannon"), H, FALSE), "an unlit hand cannon does not fire")
	H.hand_free = FALSE
	for (var/kind in list("matchlock", "tanegashima", "tanegashima/hinawaju"))
		type_guard_check(!type_guard_gun(text2path("[guns]/[kind]"), H, TRUE), "[kind] needs both hands")

	var/obj/item/stack/material/woodplank/planks = new(T)
	var/obj/item/stack/material/wood/logs = new(T)
	var/obj/item/stack/material/steel/steel = new(T)
	var/obj/structure/vehicleparts/frame/ship/wood_frame = new(T)
	var/obj/structure/vehicleparts/frame/ship/steel/steel_frame = new(T)
	type_guard_check(wood_frame.takes_wall_material(planks) && wood_frame.takes_wall_material(logs) && !wood_frame.takes_wall_material(steel), "a wood frame takes logs and planks")
	type_guard_check(steel_frame.takes_wall_material(steel) && !steel_frame.takes_wall_material(planks), "a steel frame takes steel only")

	var/obj/item/weapon/stamp/chameleon/stamp = new(T)
	var/list/disguises = stamp.disguises()
	type_guard_check(disguises.len > 5 && disguises["DENIED ink stamp"] == /obj/item/weapon/stamp/denied, "the chameleon stamp offers the ink stamps")
	var/seals = 0
	for (var/name in disguises)
		if (ispath(disguises[name], /obj/item/weapon/stamp/mail) || ispath(disguises[name], /obj/item/weapon/stamp/faction_seal) || disguises[name] == stamp.type)
			seals++
	type_guard_check(!seals, "but no envelope seals, faction seals or itself")

/proc/type_guard_hunting()
	var/mob/living/simple_animal/complex_animal/dog/wolf/W = new(locate(20, 20, 1))
	W.nutrition = 10
	W.starving = TRUE
	type_guard_check(!W.hunt_for_food(), "nothing to hunt")
	var/mob/living/simple_animal/crab/far = new(locate(26, 20, 1))
	var/mob/living/simple_animal/crab/near = new(locate(21, 20, 1))
	var/mob/living/simple_animal/complex_animal/dog/wolf/mate = new(locate(20, 21, 1))
	type_guard_check(!W.is_prey(mate) && !W.is_prey(W), "wolves do not eat wolves")
	var/before = near.health
	type_guard_check(W.hunt_for_food() && near.health < before && far.health == initial(far.health), "a starving wolf bites the nearest prey")
	for (var/i in 1 to 40)
		if (QDELETED(near))
			break
		W.hunt_for_food()
	type_guard_check(QDELETED(near) && W.nutrition > 10, "kills it and eats it")
	type_guard_check(W.hunt_for_food() && W.hunting, "then walks after the next one")
	W.starving = FALSE
	W.nutrition = 400
	W.wander_probability = 0
	W.onEveryLifeTick()
	type_guard_check(!W.hunting, "a fed wolf gives up the hunt")
	W.tamed = TRUE
	type_guard_check(W.is_prey(far), "a tame dog still hunts wild animals")
	far.friends += W
	type_guard_check(!W.is_prey(far), "but not people's animals")

/// Returns TRUE when a gun of gun_type takes a magazine of mag_type; a hand-filled one is given the gun's cartridge.
/proc/type_guard_takes(gun_type, mag_type)
	var/turf/T = locate(5, 5, 1)
	var/obj/item/weapon/gun/projectile/G = new gun_type(T)
	var/obj/item/ammo_magazine/M = new mag_type(T)
	if (!M.caliber)
		M.caliber = G.caliber
	return G.takes_magazine(M)

/proc/type_guard_magazines()
	var/guns = "/obj/item/weapon/gun/projectile"
	var/mags = "/obj/item/ammo_magazine"
	for (var/list/pair in list(list("semiautomatic/svt", "svt"), list("semiautomatic/svt", "mosin"), list("semiautomatic/svd", "svd"),
			list("semiautomatic/svd", "emptymagazine/rifle"), list("semiautomatic/g43", "g43"), list("semiautomatic/sks/sksm", "ak47/drum"),
			list("semiautomatic/sks/sksm", "emptymagazine/rifle/ak47/filled"), list("boltaction/berthier/m16", "c8x50_5clip"),
			list("boltaction/berthier/m16", "c8x50_3clip"), list("dartgun/dartgun", "chemdart"), list("boltaction/singleshot/pzb39", "pzb39")))
		var/gun_type = text2path("[guns]/[pair[1]]")
		var/mag_type = text2path("[mags]/[pair[2]]")
		if (pair[2] == "pzb39") // its own ammunition case, whatever it is called
			var/obj/item/weapon/gun/projectile/own = gun_type
			mag_type = initial(own.magazine_type)
		type_guard_check(gun_type && mag_type && type_guard_takes(gun_type, mag_type), "[pair[1]] takes [pair[2]]")
	for (var/list/pair in list(list("semiautomatic/svt", "svd"), list("semiautomatic/svd", "svt"), list("semiautomatic/g43", "fg42"),
			list("semiautomatic/svt", "emptybelt/filled_762x54"), list("revolver/panther", "c44p"), list("semiautomatic/avtomat", "arisaka")))
		var/gun_type = text2path("[guns]/[pair[1]]")
		var/mag_type = text2path("[mags]/[pair[2]]")
		type_guard_check(gun_type && mag_type && !type_guard_takes(gun_type, mag_type), "[pair[1]] refuses [pair[2]]")

/proc/type_guard_dark_vision()
	var/mob/living/human/type_guard_probe/H = new(locate(5, 5, 1))
	var/datum/species/S = new /datum/species/human
	S.handle_vision(H)
	type_guard_check(H.see_in_dark == 2, "a person sees 2 tiles in total darkness ([H.see_in_dark])")
	var/obj/item/clothing/glasses/nvg/goggles = new(H)
	goggles.active = TRUE
	H.process_glasses(goggles)
	S.handle_vision(H)
	type_guard_check(H.see_in_dark == 8, "and 8 with night-vision goggles ([H.see_in_dark])")

/proc/type_guard_ammo_box()
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/type_guard_probe/H = new(T)
	for (var/kind in list("", "/ap"))
		var/obj/item/weapon/gun/projectile/boltaction/singleshot/ptrd/rifle = new(T)
		var/box_type = text2path("/obj/item/ammo_magazine/ptrd_box[kind]")
		var/obj/item/ammo_magazine/box = new box_type(T)
		rifle.loaded.Cut()
		rifle.load_delay = 0
		rifle.bolt_open = TRUE
		H.next_load = 0
		var/before = box.stored_ammo.len
		rifle.load_ammo(box, H)
		var/obj/item/ammo_casing/C = rifle.loaded.len ? rifle.loaded[1] : null
		type_guard_check(C && C.loc == rifle && istype(C, box.ammo_type) && box.stored_ammo.len == before - 1 && !(C in box.stored_ammo), "a PTRD takes one round from [box]")
		H.next_load = 0
		rifle.load_ammo(box, H)
		type_guard_check(rifle.loaded.len == 1 && box.stored_ammo.len == before - 1, "and no second one while it is full")
		rifle.loaded.Cut()
		box.stored_ammo.Cut()
		H.next_load = 0
		rifle.load_ammo(box, H)
		type_guard_check(!rifle.loaded.len, "an empty box loads nothing")
	var/obj/item/weapon/gun/projectile/boltaction/singleshot/ptrd/other = new(T)
	var/obj/item/ammo_magazine/mosinbox/wrong = new(T)
	other.loaded.Cut()
	other.load_delay = 0
	other.bolt_open = TRUE
	H.next_load = 0
	other.load_ammo(wrong, H)
	type_guard_check(!other.loaded.len, "a box of another caliber loads nothing")

/proc/type_guard_reversed_tracks()
	var/turf/T = locate(5, 5, 1)
	var/tracks = "/obj/structure/vehicleparts/movement/tracks"
	for (var/kind in typesof(text2path(tracks)))
		var/obj/structure/vehicleparts/movement/M = kind
		var/wanted = initial(M.reversed)
		if (!wanted)
			continue
		M = new kind(T)
		type_guard_check(M.reversed, "[kind] stays reversed")
	var/obj/structure/vehicleparts/movement/tracks/left/forward = new(T)
	var/obj/structure/vehicleparts/movement/tracks/left/reversed/back = new(T)
	type_guard_check(!forward.reversed && forward.icon_state == back.icon_state, "left tracks face forward and share their art")

/// Uses magazine A on gun G as a player does, with no reload wait.
/proc/type_guard_reload(obj/item/weapon/gun/projectile/G, obj/item/A, mob/user)
	G.load_delay = 0
	user.next_load = 0
	G.attackby(A, user)

/proc/type_guard_quick_reload()
	var/turf/T = locate(5, 5, 1)
	var/mob/living/human/type_guard_probe/H = new(T)
	var/obj/item/weapon/gun/projectile/semiautomatic/laser/e11/G = new(T)
	var/obj/item/ammo_magazine/first = new /obj/item/ammo_magazine/tibannagas/e11(T)
	var/obj/item/ammo_magazine/second = new /obj/item/ammo_magazine/tibannagas/e11(T)
	var/obj/item/ammo_magazine/wrong = new /obj/item/ammo_magazine/tibannagas/dc15a(T)
	G.ammo_magazine = null
	type_guard_reload(G, first, H)
	type_guard_check(G.ammo_magazine == first, "an empty E-11 takes its cartridge")
	type_guard_reload(G, wrong, H)
	type_guard_check(G.ammo_magazine == first && wrong.loc != G, "a DC-15A cartridge leaves the loaded one in")
	G.good_mags += wrong.type
	type_guard_reload(G, wrong, H)
	type_guard_check(G.ammo_magazine == first, "even when the gun lists it")
	H.next_load = world.time + 10
	G.attackby(second, H)
	type_guard_check(G.ammo_magazine == first, "a reload too soon after the last leaves the loaded one in")
	type_guard_reload(G, second, H)
	type_guard_check(G.ammo_magazine == second && first.loc != G, "a second E-11 cartridge swaps with the first")

	var/obj/item/weapon/gun/projectile/semiautomatic/vg5/V = new(T)
	var/obj/item/ammo_magazine/stg/mag = new(T)
	var/obj/item/ammo_magazine/vgclip/clip = new(T)
	mag.stored_ammo.Cut(1, 11)
	var/before = mag.stored_ammo.len
	V.ammo_magazine = null
	type_guard_reload(V, mag, H)
	type_guard_reload(V, clip, H)
	type_guard_check(V.ammo_magazine == mag && mag.stored_ammo.len == before + 5 && !clip.stored_ammo.len, "a clip tops up the magazine in a Volkssturmkarabiner")

/// Every detachable magazine a gun lists must fit that gun.
/proc/type_guard_magazine_lists()
	var/turf/T = locate(5, 5, 1)
	var/checked = 0
	var/list/wrong = list()
	for (var/gun_type in typesof(/obj/item/weapon/gun/projectile) - typesof(/obj/item/weapon/gun/projectile/custom))
		var/obj/item/weapon/gun/projectile/G = new gun_type(T)
		for (var/mag_type in G.good_mags)
			if (!mag_type)
				wrong += "[gun_type]: empty entry"
				continue
			if (!ispath(mag_type, /obj/item/ammo_magazine))
				continue
			var/obj/item/ammo_magazine/M = mag_type
			if (initial(M.mag_type) != MAGAZINE || !initial(M.caliber))
				continue
			checked++
			M = new mag_type(T)
			if (!G.takes_magazine(M))
				wrong += "[gun_type]: [mag_type]"
			qdel(M)
	type_guard_check(checked > 100 && !wrong.len, "every listed magazine fits its gun ([checked] checked) [jointext(wrong, ", ")]")

/proc/type_guard_light_desk()
	var/turf/T = locate(20, 5, 1)
	var/obj/structure/concert/light_desk/desk = new(T)
	var/obj/structure/concert/light/house/lamp = new(T)
	type_guard_check(!desk.cue(desk.look, desk.beat), "a lighting desk counts no house lights")
	var/obj/structure/concert/light/par/par = new(T)
	var/list/run = desk.lights()
	type_guard_check(desk.cue(desk.look, desk.beat) == 1 && (par in run) && !(lamp in run), "and runs the stage lights only")

/proc/type_guard_raider_boat_hatch()
	var/list/plan = raider_boat_plan()
	var/offset = round(length(plan[1]) / 2)
	type_guard_check(offset == findtext(plan[1], "H") - 1 && offset == findtext(plan[plan.len], "H") - 1, "boarding places are checked at the raider boat's own hatches")

// Port 1 on this machine answers nothing, so both questions end in a refusal instead of a runtime.
/proc/type_guard_discord_service()
	config ||= new
	config.webhook_can_fire = TRUE
	config.webhook_address = "http://127.0.0.1:1/webhook"
	config.webhook_key = "probe"
	type_guard_check(webhook_enabled(), "the Discord bot's address is set")
	var/datum/agent_control/A = new
	var/list/entry = A.discord_entry("100000000000000001", null)
	type_guard_check(entry[1] == "no" && findtext(entry[2], "can't be checked right now"), "a page asks the bot whether someone may play")
	var/list/asked = list(world.time, null)
	A.discord_link_send("100000000000000001", "probe", null, 0, asked)
	for (var/i in 1 to 300)
		if (asked[2])
			break
		sleep(1)
	type_guard_check(islist(asked[2]) && !asked[2]["ok"], "and for the code that links a BYOND account")
	config.webhook_address = null
	config.webhook_key = null
	config.discord_bot_address = "http://127.0.0.1:1/webhook"
	config.discord_bot_key = "probe"
	type_guard_check(!webhook_enabled() && discord_bot_endpoint("discord_entry") == "http://127.0.0.1:1/webhook/discord_entry" && discord_link().enabled(), "non-front-door regions reach bot queries without broadcast webhooks")
	config.discord_bot_address = null
	config.discord_bot_key = null
	config.webhook_can_fire = FALSE

/proc/type_guard_frame_registry()
	var/before = length(vehicle_frames)
	var/obj/structure/vehicleparts/frame/F = new(locate(20, 5, 1))
	type_guard_check(islist(F.w_front) && F.roof && F.roof_turret, "a new vehicle frame has its wall lists and roof pictures")
	type_guard_check(vehicle_frames[F] && vehicle_frames.len == before + 1, "and is among the frames of the world")
	qdel(F)
	type_guard_check(length(vehicle_frames) == before, "one deleted whole, as a preview is, leaves them again")

/proc/type_guard_region_wake()
	var/datum/shard_group/G = shard_group
	var/list/peer = list("address" = "127.0.0.1:1")
	var/was = G.enabled
	G.enabled = TRUE
	G.peers["probe"] = peer
	var/chosen = "[G.generation]"
	type_guard_check(G.admin_wake_selection_current("probe", chosen, peer, "127.0.0.1:1"), "a region chosen from the list of now may be woken")
	G.generation++
	type_guard_check(!G.admin_wake_selection_current("probe", chosen, peer, "127.0.0.1:1"), "one chosen from a list read before may not")
	G.peers -= "probe"
	G.enabled = was
