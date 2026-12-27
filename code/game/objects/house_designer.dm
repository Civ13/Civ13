// ============================================================
// The house designer (docs/house-plans.md)
// ------------------------------------------------------------
// Hold a blank ship's draught (or a house plan) and a pen or pencil and
// choose to draw a house: a window shows one storey of the plan at a time as
// a floor plan on the sheet, north to the top. A wall, door, window, pillar,
// stairs, floor or roofing is picked from the palette and clicked or dragged
// onto tiles; with "Drag a box" a drag draws the outline of a room (walls) or
// fills it (floors, roofs, the eraser). The storey buttons step between the
// ground floor and the storeys above it, where the walls of the storey below
// show through faintly so the next walls can be stood on them.
//
// Every change goes to the server, which reads it as a design code and
// answers with the plan's own figures and checks (house_plan_checks.dm), so
// the window never disagrees with the sheet. Save keeps the drawing on the
// sheet. The Part panel says what the picked (or pointed at) part is, what it
// is for and how it is built (DATA.HELP); the Checks panel lists the findings
// and rings their tiles, switching to their storey; the Notes panel holds the
// notes pinned to tiles.
//
// The sheet is drawn on a canvas with plan symbols, not sprites: a wall is a
// filled tile, a door its swing, a pillar a disc, roofing a hatch.
//
// "Plan a room" (room_plans.dm) puts a panel in the place of the palette: what
// the room is for, its size, the way its door faces, timber or stone walls and
// whether the furniture is all wooden. Each pick draws the room on the sheet in
// place of what was there, and "Another layout" steps through its layouts.
// "Use this room" keeps it, with the earlier drawing one undo step back;
// "Cancel" puts the earlier drawing back.
//
// A part's markers (craft/design_marks.dm: today that it blocks the way) show
// on its palette button, in the Part panel and, for furniture, in the corner
// of its tile on the sheet; the key under the sheet names them. Walls, windows
// and pillars carry no marker on the sheet, where they plainly fill their tile.
//
// The page is house_designer_page() with the shared marker script at @@MARKS@@
// and one block of data at @@DATA@@:
//   REF       this designer's ref, for the window's links
//   SIDE      the tiles of the sheet each way
//   STOREYS   the storeys a plan holds
//   PART      the characters of one upload part
//   MAX       the longest code a plan may have
//   NOTES     the most notes a plan holds; NOTELEN the characters of one
//   PIECES    list(key, name, kind, storeys it carries, tiles it reaches,
//             masonry, and for a brace: tiles out from its wall, storeys it
//             adds, tiles its wall then reaches, then its marker ids)
//   FLOORS    list(key, name, foundation, cellar only)
//   ROOFS     list(key, name)
//   FURN      the furniture: list(key, name, list(marker id, ...))
//   MARKS     the kinds of marker: list(id, name) (craft/design_marks.dm)
//   START     the plan (storey 0 is the cellar): list(name, list(list(storey, x, y, floor, piece, roof, furniture), ...),
//             list(list(storey, x, y, note), ...), list(storey laid as a loft, ...))
//   EXAMPLES  ready-made plans in the same form
//   ROOMS     the choices of "Plan a room" (room_plan_choices() in room_plans.dm)
//   PLANROOM  1 to open with "Plan a room" shown
//   HELP      the part book: key -> list(what, use, how)
// A drawing can be longer than one link holds, so the window sends it in
// parts: ?src=REF;house=begin;n=<parts>;mode=preview|save|export (or house=import);name=<name>, then
// house=part;i=<index>;d=<text> for each as the server acknowledges the last
// (houseAck), then house=end. The server answers with housePlan(json of
// house_designer_answer()), houseStatus(text) and, after a save, houseSaved().
// "Plan a room" asks with ?src=REF;house=room;kind=<id>;size=<id>;layout=<n from 0>;side=<S|N|E|W>;stone=<0|1>;wooden=<0|1>
// and is answered with houseRoom(json of list("sheet" = a plan as START, "layout", "layouts"), or null).
// ============================================================

#define HOUSE_DESIGNER_WINDOW "house_designer"
#define HOUSE_DESIGNER_PART 900 /// characters per upload part
#define HOUSE_DESIGNER_PREVIEW_GAP 3 /// deciseconds between answers per drawer

// mob -> /datum/house_designer. A proc with a static list, not a global:
// the world's global init proc has no room for more.
/// Returns the list of open house designer sessions.
/proc/house_designers()
	var/static/list/open
	if (!open)
		open = list()
	return open

/datum/house_designer
	var/mob/living/human/drawer = null
	var/obj/item/ship_draught/sheet = null
	var/list/upload_parts = null
	var/upload_count = 0
	var/upload_mode = null
	var/upload_name = null
	var/last_preview = null
	var/last_room = null /// when a ready room was last sent
	var/first = 1 /// the storey the window opens on
	var/rooms = FALSE /// opens with "Plan a room" shown

/datum/house_designer/Destroy()
	var/list/open = house_designers()
	if (drawer && open[drawer] == src)
		open -= drawer
	drawer = null
	sheet = null
	upload_parts = null
	return ..()

/// Opens the house designer for H when they hold the sheet and a writing tool, refusing if the sheet holds another drawing. first is the storey shown first; rooms opens it with "Plan a room" shown.
/obj/item/ship_draught/proc/open_house_designer(mob/living/human/H, first = 1, rooms = FALSE)
	if (!ship_designer_can_draw(H, src))
		to_chat(H, SPAN_WARNING("Hold the sheet and a pen or pencil to draw on it."))
		return
	if (draught_code && !house_plan_kind())
		to_chat(H, SPAN_WARNING("The sheet already holds another drawing."))
		return
	var/datum/house_plan/D = house_plan()
	if (open_design_planner_tgui(H, "HOUSE", D))
		if (D)
			qdel(D)
		return
	var/list/open = house_designers()
	var/datum/house_designer/old = open[H]
	if (old)
		qdel(old)
	var/datum/house_designer/A = new
	A.drawer = H
	A.sheet = src
	if (isnum(first) && first >= 0 && first <= HOUSE_PLAN_STOREYS)
		A.first = round(first)
	A.rooms = rooms
	open[H] = A
	if (!D)
		D = new
	show_browse(H, house_designer_html(A, D), "window=[HOUSE_DESIGNER_WINDOW];size=1180x760")
	onclose(H, HOUSE_DESIGNER_WINDOW, A)
	house_designer_stats(H, D)
	qdel(D)

/// A plan for the window: list(name, tiles, notes, storeys laid as lofts).
/proc/house_designer_sheet(datum/house_plan/D)
	var/list/tiles = list()
	for (var/s = 0, s <= HOUSE_PLAN_STOREYS, s++)
		for (var/y = 1, y <= HOUSE_PLAN_SIDE, y++)
			for (var/x = 1, x <= HOUSE_PLAN_SIDE, x++)
				if (!D.cell(s, x, y))
					continue
				var/floor = D.floor_key(s, x, y)
				var/piece = D.piece_key(s, x, y)
				var/roof = D.roof_key(s, x, y)
				var/furniture = D.furniture_key(s, x, y)
				tiles += list(list(s, x, y, floor ? floor : "", piece ? piece : "", roof ? roof : "", furniture ? furniture : ""))
	var/list/pinned = list()
	for (var/list/N in D.notes)
		pinned += list(N.Copy())
	var/list/laid = list()
	for (var/s = 2, s <= HOUSE_PLAN_STOREYS, s++)
		if (D.is_loft(s))
			laid += s
	return list(D.name, tiles, pinned, laid)

/// Returns the data list sent to the house designer window for designer A and plan D.
/proc/house_designer_data(datum/house_designer/A, datum/house_plan/D)
	var/list/pieces = list()
	var/list/table = house_plan_pieces()
	for (var/key in table)
		var/list/row = table[key]
		pieces += list(list(key, row["name"], row["kind"], row["tier"], row["reach"], row["masonry"] ? 1 : 0, row["distance"] || 0, row["plus"] || 0, row["brace_reach"] || 0, house_plan_marks(row)))
	var/list/floors = list()
	table = house_plan_floors()
	for (var/key in table)
		floors += list(list(key, table[key]["name"], table[key]["foundation"] ? 1 : 0, table[key]["cellar"] ? 1 : 0))
	var/list/roofs = list()
	table = house_plan_roofs()
	for (var/key in table)
		roofs += list(list(key, table[key]["name"]))
	var/list/furniture = list()
	table = house_plan_furniture()
	for (var/key in table)
		furniture += list(list(key, table[key]["name"], house_plan_marks(table[key])))
	var/list/examples = list()
	for (var/datum/house_plan/E in house_plan_examples())
		examples += list(house_designer_sheet(E))
		qdel(E)
	return list(
		"REF" = A ? "\ref[A]" : "",
		"SIDE" = HOUSE_PLAN_SIDE,
		"STOREYS" = HOUSE_PLAN_STOREYS,
		"PART" = HOUSE_DESIGNER_PART,
		"MAX" = DESIGN_CODE_HOUSE_MAX,
		"NOTES" = HOUSE_PLAN_NOTES_MAX,
		"NOTELEN" = HOUSE_PLAN_NOTE_LENGTH,
		"PIECES" = pieces,
		"FLOORS" = floors,
		"ROOFS" = roofs,
		"FURN" = furniture,
		"MARKS" = design_marks_data(),
		"START" = house_designer_sheet(D),
		"FIRST" = A ? A.first : 1,
		"EXAMPLES" = examples,
		"ROOMS" = room_plan_choices(),
		"PLANROOM" = A && A.rooms ? 1 : 0,
		"HELP" = design_part_help_for("house_plan"),
	)

/// Returns the house designer page with the data for A and D filled in.
/proc/house_designer_html(datum/house_designer/A, datum/house_plan/D)
	var/list/halves = splittext(house_designer_page(), "@@DATA@@")
	var/list/head = splittext(halves[1], "@@MARKS@@")
	return head[1] + design_marks_script() + head[2] + json_encode(house_designer_data(A, D)) + halves[2]

/// What the window is told of a plan: its figures and its findings.
/proc/house_designer_answer(datum/house_plan/D)
	var/list/box = D.extent()
	var/list/parts = list()
	var/list/P = D.parts()
	for (var/part in P)
		parts += list(list(part, P[part]))
	var/list/materials = list()
	var/list/M = D.materials()
	for (var/material in M)
		materials += list(list(material, M[material]))
	var/datum/design_report/R = D.check_design()
	. = list(
		"storeys" = D.top_storey(),
		"wide" = box ? box[3] - box[1] + 1 : 0,
		"deep" = box ? box[4] - box[2] + 1 : 0,
		"tiles" = D.tile_count(),
		"parts" = parts,
		"materials" = materials,
		"checks" = R.data(),
	)
	qdel(R)

/// Tells the designer window of user that update n was received.
/proc/house_designer_ack(mob/user, n)
	design_window_call(user, HOUSE_DESIGNER_WINDOW, "houseAck", "[n]")

/// Shows status text in the designer window of user.
/proc/house_designer_status(mob/user, text)
	design_window_call(user, HOUSE_DESIGNER_WINDOW, "houseStatus", text)

/// Sends the statistics of plan D to the designer window of user.
/proc/house_designer_stats(mob/user, datum/house_plan/D)
	design_window_call(user, HOUSE_DESIGNER_WINDOW, "housePlan", json_encode(house_designer_answer(D)))

/// Tells the window its drawing is the one on the sheet now.
/proc/house_designer_saved(mob/user)
	design_window_call(user, HOUSE_DESIGNER_WINDOW, "houseSaved")

/datum/house_designer/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	if (href_list["close"])
		if (H == drawer)
			qdel(src)
		return
	if (!href_list["house"] || H != drawer || house_designers()[H] != src)
		return
	if (!ship_designer_can_draw(H, sheet))
		upload_parts = null
		house_designer_status(H, "Hold the sheet and a pen or pencil to draw on it.")
		return
	// Import and Export work the same in every designer (naval/draught_kinds.dm).
	if (href_list["house"] == "import")
		upload_parts = null
		sheet.draught_import_in_window(H, HOUSE_DESIGNER_WINDOW)
		return
	if (sheet.draught_code && !sheet.house_plan_kind())
		upload_parts = null
		house_designer_status(H, "The sheet already holds another drawing.")
		return
	switch (href_list["house"])
		if ("room")
			send_room(H, href_list)
		if ("begin")
			var/n = text2num(href_list["n"])
			var/max_parts = CEILING(DESIGN_CODE_HOUSE_MAX / HOUSE_DESIGNER_PART, 1)
			if (!isnum(n) || n < 1 || n > max_parts || n != round(n) || !(href_list["mode"] in list("preview", "save", "export")))
				house_designer_status(H, "The drawing could not be sent.")
				return
			upload_parts = list()
			upload_count = n
			upload_mode = href_list["mode"]
			upload_name = href_list["name"]
			house_designer_ack(H, 0)
		if ("part")
			var/i = text2num(href_list["i"])
			var/d = href_list["d"]
			if (!upload_parts || !isnum(i) || i != upload_parts.len || i >= upload_count || !istext(d) || length(d) > HOUSE_DESIGNER_PART)
				upload_parts = null
				house_designer_status(H, "The drawing could not be sent.")
				return
			upload_parts += d
			house_designer_ack(H, i + 1)
		if ("end")
			var/list/got = upload_parts
			upload_parts = null
			if (!got || got.len != upload_count)
				house_designer_status(H, "The drawing could not be sent.")
				return
			var/export = upload_mode == "export"
			var/result = accept_drawing(H, jointext(got, ""), upload_name, export || upload_mode == "save")
			if (!isnull(result))
				house_designer_status(H, result)
			if (export && result == "Saved on the sheet.")
				sheet.draught_export(H, house_plan_clean_name(upload_name))

/// Answers the designer window's ask for a ready room with houseRoom(json): the
/// plan as house_designer_sheet() gives it, the layout's number and how many
/// there are; null when there is no such room.
/datum/house_designer/proc/send_room(mob/living/human/H, list/href_list)
	if (!isnull(last_room) && world.time < last_room + HOUSE_DESIGNER_PREVIEW_GAP)
		house_designer_status(H, "One moment, then try again.")
		return
	last_room = world.time
	house_designer_room(H, href_list)

/// Sends user's designer window the ready room that href_list asks for.
/proc/house_designer_room(user, list/href_list)
	var/kind = href_list["kind"]
	var/size = href_list["size"]
	var/layout = text2num(href_list["layout"])
	var/datum/house_plan/D = room_plan(kind, size, layout, href_list["side"], href_list["stone"] == "1", href_list["wooden"] == "1")
	var/list/answer = null
	if (D)
		var/layouts = room_plan_layouts(kind, size)
		answer = list("sheet" = house_designer_sheet(D), "layout" = layout % layouts, "layouts" = layouts)
		qdel(D)
	design_window_call(user, HOUSE_DESIGNER_WINDOW, "houseRoom", json_encode(answer))

// Reads a drawing sent from the window. A preview answers with the figures;
// a save keeps it on the sheet. Returns a status line, or null when the
// figures alone answer.
/// Takes the plan drawing in code from H and either previews it or, when save is set, saves it as new_name. Returns the answer for the window.
/datum/house_designer/proc/accept_drawing(mob/living/human/H, code, new_name, save)
	// Too soon after the last answer: the window only needs to know it may
	// send again.
	if (!save)
		if (!isnull(last_preview) && world.time < last_preview + HOUSE_DESIGNER_PREVIEW_GAP)
			return ""
		last_preview = world.time
	// house_plan_from_code() refuses a tile off the sheet, a key that is in
	// no table, a tile written twice and more notes than a plan holds.
	var/datum/house_plan/D = house_plan_from_code(code)
	if (!D)
		return "The drawing could not be read. It may be too big for one sheet."
	D.name = house_plan_clean_name(new_name)
	house_designer_stats(H, D)
	if (save)
		sheet.take_house(D)
		sheet.on_saved(H)
		qdel(D)
		house_designer_saved(H)
		return "Saved on the sheet."
	qdel(D)
	return null

/// Raw string: no DM interpolation inside, and never a double quote followed
/// by a closing brace. Plain ES5 for the embedded browser. One @@MARKS@@,
/// then one @@DATA@@.
/proc/house_designer_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>House plan</title><style>
html,body{height:100%}
body{background:#211c16;color:#e9dfc8;font-family:Verdana,sans-serif;font-size:12px;margin:0;overflow:hidden}
#wrap{display:flex;align-items:flex-start;padding:6px 8px 0 8px}
#plan{flex:0 0 528px;width:528px;margin-right:10px}
#side{flex:0 0 276px;width:276px;margin-right:10px}
#info{flex:1 1 0;min-width:0}
.sec{border:1px solid #66513b;background:#30271e;margin-bottom:8px}
.sec h2{font-size:13px;margin:0;padding:5px 8px;border-bottom:2px solid #b48c4d}
.sec h2 span{float:right;font-size:11px;font-weight:normal;color:#bfae96;margin-top:1px}
.sec .in{padding:6px 8px}
button{background:#4a3a2a;color:#e9dfc8;border:1px solid #806040;margin:0;padding:3px 7px;cursor:pointer;font-family:Verdana,sans-serif;font-size:11px}
button:hover{border-color:#ffd985}
button.on{background:#b48c4d;color:#211c16;border-color:#ffd985}
button:disabled{opacity:0.4;cursor:default}
button.go{flex:none;white-space:nowrap;background:#6b4d1f;border-color:#b48c4d;font-weight:bold;font-size:12px;padding:5px 14px}
input,select{background:#1d1916;color:#e9dfc8;border:1px solid #806040;font-family:Verdana,sans-serif;font-size:11px;height:22px;box-sizing:border-box;padding:1px 3px}
button.cd{flex:none;white-space:nowrap;margin-right:4px}
.row{display:flex;align-items:center;margin-bottom:5px}
.row label{flex:0 0 46px;color:#bfae96;font-size:11px}
.hint{color:#b0a080;font-size:11px;line-height:1.35}
.lbl{color:#b0a080;font-size:10px;text-align:center;letter-spacing:1px;text-transform:uppercase}

/* The storeys */
#tabs{display:flex;align-items:center;margin-bottom:5px}
#tabs .hint{margin-right:6px}
#tabs button{position:relative;min-width:54px;height:24px;margin-right:3px;font-size:11px;padding:3px 12px 3px 6px}
#tabs button i{position:absolute;right:3px;top:8px;width:6px;height:6px;border-radius:3px;background:#806040}
#tabs button.has i{background:#ffd985}
#tabs button.bad i{background:#ff6f3c}
#tabs button.warn i{background:#ffd23f}
#tabs button.on i{box-shadow:0 0 0 1px #211c16}
#tabs button.loft{border-style:dashed}
#tabs label{margin-left:auto;white-space:nowrap;color:#bfae96;font-size:11px;cursor:pointer}
#tabs label.off{opacity:0.4;cursor:default}
#tabs label input{height:auto;vertical-align:-2px;margin:0 3px 0 0}

/* The sheet */
#board{display:flex;justify-content:center;align-items:center;margin:2px 0}
#board .lbl{flex:none;width:9px;line-height:11px;word-wrap:break-word;letter-spacing:0}
#g{display:block;margin:0 3px;border:2px solid #0f0c09;background:#d9c9a3;cursor:crosshair;-webkit-user-select:none;-ms-user-select:none;user-select:none}
#south{position:relative}
#key{position:absolute;right:14px;top:-1px;font-size:11px;line-height:12px;letter-spacing:0;text-transform:none;color:#bfae96;white-space:nowrap}
#key span{margin-left:12px}
#key canvas.mk{margin:0 4px 0 0;vertical-align:-1px}
#at{height:15px;margin-top:3px;color:#bfae96;font-size:11px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#view{display:flex;flex-wrap:wrap;align-items:center;margin:1px 0 4px 0}
#view label{color:#bfae96;font-size:11px;line-height:19px;margin-right:12px;cursor:pointer;white-space:nowrap}
#view input{height:auto;vertical-align:-2px;margin:0 3px 0 0}

/* Figures */
#stats{height:78px;overflow:auto;font-size:11px;line-height:15px}
.fg{display:flex;margin:2px 0 6px 0}
.fg div{flex:1 1 0;background:#262019;border:1px solid #54432f;padding:3px 0;text-align:center;margin-right:4px}
.fg div:last-child{margin-right:0}
.fg b{display:block;font-size:15px;color:#ffd985}
.fg span{font-size:10px;color:#bfae96}
#st{flex:1 1 auto;min-width:0;color:#ffd985;margin-left:9px;font-size:11px;line-height:1.25}

/* Palette */
.ph{color:#bfae96;font-size:11px;margin:5px 0 3px 0}
.pal{display:flex;flex-wrap:wrap}
.pal button{display:flex;align-items:center;text-align:left;width:135px;height:30px;line-height:12px;padding:1px 3px 1px 2px;margin:0 3px 3px 0;overflow:hidden;box-sizing:border-box}
.pal button .ic{flex:none;width:24px;height:24px;margin-right:4px;border:1px solid #14100c;background:#d9c9a3}
.pal button .bl{display:flex;align-items:center}
.pal button .bn{flex:1 1 auto;min-width:0;overflow:hidden;text-overflow:ellipsis}
canvas.mk{flex:none;margin-left:2px;vertical-align:-2px}
.pal button .nm{flex:1 1 auto;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.pal button .nm u{display:block;text-decoration:none;font-size:10px;color:#bfae96}
.pal button.on .nm u{color:#3a2a14}
.pal button.off{opacity:0.35;cursor:default}
.acts button{margin:0 3px 3px 0}
#tb{display:flex;margin-bottom:2px}
#tb button{flex:1 1 auto;position:relative;height:24px;margin-right:3px;padding:3px 12px 3px 6px;white-space:nowrap}
#tb button:last-child{margin-right:0}
#tb button i{display:none;position:absolute;right:4px;top:8px;width:6px;height:6px;border-radius:3px;background:#ffd985}
#tb button.has i{display:block}
#tb button.on i{background:#211c16}
#pg{height:342px;overflow:hidden}

/* Plan a room */
#rm{display:none;box-sizing:border-box;margin-bottom:5px}
#rm .rh{font-size:13px;font-weight:bold;padding:0 0 4px 0;margin-bottom:5px;border-bottom:2px solid #b48c4d}
#rm .ph{margin:5px 0 3px 0}
.rb{display:flex;flex-wrap:wrap}
.rb button{flex:none;width:100%;height:22px;padding-top:2px;padding-bottom:2px;margin:0 0 3px 0;padding:3px 7px;text-align:left;white-space:nowrap;overflow:hidden;box-sizing:border-box}
.rb.two button{width:135px;margin-right:3px}
#rm .row{margin:5px 0 0 0}
#rm .row label{flex:0 0 68px}
#rm .sg button{flex:1 1 0;height:24px;margin-left:3px;padding:3px 0}
#rm .sg label+button{margin-left:0}
#rm .ck2{display:block;margin-top:8px;color:#e9dfc8;font-size:11px;cursor:pointer}
#rm .ck2 input{height:auto;vertical-align:-2px;margin:0 4px 0 0}
#rly{margin-left:9px}
#rm .end{margin-top:7px;padding-top:7px;border-top:1px solid #66513b}

/* Part, Notes and Checks */
#part{height:150px;overflow:auto;line-height:1.35;box-sizing:border-box}
.pn{font-size:13px;font-weight:bold;margin-bottom:4px;display:flex;align-items:center}
.pn .ic{flex:none;width:28px;height:28px;margin-right:7px;border:1px solid #14100c;background:#d9c9a3}
.pn .w{flex:1 1 auto}
.pn span.s{font-size:11px;font-weight:normal;color:#bfae96;margin-left:8px}
.pn .pm{display:block;font-size:11px;font-weight:normal;line-height:14px}
.pn .pm span{margin-right:10px;white-space:nowrap}
.pn .pm canvas.mk{margin:0 4px 0 0}
.pr{display:flex;margin-top:2px}
.pr i{flex:0 0 38px;font-style:normal;color:#b48c4d;font-size:11px;padding-top:1px}
.pr span{flex:1 1 auto;min-width:0}
#notes{max-height:112px;overflow:auto;box-sizing:border-box}
.nt{display:flex;align-items:flex-start;padding:3px 5px;border:1px solid #54432f;border-left:3px solid #ffd985;border-radius:3px;background:#262019;margin-bottom:3px;cursor:pointer;line-height:1.3}
.nt:hover,.nt.on{border-color:#ffd985}
.nt b{flex:0 0 74px;color:#ffd985;font-size:10px;font-weight:normal;padding-top:1px}
.nt span{flex:1 1 auto;min-width:0;word-wrap:break-word}
#ned{display:none;margin-bottom:5px}
#ned input{width:100%;margin:3px 0}
#checks{overflow-y:auto;box-sizing:border-box}
.vd{padding:5px 7px;border:1px solid #6caa68;border-radius:3px;background:#253b25;color:#c4e8c0}
.vd.bad{border-color:#c77a39;background:#3a2a1a;color:#f3c79a}
.vd .also{color:#f2dc8f;margin-top:3px}
.ck{display:flex;align-items:flex-start;margin-top:4px;padding:5px 7px 5px 6px;border:1px solid #54432f;border-left:3px solid #bfae96;border-radius:3px;background:#262019;line-height:1.3;cursor:default}
.ck.has{cursor:pointer}
.ck .tag{flex:0 0 52px;margin-right:7px;text-align:center;font-size:10px;font-weight:bold;letter-spacing:0.5px;text-transform:uppercase;border-radius:2px;padding:1px 0;margin-top:1px;border:1px solid #bfae96;color:#bfae96}
.ck .tx{flex:1 1 auto;min-width:0}
.ck .wh{display:block;color:#bfae96;font-size:11px;margin-top:1px}
.ck.error{border-left-color:#c77a39;background:#3a2a1a}
.ck.error .tag{background:#c77a39;border-color:#c77a39;color:#241405}
.ck.warning{border-left-color:#c9a52e;background:#373016}
.ck.warning .tag{border-color:#c9a52e;color:#f2dc8f}
.ck.note{color:#bfae96}
.ck.has:hover,.ck.lit{border-color:#ffd985}
.ck.pin{box-shadow:inset 0 0 0 1px #ffd985}
.ck.pin .wh{color:#ffd985}
.ck:focus{outline:2px solid #ffd985;outline-offset:-1px}
</style></head><body><div id='wrap'>

<div id='plan'>
<div class='sec'><h2>House plan<span id='dims'></span></h2><div class='in'>
<div id='tabs'></div>
<div class='lbl'>north</div>
<div id='board'><div class='lbl'>west</div><canvas id='g' width='500' height='500'></canvas><div class='lbl'>east</div></div>
<div class='lbl' id='south'>south<div id='key'></div></div>
<div id='at'></div>
</div></div>
<div class='sec'><h2>Figures<span id='figk'></span></h2><div class='in' style='padding:4px 8px'><div id='stats'><span class='hint'>Reckoning...</span></div></div></div>
</div>

<div id='side'>
<div class='row'><label for='nm'>Name</label><input id='nm' maxlength='40' style='flex:1 1 auto;min-width:0' onchange='changed()' onkeyup='changed()'></div>
<div id='dw'>
<div id='tb'><button id='tb_w' onclick='tabTo("w")'>Walls<i></i></button><button id='tb_f' onclick='tabTo("f")'>Floors and roofs<i></i></button><button id='tb_u' onclick='tabTo("u")'>Furniture<i></i></button></div>
<div id='pg'>
<div id='g_w'><div class='ph'>Walls and supports <span class='hint'>- they hold the roof</span></div><div class='pal' id='pw'></div>
<div class='ph'>Doors, windows and ways up</div><div class='pal' id='po'></div></div>
<div id='g_f'><div class='ph'>Floors <span class='hint'>- stone is a foundation</span></div><div class='pal' id='pf'></div>
<div class='ph'>Roofing <span class='hint'>- also the floor above</span></div><div class='pal' id='pr'></div></div>
<div id='g_u'><div class='ph'>Furniture <span class='hint'>- on a tile with no piece</span></div><div class='pal' id='pu'></div></div>
</div>
<div class='ph'>Tools</div><div class='pal' id='pt'></div>
<div id='view'><label><input type='checkbox' id='vr' checked onclick='draw()'>Show roofing</label><label><input type='checkbox' id='vb' checked onclick='draw()'>Show the storey below</label><label><input type='checkbox' id='bx' onclick='boxMode()'>Drag a box</label><label id='vml' title='Markers on the furniture of the plan'><input type='checkbox' id='vm' checked onclick='draw()'>Show markers</label></div>
<div class='acts' style='margin-top:2px'><button id='brf' onclick='roofStorey()' title='Roofs every tile inside the walls of this storey, wall tiles included, with the picked roofing'>Roof this storey</button><button id='bcp' onclick='copyBelow()' title='Stands the walls, windows, pillars and braces of the storey below on this one'>Copy the walls below</button><button id='bpl' onclick='placePillars()' title='Stands as few pillars as hold up every roof you have drawn, on all storeys, and leaves room to walk past them'>Place pillars</button><button onclick='clearStorey()'>Clear storey</button><button onclick='undo()'>Undo</button><button onclick='redo()'>Redo</button></div>
<div class='row' style='margin-top:3px'><span class='hint' style='white-space:nowrap'>Start from&nbsp;</span><select id='ex' style='flex:1 1 auto;min-width:0;margin-right:3px'><option value=''>-</option></select><button onclick='loadExample()' style='margin-right:8px'>Load</button><button id='brm' onclick='roomOpen()' style='flex:none;white-space:nowrap' title='Draws a furnished room from a few choices, in place of what is on the sheet'>Plan a room</button></div>
</div>
<div id='rm'>
<div class='rh'>Plan a room</div>
<div class='hint'>Pick what the room is for. It is drawn on the sheet in place of what is there now.</div>
<div id='rks'></div>
<div class='ph'>Size <span class='hint'>- the floor inside the walls</span></div><div class='rb two' id='rzs'></div>
<div class='row sg' id='rsd'></div>
<div class='row sg' id='rwl'></div>
<label class='ck2' title='A campfire for the stove, wooden shelves for the racks'><input type='checkbox' id='rwd' onclick='roomWood()'>Wooden furniture only</label>
<div class='row'><button id='rnx' onclick='roomNext()'>Another layout</button><span class='hint' id='rly'></span></div>
<div class='row end'><button class='go' id='rus' onclick='roomShut(1)' style='margin-right:6px' title='Keeps the room to draw on. Undo brings back the earlier drawing.'>Use this room</button><button id='rcn' onclick='roomShut(0)'>Cancel</button></div>
<div class='hint' style='margin-top:5px'>Cancel brings back the earlier drawing.</div>
</div>
<div class='row'><button class='go' onclick='send(1)'>Save to the sheet</button><span id='st'></span></div>
<div class='row' style='margin-bottom:0'><button class='cd' onclick='exportCode()' title='Save the drawing on the sheet and show its design code to copy'>Export code</button><button class='cd' onclick='importCode()' title='Paste a design code; it replaces what is drawn on this sheet'>Import code</button></div>
<div class='hint' id='dh' style='margin-top:6px'>Click or drag to draw with the picked part. A tile holds one floor, one roofing, and either a piece or furniture. Right-click clears what the picked tool draws.</div>
</div>

<div id='info'>
<div class='sec'><h2>Part</h2><div class='in' id='part'></div></div>
<div class='sec'><h2>Notes<span id='ntn'></span></h2><div class='in'><div id='ned'><span class='hint' id='nwh'></span><input id='ntx' maxlength='80' onkeydown='if(event.keyCode==13)noteSave()'><button onclick='noteSave()' style='margin-right:3px'>Pin the note</button><button onclick='noteDrop()' style='margin-right:3px'>Take it off</button><button onclick='noteShut()'>Cancel</button></div><div id='notes'></div></div></div>
<div class='sec' style='margin-bottom:0'><h2>Checks<span id='chkn'></span></h2><div class='in' id='checks'><span class='hint'>Reckoning...</span></div></div>
</div>

</div><script>
@@MARKS@@
var DATA=@@DATA@@;
var REF=DATA.REF,SIDE=DATA.SIDE,STOREYS=DATA.STOREYS,PART=DATA.PART,MAX=DATA.MAX,NOTES=DATA.NOTES,NOTELEN=DATA.NOTELEN,PIECES=DATA.PIECES,FLOORS=DATA.FLOORS,ROOFS=DATA.ROOFS,FURN=DATA.FURN||[],MARKS=DATA.MARKS||[],EXAMPLES=DATA.EXAMPLES||[],HELP=DATA.HELP||{};
var cells={},notes=[],lofts={},S=1,cur={l:'p',k:'T'},hist=[],fut=[],Z=25,g=null;
var parts=null,busy=0,dirty=false,timer=null,rev=0,savedRev=0,sendRev=0;
var CHK=[],lit=-1,pin=-1,peek=null,hov=null,drag=null,stroked=false,noteAt=null,tab='w',blocked='';
var ROOMS=DATA.ROOMS||{},RKINDS=ROOMS.kinds||[],RSIZES=ROOMS.sizes||[];
var rp={open:false,kind:'',size:'',side:'S',stone:0,wooden:0,layout:0,layouts:0,drawn:false,before:null,hist:null,fut:null,rev:0,name:'',flight:false,want:false,stale:false,sent:0,tries:0,timer:null},autoNames={house:1};
var LEVEL={error:['Fix','#c0391b'],warning:['Warning','#a8780a'],note:['Note','#4a5f7a']};
var INK='#2a1c0e',PAPER='#d9c9a3',WALL={T:'#8a5a2b',S:'#77726a',C:'#b5b2a8',N:'#8a5a2b',M:'#77726a',D:'#8a5a2b',B:'#77726a',F:'#77726a',K:'#77726a',W:'#8a5a2b'};
var FLOORC={w:'#c9a56b',s:'#aaa69b',c:'#c6c4bb',d:'#bfa57e'},ROCK='#5f5145',MINE={Y:1,P:1,Q:1},ROOFC={t:'#a8860f',w:'#6e4520',c:'#b5522d',k:'#55524c',g:'#2f7fa3'};
var KINDS={wall:'holds the roof 1 tile',door:'holds its own tile',window:'holds the roof 1 tile',pillar:'',stairs:'open tile above',ladder:'open tile above'};
function $(i){return document.getElementById(i);}
function esc(s){return (s+'').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/'/g,'&#39;');}
function key(s,x,y){return s+','+x+','+y;}
function row(list,k){for(var i=0;i<list.length;i++)if(list[i][0]==k)return list[i];return null;}
function several(n,one){return n+' '+one+(n==1?'':'s');}
function plural(n,s){return n==1||/s$/.test(s)?s:(/shelf$/.test(s)?s.replace(/f$/,'ves'):s+'s');}
function cap(s){s=s+'';return s.charAt(0).toUpperCase()+s.substring(1);}
function inGrid(x,y){return x>=1&&y>=1&&x<=SIDE&&y<=SIDE;}
function storeyName(s){return s==0?'Cellar':s==1?'Ground floor':['','','Second','Third','Fourth','Fifth','Sixth'][s]+' storey';}
function storeyTab(s){return s==0?'Cellar':s==1?'Ground':['','','2nd','3rd','4th','5th','6th'][s];}
function at(s,x,y){return inGrid(x,y)?cells[key(s,x,y)]||null:null;}
function pieceAt(s,x,y){var c=at(s,x,y);return c&&c[1]?c[1]:'';}
function roofAt(s,x,y){var c=at(s,x,y);return c&&c[2]?c[2]:'';}
function furnAt(s,x,y){var c=at(s,x,y);return c&&c[3]?c[3]:'';}
function isFloor(s,x,y){return s<=1||!!roofAt(s-1,x,y);}
function kindOf(k){var r=row(PIECES,k);return r?r[2]:'';}
function solid(k){var d=kindOf(k);return d=='wall'||d=='window'||d=='pillar'||(d=='brace'&&row(PIECES,k)[7]>0);}
function wallish(k){var d=kindOf(k);return d=='wall'||d=='window'||d=='door';}
function shaft(x,y){return kindOf(pieceAt(0,x,y))=='ladder';}
// Whether key v of layer i (0 floor, 1 piece, 2 roof, 3 furniture) belongs on storey s: the cellar takes no roofing and no stairs, and only the cellar a dug-out floor.
function allowed(s,i,v){var r;if(!v)return true;if(s==0)return i==0||i==3||(i==1&&kindOf(v)!='stairs');if(i==0){r=row(FLOORS,v);return !(r&&r[3]);}return true;}
// A tool's layer letter (f floor, p piece, r roof, u furniture) as its place in a tile, and the table its keys are in.
function lay(l){return l=='f'?0:(l=='p'?1:(l=='r'?2:3));}
function tableOf(l){return l=='p'?PIECES:(l=='f'?FLOORS:(l=='r'?ROOFS:FURN));}
function fits(t){return t.l=='x'||t.l=='n'||allowed(S,lay(t.l),t.k);}
function wayUp(s,x,y){var d=kindOf(pieceAt(s,x,y));return (d=='stairs'||d=='ladder')&&!roofAt(s,x,y);}

// ---- Plan symbols ----
// Each draws one tile k pixels a side at px,py on context c.
function drawFloor(c,f,px,py,k){var i,n;c.fillStyle=FLOORC[f]||PAPER;c.fillRect(px,py,k,k);c.strokeStyle='rgba(42,28,14,0.28)';c.lineWidth=1;c.beginPath();
if(f=='w'){n=Math.max(2,Math.round(k/8));for(i=1;i<n;i++){c.moveTo(px,py+Math.round(i*k/n)+0.5);c.lineTo(px+k,py+Math.round(i*k/n)+0.5);}}
else if(f=='s'){c.moveTo(px,py+Math.round(k/2)+0.5);c.lineTo(px+k,py+Math.round(k/2)+0.5);c.moveTo(px+Math.round(k/3)+0.5,py);c.lineTo(px+Math.round(k/3)+0.5,py+k/2);c.moveTo(px+Math.round(2*k/3)+0.5,py+k/2);c.lineTo(px+Math.round(2*k/3)+0.5,py+k);}
else if(f=='d'){c.fillStyle='rgba(42,28,14,0.3)';c.fillRect(px+Math.round(k*0.24),py+Math.round(k*0.3),2,2);c.fillRect(px+Math.round(k*0.64),py+Math.round(k*0.62),2,2);c.fillRect(px+Math.round(k*0.4),py+Math.round(k*0.8),1,1);}
c.stroke();}
function drawRoof(c,r,px,py,k,strong){var i,st=Math.max(4,Math.round(k/4));c.save();c.beginPath();c.rect(px,py,k,k);c.clip();c.globalAlpha=strong?0.34:0.16;c.fillStyle=ROOFC[r]||INK;c.fillRect(px,py,k,k);
c.globalAlpha=strong?0.95:0.6;c.strokeStyle=ROOFC[r]||INK;c.lineWidth=strong?1.6:1;c.beginPath();for(i=-k;i<k;i+=st){c.moveTo(px+i,py+k);c.lineTo(px+i+k,py);}c.stroke();c.restore();}
// Whether a door or window at x,y runs west to east: a wall stands beside it there.
function runsAcross(s,x,y){return wallish(pieceAt(s,x-1,y))||wallish(pieceAt(s,x+1,y))||!(wallish(pieceAt(s,x,y-1))||wallish(pieceAt(s,x,y+1)));}
// The way from a brace at x,y to the wall it serves, [dx,dy], or null: the first of north, south, east and west with a wall it can brace.
function braceSide(s,x,y){var r=row(PIECES,pieceAt(s,x,y)),D=[[0,-1],[0,1],[1,0],[-1,0]],i,w;if(!r||r[2]!='brace')return null;
for(i=0;i<4;i++){w=row(PIECES,pieceAt(s,x+D[i][0]*r[6],y+D[i][1]*r[6]));if(w&&w[2]=='wall'&&(!r[5]||w[5]))return D[i];}return null;}
// face is the way a brace looks to its wall, [dx,dy]; a brace with none serves no wall and is drawn dashed in red.
function drawPiece(c,p,px,py,k,across,faint,face){var d=kindOf(p),col=WALL[p]||INK,m,i,t;c.save();if(faint)c.globalAlpha=0.3;c.lineWidth=1;c.strokeStyle=INK;
if(d=='wall'){c.fillStyle=col;c.fillRect(px,py,k,k);c.strokeRect(px+0.5,py+0.5,k-1,k-1);
if(p=='T'){c.strokeStyle='rgba(42,28,14,0.45)';c.beginPath();c.moveTo(px+1,py+Math.round(k/2)+0.5);c.lineTo(px+k-1,py+Math.round(k/2)+0.5);c.stroke();}
if(p=='S'){c.strokeStyle='rgba(42,28,14,0.45)';c.beginPath();c.moveTo(px+1,py+Math.round(k/2)+0.5);c.lineTo(px+k-1,py+Math.round(k/2)+0.5);c.moveTo(px+Math.round(k/2)+0.5,py+1);c.lineTo(px+Math.round(k/2)+0.5,py+k/2);c.stroke();}}
else if(d=='window'){t=Math.max(4,Math.round(k/3));m=Math.round((k-t)/2);c.fillStyle=col;
if(across){c.fillRect(px,py+m,k,t);c.strokeRect(px+0.5,py+m+0.5,k-1,t-1);c.fillStyle='#bfe3f2';c.fillRect(px+3,py+m+2,k-6,t-4);}
else{c.fillRect(px+m,py,t,k);c.strokeRect(px+m+0.5,py+0.5,t-1,k-1);c.fillStyle='#bfe3f2';c.fillRect(px+m+2,py+3,t-4,k-6);}}
else if(d=='door'){t=Math.max(3,Math.round(k/6));c.fillStyle=col;c.strokeStyle=col;c.lineWidth=Math.max(1.5,k/14);c.beginPath();
if(across){c.fillRect(px,py+k/2-t/2,t,t);c.fillRect(px+k-t,py+k/2-t/2,t,t);c.moveTo(px+t,py+k/2);c.lineTo(px+t,py+2);c.stroke();c.lineWidth=1;c.beginPath();c.arc(px+t,py+k/2,k/2-2,-Math.PI/2,0);c.stroke();}
else{c.fillRect(px+k/2-t/2,py,t,t);c.fillRect(px+k/2-t/2,py+k-t,t,t);c.moveTo(px+k/2,py+t);c.lineTo(px+k-2,py+t);c.stroke();c.lineWidth=1;c.beginPath();c.arc(px+k/2,py+t,k/2-2,0,Math.PI/2);c.stroke();}}
else if(d=='pillar'){if(p=='R'){m=Math.round(k*0.26);c.fillStyle='#8a5a2b';c.fillRect(px+m,py+m,k-2*m,k-2*m);c.strokeRect(px+m+0.5,py+m+0.5,k-2*m-1,k-2*m-1);c.beginPath();c.moveTo(px+m,py+m);c.lineTo(px+k-m,py+k-m);c.moveTo(px+k-m,py+m);c.lineTo(px+m,py+k-m);c.stroke();}
// A mine support is a timber prop seen from the side: a cap beam on a post with two struts.
else if(p=='Y'){m=Math.round(k*0.14);t=Math.max(3,Math.round(k*0.2));c.fillStyle='#6e4520';c.beginPath();c.rect(px+m+0.5,py+m+0.5,k-2*m-1,t);c.rect(px+Math.round(k/2-t/2)+0.5,py+m+t+0.5,t,k-2*m-t-1);c.fill();c.stroke();c.beginPath();c.moveTo(px+m+2,py+m+t+1);c.lineTo(px+Math.round(k/2-t/2),py+k*0.6);c.moveTo(px+k-m-2,py+m+t+1);c.lineTo(px+Math.round(k/2-t/2)+t+1,py+k*0.6);c.stroke();}
else{c.fillStyle=p=='Q'?'#b5b2a8':'#77726a';c.beginPath();c.arc(px+k/2,py+k/2,k*0.32,0,Math.PI*2);c.fill();c.stroke();if(p=='Q'){c.beginPath();c.arc(px+k/2,py+k/2,k*0.14,0,Math.PI*2);c.stroke();}}}
else if(d=='stairs'){c.fillStyle='#e7dcc0';c.fillRect(px+2,py+2,k-4,k-4);c.strokeRect(px+2.5,py+2.5,k-5,k-5);c.beginPath();for(i=1;i<5;i++){m=Math.round(2+i*(k-4)/5)+0.5;c.moveTo(px+2,py+m);c.lineTo(px+k-2,py+m);}c.stroke();
c.fillStyle=INK;c.beginPath();c.moveTo(px+k/2,py+3);c.lineTo(px+k/2-k*0.16,py+3+k*0.22);c.lineTo(px+k/2+k*0.16,py+3+k*0.22);c.closePath();c.fill();}
else if(d=='ladder'){m=Math.round(k*0.3);c.lineWidth=Math.max(1.5,k/13);c.strokeStyle='#6e4520';c.beginPath();c.moveTo(px+m,py+2);c.lineTo(px+m,py+k-2);c.moveTo(px+k-m,py+2);c.lineTo(px+k-m,py+k-2);
for(i=1;i<5;i++){t=Math.round(i*k/5)+0.5;c.moveTo(px+m,py+t);c.lineTo(px+k-m,py+t);}c.stroke();}
else if(d=='brace'){m=k/2;t=row(PIECES,p);c.translate(px+m,py+m);if(face)c.rotate(Math.atan2(face[0],-face[1]));else{c.globalAlpha*=0.55;c.strokeStyle='#c0391b';c.setLineDash([3,2]);}c.fillStyle=col;c.beginPath();
// Drawn with the wall side up: a wedge, a pier and its arch, or a bracket.
if(t[6]>1){i=k*0.2;c.moveTo(-i,m-2-2*i);c.lineTo(-k*0.07,-m);c.lineTo(k*0.07,-m);c.lineTo(i,m-2-2*i);c.closePath();c.rect(-i,m-2-2*i,2*i,2*i);}
else if(t[7]>0){c.moveTo(-k*0.38,-m);c.lineTo(k*0.38,-m);c.lineTo(k*0.15,m-2);c.lineTo(-k*0.15,m-2);c.closePath();}
else{c.moveTo(-k*0.3,-m);c.lineTo(k*0.3,-m);c.lineTo(k*0.1,-m+k*0.36);c.lineTo(-k*0.1,-m+k*0.36);c.closePath();}
c.fill();c.stroke();c.setLineDash([]);}
c.restore();}
// Furniture, seen from above unless that says nothing: shelves, a bookcase, a rack and a wardrobe show their front. Nothing stores which way a thing faces;
// face turns a chair to the table beside it, [dx,dy].
function fbox(c,px,py,k,x,y,w,h,f){var X=px+Math.round(x*k),Y=py+Math.round(y*k),W=Math.round(w*k),H=Math.round(h*k);if(f){c.fillStyle=f;c.fillRect(X,Y,W,H);}c.strokeRect(X+0.5,Y+0.5,W-1,H-1);}
function fdisc(c,px,py,k,x,y,r,f){c.beginPath();c.arc(px+x*k,py+y*k,r*k,0,Math.PI*2);if(f){c.fillStyle=f;c.fill();}c.stroke();}
function fline(c,px,py,k,a){var i;c.beginPath();for(i=0;i<a.length;i+=4){c.moveTo(px+Math.round(a[i]*k)+0.5,py+Math.round(a[i+1]*k)+0.5);c.lineTo(px+Math.round(a[i+2]*k)+0.5,py+Math.round(a[i+3]*k)+0.5);}c.stroke();}
function fdot(c,px,py,k,x,y,n,f){c.fillStyle=f;c.fillRect(px+Math.round(x*k),py+Math.round(y*k),n,n);}
function drawFurn(c,u,px,py,k,face){var W='#e6c98f',D='#a8763c',L='#fbf6e6',I='#8d949c',i,a,m,n=Math.max(2,Math.round(k/10)),B=['#b5522d','#2f7fa3','#a8860f','#5d7a3a'];c.save();c.lineWidth=1;c.strokeStyle=INK;
if(u=='t'){fbox(c,px,py,k,0.1,0.1,0.8,0.8,W);c.strokeStyle='rgba(42,28,14,0.45)';fbox(c,px,py,k,0.22,0.22,0.56,0.56,null);}
else if(u=='e'){fbox(c,px,py,k,0.06,0.24,0.88,0.52,W);fbox(c,px,py,k,0.16,0.34,0.3,0.32,L);fline(c,px,py,k,[0.58,0.62,0.74,0.38]);fdot(c,px,py,k,0.76,0.56,n,INK);}
else if(u=='a'){m=Math.round(k/2);c.translate(px+m,py+m);if(face)c.rotate(Math.atan2(face[0],-face[1]));i=Math.round(k*0.26);a=Math.round(k*0.14);c.fillStyle=W;c.fillRect(-i,-i,2*i,2*i-a+1);c.strokeRect(-i+0.5,-i+0.5,2*i-1,2*i-a);c.fillStyle=D;c.fillRect(-i-1,i-a,2*i+2,a+1);c.strokeRect(-i-0.5,i-a+0.5,2*i+1,a);}
else if(u=='s'){fdisc(c,px,py,k,0.5,0.5,0.26,W);c.strokeStyle='rgba(42,28,14,0.45)';fdisc(c,px,py,k,0.5,0.5,0.13,null);}
else if(u=='d'){fbox(c,px,py,k,0.2,0.04,0.6,0.92,W);fbox(c,px,py,k,0.2,0.36,0.6,0.6,'#9c5a4a');fbox(c,px,py,k,0.28,0.1,0.44,0.2,L);}
else if(u=='w'){fbox(c,px,py,k,0,0,1,1,D);fline(c,px,py,k,[0,0.16,0.96,0.16,0.48,0.16,0.48,0.96]);c.strokeStyle='rgba(42,28,14,0.45)';fbox(c,px,py,k,0.12,0.28,0.24,0.6,null);fbox(c,px,py,k,0.64,0.28,0.24,0.6,null);fdot(c,px,py,k,0.38,0.48,n,L);fdot(c,px,py,k,0.55,0.48,n,L);}
else if(u=='n'){fbox(c,px,py,k,0.1,0.24,0.8,0.52,W);fline(c,px,py,k,[0.1,0.42,0.88,0.42,0.26,0.24,0.26,0.74,0.72,0.24,0.72,0.74]);fbox(c,px,py,k,0.42,0.36,0.16,0.16,I);}
else if(u=='c'){fbox(c,px,py,k,0.14,0.14,0.72,0.72,W);m=Math.round(0.14*k);i=Math.round(0.72*k);c.beginPath();c.moveTo(px+m+0.5,py+m+0.5);c.lineTo(px+m+i-0.5,py+m+i-0.5);c.moveTo(px+m+i-0.5,py+m+0.5);c.lineTo(px+m+0.5,py+m+i-0.5);c.stroke();}
else if(u=='l'){fdisc(c,px,py,k,0.5,0.5,0.4,D);fdisc(c,px,py,k,0.5,0.5,0.27,W);fdisc(c,px,py,k,0.5,0.5,0.07,INK);}
else if(u=='f'){fbox(c,px,py,k,0.12,0.1,0.76,0.8,L);fbox(c,px,py,k,0.12,0.32,0.76,0.12,D);fbox(c,px,py,k,0.12,0.6,0.76,0.12,D);}
else if(u=='k'){fbox(c,px,py,k,0.12,0.08,0.76,0.84,'#6e4520');m=Math.round(0.14*k);for(i=0;i<12;i++){c.fillStyle=B[(i+(i>>2))%4];c.fillRect(px+Math.round(0.22*k)+(i%4)*m,py+Math.round((0.16+(i>>2)*0.26)*k),m-1,Math.round(0.18*k));}}
else if(u=='r'){fbox(c,px,py,k,0.08,0.24,0.84,0.52,'#c3c9cf');c.strokeStyle='#4d555d';fline(c,px,py,k,[0.28,0.24,0.28,0.72,0.5,0.24,0.5,0.72,0.72,0.24,0.72,0.72,0.08,0.5,0.88,0.5]);}
else if(u=='b'){fbox(c,px,py,k,0.04,0.16,0.92,0.5,W);c.strokeStyle='rgba(42,28,14,0.45)';fline(c,px,py,k,[0.06,0.4,0.92,0.4]);c.strokeStyle=INK;fbox(c,px,py,k,0.12,0.62,0.28,0.22,I);fdot(c,px,py,k,0.62,0.24,n,INK);fdot(c,px,py,k,0.8,0.24,n,INK);}
else if(u=='g'){c.fillStyle='#b5623a';c.beginPath();c.moveTo(px+k*0.12,py+k*0.9);c.lineTo(px+k*0.3,py+k*0.12);c.lineTo(px+k*0.7,py+k*0.12);c.lineTo(px+k*0.88,py+k*0.9);c.closePath();c.fill();c.stroke();c.strokeStyle='rgba(42,28,14,0.45)';fline(c,px,py,k,[0.25,0.36,0.74,0.36,0.19,0.6,0.8,0.6]);c.strokeStyle=INK;fdisc(c,px,py,k,0.5,0.72,0.14,'#1d1712');fdisc(c,px,py,k,0.5,0.76,0.07,'#e0601c');}
else if(u=='j'){c.fillStyle='#6b737b';c.beginPath();c.moveTo(px+k*0.04,py+k*0.3);c.lineTo(px+k*0.94,py+k*0.3);c.lineTo(px+k*0.94,py+k*0.48);c.lineTo(px+k*0.64,py+k*0.54);c.lineTo(px+k*0.64,py+k*0.66);c.lineTo(px+k*0.8,py+k*0.82);c.lineTo(px+k*0.22,py+k*0.82);c.lineTo(px+k*0.38,py+k*0.66);c.lineTo(px+k*0.38,py+k*0.54);c.closePath();c.fill();c.stroke();}
else if(u=='h'){for(i=0;i<8;i++){a=Math.PI*i/4;fdisc(c,px,py,k,0.5+Math.cos(a)*0.36,0.5+Math.sin(a)*0.36,0.09,'#9a958b');}c.fillStyle='#e0601c';c.beginPath();c.moveTo(px+k*0.5,py+k*0.2);c.quadraticCurveTo(px+k*0.8,py+k*0.55,px+k*0.5,py+k*0.74);c.quadraticCurveTo(px+k*0.2,py+k*0.55,px+k*0.5,py+k*0.2);c.fill();c.stroke();c.fillStyle='#ffd23f';c.beginPath();c.arc(px+k*0.5,py+k*0.58,k*0.08,0,Math.PI*2);c.fill();}
else if(u=='v'){fbox(c,px,py,k,0.12,0.12,0.76,0.76,'#55565c');c.strokeStyle='#d5d8dc';fdisc(c,px,py,k,0.35,0.62,0.11,null);fdisc(c,px,py,k,0.65,0.62,0.11,null);c.strokeStyle=INK;fdisc(c,px,py,k,0.5,0.3,0.1,'#1d1712');}
else if(u=='y'){fbox(c,px,py,k,0.1,0.1,0.8,0.8,'#9a958b');m=Math.round(0.1*k);i=Math.round(0.8*k);a=Math.round(0.32*k);c.beginPath();c.moveTo(px+m,py+m);c.lineTo(px+a,py+a);c.moveTo(px+m+i,py+m);c.lineTo(px+m+i-a+m,py+a);c.moveTo(px+m,py+m+i);c.lineTo(px+a,py+m+i-a+m);c.moveTo(px+m+i,py+m+i);c.lineTo(px+m+i-a+m,py+m+i-a+m);c.stroke();c.fillStyle='#1d1712';c.fillRect(px+a,py+a,m+i-2*a+m,m+i-2*a+m);c.strokeRect(px+a+0.5,py+a+0.5,m+i-2*a+m-1,m+i-2*a+m-1);}
else if(u=='i'){fbox(c,px,py,k,0.12,0.16,0.76,0.68,'#f4f5f2');fbox(c,px,py,k,0.22,0.4,0.56,0.34,'#bfe3f2');fbox(c,px,py,k,0.44,0.16,0.12,0.34,I);fdot(c,px,py,k,0.47,0.6,n,INK);}
c.restore();}
// ---- Markers ----
// The marker ids of a part: a piece's close its row, furniture's are its third field.
function marksOf(t){var r=t.l=='p'?row(PIECES,t.k):(t.l=='u'?row(FURN,t.k):null),m=r?r[t.l=='p'?9:2]:null;return m&&m.join?m:[];}
function markName(id){var r=row(MARKS,id);return r?r[1]:'';}
// A part's markers as small pictures, n pixels a side, each followed by its name when named is set.
function markList(t,n,named){var m=marksOf(t),h='',i,nm;for(i=0;i<m.length;i++){nm=esc(markName(m[i]));h+=named?'<span>'+markHtml(m[i],n,'')+nm+'</span>':markHtml(m[i],n,nm);}return h;}
// Furniture's markers sit in the bottom right corner of its tile, the first outermost; the corner holds two.
function sheetMarks(c,u,px,py,k){var m=marksOf({l:'u',k:u}),n=9,i;for(i=0;i<m.length&&i<2;i++)drawMark(c,m[i],px+k-1-(i+1)*n-i,py+k-1-n,n);}
// The key under the sheet: every marker a part of this window carries, in the markers' own order.
function markKey(){var used={},h='',i,j,m;for(i=0;i<PIECES.length;i++){m=marksOf({l:'p',k:PIECES[i][0]});for(j=0;j<m.length;j++)used[m[j]]=1;}for(i=0;i<FURN.length;i++){m=marksOf({l:'u',k:FURN[i][0]});for(j=0;j<m.length;j++)used[m[j]]=1;}
for(i=0;i<MARKS.length;i++)if(used[MARKS[i][0]]&&MARKS[i][1])h+='<span>'+markHtml(MARKS[i][0],10,'')+esc(MARKS[i][1])+'</span>';$('key').innerHTML=h;markPaint($('key'));$('vml').style.display=h?'':'none';}
// The way a chair at x,y turns: to the first table, desk or workbench beside it, north, south, east then west.
function chairSide(s,x,y){var D=[[0,-1],[0,1],[1,0],[-1,0]],i,u;for(i=0;i<4;i++){u=furnAt(s,x+D[i][0],y+D[i][1]);if(u=='t'||u=='e'||u=='b')return D[i];}return null;}
// The opening over stairs or a ladder of the storey below.
function drawOpening(c,px,py,k){c.save();c.strokeStyle=INK;c.setLineDash([3,2]);c.lineWidth=1;c.strokeRect(px+2.5,py+2.5,k-5,k-5);c.setLineDash([]);
c.fillStyle=INK;c.beginPath();c.moveTo(px+k/2,py+k-4);c.lineTo(px+k/2-k*0.16,py+k-4-k*0.22);c.lineTo(px+k/2+k*0.16,py+k-4-k*0.22);c.closePath();c.fill();c.beginPath();c.moveTo(px+k/2,py+5);c.lineTo(px+k/2,py+k-8);c.stroke();c.restore();}
// The rock a cellar is dug out of, over w by h pixels: dark earth, hatched.
function drawRock(c,w,h){var i;c.fillStyle=ROCK;c.fillRect(0,0,w,h);c.strokeStyle='rgba(20,12,6,0.38)';c.lineWidth=1;c.beginPath();for(i=-h;i<w;i+=8){c.moveTo(i+0.5,h);c.lineTo(i+h+0.5,0);}c.stroke();}
// What a mine support or a stone or concrete pillar at x,y holds in the cellar: the rock 2 tiles around it.
function drawHold(c,x,y,k){var x0=Math.max(1,x-2),y0=Math.max(1,y-2),x1=Math.min(SIDE,x+2),y1=Math.min(SIDE,y+2);c.save();c.fillStyle='rgba(255,217,133,0.09)';c.fillRect((x0-1)*k,(y0-1)*k,(x1-x0+1)*k,(y1-y0+1)*k);
c.strokeStyle='rgba(255,217,133,0.7)';c.lineWidth=1;c.setLineDash([4,3]);c.strokeRect((x0-1)*k+1.5,(y0-1)*k+1.5,(x1-x0+1)*k-3,(y1-y0+1)*k-3);c.setLineDash([]);c.restore();}
function drawAir(c,px,py,k){c.fillStyle='#b9a880';c.fillRect(px,py,k,k);c.fillStyle='rgba(42,28,14,0.22)';c.fillRect(px+Math.round(k/2)-1,py+Math.round(k/2)-1,2,2);}
function drawEraser(c,px,py,k){c.strokeStyle='#c0391b';c.lineWidth=Math.max(2,k/8);c.beginPath();c.moveTo(px+k*0.25,py+k*0.25);c.lineTo(px+k*0.75,py+k*0.75);c.moveTo(px+k*0.75,py+k*0.25);c.lineTo(px+k*0.25,py+k*0.75);c.stroke();}
function drawPin(c,px,py,k,on){c.save();c.fillStyle=on?'#fff6dc':'#ffd23f';c.strokeStyle=INK;c.lineWidth=1;c.beginPath();c.moveTo(px+k-1,py+1);c.lineTo(px+k-1,py+k*0.48);c.lineTo(px+k*0.52,py+1);c.closePath();c.fill();c.stroke();c.restore();}
// A tool's picture on a small canvas.
function icon(cv,t){var c=cv.getContext('2d'),k=cv.width;c.fillStyle=PAPER;c.fillRect(0,0,k,k);
if(t.l=='p')drawPiece(c,t.k,0,0,k,true,false,[0,-1]);else if(t.l=='f')drawFloor(c,t.k,0,0,k);else if(t.l=='r')drawRoof(c,t.k,0,0,k,true);else if(t.l=='u')drawFurn(c,t.k,0,0,k,null);else if(t.l=='x')drawEraser(c,0,0,k);else if(t.l=='n'){c.fillStyle='#efe4c4';c.fillRect(3,3,k-6,k-6);drawPin(c,2,2,k-4,false);}}

// ---- The sheet ----
function draw(){var x,y,c,px,py,p,b,i,f,n,showR=$('vr').checked,showB=$('vb').checked,showM=$('vm').checked,strong=cur.l=='r';
if(S==0)drawRock(g,SIDE*Z,SIDE*Z);else{g.fillStyle=PAPER;g.fillRect(0,0,SIDE*Z,SIDE*Z);}
for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){px=(x-1)*Z;py=(y-1)*Z;c=at(S,x,y);
if(S>1){if(isFloor(S,x,y)){g.fillStyle='#e7dcc0';g.fillRect(px,py,Z,Z);}else drawAir(g,px,py,Z);}
// A cellar tile is dug out of the rock; a laid floor covers the dug earth.
if(c&&(c[0]||S==0))drawFloor(g,c[0]||'d',px,py,Z);
if(S>1&&showB&&!(c&&c[1])){b=pieceAt(S-1,x,y);if(b&&!wayUp(S-1,x,y))drawPiece(g,b,px,py,Z,runsAcross(S-1,x,y),true,braceSide(S-1,x,y));}
if(S>1&&wayUp(S-1,x,y)&&!(c&&c[1]))drawOpening(g,px,py,Z);
// The shaft of a cellar ladder comes up through the ground floor tile above it.
if(S==1&&shaft(x,y)&&!(c&&c[1]))drawOpening(g,px,py,Z);
if(c&&c[1])drawPiece(g,c[1],px,py,Z,runsAcross(S,x,y),false,braceSide(S,x,y));
else if(c&&c[3]){drawFurn(g,c[3],px,py,Z,c[3]=='a'?chairSide(S,x,y):null);if(showM)sheetMarks(g,c[3],px,py,Z);}
if(c&&c[2]&&showR)drawRoof(g,c[2],px,py,Z,strong);}
g.strokeStyle='rgba(42,28,14,0.16)';g.lineWidth=1;g.beginPath();for(i=0;i<=SIDE;i++){g.moveTo(i*Z+0.5,0);g.lineTo(i*Z+0.5,SIDE*Z);g.moveTo(0,i*Z+0.5);g.lineTo(SIDE*Z,i*Z+0.5);}g.stroke();
if(S==0)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++)if(MINE[pieceAt(0,x,y)])drawHold(g,x,y,Z);
for(i=0;i<notes.length;i++){n=notes[i];if(n[0]==S)drawPin(g,(n[1]-1)*Z,(n[2]-1)*Z,Z,noteAt&&noteAt[0]==S&&noteAt[1]==n[1]&&noteAt[2]==n[2]);}
f=finding();if(f&&f.deck==S){g.strokeStyle=LEVEL[f.level][1];g.lineWidth=3;for(i=0;i<f.cells.length;i++){p=(f.cells[i]+'').split(',');g.strokeRect((+p[0]-1)*Z+2.5,(+p[1]-1)*Z+2.5,Z-5,Z-5);}
g.strokeStyle='#fff6dc';g.lineWidth=1;for(i=0;i<f.cells.length;i++){p=(f.cells[i]+'').split(',');g.strokeRect((+p[0]-1)*Z+0.5,(+p[1]-1)*Z+0.5,Z-1,Z-1);}}
if(drag&&drag.box){b=boxOf(drag);g.strokeStyle='#c0391b';g.setLineDash([5,3]);g.lineWidth=2;g.strokeRect((b[0]-1)*Z+1,(b[1]-1)*Z+1,(b[2]-b[0]+1)*Z-2,(b[3]-b[1]+1)*Z-2);g.setLineDash([]);}
else if(hov){g.strokeStyle='#c0391b';g.lineWidth=2;g.strokeRect((hov[0]-1)*Z+1,(hov[1]-1)*Z+1,Z-2,Z-2);}
tabs();where();}
function count(s){var n=0,k;for(k in cells)if(s===undefined||k.indexOf(s+',')==0)n++;return n;}
function where(){var t='',c,n,r,i;if(hov){c=at(S,hov[0],hov[1]);t=storeyName(S)+', tile '+hov[0]+','+hov[1]+': ';n=[];
if(c&&c[0]){r=row(FLOORS,c[0]);n.push(r?r[1]:c[0]);}if(c&&c[1]){r=row(PIECES,c[1]);n.push(r?r[1]:c[1]);}if(c&&c[3]){r=row(FURN,c[3]);n.push(r?r[1]:c[3]);}if(c&&c[2]){r=row(ROOFS,c[2]);n.push(r?r[1]:c[2]);}
if(!n.length)n.push(S==0?'solid rock':S==1&&shaft(hov[0],hov[1])?'the shaft down to the cellar':S>1?(isFloor(S,hov[0],hov[1])?'bare upper floor':(wayUp(S-1,hov[0],hov[1])?'the opening over the way up':'open air')):'bare ground');
t+=n.join(', ');for(i=0;i<notes.length;i++)if(notes[i][0]==S&&notes[i][1]==hov[0]&&notes[i][2]==hov[1])t+=' - note: '+notes[i][3];}
$('at').innerHTML=esc(t);$('dims').innerHTML=esc(storeyName(S))+' &middot; '+several(count(S),'tile')+' drawn';}
function tabs(){var h='<span class="hint">Storey</span>',s,cls,i,lv;for(s=0;s<=STOREYS;s++){cls=s==S?'on':'';if(count(s))cls+=' has';if(lofts[s])cls+=' loft';lv='';for(i=0;i<CHK.length;i++)if(CHK[i].deck==s&&CHK[i].level!='note'){if(CHK[i].level=='error')lv='bad';else if(!lv)lv='warn';}
h+='<button class="'+cls+' '+lv+'" onclick="storey('+s+')" title="'+esc(storeyName(s))+(lofts[s]?', a loft':'')+'">'+storeyTab(s)+'<i></i></button>';}
h+='<label'+(S<2?' class="off"':'')+' title="'+(S<2?'Only a storey above the ground floor can be a loft':'Lay this storey as a loft inside the storey below, on the same level')+'"><input type="checkbox" id="lf" onclick="loftSet()"'+(lofts[S]?' checked':'')+(S<2?' disabled':'')+'>Loft</label>';$('tabs').innerHTML=h;}
// A storey above the ground floor is a building level, or a loft on the level of the storey below.
function loftSet(){var before=snap();if(S<2)return;if(lofts[S])delete lofts[S];else lofts[S]=1;push(before);status('');after();}
function storey(s){S=s;hov=null;status('');fitTool();noteShut();draw();listNotes();}
// A tool that does not belong on this storey is put down for one that does.
function fitTool(){if(!fits(cur)){cur=S==0&&row(FLOORS,'d')?{l:'f',k:'d'}:{l:'p',k:'T'};tab=tabOf(cur);}marks();part();}

// ---- Drawing on it ----
function snap(){return JSON.stringify([cells,notes,lofts]);}
function restore(t){var o=JSON.parse(t);cells=o[0];notes=o[1];lofts=o[2]||{};}
function push(t){hist.push(t||snap());if(hist.length>60)hist.shift();fut=[];}
function undo(){if(!hist.length){status('Nothing to undo.');return;}fut.push(snap());restore(hist.pop());status('');after();}
function redo(){if(!fut.length){status('Nothing to redo.');return;}hist.push(snap());restore(fut.pop());status('');after();}
function after(){rev++;if($('st').innerHTML=='Saved on the sheet.')status('');draw();listNotes();changed();}
// Sets one of a tile's four keys (i: 0 floor, 1 piece, 2 roof, 3 furniture); '' clears it.
// A piece and furniture never share a tile: furniture is not drawn where a piece stands, and a piece drawn over furniture takes it off.
// In the cellar a tile with a piece or furniture stays dug: taking a laid floor off leaves the dug-out floor, and taking that off a bare tile fills it in.
function put(s,x,y,i,v){var k=key(s,x,y),c=cells[k];if(!inGrid(x,y)||!allowed(s,i,v))return false;if(i==3&&v&&c&&c[1])return false;if(s==0&&i==0&&!v&&c&&(c[0]!='d'||c[1]||c[3]))v='d';if(!c){if(!v)return false;c=cells[k]=['','','',''];}if(c[i]==v)return false;c[i]=v;if(i==1&&v)c[3]='';if(s==0&&!c[0]&&(c[1]||c[3]))c[0]='d';if(!c[0]&&!c[1]&&!c[2]&&!c[3])delete cells[k];return true;}
function wipe(s,x,y){var k=key(s,x,y);if(!cells[k])return false;delete cells[k];return true;}
function layer(){return lay(cur.l);}
// Draws with the picked tool on one tile of this storey.
function one(x,y,right){if(cur.l=='x')return wipe(S,x,y);if(cur.l=='n')return false;if(cur.l=='u'&&!right&&inGrid(x,y)&&pieceAt(S,x,y))blocked=pieceAt(S,x,y);return put(S,x,y,layer(),right?'':cur.k);}
function boxOf(d){return [Math.min(d.x0,d.x),Math.min(d.y0,d.y),Math.max(d.x0,d.x),Math.max(d.y0,d.y)];}
// A box of walls is its outline; floors, roofing, furniture and the eraser fill it.
function box(d){var b=boxOf(d),x,y,did=false,ring=cur.l=='p'&&wallish(cur.k)&&!d.right;
for(y=b[1];y<=b[3];y++)for(x=b[0];x<=b[2];x++){if(ring&&x>b[0]&&x<b[2]&&y>b[1]&&y<b[3])continue;if(one(x,y,d.right))did=true;}return did;}
function pos(e){var cv=$('g'),r=cv.getBoundingClientRect(),x=Math.floor((e.clientX-r.left-2)/Z)+1,y=Math.floor((e.clientY-r.top-2)/Z)+1;return inGrid(x,y)?[x,y]:null;}
function boxMode(){drag=null;}
function hook(){var cv=$('g');cv.onmousedown=function(e){e=e||window.event;var p=pos(e),right=e.button==2;if(!p||e.button==1)return;if(e.preventDefault)e.preventDefault();
if(rp.open){status(rp.drawn?'Choose Use this room, then draw on it.':'Pick a room, or Cancel to draw by hand.');return;}
if(cur.l=='n'&&!right){noteOpen(p[0],p[1]);return;}
drag={x0:p[0],y0:p[1],x:p[0],y:p[1],right:right,box:$('bx').checked,before:snap()};stroked=false;blocked='';status('');
if(!drag.box&&one(p[0],p[1],right)){stroked=true;}draw();};
cv.onmousemove=function(e){e=e||window.event;var p=pos(e);if(drag&&e.buttons!==undefined&&!e.buttons){finish();}
if(!p){if(hov){hov=null;draw();}return;}if(hov&&hov[0]==p[0]&&hov[1]==p[1])return;hov=p;
if(drag){drag.x=p[0];drag.y=p[1];if(!drag.box&&one(p[0],p[1],drag.right))stroked=true;}draw();peekAt();};
cv.onmouseleave=function(){if(hov){hov=null;draw();peekAt();}};
cv.oncontextmenu=function(){return false;};
document.onmouseup=function(){finish();};}
function finish(){var d=drag;if(!d)return;drag=null;if(d.box&&box(d))stroked=true;if(stroked){push(d.before);after();}else draw();
if(blocked){status('Furniture goes on a tile with no piece: clear the '+esc(toolName({l:'p',k:blocked}))+' first.');blocked='';}}
function roofStorey(){var seen={},q=[],i,x,y,p,n,did=false,r=cur.l=='r'?cur.k:(lastRoof()||'w'),before=snap(),D=[[0,-1],[0,1],[-1,0],[1,0]];if(S==0){status('A cellar needs no roof: the rock overhead is its ceiling.');return;}
// Everything the weather cannot walk to from beyond the sheet, doors shut.
for(i=1;i<=SIDE;i++){q.push([i,0],[i,SIDE+1],[0,i],[SIDE+1,i]);}
while(q.length){p=q.shift();for(i=0;i<4;i++){x=p[0]+D[i][0];y=p[1]+D[i][1];if(!inGrid(x,y)||seen[x+','+y])continue;n=pieceAt(S,x,y);if(solid(n)||kindOf(n)=='door')continue;seen[x+','+y]=1;q.push([x,y]);}}
for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){if(seen[x+','+y])continue;n=kindOf(pieceAt(S,x,y));if(n=='stairs'||n=='ladder')continue;if(!roofAt(S,x,y)&&put(S,x,y,2,r))did=true;}
if(!did){status('Nothing to roof: draw walls all the way round a room first.');return;}push(before);status('');after();}
function lastRoof(){var k;for(k in cells)if(cells[k][2])return cells[k][2];return '';}
function copyBelow(){var x,y,p,d,did=false,before=snap();if(S<2){status(S==0?'Nothing lies under the cellar to copy.':'The ground floor has no storey below it.');return;}
for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){p=pieceAt(S-1,x,y);d=kindOf(p);if(!p||d=='stairs'||d=='ladder'||!isFloor(S,x,y)||pieceAt(S,x,y))continue;
// Furniture is not copied. A door upstairs opens on a drop: it becomes a window of the wall it stands in.
if(d=='door')p=masonry(S-1,x,y)?'M':'N';if(put(S,x,y,1,p))did=true;}
if(!did){status('Nothing to copy: roof the storey below first, wall tiles included.');return;}push(before);status('');after();}
function masonry(s,x,y){var D=[[0,-1],[0,1],[-1,0],[1,0]],i,r;for(i=0;i<4;i++){r=row(PIECES,pieceAt(s,x+D[i][0],y+D[i][1]));if(r&&r[2]!='door'&&r[3]>=4)return true;}return false;}
// ---- Pillars ----
// "Place pillars": the fewest it finds that hold every roof drawn, added to what is there. The rules are the server's (roof_fault_of() in
// house_plan.dm): within reach of a support on the ground floor or under loft boards; upstairs one beside the tile or on two sides of it, each over a
// support of the storey below. The server's checks have the last word.
// None stands on furniture, before a door, or where it would cut off floor or furniture that can be reached now.
function stackBase(s){while(s>1&&lofts[s])s--;return s;}
function blocksWay(s,x,y){var u=furnAt(s,x,y);return solid(pieceAt(s,x,y))||(!!u&&marksOf({l:'u',k:u}).indexOf('blocks')>=0);}
function pillarsFor(K){var N=SIDE*SIDE,D=[[0,-1],[0,1],[-1,0],[1,0]],pr=row(PIECES,K)[4],top=0,s,x,y,i,j,c,b,d,r,seed=7;
function I(s,x,y){return (s-1)*N+(y-1)*SIDE+x-1;}
function rnd(){seed=(seed*16807)%2147483647;return seed/2147483647;}
for(s=1;s<=STOREYS;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++)if(roofAt(s,x,y)||pieceAt(s,x,y))top=s;
// What stands there already: how far each piece holds a roof (a brace lengthens its wall's reach), 0 for nothing or a piece on nothing.
var M=top*N,reach=[],stand=[],free=[],cost=[],shut=[],needs=[],hits=[],cnt=[],two=[],on=[],comp=[],size=[],spots=[];
for(i=0;i<M;i++){reach[i]=0;stand[i]=0;free[i]=0;cost[i]=0;hits[i]=null;on[i]=0;comp[i]=-1;}
for(s=1;s<=top;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){r=row(PIECES,pieceAt(s,x,y));if(!r)continue;i=I(s,x,y);
if(r[3]>0){reach[i]=Math.max(reach[i],r[4]);stand[i]=1;}
else if(r[8]){d=braceSide(s,x,y);if(d){j=I(s,x+d[0]*r[6],y+d[1]*r[6]);reach[j]=Math.max(reach[j],r[8]);}}}
function under(s,x,y,pillars){var a,b;for(b=-1;b<=1;b++)for(a=-1;a<=1;a++)if(inGrid(x+a,y+b)&&(stand[I(s-1,x+a,y+b)]||(pillars&&on[I(s-1,x+a,y+b)])))return true;return false;}
for(s=2;s<=top;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){i=I(s,x,y);if(stand[i]&&!(isFloor(s,x,y)&&under(s,x,y,false)))stand[i]=0;}
// The roofing to hold, by the storey whose supports hold it: the roof over a stack of lofts stands over the room at its base.
var at2=[];for(i=0;i<M;i++)at2[i]=[];
for(s=1;s<=top;s++){b=lofts[s+1]?s:stackBase(s);for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++)if(roofAt(s,x,y)){j=needs.length;needs.push([s,x,y]);two[j]=b>1&&!lofts[s+1];cnt[j]=[0,0,0,0,0,0,0,0,0];at2[I(b,x,y)].push(j);}}
function touch(s,x,y,far){var out=[],a,b,l,m,n;for(b=-far;b<=far;b++)for(a=-far;a<=far;a++)if(inGrid(x+a,y+b)){l=at2[I(s,x+a,y+b)];m=Math.abs(a)<=1&&Math.abs(b)<=1?4:((b>0)-(b<0)+1)*3+(a>0)-(a<0)+1;for(n=0;n<l.length;n++)out.push(l[n],m);}return out;}
for(s=1;s<=top;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){i=I(s,x,y);if(stand[i]){r=touch(s,x,y,reach[i]);for(j=0;j<r.length;j+=2)cnt[r[j]][r[j+1]]++;}}
// 0 for a tile nothing holds, 1 for one held from a single side that needs two, 2 for one that is held.
function state(j){var c=cnt[j],n=0,k;if(c[4])return 2;for(k=0;k<9;k++)if(c[k])n++;return n>1||(n&&!two[j])?2:n;}
// Where a pillar may stand, and what is against it: beside a wall, in front of a window, by the stairs.
for(s=1;s<=top;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++){i=I(s,x,y);
if(!blocksWay(s,x,y)&&isFloor(s,x,y)&&!(s>1&&wayUp(s-1,x,y))&&comp[i]<0&&(roofAt(s,x,y)||pieceAt(s,x,y))){c=size.length;size[c]=0;spots[c]=i;r=[[x,y]];comp[i]=c;while(r.length){b=r.pop();size[c]++;for(d=0;d<4;d++){var ax=b[0]+D[d][0],ay=b[1]+D[d][1];if(!inGrid(ax,ay))continue;j=I(s,ax,ay);if(comp[j]<0&&!blocksWay(s,ax,ay)&&isFloor(s,ax,ay)&&!(s>1&&wayUp(s-1,ax,ay))&&(roofAt(s,ax,ay)||pieceAt(s,ax,ay))){comp[j]=c;r.push([ax,ay]);}}}}
if(pieceAt(s,x,y)||furnAt(s,x,y)||!roofAt(s,x,y)||!isFloor(s,x,y)||(s>1&&wayUp(s-1,x,y)))continue;free[i]=1;
for(d=0;d<4;d++){var p1=pieceAt(s,x+D[d][0],y+D[d][1]),k1=kindOf(p1),k2=kindOf(pieceAt(s,x+2*D[d][0],y+2*D[d][1]));if(k1=='door')free[i]=0;for(j=2;j<5;j++)if(kindOf(pieceAt(s,x+j*D[d][0],y+j*D[d][1]))=='door')cost[i]+=2;
if(k1=='window')cost[i]+=5;if(k1=='wall'||k1=='window')cost[i]+=4;else if(k2=='wall'||k2=='window')cost[i]+=2;
if(k1=='stairs'||k1=='ladder'||(s>1&&wayUp(s-1,x+D[d][0],y+D[d][1])))cost[i]+=20;if(furnAt(s,x+D[d][0],y+D[d][1]))cost[i]+=1;}}
// Furniture and stair heads somebody can step up to now.
var keepers=[];
for(s=1;s<=top;s++)for(y=1;y<=SIDE;y++)for(x=1;x<=SIDE;x++)if(furnAt(s,x,y)||(s>1&&wayUp(s-1,x,y)))keepers.push([s,x,y]);
function stepUp(k){var d,a,b;for(d=0;d<4;d++){a=k[1]+D[d][0];b=k[2]+D[d][1];if(inGrid(a,b)&&comp[I(k[0],a,b)]>=0&&!on[I(k[0],a,b)])return true;}return false;}
for(i=keepers.length-1;i>=0;i--)if(!stepUp(keepers[i]))keepers.splice(i,1);
var mark=[],round=0;for(i=0;i<M;i++)mark[i]=0;
function walkable(){var c,i,x,y,s,q,n,d,a,b,j,got,lost=[];for(i=0;i<keepers.length;i++)if(!stepUp(keepers[i]))return false;
for(i=0;i<set.length;i++){c=comp[set[i]];if(c>=0)lost[c]=(lost[c]||0)+1;}
for(c=0;c<size.length;c++){if(!lost[c]||lost[c]==size[c])continue;round++;j=spots[c];s=Math.floor(j/N)+1;
if(on[j]){for(j=(s-1)*N;comp[j]!=c||on[j];j++);}
q=[j];mark[j]=round;got=0;while(q.length){j=q.pop();got++;a=j%N;x=a%SIDE;y=(a-x)/SIDE;for(d=0;d<4;d++){a=x+D[d][0];b=y+D[d][1];if(a<0||b<0||a>=SIDE||b>=SIDE)continue;n=(s-1)*N+b*SIDE+a;if(comp[n]==c&&!on[n]&&mark[n]!=round){mark[n]=round;q.push(n);}}}
if(got+lost[c]!=size[c])return false;}return true;}
var set=[];
function hit(i){return hits[i]||(hits[i]=touch(Math.floor(i/N)+1,i%SIDE+1,Math.floor(i%N/SIDE)+1,pr));}
function add(i,n){var h=hit(i),j;for(j=0;j<h.length;j+=2)cnt[h[j]][h[j+1]]+=n;if(n>0){on[i]=1;set.push(i);}else{on[i]=0;set.splice(set.indexOf(i),1);}}
// A pillar at i with the ones it needs under it, or null.
function chain(i){var out=[i],s=Math.floor(i/N)+1,x=i%SIDE+1,y=Math.floor(i%N/SIDE)+1;if(!free[i]||on[i])return null;while(s>1&&!under(s,x,y,true)){s--;i-=N;if(!free[i]||on[i])return null;out.push(i);}return out;}
function value(l){var v=0,n,h,j,b;for(n=0;n<l.length;n++){h=hit(l[n]);for(j=0;j<h.length;j+=2){b=state(h[j]);if(b==2)continue;cnt[h[j]][h[j+1]]++;v+=state(h[j])-b;cnt[h[j]][h[j+1]]--;}}return v;}
function wanting(){var j,n=0;for(j=0;j<needs.length;j++)if(state(j)<2)n++;return n;}
function fill(noise,most){var banned={},i,l,v,best,bv,n;while(set.length<most){best=null;bv=0;
for(i=0;i<M;i++){if(!free[i]||on[i]||banned[i])continue;l=chain(i);if(!l)continue;v=value(l);if(!v)continue;v=v/l.length-cost[i]*0.15+rnd()*noise;if(!best||v>bv){best=l;bv=v;}}
if(!best)return;for(n=best.length-1;n>=0;n--)add(best[n],1);if(!walkable()){for(n=0;n<best.length;n++)add(best[n],-1);banned[best[0]]=1;}}}
function stands2(){var n,i;for(n=0;n<set.length;n++){i=set[n];if(i>=N&&!under(Math.floor(i/N)+1,i%SIDE+1,Math.floor(i%N/SIDE)+1,true))return false;}return true;}
// Takes off every pillar the roof does without, the worst placed first.
function prune(){var l=set.slice(),n,j,h,ok;l.sort(function(a,b){return cost[b]-cost[a]||b-a;});for(n=0;n<l.length;n++){h=hit(l[n]);ok=[];for(j=0;j<h.length;j+=2)ok.push(state(h[j]));add(l[n],-1);for(j=0;j<h.length;j+=2)if(state(h[j])<ok[j/2])break;if(j<h.length||!stands2())add(l[n],1);}}
// Fewest first; then out on the floor, in few straight lines, none crowding another, and evenly: near every tile they hold.
function score(){var n,m,v=0,X={},Y={},l=0,i,x,y,e=0,P=[],d,t;for(n=0;n<set.length;n++){i=set[n];v+=cost[i];x=i%SIDE+1;y=Math.floor(i%N/SIDE)+1;s=Math.floor(i/N)+1;if(!X[x]){X[x]=1;l++;}if(!Y[y]){Y[y]=1;l++;}
for(m=0;m<P.length;m++)if(P[m][0]==s&&Math.max(Math.abs(P[m][1]-x),Math.abs(P[m][2]-y))<3)v+=20;P.push([s,x,y]);}
for(n=0;n<needs.length;n++){t=needs[n];d=50;for(m=0;m<P.length;m++)if(P[m][0]==t[0])d=Math.min(d,(P[m][1]-t[1])*(P[m][1]-t[1])+(P[m][2]-t[2])*(P[m][2]-t[2]));e+=d;}
return wanting()*1e6+set.length*1000+v+l*3+8*e/needs.length;}
function clear(){while(set.length)add(set[set.length-1],-1);}
function use(l){var n;clear();l=l.slice().sort(function(a,b){return a-b;});for(n=0;n<l.length;n++)add(l[n],1);}
var best=[],bs=score(),v,tries,n,a,l;if(!wanting())return {add:[],left:0};
function keep(){var v=score();if(v<bs){bs=v;best=set.slice();return true;}return false;}
// Plain grids over the box of what is wanting, then changes to the best so far.
var x0=99,x1=0,y0=99,y1=0,X=[],Y=[];for(j=0;j<needs.length;j++)if(state(j)<2){x0=Math.min(x0,needs[j][1]);x1=Math.max(x1,needs[j][1]);y0=Math.min(y0,needs[j][2]);y1=Math.max(y1,needs[j][2]);}
function lines(a,b){var out=[],seen={},k,m,i,l;for(k=1;k<=6;k++)for(m=0;m<4;m++){l=[];for(i=0;i<k;i++)l.push(k==1?Math.floor((a+b)/2)+(m==1?1:0):Math.round(a+m+i*(b-a-2*m)/(k-1)));if(k>1&&(b-a-2*m)<2*(k-1))continue;if(!seen[l]){seen[l]=1;out.push(l);}}return out;}
X=lines(x0,x1);Y=lines(y0,y1);fill(0,60);prune();keep();
var grids=[];for(a=0;a<X.length;a++)for(b=0;b<Y.length;b++)grids.push([X[a],Y[b]]);grids.sort(function(p,q){return p[0].length*p[1].length-q[0].length*q[1].length;});
for(n=0;n<grids.length;n++){if(grids[n][0].length*grids[n][1].length>(bs<1e6?best.length:60))break;clear();
for(s=1;s<=top;s++)for(a=0;a<grids[n][0].length;a++)for(b=0;b<grids[n][1].length;b++){i=I(s,grids[n][0][a],grids[n][1][b]);if(free[i]&&(s==1||under(s,grids[n][0][a],grids[n][1][b],true)))add(i,1);}
if(!walkable())continue;if(!wanting()){prune();keep();}}
var now=best.slice(),ns=bs;
for(tries=0;tries<40&&best.length>1;tries++){use(now);n=1+Math.floor(rnd()*Math.min(4,Math.max(1,now.length-1)));i=now[Math.floor(rnd()*now.length)];
// A few that stand near one another come off together, on every storey, and the gap is filled another way.
l=now.slice().sort(function(p,q){function far(t){return Math.max(Math.abs(t%SIDE-i%SIDE),Math.abs(Math.floor(t%N/SIDE)-Math.floor(i%N/SIDE)));}return far(p)-far(q)||p-q;}).slice(0,n*top);
for(a=0;a<l.length;a++)add(l[a],-1);for(a=set.length-1;a>=0;a--)if(!stands2()&&set[a]>=N)add(set[a],-1);
fill(6,now.length+1);prune();v=score();if(v<=ns+(rnd()<0.1?1000:0)){now=set.slice();ns=v;}keep();}
use(best);n=[];for(i=0;i<needs.length;i++)if(state(i)<2)n.push(needs[i]);
return {add:best.map(function(i){return [Math.floor(i/N)+1,i%SIDE+1,Math.floor(i%N/SIDE)+1];}),left:n.length};}
// Puts them up: the picked pillar when it is one that holds a roof, else roof supports, or stone pillars where a house is too tall for timber.
function placePillars(){var before=snap(),k,s,top=0,K='',r=cur.l=='p'?row(PIECES,cur.k):null,A,i,did=0,t;for(k in cells){s=+k.split(',')[0];if(s>0&&cells[k][2])top=Math.max(top,s);}
if(!top){status('Draw the roofing first: pillars go where a roof needs them.');return;}
if(r&&r[2]=='pillar'&&r[4]>0&&r[3]>=top)K=r[0];for(i=0;!K&&i<PIECES.length;i++)if(PIECES[i][2]=='pillar'&&PIECES[i][4]>0&&PIECES[i][3]>=top)K=PIECES[i][0];if(!K)return;
A=pillarsFor(K);for(i=0;i<A.add.length;i++){t=A.add[i];if(put(t[0],t[1],t[2],1,K))did++;}if(did){push(before);after();}
t=several(A.left,'roof tile')+(A.left==1?' still needs':' still need')+' holding up: see the checks.';
status(did?'Placed '+several(did,row(PIECES,K)[1])+'.'+(A.left?' '+cap(t):''):A.left?cap(t):'Every roof is held up already.');}
function clearStorey(){var k,before=snap(),did=false,i;for(k in cells)if(k.indexOf(S+',')==0){delete cells[k];did=true;}for(i=notes.length-1;i>=0;i--)if(notes[i][0]==S){notes.splice(i,1);did=true;}if(!did)return;push(before);status('');after();}
function load(sheet){var i,t;$('nm').value=sheet[0];cells={};notes=[];for(i=0;i<sheet[1].length;i++){t=sheet[1][i];if(inGrid(+t[1],+t[2]))cells[key(+t[0],+t[1],+t[2])]=[t[3]||'',t[4]||'',t[5]||'',t[4]?'':(t[6]||'')];}
for(i=0;i<(sheet[2]||[]).length;i++){t=sheet[2][i];notes.push([+t[0],+t[1],+t[2],t[3]+'']);}
lofts={};for(i=0;i<(sheet[3]||[]).length;i++){t=+sheet[3][i];if(t>=2&&t<=STOREYS)lofts[t]=1;}}
function loadExample(){var i=$('ex').value;if(i==='')return;push();load(EXAMPLES[+i]);$('ex').value='';S=1;fitTool();status('');after();}

// ---- The palette ----
function tool(l,k){if(!fits({l:l,k:k})){status(S>0?'A dug-out floor is drawn only in the cellar.':l=='r'?'A cellar takes no roofing: the rock overhead is its ceiling.':'A cellar takes no stairs: put a ladder in it.');return;}cur={l:l,k:k};marks();part();draw();if(l!='n')noteShut();}
function tid(t){return 't_'+t.l+'_'+t.k;}
// The palette shows one group at a time: walls and openings, floors and roofing, or furniture. A dot marks the group of the picked part.
function tabOf(t){return t.l=='p'?'w':(t.l=='f'||t.l=='r'?'f':(t.l=='u'?'u':''));}
function tabTo(x){tab=x;marks();}
function pbtn(t,name,sub){return '<button id="'+tid(t)+'" onclick="tool(\''+t.l+'\',\''+t.k+'\')"><canvas class="ic" width="24" height="24"></canvas><span class="nm"><span class="bl"><span class="bn">'+esc(cap(name))+'</span>'+markList(t,10,false)+'</span>'+(sub?'<u>'+esc(sub)+'</u>':'')+'</span></button>';}
function carries(r){if(r[0]=='Y')return 'holds the rock 2 tiles';if(r[2]=='brace')return (r[7]?'wall carries +'+r[7]:'')+(r[8]?(r[7]?', ':'wall ')+'reaches '+r[8]:'');return r[3]?'carries '+r[3]+(r[2]=='pillar'?', reaches '+r[4]:''):(KINDS[r[2]]||'');}
function palette(){var h=['','','','','',''],i,r,b,t,all=[];
for(i=0;i<PIECES.length;i++){r=PIECES[i];t={l:'p',k:r[0]};all.push(t);h[r[2]=='wall'||r[2]=='pillar'||r[2]=='brace'?0:1]+=pbtn(t,r[1],carries(r));}
for(i=0;i<FLOORS.length;i++){r=FLOORS[i];t={l:'f',k:r[0]};all.push(t);h[2]+=pbtn(t,r[1],r[2]?'a foundation':(r[3]?'digs the cellar':''));}
for(i=0;i<ROOFS.length;i++){r=ROOFS[i];t={l:'r',k:r[0]};all.push(t);h[3]+=pbtn(t,r[1].replace(/ roof$/,''),'');}
for(i=0;i<FURN.length;i++){r=FURN[i];t={l:'u',k:r[0]};all.push(t);h[5]+=pbtn(t,r[1],'');}
t={l:'x',k:'x'};all.push(t);h[4]+=pbtn(t,'eraser','clears a tile');t={l:'n',k:'note'};all.push(t);h[4]+=pbtn(t,'note','pin words to a tile');
$('pw').innerHTML=h[0];$('po').innerHTML=h[1];$('pf').innerHTML=h[2];$('pr').innerHTML=h[3];$('pt').innerHTML=h[4];$('pu').innerHTML=h[5];
for(i=0;i<all.length;i++){b=$(tid(all[i]));if(b)icon(b.getElementsByTagName('canvas')[0],all[i]);}markPaint($('side'));markKey();marks();}
// A tool that does not belong on this storey is greyed; the dug-out floor is offered only in the cellar.
function marks(){var b=document.getElementsByTagName('button'),i,q,ok;for(i=0;i<b.length;i++)if(b[i].id.indexOf('t_')==0){q=b[i].id.split('_');ok=fits({l:q[1],k:q.slice(2).join('_')});b[i].className=(b[i].id==tid(cur)?'on':'')+(ok?'':' off');b[i].style.display=!ok&&q[1]=='f'?'none':'';}
for(i=0;i<3;i++){q='wfu'.charAt(i);$('tb_'+q).className=(tab==q?'on':'')+(tabOf(cur)==q?' has':'');$('g_'+q).style.display=tab==q?'':'none';}
$('brf').disabled=$('bcp').disabled=S==0;}
function helpKey(t){return t.l=='f'?'floor_'+t.k:(t.l=='r'?'roof_'+t.k:(t.l=='u'?'furn_'+t.k:t.k));}
function toolOfHelp(k){if(k.indexOf('floor_')==0)return {l:'f',k:k.substring(6)};if(k.indexOf('roof_')==0)return {l:'r',k:k.substring(5)};if(k.indexOf('furn_')==0)return {l:'u',k:k.substring(5)};if(k=='x')return {l:'x',k:'x'};if(k=='note')return {l:'n',k:'note'};return {l:'p',k:k};}
function toolName(t){var r;if(t.l=='x')return 'eraser';if(t.l=='n')return 'note';r=row(tableOf(t.l),t.k);return r?r[1]:t.k;}

// ---- Notes ----
function cleanNote(t){return (t+'').replace(/_/g,' ').replace(/[^A-Za-z0-9 !()+\-.:=?]/g,'').replace(/^\s+|\s+$/g,'').substring(0,NOTELEN);}
function noteIndex(s,x,y){for(var i=0;i<notes.length;i++)if(notes[i][0]==s&&notes[i][1]==x&&notes[i][2]==y)return i;return -1;}
function noteOpen(x,y){var i=noteIndex(S,x,y);if(rp.open)return;noteAt=[S,x,y];$('ned').style.display='block';$('nwh').innerHTML=esc(storeyName(S)+', tile '+x+','+y);$('ntx').value=i>=0?notes[i][3]:'';draw();listNotes();try{$('ntx').focus();}catch(e){}}
function noteShut(){if(!noteAt)return;noteAt=null;$('ned').style.display='none';draw();listNotes();}
function noteSave(){var t=cleanNote($('ntx').value),i,before=snap();if(!noteAt)return;if(!t){noteDrop();return;}i=noteIndex(noteAt[0],noteAt[1],noteAt[2]);
if(i<0&&notes.length>=NOTES){status('A plan holds '+NOTES+' notes. Take one off first.');return;}
if(i>=0){if(notes[i][3]==t){noteShut();return;}notes[i][3]=t;}else notes.push([noteAt[0],noteAt[1],noteAt[2],t]);push(before);noteAt=null;$('ned').style.display='none';status('');after();}
function noteDrop(){var i,before=snap();if(!noteAt)return;i=noteIndex(noteAt[0],noteAt[1],noteAt[2]);if(i<0){noteShut();return;}notes.splice(i,1);push(before);noteAt=null;$('ned').style.display='none';status('');after();}
function noteGo(i){var n=notes[i];if(!n)return;S=n[0];fitTool();noteOpen(n[1],n[2]);}
function listNotes(){var h='',i,n;for(i=0;i<notes.length;i++){n=notes[i];h+='<div class="nt'+(noteAt&&noteAt[0]==n[0]&&noteAt[1]==n[1]&&noteAt[2]==n[2]?' on':'')+'" onclick="noteGo('+i+')" title="Click to show and edit it"><b>'+storeyTab(n[0])+' '+n[1]+','+n[2]+'</b><span>'+esc(n[3])+'</span></div>';}
if(!notes.length&&!noteAt)h='<span class="hint">No notes yet. Pick the note tool and click a tile to pin one.</span>';$('notes').innerHTML=h;$('ntn').innerHTML=notes.length+' of '+NOTES;fit();}

// ---- Talking to the server ----
function code(){var nm=$('nm').value.replace(/[\/;,]/g,' ').replace(/^\s+|\s+$/g,'').replace(/ /g,'_'),runs=[],nt=[],lf=[],s,x,y,c,d,t,n,i;if(!nm)nm='house';
for(s=0;s<=STOREYS;s++)for(y=1;y<=SIDE;y++){x=1;while(x<=SIDE){c=cells[key(s,x,y)];if(!c){x++;continue;}t=(c[0]||'-')+(c[1]||'-')+(c[2]||'-')+(c[3]||'');n=1;
while(x+n<=SIDE){d=cells[key(s,x+n,y)];if(!d||(d[0]||'-')+(d[1]||'-')+(d[2]||'-')+(d[3]||'')!=t)break;n++;}runs.push(s+','+x+','+y+','+n+','+t);x+=n;}}
for(i=0;i<notes.length;i++)nt.push(notes[i][0]+','+notes[i][1]+','+notes[i][2]+','+notes[i][3].replace(/ /g,'_'));
// The storeys laid as lofts close the code, lowest first, when there are any.
for(s=2;s<=STOREYS;s++)if(lofts[s])lf.push(s);
return 'C13HOUSE/1/'+nm+'/'+runs.join(';')+'/'+nt.join(';')+(lf.length?'/'+lf.join(','):'');}
function go(q){window.location='byond://?src='+REF+'&'+q;}
function waiting(){return parts!==null&&new Date().getTime()-busy<4000;}
// Export saves like Save and then shows the code; Import asks for one.
function exportCode(){send('export');}
function importCode(){if(timer){clearTimeout(timer);timer=null;}go('house=import');}
function send(save){var p,j;if(timer){clearTimeout(timer);timer=null;}if(waiting()){if(save)status('Wait a moment...');dirty=true;return;}
p=code();if(p.length>MAX){status('The plan is too detailed for one sheet: simplify it, or split the house over two plans.');return;}
parts=[];for(j=0;j<p.length;j+=PART)parts.push(p.substring(j,j+PART));busy=new Date().getTime();dirty=false;if(save){sendRev=rev;status('Saving...');}
go('house=begin&n='+parts.length+'&mode='+(save=='export'?'export':save?'save':'preview')+'&name='+encodeURIComponent($('nm').value));}
function houseAck(n){n=parseInt(n,10);if(!parts)return;if(n<parts.length){go('house=part&i='+n+'&d='+encodeURIComponent(parts[n]));return;}parts=null;go('house=end');}
function done(){parts=null;if(dirty){dirty=false;changed();}}
// The server answers once per 0.3 s: wait out the gap, so the last change
// is never the one it skips.
function changed(){if(timer)clearTimeout(timer);timer=setTimeout(function(){timer=null;send(0);},450);}
function status(t){$('st').innerHTML=t;}
// A status in place of a room: the ask came too soon, so it is sent again.
function houseStatus(t){if(rp.flight&&t=='One moment, then try again.'){rp.flight=false;rp.sent=new Date().getTime();if(rp.tries++<5){rp.want=true;roomPump();}else{status(esc(t));roomPaint();}return;}if(t!=='')status(esc(t));done();}
function houseSaved(){savedRev=sendRev;}
// Leaving with changes the sheet does not hold yet says so beside Save.
function unsaved(){return rev!=savedRev;}
function parse(s){var A=null;try{A=JSON.parse(s);}catch(e){A=null;}
if(!A){s=(s+'').replace(/\+/g,' ');try{s=decodeURIComponent(s);}catch(e2){}try{A=JSON.parse(s);}catch(e3){A=null;}}
return A;}
// The server's answer: the figures and the findings.
function housePlan(s){var A=parse(s),o,i,p=[],m=[];if(!A){done();return;}
o='';
for(i=0;i<(A.parts||[]).length;i++)p.push('<b>'+(+A.parts[i][1])+'</b> '+esc(plural(+A.parts[i][1],A.parts[i][0])));
for(i=0;i<(A.materials||[]).length;i++)m.push('<b>'+(+A.materials[i][1])+'</b> '+esc(A.materials[i][0]));
o+='<div><span class="hint">Parts</span> &nbsp;'+(p.length?p.join(', '):'none yet')+'</div>';
if(m.length)o+='<div style="margin-top:3px"><span class="hint">About</span> &nbsp;'+m.join(', ')+' <span class="hint">by the usual recipes</span></div>';
$('stats').innerHTML=o;$('figk').innerHTML=A.storeys||count(0)?(A.storeys?several(+A.storeys,'storey')+(count(0)?' and a cellar':''):'a cellar')+' &middot; '+(+A.wide)+' by '+(+A.deep)+' tiles':'nothing drawn';checks(A.checks||[]);done();}

// ---- Plan a room ----
// The panel takes the place of the palette. A pick asks the server for the room and it is drawn on the sheet, in place of
// what was there. Everything picked while the panel is open is one undo step: Use this room keeps the room, with the
// drawing from before as the step back; Cancel puts that drawing back.
// One ask is out at a time and at least 0.4 s after the last (the server answers one per 0.3 s); the newest choice is sent when the answer comes.
function roomWord(n){return ['no','one','two','three','four','five','six'][n]||n;}
function roomBtn(f,v,name,on,off){return '<button'+(on?' class="on"':'')+(off?' disabled':'')+' onclick="roomPick(\''+f+'\',\''+(v+'').replace(/\W/g,'')+'\')">'+esc(name)+'</button>';}
function roomPaint(){var h='',i,r,last=-1,turned=rp.side=='E'||rp.side=='W',D=[['N','North'],['E','East'],['S','South'],['W','West']];
for(i=0;i<RKINDS.length;i++){r=RKINDS[i];if(r[2]!=last){h+=(last<0?'':'</div>')+'<div class="ph">'+(r[2]==1?'On one floor':'On '+roomWord(+r[2])+' floors')+'</div><div class="rb'+(r[2]==1?' two':'')+'">';last=r[2];}h+=roomBtn('kind',r[0],r[1],rp.kind==r[0]);}
$('rks').innerHTML=h+(last<0?'':'</div>');h='';
// A room turned to face east or west is as wide as it was deep.
for(i=0;i<RSIZES.length;i++){r=RSIZES[i];h+=roomBtn('size',r[0],r[1]+', '+(turned?r[3]:r[2])+' by '+(turned?r[2]:r[3]),rp.size==r[0]);}$('rzs').innerHTML=h;
h='<label>Door faces</label>';for(i=0;i<4;i++)h+=roomBtn('side',D[i][0],D[i][1],rp.side==D[i][0]);$('rsd').innerHTML=h;
$('rwl').innerHTML='<label>Walls</label>'+roomBtn('stone','0','Timber',!rp.stone)+roomBtn('stone','1','Stone',!!rp.stone);
$('rwd').checked=!!rp.wooden;$('rnx').disabled=!rp.drawn||rp.layouts<2;$('rus').disabled=!rp.drawn;
$('rly').innerHTML=rp.drawn&&rp.layouts?'Layout '+(rp.layout%rp.layouts+1)+' of '+rp.layouts:'';}
function roomPick(f,v){if(f=='stone')v=+v;if(rp[f]===v)return;rp[f]=v;if(f=='kind'||f=='size')rp.layout=0;roomPaint();roomAsk();}
function roomWood(){rp.wooden=$('rwd').checked?1:0;roomAsk();}
function roomNext(){rp.layout=rp.layouts?(rp.layout+1)%rp.layouts:rp.layout+1;roomPaint();roomAsk();}
function roomAsk(){rp.want=true;status('');roomPump();}
function roomPump(){var now=new Date().getTime(),gap=400-(now-rp.sent);if(rp.timer){clearTimeout(rp.timer);rp.timer=null;}if(!rp.open||!rp.want||!rp.kind||!rp.size)return;if(rp.flight&&now-rp.sent<4000)return;
if(gap>0){rp.timer=setTimeout(function(){rp.timer=null;roomPump();},gap);return;}
rp.want=false;rp.flight=true;rp.stale=false;rp.sent=now;go('house=room&kind='+encodeURIComponent(rp.kind)+'&size='+encodeURIComponent(rp.size)+'&layout='+rp.layout+'&side='+rp.side+'&stone='+(rp.stone?1:0)+'&wooden='+(rp.wooden?1:0));}
// The name of a loaded room goes in the name field unless the player typed the one there.
function roomName(was,got){var k=(was+'').replace(/^\s+|\s+$/g,'').toLowerCase();if(k===''||autoNames[k]){$('nm').value=got;autoNames[(got+'').toLowerCase()]=1;}else $('nm').value=was;}
// The server's answer to an ask: the room as load() takes it, its layout and how many there are, or null.
function houseRoom(s){var A=parse(s),was;rp.flight=false;rp.tries=0;if(rp.stale||!rp.open){rp.stale=false;roomPump();return;}
// A newer choice waits: this room is passed over for it.
if(rp.want){roomPump();return;}
if(!A||!A.sheet){status('There is no room like that. Pick another.');return;}
was=$('nm').value;load(A.sheet);roomName(was,A.sheet[0]);rp.layout=+A.layout||0;rp.layouts=+A.layouts||0;rp.drawn=true;
if(!count(S))S=1;hov=null;fitTool();roomPaint();status('');after();}
function roomOpen(){var i;if(rp.open||!RKINDS.length||!RSIZES.length)return;noteShut();
for(i=0;i<RKINDS.length;i++)autoNames[(RKINDS[i][1]+'').toLowerCase()]=1;for(i=0;i<EXAMPLES.length;i++)autoNames[(EXAMPLES[i][0]+'').toLowerCase()]=1;
rp.open=true;rp.before=snap();rp.hist=hist.slice();rp.fut=fut.slice();rp.rev=rev;rp.name=$('nm').value;rp.drawn=false;rp.kind='';rp.layout=0;rp.layouts=0;rp.want=false;rp.tries=0;
if(!row(RSIZES,rp.size))rp.size=(RSIZES[1]||RSIZES[0])[0];
// The panel is as tall as the palette it covers, so the buttons under it stay where they are.
$('rm').style.minHeight=$('dw').offsetHeight+'px';$('dw').style.display='none';$('rm').style.display='block';$('dh').style.visibility='hidden';status('');roomPaint();fit();}
function roomShut(keep){if(!rp.open)return;rp.open=false;rp.want=false;if(rp.timer){clearTimeout(rp.timer);rp.timer=null;}if(rp.flight)rp.stale=true;
$('rm').style.display='none';$('dw').style.display='';$('dh').style.visibility='';status('');
if(rp.drawn&&keep){hist=rp.hist;hist.push(rp.before);if(hist.length>60)hist.shift();fut=[];}
else if(rp.drawn){restore(rp.before);hist=rp.hist;fut=rp.fut;$('nm').value=rp.name;rev=rp.rev-1;if(S>1&&!count(S))S=1;fitTool();after();}
rp.before=rp.hist=rp.fut=null;rp.drawn=false;fit();}

// ---- The Part and Checks panels ----
function finding(){var i=lit>=0?lit:pin;return i>=0&&CHK[i]?CHK[i]:null;}
function part(){var f=finding(),t,H,R=[['what','What'],['use','Use'],['how','How']],i,why,h,k,m;
if(f&&f.part){t=toolOfHelp(f.part);why='named by the check';}
else if(peek){t=peek.t;why=peek.why;}
else{t=cur;why='picked to draw with';}
k=helpKey(t);H=HELP[k];
m=markList(t,12,true);h='<div class="pn"><canvas id="pic" class="ic" width="28" height="28"></canvas><span class="w">'+esc(cap(toolName(t)))+'<span class="s">'+why+'</span>'+(m?'<span class="pm">'+m+'</span>':'')+'</span></div>';
if(H)for(i=0;i<R.length;i++)if(H[R[i][0]])h+='<div class="pr"><i>'+R[i][1]+'</i><span>'+esc(H[R[i][0]])+'</span></div>';
$('part').innerHTML=h;icon($('pic'),t);markPaint($('part'));}
function peekAt(){var c=hov?at(S,hov[0],hov[1]):null,p=null;if(c&&!drag){if(c[1])p={t:{l:'p',k:c[1]},why:'on the plan'};else if(c[3])p={t:{l:'u',k:c[3]},why:'on the plan'};else if(c[2])p={t:{l:'r',k:c[2]},why:'on the plan'};else if(c[0])p={t:{l:'f',k:c[0]},why:'on the plan'};}
if((p?helpKey(p.t):'')!=(peek?helpKey(peek.t):'')){peek=p;part();}}
function whereText(i){var f=CHK[i];return (i==pin?'&#9679; ringed on the ':'&#9675; '+several(f.cells.length,'tile')+' on the ')+esc(storeyName(f.deck).toLowerCase());}
function mark(){var i,b,f,w;for(i=0;i<CHK.length;i++){b=$('ck_'+i);if(!b)continue;f=CHK[i];
b.className='ck '+f.level+(f.cells.length||f.part?' has':'')+(i==pin?' pin':'')+(i==lit?' lit':'');w=$('wh_'+i);if(w)w.innerHTML=whereText(i);}}
function show(i){lit=i;mark();part();draw();}
// Keeping a finding ringed steps to its storey.
function keep(i){pin=pin==i?-1:i;if(pin>=0&&CHK[i].cells.length&&CHK[i].deck>=0&&CHK[i].deck<=STOREYS&&CHK[i].deck!=S){S=CHK[i].deck;fitTool();noteShut();listNotes();}mark();part();draw();}
function hookCheck(i){var b=$('ck_'+i);b.onmouseenter=b.onfocus=function(){show(i);};b.onmouseleave=b.onblur=function(){if(lit==i)show(-1);};b.onclick=function(){keep(i);};}
function checks(A){var i,f,was=CHK[pin]?CHK[pin].text:null,n=[0,0,0],h='',p=[];
CHK=[];lit=-1;pin=-1;for(i=0;i<A.length;i++){f={level:LEVEL[A[i].level]?A[i].level:'note',text:A[i].text||'',cells:A[i].cells||[],part:A[i].part||'',deck:+A[i].deck||0};
// Deck 0 is the cellar; a finding of the whole plan (no tiles, no part) comes with deck 0 too and stays with the ground floor.
if(!f.deck&&!f.cells.length&&!f.part)f.deck=1;CHK.push(f);if(was!==null&&f.text==was)pin=i;n[f.level=='error'?0:(f.level=='warning'?1:2)]++;}
if(n[0])h+='<div class="vd bad"><b>It cannot be built as drawn.</b> '+several(n[0],'thing')+' the game will refuse.</div>';
else h+='<div class="vd"><b>It can be built as drawn.</b>'+(n[1]?'<div class="also">'+several(n[1],'warning')+' below will not stop the building, but read '+(n[1]==1?'it':'them')+' first.</div>':'')+'</div>';
for(i=0;i<CHK.length;i++){f=CHK[i];h+='<div tabindex="0" id="ck_'+i+'" class="ck"'+(f.cells.length?' title="Click to keep it ringed on the plan; click again to let go"':'')+'><span class="tag">'+LEVEL[f.level][0]+'</span><span class="tx">'+esc(f.text)+(f.cells.length?'<span class="wh" id="wh_'+i+'"></span>':'')+'</span></div>';}
$('checks').innerHTML=h;if(n[0])p.push(n[0]+' to fix');if(n[1])p.push(several(n[1],'warning'));if(n[2])p.push(several(n[2],'note'));$('chkn').innerHTML=p.join(' &middot; ');
for(i=0;i<CHK.length;i++)hookCheck(i);
mark();part();draw();fit();}
// Pointing at a part in the palette shows what it is.
document.onmouseover=function(e){e=e||window.event;var b=e.target||e.srcElement,p=null,q;if(drag)return;
while(b&&b!=document.body){if(b.id&&b.id.indexOf('t_')==0){q=b.id.split('_');p={t:{l:q[1],k:q.slice(2).join('_')},why:''};p.why=helpKey(p.t)==helpKey(cur)?'picked to draw with':'click to pick it';break;}if(b.id=='g')return;b=b.parentNode;}
if((p?helpKey(p.t):'')!=(peek?helpKey(peek.t):'')){peek=p;part();}};
// The Checks panel fills the window's height, whatever it is.
function fit(){var h=(window.innerHeight||document.documentElement.clientHeight||770),c=$('checks'),top=c.getBoundingClientRect().top;c.style.height=Math.max(110,h-top-9)+'px';}
window.onresize=fit;
(function(){var e=$('ex'),j,o;for(j=0;j<EXAMPLES.length;j++){o=document.createElement('option');o.value=j;o.innerHTML=esc(EXAMPLES[j][0]);e.appendChild(o);}
g=$('g').getContext('2d');$('g').width=SIDE*Z;$('g').height=SIDE*Z;load(DATA.START);palette();hook();listNotes();draw();part();fit();changed();if(!RKINDS.length||!RSIZES.length)$('brm').style.display='none';else if(DATA.PLANROOM)roomOpen();if(DATA.FIRST!=1&&DATA.FIRST>=0&&DATA.FIRST<=STOREYS)storey(DATA.FIRST);})();
</script></body></html>"}

#undef HOUSE_DESIGNER_WINDOW
#undef HOUSE_DESIGNER_PART
#undef HOUSE_DESIGNER_PREVIEW_GAP
