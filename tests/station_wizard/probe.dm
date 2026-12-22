// The Wizard (code/modules/station_wizard) in a running world: the den, the
// spellbook, every spell and its limits, and how the role starts and ends.
//
// The station here is two rooms side by side on the ground with a door between
// them, a third room over the first on storey 2, and a room open to space.
// Open space is all round them, with room for a den in the corner.
/obj/map_metadata/wizard_fixture/New()
	return

/obj/map_metadata/wizard_fixture/room_compartments()
	return TRUE

/obj/map_metadata/wizard_fixture/open_space_eva()
	return TRUE

/obj/map_metadata/wizard_fixture/station_wizard_allowed()
	return TRUE

/proc/wz_check(condition, message)
	if (!condition)
		text2file("FAIL: [message]", "station_wizard_result.txt")
		del(world)
		sleep(1)

/world
	hub = ""
	hub_password = ""
	maxx = 48
	maxy = 34
	maxz = 1
	fps = 20
	turf = /turf/floor/space/orbit
	area = /area/caribbean/nomads/orbit

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Wizard fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "station_wizard_result.txt")
	del(world)
	sleep(1)

#define HALL_X 16 // west end of the first room's floor
#define HALL_Y 12

/world/New()
	OpenPort("none")
	generate_gameid()
	makeDatumRefLists()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.destroyed_event = new
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.nanomanager = new /datum/nanomanager
	map = new /obj/map_metadata/wizard_fixture
	map.ID = MAP_STATION_CREW
	season = "SUMMER"
	movementMachine = new
	ticker = new /datum/controller/gameticker
	spawn(5)
		wz_run()

/proc/wz_run()
	Master.start_timer_loop()
	wz_build()
	wz_den()
	wz_role()
	wz_book()
	wz_needs()
	wz_harm()
	wz_travel()
	wz_craft()
	wz_disable()
	wz_goods()
	wz_end()
	text2file("PASS: the wizard's den, book, spells and limits work", "station_wizard_result.txt")
	del(world)

/// A sealed room on storey: floor from (x0, y0) to (x1, y1) with walls round it.
/proc/wz_room(x0, y0, x1, y1, storey, name)
	for (var/turf/T in block(locate(x0 - 1, y0 - 1, 1), locate(x1 + 1, y1 + 1, 1)))
		var/wall = T.x < x0 || T.x > x1 || T.y < y0 || T.y > y1
		if (!storey)
			T.ChangeTurf(wall ? /turf/wall/sub_bulkhead/hull : /turf/floor/plating, FALSE, FALSE)
			continue
		var/obj/structure/loft/L = wall ? new /obj/structure/loft/wall/built/stone(T) : new /obj/structure/loft/built(T)
		L.storey = storey
		L.hide_level = storey_hide_level(storey)
		L.invisibility = L.hide_level
	var/obj/structure/room_description/D = new(locate(x0 + 1, y0 + 1, 1), storey)
	D.room_name = name

/proc/wz_build()
	wz_room(HALL_X, HALL_Y, HALL_X + 9, HALL_Y + 4, 0, "Deck 1 - Engineering Hall")
	wz_room(HALL_X + 11, HALL_Y, HALL_X + 15, HALL_Y + 4, 0, "Deck 1 - Supply Hall")
	wz_room(HALL_X, HALL_Y, HALL_X + 9, HALL_Y + 4, 2, "Deck 2 - Medbay Hall")
	wz_room(HALL_X + 20, HALL_Y, HALL_X + 22, HALL_Y + 4, 0, "Deck 2 - Science Wing")
	locate(HALL_X + 23, HALL_Y + 2, 1).ChangeTurf(/turf/floor/space/orbit, FALSE, FALSE) // holed
	locate(HALL_X + 10, HALL_Y + 2, 1).ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	new /obj/structure/simple_door/key_door/anyone/singledoor(locate(HALL_X + 10, HALL_Y + 2, 1))
	compartments_find_all()
	compartment_flush()
	wz_check(station_cell_safe(locate(HALL_X, HALL_Y, 1), 0) && station_cell_safe(locate(HALL_X, HALL_Y, 1), 2), "the fixture's rooms hold air on both storeys")

/// A person standing on (x, y) of storey.
/proc/wz_person(name, x, y, storey = 0)
	var/mob/living/human/wizard_tester/H = new(locate(x, y, 1))
	H.name = name
	H.real_name = name
	H.mind = new /datum/mind(name)
	H.mind.name = name
	H.mind.current = H
	ticker.minds |= H.mind
	if (storey)
		H.loft_wake_on(storey)
	wz_check(storey_of(H) == storey, "[name] stands on storey [storey_of(H)], not [storey]")
	return H

/// Puts someone back on their feet, as their Life() would.
/proc/wz_stand(mob/living/human/H)
	H.weakened = 0
	H.stunned = 0
	H.lying = FALSE
	H.ExtinguishMob()
	H.fire_stacks = 0

/proc/wz_loft_count()
	return length(loft_pieces)

/// Lets time pass until every spell has rested, without waiting for it.
/proc/wz_rest(datum/antagonist/wizard/W)
	for (var/id in W.spells)
		var/datum/wizard_spell/S = W.spells[id]
		S.ready_at = 0

/// How many tiles of the den at corner have anything on them.
/proc/wz_den_left(turf/corner)
	. = 0
	for (var/turf/T in block(corner, locate(corner.x + 10, corner.y + 8, 1)))
		for (var/atom/movable/A in T)
			if (istype(A, /obj/structure) || istype(A, /obj/item) || ismob(A))
				.++

// ---------------------------------------------------------------- the den

var/global/datum/antagonist/wizard/wz_role = null
var/global/mob/living/human/wz_wizard = null
var/global/datum/station_wizard_den/wz_first_den = null

/proc/wz_den()
	var/pieces = wz_loft_count()
	var/turf/corner = station_wizard_den_spot()
	wz_check(corner, "there is room for a den in the corner")
	// Nobody wants the role: nothing comes of it.
	var/datum/station_threat/wizard/threat = new
	wz_check(!threat.can_run(6) && threat.can_run(7), "a wizard needs seven aboard")
	wz_check(!threat.begin(7) && wz_loft_count() == pieces && !wz_den_left(corner) && !antagonist_roles().len, "nobody accepts: begin() leaves nothing behind")
	var/clock = world.timeofday
	var/tick = world.tick_usage
	var/datum/station_wizard_den/D = station_wizard_den_build()
	world.log << "NOTE: building the den took [world.timeofday - clock] ds, [round(world.tick_usage - tick)]% of a tick"
	wz_check(D && D.tiles.len == 99, "the den is built")
	var/storey = STATION_WIZARD_DEN_STOREY
	var/datum/compartment/R = compartment_at(D.centre, storey)
	wz_check(R && !R.breaches && R.air().breathable() && R.turfs.len == 63, "the den is sealed and holds air ([R ? R.turfs.len : 0] tiles, [R ? R.breaches : "no"] breaches)")
	for (var/turf/T in D.tiles)
		for (var/obj/structure/loft/L in T)
			wz_check(L.invisibility == storey_hide_level(storey) && !L.ghost, "nobody under the den sees a trace of it")
		wz_check(istype(T, /turf/floor/space/orbit), "the den leaves the space under it as it was")
		var/edge = T.x == corner.x || T.y == corner.y || T.x == corner.x + 10 || T.y == corner.y + 8
		wz_check(edge == compartment_tile_closed(T, storey), "the den has no way out ([T.x],[T.y])")
	wz_check(!length(station_hull_spots(1, storey)), "debris never picks the den for hull")
	var/turf/far = locate(corner.x + 5, corner.y + 4, 1)
	for (var/turf/T in range(2, far))
		for (var/obj/structure/loft/L in T)
			L.ex_act(1)
	sleep(10)
	R = compartment_at(D.centre, storey)
	wz_check(R && !R.breaches && R.turfs.len == 63, "no blast opens the den")
	// A second den fits beside it, and goes without a trace.
	var/datum/station_wizard_den/second = station_wizard_den_build()
	wz_check(second && second.centre != D.centre, "a second den takes another corner")
	var/turf/second_corner = second.tiles[1]
	qdel(second)
	wz_check(!wz_den_left(second_corner) && wz_loft_count() == pieces + 99, "a den goes without a trace")
	qdel(D)
	wz_check(!wz_den_left(corner) && wz_loft_count() == pieces, "the first den goes too")

// ---------------------------------------------------------------- the role

/proc/wz_role()
	var/pieces = wz_loft_count()
	// Someone from the crew accepts.
	var/mob/living/human/before = wz_person("Quentin Pell", HALL_X + 1, HALL_Y + 1)
	var/datum/station_threat/wizard/threat = new
	wz_check(threat.arrive(before), "the wizard arrives")
	wz_check(QDELETED(before), "the crew member's body has left")
	wz_check(antagonist_roles().len == 1, "one wizard")
	wz_role = antagonist_roles()[1]
	wz_wizard = wz_role.owner.current
	wz_first_den = wz_role.den
	var/mob/living/human/H = wz_wizard
	wz_check(istype(wz_role) && wz_role.den.holds(H) && H.loc == wz_role.den.centre, "the wizard starts in the den")
	wz_check(wizard_robed(H) && (locate(/obj/item/weapon/wizard_spellbook) in list(H.l_hand, H.r_hand)) && H.w_uniform && H.shoes && H.back, "the wizard has the robe, the hat, clothes and the book")
	wz_check(findtext(H.real_name, " the ") && H.mind.name == H.real_name, "the wizard has a wizard's name ([H.real_name])")
	wz_check(wz_role.objectives.len == 3 && istype(wz_role.objectives[3], /datum/objective/survive), "two objectives from the pool and one to stay alive")
	wz_check(!H.mind.add_antag_datum(/datum/antagonist/traitor), "a wizard is not also a traitor")
	wz_check(wz_loft_count() == pieces + 99, "one den is up")
	// The pool: thefts, killings, and stopping the reactor while one runs.
	var/mob/living/human/victim = wz_person("Medic Cole", HALL_X + 2, HALL_Y + 1)
	victim.ckey = "wzvictim"
	var/list/kinds = list()
	var/obj/structure/reactor_core/molten_salt/core = new(locate(HALL_X + 14, HALL_Y + 4, 1))
	core.power = 100
	for (var/i in 1 to 60)
		var/datum/objective/O = station_pool_objective(wz_role)
		kinds["[O.type]"] = TRUE
		if (istype(O, /datum/objective/stop_reactor))
			wz_check(!O.check_completion(), "a running reactor fails the sabotage")
			core.power = 0
			wz_check(O.check_completion(), "a stopped reactor completes it")
			core.power = 100
		qdel(O)
	wz_check(kinds["[/datum/objective/stop_reactor]"] && kinds["[/datum/objective/steal/station]"] && kinds["[/datum/objective/assassinate]"], "the pool gives thefts, killings and, with a reactor running, sabotage")
	core.power = 0
	qdel(victim)
	for (var/i in 1 to 40)
		var/datum/objective/O = station_pool_objective(wz_role)
		wz_check(!istype(O, /datum/objective/stop_reactor), "no sabotage of a reactor that never ran")
		qdel(O)
	qdel(core)

/proc/wz_book()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	var/obj/item/weapon/wizard_spellbook/B = locate() in H
	wz_check(wizard_spell_catalogue().len == 12 && wizard_good_catalogue().len == 4, "twelve spells and four goods")
	wz_check(W.points == 10, "ten points to start")
	W.learn("fireball")
	wz_check(W.points == 8 && W.spells["fireball"] && H.actions.len == 1, "learning spends points and adds a button")
	W.learn("fireball")
	var/datum/wizard_spell/S = W.spells["fireball"]
	wz_check(W.points == 6 && S.level == 2 && S.rest_time() == 60, "a second level rests a quarter less")
	W.learn("fireball")
	wz_check(findtext(W.learn("fireball"), "all there is") && W.points == 4, "three levels at most")
	W.unlearn("fireball")
	wz_check(W.points == 10 && !W.spells.len && !H.actions.len, "a refund in the den gives every point back and takes the button")
	W.points = 1
	wz_check(findtext(W.learn("blink"), "takes 2") && !W.spells.len && W.points == 1, "a spell costing more than is left is refused")
	W.points = 10
	// Goods, and giving one back unused.
	W.buy_good("scroll", H)
	var/obj/item/weapon/wizard_scroll/scroll = (locate(/obj/item/weapon/wizard_scroll) in H) || (locate(/obj/item/weapon/wizard_scroll) in H.loc)
	wz_check(scroll && W.points == 9 && ("Scroll of passage" in W.goods), "a good costs points and is handed over")
	wz_check(storey_of(scroll) == STATION_WIZARD_DEN_STOREY, "a good that does not fit in the hands lies on the den's floor")
	if (scroll.loc != H)
		H.drop_from_inventory(B)
		scroll.loft_item_lift()
		H.put_in_hands(scroll)
	scroll.uses = 1
	wz_check(findtext(W.return_good("scroll", H), "unused") && W.points == 9, "a used scroll cannot be given back")
	scroll.uses = 2
	W.return_good("scroll", H)
	wz_check(QDELETED(scroll) && W.points == 10 && !W.goods.len, "an unused good is given back for its points")
	if (B.loc != H)
		B.loft_item_lift()
		H.put_in_hands(B)
	// The pages.
	for (var/id in list(null) + wizard_spell_catalogue() + wizard_good_catalogue())
		B.page = id
		var/html = B.book_html(W)
		wz_check(findtext(html, "</html>") && (isnull(id) || findtext(html, "class='pic big'")), "the book's page [id || "title"] is written")
	fdel("book.html")
	B.turn_to(H, W, list("learn" = "teleport"))
	text2file(B.book_html(W), "book.html")
	wz_check(W.spells["teleport"] && findtext(B.note, "You learn"), "a link in the book learns a spell")
	B.turn_to(H, W, list("unlearn" = "teleport"))
	wz_check(!W.spells.len && W.points == 10, "and another forgets it")
	var/mob/living/human/other = wz_person("Cook Abel", HALL_X + 5, HALL_Y)
	wz_check(!wizard_role(other), "nobody else is a wizard")
	qdel(other)
	for (var/id in wizard_spell_catalogue())
		W.points = 10
		W.learn(id)
	wz_check(H.actions.len == 12, "every spell has a button")
	W.points = 0

/proc/wz_needs()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	var/datum/wizard_spell/blink = W.spells["blink"]
	// Blink in the den stays in the den.
	for (var/i in 1 to 8)
		wz_check(blink.cast(H) && W.den.holds(H), "a blink never leaves the den")
		wz_rest(W)
	// Out by the circle.
	var/obj/structure/wizard_circle/circle = null
	for (var/turf/T in W.den.tiles)
		circle = circle || (locate(/obj/structure/wizard_circle) in T)
	station_put(H, get_turf(circle), STATION_WIZARD_DEN_STOREY)
	wz_check(!circle.send(H, "Science") && W.den.holds(H), "nobody is sent to a room open to space")
	wz_check(circle.send(H, "Engineering") && storey_of(H) == 0 && station_cell_safe(H.loc, 0, H), "the circle puts the wizard in the named department, on a floor with air")
	W.points = 2
	wz_check(findtext(W.unlearn("smoke"), "in the den") && W.spells["smoke"], "no refunds outside the den")
	var/turf/corner = W.den.tiles[1]
	W.den.poll()
	wz_check(QDELETED(wz_first_den) && !W.den && !wz_den_left(corner), "the den goes once the wizard has left")

	station_put(H, locate(HALL_X + 4, HALL_Y + 2, 1), 0)
	// The robe and hat, the hands, the voice and the rest.
	var/obj/item/clothing/suit/wizard_robe/robe = H.wear_suit
	H.drop_from_inventory(robe)
	wz_check(!blink.cast(H) && !blink.ready_at, "without the robe a robed spell is refused")
	var/datum/wizard_spell/knock = W.spells["knock"]
	wz_check(!knock.refusal(H), "Knock needs no robe")
	H.equip_to_slot_if_possible(robe, slot_wear_suit)
	wz_check(wizard_robed(H) && !blink.refusal(H), "the robe on again, the spell works")
	var/obj/item/weapon/handcuffs/cuffs = new(H)
	H.handcuffed = cuffs
	wz_check(blink.refusal(H) && knock.refusal(H), "handcuffs stop every spell")
	H.handcuffed = null
	qdel(cuffs)
	var/obj/item/clothing/mask/muzzle/gag = new(H)
	H.wear_mask = gag
	wz_check(findtext(blink.refusal(H), "speak"), "a gag stops spells that need words")
	H.wear_mask = null
	qdel(gag)
	H.Weaken(5)
	wz_check(blink.refusal(H), "someone knocked down cannot cast")
	wz_stand(H)
	wz_check(blink.cast(H) && blink.seconds_left() == 3 && !blink.cast(H), "a spell rests after it is cast")
	wz_check(blink.button.UpdateName() == "Blink (3 s)", "the button counts the rest down")
	wz_rest(W)
	// Inside something there is no room to cast.
	var/obj/structure/closet/cabinet/C = new(locate(HALL_X + 8, HALL_Y, 1))
	H.forceMove(C)
	wz_check(blink.refusal(H), "no casting from inside a locker")
	H.forceMove(locate(HALL_X + 4, HALL_Y + 2, 1))
	qdel(C)

// ---------------------------------------------------------------- spells

/proc/wz_harm()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	station_put(H, locate(HALL_X + 1, HALL_Y + 2, 1), 0)
	var/mob/living/human/target = wz_person("Target", HALL_X + 6, HALL_Y + 2)
	var/mob/living/human/beside = wz_person("Beside", HALL_X + 6, HALL_Y + 3)
	var/mob/living/human/above = wz_person("Above", HALL_X + 6, HALL_Y + 2, 2)
	var/mob/living/human/next_door = wz_person("Next door", HALL_X + 12, HALL_Y + 2)

	// Fireball: a ball in the hand, thrown with a click.
	var/datum/wizard_spell/aimed/fireball/fire = W.spells["fireball"]
	H.drop_from_inventory(H.l_hand)
	H.drop_from_inventory(H.r_hand)
	wz_check(fire.cast(H) && fire.held && fire.held.loc == H && !fire.ready_at, "Fireball lights in the hand before it is spent")
	wz_check(!fire.cast(H) && !fire.held, "pressing the button again puts it out")
	fire.cast(H)
	var/obj/item/wizard_fire/ball = fire.held
	ball.throw_fire(target, H)
	wz_check(fire.seconds_left() == 8 && !fire.held, "the throw spends the spell")
	sleep(20)
	wz_check(target.getBurnLoss() >= 25 && target.on_fire && target.weakened, "a fireball burns and knocks down who it hits ([target.getBurnLoss()])")
	wz_check(beside.getBurnLoss() >= 12 && beside.getBurnLoss() < target.getBurnLoss(), "and burns those beside them less")
	wz_check(!above.getBurnLoss(), "a fireball burns nobody on another storey")
	wz_check(!H.getBurnLoss() && !next_door.getBurnLoss(), "nor the wizard, nor anyone through a wall")
	for (var/mob/living/human/M in list(target, beside))
		wz_stand(M)
	// Thrown at the hull it bursts against it and holes nothing.
	wz_rest(W)
	var/turf/hull = locate(HALL_X + 1, HALL_Y - 1, 1)
	fire.cast(H)
	fire.throw_at_target(H, hull)
	sleep(15)
	var/datum/compartment/R = compartment_at(H.loc, 0)
	wz_check(istype(hull, /turf/wall/sub_bulkhead/hull) && !R.breaches, "a fireball does not hole the hull")

	// Magic Missile: a star after each person in sight.
	var/datum/wizard_spell/magic_missile/stars = W.spells["magic_missile"]
	wz_stand(H)
	var/list/seen = stars.targets(H)
	wz_check((target in seen) && (beside in seen) && !(above in seen) && !(next_door in seen) && !(H in seen), "stars go after those in sight on the same storey only")
	target.adjustBurnLoss(-200)
	beside.adjustBurnLoss(-200)
	wz_check(stars.cast(H), "Magic Missile is cast")
	sleep(25)
	wz_check(target.weakened && beside.weakened && target.getBurnLoss() > 0 && !above.weakened && !next_door.weakened, "a star knocks its target down")
	wz_stand(target)
	wz_stand(beside)
	for (var/mob/living/human/M in list(target, beside))
		station_put(M, locate(HALL_X + 12, HALL_Y + (M == target ? 0 : 4), 1), 0)
	wz_rest(W)
	wz_check(!stars.cast(H) && !stars.ready_at, "with nobody in sight the stars are not spent")

	// Repulse.
	station_put(H, locate(HALL_X + 4, HALL_Y + 2, 1), 0)
	station_put(target, locate(HALL_X + 5, HALL_Y + 2, 1), 0)
	station_put(above, locate(HALL_X + 5, HALL_Y + 2, 1), 2)
	var/datum/wizard_spell/repulse/push = W.spells["repulse"]
	var/bruised = target.getBruteLoss()
	wz_check(push.cast(H), "Repulse is cast")
	sleep(12)
	wz_check(target.x == HALL_X + 9 && target.y == HALL_Y + 2 && target.weakened, "Repulse throws people to the wall and down ([target.x - HALL_X])")
	wz_check(target.getBruteLoss() == bruised, "Repulse throws each person once ([target.getBruteLoss() - bruised] brute)")
	wz_check(above.x == HALL_X + 5 && storey_of(above) == 2 && !above.weakened, "Repulse moves nobody on another storey")
	for (var/mob/living/human/M in list(target, beside, above, next_door))
		qdel(M)

/proc/wz_travel()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	// Blink: three to six steps, same storey, always a floor with air. Upstairs too.
	for (var/storey in list(0, 2))
		station_put(H, locate(HALL_X + 4, HALL_Y + 2, 1), storey)
		var/datum/wizard_spell/blink = W.spells["blink"]
		for (var/i in 1 to 15)
			var/turf/was = H.loc
			wz_check(blink.cast(H), "Blink is cast on storey [storey]")
			wz_check(storey_of(H) == storey && get_dist(was, H) >= 3 && get_dist(was, H) <= 6 && station_cell_safe(H.loc, storey, H), "a blink lands on a floor with air on its own storey ([H.x],[H.y])")
			wz_rest(W)
	// Teleport: to a named department on any deck.
	var/datum/wizard_spell/teleport/way = W.spells["teleport"]
	for (var/i in 1 to 6)
		wz_check(way.find_way(H, "Medical"), "there is a landing in Medical")
		way.effect(H)
		wz_check(storey_of(H) == 2 && station_cell_safe(H.loc, 2, H), "Teleport lands on Medical's storey, on a floor with air")
		wz_check(way.find_way(H, "Supply"), "there is a landing in Supply")
		way.effect(H)
		wz_check(storey_of(H) == 0 && H.x > HALL_X + 10 && station_cell_safe(H.loc, 0, H), "and comes back down into Supply")
	wz_check(findtext(way.words, "SUPPLY"), "the words name the department")
	wz_check(!way.find_way(H, "Science") && !way.find_way(H, "Command"), "no landing in a holed room or one that is not there")
	// Jaunt: through the wall between the rooms, never out of the hull.
	station_put(H, locate(HALL_X + 9, HALL_Y, 1), 0)
	var/datum/wizard_spell/jaunt/ghost = W.spells["jaunt"]
	wz_check(ghost.cast(H) && istype(H.loc, /obj/structure/wizard_jaunt), "Ethereal Jaunt takes the body away")
	var/obj/structure/wizard_jaunt/J = H.loc
	H.adjustBruteLoss(50)
	wz_check((H.status_flags & GODMODE) && storey_of(H) == 0, "nothing hurts someone without a body")
	for (var/i in 1 to 6)
		J.next_step = 0
		J.relaymove(H, EAST)
	wz_check(J.x == HALL_X + 15, "it drifts through the wall into the next room ([J.x - HALL_X])")
	for (var/i in 1 to 6)
		J.next_step = 0
		J.relaymove(H, EAST)
	wz_check(J.x == HALL_X + 16, "and stops in the hull ([J.x - HALL_X])")
	sleep(55)
	wz_check(QDELETED(J) && isturf(H.loc) && !(H.status_flags & GODMODE) && station_cell_safe(H.loc, 0, H) && H.x == HALL_X + 15, "the body comes back beside the wall, in air ([H.x - HALL_X])")
	wz_rest(W)
	// Upstairs it keeps to its storey.
	station_put(H, locate(HALL_X + 1, HALL_Y + 1, 1), 2)
	wz_check(ghost.cast(H) && storey_of(H) == 2, "a jaunt upstairs stays upstairs")
	J = H.loc
	for (var/i in 1 to 4)
		J.next_step = 0
		J.relaymove(H, WEST)
	wz_check(J.x >= HALL_X - 1, "and does not leave the hull there either")
	J.give_back()
	wz_check(storey_of(H) == 2 && station_cell_safe(H.loc, 2, H), "back upstairs, in air")
	wz_rest(W)
	// Pulled out of it by something else, they can be hurt again.
	wz_check(ghost.cast(H) && (H.status_flags & GODMODE), "a third jaunt")
	J = H.loc
	station_put(H, locate(HALL_X + 1, HALL_Y + 1, 1), 0)
	wz_check(isturf(H.loc) && !(H.status_flags & GODMODE) && (!H.client || H.client.eye == H), "leaving a jaunt any other way ends its protection")
	J.give_back()
	wz_rest(W)

/proc/wz_craft()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	var/obj/structure/simple_door/door = locate() in locate(HALL_X + 10, HALL_Y + 2, 1)
	station_put(H, locate(HALL_X + 8, HALL_Y + 2, 1), 0)
	// Knock.
	door.locked = TRUE
	var/obj/structure/closet/cabinet/locker = new(locate(HALL_X + 7, HALL_Y, 1))
	locker.locked = TRUE
	locker.close()
	var/obj/structure/closet/cabinet/upstairs = new(locate(HALL_X + 7, HALL_Y, 1))
	upstairs.storey_fitting_put(2)
	upstairs.close()
	var/datum/wizard_spell/knock/knock = W.spells["knock"]
	wz_check(knock.cast(H), "Knock is cast")
	sleep(15)
	wz_check(door.state && !door.locked && locker.opened, "Knock opens a locked door and a locked locker")
	wz_check(!upstairs.opened, "and nothing on another storey")
	door.Close()
	sleep(15)
	qdel(locker)
	qdel(upstairs)
	compartment_flush()
	// A door holding back a vacuum stays shut.
	var/turf/outside = locate(HALL_X + 12, HALL_Y - 1, 1)
	outside.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	var/obj/structure/simple_door/key_door/anyone/singledoor/hatch = new(outside)
	compartment_flush()
	wz_check(!knock.knock_open(locate(HALL_X + 12, HALL_Y, 1), 0) || !hatch.state, "Knock does not open a door onto open space")
	sleep(15)
	wz_check(!hatch.state && !compartment_at(locate(HALL_X + 12, HALL_Y, 1), 0).breaches, "the room beside it keeps its air")
	qdel(hatch)
	locate(HALL_X + 12, HALL_Y - 1, 1).ChangeTurf(/turf/wall/sub_bulkhead/hull, FALSE, FALSE)
	compartment_flush()

	// Smoke, on the caster's storey.
	station_put(H, locate(HALL_X + 4, HALL_Y + 2, 1), 0)
	wz_rest(W)
	var/datum/wizard_spell/smoke = W.spells["smoke"]
	wz_check(smoke.cast(H), "Smoke is cast")
	sleep(5)
	var/clouds = 0
	for (var/turf/T in range(5, H))
		for (var/obj/effect/effect/smoke/S in T)
			clouds++
	wz_check(clouds >= 3, "Smoke fills the air ([clouds])")

	// Forcewall.
	H.set_dir(EAST)
	var/datum/wizard_spell/wall = W.spells["forcewall"]
	wz_check(wall.cast(H), "Forcewall is cast")
	var/list/up = list()
	for (var/turf/T in range(3, H))
		for (var/obj/structure/wizard_force/F in T)
			up += F
	wz_check(up.len == 3, "the wall is three wide ([up.len])")
	wz_check(!station_cell_free(locate(H.x + 1, H.y, 1), 0), "nobody passes it")
	wz_check(station_cell_free(locate(H.x + 1, H.y, 1), 2), "it stands on its own storey only")
	var/obj/structure/wizard_force/F = up[1]
	F.ex_act(1)
	wz_check(!QDELETED(F), "no blast breaks it")
	sleep(205)
	wz_check(QDELETED(F) && station_cell_free(locate(H.x + 1, H.y, 1), 0), "it is gone after twenty seconds")

	// Giant's Strength.
	var/list/strength = H.stats["strength"]
	var/was = strength ? strength[1] : null
	var/filters_were = length(H.filters)
	var/datum/wizard_spell/giant/giant = W.spells["giant"]
	wz_check(giant.cast(H) && length(H.filters) == filters_were + 1, "Giant's Strength shows")
	strength = H.stats["strength"]
	H.Weaken(5)
	H.Stun(5)
	wz_check(strength[1] >= 220 && !H.weakened && !H.stunned, "a giant hits hard and is not knocked down")
	giant.wane()
	strength = H.stats["strength"]
	H.Weaken(2)
	wz_check(strength[1] == was && H.weakened && length(H.filters) == filters_were, "it wears off whole")
	wz_stand(H)

	// Recall, out of someone else's bag upstairs.
	var/datum/wizard_spell/recall/recall = W.spells["recall"]
	H.drop_from_inventory(H.l_hand)
	H.drop_from_inventory(H.r_hand)
	var/obj/item/weapon/wizard_spellbook/B = new(H.loc)
	H.put_in_active_hand(B)
	wz_check(!recall.cast(H) && !recall.ready_at && recall.marked.resolve() == B, "Recall marks what is in the hand for nothing")
	var/mob/living/human/thief = wz_person("Thief", HALL_X + 2, HALL_Y + 1, 2)
	H.drop_from_inventory(B)
	var/obj/item/weapon/storage/backpack/satchel/bag = new(thief)
	B.forceMove(bag)
	wz_check(recall.cast(H) && (B in list(H.l_hand, H.r_hand)), "Recall brings it back out of another person's bag on another deck")
	qdel(thief)
	var/obj/structure/safe/safe = new(locate(HALL_X + 2, HALL_Y + 1, 1))
	H.drop_from_inventory(B)
	B.forceMove(safe)
	safe.space = B.w_class
	recall.ready_at = 0
	wz_check(recall.cast(H) && (B in list(H.l_hand, H.r_hand)) && !safe.space, "and out of a safe, which has its room back")
	H.drop_from_inventory(B)
	qdel(safe)
	var/obj/item/weapon/gun/projectile/submachinegun/mp40/gun = new(H.loc)
	if (gun.ammo_magazine)
		qdel(gun.ammo_magazine)
	var/obj/item/ammo_magazine/clip = new(gun)
	gun.ammo_magazine = clip
	recall.marked = WEAKREF(clip)
	recall.ready_at = 0
	wz_check(recall.cast(H) && (clip in list(H.l_hand, H.r_hand)) && !gun.ammo_magazine, "a magazine brought back leaves the gun empty")
	H.drop_from_inventory(clip)
	qdel(gun)
	qdel(clip)
	wz_rest(W)

/proc/wz_disable()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	station_put(H, locate(HALL_X + 4, HALL_Y + 2, 1), 0)
	var/obj/structure/lamp/lamp_small/alwayson/lamp = new(locate(HALL_X + 5, HALL_Y + 2, 1))
	var/obj/structure/lamp/lamp_small/alwayson/upstairs = new(locate(HALL_X + 5, HALL_Y + 2, 1))
	upstairs.storey_fitting_put(2)
	var/obj/item/weapon/radio/walkietalkie/radio = new(locate(HALL_X + 6, HALL_Y + 2, 1))
	radio.receiver_on = TRUE
	radio.transmitter_on = TRUE
	var/obj/structure/machine = new /obj/structure(locate(HALL_X + 6, HALL_Y + 1, 1))
	machine.powerneeded = 1
	sleep(15)
	wz_check(lamp.on && upstairs.on && !machine.smart_power_cut(), "the lamps burn before the spell")
	var/datum/wizard_spell/dark = W.spells["disable"]
	wz_check(dark.cast(H), "Disable Technology is cast")
	sleep(15)
	wz_check(!lamp.on && machine.smart_power_cut() && !radio.receiver_on && !radio.transmitter_on, "lights, machines and radios go dark")
	wz_check(upstairs.on, "but not on another storey")
	// A second cast holds the radio longer than the first one's end.
	var/list/first = list(list(WEAKREF(radio), TRUE, TRUE))
	station_tech_restore(first)
	wz_check(!radio.receiver_on, "a radio that a later spell still holds stays off")
	for (var/key in station_tech_dark)
		station_tech_dark[key] = world.time - 1
	station_tech_restore(list(list(WEAKREF(radio), TRUE, TRUE)))
	sleep(15)
	wz_check(isnull(station_tech_dark) && lamp.on && !machine.smart_power_cut() && radio.receiver_on, "everything works again afterwards")
	qdel(lamp)
	qdel(upstairs)
	qdel(radio)
	qdel(machine)
	wz_rest(W)

/proc/wz_goods()
	var/mob/living/human/H = wz_wizard
	H.drop_from_inventory(H.l_hand)
	H.drop_from_inventory(H.r_hand)
	// Stolen goods are worth little to anyone else.
	var/mob/living/human/thief = wz_person("Thief", HALL_X + 2, HALL_Y + 1)
	var/obj/item/weapon/wizard_scroll/scroll = new(thief)
	thief.put_in_active_hand(scroll)
	scroll.attack_self(thief)
	wz_check(scroll.uses == 2 && thief.x == HALL_X + 2, "a scroll is blank to anyone else")
	thief.drop_from_inventory(scroll)
	H.put_in_active_hand(scroll)
	wz_check(scroll.read_to(H, "Medical") && storey_of(H) == 2 && scroll.uses == 1, "a scroll takes the wizard to a department")
	wz_check(!scroll.read_to(H, "Science") && scroll.uses == 1, "a reading with nowhere to go is not used up")
	wz_check(scroll.read_to(H, "Engineering") && QDELETED(scroll) && storey_of(H) == 0, "two readings and it is gone")
	// The draught.
	H.adjustBruteLoss(50)
	H.adjustBurnLoss(30)
	var/hurt = H.getBruteLoss() + H.getBurnLoss()
	var/obj/item/weapon/wizard_draught/D = new(H)
	D.drink(H)
	wz_check(hurt > 60 && H.getBruteLoss() + H.getBurnLoss() < 5 && QDELETED(D), "the draught heals ([hurt] to [H.getBruteLoss() + H.getBurnLoss()])")
	qdel(thief)

/proc/wz_end()
	var/datum/antagonist/wizard/W = wz_role
	var/mob/living/human/H = wz_wizard
	W.goods += "Mending draught"
	var/report = W.roundend_report()
	wz_check(findtext(report, "Fireball") && findtext(report, "Mending draught") && findtext(report, "survived"), "the report names the spells, the goods and how they ended")
	wz_check(findtext(W.admin_panel_data(), "Blink"), "the admin panel shows the spells")
	// Another body: the buttons go along.
	var/mob/living/human/fresh = wz_person("Fresh", HALL_X + 3, HALL_Y + 3)
	W.on_body_transfer(H, fresh)
	wz_check(!H.actions.len && fresh.actions.len == 12, "the spells follow the wizard to another body")
	W.on_body_transfer(fresh, H)
	// A den that is overstayed puts them out by itself.
	var/datum/station_wizard_den/D = station_wizard_den_build()
	W.den = D
	D.welcome(H)
	var/turf/corner = D.tiles[1]
	D.opened_at = world.time - 9 MINUTES
	D.poll()
	wz_check(D.warned && D.holds(H), "the den warns at eight minutes")
	D.opened_at = world.time - 11 MINUTES
	D.poll()
	wz_check(QDELETED(D) && !W.den && !wz_den_left(corner) && station_cell_safe(H.loc, storey_of(H), H), "at ten it puts the wizard aboard and goes")
	// Dead: the role stays for the report, the shift goes on.
	H.death()
	wz_check(findtext(W.roundend_report(), "died") && findtext(W.roundend_report(), "failed"), "a dead wizard failed")
	var/datum/mind/M = H.mind
	W.on_removal()
	wz_check(!M.is_antagonist() && !H.actions.len, "taking the role away takes the buttons")
	// Not on the Extended station.
	map = new /obj/map_metadata/wizard_fixture_extended
	map.ID = MAP_STATION_EXTENDED
	var/datum/station_threat/wizard/threat = new
	wz_check(!threat.can_run(20) && !M.add_antag_datum(/datum/antagonist/wizard), "no wizard on the Extended station")

/obj/map_metadata/wizard_fixture_extended
	parent_type = /obj/map_metadata/station_crew/extended

/obj/map_metadata/wizard_fixture_extended/New()
	return

/mob/living/human/wizard_tester/ssd_check()
	return FALSE
