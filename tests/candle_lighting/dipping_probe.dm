// Native probe for the timed rope-on-glass candle recipes.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/candle_lighting/dipping_probe.dm 180
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/dip_probe/New()
	return
/mob/living/human/dip_fixture/New()
	return
/mob/living/human/dip_fixture/update_icons()
	return
var/dip_failures = 0
var/dip_runtime_error = FALSE
/proc/dip_check(condition, label)
	if (!condition)
		dip_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	dip_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/dip_probe
		initialize_chemical_reactions()
		dip_checks()
	catch(var/exception/e)
		dip_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = dip_failures, "runtime_error" = dip_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/dip_checks()
	dip_case("lard at a placed vessel", "lard", 1, null, "/obj/item/weapon/flame/candle/lard")
	dip_case("lard from a vessel in nearby storage", "lard", 2, "bag", "/obj/item/weapon/flame/candle/lard")
	dip_case("tallow from an off-hand vessel", "fat_oil", 2, "held", "/obj/item/weapon/flame/candle/lard/tallow")
	dip_case("initially closed", "lard", 2, "closed")
	dip_case("lid closed during dipping", "fat_oil", 2, "lid")
	dip_case("only four lard left at completion", "lard", 2, "drain")
	dip_case("only four tallow left at completion", "fat_oil", 2, "drain")
	dip_case("vessel removed during dipping", "lard", 2, "vessel")
	dip_case("vessel's bag removed during dipping", "lard", 2, "bag_move")
	dip_case("wick put down during dipping", "lard", 2, "wick")
	dip_case("player walks away", "lard", 2, "walk")
	dip_shared_vessel()

/proc/dip_case(label, fat, wicks, change, output)
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/dip_fixture/user = new(site)
	var/obj/item/stack/material/rope/wick = new(user, wicks, FALSE)
	var/obj/item/weapon/reagent_containers/glass/beaker/vessel = new(locate(4, 5, 1))
	var/obj/item/weapon/storage/backpack/bag
	if (change == "bag" || change == "bag_move")
		bag = new(vessel.loc)
		vessel.forceMove(bag)
	user.a_intent = I_HELP
	user.hand = TRUE
	user.l_hand = wick
	vessel.reagents.add_reagent(fat, 5)
	if (change == "held")
		vessel.forceMove(user)
		user.r_hand = vessel
		vessel.reagents.add_reagent("lard", 5)
	if (change == "closed")
		vessel.flags &= ~OPENCONTAINER
	if (change in list("lid", "drain", "vessel", "bag_move", "wick", "walk"))
		spawn(10)
			switch (change)
				if ("lid")
					vessel.attack_self(user)
				if ("drain")
					vessel.reagents.remove_reagent(fat, 1)
				if ("vessel")
					vessel.forceMove(locate(9, 4, 1))
				if ("bag_move")
					bag.forceMove(locate(9, 4, 1))
				if ("wick")
					user.drop_from_inventory(wick)
				if ("walk")
					user.forceMove(locate(2, 4, 1))
	vessel.attackby(wick, user)
	var/obj/item/weapon/flame/candle/lard/candle = locate() in site
	var/amount_left = vessel.reagents.get_reagent_amount(fat)
	if (output)
		dip_check(candle && "[candle.type]" == output && amount_left == 0 && (wicks == 1 ? QDELETED(wick) : wick.amount == wicks - 1), label)
		if (change == "held")
			dip_check(vessel.reagents.get_reagent_amount("lard") == 5, "tallow remains the preferred input in a mixed vessel")
	else
		dip_check(!candle && !QDELETED(wick) && wick.amount == wicks && amount_left == (change == "drain" ? 4 : 5), label)
	if (candle)
		qdel(candle)
	qdel(vessel)
	if (bag)
		qdel(bag)
	qdel(user)

/proc/dip_shared_vessel()
	var/turf/left = locate(4, 4, 1)
	var/turf/right = locate(6, 4, 1)
	var/obj/item/weapon/reagent_containers/glass/beaker/vessel = new(locate(5, 4, 1))
	var/mob/living/human/dip_fixture/first = new(left)
	var/mob/living/human/dip_fixture/second = new(right)
	var/obj/item/stack/material/rope/first_wick = new(first, 2, FALSE)
	var/obj/item/stack/material/rope/second_wick = new(second, 2, FALSE)
	first.hand = TRUE
	first.l_hand = first_wick
	second.hand = TRUE
	second.l_hand = second_wick
	vessel.reagents.add_reagent("lard", 5)
	spawn(0)
		vessel.attackby(first_wick, first)
	sleep(2)
	vessel.attackby(second_wick, second)
	dip_check((locate(/obj/item/weapon/flame/candle/lard) in left) && !(locate(/obj/item/weapon/flame/candle/lard) in right) && first_wick.amount == 1 && second_wick.amount == 2 && !vessel.reagents.get_reagent_amount("lard"), "one dose pays for exactly one of two overlapping dips")
