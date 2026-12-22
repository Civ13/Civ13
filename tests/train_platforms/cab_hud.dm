// Cab instruments (train_cab_hud.dm, hud_trains.dm): who gets the panel, what
// it reads from the engine, its buttons and what it says of the line ahead.

// The real HUD datum without the client its New() wants.
/datum/hud/cab_probe/New(mob/owner)
	mymob = owner

/proc/cab_hud_tile(datum/hud/HD, tile_type)
	return locate(tile_type) in HD.train_hud

/proc/cab_hud_has(list/lines, text)
	for (var/line in lines)
		if (findtext(line, text))
			return TRUE
	return FALSE

/proc/platform_cab_hud_run()
	for (var/ty in 2 to 25)
		platform_track(458, ty, NORTH)
	var/obj/structure/trains/locomotive/coal/mainline/E = platform_car("loco_mainline", 458, 20, NORTH)
	if (!istype(E))
		platform_check("cab_hud/stand", FALSE)
		return
	var/mob/living/human/platform_rider/driver = new(platform_turf(459, 15))
	var/mob/living/human/platform_rider/fireman = new(platform_turf(457, 15))
	var/mob/living/human/platform_rider/guest = new(platform_turf(458, 14))
	for (var/mob/living/human/H in list(driver, fireman, guest))
		H.hud_used = new /datum/hud/cab_probe(H)
	var/datum/hud/DH = driver.hud_used
	var/datum/hud/FH = fireman.hud_used
	var/datum/hud/GH = guest.hud_used

	// The panel comes up in the cab and nowhere else.
	DH.watch_train_stand(driver)
	FH.watch_train_stand(fireman)
	GH.watch_train_stand(guest)
	platform_check("cab_hud/stand", train_cab_engine(driver) == E && train_cab_engine(fireman) == E && !train_cab_engine(guest) && DH.train_engine == E && DH.train_hud.len == 14 && FH.train_hud.len == 14 && !GH.train_engine && !GH.train_hud.len && E.cab_watchers.len == 2 && (driver in E.cab_watchers))

	// The driver has the buttons; the fireman's side has the gauges alone.
	var/obj/screen/train/gauge/dial = cab_hud_tile(DH, /obj/screen/train/gauge)
	var/obj/screen/train/tubes/glass = cab_hud_tile(DH, /obj/screen/train/tubes)
	var/obj/screen/train/control/reverser/lever = cab_hud_tile(DH, /obj/screen/train/control/reverser)
	var/obj/screen/train/control/brake/their_brake = cab_hud_tile(FH, /obj/screen/train/control/brake)
	var/obj/screen/train/gauge/their_dial = cab_hud_tile(FH, /obj/screen/train/gauge)
	var/obj/screen/train/notes/their_notes = cab_hud_tile(FH, /obj/screen/train/notes)
	var/obj/screen/train/notes/notes = cab_hud_tile(DH, /obj/screen/train/notes)
	platform_check("cab_hud/buttons_at_the_drivers_stand", dial.alpha == 255 && glass.alpha == 255 && lever.alpha == 255 && lever.mouse_opacity && !their_brake.alpha && !their_brake.mouse_opacity && their_dial.alpha == 255 && !notes.mouse_opacity && notes.maptext_y == -64 && their_notes.maptext_y == 32)

	// A full boiler in steam.
	var/list/R = E.cab_gauges()
	platform_check("cab_hud/steam_reading", R["kind"] == "steam" && R["pressure"] == 1 && R["glass"] == 1 && R["injector"] && R["reverser"] == 1 && !R["throttle"] && !R["speed"] && dial.icon_state == "dial_pressure" && dial.shown_overlays == "needle_20" && findtext(dial.maptext, ">100<") && findtext(glass.shown_overlays, "glass_10") && findtext(glass.shown_overlays, "inj_on") && cab_hud_has(train_hud_lines(R), "FIRE OUT"))

	// Warnings, the gravest first.
	E.boiler_water = 10
	E.fuel = 10
	E.on = TRUE
	E.cab_hud_poke(TRUE)
	R = E.cab_gauges()
	var/list/warn = R["warn"]
	var/list/first = warn.len ? warn[1] : list("", "")
	platform_check("cab_hud/warnings", warn.len == 2 && first[1] == "LOW WATER" && first[2] == "#ff6060" && cab_hud_has(train_hud_lines(R), "FIRE LOW") && findtext(glass.shown_overlays, "glass_1 ") && findtext(notes.maptext, "LOW WATER") && findtext(their_notes.maptext, "LOW WATER"))
	E.boiler_water = E.max_boiler
	E.fuel = E.max_fuel
	E.on = FALSE

	// Buttons work the engine's own controls, under its station rules.
	var/refused = train_hud_work(fireman, "reverser") && E.reverser == 1
	train_hud_work(driver, "reverser")
	var/backward = E.reverser == -1 && lever.icon_state == "rev_b"
	var/kept = train_hud_work(driver, "injector") && E.injector
	train_hud_work(fireman, "injector")
	var/off = !E.injector && !findtext(glass.shown_overlays, "inj_on")
	train_hud_work(fireman, "injector")
	train_hud_work(driver, "headlamp")
	var/obj/screen/train/control/headlamp/lamp = cab_hud_tile(DH, /obj/screen/train/control/headlamp)
	platform_check("cab_hud/buttons_work_the_controls", refused && backward && kept && off && E.injector && E.headlamp && lamp.icon_state == "lamp_on" && !train_hud_work(guest, "reverser"))

	// Backward, the line is read from the last section: 13 tiles to its end.
	R = E.cab_gauges()
	var/back_end = R["end"]
	train_hud_work(driver, "reverser")
	R = E.cab_gauges()
	platform_check("cab_hud/end_of_track", back_end == 13 && E.reverser == 1 && R["end"] == 5 && isnull(R["switch"]) && cab_hud_has(train_hud_lines(R), "TRACK ENDS 5"))

	// A facing switch, as it is set.
	var/obj/structure/rails/split/switcher/SW = new(platform_turf(458, 22))
	SW.set_dir(NORTH)
	platform_track(457, 22, NORTH)
	E.cab_reading = null
	R = E.cab_gauges()
	var/list/points = R["switch"]
	var/straight = points && points["tiles"] == 2 && points["set"] == "straight"
	SW.switched = "split"
	E.cab_reading = null
	R = E.cab_gauges()
	points = R["switch"]
	platform_check("cab_hud/facing_switch", straight && points["tiles"] == 2 && points["set"] == "left" && cab_hud_has(train_hud_lines(R), "SWITCH 2 LEFT"))
	SW.switched = "forward"

	// The nearest signal and station board ahead.
	var/obj/structure/train_lineside/signal/S = new(platform_turf(460, 24))
	S.set_dir(NORTH)
	var/obj/structure/train_lineside/station/board = new(platform_turf(456, 23))
	board.set_station("Harbour")
	E.cab_reading = null
	R = E.cab_gauges()
	var/list/sig = R["signal"]
	var/list/stop = R["station"]
	var/danger = sig && !sig["clear"] && sig["tiles"] == 4 && cab_hud_has(train_hud_lines(R), "SIGNAL DANGER 4")
	S.set_clear(TRUE)
	E.cab_reading = null
	R = E.cab_gauges()
	sig = R["signal"]
	platform_check("cab_hud/signal_and_station", danger && sig["clear"] && stop && stop["name"] == "Harbour" && stop["tiles"] == 3 && cab_hud_has(train_hud_lines(R), "SIGNAL CLEAR 4") && cab_hud_has(train_hud_lines(R), "HARBOUR 3"))

	// The border line, cut to fit.
	var/waking = train_hud_border_line(list("place" = "Mediterranean", "state" = "WAKING", "eta" = 40, "tiles" = 24))
	var/ready = train_hud_border_line(list("place" = "Europe", "state" = "READY", "eta" = 0, "tiles" = 12))
	var/closed = train_hud_border_line(list("place" = "Europe", "state" = "CLOSED", "eta" = 0, "tiles" = 9, "why" = "x"))
	platform_check("cab_hud/border_line", findtext(waking, ">MEDITE 24 WAKE 40S<") && findtext(waking, "#ffc040") && findtext(ready, ">EUROPE 12 READY<") && findtext(ready, "#80ff80") && findtext(closed, ">EUROPE 9 CLOSED<") && findtext(closed, "#ff6060"))

	// The cab displays (train_mfd.dm) read the same engine as the panel.
	platform_cab_mfd_checks(E, driver, fireman, guest, SW)

	// Stepping out of the cab takes the panel down.
	driver.loc = platform_turf(462, 10)
	DH.watch_train_stand(driver)
	platform_check("cab_hud/leaves_with_the_driver", !DH.train_engine && !DH.train_hud.len && E.cab_watchers.len == 1 && FH.train_hud.len == 14)

	// A one-tile engine: the panel comes up when its controls are worked and
	// stays while the driver is beside it.
	var/obj/structure/trains/locomotive/small = new(platform_turf(462, 20))
	guest.loc = platform_turf(463, 20)
	GH.watch_train_stand(guest)
	var/not_yet = !GH.train_engine
	small.cab_take_stand(guest)
	var/obj/screen/train/gauge/fuel_dial = cab_hud_tile(GH, /obj/screen/train/gauge)
	var/obj/screen/train/tubes/no_glass = cab_hud_tile(GH, /obj/screen/train/tubes)
	var/obj/screen/train/control/whistle/horn = cab_hud_tile(GH, /obj/screen/train/control/whistle)
	var/up = GH.train_engine == small && fuel_dial && fuel_dial.icon_state == "dial_fuel" && !no_glass.alpha && horn.alpha == 255 && small.cab_kind() == "motor"
	GH.watch_train_stand(guest)
	var/stays = GH.train_engine == small
	guest.loc = platform_turf(465, 20)
	GH.watch_train_stand(guest)
	platform_check("cab_hud/one_tile_engine", not_yet && up && stays && !GH.train_engine && !GH.train_hud.len && !small.cab_watchers)

/proc/cab_mfd_has_post(list/posts, kind, at)
	for (var/list/P in posts)
		if (P["kind"] == kind && P["at"] == at)
			return P
	return null

// E stands north at 458,20 with the track running out at 25, a facing switch
// at 22 whose branch leg is one tile at 457,22, a clear signal abreast of 24
// and the Harbour board abreast of 23.
/proc/platform_cab_mfd_checks(obj/structure/trains/locomotive/E, mob/living/human/driver, mob/living/human/fireman, mob/living/human/guest, obj/structure/rails/split/switcher/SW)
	var/list/pages = E.mfd_pages(driver)
	var/list/guest_pages = E.mfd_pages(guest)
	platform_check("cab_mfd/pages_for_whoever_stands_in_the_cab", pages.len == 4 && pages[1] == "DRIVE" && pages[2] == "LINE" && pages[3] == "STOP" && pages[4] == "TRAIN" && E.mfd_usable(driver) && E.mfd_usable(fireman) && (!guest_pages || (guest_pages.len == 1 && guest_pages[1] == "TRAIN")) && vehicle_mfd_open(driver, E) && !vehicle_mfd_of(driver, 1))

	// The line ahead, traced over the rails.
	var/list/L = E.mfd_line(40)
	var/list/path = L["path"]
	var/list/end = L["end"]
	var/list/switches = L["switches"]
	var/list/first = switches.len ? switches[1] : list()
	var/list/stubs = L["stubs"]
	var/list/stub = stubs.len ? stubs[1] : list()
	var/list/stub_start = stub.len ? stub[1] : list(0, 0)
	var/list/last = path[path.len]
	var/list/signal = cab_mfd_has_post(L["posts"], "signal", 4)
	var/list/board = cab_mfd_has_post(L["posts"], "station", 3)
	platform_check("cab_mfd/line_ahead", L["up"] == NORTH && path.len == 6 && last[1] == 0 && last[2] == 5 && end && end["at"] == 5 && first["at"] == 2 && first["set"] == "straight" && first["facing"] && stub_start[1] == -1 && stub_start[2] == 2 && signal && signal["clear"] && signal["x"] == 2 && board && board["name"] == "Harbour" && isnull(L["block"]) && L["stop"] == 0)

	// Set to the branch, the path steps across onto it and ends there.
	SW.switched = "split"
	L = E.mfd_line(40)
	path = L["path"]
	last = path[path.len]
	end = L["end"]
	switches = L["switches"]
	first = switches.len ? switches[1] : list()
	var/list/limited = E.mfd_line(2)
	SW.switched = "forward"
	var/list/short_path = limited["path"]
	platform_check("cab_mfd/line_follows_the_switch", path.len == 4 && last[1] == -1 && last[2] == 2 && end["at"] == 3 && first["set"] == "left" && short_path.len == 3 && isnull(limited["end"]))

	// DRIVE: the panel's reading and the controls at the viewer's station.
	var/list/D = E.mfd_drive(driver, E)
	var/list/F = E.mfd_drive(fireman, E)
	var/list/warn = D["warn"]
	platform_check("cab_mfd/drive_reading", D["stand"] == "driver" && ("Throttle up" in D["controls"]) && !("Throttle up" in F["controls"]) && D["notches"] == train_full_notch() && D["kind"] == "steam" && D["stop"] == 0 && islist(warn) && istext(D["summary"]))

	// Orders go through the engine's own controls and station rules.
	var/lamp = E.headlamp
	var/ok = isnull(E.mfd_order("DRIVE", "control", "headlamp", driver))
	var/toggled = E.headlamp != lamp
	E.mfd_order("DRIVE", "control", "headlamp", driver)
	var/refused = E.mfd_order("DRIVE", "control", "reverser", fireman)
	var/datum/mfd/V = new
	E.mfd_order("LINE", "range", "80", driver, V)
	var/far = V.setting("LINE_range", 40) == 80
	E.mfd_order("LINE", "range", "30", driver, V)
	var/kept = V.setting("LINE_range", 40) == 80
	qdel(V)
	platform_check("cab_mfd/orders_use_the_controls", ok && toggled && E.headlamp == lamp && istext(refused) && E.reverser == 1 && far && kept)

	// Running, the page says where the brake would stop the train.
	E.driving = TRUE
	E.rail_speed = 2
	var/stop = E.mfd_stop_tiles()
	E.driving = FALSE
	E.rail_speed = 0
	platform_check("cab_mfd/stopping_distance", isnum(stop) && stop > 0 && stop < 40)

	// STOP: standing cars ahead come first, and nothing past them is offered.
	var/obj/structure/trains/wagon = new(platform_turf(458, 24))
	wagon.set_dir(NORTH)
	var/list/S = E.mfd_stop()
	var/list/targets = S["targets"]
	var/list/lamps = S["lamps"]
	var/list/slow_lamp = lamps.len ? lamps[1] : list("", FALSE)
	var/cars_first = S["target"] == "cars" && S["tiles"] == 3 && targets.len == 2 && lamps.len == 2 && slow_lamp[1] == "SLOW" && slow_lamp[2] && S["coupler"] == "hand" && isnull(S["fault"])
	var/list/board_target = targets.len >= 2 ? targets[2] : list()
	var/board_id = board_target["id"]
	var/list/past = E.mfd_stop("end")
	qdel(wagon)
	platform_check("cab_mfd/stop_up_to_standing_cars", cars_first && past["target"] == "cars")

	// To a station board: three tiles short, and the brake marked when it is time.
	S = E.mfd_stop(board_id)
	lamps = S["lamps"]
	var/list/at_board = lamps.len >= 2 ? lamps[2] : list("", TRUE)
	var/short = istext(board_id) && findtext(board_id, "station:") == 1 && S["target"] == board_id && S["tiles"] == 3 && at_board[1] == "AT BOARD" && !at_board[2] && findtext(S["fault"], "3 tiles short") && !S["brake_now"]
	E.driving = TRUE
	E.rail_speed = 4
	var/list/running = E.mfd_stop(board_id)
	E.driving = FALSE
	E.rail_speed = 0
	var/list/end_too = E.mfd_stop("end")
	platform_check("cab_mfd/stop_at_a_station_board", short && running["brake_now"] && running["speed"] == 144 && end_too["target"] == "end" && end_too["tiles"] == 5)

	// TRAIN: the guard's journal as a page, with the reader's vehicle marked.
	var/list/C = E.mfd_reading("TRAIN", driver)
	var/list/rows = C["cars"]
	var/list/first_row = rows && rows.len ? rows[1] : list()
	var/list/journal = train_list_lines(E)
	platform_check("cab_mfd/train_page", rows && rows.len == C["vehicles"] && journal.len == rows.len + 1 && first_row["n"] == 1 && first_row["engine"] == "stopped" && first_row["here"] && C["tiles"] >= rows.len && C["weight"] > 0 && istext(C["tail"]))

	// Beside the train but out of the cab: the TRAIN page alone, and nothing to press.
	var/mob/living/human/platform_rider/porter = new(platform_turf(459, 19))
	var/list/beside = E.mfd_pages(porter)
	var/list/blank_drive = E.mfd_reading("DRIVE", porter)
	var/why = E.mfd_order("DRIVE", "control", "Throttle up", porter)
	var/list/away = list()
	porter.loc = platform_turf(466, 10)
	away = E.mfd_pages(porter)
	qdel(porter)
	platform_check("cab_mfd/aboard_reads_the_train_only", beside && beside.len == 1 && beside[1] == "TRAIN" && E.mfd_usable(driver) && !blank_drive.len && istext(why) && E.throttle == 0 && !away)
	platform_personal_mfd_checks(guest)
	platform_context_mfd_checks(E, driver)

// The personal status display (code/modules/mfd/personal_mfd.dm) on a whole
// person (the riders here have no species or limbs): offered to themselves alone, every page reads, a broken arm and a
// flea-ridden, filthy, worn garment show where they should.
/proc/platform_personal_mfd_checks(mob/living/human/other)
	if (!all_species.len)
		makeDatumRefLists()
	if (!GLOB.stat_set_event)
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
	var/mob/living/human/H = new(get_turf(other))
	H.stat = CONSCIOUS
	var/list/pages = H.mfd_pages(H)
	platform_check("personal_mfd/offered_to_self_only", pages && pages.len == 4 && pages[1] == "HEALTH" && pages[4] == "CONDITIONS" && isnull(H.mfd_pages(other)) && H.mfd_usable(H) && !H.mfd_usable(other) && istext(H.mfd_order("HEALTH", "exam", null, other, null)))

	var/list/health = H.mfd_reading("HEALTH", H, null)
	var/list/limbs = health["limbs"]
	var/list/first = limbs && limbs.len ? limbs[1] : null
	var/list/needs = H.mfd_reading("NEEDS", H, null)
	platform_check("personal_mfd/pages_read", limbs && limbs.len >= 11 && first["part"] == "head" && isnum(health["temp"]) && istext(health["pain"]) && isnum(needs["water"]) && isnum(needs["hygiene"]) && istext(needs["mood_word"]) && islist(H.mfd_reading("GEAR", H, null)["items"]) && islist(H.mfd_reading("CONDITIONS", H, null)["list"]))

	var/obj/item/organ/external/arm = H.organs_by_name["l_arm"]
	var/old_status = arm.status
	arm.status |= ORGAN_BROKEN
	var/broken_mark = FALSE
	for (var/list/L in H.mfd_health()["limbs"])
		if (L["part"] == "l_arm" && ("broken" in L["marks"]))
			broken_mark = TRUE
	var/broken_condition = FALSE
	for (var/list/C in H.mfd_conditions())
		if (C["text"] == "A broken bone" && C["level"] == "bad")
			broken_condition = TRUE
	arm.status = old_status
	platform_check("personal_mfd/broken_arm_shows", broken_mark && broken_condition)

	var/obj/item/clothing/cloth = new /obj/item/clothing(get_turf(H))
	var/held = H.put_in_hands(cloth)
	cloth.dirtyness = 80
	cloth.fleas = TRUE
	cloth.health = round(initial(cloth.health) / 4)
	var/list/row = null
	var/slot = null
	for (var/list/R in H.mfd_gear()["items"])
		if (R["name"] == cloth.name)
			row = R
			slot = R["slot"]
	platform_check("personal_mfd/gear_condition_dirt_fleas", held && row && row["condition"] == 25 && row["word"] == "falling apart" && row["dirt_word"] == "extremely dirty" && row["fleas"] && H.mfd_gear_slots()[slot] == cloth && isnull(H.mfd_order("GEAR", "look", slot, H, null)) && istext(H.mfd_order("GEAR", "look", "Nowhere", H, null)))
	qdel(cloth)
	qdel(H)

// The context display (code/modules/mfd/context_mfd.dm): it follows a driver
// into the cab and out of it, drops an order sent for the source before, holds
// a pin only while the pinned source lasts, and counts a worked station only
// while the character stands at it.
/proc/platform_context_mfd_checks(obj/structure/trains/locomotive/E, mob/living/human/rider)
	// A whole person (the riders have no limbs for the status pages), where the driver stands.
	var/turf/cab = get_turf(rider)
	var/mob/living/human/driver = new(cab)
	driver.stat = CONSCIOUS
	var/turf/away = platform_turf(466, 10)
	var/datum/mfd/context/V = new
	SET_WEAK_ON(V, viewer, driver)
	V.open_key = "\ref[driver]#[V.slot]"
	LAZYSET(mfd_frame().open, V.open_key, V)
	V.follow()
	var/list/R = V.reading()
	var/list/ctx = R["ctx"]
	platform_check("context_mfd/cab_takes_the_display", train_cab_engine(driver) == E && mfd_context_source(driver) == E && V.source == E && R["page"] == "DRIVE" && ctx["where"] == "VEHICLE" && !ctx["status"] && R["slot"] == "CTX" && mfd_context_of(driver) == V)

	// The display follows the character on foot under a new token. The old
	// cab token cannot pin Status; the new Travel token can.
	var/old_token = V.token
	driver.loc = away
	var/changed = V.follow()
	var/on_foot = isnull(mfd_context_source(driver)) && V.source == V.travel && V.reading()["ctx"]["where"] == "TRAVEL" && V.token == old_token + 1 && changed && !V.follow()
	usr = driver
	V.Topic("", list("mfd" = "status", "t" = "[old_token]"))
	var/stale_ignored = isnull(V.pinned)
	V.Topic("", list("mfd" = "status", "t" = "[V.token]"))
	usr = null
	platform_check("context_mfd/old_token_dropped", on_foot && stale_ignored && V.pinned == driver && V.reading()["ctx"]["where"] == "STATUS")

	// A pin holds the cab while the driver stands in it and drops when they leave.
	SET_WEAK_ON(V, pinned, null)
	driver.loc = cab
	V.follow()
	usr = driver
	V.Topic("", list("mfd" = "pin", "t" = "[V.token]"))
	usr = null
	var/held = V.pinned == E && V.source == E && V.reading()["ctx"]["where"] == "PINNED"
	driver.loc = away
	V.follow()
	platform_check("context_mfd/pin_lasts_while_usable", held && isnull(V.pinned) && V.source == V.travel && V.reading()["ctx"]["where"] == "TRAVEL")

	// A worked station counts only while the character stands at it.
	driver.loc = cab
	mfd_context_station_used(driver, E)
	var/kept = driver.mfd_worked_station() == E
	driver.loc = away
	platform_check("context_mfd/worked_station_only_while_there", kept && isnull(driver.mfd_worked_station()) && isnull(driver.mfd_station_used))
	qdel(V)
	qdel(driver)
