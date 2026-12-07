// Train driver's instrument panel: a block of HUD tiles in the corner the
// vehicle buttons use, shown only while its owner stands at a locomotive's
// controls (code/modules/1713/train_cab_hud.dm decides that and gathers the
// reading). Top row: the gauges for the kind of engine - boiler pressure,
// speed and the three gauge glasses of a steam engine; fuel or line voltage
// and speed for the others. Under them, for whoever has the driver's
// controls: the regulator with a button either side, the brake, reverser
// and whistle, then sand, headlamp and bell. Lines of text under the panel
// give the warnings and what the line ahead holds. Everybody in a steam cab
// sees the gauges; the buttons only show at a station that has them.
// Icon states are drawn by tests/sprites/create_train_cab_hud.py.

#define TRAIN_HUD_NEEDLES 20 // the last needle state: needle_0 to needle_20
#define TRAIN_HUD_LEVELS 10 // the last tube state: glass_0 to glass_10
#define TRAIN_HUD_LINE_CHARS 18 // what fits the 96 pixels of a text line

/datum/hud
	var/list/obj/screen/train/train_hud = list()
	// The engine at whose controls mymob stands, or null.
	var/obj/structure/trains/locomotive/train_engine = null

/////////////////////////////////////////////////////////////////////////////
// Putting the panel up and taking it down

// Looked at each life tick: is H at an engine's controls?
/// Checks whether H is standing in a locomotive cab and shows or removes the train HUD to match.
/datum/hud/proc/watch_train_stand(mob/living/human/H)
	var/obj/structure/trains/locomotive/E = train_engine
	if (E && (QDELETED(E) || !E.cab_stand_ok(H)))
		E = null
	if (H.stat != CONSCIOUS || istype(H.buckled, /obj/structure/bed/chair/drivers))
		E = null
	else if (!E)
		E = train_cab_engine(H)
	set_train_stand(H, E)
	if (E)
		if (H.client && train_hud.len && !(train_hud[1] in H.client.screen))
			H.client.screen |= train_hud
		refresh_train_hud()

/// Sets the locomotive H is watching from the cab to E and updates who is watching.
/datum/hud/proc/set_train_stand(mob/living/human/H, obj/structure/trains/locomotive/E)
	if (E == train_engine)
		return
	var/obj/structure/trains/locomotive/old = train_engine
	if (old && !QDELETED(old) && old.cab_watchers)
		old.cab_watchers -= H
		if (!old.cab_watchers.len)
			old.cab_watchers = null
	train_engine = E
	if (!E)
		remove_train_hud(H)
		return
	if (!E.cab_watchers)
		E.cab_watchers = list()
	E.cab_watchers |= H
	add_train_hud(H)
	refresh_train_hud()

/// Adds the train driving HUD tiles to H's screen.
/datum/hud/proc/add_train_hud(mob/living/human/H)
	if (train_hud.len)
		return
	for (var/tile_type in list(
		/obj/screen/train/gauge, /obj/screen/train/speed, /obj/screen/train/tubes,
		/obj/screen/train/control/throttle_down, /obj/screen/train/notch, /obj/screen/train/control/throttle_up,
		/obj/screen/train/control/brake, /obj/screen/train/control/reverser, /obj/screen/train/control/whistle,
		/obj/screen/train/control/sand, /obj/screen/train/control/headlamp, /obj/screen/train/control/bell,
		/obj/screen/train/notes, /obj/screen/train/display))
		var/obj/screen/train/T = new tile_type()
		T.parentmob = H
		train_hud += T
	if (H && H.client)
		H.client.screen |= train_hud
		H.apply_hud_layout()

/// Removes the train driving HUD tiles from H's screen.
/datum/hud/proc/remove_train_hud(mob/living/human/H)
	if (!train_hud.len)
		return
	if (H && H.client)
		H.client.screen -= train_hud
	for (var/obj/screen/train/T in train_hud)
		T.parentmob = null
		qdel(T)
	train_hud.Cut()

// Draws one reading on every tile.
/// Updates the train HUD tiles with the current locomotive gauges.
/datum/hud/proc/refresh_train_hud()
	var/obj/structure/trains/locomotive/L = train_engine
	if (!L || QDELETED(L) || !train_hud.len)
		return
	// Units worked in multiple are driven as one (train_diesel.dm).
	var/obj/structure/trains/locomotive/E = L.linked_driver()
	var/list/R = E.cab_gauges()
	var/station = L.cab_station(mymob)
	for (var/obj/screen/train/T in train_hud)
		if (!T.shows(R, station))
			T.alpha = 0
			T.mouse_opacity = 0
			continue
		T.alpha = 255
		T.mouse_opacity = initial(T.mouse_opacity)
		T.show(R, station)

/////////////////////////////////////////////////////////////////////////////
// The tiles

/obj/screen/train
	icon = 'icons/mob/screen/train.dmi'
	icon_state = "blank"
	layer = 20
	alpha = 0
	var/shown_overlays = ""

/obj/screen/train/Destroy()
	parentmob = null
	return ..()

// TRUE when this tile belongs on the panel for reading R at this station.
/// Returns TRUE when this display applies to the readout R at the station.
/obj/screen/train/proc/shows(list/R, station)
	return TRUE

/// Hook to display the readout list R. Does nothing by default.
/obj/screen/train/proc/show(list/R, station)
	return

// Lays states over the tile, rebuilding only when they change.
/// Sets the overlays to the given icon states, skipping the change when they are already shown.
/obj/screen/train/proc/lay(list/states)
	var/wanted = jointext(states, " ")
	if (wanted == shown_overlays)
		return
	shown_overlays = wanted
	overlays.Cut()
	for (var/state in states)
		overlays += state

/// Sets the small outlined white readout text when it changed.
/obj/screen/train/proc/figure(text)
	text = "<span style='font-size:6pt;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[text]</span>"
	if (maptext != text)
		maptext = text

/// Returns the icon state name of a gauge needle for a fraction share from 0 to 1.
/proc/train_hud_needle(share)
	return "needle_[round(clamp(share, 0, 1) * TRAIN_HUD_NEEDLES, 1)]"

/// Returns the number of steps lit in a level gauge for a fraction share, at least 1 if not empty.
/proc/train_hud_level(share)
	// Anything left in a tube shows as at least one step.
	return share > 0 ? max(1, round(clamp(share, 0, 1) * TRAIN_HUD_LEVELS, 1)) : 0

// The gauge that matters most to the kind of engine.
/obj/screen/train/gauge
	name = "gauge"
	screen_loc = "13,15"
	maptext_width = 32
	maptext_height = 32
	maptext_y = 3

/obj/screen/train/gauge/show(list/R, station)
	switch (R["kind"])
		if ("steam")
			name = "boiler pressure"
			icon_state = "dial_pressure"
			lay(list(train_hud_needle(R["pressure"])))
			figure("[round(R["pressure"] * 100)]")
		if ("electric")
			name = "line voltage"
			icon_state = "dial_line"
			lay(list(train_hud_needle(R["line"])))
		else
			name = "fuel"
			icon_state = "dial_fuel"
			lay(list(train_hud_needle(R["fuel"])))

/obj/screen/train/speed
	name = "speed"
	screen_loc = "14,15"
	maptext_width = 32
	maptext_height = 32
	maptext_y = 3

/obj/screen/train/speed/show(list/R, station)
	icon_state = R["kind"] == "steam" ? "dial_speed_brass" : "dial_speed_steel"
	lay(list(train_hud_needle(R["speed_share"])))
	figure("[R["speed"]]")

// A steam engine's gauge glasses: boiler water, tank water and the fire.
// From the fireman's side, or on an engine worked from one place, clicking
// it turns the injector on or off.
/obj/screen/train/tubes
	name = "boiler water, tank and fire (click: injector)"
	icon_state = "tubes"
	screen_loc = "15,15"

/obj/screen/train/tubes/shows(list/R, station)
	return R["kind"] == "steam"

/obj/screen/train/tubes/show(list/R, station)
	var/list/states = list("glass_[train_hud_level(R["glass"])]", "tank_[train_hud_level(R["tank"])]", "fire_[train_hud_level(R["fuel"])]")
	if (R["injector"])
		states += "inj_on"
	lay(states)

/obj/screen/train/tubes/Click()
	if (usr == parentmob)
		train_hud_work(parentmob, "injector")

// The regulator handle on its quadrant.
/obj/screen/train/notch
	name = "regulator"
	icon_state = "notch_0"
	screen_loc = "14,14"

/obj/screen/train/notch/shows(list/R, station)
	return station == "all" || station == "driver"

/obj/screen/train/notch/show(list/R, station)
	icon_state = "notch_[clamp(R["throttle"], 0, 3)]"

// The driver's controls. Each works the same control the engine's menu does,
// under the same rules.
/obj/screen/train/control
	var/control = null // what train_hud_work() is asked for

/obj/screen/train/control/shows(list/R, station)
	return station == "all" || station == "driver"

/obj/screen/train/control/Click()
	if (usr == parentmob)
		train_hud_work(parentmob, control)

/obj/screen/train/control/throttle_down
	name = "throttle down"
	icon_state = "thr_down"
	screen_loc = "13,14"
	control = "Throttle down"

/obj/screen/train/control/throttle_up
	name = "throttle up"
	icon_state = "thr_up"
	screen_loc = "15,14"
	control = "Throttle up"

/obj/screen/train/control/brake
	name = "engine brake"
	icon_state = "brake_off"
	screen_loc = "13,13"
	control = "Brake"

/obj/screen/train/control/brake/show(list/R, station)
	icon_state = R["braking"] ? "brake_on" : "brake_off"

/obj/screen/train/control/reverser
	name = "reverser"
	icon_state = "rev_f"
	screen_loc = "14,13"
	control = "reverser"

/obj/screen/train/control/reverser/show(list/R, station)
	icon_state = R["reverser"] > 0 ? "rev_f" : "rev_b"

/obj/screen/train/control/whistle
	name = "whistle"
	icon_state = "whistle"
	screen_loc = "15,13"
	control = "whistle"

/obj/screen/train/control/whistle/show(list/R, station)
	icon_state = R["horn"] ? "horn" : "whistle"
	name = icon_state

/obj/screen/train/control/sand
	name = "sand the rails"
	icon_state = "sand"
	screen_loc = "13,12"
	control = "Sand the rails"

/obj/screen/train/control/sand/show(list/R, station)
	icon_state = R["sanding"] ? "sand_on" : "sand"

/obj/screen/train/control/headlamp
	name = "headlamp"
	icon_state = "lamp_off"
	screen_loc = "14,12"
	control = "headlamp"

/obj/screen/train/control/headlamp/show(list/R, station)
	icon_state = R["headlamp"] ? "lamp_on" : "lamp_off"

/obj/screen/train/control/bell
	name = "bell"
	icon_state = "bell"
	screen_loc = "15,12"
	control = "Ring the bell"

// Works a control of the engine user stands at. A control whose wording
// depends on the engine's state is asked for by a short name.
/// Performs the train control named control for user from the HUD. Returns TRUE if it was done.
/proc/train_hud_work(mob/living/human/user, control)
	if (!istype(user) || !user.hud_used || !control || user.incapacitated())
		return FALSE
	var/obj/structure/trains/locomotive/L = user.hud_used.train_engine
	if (!L || QDELETED(L) || !L.cab_stand_ok(user))
		return FALSE
	var/obj/structure/trains/locomotive/E = L.linked_driver()
	control = E.cab_control_named(control)
	if (!control)
		return FALSE
	E.work_control(control, user)
	return TRUE

// The control menu's wording for a control asked for by a short name
// ("reverser", "whistle", "headlamp", "injector"); any other name as it is.
/// Returns the controls-menu choice for the short control name, or null when this engine has no such control.
/obj/structure/trains/locomotive/proc/cab_control_named(control)
	switch (control)
		if ("reverser")
			return (reverser > 0) ? "Reverser to backward" : "Reverser to forward"
		if ("whistle")
			return "Sound the [whistle_name()]"
		if ("headlamp")
			return headlamp ? "Put out the headlamp" : "Light the headlamp"
		if ("injector")
			var/obj/structure/trains/locomotive/coal/S = src
			if (!istype(S))
				return null
			return S.injector ? "Injector off" : "Injector on"
	return control

// Opens a cab display (code/modules/1713/train_mfd.dm): the first free one,
// so a second click opens a second window for another page.
/obj/screen/train/display
	name = "cab display (click: open a display window)"
	icon_state = "mfd"
	screen_loc = "12,15"

/obj/screen/train/display/Click()
	if (usr != parentmob || !parentmob.hud_used)
		return
	var/obj/structure/trains/locomotive/L = parentmob.hud_used.train_engine
	if (!L || QDELETED(L))
		return
	var/why = vehicle_mfd_open(parentmob, L)
	if (why)
		to_chat(parentmob, SPAN_WARNING(why))

// The lines of text under the panel: warnings first, then the line ahead.
/obj/screen/train/notes
	name = "line ahead"
	screen_loc = "14,11"
	mouse_opacity = 0
	// Text spans columns 13-15 and hangs from the top of this tile.
	maptext_width = 96
	maptext_height = 96
	maptext_x = -32
	maptext_y = -64

/// Returns text wrapped in a coloured span for the train HUD.
/proc/train_hud_line(text, colour = "#ffffff")
	return "<span style='color:[colour]'>[text]</span>"

// A name cut so that it and rest fit one line.
/// Returns name in capitals, shortened to fit the line next to rest.
/proc/train_hud_name(name, rest)
	var/room = max(4, TRAIN_HUD_LINE_CHARS - length(rest))
	return html_encode(uppertext(copytext("[name]", 1, room + 1)))

// One line for the linked border ahead, e.g. "EUROPE 12 READY".
/// Returns the coloured status line for a border approach state on the train HUD.
/proc/train_hud_border_line(list/approach)
	var/word = "READY"
	var/colour = "#80ff80"
	switch (approach["state"])
		if ("WAKING")
			var/eta = round(approach["eta"])
			word = eta > 0 ? "WAKE [min(eta, 999)]S" : "WAKING"
			colour = "#ffc040"
		if ("CLOSED")
			word = "CLOSED"
			colour = "#ff6060"
	var/rest = " [round(approach["tiles"])] [word]"
	return train_hud_line("[train_hud_name(approach["place"], rest)][rest]", colour)

// Every line for reading R, top to bottom.
/// Returns the lines of text shown on the train HUD for readings R, such as warnings, brakes and signals.
/proc/train_hud_lines(list/R)
	var/list/lines = list()
	for (var/list/W in R["warn"])
		lines += train_hud_line(W[1], W[2])
	if (R["braking"])
		lines += train_hud_line("BRAKE ON")
	var/list/signal = R["signal"]
	if (signal)
		lines += signal["clear"] ? train_hud_line("SIGNAL CLEAR [signal["tiles"]]", "#80ff80") : train_hud_line("SIGNAL DANGER [signal["tiles"]]", "#ff6060")
	var/list/station = R["station"]
	if (station)
		var/rest = " [station["tiles"]]"
		lines += train_hud_line("[train_hud_name(station["name"], rest)][rest]")
	var/list/points = R["switch"]
	if (points)
		lines += train_hud_line("SWITCH [points["tiles"]] [uppertext(points["set"])]", points["set"] == "straight" ? "#ffffff" : "#ffc040")
	if (!isnull(R["end"]))
		lines += train_hud_line("TRACK ENDS [R["end"]]", "#ff6060")
	if (R["border"])
		lines += train_hud_border_line(R["border"])
	return lines

/obj/screen/train/notes/show(list/R, station)
	// With no buttons above it the text moves up under the gauges.
	var/hang = (station == "all" || station == "driver") ? -64 : 32
	if (maptext_y != hang)
		maptext_y = hang
	var/text = "<span style='font-size:7pt;color:#ffffff;text-align:center;vertical-align:top;-dm-text-outline:1px #000000'>[jointext(train_hud_lines(R), "<br>")]</span>"
	if (maptext != text)
		maptext = text

#undef TRAIN_HUD_NEEDLES
#undef TRAIN_HUD_LEVELS
#undef TRAIN_HUD_LINE_CHARS
