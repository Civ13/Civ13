// Orbit instrument panel: a block of HUD tiles in the corner the vehicle
// buttons use, put up while its owner stands at a spacecraft's orbital helm
// (beside it and facing it, or on its tile) or rides a module pod, clamped to
// its hull. The figures are the docking view's own (code/modules/space/
// docking_view.dm), so the panel and the window never disagree.
//
// At the helm: propellant, thrusters north, the range to the nearest port;
// thrusters west, the state of her thrusters, thrusters east; the docking
// view, thrusters south, the docking lamp; then a line or two of text. On a
// pod: turn left, push ahead, turn right; propellant, the compass with her
// nose and her drift, the brake; the docking view, the range to the nearest
// site, the docking lamp; then the text.
//
// The buttons call the helm's and the pod's own procs, so party checks, costs
// and refusals are theirs. Icon states are drawn by
// tests/sprites/create_orbit_panel_hud.py; the dial, the turn buttons and the
// range window are the tank panel's (icons/mob/screen/tank.dmi).

#define ORBIT_PANEL_HELM "helm"
#define ORBIT_PANEL_POD "pod"
#define ORBIT_PANEL_NEEDLES 10    // the last propellant needle state: needle_0 to needle_10
#define ORBIT_PANEL_LINE_CHARS 18 // what fits the 96 pixels of a text line
#define ORBIT_PANEL_POINTS 16     // compass pointer states

/datum/hud
	var/list/obj/screen/orbit_panel/orbit_panel = list()
	// Where mymob's panel belongs: the kind of station and the helm or pod.
	var/orbit_panel_kind = null
	var/obj/structure/orbit_panel_craft = null

// The tiles of each station and where they sit.
/// Returns the HUD tile types and screen locations of an orbit panel.
/proc/orbit_panel_layout(kind)
	switch (kind)
		if (ORBIT_PANEL_HELM)
			return list(
				/obj/screen/orbit_panel/propellant = "13,15", /obj/screen/orbit_panel/control/thrust/north = "14,15", /obj/screen/orbit_panel/range = "15,15",
				/obj/screen/orbit_panel/control/thrust/west = "13,14", /obj/screen/orbit_panel/thrusters = "14,14", /obj/screen/orbit_panel/control/thrust/east = "15,14",
				/obj/screen/orbit_panel/control/view = "13,13", /obj/screen/orbit_panel/control/thrust/south = "14,13", /obj/screen/orbit_panel/dock = "15,13",
				/obj/screen/orbit_panel/notes = "14,12")
		if (ORBIT_PANEL_POD)
			return list(
				/obj/screen/orbit_panel/control/turn_left = "13,15", /obj/screen/orbit_panel/control/ahead = "14,15", /obj/screen/orbit_panel/control/turn_right = "15,15",
				/obj/screen/orbit_panel/propellant = "13,14", /obj/screen/orbit_panel/compass = "14,14", /obj/screen/orbit_panel/control/brake = "15,14",
				/obj/screen/orbit_panel/control/view = "13,13", /obj/screen/orbit_panel/range = "14,13", /obj/screen/orbit_panel/dock = "15,13",
				/obj/screen/orbit_panel/notes = "14,12")
	return list()

// Which panel H is at, if any: list(kind, the helm or pod).
/// Returns the orbit panel station of H as list(kind, craft), or null.
/proc/orbit_panel_station(mob/living/human/H)
	if (!orbit_world() || !istype(H))
		return null
	if (istype(H.buckled, /obj/structure/orbit_pod))
		return list(ORBIT_PANEL_POD, H.buckled)
	var/turf/T = get_turf(H)
	if (!T)
		return null
	var/obj/structure/chart_helm/orbit/O = storey_locate(/obj/structure/chart_helm/orbit, T, H)
	if (!O)
		var/turf/ahead = get_step(T, H.dir)
		O = ahead ? storey_locate(/obj/structure/chart_helm/orbit, ahead, H) : null
	if (O && !QDELETED(O) && (O.ship || O.helm_craft()))
		return list(ORBIT_PANEL_HELM, O)
	return null

// What the tiles show: the docking view's reading, and for a helm her
// thrusters' state and whether she is out in the lanes.
/// Returns the reading an orbit panel of kind shows H for craft.
/proc/orbit_panel_reading(kind, obj/structure/craft, mob/living/human/H)
	var/list/R
	if (kind == ORBIT_PANEL_POD)
		var/obj/structure/orbit_pod/P = craft
		R = P.docking_reading(H)
	else
		var/obj/structure/chart_helm/orbit/O = craft
		R = O.docking_reading(H)
		R["thrusters"] = O.thruster_state() // spacecraft_upkeep.dm
		R["lanes"] = O.in_lanes() ? 1 : 0
	var/lit = 0
	var/list/lamps = R["lamps"]
	var/fault = ""
	for (var/list/L in lamps)
		if (L[2])
			lit++
		else if (!length(fault))
			fault = L[1]
	R["dock"] = !length(lamps) ? 0 : (lit == length(lamps) ? 2 : (lit * 2 >= length(lamps) ? 1 : 0))
	R["fault"] = fault
	return R

/////////////////////////////////////////////////////////////////////////////
// Putting the panel up and taking it down

// Looked at each life tick: is H at a helm or on a pod?
/// Checks H's orbit station and shows, changes or removes the orbit panel to match.
/datum/hud/proc/watch_orbit_station(mob/living/human/H)
	var/list/S = H.stat == CONSCIOUS ? orbit_panel_station(H) : null
	if (!S)
		remove_orbit_panel(H)
		return
	if (S[1] != orbit_panel_kind || S[2] != orbit_panel_craft)
		remove_orbit_panel(H)
		orbit_panel_kind = S[1]
		orbit_panel_craft = S[2]
		add_orbit_panel(H)
	else if (H.client && orbit_panel.len && !(orbit_panel[1] in H.client.screen))
		H.client.screen |= orbit_panel
	refresh_orbit_panel()

/// Adds the orbit panel tiles for the current station to H's screen.
/datum/hud/proc/add_orbit_panel(mob/living/human/H)
	if (orbit_panel.len)
		return
	var/list/layout = orbit_panel_layout(orbit_panel_kind)
	for (var/tile_type in layout)
		var/obj/screen/orbit_panel/T = new tile_type()
		T.parentmob = H
		T.screen_loc = layout[tile_type]
		orbit_panel += T
	if (H && H.client)
		H.client.screen |= orbit_panel

/// Removes the orbit panel tiles from H's screen.
/datum/hud/proc/remove_orbit_panel(mob/living/human/H)
	orbit_panel_kind = null
	orbit_panel_craft = null
	if (!orbit_panel.len)
		return
	if (H && H.client)
		H.client.screen -= orbit_panel
	for (var/obj/screen/orbit_panel/T in orbit_panel)
		T.parentmob = null
		qdel(T)
	orbit_panel.Cut()

// Draws one reading on every tile.
/// Updates the orbit panel tiles with the latest reading.
/datum/hud/proc/refresh_orbit_panel()
	if (!orbit_panel.len || !orbit_panel_kind || !orbit_panel_craft || QDELETED(orbit_panel_craft) || !mymob)
		return
	var/list/R = orbit_panel_reading(orbit_panel_kind, orbit_panel_craft, mymob)
	for (var/obj/screen/orbit_panel/T in orbit_panel)
		T.show(R)

/////////////////////////////////////////////////////////////////////////////
// The tiles

/obj/screen/orbit_panel
	icon = 'icons/mob/screen/orbit_panel.dmi'
	icon_state = "blank"
	layer = 20
	maptext_width = 32
	maptext_height = 32
	var/shown_overlays = ""

/obj/screen/orbit_panel/Destroy()
	parentmob = null
	return ..()

/// Hook to display the reading R. Does nothing by default.
/obj/screen/orbit_panel/proc/show(list/R)
	return

// Lays states over the tile, rebuilding only when they change.
/// Sets the overlays to the given icon states, skipping the change when they are already shown.
/obj/screen/orbit_panel/proc/lay(list/states)
	var/wanted = jointext(states, " ")
	if (wanted == shown_overlays)
		return
	shown_overlays = wanted
	overlays.Cut()
	for (var/state in states)
		overlays += state

/// Sets the small outlined white readout text when it changed.
/obj/screen/orbit_panel/proc/figure(text)
	text = "<span style='font-size:6pt;color:#ffffff;text-align:center;-dm-text-outline:1px #000000'>[text]</span>"
	if (maptext != text)
		maptext = text

// The helm or pod this tile's owner works, if they still may: conscious and
// still at it.
/// Returns the craft the viewer works from this panel, or null when they are no longer at it.
/obj/screen/orbit_panel/proc/worked_craft()
	if (!parentmob || usr != parentmob || parentmob.stat != CONSCIOUS || !parentmob.hud_used)
		return null
	var/datum/hud/HU = parentmob.hud_used
	var/list/S = orbit_panel_station(parentmob)
	if (!S || S[1] != HU.orbit_panel_kind || S[2] != HU.orbit_panel_craft || QDELETED(S[2]))
		return null
	return S[2]

// The tank panel's dial, with the propellant in units under it.
/obj/screen/orbit_panel/propellant
	name = "propellant"
	icon = 'icons/mob/screen/tank.dmi'
	icon_state = "dial_fuel"
	maptext_y = 3

/obj/screen/orbit_panel/propellant/show(list/R)
	var/tank = R["tank"]
	var/share = tank ? clamp(R["propellant"] / tank, 0, 1) : 0
	lay(list("needle_[round(share * ORBIT_PANEL_NEEDLES, 1)]"))
	figure("[round(R["propellant"])]")

// The tank panel's range window: metres to the dock box.
/obj/screen/orbit_panel/range
	name = "range to dock"
	icon = 'icons/mob/screen/tank.dmi'
	icon_state = "range"
	maptext_y = 12

/obj/screen/orbit_panel/range/show(list/R)
	var/list/T = R["target"]
	figure(T ? "[round(T["range"], T["range"] < 10 ? 0.1 : 1)]" : "--")

/obj/screen/orbit_panel/thrusters
	name = "thrusters"
	icon_state = "thrusters"

/obj/screen/orbit_panel/thrusters/show(list/R)
	lay(list("thrusters_[R["thrusters"] || 0]"))

/obj/screen/orbit_panel/dock
	name = "docking lamp"
	icon_state = "dock"

/obj/screen/orbit_panel/dock/show(list/R)
	lay(list("dock_[R["dock"] || 0]"))

// Her nose in green and, while she drifts, the way she goes in amber.
/obj/screen/orbit_panel/compass
	name = "heading and drift"
	icon_state = "compass"

/obj/screen/orbit_panel/compass/show(list/R)
	var/step = 360 / ORBIT_PANEL_POINTS
	var/list/states = list()
	if (R["speed"] > 0)
		// arctan(x, y) is anticlockwise from east: turn it to clockwise from north.
		var/way = orbit_heading_normal(90 - arctan(R["vx"], R["vy"]))
		states += "drift_[round(way / step) % ORBIT_PANEL_POINTS]"
	states += "head_[round(R["heading"] / step) % ORBIT_PANEL_POINTS]"
	lay(states)

// The buttons. Each works the same control the docking view or the keys do,
// under the same rules, and says why when the craft refuses.
/// Hook for working craft from this control. Returns a refusal text or null.
/obj/screen/orbit_panel/control/proc/work(obj/structure/craft)
	return null

/obj/screen/orbit_panel/control/Click()
	var/obj/structure/craft = worked_craft()
	if (!craft)
		return
	var/why = work(craft)
	if (why)
		to_chat(parentmob, SPAN_WARNING("[why]"))
	parentmob.hud_used.refresh_orbit_panel()

// A tile on a spacecraft's thrusters.
/obj/screen/orbit_panel/control/thrust
	var/way = NORTH

/obj/screen/orbit_panel/control/thrust/work(obj/structure/craft)
	var/obj/structure/chart_helm/orbit/O = craft
	if (!istype(O))
		return null
	O.party = party_train_party_of(parentmob)
	var/why = O.thrust(way, 1)
	return why ? "[capitalize(why)]." : null

/obj/screen/orbit_panel/control/thrust/north
	name = "thrusters north"
	icon_state = "thrust_n"
	way = NORTH

/obj/screen/orbit_panel/control/thrust/east
	name = "thrusters east"
	icon_state = "thrust_e"
	way = EAST

/obj/screen/orbit_panel/control/thrust/south
	name = "thrusters south"
	icon_state = "thrust_s"
	way = SOUTH

/obj/screen/orbit_panel/control/thrust/west
	name = "thrusters west"
	icon_state = "thrust_w"
	way = WEST

/obj/screen/orbit_panel/control/ahead
	name = "push ahead"
	icon_state = "thrust_n"

/obj/screen/orbit_panel/control/ahead/work(obj/structure/craft)
	var/obj/structure/orbit_pod/P = craft
	return istype(P) ? P.push(orbit_pod_key_push(), null, parentmob) : null

/obj/screen/orbit_panel/control/turn_left
	name = "turn left"
	icon = 'icons/mob/screen/tank.dmi'
	icon_state = "traverse_left"

/obj/screen/orbit_panel/control/turn_left/work(obj/structure/craft)
	var/obj/structure/orbit_pod/P = craft
	return istype(P) ? P.rcs_turn(-orbit_pod_key_turn(), parentmob) : null

/obj/screen/orbit_panel/control/turn_right
	name = "turn right"
	icon = 'icons/mob/screen/tank.dmi'
	icon_state = "traverse_right"

/obj/screen/orbit_panel/control/turn_right/work(obj/structure/craft)
	var/obj/structure/orbit_pod/P = craft
	return istype(P) ? P.rcs_turn(orbit_pod_key_turn(), parentmob) : null

/obj/screen/orbit_panel/control/brake
	name = "brake to a stop"
	icon_state = "brake"

/obj/screen/orbit_panel/control/brake/work(obj/structure/craft)
	var/obj/structure/orbit_pod/P = craft
	return istype(P) ? P.brake(null, parentmob) : null

/obj/screen/orbit_panel/control/view
	name = "docking view"
	icon_state = "scope"

/obj/screen/orbit_panel/control/view/work(obj/structure/craft)
	var/obj/structure/chart_helm/orbit/O = craft
	if (istype(O) && O.in_lanes())
		return "There is nothing near to dock with out here."
	docking_view_open(parentmob, craft)
	return null

// The lines of text under the panel.
/obj/screen/orbit_panel/notes
	name = "notes"
	icon_state = "blank"
	mouse_opacity = 0
	maptext_width = 96
	maptext_height = 48
	maptext_x = -32
	maptext_y = -16

/// Returns a HUD line of text, uppercased and truncated, in the given colour.
/obj/screen/orbit_panel/notes/proc/line(text, colour = "#ffffff")
	return "<span style='color:[colour]'>[html_encode(uppertext(copytext("[text]", 1, ORBIT_PANEL_LINE_CHARS + 1)))]</span>"

/// Returns a signed offset as a compass reading, such as "3.5 E".
/obj/screen/orbit_panel/notes/proc/offset(amount, plus, minus)
	return "[round(abs(amount), 0.1)] [amount >= 0 ? plus : minus]"

/obj/screen/orbit_panel/notes/show(list/R)
	var/list/lines = list()
	var/list/T = R["target"]
	var/pod = R["kind"] == "pod"
	if (R["lanes"])
		lines += line("IN THE LANES", "#b0b0b0")
	else if (R["docked"])
		lines += line("HARD DOCKED", "#80ff80")
	else if (!T)
		lines += line(pod ? "NO FREE SITE" : "NO PORT NEAR", "#b0b0b0")
	else if (R["dock"] == 2)
		lines += line(pod ? "READY: WRENCH" : "HATCH TO HATCH", "#80ff80")
	else
		lines += line("[offset(T["dx"], "E", "W")]  [offset(T["dy"], "N", "S")]")
		if (length(R["fault"]))
			lines += line("NOT [R["fault"]]", "#ffc040")
	if (pod && R["speed"] > 0)
		var/fast = T && T["closing"] > R["ram"]
		lines += line("DRIFT [R["speed"]] M/S", fast ? "#ff6060" : "#ffffff")
	if (R["propellant"] <= 0)
		lines += line("TANK DRY", "#ff6060")
	else if (R["propellant"] < R["tank"] * 0.15)
		lines += line("PROPELLANT LOW", "#ffc040")
	if (R["thrusters"])
		lines += line(R["thrusters"] == 2 ? "THRUSTERS FAILING" : "THRUSTERS WORN", R["thrusters"] == 2 ? "#ff6060" : "#ffc040")
	if (lines.len > 3)
		lines.Cut(4)
	var/text = "<span style='font-size:6pt;color:#ffffff;text-align:center;vertical-align:top;-dm-text-outline:1px #000000'>[jointext(lines, "<br>")]</span>"
	if (maptext != text)
		maptext = text

#undef ORBIT_PANEL_HELM
#undef ORBIT_PANEL_POD
#undef ORBIT_PANEL_NEEDLES
#undef ORBIT_PANEL_LINE_CHARS
#undef ORBIT_PANEL_POINTS
