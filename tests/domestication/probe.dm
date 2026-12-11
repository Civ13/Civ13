// Native domestication probe, included by tests/ecology_spawning/run_linux.py, never by
// the game DME. It drives code/modules/1713/domestication.dm.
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
/obj/map_metadata/tame_probe/New()
	map = src
/mob/living/human/tame_probe/New()
	icon_update = FALSE
	return
var/tame_failures = 0
var/tame_checks = 0
var/tame_runtime_error = FALSE
/proc/tame_check(condition, label)
	tame_checks++
	if (!condition)
		tame_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	tame_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"


/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/tame_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		tame_named_cattle_reload()
		tame_wildcat_naming()
		tame_juvenile_corpse_reload()
		tame_flag_checks()
		tame_feeding_checks()
		tame_refusal_checks()
		tame_lost_leash_end_checks()
		tame_pen_leash_checks(/obj/structure/grille/fence, 24)
		tame_pen_leash_checks(/obj/structure/barricade/wood_pole, 27)
	catch(var/exception/e)
		tame_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = tame_checks, "failures" = tame_failures, "runtime_error" = tame_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/datum/agent_character/tame_cattle_namer
	var/pet_label

/datum/agent_character/tame_cattle_namer/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	if (kind == "anything" && ("Yes" in choices))
		return "Yes"
	if (message == "What name?")
		return pet_label
	return ..()

/proc/tame_reload_wildcat(mob/living/simple_animal/pet/cat/wild/C)
	var/turf/site = get_turf(C)
	var/savefile/F = new
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/ref = map_storage.BuildVarDirectory(F, C, 1)
	qdel(C)
	map_storage.clear_bookkeeping()
	var/mob/living/simple_animal/pet/cat/wild/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
	restored.after_load()
	map_storage.clear_bookkeeping()
	return restored

/proc/tame_wildcat_naming()
	var/turf/site = locate(3, 15, 1)
	var/mob/living/human/tame_probe/H = new(locate(3, 14, 1))
	var/datum/agent_character/tame_cattle_namer/namer = new
	agent_characters[H] = namer
	for (var/pre_named in 0 to 1)
		var/mob/living/simple_animal/pet/cat/wild/C = new(site)
		usr = H
		if (pre_named)
			namer.pet_label = "cat"
			C.name_pet()
			tame_check(C.name == "cat" && C.wild, "a player can name a wildcat before taming")
		for (var/i in 1 to 6)
			C.tame_fed = trap_minutes_text(trap_now_minutes() - 20)
			C.attackby(new /obj/item/weapon/reagent_containers/food/snacks/meat(site), H)
			if (i == 3)
				C = tame_reload_wildcat(C)
				tame_check(C.wild && C.tame_trust == 3, "a partially trained wildcat reloads wild with its trust intact")
		tame_check(!C.wild && C.name == "cat", "hand feeding completes taming with the expected display name")
		C = tame_reload_wildcat(C)
		tame_check(!C.wild && C.name == "cat", "a domesticated wildcat reloads tame")
		usr = H
		namer.pet_label = "Miso"
		C.name_pet()
		if (pre_named)
			tame_check(C.name == "cat", "a name chosen before taming survives even when it matches the tame species")
		else
			tame_check(C.name == "Miso", "the Name action gives a tamed wildcat its first chosen name")
			namer.pet_label = "Mochi"
			C.name_pet()
			tame_check(C.name == "Miso", "a tamed cat keeps its chosen name on another attempt")
		qdel(C)
	agent_characters -= H
	qdel(namer)
	qdel(H)

/proc/tame_named_cattle_reload()
	var/turf/site = locate(3, 15, 1)
	var/mob/living/human/tame_probe/H = new(locate(3, 14, 1))
	var/datum/agent_character/tame_cattle_namer/namer = new
	agent_characters[H] = namer
	var/mob/living/simple_animal/goat/goat = new(site)
	usr = H
	namer.pet_label = "   "
	goat.name_pet()
	tame_check(goat.name == initial(goat.name), "blank input preserves an unnamed goat's original name")
	namer.pet_label = "  Hazel  "
	goat.name_pet()
	tame_check(goat.name == "Hazel", "the goat can still be named after a blank attempt")
	namer.pet_label = "Maple"
	goat.name_pet()
	tame_check(goat.name == "Hazel", "a named goat retains its one-time name")
	qdel(goat)
	var/mob/living/simple_animal/complex_animal/dog/german_shepherd/dog = new(site)
	dog.owner = H
	namer.pet_label = "Fennel"
	dog.name_pet()
	tame_check(dog.name == "Fennel", "an owner can give the dog a name")
	namer.pet_label = ""
	dog.name_pet()
	tame_check(dog.name == "Fennel", "an empty response preserves the dog's current name")
	qdel(dog)
	for (var/path in list(/mob/living/simple_animal/cattle/cow, /mob/living/simple_animal/cattle/bull))
		var/mob/living/simple_animal/cattle/C = new path(site)
		sleep(7)
		namer.pet_label = "[initial(C.name)] of Clover Field"
		usr = H
		C.name_pet()
		tame_check(C.name == namer.pet_label, "the animal Name action names the [initial(C.name)]")
		C.tame_trust = 2
		var/savefile/F = new
		F["/format_version"] << 2
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/ref = map_storage.BuildVarDirectory(F, C, 1)
		C.forceMove(locate(7, 15, 1))
		map_storage.clear_bookkeeping()
		var/mob/living/simple_animal/cattle/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
		restored.after_load()
		tame_check(restored.type == path && restored.name == namer.pet_label && restored.tame_trust == 2, "world load restores the named [initial(C.name)] and its training")
		sleep(8)
		tame_check(!QDELETED(restored) && restored.loc == site && restored.name == namer.pet_label && restored.tame_trust == 2, "the restored [initial(C.name)] keeps its identity and training after initialization")
		for (var/mob/living/simple_animal/cattle/animal in site)
			qdel(animal)
		qdel(C)
	map_storage.clear_bookkeeping()
	agent_characters -= H
	qdel(namer)
	qdel(H)
	var/mob/living/simple_animal/cattle/placeholder = new(site)
	sleep(8)
	var/count = 0
	for (var/mob/living/simple_animal/cattle/A in site)
		if (!QDELETED(A) && (A.type == /mob/living/simple_animal/cattle/cow || A.type == /mob/living/simple_animal/cattle/bull))
			count++
	tame_check(QDELETED(placeholder) && count == 1, "the generic cattle spawner still produces one cow or bull")

/proc/tame_juvenile_corpse_reload()
	var/list/ages = list(
		/mob/living/simple_animal/cattle/cow = "calf", /mob/living/simple_animal/cattle/bull = "calf",
		/mob/living/simple_animal/pig_gilt = "piglet", /mob/living/simple_animal/pig_boar = "piglet",
		/mob/living/simple_animal/boar_gilt = "piglet", /mob/living/simple_animal/goat = "lamb",
		/mob/living/simple_animal/goat/female = "lamb", /mob/living/simple_animal/sheep = "lamb",
		/mob/living/simple_animal/sheep/female = "lamb")
	var/turf/site = locate(5, 15, 1)
	for (var/path in ages)
		var/mob/living/simple_animal/A = new path(site)
		A.vars[ages[path]] = TRUE
		sleep(3)
		var/dead_sprite = A.icon_dead
		tame_check(A.stat == CONSCIOUS && A.icon_state == A.icon_living && A.icon_living != dead_sprite && A.mob_size == MOB_SMALL, "live juvenile [path] has the young animal sprite and size")
		A.death()
		tame_check(A.stat == DEAD && A.icon_state == dead_sprite, "[path] shows its juvenile corpse before the save")
		var/savefile/F = new
		F["/format_version"] << 2
		map_storage.clear_bookkeeping()
		map_storage.saving_z = 1
		var/ref = map_storage.BuildVarDirectory(F, A, 1)
		qdel(A)
		map_storage.clear_bookkeeping()
		var/mob/living/simple_animal/restored = map_storage.Load_Entry(F, ref, starting_loc = site)
		restored.after_load()
		sleep(3)
		tame_check(restored.stat == DEAD && restored.vars[ages[path]] && restored.icon_state == dead_sprite, "restored juvenile [path] keeps its corpse sprite after initialization (got [restored.icon_state], expected [dead_sprite])")
		qdel(restored)
	map_storage.clear_bookkeeping()

/proc/tame_flag_checks()
	var/mob/living/simple_animal/goat/female/G = new(locate(3, 3, 1))
	tame_check(!G.wild && G.domesticable, "a goat spawned by hand starts tame")
	tame_check(G.make_wild() && G.wild, "a goat can be made wild")
	var/mob/living/simple_animal/goat/kid = new(locate(3, 3, 1))
	tame_check(kid.wild, "a kid born beside a wild goat is wild")
	var/mob/living/simple_animal/sheep/lamb = new(locate(3, 3, 1))
	tame_check(!lamb.wild, "a lamb is not wild because of a goat")
	var/mob/living/simple_animal/rabbit/R = new(locate(5, 5, 1))
	tame_check(!R.make_wild() && !R.wild, "rabbits are never domestic")
	persistence_saved_atom_construction++
	var/mob/living/simple_animal/goat/loaded = new(locate(3, 3, 1))
	persistence_saved_atom_construction--
	tame_check(!loaded.wild, "a restored goat keeps its saved state")
	var/mob/living/simple_animal/pig_boar/P = new(locate(7, 7, 1))
	var/mob/living/simple_animal/pig_gilt/Q = new(locate(7, 7, 1))
	tame_check(P.domestic_family() == Q.domestic_family(), "boar and gilt are one family")

/proc/tame_feeding_checks()
	var/mob/living/human/tame_probe/H = new(locate(10, 11, 1))
	var/mob/living/simple_animal/sheep/S = new(locate(10, 10, 1))
	S.make_wild()
	var/now = 12000000 // keep one-minute steps exact in DM float arithmetic
	tame_check(S.tame_feeding(H, now) && S.tame_trust == 1, "a first feeding counts")
	tame_check(!S.tame_feeding(H, now + 3) && S.tame_trust == 1, "feeding again at once does not count")
	for (var/i = 1 to TAME_FEEDINGS - 2)
		S.tame_feeding(H, now + i * TAME_FEED_GAP)
	tame_check(S.wild && S.tame_trust == TAME_FEEDINGS - 1, "one feeding short is still wild")
	var/last = now + (TAME_FEEDINGS - 2) * TAME_FEED_GAP
	var/last_text = S.tame_fed
	tame_check(S.tame_current_trust(last + TAME_FADE_AFTER - 1) == TAME_FEEDINGS - 1, "trust is intact just before a full day")
	tame_check(S.tame_current_trust(last + 2 * TAME_FADE_AFTER) == TAME_FEEDINGS - 3, "two days away loses two feedings")
	tame_check(S.tame_current_trust(last + 2 * TAME_FADE_AFTER) == TAME_FEEDINGS - 3 && S.tame_fed == last_text && S.tame_trust == TAME_FEEDINGS - 1, "repeated reads do not change trust or feeding time")
	var/day_boundary = last + TAME_FADE_AFTER
	tame_check(S.tame_feeding(H, day_boundary) && S.tame_trust == TAME_FEEDINGS - 1 && S.tame_fed == trap_minutes_text(day_boundary), "feeding at the day boundary offsets one point of decay")
	tame_check(!S.tame_feeding(H, day_boundary + TAME_FEED_GAP - 1) && S.tame_trust == TAME_FEEDINGS - 1, "real feeding still restarts the cooldown")
	var/old_feeding = trap_now_minutes() - TAME_FADE_AFTER
	S.tame_trust = 3
	S.tame_fed = trap_minutes_text(old_feeding)
	tame_check(findtext(S.tame_state_text(), "2 of 6") && S.tame_fed == trap_minutes_text(old_feeding) && S.tame_trust == 3, "examine shows decayed trust without recording a feeding")
	tame_check(S.tame_feeding(H, old_feeding + TAME_FADE_AFTER + 9) && S.tame_trust == 3, "feeding nine minutes after the decay boundary still counts")
	S.tame_trust = TAME_FEEDINGS - 1
	S.tame_fed = trap_minutes_text(now)
	S.tame_feeding(H, now + TAME_FEED_GAP)
	tame_check(!S.wild && !S.tame_trust, "the last feeding tames it")
	tame_check(S.tame_state_text() == "It is tame.", "examine says tame")
	var/mob/living/simple_animal/goat/G = new(locate(12, 10, 1))
	G.make_wild()
	var/obj/item/weapon/reagent_containers/food/snacks/grown/wheat/W = new(locate(12, 11, 1))
	G.simplehunger = 0
	G.feed(W, H)
	tame_check(G.tame_trust == 1, "hand-feeding grain counts toward taming")

/proc/tame_refusal_checks()
	var/mob/living/human/tame_probe/H = new(locate(20, 21, 1))
	var/mob/living/simple_animal/cattle/cow/C = new(locate(20, 20, 1))
	C.make_wild()
	var/obj/item/weapon/leash/L = new(locate(20, 21, 1))
	C.attackby(L, H)
	tame_check(!L.onedefined, "a wild cow refuses the leash")
	C.wild = FALSE
	C.attackby(L, H)
	tame_check(L.onedefined, "a tame cow takes the leash")
	C.attackby(L, H)
	tame_check(C.following_mob != C && L && !isDeleted(L) && L.S1 == C, "clicking the first cow twice keeps the free end of the leash")
	var/mob/living/simple_animal/cattle/cow/second = new(locate(21, 20, 1))
	if (L && !isDeleted(L))
		second.attackby(L, H)
	tame_check(second.following_mob == C && (!L || isDeleted(L)), "the other cow can take the free end after a repeated click")
	var/mob/living/simple_animal/hostile/human/kenobi/K = new(locate(21, 21, 1))
	var/obj/item/weapon/leash/spare = new(H)
	K.attackby(spare, H)
	K.attackby(spare, H)
	tame_check(!K.following_mob && spare && !isDeleted(spare) && spare.S1 == K, "Kenobi's separate handler also keeps the free end")

	tame_check(domestication_refused(new /obj/item/weapon/shears) && domestication_refused(new /obj/item/weapon/reagent_containers/glass/bucket), "shears and milk pails are refused")
	tame_check(!domestication_refused(new /obj/item/weapon/reagent_containers/food/snacks/grown/wheat), "food is not refused")

/proc/tame_last_leash_message(datum/agent_character/capture)
	if (!capture.messages.len)
		return null
	var/list/message = capture.messages[capture.messages.len]
	return message["text"]

/proc/tame_pen_leash_checks(path, row)
	var/mob/living/human/tame_probe/H = new(locate(7, row - 1, 1))
	var/obj/structure/anchor = new path(locate(7, row, 1))
	var/mob/living/simple_animal/cattle/cow/C = new(locate(3, row, 1))
	var/obj/item/weapon/leash/L = new(H)
	H.hand = 0
	H.r_hand = L
	var/datum/agent_character/capture = new
	// Capture ordinary chat without connecting a client.
	capture.body = H
	agent_characters[H] = capture

	L.resolve_attackby(anchor, H)
	tame_check(findtext(tame_last_leash_message(capture), "Tie one end of the leash to an animal first"), "[anchor.name] explains which end to tie first")
	tame_check(!QDELETED(L) && L.loc == H && !L.onedefined, "[anchor.name] leaves a free leash in hand")

	H.forceMove(locate(3, row - 1, 1))
	L.resolve_attackby(C, H)
	tame_check(L.S1 == C && L.onedefined, "the animal accepts the first end before trying [anchor.name]")
	H.forceMove(locate(7, row - 1, 1))
	capture.messages.Cut()
	L.resolve_attackby(anchor, H)
	tame_check(findtext(tame_last_leash_message(capture), "too far away"), "[anchor.name] explains that the animal is too far away")
	tame_check(!QDELETED(L) && L.loc == H && L.S1 == C && !C.following_mob && !C.stop_automated_movement, "[anchor.name] lets the player retry with the same leash and animal")

	C.forceMove(locate(4, row, 1))
	capture.messages.Cut()
	L.resolve_attackby(anchor, H)
	tame_check(QDELETED(L) && C.following_mob == anchor && C.stop_automated_movement, "[anchor.name] accepts the same leash at the three-tile limit")
	tame_check(findtext(tame_last_leash_message(capture), "with the leash"), "[anchor.name] confirms that the animal is tied")
	agent_characters -= H

/proc/tame_lost_leash_end_checks()
	var/mob/living/human/tame_probe/H = new(locate(13, 24, 1))
	var/mob/living/simple_animal/cattle/cow/first = new(locate(13, 25, 1))
	var/mob/living/simple_animal/cattle/cow/replacement = new(locate(14, 25, 1))
	var/mob/living/simple_animal/hostile/human/kenobi/K = new(locate(14, 24, 1))
	var/obj/structure/grille/fence/anchor = new(locate(12, 24, 1))
	var/obj/item/weapon/leash/L = new(H)
	first.attackby(L, H)
	tame_check(L.S1 == first && L.onedefined, "the first end starts on a living cow")
	first.stat = DEAD
	tame_check(!L.tie_to_anchor(anchor, H) && !QDELETED(L) && !L.onedefined && !first.following_mob, "a dead first cow cannot waste the rope at a fence")
	if (QDELETED(L))
		L = new(H)
	first.attackby(L, H)
	tame_check(!L.onedefined && !QDELETED(L), "a corpse cannot take the first end")
	if (QDELETED(L))
		L = new(H)
	var/mob/living/simple_animal/cattle/cow/lost = new(locate(13, 25, 1))
	L = new(H)
	lost.attackby(L, H)
	qdel(lost)
	replacement.attackby(L, H)
	tame_check(!QDELETED(L) && L.S1 == replacement && L.onedefined && !replacement.following_mob, "after the first cow is removed, the same rope can start with a new cow")
	if (QDELETED(L))
		L = new(H)
	replacement.attackby(L, H)
	qdel(replacement)
	K.attackby(L, H)
	tame_check(!QDELETED(L) && L.S1 == K && L.onedefined && !K.following_mob, "the separate Kenobi handler can also reuse a rope whose first end was lost")
