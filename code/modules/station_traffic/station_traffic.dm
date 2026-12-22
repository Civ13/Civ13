// Station traffic control (Station Crew wave 6; step 3 of the flown station
// shuttle, station_shuttle.dm).
//
// The station shuttle carries a transponder: a traffic console anywhere on the
// station shows where she is, what her autopilot is doing and when she is due,
// with the cargo freighter's call as an inbound strip (station_cargo.dm).
// From the console the bridge can hold her outside the station, clear her in
// again, or wave her off on her approach so she turns back to her holding
// point. A hold runs out by itself after TRAFFIC_HOLD_LIMIT, so newcomers
// riding in are never left out there for good. The escape shuttle is Central
// Command's and is never held.
//
// An approach beacon at the dock guides her autopilot in. With no lit beacon
// near her dock she still comes in, slowly, by eye (STATION_SHUTTLE_BY_EYE).
//
// Cost: nothing runs while nobody reads a console. An open picture is one
// timer a second per console; a hold is one timer. Only the hold and the beacon's switch are saved.

#define TRAFFIC_HOLD_LIMIT (5 MINUTES)
#define TRAFFIC_BEACON_RANGE 12 // tiles from her dock a beacon guides her in from
#define TRAFFIC_LOG_LINES 8
#define TRAFFIC_VIEW_WEST 11 // tiles of the station drawn west of her dock
#define TRAFFIC_VIEW_EAST 11 // tiles of open space drawn east of her holding point, room for her data tag
#define TRAFFIC_VIEW_EDGE 3 // tiles drawn north and south of her box
#define TRAFFIC_VIEW_PX 13 // canvas pixels a tile
#define TRAFFIC_PICTURE_WIDE 585 // the canvas when there is no shuttle to size it by
#define TRAFFIC_PICTURE_TALL 286

/datum/station_traffic
	var/held_by = null // the name of whoever holds the station shuttle outside, or null
	var/tmp/held_at = 0
	var/tmp/hold_timer = null
	var/list/log = list() // the last few lines of what traffic control did

/datum/station_traffic/persistence_runtime_var(key)
	return (key in list("held_at", "hold_timer")) || ..(key)

/// Returns the station's traffic control, made on first use.
/proc/station_traffic()
	var/static/datum/station_traffic/traffic
	if (!traffic)
		traffic = new
	return traffic

/// Returns TRUE while traffic control holds the station shuttle outside.
/proc/station_traffic_holds()
	var/datum/station_traffic/T = station_traffic()
	return !!T.held_by

/datum/station_traffic/proc/note(text)
	log += "[worldtime2text()] [text]"
	if (log.len > TRAFFIC_LOG_LINES)
		log.Cut(1, log.len - TRAFFIC_LOG_LINES + 1)

/// Holds the station shuttle outside the station. One on her approach is waved off back to her holding point.
/// Returns why it cannot, or null.
/datum/station_traffic/proc/hold(who)
	var/datum/station_shift/S = station_shift()
	if (!S)
		return "There is no shuttle service to hold."
	if (held_by)
		return "The station shuttle is already held, by [held_by]."
	if (S.shuttle != "idle")
		return "The escape shuttle has the dock. Central Command's shuttles are never held."
	if (S.ferry == "docked")
		return "The station shuttle is docked. Hold her once she has left."
	held_by = who
	held_at = world.time
	hold_timer = addtimer(CALLBACK(src, PROC_REF(release), "the hold ran out"), TRAFFIC_HOLD_LIMIT, TIMER_STOPPABLE)
	note("[who] held the station shuttle outside.")
	log_game("Station traffic: [who] held the station shuttle.")
	if (S.ferry == "coming")
		wave_off(S)
	else
		S.tell_cabin("Traffic control holds the shuttle outside the station.")
	return null

/// Turns the station shuttle back from her approach to her holding point.
/datum/station_traffic/proc/wave_off(datum/station_shift/S)
	var/datum/station_shuttle/F = station_shuttle()
	S.ferry = "away"
	S.tell_cabin("Traffic control waves the shuttle off. She turns back to wait outside the station.")
	if (!F)
		return
	// Her trip home is dropped, not ended: she has not docked.
	F.on_arrival = null
	F.fly_out(null)

/// Clears the station shuttle in again. Returns why it cannot, or null.
/datum/station_traffic/proc/clear(who)
	if (!held_by)
		return "The station shuttle is not held."
	note("[who] cleared the station shuttle to dock.")
	release(null, who)
	return null

/// Ends the hold. A shuttle already due comes in now; one not due yet keeps her time.
/datum/station_traffic/proc/release(reason, who = null)
	if (!held_by)
		return
	held_by = null
	held_at = 0
	if (hold_timer)
		deltimer(hold_timer)
		hold_timer = null
	if (reason)
		note("The hold ended: [reason].")
	log_game("Station traffic: hold ended ([reason || "cleared by [who]"]).")
	var/datum/station_shift/S = station_shift()
	if (!S)
		return
	S.tell_cabin("Traffic control clears the shuttle to dock.")
	var/datum/station_shuttle/F = station_shuttle()
	if (S.ferry == "away" && !S.ferry_timer && (!F || F.at_holding()))
		S.ferry_docks()

/// Returns the seconds left on the hold, or 0.
/datum/station_traffic/proc/hold_seconds()
	return held_by ? max(0, round((held_at + TRAFFIC_HOLD_LIMIT - world.time) / 10)) : 0

/// Returns what the transponder tells traffic control, in plain words.
/datum/station_traffic/proc/shuttle_status(datum/station_shift/S)
	var/datum/station_shuttle/F = station_shuttle()
	if (!S || !F || F.broken)
		return "No transponder reply from the station shuttle."
	if (S.shuttle == "called" || S.shuttle == "docked")
		return "The station shuttle is cleared off for the escape shuttle."
	if (held_by)
		return "The station shuttle is held outside by [held_by], for [max(1, -round(-hold_seconds() / 60))] more minute\s at most."
	switch (S.ferry)
		if ("docked")
			return "The station shuttle is docked, leaving in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."
		if ("coming")
			return F.by_eye() ? "The station shuttle is on her approach, slowly, with no approach beacon." : "The station shuttle is on her approach."
		if ("away")
			if (!F.at_holding())
				return "The station shuttle is leaving for her holding point."
			if (!S.ferry_timer)
				return "The station shuttle is waiting at her holding point."
			return "The station shuttle is at her holding point, due in [max(1, -round(-S.ferry_seconds() / 60))] minute\s."
	return "The station shuttle is held at Central Command."

/// Returns the cargo freighter's strip, or null when none is called.
/datum/station_traffic/proc/freighter_status()
	var/datum/station_cargo/C = station_cargo()
	if (!C)
		return null
	var/obj/structure/space_freighter/F = C.freighter_craft ? C.freighter_craft.resolve() : null
	var/doing = (F && !QDELETED(F)) ? F.traffic_doing() : ""
	if (doing)
		return "The cargo freighter is [doing]."
	if (!C.freighter_timer)
		return null
	return "The cargo freighter is inbound, due in [max(1, -round(-(C.freighter_due - world.time) / 600))] minute\s."

// ---------------------------------------------------------------- approach beacons

/// Every approach beacon in the world.
/proc/station_approach_beacons()
	var/static/list/beacons = null
	if (!beacons)
		beacons = list()
	return beacons

/// Returns TRUE when a lit approach beacon stands near the dock of shuttle F.
/proc/station_approach_lit(datum/station_shuttle/F)
	if (!F || !F.marker)
		return FALSE
	var/turf/dock = locate(F.marker.dock_x, F.marker.dock_y, F.marker.z)
	if (!dock)
		return FALSE
	for (var/obj/structure/approach_beacon/B in station_approach_beacons())
		if (B.on && !QDELETED(B) && B.z == dock.z && get_dist(B, dock) <= TRAFFIC_BEACON_RANGE)
			return TRUE
	return FALSE

/obj/structure/approach_beacon
	name = "approach beacon"
	desc = "A docking light and radio beacon. The station shuttle's autopilot flies in on it; with it dark she comes in slowly by eye."
	icon = 'icons/obj/structures/ils.dmi'
	icon_state = "localizer"
	anchored = TRUE
	density = TRUE
	var/on = TRUE

/obj/structure/approach_beacon/New()
	..()
	var/list/beacons = station_approach_beacons()
	beacons |= src
	update_icon()

/obj/structure/approach_beacon/Destroy()
	var/list/beacons = station_approach_beacons()
	beacons -= src
	return ..()

/obj/structure/approach_beacon/update_icon()
	icon_state = on ? "localizer" : "localizer_off"

/obj/structure/approach_beacon/examine(mob/user, distance)
	..()
	to_chat(user, SPAN_NOTICE("It is [on ? "lit" : "dark"]."))

/obj/structure/approach_beacon/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	on = !on
	update_icon()
	user.visible_message(SPAN_NOTICE("[user] switches \the [src] [on ? "on" : "off"]."))
	log_game("Station traffic: [key_name(user)] switched an approach beacon [on ? "on" : "off"] at [x],[y].")

// ---------------------------------------------------------------- the console
//
// Using the console opens its picture: the dock end of the station and the
// shuttle's lane out to her holding point drawn on a dark scope, with her
// dock, the approach beacons and the shuttle herself as a blip with a data
// tag. Under it are the status lines, the freighter strip, the Hold and Clear
// buttons (bridge only) and the traffic log. The page is sent once; after
// that one small JSON message a second goes to whoever still has it open,
// and nothing runs once the last reader walks off.

/obj/structure/traffic_console
	name = "traffic control console"
	desc = "Shows where the station shuttle is from her transponder, and inbound cargo freighters. The bridge can hold the shuttle outside the station, wave her off her approach, or clear her in again."
	icon = 'icons/obj/computers.dmi'
	icon_state = "computer"
	anchored = TRUE
	density = TRUE
	var/tmp/list/picture_viewers // those with the picture open
	var/tmp/picture_running = FALSE // the once-a-second update is scheduled

/obj/structure/traffic_console/New()
	..()
	overlays += image('icons/obj/computers.dmi', "radar_screen")

/obj/structure/traffic_console/Destroy()
	picture_shut()
	return ..()

/// Returns everything the console shows, one line each.
/obj/structure/traffic_console/proc/traffic_lines()
	var/datum/station_traffic/T = station_traffic()
	var/datum/station_shift/S = station_shift()
	. = list(T.shuttle_status(S))
	var/datum/station_shuttle/F = station_shuttle()
	if (F && !F.broken)
		. += station_approach_lit(F) ? "The dock's approach beacon is lit." : "The dock's approach beacon is dark."
	var/freighter = T.freighter_status()
	if (freighter)
		. += freighter
	var/contact = station_contact_line() // station_contacts.dm
	if (contact)
		. += contact

/obj/structure/traffic_console/examine(mob/user, distance)
	..()
	for (var/line in traffic_lines())
		to_chat(user, SPAN_NOTICE(line))

/// Returns TRUE when user may give traffic orders: bridge staff and the Captain.
/obj/structure/traffic_console/proc/picture_orders(mob/user)
	return access_allows(user, list("bridge", "command_head"))

/// Returns TRUE while user can read the picture: beside the console and able to act.
/obj/structure/traffic_console/proc/picture_readable(mob/living/user)
	return istype(user) && user.client && !user.incapacitated() && within_reach(user, src)

// Each console has a window of its own, so closing one never closes another's.
/// Returns the name of this console's picture window.
/obj/structure/traffic_console/proc/picture_window()
	var/id = "\ref[src]"
	return "trafficscope[copytext(id, 2, length(id))]"

// The square of the picture: the dock end of the station west of her dock,
// her lane and her holding point, with room beside it for her data tag.
/// Returns the picture's view for shuttle F (x0, y0 = south-west tile, nx, ny = tiles each way, k = pixels a tile, and her dock, box and lane), or null with no shuttle.
/obj/structure/traffic_console/proc/picture_view(datum/station_shuttle/F)
	if (!F || F.broken || !F.marker || !F.body)
		return null
	var/obj/structure/station_shuttle_hull/M = F.marker
	return list("x0" = M.dock_x - TRAFFIC_VIEW_WEST, "y0" = M.dock_y - TRAFFIC_VIEW_EDGE,
		"nx" = TRAFFIC_VIEW_WEST + F.lane + M.width + TRAFFIC_VIEW_EAST, "ny" = M.height + TRAFFIC_VIEW_EDGE * 2,
		"k" = TRAFFIC_VIEW_PX, "dx" = M.dock_x, "dy" = M.dock_y, "w" = M.width, "h" = M.height, "lane" = F.lane)

// One character a tile, rows from the south: "w" a wall of the station, "f"
// its floor, "." open space. On a storey map only her own deck is drawn. Her
// own tiles are left open: she is drawn as the blip.
/// Returns the terrain text of the picture's square.
/obj/structure/traffic_console/proc/picture_terrain(datum/station_shuttle/F, list/view)
	if (!view)
		return ""
	var/list/chars = list()
	var/z0 = F.body.z
	var/deck = F.deck_storey()
	for (var/y = view["y0"] to view["y0"] + view["ny"] - 1)
		for (var/x = view["x0"] to view["x0"] + view["nx"] - 1)
			var/turf/T = locate(x, y, z0)
			var/c = "."
			if (T && !F.body.contains(T))
				if (deck)
					for (var/obj/structure/loft/L in T)
						if (QDELETED(L) || L.storey != deck)
							continue
						if (L.blocks)
							c = "w"
							break
						c = "f"
				else if (T.type != F.body.open_turf)
					c = T.density ? "w" : "f"
			chars += c
	return jointext(chars, "")

// Her data tag: what she is doing, the time that matters now, and flags.
/// Returns the shuttle's tag as list(state, time line, list of flags).
/obj/structure/traffic_console/proc/picture_tag(datum/station_shift/S, datum/station_shuttle/F)
	var/datum/station_traffic/T = station_traffic()
	var/state = "AWAY"
	var/time = ""
	var/list/flags = list()
	if (T.held_by)
		flags += "HELD"
		time = "HOLD ENDS [picture_clock(T.hold_seconds())]"
	if (F.held)
		flags += "LANE BLOCKED"
	if (S.shuttle == "called" || S.shuttle == "docked")
		state = "CLEARED OFF"
	else
		switch (S.ferry)
			if ("docked")
				state = "DOCKED"
				time = "LEAVES [picture_clock(S.ferry_seconds())]"
			if ("coming")
				state = "ON APPROACH"
				time = "ETA [picture_clock(round(abs(F.body.px - F.marker.dock_x) * F.pace / 10))]"
				if (F.by_eye())
					flags += "BY EYE"
			if ("away")
				if (!F.at_holding())
					state = "OUTBOUND"
				else
					state = "HOLDING POINT"
					if (!T.held_by && S.ferry_timer)
						time = "DUE [picture_clock(S.ferry_seconds())]"
			if ("held")
				state = "CENTRAL COMMAND"
	return list(state, time, flags)

/// Returns seconds as minutes:seconds.
/obj/structure/traffic_console/proc/picture_clock(seconds)
	seconds = max(0, round(seconds))
	var/s = seconds % 60
	return "[round(seconds / 60)]:[s < 10 ? "0" : ""][s]"

// s = the shuttle's south-west tile, t = her tag, b = the approach beacons in
// the square as list(x, y, lit), a = a lit beacon guides her in, l = the status lines, f = the freighter
// strip or null, g = the traffic log, h = she is held, o = this reader may
// give orders, c = a contact with no transponder or null.
/// Returns the picture for reader user as a list ready for JSON.
/obj/structure/traffic_console/proc/picture_data(mob/living/user)
	var/datum/station_traffic/T = station_traffic()
	var/datum/station_shift/S = station_shift()
	var/datum/station_shuttle/F = station_shuttle()
	var/list/lines = traffic_lines()
	var/freighter = T.freighter_status()
	if (freighter)
		lines -= freighter
	lines -= station_contact_line() // it has a scope of its own (station_contacts.dm)
	. = list("c" = station_contact(), "l" = lines, "f" = freighter, "g" = T.log, "h" = T.held_by ? 1 : 0, "o" = picture_orders(user) ? 1 : 0, "b" = list())
	var/list/view = picture_view(F)
	if (!view || !S)
		return
	.["s"] = list(F.body.px, F.body.py)
	.["a"] = station_approach_lit(F) ? 1 : 0
	.["t"] = picture_tag(S, F)
	var/list/beacons = list()
	for (var/obj/structure/approach_beacon/B in station_approach_beacons())
		if (QDELETED(B) || B.z != F.body.z)
			continue
		if (B.x < view["x0"] || B.x >= view["x0"] + view["nx"] || B.y < view["y0"] || B.y >= view["y0"] + view["ny"])
			continue
		beacons += list(list(B.x, B.y, B.on ? 1 : 0))
	.["b"] = beacons

/// Opens the picture window for user.
/obj/structure/traffic_console/proc/picture_open(mob/living/user)
	if (!picture_readable(user))
		return FALSE
	var/datum/station_shuttle/F = station_shuttle()
	var/list/view = picture_view(F)
	LAZYINITLIST(picture_viewers)
	picture_viewers |= user
	var/wide = view ? view["nx"] * view["k"] : TRAFFIC_PICTURE_WIDE
	var/tall = view ? view["ny"] * view["k"] : TRAFFIC_PICTURE_TALL
	show_browse(user, picture_page(view, picture_terrain(F, view), picture_data(user)), "window=[picture_window()];size=[max(wide, 480) + 36]x[min(tall + 440, 900)]")
	onclose(user, picture_window(), src)
	if (!picture_running)
		picture_running = TRUE
		addtimer(CALLBACK(src, PROC_REF(picture_turn)), 1 SECOND)
	return TRUE

// Once a second while anyone reads the picture; it stops with the last reader.
/// Sends the picture to its readers and schedules the next turn while any remain.
/obj/structure/traffic_console/proc/picture_turn()
	if (QDELETED(src))
		return
	picture_push()
	if (!length(picture_viewers))
		picture_running = FALSE
		return
	addtimer(CALLBACK(src, PROC_REF(picture_turn)), 1 SECOND)

// Sends the picture to everyone still at the console and closes it for anyone
// who walked off.
/// Updates the picture window of every reader.
/obj/structure/traffic_console/proc/picture_push()
	if (!picture_viewers)
		return
	for (var/mob/living/user in picture_viewers.Copy())
		if (!picture_readable(user))
			picture_viewers -= user
			if (user.client)
				show_browse(user, null, "window=[picture_window()]")
			continue
		user << output(list2params(list("\ref[src]", json_encode(picture_data(user)))), "[picture_window()].browser:upd")
	// A reader who was deleted leaves a null behind.
	picture_viewers -= null

/// Shows text under the buttons of user's picture (an order refused); an empty text clears it.
/obj/structure/traffic_console/proc/picture_note(mob/living/user, text)
	user << output(list2params(list("\ref[src]", text)), "[picture_window()].browser:note")

/// Closes every open picture window.
/obj/structure/traffic_console/proc/picture_shut()
	if (picture_viewers)
		for (var/mob/living/user in picture_viewers)
			if (user.client)
				show_browse(user, null, "window=[picture_window()]")
	picture_viewers = null

/// Gives order ("hold" or "clear") from user at the console. Returns why it was refused, or null.
/obj/structure/traffic_console/proc/picture_order(mob/living/user, order)
	if (!picture_readable(user))
		return "You must stand at the console."
	if (!picture_orders(user))
		return "Only the bridge can give orders here."
	var/datum/station_traffic/T = station_traffic()
	switch (order)
		if ("hold")
			return T.hold(badge_signature(user))
		if ("clear")
			return T.clear(badge_signature(user))
	return null

/obj/structure/traffic_console/Topic(href, href_list)
	if (href_list["close"])
		if (picture_viewers)
			picture_viewers -= usr
		return
	if (href_list["order"])
		var/mob/living/user = usr
		if (!istype(user) || !picture_viewers || !(user in picture_viewers))
			return
		var/why = picture_order(user, href_list["order"])
		picture_push()
		if (user in picture_viewers)
			picture_note(user, why || "")
		else if (why)
			to_chat(user, SPAN_WARNING(why))
		return
	return ..()

/obj/structure/traffic_console/attack_hand(mob/living/user)
	if (!istype(user) || !within_reach(user, src))
		return
	if (!picture_open(user))
		for (var/line in traffic_lines())
			to_chat(user, SPAN_NOTICE(line))

/// Returns the HTML page of the traffic picture.
/obj/structure/traffic_console/proc/picture_page(list/view, terrain, list/data)
	var/list/html = list("<html><head><meta charset='utf-8'><title>Traffic control</title><style>")
	html += "body{background:#17181b;color:#c9ced6;font-family:Verdana,sans-serif;font-size:12px;margin:10px}"
	html += "canvas{display:block;outline:1px solid #3a3d44}"
	html += "#key{margin:8px 0 6px;color:#8f96a1}"
	html += ".k{display:inline-block;width:14px;height:4px;margin:0 5px 2px 12px;vertical-align:middle}.k.f{margin-left:0}.k.c{height:0;border-top:2px dashed #5fb4e6;background:none}"
	html += ".p{margin:0 0 8px;padding:7px 9px;background:#1e2025;border:1px solid #3a3d44}"
	html += ".p h4{margin:0 0 5px;font-size:10px;color:#8f96a1;letter-spacing:1px}"
	html += "#st div{padding:2px 0 2px 8px;margin-bottom:2px;border-left:4px solid #2fd16a;color:#eceef2}#st div.a{border-left-color:#e2a63a}"
	html += "#fr{border-left:4px solid #5fb4e6;color:#eceef2}#fr.n{border-left-color:#3a3d44;color:#8f96a1}"
	html += "#log div{padding:1px 0;color:#aeb4bf}#log span{color:#8f96a1}"
	html += "button{background:#2a2e36;color:#eceef2;border:1px solid #4a4f59;font:bold 11px Verdana,sans-serif;padding:5px 9px;margin:0 6px 0 0;cursor:pointer}"
	html += "button:hover{background:#3a404b;border-color:#8f96a1}button:disabled{color:#5d636e;border-color:#33363d;background:#1e2025;cursor:default}"
	html += "#ro{color:#8f96a1}#note{color:#ffb53d;margin-top:6px;min-height:15px}"
	html += "</style></head><body>"
	html += "<canvas id='m' width='[view ? view["nx"] * view["k"] : TRAFFIC_PICTURE_WIDE]' height='[view ? view["ny"] * view["k"] : TRAFFIC_PICTURE_TALL]'></canvas>"
	html += "<div id='key'><span class='k f' style='background:#2fd16a'></span>station shuttle<span class='k' style='background:#e2a63a'></span>held or by eye"
	html += "<span class='k c'></span>lane<span class='k' style='background:#4a4f59'></span>station</div>"
	html += contact_html() // station_contacts.dm
	html += "<div class='p'><h4>STATION SHUTTLE</h4><div id='st'></div></div>"
	html += "<div class='p' id='fr'></div>"
	html += "<div class='p'><h4>ORDERS</h4><div id='ord'><button id='bh'>Hold the shuttle outside</button><button id='bc'>Clear the shuttle to dock</button></div>"
	html += "<div id='ro'>Only the bridge can give orders here.</div><div id='note'></div></div>"
	html += "<div class='p'><h4>TRAFFIC LOG</h4><div id='log'></div></div><script>"
	html += "var REF=[radar_scope_json("\ref[src]")],V=[radar_scope_json(view)],T=[json_encode(terrain)],D=[radar_scope_json(data)];"
	html += picture_script()
	html += contact_script()
	html += "</script></body></html>"
	return jointext(html, "")

// Client-side drawing. Raw string: no DM interpolation inside. Names are
// drawn with fillText or set with textContent, never as HTML.
/// Returns the browser script of the traffic picture page.
/obj/structure/traffic_console/proc/picture_script()
	return @{"
var cv=document.getElementById('m'),g=cv.getContext('2d'),bg=document.createElement('canvas'),W=cv.width,H=cv.height,K=V?V.k:1,
OK='#2fd16a',WARN='#e2a63a',LANE='rgba(95,180,230,0.7)',AT=null,NT=null;
bg.width=W;bg.height=H;
// Tile edges and centres on the canvas; north is up.
function ex(x){return Math.round((x-V.x0)*K);}
function ey(y){return Math.round(H-(y-V.y0)*K);}
function el(t,txt){var e=document.createElement(t);if(txt!==undefined)e.textContent=txt;return e;}
function wipe(e){while(e.firstChild)e.removeChild(e.firstChild);}
(function(){var b=bg.getContext('2d'),x,y,c,i;b.fillStyle='#0f1013';b.fillRect(0,0,W,H);if(!V)return;
for(y=0;y<V.ny;y++)for(x=0;x<V.nx;x++){c=T.charAt(y*V.nx+x);if(c=='.')continue;b.fillStyle=c=='w'?'#4a4f59':'#26292f';b.fillRect(x*K,H-(y+1)*K,K,K);}
b.strokeStyle='rgba(255,255,255,0.04)';b.lineWidth=1;
for(i=Math.ceil(V.x0/5)*5;i<V.x0+V.nx;i+=5){b.beginPath();b.moveTo(ex(i)+0.5,0);b.lineTo(ex(i)+0.5,H);b.stroke();}
for(i=Math.ceil(V.y0/5)*5;i<V.y0+V.ny;i+=5){b.beginPath();b.moveTo(0,ey(i)+0.5);b.lineTo(W,ey(i)+0.5);b.stroke();}})();
function label(s,x,y,col,al){g.font='bold 10px Verdana,sans-serif';g.textAlign=al||'left';g.textBaseline='middle';g.fillStyle=col;g.fillText(s,x,y);}
// Her dock, her holding point and the lane between them.
function lane(){var my=(ey(V.dy)+ey(V.dy+V.h))/2,x1=ex(V.dx),x2=ex(V.dx+V.lane),w=V.w*K,h=V.h*K,top=ey(V.dy+V.h);
g.save();g.strokeStyle=LANE;g.lineWidth=1.5;g.setLineDash([7,6]);g.beginPath();g.moveTo(x1+w/2,my);g.lineTo(x2+w/2,my);g.stroke();
g.setLineDash([4,4]);g.lineWidth=1;g.strokeStyle='rgba(236,238,242,0.55)';g.strokeRect(x1+0.5,top+0.5,w-1,h-1);
g.strokeStyle='rgba(95,180,230,0.55)';g.strokeRect(x2+0.5,top+0.5,w-1,h-1);g.restore();
label('DOCK',x1+w/2,top-9,'#aeb4bf','center');label('HOLDING POINT',x2+w/2,top-9,'rgba(95,180,230,0.9)','center');}
function beacons(){var i,b,x,y,p=(new Date().getTime()%1600)/1600;
for(i=0;i<D.b.length;i++){b=D.b[i];x=ex(b[0])+K/2;y=ey(b[1])-K/2;g.save();
if(b[2]){g.strokeStyle='rgba(47,209,106,'+(0.7*(1-p))+')';g.lineWidth=1.5;g.beginPath();g.arc(x,y,4+p*14,0,7);g.stroke();g.shadowColor=OK;g.shadowBlur=8;g.fillStyle=OK;}
else g.fillStyle='#6b717c';
g.beginPath();g.moveTo(x,y-5);g.lineTo(x+5,y);g.lineTo(x,y+5);g.lineTo(x-5,y);g.closePath();g.fill();g.restore();
label(b[2]?'BEACON LIT':'BEACON DARK',x-9,y,b[2]?OK:WARN,'right');}}
// The shuttle: her hull, nose north, and the blip of her transponder.
function ship(){if(!D.s||!AT)return;var t=D.t,warn=t[2].length>0,col=warn?WARN:OK,x=(AT[0]-V.x0)*K,y=H-(AT[1]-V.y0+V.h)*K,w=V.w*K,h=V.h*K;
g.save();g.translate(x,y);g.fillStyle=warn?'rgba(226,166,58,0.16)':'rgba(47,209,106,0.16)';g.strokeStyle=col;g.lineWidth=1.5;
g.beginPath();g.moveTo(w*0.34,h*0.02);g.lineTo(w*0.66,h*0.02);g.lineTo(w*0.92,h*0.2);g.lineTo(w*0.92,h*0.84);g.lineTo(w*0.76,h*0.93);g.lineTo(w*0.24,h*0.93);g.lineTo(w*0.08,h*0.84);g.lineTo(w*0.08,h*0.2);g.closePath();g.fill();g.stroke();
g.shadowColor='rgba(255,255,255,0.9)';g.shadowBlur=7;g.fillStyle='#ffffff';g.beginPath();g.arc(w/2,h/2,4,0,7);g.fill();g.restore();
// The data tag beside her: name, state, time, flags.
var L=['STATION SHUTTLE',t[0]],i,tw=0,th,tx,ty;if(t[1])L.push(t[1]);if(warn)L.push(t[2].join('  '));
g.font='bold 12px Verdana,sans-serif';tw=g.measureText(L[0]).width;g.font='bold 10px Verdana,sans-serif';for(i=1;i<L.length;i++)tw=Math.max(tw,g.measureText(L[i]).width);
tw+=14;th=7+13*L.length;tx=x+w+10;if(tx+tw>W-4)tx=x-10-tw;ty=Math.max(4,Math.min(H-th-4,y+h/2-th/2));
g.strokeStyle=col;g.lineWidth=1;g.beginPath();g.moveTo(x+w/2,y+h/2);g.lineTo(tx<x?tx+tw:tx,ty+th/2);g.stroke();
g.fillStyle=col;g.fillRect(tx,ty,tw,th);g.fillStyle='#10161a';g.textAlign='left';g.textBaseline='top';
g.font='bold 12px Verdana,sans-serif';g.fillText(L[0],tx+7,ty+4);g.font='bold 10px Verdana,sans-serif';for(i=1;i<L.length;i++)g.fillText(L[i],tx+7,ty+6+13*i);}
function hud(){g.fillStyle='#8f96a1';g.font='bold 11px Verdana,sans-serif';g.textAlign='right';g.textBaseline='alphabetic';g.fillText('N',W-14,24);g.strokeStyle='#8f96a1';g.lineWidth=1.5;g.beginPath();g.moveTo(W-18,20);g.lineTo(W-18,10);g.lineTo(W-21,14);g.moveTo(W-18,10);g.lineTo(W-15,14);g.stroke();
var bx=W-14-5*K,by=H-12;g.strokeStyle='#c9ced6';g.lineWidth=2;g.beginPath();g.moveTo(bx,by-5);g.lineTo(bx,by);g.lineTo(bx+5*K,by);g.lineTo(bx+5*K,by-5);g.stroke();
g.fillStyle='#c9ced6';g.font='bold 10px Verdana,sans-serif';g.textAlign='left';g.textBaseline='bottom';g.fillText('5 tiles',bx+6,by-3);}
function draw(){g.drawImage(bg,0,0);
if(!V||!D.s){g.fillStyle='#ffb53d';g.font='bold 13px Verdana,sans-serif';g.textAlign='center';g.textBaseline='middle';g.fillText('NO TRANSPONDER REPLY',W/2,H/2);return;}
// She glides between the positions the console is told once a second.
if(!AT)AT=[D.s[0],D.s[1]];else{AT[0]+=(D.s[0]-AT[0])*0.2;AT[1]+=(D.s[1]-AT[1])*0.2;if(Math.abs(D.s[0]-AT[0])<0.02)AT[0]=D.s[0];if(Math.abs(D.s[1]-AT[1])<0.02)AT[1]=D.s[1];}
lane();beacons();ship();hud();}
function order(o){return function(){location.href='byond://?src='+REF+';order='+o;};}
function panels(){var S=document.getElementById('st'),F=document.getElementById('fr'),G=document.getElementById('log'),i,d,n;
wipe(S);for(i=0;i<D.l.length;i++){d=el('div',D.l[i]);if(D.t&&(i==0?D.t[2].length:!D.a))d.className='a';S.appendChild(d);}
wipe(F);F.className=D.f?'p':'p n';F.appendChild(el('h4','CARGO FREIGHTER'));F.appendChild(el('div',D.f||'No cargo freighter is inbound.'));
document.getElementById('ord').style.display=D.o?'block':'none';document.getElementById('ro').style.display=D.o?'none':'block';
document.getElementById('bh').disabled=!!D.h;document.getElementById('bc').disabled=!D.h;
wipe(G);if(!D.g.length)G.appendChild(el('span','Nothing yet.'));for(i=D.g.length-1;i>=0;i--)G.appendChild(el('div',D.g[i]));}
function upd(ref,s){if(ref!=REF)return;try{D=JSON.parse(s);}catch(e){return;}panels();}
function note(ref,s){if(ref!=REF)return;document.getElementById('note').textContent=s;if(NT)clearTimeout(NT);NT=s?setTimeout(function(){document.getElementById('note').textContent='';},12000):null;}
document.getElementById('bh').onclick=order('hold');document.getElementById('bc').onclick=order('clear');
panels();draw();setInterval(draw,80);
"}

#undef TRAFFIC_HOLD_LIMIT
#undef TRAFFIC_BEACON_RANGE
#undef TRAFFIC_LOG_LINES
#undef TRAFFIC_VIEW_WEST
#undef TRAFFIC_VIEW_EAST
#undef TRAFFIC_VIEW_EDGE
#undef TRAFFIC_VIEW_PX
#undef TRAFFIC_PICTURE_WIDE
#undef TRAFFIC_PICTURE_TALL
