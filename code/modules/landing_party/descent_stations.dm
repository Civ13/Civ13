// Who does what on the way down: the pilot's panel, the callers' panel with its three pages, and the calls between them
// (docs/landing-party.md).
//
// The pilot sees the ground and how the lander moves over it. How high they are, what is left in the tanks and how good the ground is
// stand on the callers' pages, one at a time, so a crew does best when they share the pages out and talk. A call shows large on
// every screen. Someone who is alone has both panels.

// Where the panels lie, from the corners of the screen, in pixels.
#define PANEL_WIDE 168
#define PANEL_HIGH 192
#define PILOT_HIGH 92
#define PANEL_GAP 6
// The window in the callers' panel that shows the ground chart.
#define CHART_MIDDLE_X 84
#define CHART_MIDDLE_Y 96
#define CHART_ZOOM 4
#define CHART_TILES 32
#define PANEL_TEXT "font-family: Arial;-dm-text-outline:1px #000000;"

/obj/screen/descent/panel
	icon = 'icons/landing/descent_panel.dmi'
	layer = 20
	mouse_opacity = 1

/obj/screen/descent/words
	icon = null
	layer = 23

/// Writes text of so many pixels on it, when that is new.
/obj/screen/descent/words/proc/write(text, size = 9, colour = "#dcd4c0", align = "left")
	var/line = "<span style='[PANEL_TEXT]font-size:[size]px;color:[colour];text-align:[align]'>[text]</span>"
	if (maptext != line)
		maptext = line

/obj/screen/descent/button
	icon = 'icons/landing/descent_button.dmi'
	icon_state = "button"
	layer = 22
	mouse_opacity = 2
	maptext_width = 80
	maptext_height = 14
	maptext_y = 2
	/// What it does: the word press() takes.
	var/does = null

/obj/screen/descent/button/Click(location, control, params)
	var/obj/structure/descent_craft/C = usr?.loc
	if (istype(C))
		C.press(usr, does)

/// Puts a label on it and lights it, or not.
/obj/screen/descent/button/proc/label(text, lit = FALSE, tab = FALSE)
	name = text
	var/state = "[tab ? "tab" : "button"][lit ? "_lit" : ""]"
	if (icon_state != state)
		icon_state = state
	var/line = "<span style='[PANEL_TEXT]font-size:9px;color:#f2ead8;text-align:center;vertical-align:middle'>[text]</span>"
	if (maptext != line)
		maptext = line

/obj/screen/descent/chart
	name = "ground chart"
	icon = 'icons/landing/landing_party_slopes.dmi'
	icon_state = ""
	layer = 21
	mouse_opacity = 1
	appearance_flags = PIXEL_SCALE

/obj/screen/descent/chart/Click(location, control, params)
	var/obj/structure/descent_craft/C = usr?.loc
	if (!istype(C))
		return
	var/list/P = params2list(params)
	var/cx = clamp(CEILING(text2num(P["icon-x"]), 1), 1, world.maxx)
	var/cy = clamp(CEILING(text2num(P["icon-y"]), 1), 1, world.maxy)
	var/turf/center = C.ground_turf()
	// Ignore clicks outside the visible clipped chart window.
	if (center && (abs(cx - center.x) > CHART_TILES / 2 || abs(cy - center.y) > CHART_TILES / 2))
		return
	C.mark_place(locate(cx, cy, C.z), usr)

// ---- What the crew can do ----

/// Returns whether somebody who can fly it has the controls.
/obj/structure/descent_craft/proc/flown()
	return pilot && !QDELETED(pilot) && pilot.loc == src && pilot.client && pilot.stat == CONSCIOUS

/// Returns whether H gets the callers' panel: everyone but the pilot, and the pilot too when solo or launched solo.
/obj/structure/descent_craft/proc/calls_out(mob/living/human/H)
	return H != pilot || length(hands()) < 2 || solo_started

/// H gives the lander the command does. Returns whether it was carried out.
/obj/structure/descent_craft/proc/press(mob/living/human/H, does)
	if (!istype(H) || H.loc != src || H.stat != CONSCIOUS || phase == DESCENT_DOWN)
		return FALSE
	var/datum/descent_view/V = views[H]
	switch (does)
		if ("fly")
			if (flown() && pilot != H)
				return FALSE
			if (pilot == H)
				if (phase == DESCENT_FLYING)
					return FALSE
				if (countdown_timer)
					abort_countdown(H)
				pilot = null
				say_call("[H.real_name] let go of the controls", null, TRUE)
				return TRUE
			pilot = H
			ready_crew -= H
			say_call("[H.real_name] has the controls", null, TRUE)
			return TRUE
		if ("ready")
			if (phase != DESCENT_ORBIT || H == pilot)
				return FALSE
			if (H in ready_crew)
				ready_crew -= H
				say_call("[H.real_name] is not ready", H)
			else
				ready_crew |= H
				say_call("[H.real_name] is ready", H)
			mark_dirty()
			return TRUE
		if ("start")
			if (H != pilot || phase != DESCENT_ORBIT)
				return FALSE
			return begin_countdown()
		if ("abort")
			if (H != pilot || phase != DESCENT_ORBIT)
				return FALSE
			return abort_countdown(H)
		if ("slower", "faster")
			if (H != pilot || phase != DESCENT_FLYING)
				return FALSE
			sink_step = clamp(sink_step + (does == "slower" ? 1 : -1), 1, length(sink_rates()))
			mark_dirty()
			return TRUE
	if (!calls_out(H))
		return FALSE
	switch (does)
		if ("height", "lander", "ground")
			if (V)
				V.tab = does
				mark_dirty()
		if ("legs")
			legs = !legs
			say_call(legs ? "Legs are down" : "Legs are up", H, TRUE)
		if ("call_height")
			say_call("[round(height)] metres, sinking [round(sink)]", H)
		if ("call_slow")
			say_call("Slow down", H)
		if ("call_fuel")
			say_call("Fuel [fuel_share()]%", H)
		if ("call_ground")
			var/turf/under = ground_turf()
			var/note = istype(under, /turf/floor/beach/water/ice) ? "Polar ice sheet (no grit)" : ground_words(descent_ground(under))
			say_call("[note] under us", H)
		if ("clear")
			marked = null
			mark_dirty()
		else
			return FALSE
	return TRUE

/// Returns how much is left in the tanks, in percent.
/obj/structure/descent_craft/proc/fuel_share()
	return round(100 * fuel / DESCENT_FUEL)

/// Returns what a caller says about ground of this kind.
/obj/structure/descent_craft/proc/ground_words(kind)
	switch (kind)
		if (DESCENT_GROUND_GOOD) return "Level ground"
		if (DESCENT_GROUND_SLOPE) return "Sloping ground"
		if (DESCENT_GROUND_STEEP) return "Steep ground"
	return "Rocks"

/// H marks T as the place to land, for everyone to see.
/obj/structure/descent_craft/proc/mark_place(turf/T, mob/living/human/H)
	if (!T || !istype(H) || H.loc != src || H.stat != CONSCIOUS || phase == DESCENT_DOWN || !calls_out(H))
		return FALSE
	marked = list(T.x, T.y)
	mark_dirty()
	if (istype(T, /turf/floor/beach/water/ice))
		say_call("Land at the mark: polar ice (water ice, no grit for the Loom)", H, TRUE)
	else
		say_call("Land at the mark: [lowertext(ground_words(descent_ground(T)))]", H, TRUE)
	return TRUE

/// Someone aboard pressed one of the four corner keys (mob_movement.dm). The pilot sets the sink rate with two of them.
/obj/structure/descent_craft/proc/corner_key(mob/living/human/H, direction)
	if (direction != NORTHWEST && direction != SOUTHWEST)
		return FALSE
	press(H, direction == NORTHWEST ? "slower" : "faster")
	return TRUE

/// Returns the compass point a drift of (dx, dy) goes to.
/proc/descent_heading(dx, dy)
	var/static/list/points
	if (!points)
		points = list("north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west")
	return points[round(((dx || dy) ? arctan(dy, dx) + 360 : 0) / 45, 1) % 8 + 1]

// ---- What is on the panels ----

/// Returns the view the watcher has, and how much of it they see.
/datum/descent_view/proc/view_name()
	return "[owner?.view]/[owner?.shown_view()]"

/// Lays the panels out again when the watcher's view has changed.
/datum/descent_view/proc/fit_panels()
	if (view == view_name())
		return
	owner.screen -= panel
	for (var/obj/screen/S in panel)
		qdel(S)
	panel = list()
	last_shown = list()
	last_chart_x = -1
	last_chart_y = -1
	make_panels()

/// Puts S with its lower left corner x, y pixels from the lower left corner of the screen. Returns it.
// Counted from the middle: a turned view is larger than what is seen of it, and a wide picture is placed by its far side at RIGHT and TOP.
/datum/descent_view/proc/place(obj/screen/S, x, y)
	S.screen_loc = "CENTER:[x + 16 - wide / 2],CENTER:[y + 16 - high / 2]"
	panel |= S
	return S

/// Puts S on the callers' panel, in the upper right corner of the screen, x, y pixels from its lower left corner. Returns it.
/datum/descent_view/proc/put(obj/screen/S, x, y)
	return place(S, wide - PANEL_WIDE - PANEL_GAP + x, high - PANEL_HIGH - PANEL_GAP + y)

/// Puts S on the pilot's panel, in the upper left corner, in the same way.
/datum/descent_view/proc/put_left(obj/screen/S, x, y)
	return place(S, PANEL_GAP + x, high - PILOT_HIGH - PANEL_GAP + y)

/// Returns a new button that gives the command does.
/datum/descent_view/proc/button(does)
	var/obj/screen/descent/button/B = new
	B.does = does
	return B

/// Returns new words, so many pixels wide and high.
/datum/descent_view/proc/words(wide, high)
	var/obj/screen/descent/words/W = new
	W.maptext_width = wide
	W.maptext_height = high
	return W

/datum/descent_view
	/// Name of a page or panel = the things that are on it.
	var/list/pages = null
	/// Name = the words or button that changes.
	var/list/parts = null
	/// The view the panels were laid out for, and how large it is in pixels.
	var/view = null
	var/wide = 0
	var/high = 0

/// Makes both panels, the calls and the line at the foot of the screen. show_panels() shows what the watcher needs.
/datum/descent_view/proc/make_panels()
	view = view_name()
	var/list/size = getviewsize(owner.shown_view())
	wide = size[1] * 32
	high = size[2] * 32
	parts = list()
	pages = list("caller" = list(), "height" = list(), "lander" = list(), "ground" = list(), "pilot" = list(), "all" = list())
	var/obj/screen/descent/panel/back = new
	back.icon_state = "caller"
	pages["caller"] += put(back, 0, 0)
	var/at = 8
	for (var/page in list("height", "lander", "ground"))
		var/obj/screen/descent/button/B = button(page)
		B.maptext_width = 50
		parts["tab_[page]"] = B
		pages["caller"] += put(B, at, 171)
		at += 51
	// How high they are.
	parts["high"] = put(words(152, 40), 8, 116)
	parts["sinking"] = put(words(152, 60), 8, 50)
	parts["call_height"] = put(button("call_height"), 4, 8)
	parts["call_slow"] = put(button("call_slow"), 85, 8)
	pages["height"] += list(parts["high"], parts["sinking"], parts["call_height"], parts["call_slow"])
	// The tanks and the legs.
	var/obj/screen/descent/panel/bar = new
	bar.icon = 'icons/landing/descent_button.dmi'
	bar.icon_state = "bar"
	bar.layer = 21
	parts["bar"] = put(bar, 8, 118)
	parts["fuel"] = put(words(152, 20), 8, 142)
	parts["legs_say"] = put(words(152, 60), 8, 50)
	parts["call_fuel"] = put(button("call_fuel"), 4, 8)
	parts["legs"] = put(button("legs"), 85, 8)
	pages["lander"] += list(bar, parts["fuel"], parts["legs_say"], parts["call_fuel"], parts["legs"])
	// The chart of the ground.
	var/obj/screen/descent/chart/chart = new
	parts["chart"] = put(chart, 0, 0)
	var/obj/screen/descent/panel/frame = new
	frame.icon_state = "frame"
	frame.layer = 22
	frame.mouse_opacity = 0
	var/obj/screen/descent/panel/cross = new
	cross.icon = 'icons/landing/descent_button.dmi'
	cross.icon_state = "cross"
	cross.layer = 24
	cross.mouse_opacity = 0
	var/obj/screen/descent/panel/spot = new
	spot.icon = 'icons/landing/descent_button.dmi'
	spot.icon_state = "spot"
	spot.layer = 23
	spot.mouse_opacity = 0
	parts["spot"] = put(spot, CHART_MIDDLE_X - 9, CHART_MIDDLE_Y - 9)
	parts["ground_note"] = put(words(156, 22), 6, 30)
	parts["call_ground"] = put(button("call_ground"), 4, 8)
	parts["clear"] = put(button("clear"), 85, 8)
	pages["ground"] += list(chart, put(frame, 0, 0), put(cross, CHART_MIDDLE_X - 9, CHART_MIDDLE_Y - 9), spot, parts["ground_note"], parts["call_ground"], parts["clear"])
	// The pilot's.
	var/obj/screen/descent/panel/left = new
	left.icon_state = "pilot"
	parts["flying"] = put_left(words(152, 18), 8, 71)
	parts["set"] = put_left(words(152, 44), 8, 26)
	parts["slower"] = put_left(button("slower"), 4, 6)
	parts["faster"] = put_left(button("faster"), 85, 6)
	pages["pilot"] += list(put_left(left, 0, 0), parts["flying"], parts["set"], parts["slower"], parts["faster"])
	// What everybody has: the last call, orbital manifest/status, and the launch/ready buttons.
	parts["call"] = place(words(384, 48), wide / 2 - 192, 78)
	parts["who"] = place(words(420, 40), wide / 2 - 210, 176)
	parts["fly"] = place(button("fly"), wide / 2 - 84, 152)
	parts["start"] = place(button("start"), wide / 2 + 4, 152)
	parts["abort"] = place(button("abort"), wide / 2 + 4, 152)
	parts["ready"] = place(button("ready"), wide / 2 + 4, 152)

/// Brings the panels up to date, diffing screen membership against last_shown.
/datum/descent_view/proc/show_panels()
	var/obj/structure/descent_craft/C = craft
	var/flying = C.pilot == watcher
	var/calling = C.calls_out(watcher)
	var/list/shown = list(parts["call"], parts["who"])
	if (calling)
		shown += pages["caller"] + pages[tab]
	if (flying)
		shown += pages["pilot"]
	if (!C.flown() || (flying && C.phase == DESCENT_ORBIT))
		shown += parts["fly"]
	if (C.phase == DESCENT_ORBIT)
		if (flying)
			shown += C.countdown_timer ? parts["abort"] : parts["start"]
		else
			shown += parts["ready"]
	for (var/obj/screen/S in last_shown)
		if (!(S in shown))
			owner.screen -= S
	for (var/obj/screen/S in shown)
		if (!(S in last_shown))
			owner.screen |= S
	last_shown = shown
	for (var/page in list("height", "lander", "ground"))
		var/obj/screen/descent/button/B = parts["tab_[page]"]
		B.label(page == "height" ? "Height" : (page == "lander" ? "Lander" : "Ground"), tab == page, TRUE)
	write("call", C.call_until > world.time ? "[C.call_text]" : "", 20, "#fff4da", "center")
	var/who_text = ""
	if (C.phase == DESCENT_ORBIT)
		var/list/awake = C.hands()
		var/callers_n = max(0, length(awake) - (C.flown() ? 1 : 0))
		var/manifest = "[C.crew_name ? "Crew [C.crew_name] | " : ""]Crew [length(C.crew())]/6"
		if (callers_n > 0)
			manifest += " | Ready [C.ready_count()]/[callers_n]"
		if (C.countdown_timer)
			var/secs = max(1, ceil((C.countdown_until - world.time) / 10))
			who_text = "[manifest]<br>Launching in [secs] s - [flying ? "press Abort to hold" : "strap in"]"
		else if (C.flown())
			who_text = "[manifest]<br>[flying ? "You have the controls. Press Go down when ready." : "[C.pilot.real_name] has the controls. Press Ready when set."]"
		else
			who_text = "[manifest]<br>Take the controls to fly. Others call height, fuel and ground."
	write("who", who_text, 10, "#dcd4c0", "center")
	label("fly", flying ? "Let go" : "Take controls")
	label("start", "Go down", TRUE)
	label("abort", "Abort", TRUE)
	label("ready", (watcher in C.ready_crew) ? "Ready" : "Not ready", (watcher in C.ready_crew))
	if (flying)
		var/set_to = C.sink_rates()[C.sink_step]
		write("flying", "You are flying", 10, "#e8b060")
		write("set", "Sink set to [set_to ? "[set_to] m/s" : "hover"]<br>Drift [round(C.drift(), 0.1)] m/s[C.drift() >= 0.3 ? " [descent_heading(C.drift_x, C.drift_y)]" : ""]<br>Movement keys lean it", 9)
		label("slower", "Slower (Q)")
		label("faster", "Faster (R)")
	if (calling)
		show_page(C)

/// Brings the page of the callers' panel that is up to date.
/datum/descent_view/proc/show_page(obj/structure/descent_craft/C)
	switch (tab)
		if ("height")
			var/left = C.sink > 0.2 ? round(C.height / C.sink) : null
			var/low = C.height < 60
			var/mark_line = "Land at 2 m/s or less"
			if (C.marked)
				var/dx = C.marked[1] - C.ground_x
				var/dy = C.marked[2] - C.ground_y
				var/dist = round(sqrt(dx * dx + dy * dy))
				mark_line = dist <= 2 ? "Over the mark" : "Mark [dist] m [descent_heading(dx, dy)]"
			write("high", "[round(C.height)] m", 30, low && C.sink > 8 ? "#ff9468" : "#f2ead8", "center")
			write("sinking", "[C.sink >= 0 ? "Sinking" : "Rising"] [round(abs(C.sink), 0.1)] m/s<br>[isnull(left) ? "Holding height" : "Ground in [left] s"]<br>[mark_line]", 10, "#dcd4c0", "center")
			label("call_height", "Call height", TRUE)
			label("call_slow", "Slow down!")
		if ("lander")
			var/share = C.fuel_share()
			write("fuel", "Fuel [share]%", 13, share < 25 ? "#ff9468" : "#f2ead8")
			var/obj/screen/S = parts["bar"]
			var/full = max(0.01, share / 100) * 1.9
			S.transform = matrix(full, 0, 40 * (full - 1), 0, 0.7, 0)
			S.color = share < 25 ? "#e0703c" : "#34867f"
			var/ws = C.wind_speed()
			var/wind_line = ws >= 0.05 ? "Wind [round(ws, 0.1)] [descent_heading(C.wind_x, C.wind_y)]" : "Wind calm"
			write("legs_say", "Hover [round(C.fuel / 3.71)] s | [wind_line]<br>[C.legs ? "Legs are down." : "Legs are up - lower to land."]", 10, C.legs ? "#dcd4c0" : "#e8b060")
			label("call_fuel", "Call fuel", TRUE)
			label("legs", C.legs ? "Raise legs" : "Lower legs", !C.legs)
		if ("ground")
			show_chart(C)
			label("call_ground", "Call ground", TRUE)
			label("clear", "Clear mark")

/// Returns a short nearby-feature hint for turf T (polar ice distance and nearest basalt ridge), cached per 8-tile cell.
/datum/descent_view/proc/feature_note(turf/T)
	if (!T)
		return ""
	var/cell = "[round(T.x / 8)],[round(T.y / 8)]"
	if (cell == last_feature_cell)
		return last_feature_note
	last_feature_cell = cell
	var/ice_dist = max(0, 257 - T.y)
	var/ice_text = ice_dist ? "Ice [ice_dist]m N" : "On polar ice"
	var/best_d2 = INFINITY
	var/bx = 0
	var/by = 0
	for (var/dx = -24, dx <= 24, dx += 4)
		for (var/dy = -24, dy <= 24, dy += 4)
			var/turf/N = locate(clamp(T.x + dx, 1, world.maxx), clamp(T.y + dy, 1, world.maxy), T.z)
			if (N && storey_locate_at(/obj/structure/wild/rock/basalt, N, 0))
				var/d2 = dx * dx + dy * dy
				if (d2 < best_d2)
					best_d2 = d2
					bx = dx
					by = dy
	var/rock_text = best_d2 < INFINITY ? " | Ridge [round(sqrt(best_d2))]m [descent_heading(bx, by)]" : ""
	last_feature_note = "[ice_text][rock_text]"
	return last_feature_note

/// Lays the chart so that the tile under the lander is in the middle of its window, and cuts off the rest.
/datum/descent_view/proc/show_chart(obj/structure/descent_craft/C)
	var/obj/screen/S = parts["chart"]
	var/turf/T = C.ground_turf()
	if (T.x != last_chart_x || T.y != last_chart_y)
		last_chart_x = T.x
		last_chart_y = T.y
		var/half = world.maxx / 2
		var/half_y = world.maxy / 2
		S.filters = filter(type = "alpha", icon = 'icons/landing/descent_window.dmi', x = T.x - half, y = T.y - half_y)
		S.transform = matrix(CHART_ZOOM, 0, CHART_MIDDLE_X - half - CHART_ZOOM * (T.x - half), 0, CHART_ZOOM, CHART_MIDDLE_Y - half_y - CHART_ZOOM * (T.y - half_y))
	write("ground_note", feature_note(T), 8, "#dcd4c0", "center")
	var/obj/screen/spot = parts["spot"]
	var/there = C.marked && abs(C.marked[1] - T.x) < CHART_TILES / 2 && abs(C.marked[2] - T.y) < CHART_TILES / 2
	spot.alpha = there ? 255 : 0
	if (there)
		spot.transform = matrix(1, 0, (C.marked[1] - T.x) * CHART_ZOOM, 0, 1, (C.marked[2] - T.y) * CHART_ZOOM)

/// Writes text on the words called name.
/datum/descent_view/proc/write(name, text, size, colour, align)
	var/obj/screen/descent/words/W = parts[name]
	W.write(text, size, colour, align)

/// Labels the button called name.
/datum/descent_view/proc/label(name, text, lit)
	var/obj/screen/descent/button/B = parts[name]
	B.label(text, lit)

#undef PANEL_WIDE
#undef PANEL_HIGH
#undef PILOT_HIGH
#undef PANEL_GAP
#undef CHART_MIDDLE_X
#undef CHART_MIDDLE_Y
#undef CHART_ZOOM
#undef CHART_TILES
#undef PANEL_TEXT
