// Native spinning probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/spinning.dm.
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
/obj/map_metadata/spin_probe/New()
	map = src
/mob/living/human/spin_probe
	var/obj/item/probe_hand = null
/mob/living/human/spin_probe/New()
	icon_update = FALSE
	return
/mob/living/human/spin_probe/get_active_hand()
	return probe_hand
/mob/living/human/spin_probe/get_inactive_hand()
	return null
/mob/living/human/spin_probe/restrained()
	return FALSE
/mob/living/human/spin_probe/put_in_hands(obj/item/W)
	return FALSE
var/spin_p_failures = 0
var/spin_p_checks_run = 0
var/spin_p_runtime_error = FALSE
/proc/spin_p_check(condition, label)
	spin_p_checks_run++
	if (!condition)
		spin_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	spin_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/spin_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		spin_p_checks()
		spin_p_anchor_check()
		spin_p_gin_anchor_check()
		spin_p_gin_seed_floor_check(0)
		spin_p_gin_seed_floor_check(2)
		spin_p_refused_inputs()
		spin_p_hammer_concurrency()
	catch(var/exception/e)
		spin_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = spin_p_checks_run, "failures" = spin_p_failures, "runtime_error" = spin_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/spin_p_person(name, ckey, x)
	var/mob/living/human/spin_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "none"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/spin_p_coins(type, amount, issuer, atom/where)
	var/obj/item/stack/money/M = new type(where, amount)
	M.apply_coin_mark(issuer, 1)
	return M

/proc/spin_p_worth(turf/T, issuer)
	var/worth = 0
	for (var/obj/item/stack/money/M in T)
		if (isnull(issuer) || M.issuer == issuer)
			worth += M.amount * M.value
	return round(worth, 0.1)

/proc/spin_p_checks()
	var/mob/living/human/spin_probe/U = spin_p_person("Ada Spinner", "ada", 10)
	var/turf/feet = get_turf(U)
	var/obj/structure/spinning/W = new(locate(11, 11, 1))
	var/obj/structure/spinning/jenny/J = new(locate(12, 11, 1))
	var/obj/item/stack/material/cotton/C = new(feet, 10)
	spin_p_check(W.spin_time(C) == 30 && J.spin_time(C) == 7.5, "a jenny spins four times as fast as a wheel")
	var/obj/item/stack/ginned_cotton/G = new(feet, 10)
	spin_p_check(W.spin_time(G) == 15, "ginned cotton spins in half the time")
	C.forceMove(U)
	U.r_hand = C
	var/obj/item/stack/yarn/Y = W.spin_pile(C, U)
	spin_p_check(istype(Y, /obj/item/stack/yarn/cotton) && Y.amount == 10 && QDELETED(C), "a pile spins into as many skeins")
	var/obj/item/stack/material/wool/Wo = new(feet, 4)
	Wo.forceMove(U)
	U.r_hand = Wo
	var/obj/item/stack/yarn/WY = J.spin_pile(Wo, U)
	spin_p_check(istype(WY, /obj/item/stack/yarn/wool) && WY.cloth_type == /obj/item/stack/material/woolcloth, "wool spins into wool yarn for wool cloth")
	var/obj/item/stack/material/rettedfabric/R = new(feet, 3)
	spin_p_check(spinning_yield(R)[1] == /obj/item/stack/yarn/linen, "retted fibre spins into linen yarn")
	spin_p_check(!spinning_yield(new /obj/item/stack/material/cloth(feet, 1)), "cloth does not spin")
	var/obj/structure/loom/L = new(locate(13, 11, 1))
	spin_p_check(L.loom_yield(Y) == 2 && L.loom_yield(R) == 1, "a loom weaves two cloth a skein and one a raw pile")
	var/list/P = power_loom_yarns()["cotton yarn"]
	spin_p_check(P[1] == /obj/item/stack/yarn/cotton && P[3] == 2, "the power loom weaves yarn two for one")
	var/obj/structure/cotton_gin/Gin = new(locate(14, 11, 1))
	var/obj/item/stack/material/cotton/C2 = new(feet, 12)
	C2.forceMove(U)
	U.r_hand = C2
	var/obj/item/stack/ginned_cotton/GC = Gin.gin_pile(C2, U)
	var/seeds = 0
	for (var/obj/item/stack/farming/seeds/cotton/S in feet)
		seeds += S.amount
	spin_p_check(GC.amount == 12 && seeds == 2 && Gin.seed_carry == 2, "the gin gives lint and a handful of seed every five piles")

/proc/spin_p_anchor_check()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.stat_set_event = new
	GLOB.name_set_event = new

	var/obj/structure/spinning/wheel = new(locate(18, 18, 1))
	var/mob/living/human/spinner = new(locate(18, 17, 1))
	var/mob/living/human/helper = new(locate(17, 18, 1))
	spinner.stats["dexterity"] = list(100, 100)
	spinner.mood_modifier = 1
	spinner.hand = 0
	helper.hand = 0
	var/obj/item/stack/material/cotton/cotton = new(null, 2, FALSE)
	var/obj/item/weapon/wrench/wrench = new
	spin_p_check(spinner.put_in_r_hand(cotton) && helper.put_in_r_hand(wrench), "both players start with their items in hand")
	var/datum/agent_character/capture = new
	capture.body = helper
	agent_characters[helper] = capture

	spawn(0)
		cotton.resolve_attackby(wheel, spinner)
	sleep(2)
	spin_p_check(wheel.busy && wheel.anchored, "the item click starts work on the fastened wheel")
	spin_p_restore_check(wheel, "wheel.sav", "spinning_wheel")
	wrench.resolve_attackby(wheel, helper)
	spin_p_check(wheel.busy && wheel.anchored, "a second player's wrench leaves the running wheel fastened")
	var/refused = FALSE
	for (var/list/message in capture.messages)
		if (findtext(message["text"], "already spinning"))
			refused = TRUE
	spin_p_check(refused, "the wrench user is told the wheel is already in use")

	var/deadline = world.time + 200
	while (wheel.busy && world.time < deadline)
		sleep(1)
	var/skeins = 0
	var/turf/feet = get_turf(spinner)
	for (var/obj/item/stack/yarn/cotton/yarn in spinner.contents + feet.contents)
		if (!QDELETED(yarn))
			skeins += yarn.amount
	spin_p_check(!wheel.busy && QDELETED(cotton) && skeins == 2, "the original work finishes with two skeins (busy: [wheel.busy], skeins: [skeins])")
	var/was_anchored = wheel.anchored
	wrench.resolve_attackby(wheel, helper)
	spin_p_check(was_anchored && !wheel.anchored, "the completed wheel stays fastened until the next wrench click")
	agent_characters -= helper

/proc/spin_p_gin_anchor_check()
	var/obj/structure/cotton_gin/gin = new(locate(22, 22, 1))
	var/mob/living/human/operator = new(locate(22, 21, 1))
	var/mob/living/human/helper = new(locate(21, 22, 1))
	operator.hand = 0
	helper.hand = 0
	var/obj/item/stack/material/cotton/cotton = new(null, 5, FALSE)
	var/obj/item/weapon/wrench/wrench = new
	spin_p_check(operator.put_in_r_hand(cotton) && helper.put_in_r_hand(wrench), "gin operator and helper hold their input and tool")
	var/datum/agent_character/capture = new
	capture.body = helper
	agent_characters[helper] = capture

	spawn(0)
		cotton.resolve_attackby(gin, operator)
	sleep(2)
	spin_p_check(gin.busy && gin.anchored, "the cotton click starts a batch on the fastened gin")
	spin_p_restore_check(gin, "gin.sav", "cotton_gin")
	wrench.resolve_attackby(gin, helper)
	spin_p_check(gin.busy && gin.anchored, "a second player's wrench cannot unfasten the running gin")
	var/refused = FALSE
	for (var/list/message in capture.messages)
		if (findtext(message["text"], "already cranking"))
			refused = TRUE
	spin_p_check(refused, "the wrench user is told the gin is already in use")

	var/deadline = world.time + 150
	while (gin.busy && world.time < deadline)
		sleep(1)
	var/lint_amount = 0
	var/seed_amount = 0
	var/turf/feet = get_turf(operator)
	for (var/obj/item/stack/ginned_cotton/lint in operator.contents + feet.contents)
		if (!QDELETED(lint))
			lint_amount += lint.amount
	for (var/obj/item/stack/farming/seeds/cotton/seed in feet)
		if (!QDELETED(seed))
			seed_amount += seed.amount
	spin_p_check(!gin.busy && QDELETED(cotton) && lint_amount == 5 && seed_amount == 1, "the original gin batch finishes with five lint and one seed")
	var/was_anchored = gin.anchored
	wrench.resolve_attackby(gin, helper)
	spin_p_check(was_anchored && !gin.anchored, "once the batch stops, a wrench can unfasten the gin")
	agent_characters -= helper

/proc/spin_p_gin_seed_floor_check(storey)
	var/turf/feet = locate(25 + storey, 15, 1)
	var/turf/site = get_step(feet, NORTH)
	var/mob/living/human/operator = new(feet)
	var/mob/living/human/below = new(get_step(feet, SOUTH))
	var/obj/structure/cotton_gin/gin = new(site)
	var/room = storey ? "loft" : "ground"
	if (storey)
		var/obj/structure/loft/floor = new(feet)
		floor.storey = storey
		floor.hide_level = storey_hide_level(storey)
		var/obj/structure/loft/gin_floor = new(site)
		gin_floor.storey = floor.storey
		gin_floor.hide_level = floor.hide_level
		operator.loft_floor = floor
		storey_fitting_settle(gin, operator)

	var/obj/item/stack/farming/seeds/cotton/existing = new(feet, 3)
	var/obj/item/stack/material/cotton/cotton = new(null, 6, FALSE)
	operator.hand = 0
	spin_p_check(operator.put_in_r_hand(cotton) && operator.Adjacent(gin), "the [room] gin is within reach of an operator holding picked cotton")
	cotton.resolve_attackby(gin, operator)
	var/obj/item/stack/ginned_cotton/lint = operator.get_active_hand()
	spin_p_check(QDELETED(cotton) && istype(lint) && lint.amount == 6 && gin.seed_carry == 1, "the [room] gin turns six cotton into six lint and keeps one pile toward the next seed")
	var/obj/item/stack/farming/seeds/cotton/recovered
	var/new_seed_count = 0
	for (var/obj/item/stack/farming/seeds/cotton/seed in feet)
		if (seed != existing)
			recovered = seed
			new_seed_count += seed.amount
	spin_p_check(new_seed_count == 1 && existing.amount == 3 && storey_of(existing) == 0, "one new seed is produced without disturbing the existing ground seeds")
	spin_p_check(recovered && storey_of(recovered) == storey && operator.Adjacent(recovered), "the recovered seed stays on the operator's [room] floor within reach")
	if (storey)
		spin_p_check(recovered && !below.Adjacent(recovered) && below.Adjacent(existing), "the person below can reach their seeds without reaching the new loft seeds")

/proc/spin_p_restore_check(obj/station, filename, idle_state)
	var/savefile/F = new(filename)
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, station, 1)
	F.Flush()
	del(F)
	F = new(filename)
	map_storage.clear_bookkeeping()
	var/obj/reloaded = map_storage.Load_Entry(F, ref, starting_loc = locate(28, 28, 1))
	reloaded?.after_load()
	spin_p_check(reloaded && reloaded.icon_state == idle_state, "a station saved while working reloads with its idle sprite")
	if (reloaded)
		qdel(reloaded)

/proc/spin_p_stock(mob/living/human/user, item_type)
	var/turf/T = get_turf(user)
	var/total = 0
	for (var/obj/item/stack/S in user.contents + T.contents)
		if (!QDELETED(S) && istype(S, item_type))
			total += S.amount
	return total

/proc/spin_p_refused_inputs()
	var/x = 7
	for (var/path in list(/obj/structure/spinning, /obj/structure/spinning/jenny))
		var/obj/structure/spinning/S = new path(locate(x, 23, 1))
		var/mob/living/human/U = new(locate(x, 22, 1))
		U.stats["dexterity"] = list(100, 100)
		U.mood_modifier = 1
		U.hand = 0
		var/obj/item/stack/material/rettedfabric/F = new(null, 3, FALSE)
		spin_p_check(U.put_in_r_hand(F), "[S.name] operator holds three retted fibre")
		spawn(1)
			spin_p_check(S.busy, "the real [S.name] action is underway before the transfer is refused")
			F.nodrop = TRUE
		F.resolve_attackby(S, U)
		spin_p_check(!S.busy && S.icon_state == S.base_state && !QDELETED(F) && F.loc == U && U.r_hand == F && F.amount == 3 && !spin_p_stock(U, /obj/item/stack/yarn/linen), "[S.name] refusal leaves the original fibre held and makes no yarn")
		if (!QDELETED(F))
			F.nodrop = FALSE
			F.resolve_attackby(S, U)
			spin_p_check(!S.busy && QDELETED(F) && spin_p_stock(U, /obj/item/stack/yarn/linen) == 3, "retry with the same fibre makes exactly three linen skeins on the [S.name]")
		x += 3
	var/obj/structure/cotton_gin/gin = new(locate(14, 23, 1))
	var/mob/living/human/operator = new(locate(14, 22, 1))
	operator.hand = 0
	var/obj/item/stack/material/cotton/cotton = new(null, 5, FALSE)
	spin_p_check(operator.put_in_r_hand(cotton), "the gin operator holds five cotton")
	spawn(1)
		spin_p_check(gin.busy, "the real gin action is underway before the transfer is refused")
		cotton.nodrop = TRUE
	cotton.resolve_attackby(gin, operator)
	spin_p_check(!gin.busy && gin.icon_state == "cotton_gin" && !QDELETED(cotton) && cotton.loc == operator && operator.r_hand == cotton && cotton.amount == 5 && !gin.seed_carry && !spin_p_stock(operator, /obj/item/stack/ginned_cotton) && !spin_p_stock(operator, /obj/item/stack/farming/seeds/cotton), "gin refusal leaves the original cotton held with no lint, seeds, or seed credit")
	if (!QDELETED(cotton))
		cotton.nodrop = FALSE
		cotton.resolve_attackby(gin, operator)
		spin_p_check(!gin.busy && QDELETED(cotton) && !gin.seed_carry && spin_p_stock(operator, /obj/item/stack/ginned_cotton) == 5 && spin_p_stock(operator, /obj/item/stack/farming/seeds/cotton) == 1, "retry with the same cotton yields five lint and one seed, once")

/proc/spin_p_hammer_concurrency()
	var/x = 6
	for (var/path in list(/obj/structure/spinning, /obj/structure/spinning/jenny, /obj/structure/cotton_gin))
		var/turf/work_tile = locate(x, 5, 1)
		var/obj/structure/station = new path(work_tile)
		var/station_name = station.name
		var/mob/living/human/operator = new(locate(x, 4, 1))
		var/turf/helper_tile = locate(x, 6, 1)
		var/mob/living/human/helper = new(helper_tile)
		operator.hand = 0
		helper.hand = 0
		var/obj/item/stack/material/cotton/input = new(null, 20, FALSE)
		var/obj/item/weapon/hammer/modern/hammer = new
		var/output_type = istype(station, /obj/structure/cotton_gin) ? /obj/item/stack/ginned_cotton : /obj/item/stack/yarn/cotton
		spin_p_check(operator.put_in_r_hand(input) && helper.put_in_r_hand(hammer), "[station_name] players hold their fibre and hammer")
		spawn(0)
			input.resolve_attackby(station, operator)
		sleep(2)
		spin_p_check(!operator.may_do_after, "[station_name] starts processing the original batch")
		spawn(0)
			hammer.resolve_attackby(station, helper)
		sleep(2)
		spin_p_check(helper.may_do_after, "[station_name] cannot start dismantling during a batch")
		var/deadline = world.time + 800
		while ((!operator.may_do_after || !helper.may_do_after) && world.time < deadline)
			sleep(1)
		spin_p_check(!QDELETED(station) && QDELETED(input) && spin_p_stock(operator, output_type) == 20, "[station_name] survives and processes the entire batch")

		var/obj/structure/second = new path(locate(x, 10, 1))
		var/mob/living/human/second_operator = new(locate(x, 9, 1))
		second_operator.hand = 0
		var/turf/second_helper_tile = locate(x, 11, 1)
		helper.forceMove(second_helper_tile)
		var/obj/item/stack/material/cotton/next_input = new(null, 20, FALSE)
		spin_p_check(second_operator.put_in_r_hand(next_input), "[station_name] second operator holds a fresh batch")
		spawn(0)
			hammer.resolve_attackby(second, helper)
		sleep(2)
		spin_p_check(!helper.may_do_after, "[station_name] starts dismantling while idle")
		spawn(0)
			next_input.resolve_attackby(second, second_operator)
		sleep(2)
		spin_p_check(second_operator.may_do_after && second_operator.r_hand == next_input && next_input.amount == 20, "[station_name] won't take a batch while being dismantled")
		helper.forceMove(locate(x, 13, 1))
		second_operator.forceMove(locate(x, 8, 1))
		sleep(3)
		spin_p_check(!QDELETED(second) && helper.may_do_after && second_operator.may_do_after, "[station_name] dismantling can be interrupted without losing the station")
		helper.forceMove(second_helper_tile)
		hammer.resolve_attackby(second, helper)
		var/refunded = 0
		for (var/obj/item/stack/material/woodplank/planks in locate(x, 10, 1))
			if (!QDELETED(planks))
				refunded += planks.amount
		var/expected = ispath(path, /obj/structure/spinning/jenny) ? 8 : ispath(path, /obj/structure/cotton_gin) ? 6 : 4
		spin_p_check(QDELETED(second) && refunded == expected && !QDELETED(next_input) && next_input.amount == 20, "[station_name] can be dismantled again and returns exactly its normal planks")
		x += 7
