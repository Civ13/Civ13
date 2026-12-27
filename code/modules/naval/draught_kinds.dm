// ============================================================
// Kinds of sheet a ship's draught can carry (docs/ship-draught.md)
// ------------------------------------------------------------
// Each kind is a design code prefix with its own datum, reader and rules: a
// ship (ship_draught.dm), a submarine (sub_draught.dm) or a land
// vehicle or plane (craft/vehicle_draught.dm), an airship (air_draught.dm), a train (1713/train_draught.dm), a railway (1713/rail_plan.dm), a space
// station (space/station_plan.dm), a spacecraft (space/spacecraft_plan.dm), a rocket (space/rocket_plan.dm) or a house (game/objects/house_plan.dm). A new kind of
// planner (a spaceship, a rocket, a station) is one more row here with its
// own reader, a take proc on the sheet and its own window.
//
//   "name"  what it is called in the log and in messages
//   "max"   the longest code it accepts
//   "read"  the proc that reads its code into a datum, or null
//   "take"  the sheet's proc that keeps that datum on it
//   "title" what the export pop-up calls the sheet
//   "open"  the sheet's proc that opens its designer window
//   "window" that window's id, closed when an import switches kind
//   "menu"  (optional) the sheet's proc that shows its action menu when drawn
//   "age"   (optional) the earliest age whose blank sheet offers this kind;
//           an import before it is refused the same way
//
// Every kind is exported and imported the same way (docs/design-codes.md):
// the sheet menu's "Export its design code" / "Import a design code", and the
// same pair of buttons in every designer window (draught_export/draught_import).
// ============================================================

// Built by a proc: the world's global initialiser is near BYOND's size limit
// for one procedure, and a call costs it far less than the nested lists.
var/global/list/draught_kinds = draught_kinds_list()

/// Returns the table of design sheet kinds, with their names, titles, code limits and handlers.
/proc/draught_kinds_list()
	return list(
		"SHIP" = list("name" = "ship", "title" = "Ship sheet", "max" = DESIGN_CODE_SHIP_MAX, "read" = /proc/ship_draught_from_code, "take" = "take", "open" = "open_designer", "window" = "ship_designer"),
		"SUB" = list("name" = "submarine", "title" = "Submarine sheet", "max" = DESIGN_CODE_SUB_MAX, "read" = /proc/sub_draught_from_code, "take" = "take_sub", "open" = "open_sub_designer", "window" = "sub_designer", "menu" = "sub_sheet_menu"),
		"CAR" = list("name" = "vehicle", "title" = "Vehicle sheet", "max" = DESIGN_CODE_CAR_MAX, "read" = /proc/vehicle_draught_from_code, "take" = "take_vehicle", "open" = "open_vehicle_designer", "window" = "vehicle_designer", "menu" = "vehicle_sheet_menu"),
		"AIR" = list("name" = "airship", "title" = "Airship sheet", "max" = DESIGN_CODE_AIR_MAX, "read" = /proc/air_draught_from_code, "take" = "take_air", "open" = "open_air_designer", "window" = "air_designer", "menu" = "air_sheet_menu"),
		"WATER" = list("name" = "waterworks", "title" = "Waterworks plan", "max" = DESIGN_CODE_WATER_MAX, "read" = /proc/waterworks_plan_from_code, "take" = "take_waterworks", "open" = "open_waterworks_designer", "window" = "waterworks_designer", "menu" = "waterworks_sheet_menu"),
		"HOUSE" = list("name" = "house", "title" = "House plan", "max" = DESIGN_CODE_HOUSE_MAX, "read" = /proc/house_plan_from_code, "take" = "take_house", "open" = "open_house_designer", "window" = "house_designer", "menu" = "house_sheet_menu"),
		"HARBOR" = list("name" = "harbor", "title" = "Harbor plan", "max" = 48, "read" = /proc/harbor_plan_from_code, "take" = "take_harbor", "open" = "open_harbor_designer", "window" = "harbor_designer", "menu" = "harbor_sheet_menu"),
		"MECH" = list("name" = "contraption", "title" = "Contraption plan", "max" = DESIGN_CODE_MECH_MAX, "read" = /proc/contraption_plan_from_code, "take" = "take_contraption", "open" = "open_contraption_designer", "window" = "contraption_designer", "menu" = "contraption_sheet_menu"),
		"RAIL" = list("name" = "railway", "title" = "Rail plan", "max" = DESIGN_CODE_RAIL_MAX, "read" = /proc/rail_plan_from_code, "take" = "take_rail", "open" = "open_rail_designer", "window" = "rail_designer", "menu" = "rail_sheet_menu"),
		"TRAIN" = list("name" = "train", "title" = "Train sheet", "max" = DESIGN_CODE_TRAIN_MAX, "read" = /proc/train_draught_from_code, "take" = "take_train", "open" = "open_train_designer", "window" = "train_designer", "menu" = "train_sheet_menu"),
		"STATION" = list("name" = "space station", "title" = "Station plan", "max" = DESIGN_CODE_STATION_MAX, "read" = /proc/station_plan_from_code, "take" = "take_station", "open" = "open_station_designer", "window" = "station_designer", "menu" = "station_sheet_menu", "age" = ORBIT_MIN_AGE),
		"SEABASE" = list("name" = "underwater base", "title" = "Base plan", "max" = DESIGN_CODE_SEABASE_MAX, "read" = /proc/seabase_plan_from_code, "take" = "take_seabase", "open" = "open_seabase_designer", "window" = "seabase_designer", "menu" = "seabase_sheet_menu", "age" = ORBIT_MIN_AGE),
		"CRAFT" = list("name" = "spacecraft", "title" = "Spacecraft plan", "max" = DESIGN_CODE_CRAFT_MAX, "read" = /proc/spacecraft_plan_from_code, "take" = "take_spacecraft", "open" = "open_spacecraft_designer", "window" = "spacecraft_designer", "menu" = "spacecraft_sheet_menu", "age" = ORBIT_MIN_AGE),
		"ROCKET" = list("name" = "rocket", "title" = "Rocket sheet", "max" = DESIGN_CODE_ROCKET_MAX, "read" = /proc/rocket_plan_from_code, "take" = "take_rocket", "open" = "open_rocket_designer", "window" = "rocket_designer", "menu" = "rocket_sheet_menu", "age" = ORBIT_MIN_AGE),
	)

// The longest code any kind of sheet accepts.
/// Returns the longest design code length of any design kind.
/proc/draught_code_max()
	. = 0
	for (var/kind in draught_kinds)
		var/list/K = draught_kinds[kind]
		. = max(., K["max"])

// Where a designer page's answers go when it is open outside the game (agent_discord_plan.dm).
/datum/design_desk
	var/list/calls = list() // list(function, text) in the order they were made

/// Calls page function fn with text in user's designer window, or notes the call when user is a design desk.
/proc/design_window_call(user, window, fn, text)
	if (istype(user, /datum/design_desk))
		var/datum/design_desk/desk = user
		desk.calls += list(list(fn, text))
		return
	user << output(isnull(text) ? null : list2params(list(text)), "[window].browser:[fn]")

var/global/design_any_age = FALSE // set only while a page outside the game is answered

/// Returns the age designs are checked against: the land's, or a late one for a page open outside the game.
/proc/design_age()
	return design_any_age || !map ? 99 : map.ordinal_age

// The kind row for the code on the sheet, or null.
/// Returns the kind table row for the drawn design code, or null when nothing is drawn.
/obj/item/ship_draught/proc/draught_kind_row()
	return draught_code ? draught_kinds[design_code_kind(draught_code)] : null

// Shows the code on the sheet ready to copy.
/// Shows H the design code of this sheet for export under plan_name.
/obj/item/ship_draught/proc/draught_export(mob/living/human/H, plan_name)
	var/list/K = draught_kind_row()
	if (!K)
		to_chat(H, SPAN_WARNING("There is nothing drawn on the sheet to export."))
		return
	design_code_show(H, "[K["title"]]: [plan_name]", draught_code, "Import it into any design sheet to draw the same [K["name"]].")

// Imports a pasted code onto the sheet (any kind in draught_kinds). The code
// is read by the same proc the designer window saves through, so an imported
// plan is held to exactly the rules of one drawn by hand, and its checks are
// shown the way the window shows them. Returns the kind row taken, or null.
/// Asks H for a pasted design code and imports it into this sheet. Returns the kind row or null.
/obj/item/ship_draught/proc/draught_import(mob/living/human/H, datum/callback/recheck = null)
	var/client/connection = H?.client
	var/expected_code = draught_code
	var/datum/admission = persistence_admission_identity
	var/typed = design_code_ask(H, name, "Paste a ship, submarine, vehicle, airship, train, railway, space station, spacecraft, underwater base, rocket, harbor, contraption, house or waterworks design code (C13SHIP/..., C13SUB/..., C13CAR/..., C13AIR/..., C13TRAIN/..., C13STATION/..., C13CRAFT/..., C13SEABASE/..., C13ROCKET/..., C13RAIL/..., C13HARBOR/..., C13MECH/..., C13HOUSE/... or C13WATER/...). It replaces what is drawn on this sheet.", draught_code_max())
	if (!typed || QDELETED(src) || QDELETED(H) || !(sketch_for(H) || (src in H.get_contents())) || (recheck && !recheck.Invoke()))
		return null
	// The prompt can outlive the holder, connection or another edit of the sheet.
	if (H.incapacitated() || H.client != connection || (connection && connection.mob != H) || draught_code != expected_code || persistence_admission_changed(admission))
		return null
	var/kind = design_code_kind(typed)
	if (kind == "HARBOR" || design_code_kind(expected_code) == "HARBOR")
		if (!harbor_can_draw(H, src))
			return null
	if (kind == "MECH" && (!connection || !ship_designer_can_draw(H, src) || !in_hand(H)))
		return null
	var/list/K = draught_kinds[kind]
	if (K && length(typed) > K["max"])
		K = null
	var/datum/D = K ? call(K["read"])(typed) : null
	if (!D)
		to_chat(H, SPAN_WARNING(design_code_refusal(typed, K ? kind : "SHIP")))
		return null
	if (K["age"] && !draught_age_available(H, K["age"]))
		to_chat(H, SPAN_WARNING("Nobody in this age could build [design_code_kind_name(kind)]."))
		qdel(D)
		return null
	call(src, K["take"])(D)
	on_saved(H)
	design_code_log(H, K["name"], name, typed)
	to_chat(H, SPAN_NOTICE("You draw the [D:name] on the sheet."))
	var/datum/design_report/R = D:check_design()
	if (R)
		var/list/lines = R.chat_lines()
		if (R.blocked())
			to_chat(H, SPAN_WARNING("As drawn it cannot be built yet:"))
		for (var/line in lines)
			to_chat(H, line)
		qdel(R)
	qdel(D)
	return K

// The Import button in a designer window: imports onto the sheet, then shows
// it in the right window (another kind's window when the code is another kind).
/// Imports a design code for H and reopens the window named from_window for the new kind.
/obj/item/ship_draught/proc/draught_import_in_window(mob/living/human/H, from_window, datum/callback/recheck = null)
	var/list/K = draught_import(H, recheck)
	if (!K)
		return
	if (K["window"] != from_window)
		show_browse(H, null, "window=[from_window]")
	call(src, K["open"])(H)

// ---- Shared chunked byond:// upload helpers ----
// Keeps long design codes (train, airship, vehicle, ship, house, rail) safely
// under IE/Trident's 2,083-character URL cap even when heavily percent-encoded,
// while matching the begin/part/end protocol read by Discord Activity's
// plan-page.js (<topic>=begin|part|end -> <topic>Ack).

/// Returns the maximum raw characters sent per chunked designer upload part.
/proc/designer_upload_part_size()
	return 650

/// Handles one chunked upload step ("begin", "part", "end") for a designer window.
/// Returns list("mode", "code", "name") when a complete code arrives, or null while
/// waiting for more parts or after sending an error status.
/proc/designer_upload_handle(list/upload_state, list/href_list, action, max_code, list/allowed_modes, user, window, ack_fn, status_fn)
	var/part_size = designer_upload_part_size()
	switch (action)
		if ("begin")
			upload_state.Cut()
			var/n = istext(href_list["n"]) ? text2num(href_list["n"]) : null
			var/max_parts = CEILING(max_code / part_size, 1)
			var/mode = href_list["mode"]
			if (!isnum(n) || n < 1 || n > max_parts || n != round(n) || !istext(mode) || !(mode in allowed_modes))
				design_window_call(user, window, status_fn, "The drawing could not be sent.")
				design_window_call(user, window, ack_fn, "-1")
				return null
			upload_state["parts"] = list()
			upload_state["count"] = n
			upload_state["mode"] = mode
			upload_state["name"] = istext(href_list["name"]) ? href_list["name"] : ""
			design_window_call(user, window, ack_fn, "0")
			return null
		if ("part")
			var/list/parts = upload_state["parts"]
			var/i = istext(href_list["i"]) ? text2num(href_list["i"]) : null
			var/d = href_list["d"]
			if (!islist(parts) || !isnum(i) || i != parts.len || i >= upload_state["count"] || !istext(d) || length(d) > part_size)
				upload_state.Cut()
				design_window_call(user, window, status_fn, "The drawing could not be sent.")
				design_window_call(user, window, ack_fn, "-1")
				return null
			parts += d
			design_window_call(user, window, ack_fn, "[i + 1]")
			return null
		if ("end")
			var/list/parts = upload_state["parts"]
			var/count = upload_state["count"]
			var/mode = upload_state["mode"]
			var/name = upload_state["name"]
			upload_state.Cut()
			if (!islist(parts) || parts.len != count)
				design_window_call(user, window, status_fn, "The drawing could not be sent.")
				return null
			var/code = jointext(parts, "")
			if (length(code) > max_code)
				design_window_call(user, window, status_fn, "The drawing could not be read.")
				return null
			return list("mode" = mode, "code" = code, "name" = name)
	return null

/// Returns the shared ES5 chunked upload helper script embedded by designers at @@UPLOAD@@.
/proc/designer_upload_script()
	return @{"function designerUploader(ref,topic,partSize,maxLen,onBusy,onOver,onDone){
var parts=null,busy=0,dirty=false;
function go(q){window.location='byond://?src='+ref+'&'+q;}
function waiting(){return parts!==null&&new Date().getTime()-busy<4000;}
function send(mode,code,name){
if(waiting()){if(mode!='preview'&&onBusy)onBusy();dirty=true;return false;}
if(maxLen&&code.length>maxLen){if(onOver)onOver();return false;}
parts=[];for(var j=0;j<code.length;j+=partSize)parts.push(code.substring(j,j+partSize));
if(!parts.length)parts.push('');
busy=new Date().getTime();dirty=false;
go(topic+'=begin&n='+parts.length+'&mode='+encodeURIComponent(mode)+'&name='+encodeURIComponent(name||''));
return true;}
function ack(n){n=parseInt(n,10);if(isNaN(n)||n<0){parts=null;return;}if(!parts)return;if(n<parts.length){go(topic+'=part&i='+n+'&d='+encodeURIComponent(parts[n]));return;}parts=null;go(topic+'=end');}
function done(){parts=null;if(dirty){dirty=false;if(onDone)onDone();}}
function cancel(){parts=null;dirty=false;}
return {send:send,ack:ack,done:done,cancel:cancel};
}"}

/// Injects JSON data (and optional shared chunked upload script at @@UPLOAD@@) into a designer page template.
/proc/designer_page_render(page, list/data, with_upload = FALSE)
	var/rendered = page
	if (with_upload)
		var/list/up = splittext(rendered, "@@UPLOAD@@")
		if (up.len == 2)
			rendered = up[1] + designer_upload_script() + up[2]
	var/list/halves = splittext(rendered, "@@DATA@@")
	return halves[1] + json_encode(data) + halves[2]
