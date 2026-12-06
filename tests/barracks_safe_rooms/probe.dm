// Native probe for the Barracks safe rooms (code/modules/tdm_barracks/barracks_safe_rooms.dm
// and barracks_safe_room_trade.dm): loads the real Barracks map, then claims,
// fills, unloads and reclaims rooms, and checks party entry, owner-only
// storage, no fighting, record leases, the owner-left unload and a trade.
// Run: CIV13_BARRACKS_MAP="$PWD/maps/special/tdm_barracks.dmm" python3 tests/ecology_spawning/run_linux.py . tests/barracks_safe_rooms/probe.dm 600
/world
	hub = ""
	hub_password = ""
	maxx = 100
	maxy = 80
	maxz = 3
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/safe_room_probe
	ID = MAP_TDM_BARRACKS
/obj/map_metadata/safe_room_probe/New()
	return
var/srp_failures = 0
var/srp_runtime_errors = 0
/proc/srp_check(condition, label)
	if (!condition)
		srp_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	srp_runtime_errors++
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/safe_room_probe
		Master.start_timer_loop()
		srp_checks()
	catch(var/exception/e)
		srp_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = srp_failures, "runtime_error" = srp_runtime_errors > 0, "runtime_errors" = srp_runtime_errors, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// Probe bodies have no client: a body flagged here counts as a player inside.
/mob/var/tmp/srp_present = FALSE
/datum/barracks_safe_room/counts_as_player(mob/M)
	return M.srp_present || ..()

/proc/srp_human(turf/T, name)
	var/mob/living/human/H = new /mob/living/human(T)
	H.ckey = name
	H.name = name
	return H

/proc/srp_record(owner)
	var/path = barracks_safe_rooms.store.path_for(owner)
	return fexists(path) ? json_decode(file2text(path)) : null

// Lays every tile of the Barracks map (column blocks, as build_map.py writes them).
/proc/srp_load_map(dmm_text)
	var/list/models = list()
	var/regex/line = regex(@{"^"(\w+)" = \((.*)\)$"}, "gm")
	while (line.Find(dmm_text))
		models[line.group[1]] = line.group[2]
		for (var/atom_model in barracks_reset_split(line.group[2]))
			var/area_path = text2path(atom_model)
			if (ispath(area_path, /area) && !locate(area_path))
				new area_path
	var/dmm_suite/suite = new
	var/head = "\n("
	var/open = ") = {\"\n"
	var/pos = 1
	while ((pos = findtext(dmm_text, head, pos)))
		var/open_at = findtext(dmm_text, open, pos)
		var/body_at = open_at + length(open)
		var/body_end = open_at ? findtext(dmm_text, "\n\"}", body_at) : 0
		if (!body_end)
			break
		var/list/coords = splittext(copytext(dmm_text, pos + length(head), open_at), ",")
		pos = body_end
		var/x = text2num(coords[1])
		var/z = text2num(coords[3])
		var/list/rows = splittext(copytext(dmm_text, body_at, body_end), "\n")
		for (var/row_index = 1 to rows.len)
			suite.parse_grid(models[rows[row_index]], x, rows.len - row_index + 1, z)
		sleep(-1)

/proc/srp_checks()
	var/path = world.GetConfig("env", "CIV13_BARRACKS_MAP")
	srp_check(path && fexists(path), "the Barracks map is readable at [path]")
	if (!path || !fexists(path))
		return
	srp_load_map(replacetext(file2text(path), ascii2text(13), ""))
	sleep(5)
	var/datum/barracks_safe_rooms/S = barracks_safe_room_registry()
	S.store.dir = "probe_safe_rooms/"
	var/complete = 0
	for (var/datum/barracks_safe_room/R in S.rooms)
		if (R.corner && R.panel && istype(get_area(R.corner), /area/caribbean/barracks/safe_room) && istype(get_area(R.exit_turf()), /area/caribbean/barracks/safe_room/corridor))
			complete++
	srp_check(S.rooms.len == 26 && complete == 26, "26 rooms, each with a floor, a panel and a corridor exit ([complete] of [S.rooms.len])")
	var/datum/barracks_safe_room/R1 = S.room_by_id(1)
	var/datum/barracks_safe_room/R5 = S.room_by_id(5)
	var/datum/barracks_safe_room/R6 = S.room_by_id(6)
	var/racks = 0
	for (var/turf/T in R1.turfs())
		for (var/obj/structure/table/rack/rack in T)
			racks++
	srp_check(racks == 1, "a room holds its rack ([racks])")

	var/mob/living/human/A = srp_human(R1.exit_turf(), "ownerone")
	var/mob/living/human/B = srp_human(R1.exit_turf(), "guesttwo")
	var/mob/living/human/C = srp_human(R1.exit_turf(), "strangerthree")
	sleep(2)
	srp_check(A.ckey == "ownerone", "probe bodies carry a ckey ([A.ckey])")

	// Doors stay locked until a claim has loaded.
	srp_check(R1.door && R1.door.room_id == 1, "each room has its door")
	srp_check(R1.door && R1.door.door_hand_locked(A), "an unclaimed room's door is locked")

	// Claim, fill, unload.
	srp_check(S.claim(A, R1) && R1.owner == "ownerone" && S.room_of("ownerone") == R1, "a player claims a free room")
	srp_check(R1.ready && !R1.door.door_hand_locked(A), "the door opens for the owner once the room has loaded")
	srp_check(R1.door.door_hand_locked(C), "the door stays locked to a stranger")
	srp_check(!S.claim(B, R1), "a taken room cannot be claimed")
	srp_check(!S.claim(A, R6) && !R6.owner, "a player holds one room at a time")
	var/list/lease = srp_record("ownerone")?["lease"]
	srp_check(islist(lease) && lease["origin"] == S.store.origin, "a loaded room's record is leased by this world")
	var/turf/spot = locate(R1.corner.x + 2, R1.corner.y + 1, R1.corner.z)
	new /obj/item/weapon/gun/projectile/pistol/m9beretta(spot)
	new /obj/item/clothing/shoes/jackboots(R1.corner)
	new /obj/item/weapon/pen(R1.corner)
	srp_check(R1.stored_items().len == 3, "things dropped in the room are its storage")
	srp_check(barracks_safe_room_loaded_at(spot), "the Barracks reset leaves a loaded room alone")
	A.forceMove(R1.corner)
	A.srp_present = TRUE
	srp_check(!S.unload(R1, "unloaded") && R1.owner && R1.ready && findtext(S.last_refusal, "inside"), "a room with a player inside does not unload")
	A.forceMove(R1.exit_turf())
	srp_check(S.unload(R1, "unloaded"), "the owner unloads the room once it is empty")
	srp_check(!R1.ready && R1.door.door_hand_locked(A), "the door locks again after unloading")
	var/list/saved = srp_record("ownerone")
	srp_check(saved && length(saved["items"]) == 2 && isnull(saved["lease"]), "the record keeps the gun and boots and drops the lease ([saved ? length(saved["items"]) : "no record"])")
	srp_check(!R1.owner && !R1.stored_items().len && !S.room_of("ownerone"), "an unloaded room is empty and free")

	// Reclaim another room: everything returns to the same places.
	srp_check(S.claim(A, R5), "the owner claims a different room")
	var/turf/spot5 = locate(R5.corner.x + 2, R5.corner.y + 1, R5.corner.z)
	srp_check(locate(/obj/item/weapon/gun/projectile/pistol/m9beretta) in spot5, "the gun is back where it lay")
	srp_check(locate(/obj/item/clothing/shoes/jackboots) in R5.corner, "the boots are back where they lay")
	srp_check(!(locate(/obj/item/weapon/pen) in R5.turfs()), "an unkeepable pen did not come back")

	// Entry: owner and party only.
	A.forceMove(R5.corner)
	srp_check(R5.admits(A) && !R5.admits(B) && !R5.admits(C), "only the owner may come in before invitations")
	R5.record["party"] = list("guesttwo")
	srp_check(R5.admits(B) && !R5.admits(C), "a party member may come in, a stranger may not")

	// Storage is the owner's alone.
	var/obj/item/clothing/shoes/jackboots/boots = locate() in R5.corner
	B.forceMove(R5.corner)
	srp_check(barracks_safe_room_take_refused(B, boots), "a guest may not take the owner's things")
	srp_check(!barracks_safe_room_take_refused(A, boots), "the owner may")
	var/obj/item/weapon/pen/guest_pen = new(B)
	B.put_in_hands(guest_pen)
	srp_check(!barracks_safe_room_take_refused(B, guest_pen), "a guest keeps what they carry")

	// No fighting.
	barracks_safe_room_pacify(B, get_area(B))
	srp_check(B.pacifist && B.barracks_safe_room_pacified, "a safe room makes people peaceful")
	B.a_intent = I_HARM
	srp_check(barracks_safe_room_refuses(B, A), "a harm-intent hand on someone is refused")
	B.a_intent = I_HELP
	srp_check(!barracks_safe_room_refuses(B, A), "a helping hand is not")
	barracks_safe_room_pacify(B, locate(/area/caribbean/barracks) in world)
	srp_check(!B.pacifist, "leaving gives fighting back")
	barracks_safe_room_pacify(B, get_area(B))

	// A trade: the owner's boots for the guest's pen.
	B.drop_from_inventory(guest_pen)
	B.put_in_hands(guest_pen)
	var/datum/barracks_safe_room_trade/trade = new
	trade.room = R5
	trade.owner = A
	trade.partner = B
	LAZYADD(barracks_safe_room_trades, trade)
	srp_check(trade.current(), "a trade is open while both are in the room")
	srp_check(boots in trade.offerable(A), "the owner offers from the room")
	srp_check((guest_pen in trade.offerable(B)) && !(boots in trade.offerable(B)), "the guest offers only from their hands")
	trade.owner_offer += boots
	trade.partner_offer += guest_pen
	trade.owner_ok = TRUE
	trade.partner_ok = TRUE
	trade.complete()
	srp_check(trade.closed, "the trade closes when done")
	srp_check(boots.loc != R5.corner && get_turf(boots) == get_turf(B) && !isturf(boots.loc), "the guest carries the boots")
	srp_check(isturf(guest_pen.loc) && R5.contains(guest_pen.loc), "the pen stays in the owner's room")

	// A lease held by another world blocks a claim until it runs out.
	var/datum/safe_room_store/store = S.store
	var/list/other = store.blank("strangerthree")
	other["lease"] = list("origin" = "elsewhere:gaia", "until" = shared_records.unix_add(shared_records.now_unix(), 600))
	store.write("strangerthree", other)
	srp_check(!S.claim(C, R6) && !R6.owner, "a room open on another server is not loaded here")
	other["lease"] = list("origin" = "elsewhere:gaia", "until" = "1000")
	store.write("strangerthree", other)
	srp_check(S.claim(C, R6), "a lease that ran out no longer blocks")
	srp_check(store.read("strangerthree")?["revision"] >= 3, "every write bumps the revision")

	// A bad record is never overwritten or loaded.
	text2file("{not json", store.path_for("brokenfour"))
	var/mob/living/human/D = srp_human(R1.exit_turf(), "brokenfour")
	srp_check(!S.claim(D, R1) && !R1.owner, "an unreadable record blocks the claim")
	srp_check(findtext(file2text(store.path_for("brokenfour")), "{not json") == 1 && !findtext(file2text(store.path_for("brokenfour")), "schema"), "an unreadable record stays as it was")

	// Owners who left the server are unloaded and saved by the watch loop.
	srp_check(!directory["ownerone"], "probe owners have no client")
	B.srp_present = TRUE
	B.forceMove(R5.corner)
	A.forceMove(R5.exit_turf())
	sleep(150)
	srp_check(R5.owner, "a room whose owner left stays loaded while a player is inside")
	B.forceMove(R5.exit_turf())
	sleep(150)
	srp_check(!R5.owner && !R6.owner, "rooms of owners who left were unloaded")
	var/list/after = srp_record("ownerone")
	srp_check(after && length(after["items"]) == 1 && isnull(after["lease"]), "the owner-left save kept the gun ([after ? length(after["items"]) : "no record"] things)")
	fdel("probe_safe_rooms/")
