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
	platform_check("cab_hud/stand", train_cab_engine(driver) == E && train_cab_engine(fireman) == E && !train_cab_engine(guest) && DH.train_engine == E && DH.train_hud.len == 13 && FH.train_hud.len == 13 && !GH.train_engine && !GH.train_hud.len && E.cab_watchers.len == 2 && (driver in E.cab_watchers))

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

	// Stepping out of the cab takes the panel down.
	driver.loc = platform_turf(462, 10)
	DH.watch_train_stand(driver)
	platform_check("cab_hud/leaves_with_the_driver", !DH.train_engine && !DH.train_hud.len && E.cab_watchers.len == 1 && FH.train_hud.len == 13)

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
