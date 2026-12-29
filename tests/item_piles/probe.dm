// Headless probe for item piles and loose piles (code/game/objects/items/item_piles.dm),
// roofing piles (code/game/objects/roof_stuff.dm) and brick piles (clay_items.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/item_piles/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 20
	maxy = 20
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/pile_failures = 0
var/pile_runtime_error = FALSE
/proc/pile_check(condition, label)
	if (!condition)
		pile_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pile_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		pile_collapse_checks()
		pile_distinct_hitbox_checks()
		pile_deleted_top_checks()
		pile_count_checks()
		roofing_pile_checks()
		brick_pile_checks()
		loose_pile_storey_checks()
		loose_pile_airship_checks()
	catch(var/exception/e)
		pile_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pile_failures, "runtime_error" = pile_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pile_clickable(turf/T, path)
	. = 0
	for (var/obj/item/I in T)
		if (istype(I, path) && I.mouse_opacity && !QDELETED(I))
			.++

/proc/pile_collapse_checks()
	var/turf/T = locate(5, 5, 1)
	var/list/made = list()
	for (var/i in 1 to 70)
		made += new /obj/item/weapon/roofbuilder/clay/black(T)
	for (var/i in 1 to 3)
		new /obj/item/weapon/clay/roofing/black(T)
	var/obj/item/weapon/clay/roofing/black/kept_hidden = new(T)
	kept_hidden.mouse_opacity = 0 // hidden by its own code (a rack, a flood)
	item_pile_flush()
	pile_check(pile_clickable(T, /obj/item/weapon/roofbuilder/clay/black) == 1, "70 identical roofing on a tile: one menu entry")
	pile_check(pile_clickable(T, /obj/item/weapon/clay/roofing/black) == 1, "a different item keeps its own single entry")
	pile_check(!kept_hidden.mouse_opacity && !kept_hidden.pile_hidden, "an item hidden by other code is left alone")
	var/obj/item/top = made[made.len]
	pile_check(top.mouse_opacity && !top.pile_hidden, "the last (top-drawn) item is the clickable one")

	var/turf/T2 = locate(6, 5, 1)
	top.forceMove(T2)
	pile_check(top.mouse_opacity == 1, "an item leaving the pile is clickable at once")
	item_pile_flush()
	pile_check(pile_clickable(T, /obj/item/weapon/roofbuilder/clay/black) == 1, "the next item becomes clickable when the top leaves")
	pile_check(pile_clickable(T2, /obj/item/weapon/roofbuilder/clay/black) == 1, "the moved item is clickable on its new tile")

	var/obj/item/next = null
	for (var/obj/item/weapon/roofbuilder/clay/black/R in T)
		if (R.mouse_opacity)
			next = R
	var/obj/holder = new /obj(locate(1, 1, 1))
	next.persistence_set_loc(holder)
	pile_check(next.mouse_opacity == 1 && !next.pile_hidden, "a raw move into a holder reveals the item")
	item_pile_flush()
	pile_check(pile_clickable(T, /obj/item/weapon/roofbuilder/clay/black) == 1, "a raw move off the tile still reveals the next item")

	var/obj/item/hidden = null
	for (var/obj/item/weapon/roofbuilder/clay/black/R in T)
		if (R.pile_hidden)
			hidden = R
			break
	hidden.pickup(null)
	pile_check(hidden.mouse_opacity == 1, "picking up an item always makes it clickable")

	// Different names are different menu entries (roofing piles show counts).
	var/turf/T3 = locate(8, 5, 1)
	var/obj/item/weapon/roofbuilder/clay/black/A = new(T3)
	var/obj/item/weapon/roofbuilder/clay/black/B = new(T3)
	B.amount = 4
	B.loose_pile_update()
	item_pile_flush()
	pile_check(A.mouse_opacity && B.mouse_opacity, "items with different names are not collapsed together")

/// Returns TRUE when item I is hidden with no clickable item on its tile.
/proc/pile_stuck(turf/T)
	for (var/obj/item/I in T)
		if (I.mouse_opacity && !QDELETED(I))
			return FALSE
	return !!(locate(/obj/item) in T)

// A deleted item leaves its tile without Exited(), so the identical ones under
// it stayed hidden: drawn, but out of reach of clicks and the right-click menu.
/proc/pile_deleted_top_checks()
	var/turf/T = locate(3, 9, 1)
	var/list/roofs = list()
	for (var/i in 1 to 18)
		roofs += new /obj/item/weapon/roofbuilder(T)
	item_pile_flush()
	pile_check(pile_clickable(T, /obj/item/weapon/roofbuilder) == 1, "18 wood roof builders show one clickable item")
	qdel(roofs[18])
	item_pile_flush()
	pile_check(pile_clickable(T, /obj/item/weapon/roofbuilder) == 1, "deleting the top roof builder leaves the other 17 clickable")

	// Gathering fills the held pile with the top item and stops there.
	var/turf/T2 = locate(4, 9, 1)
	var/obj/item/weapon/roofbuilder/held = new(locate(1, 1, 1))
	held.amount = held.loose_pile_max - 1
	held.loose_pile_update()
	var/obj/item/weapon/roofbuilder/top
	for (var/i in 1 to 5)
		top = new(T2)
	item_pile_flush()
	top.loose_pile_gather(held, null)
	item_pile_flush()
	pile_check(QDELETED(top) && held.amount == held.loose_pile_max && pile_clickable(T2, /obj/item/weapon/roofbuilder) == 1, "a held pile filled by the top roof builder leaves the rest clickable")

	// Clicking stack after stack with one in hand, as players do.
	var/turf/T3 = locate(5, 9, 1)
	var/obj/item/stack/rods/in_hand = new(locate(2, 1, 1), 1, FALSE)
	for (var/i in 1 to 6)
		new /obj/item/stack/rods(T3, 3, FALSE)
	item_pile_flush()
	var/clicks = 0
	var/stuck = FALSE
	while (clicks < 6)
		var/obj/item/stack/rods/next = null
		for (var/obj/item/stack/rods/R in T3)
			if (R.mouse_opacity && !QDELETED(R))
				next = R
		if (!next)
			break
		next.merge(in_hand)
		clicks++
		item_pile_flush()
		stuck = stuck || pile_stuck(T3)
	pile_check(clicks == 6 && !stuck && in_hand.amount == 19, "six stacks merge into the held one, one click after another")

	var/turf/T4 = locate(6, 9, 1)
	for (var/i in 1 to 3)
		new /obj/item/weapon/roofbuilder(T4)
	item_pile_flush()
	for (var/obj/item/weapon/roofbuilder/R in T4)
		R.pile_hide()
	var/obj/item/weapon/roofbuilder/dropped = new(locate(1, 1, 1))
	item_pile_flush()
	dropped.forceMove(T4)
	item_pile_flush()
	qdel(dropped)
	item_pile_flush()
	pile_check(pile_clickable(T4, /obj/item/weapon/roofbuilder) == 1, "dropping an item on a stuck pile frees it, and taking that item away keeps it free")

	// A save read after New() marked the tile can bring back a pile without a top.
	for (var/obj/item/weapon/roofbuilder/R in T4)
		R.pile_hide()
		R.after_load()
	item_pile_flush()
	pile_check(pile_clickable(T4, /obj/item/weapon/roofbuilder) == 1, "a pile saved with every item hidden is clickable once loaded")

	// A tray sweeps up what lies on the tile and puts it down again.
	var/turf/T5 = locate(8, 9, 1)
	for (var/i in 1 to 3)
		new /obj/item/weapon/reagent_containers/food/snacks/rawcutlet(T5)
	for (var/obj/item/I in T5)
		I.pixel_x = 0
		I.pixel_y = 0
	item_pile_flush()
	var/obj/item/weapon/tray/tray = new(T5)
	item_pile_flush()
	tray.pickup(null)
	var/swept = length(tray.carrying)
	item_pile_flush()
	tray.dropped(null)
	item_pile_flush()
	pile_check(swept > 0 && !length(tray.carrying) && pile_clickable(T5, /obj/item/weapon/reagent_containers/food/snacks/rawcutlet) > 0, "food put down from a tray is clickable")

// The loot in the player report uses scattered snack offsets. Set the
// positions explicitly so the failure is deterministic.
/proc/pile_distinct_hitbox_checks()
	var/turf/T = locate(12, 4, 1)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/left = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/copy = new(T)
	var/obj/item/weapon/reagent_containers/food/snacks/rawcutlet/right = new(T)
	left.pixel_x = -6
	copy.pixel_x = -6
	right.pixel_x = 6
	left.pixel_y = 0
	copy.pixel_y = 0
	right.pixel_y = 0
	item_pile_flush()
	pile_check(!left.mouse_opacity && copy.mouse_opacity && right.mouse_opacity, "two offset cutlets stay clickable; an exact duplicate still groups")
	item_pile_refresh(T)
	pile_check(!left.mouse_opacity && copy.mouse_opacity && right.mouse_opacity, "rechecking a hidden duplicate keeps the same representatives")

	// Equal position isn't sufficient: hitboxes can differ due to direction,
	// transform, appearance overlays, plane or mouse mask.
	copy.transform = matrix(1, 0, 0, 0, 0.5, 0)
	item_pile_refresh(T)
	pile_check(left.mouse_opacity && copy.mouse_opacity, "differing transforms preserve hitboxes even with equal offsets")
	copy.transform = left.transform
	copy.mouse_opacity = 2
	item_pile_refresh(T)
	pile_check(left.mouse_opacity == 1 && copy.mouse_opacity == 2, "different native mouse masks remain intact")

	copy.mouse_opacity = left.mouse_opacity
	item_pile_refresh(T)
	pile_check(left.pile_hidden, "a matching appearance groups again")
	left.persistence_set_loc(locate(13, 4, 1))
	pile_check(left.mouse_opacity && !left.pile_hidden, "raw turf-to-turf move restores clickability before delayed regroup")

/proc/roofing_pile_checks()
	var/turf/T = locate(12, 12, 1)
	var/obj/item/weapon/roofbuilder/clay/black/A = new(T)
	var/obj/item/weapon/roofbuilder/clay/black/B = new(T)
	pile_check(A.loose_pile_add(B) == 1 && A.amount == 2 && QDELETED(B), "roofing joins a pile of the same roofing")
	pile_check(A.name == "black clay roofing (2)", "a pile shows its count in its name")
	var/obj/item/weapon/roofbuilder/clay/blue/C = new(T)
	pile_check(!A.loose_pile_add(C) && C.amount == 1, "different roofing does not pile")
	A.amount = A.loose_pile_max
	var/obj/item/weapon/roofbuilder/clay/black/D = new(T)
	pile_check(!A.loose_pile_add(D) && !QDELETED(D), "a full pile takes no more")
	A.amount = 2
	A.done = TRUE
	A.use_one_roofing(null)
	pile_check(A.amount == 1 && !A.done && A.name == "black clay roofing", "building uses one roofing and leaves the rest usable")
	A.use_one_roofing(null)
	pile_check(QDELETED(A), "the last roofing is used up")

	var/turf/T2 = locate(14, 12, 1)
	var/obj/item/weapon/roofbuilder/clay/black/E = new(T2)
	var/obj/item/weapon/roofbuilder/clay/black/F = new(T2)
	F.loose_pile_join_here()
	pile_check(QDELETED(F) && E.amount == 2, "roofing dropped on a pile joins it")

	var/obj/kiln = new /obj(locate(16, 12, 1))
	var/obj/item/weapon/clay/roofing/black/U1 = new(null)
	var/obj/item/weapon/clay/roofing/black/U2 = new(null)
	var/obj/item/weapon/roofbuilder/R1 = U1.fired_result(kiln)
	var/obj/item/weapon/roofbuilder/R2 = U2.fired_result(kiln)
	var/n = 0
	for (var/obj/item/weapon/roofbuilder/R in kiln)
		n++
	pile_check(R1 == R2 && n == 1 && R1.amount == 2, "fired roof tiles pile up in the kiln")


/proc/brick_pile_count(atom/where, path)
	. = 0
	for (var/obj/item/I in where)
		if (I.type == path && !QDELETED(I))
			. += I.amount

/proc/brick_pile_checks()
	var/turf/T = locate(4, 16, 1)
	var/obj/item/weapon/clay/advclaybricks/fired/A = new(T)
	var/obj/item/weapon/clay/advclaybricks/fired/B = new(T)
	pile_check(A.loose_pile_add(B) == 1 && A.amount == 2 && QDELETED(B) && A.name == "bricks (2)", "fired bricks pile up and show the count")
	var/obj/item/weapon/clay/advclaybricks/fired/cement/C = new(T)
	pile_check(!A.loose_pile_add(C) && C.amount == 1, "cement bricks and bricks stay apart")
	var/obj/item/weapon/clay/advclaybricks/U = new(T)
	pile_check(!A.loose_pile_add(U), "unfired and fired bricks stay apart")
	pile_check(A.loose_pile_use(1) == 1 && A.amount == 1 && A.name == "bricks", "building uses one brick from the pile")
	pile_check(A.loose_pile_use(1) == 1 && QDELETED(A), "the last brick is used up")

	// The brick bench and crates put out one pile, not separate bricks.
	var/turf/T2 = locate(6, 16, 1)
	var/obj/item/weapon/clay/claybricks/P = loose_pile_spawn(/obj/item/weapon/clay/claybricks, T2, 30)
	var/piles = 0
	for (var/obj/item/weapon/clay/claybricks/X in T2)
		piles++
	pile_check(istype(P) && piles == 2 && brick_pile_count(T2, /obj/item/weapon/clay/claybricks) == 30, "30 unfired clay blocks make two piles (25 + 5)")
	var/obj/item/weapon/barrier/D = loose_pile_spawn(/obj/item/weapon/barrier, T2, 3)
	var/dirt = 0
	for (var/obj/item/weapon/barrier/X in T2)
		dirt++
	pile_check(istype(D) && dirt == 3 && D.amount == 1, "items that do not pile still come out one by one")

	// Kiln: a pile of unfired bricks fires into one pile; clay blocks yield two each.
	var/obj/kiln = new /obj(locate(8, 16, 1))
	var/obj/item/weapon/clay/advclaybricks/UB = new(null)
	UB.amount = 5
	UB.loose_pile_update()
	var/obj/item/weapon/clay/advclaybricks/fired/FB = UB.fired_result(kiln)
	pile_check(istype(FB) && FB.amount == 5 && FB.loc == kiln, "five unfired bricks fire into a pile of five")
	var/obj/item/weapon/clay/claybricks/UC = new(null)
	UC.amount = 4
	UC.loose_pile_update()
	UC.fired_result(kiln)
	pile_check(brick_pile_count(kiln, /obj/item/weapon/clay/claybricks/fired) == 8, "four clay blocks fire into eight, as before")
	var/obj/item/weapon/clay/roofing/black/UR = new(null)
	UR.amount = 3
	UR.loose_pile_update()
	var/obj/item/weapon/roofbuilder/RR = UR.fired_result(kiln)
	pile_check(istype(RR) && RR.amount == 3, "a pile of unfired roof tiles fires into one roofing pile")

	// Dropping onto a pile joins it; a full pile refuses more.
	var/turf/T3 = locate(10, 16, 1)
	var/obj/item/weapon/clay/advclaybricks/fired/cement/E = new(T3)
	var/obj/item/weapon/clay/advclaybricks/fired/cement/F = new(T3)
	F.loose_pile_join_here()
	pile_check(QDELETED(F) && E.amount == 2, "a cement brick dropped on a pile joins it")
	E.amount = E.loose_pile_max
	var/obj/item/weapon/clay/advclaybricks/fired/cement/G = new(T3)
	G.loose_pile_join_here()
	pile_check(!QDELETED(G) && G.amount == 1, "a full pile takes no more")

	// Repairs and builds take several pieces from one pile.
	var/turf/T4 = locate(12, 16, 1)
	var/obj/item/weapon/clay/advclaybricks/fired/R = new(T4)
	R.amount = 10
	R.loose_pile_update()
	var/used = R.loose_pile_use(2)
	pile_check(used == 2 && R.amount == 8, "a repair takes only the bricks it needs")

/proc/loose_pile_storey_checks()
	var/turf/T = locate(16, 16, 1)
	var/obj/item/weapon/clay/advclaybricks/fired/ground = new(T)
	var/obj/item/weapon/clay/advclaybricks/fired/upper = new(T)
	upper.loft_item_put_up(1)
	upper.loose_pile_join_here()
	pile_check(!QDELETED(upper) && ground.amount == 1, "a loft brick cannot merge into the pile under it")

	var/obj/item/weapon/clay/advclaybricks/fired/loft_mate = new(T)
	loft_mate.loft_item_put_up(1)
	loft_mate.loose_pile_join_here()
	pile_check(QDELETED(loft_mate) && !QDELETED(upper) && upper.amount == 2 && ground.amount == 1, "bricks on that loft still combine")

	var/obj/item/weapon/clay/advclaybricks/fired/ground_mate = new(T)
	ground_mate.loose_pile_join_here()
	pile_check(QDELETED(ground_mate) && ground.amount == 2 && !QDELETED(upper) && upper.amount == 2, "the ground pile still collects ground pieces")

/proc/loose_pile_airship_checks()
	var/turf/T = locate(16, 17, 1)
	var/datum/craft_body/built/air/B = new
	B.z = T.z
	B.px = T.x
	B.py = T.y
	B.set_offsets(list(list(0, 0)))
	B.sky = TRUE
	var/datum/craft/air/airship = new(B)
	var/obj/structure/loft/floor = new(T)
	var/mob/living/human/pile_reader/H = new(T)
	H.loft_floor = floor
	aloft_mark(H, airship)
	var/obj/item/weapon/clay/advclaybricks/fired/main_deck = new(T)
	var/obj/item/weapon/clay/advclaybricks/fired/upper_deck = new(T)
	var/obj/item/weapon/clay/advclaybricks/fired/held = new(H)
	upper_deck.loft_item_put_up(1)
	aloft_mark(main_deck, airship)
	aloft_mark(upper_deck, airship)
	pile_check(storey_of(main_deck) == AIRCRAFT_SKY_STOREY && storey_of(upper_deck) == AIRCRAFT_SKY_STOREY && storey_of_own(upper_deck) == 1, "both brick piles are aboard the same flying airship")
	pile_check(!main_deck.loose_pile_can_join(upper_deck), "the airborne decks keep separate ground piles")
	pile_check(held.loose_pile_can_join(upper_deck) && !held.loose_pile_can_join(main_deck), "a held pile can join only bricks on the holder's airborne deck")
	aloft_unmark(H)
	aloft_unmark(main_deck)
	aloft_unmark(upper_deck)
	B.sky = FALSE
	qdel(airship)

/mob/living/human/pile_reader/New()
	return

/proc/pile_count_checks()
	var/turf/site = locate(9, 5, 1)
	var/mob/living/human/pile_reader/H = new(site)
	H.name = "Reader"
	H.real_name = H.name
	var/datum/agent_character/reader = new
	reader.body = H
	agent_characters[H] = reader
	var/path = /obj/item/weapon/reagent_containers/food/snacks/rawcutlet
	var/obj/item/rep
	var/list/four = list()
	for (var/n = 1 to 4)
		rep = new path(site)
		rep.pixel_x = 0
		rep.pixel_y = 0
		four += rep
	item_pile_refresh(site)
	pile_check(!istype(rep, /obj/item/stack) && !rep.loose_pile_max && rep.heap_count == 1 && length(four) == 4, "four raw cutlets are four ordinary food objects")
	pile_check(pile_clickable(site, path) == 1 && rep.mouse_opacity, "four matching cutlets still have one native menu target")
	reader.messages = list()
	H.examinate(rep)
	var/seen = FALSE
	for (var/list/entry in reader.messages)
		world.log << "Examine: [entry["text"]]"
		if (findtext(entry["text"], "4 items"))
			seen = TRUE
	pile_check(seen, "Examine reports all four members of the native group")
	var/count_text = item_pile_count_text(H, site, rep)
	pile_check(count_text == "4 items", "right-click label counts four members")
	var/image/shown = item_pile_named_image(rep, count_text)
	pile_check(shown.loc == rep && shown.override && shown.name == "raw cutlet (4 items)" && shown.mouse_opacity == rep.mouse_opacity && shown.icon == rep.icon && shown.icon_state == rep.icon_state && rep.name == "raw cutlet", "Dream Seeker override has a counted name, the original target and its unchanged hit mask and icon")
	var/list/disguised = list()
	disguised[four[1]] = TRUE
	pile_check(item_pile_count_text(H, site, rep, overridden = disguised) == "3 items", "an individually overridden member is excluded from the visible group")
	disguised[rep] = TRUE
	pile_check(!item_pile_count_text(H, site, rep, overridden = disguised), "a masked representative supplies no count")
	var/obj/item/one = four[1]
	one.forceMove(H)
	pile_check(item_pile_count_text(H, site, rep) == "3 items", "a pickup is excluded immediately before the regroup")
	item_pile_refresh(site)
	pile_check(item_pile_count_text(H, site, rep) == "3 items" && !item_pile_count_text(H, site, one), "the remaining pile shows three; the held item shows no group")
	var/obj/item/offset = new path(site)
	offset.pixel_x = 8
	offset.pixel_y = 0
	var/obj/item/hidden = new path(site)
	hidden.pixel_x = 0
	hidden.pixel_y = 0
	hidden.mouse_opacity = 0
	var/obj/item/invisible = new path(site)
	invisible.invisibility = H.see_invisible + 1
	var/obj/item/renamed = new path(site)
	renamed.name = "salted sample"
	var/obj/item/bagged = new path(renamed)
	var/obj/item/weapon/reagent_containers/food/snacks/cutlet/cooked = new(site)
	cooked.name = rep.name
	item_pile_refresh(site)
	pile_check(item_pile_count_text(H, site, rep) == "3 items" && !item_pile_count_text(H, site, offset) && !item_pile_count_text(H, site, cooked) && !item_pile_count_text(H, site, renamed), "mixed tile keeps offset, cooked and renamed food distinct")
	pile_check(!item_pile_count_text(H, site, hidden) && !item_pile_count_text(H, site, bagged) && !item_pile_count_text(H, site, invisible), "naturally hidden, nested and invisible items supply no count")
	var/list/options = item_pile_options(H, site)
	pile_check(options.len == 6 && options.Find("1. raw cutlet") && offset.mouse_opacity && cooked.mouse_opacity, "individual selection still offers six visible objects on the mixed tile")
	var/mob/living/human/pile_reader/distant = new(locate(2, 2, 1))
	pile_check(!item_pile_count_text(distant, site, rep), "out-of-reach groups supply no count")
	for (var/i = 2 to 3)
		var/obj/item/other = four[i]
		other.forceMove(H)
	item_pile_refresh(site)
	pile_check(!item_pile_count_text(H, site, rep) && rep.mouse_opacity, "the final singleton keeps the ordinary name and hitbox")
	var/obj/item/stack/rods/R = new(site, 4, FALSE)
	item_pile_refresh(site)
	pile_check(item_pile_count_text(H, site, R) == "4 units", "a real four-unit stack reports its stored amount")
