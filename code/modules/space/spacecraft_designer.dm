// ============================================================
// The spacecraft designer (docs/spacecraft-plans.md)
// ------------------------------------------------------------
// Hold a blank ship's draught (or a spacecraft plan) and a pen or pencil and
// choose to draw a spacecraft: a window shows one deck of the plan at a time,
// a grid of slots, north to the top, with a deck switcher over it (deck 1
// the lowest) that says how many modules each deck holds and which has the
// bridge. A module is picked from the palette and clicked or dragged onto a
// slot; the eraser (or a right-click) clears a slot to open space. Docked
// modules show the hatch they share and an airlock its outer hatch, on the
// wall it faces. The deck below shows faintly through the empty slots of the
// shown deck, so a node can be set over a node: a node slot says where its
// shaft leads, or that it leads nowhere.
//
// Like the station designer (station_designer.dm, whose shape this window
// keeps), every change goes to the server, which reads it as a design code
// and answers with the plan's own figures, outer hatches and checks, so the
// window never disagrees with the sheet. Save keeps the drawing on the
// sheet. The Module panel says what the picked (or pointed at) module is,
// what it is for and how to get it (DATA.HELP); the Checks panel lists the
// findings, rings their slots on the shown deck and names the decks that
// hold the others.
//
// A slot is drawn in layers: a rim of hull, the floor inside it and the
// module's own furniture standing on that. A ship's modules are a station's
// habitat modules, so the pictures are the station designer's
// (icons/station_designer/); the bridge's own is cut by
// scripts/build_spacecraft_designer_icons.py. All are sent with browse_rsc.
// A key with no picture shows as its letter.
//
// The page is spacecraft_designer_page() with one block of data at @@DATA@@:
//   REF       this designer's ref, for the window's links
//   SIDE      the slots of a deck's grid each way
//   DECKS     the decks a plan may hold
//   MAX       the most modules a ship may hold on all her decks
//   DECKMAX   the most on one deck
//   PIECES    list(key, name)
//   START     the plan: list(name, list(list(deck, col, row, key), ...))
//   EXAMPLES  ready-made plans in the same form
//   PICS      the pictures the server sends: "hull", "mod_H" ... each as
//             "crad_<name>.png" (spacecraft_designer_sprites())
//   HELP      the part book: key -> list(what, use, how)
// The window sends ?src=REF;craft=preview|save|export|import;code=<C13CRAFT code>;name=<name>
// and the server answers with craftPlan(json of spacecraft_designer_answer())
// and craftStatus(text).
// ============================================================

#define SPACECRAFT_DESIGNER_WINDOW "spacecraft_designer"
#define SPACECRAFT_DESIGNER_PREVIEW_GAP 3 // deciseconds between answers per drawer

// mob -> /datum/spacecraft_designer. A proc with a static list, not a global:
// the world's global init proc has no room for more.
/// Returns the static list of open spacecraft designer sessions.
/proc/spacecraft_designers()
	var/static/list/open
	if (!open)
		open = list()
	return open

// Picture name -> its picture, sent to the window as "crad_<name>.png". The
// shared ones are the station designer's; the bridge is cut from the game's
// DMIs by scripts/build_spacecraft_designer_icons.py.
/// Returns the static table of sprites used by the spacecraft designer pieces.
/proc/spacecraft_designer_sprites()
	var/static/list/table
	if (!table)
		table = list(
		"hull" = 'icons/station_designer/hull.png',
		"floor" = 'icons/station_designer/floor.png',
		"hatch" = 'icons/station_designer/hatch.png',
		"mod_H" = 'icons/spacecraft_designer/mod_H.png',
		"mod_Q" = 'icons/station_designer/mod_Q.png',
		"mod_G" = 'icons/station_designer/mod_G.png',
		"mod_W" = 'icons/station_designer/mod_W.png',
		"mod_S" = 'icons/station_designer/mod_S.png',
		"mod_N" = 'icons/station_designer/mod_N.png',
		"mod_A" = 'icons/station_designer/mod_A.png',
		)
	return table

/datum/spacecraft_designer
	var/mob/living/human/drawer = null
	var/obj/item/ship_draught/sheet = null
	var/last_preview = null

/datum/spacecraft_designer/Destroy()
	var/list/open = spacecraft_designers()
	if (drawer && open[drawer] == src)
		open -= drawer
	drawer = null
	sheet = null
	return ..()

/// Opens the spacecraft designer on this sheet for H, replacing any designer they already had open.
/obj/item/ship_draught/proc/open_spacecraft_designer(mob/living/human/H)
	if (!ship_designer_can_draw(H, src))
		to_chat(H, SPAN_WARNING("Hold the sheet and a pen or pencil to draw on it."))
		return
	if (draught_code && !spacecraft_plan_kind())
		to_chat(H, SPAN_WARNING("The sheet already holds another drawing."))
		return
	var/list/open = spacecraft_designers()
	var/datum/spacecraft_designer/old = open[H]
	if (old)
		qdel(old)
	var/datum/spacecraft_designer/A = new
	A.drawer = H
	A.sheet = src
	open[H] = A
	var/datum/spacecraft_plan/D = spacecraft_plan()
	if (!D)
		var/list/examples = spacecraft_plan_examples()
		D = examples[1]
		examples -= D
		for (var/datum/E in examples)
			qdel(E)
		D.name = "spacecraft"
	var/list/sprites = spacecraft_designer_sprites()
	for (var/key in sprites)
		H << browse_rsc(sprites[key], "crad_[key].png")
	show_browse(H, spacecraft_designer_html(A, D), "window=[SPACECRAFT_DESIGNER_WINDOW];size=1120x720")
	onclose(H, SPACECRAFT_DESIGNER_WINDOW, A)
	spacecraft_designer_stats(H, D)
	qdel(D)

// A plan for the window: list(name, list(list(deck, col, row, key), ...)),
// the lowest deck first, its slots north row first.
/// Returns the sheet of piece slots across all decks of spacecraft plan D.
/proc/spacecraft_designer_sheet(datum/spacecraft_plan/D)
	var/list/slots = list()
	for (var/deck = 1, deck <= SPACECRAFT_MAX_DECKS, deck++)
		for (var/row = 1, row <= SPACECRAFT_PLAN_SIDE, row++)
			for (var/col = 1, col <= SPACECRAFT_PLAN_SIDE, col++)
				var/key = D.piece(deck, col, row)
				if (key)
					slots += list(list(deck, col, row, key))
	return list(D.name, slots)

/// Returns the data object sent to the spacecraft designer page for session A and plan D, including the piece table.
/proc/spacecraft_designer_data(datum/spacecraft_designer/A, datum/spacecraft_plan/D)
	var/list/pieces = list()
	var/list/piece_table = spacecraft_plan_pieces()
	for (var/key in piece_table)
		pieces += list(list(key, piece_table[key]["name"]))
	var/list/examples = list()
	for (var/datum/spacecraft_plan/E in spacecraft_plan_examples())
		examples += list(spacecraft_designer_sheet(E))
		qdel(E)
	var/list/pics = list()
	for (var/key in spacecraft_designer_sprites())
		pics += key
	return list(
		"REF" = A ? "\ref[A]" : "",
		"SIDE" = SPACECRAFT_PLAN_SIDE,
		"DECKS" = SPACECRAFT_MAX_DECKS,
		"MAX" = SPACECRAFT_MAX_TOTAL_MODULES,
		"DECKMAX" = SPACECRAFT_MAX_MODULES,
		"PIECES" = pieces,
		"START" = spacecraft_designer_sheet(D),
		"EXAMPLES" = examples,
		"PICS" = pics,
		"HELP" = design_part_help_for("spacecraft_plan"),
	)

/// Returns the designer page HTML with the data for session A and plan D filled in.
/proc/spacecraft_designer_html(datum/spacecraft_designer/A, datum/spacecraft_plan/D)
	var/list/halves = splittext(spacecraft_designer_page(), "@@DATA@@")
	return halves[1] + json_encode(spacecraft_designer_data(A, D)) + halves[2]

// The airlocks' outer hatches for the window: list(list(deck, col, row,
// east, south), ...), east and south being the step (-1, 0 or 1) from the
// airlock the way its outer hatch faces: away from the one module beside
// it, or south (the plan's outer_dir()).
/// Returns the list of outer docking locks and their facing for spacecraft plan D.
/proc/spacecraft_designer_locks(datum/spacecraft_plan/D)
	. = list()
	for (var/at in D.piece_cells("A"))
		var/facing = D.outer_dir(at)
		var/list/W = spacecraft_plan_where(at)
		. += list(list(W[1], W[2], W[3], facing == EAST ? 1 : (facing == WEST ? -1 : 0), facing == SOUTH ? 1 : (facing == NORTH ? -1 : 0)))

// What the window is told of a plan: its figures, the kits her helm builds
// her from, the deck of her bridge, her airlocks' outer hatches and her
// findings.
/// Returns the summary of plan D shown in the designer: module count, design report and costs.
/proc/spacecraft_designer_answer(datum/spacecraft_plan/D)
	var/datum/design_report/R = D.check_design()
	. = list(
		"count" = D.module_count(),
		"max" = SPACECRAFT_MAX_TOTAL_MODULES,
		"decks" = length(D.used_decks()),
		"bunks" = D.bunks(),
		"steel" = D.steel(),
		"kits" = D.kits_text(),
		"bridge" = D.bridge_deck(),
		"locks" = spacecraft_designer_locks(D),
		"figures" = D.figures(),
		"checks" = R.data(),
	)
	qdel(R)

/// Sends a status message text to the spacecraft designer window of user.
/proc/spacecraft_designer_status(mob/user, text)
	user << output(list2params(list(text)), "[SPACECRAFT_DESIGNER_WINDOW].browser:craftStatus")

/// Sends the stats of spacecraft plan D to the spacecraft designer window of user.
/proc/spacecraft_designer_stats(mob/user, datum/spacecraft_plan/D)
	user << output(list2params(list(json_encode(spacecraft_designer_answer(D)))), "[SPACECRAFT_DESIGNER_WINDOW].browser:craftPlan")

/datum/spacecraft_designer/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	if (href_list["close"])
		if (H == drawer)
			qdel(src)
		return
	if (!href_list["craft"] || H != drawer || spacecraft_designers()[H] != src)
		return
	if (!ship_designer_can_draw(H, sheet))
		spacecraft_designer_status(H, "Hold the sheet and a pen or pencil to draw on it.")
		return
	// Import and Export work the same in every designer (naval/draught_kinds.dm).
	if (href_list["craft"] == "import")
		sheet.draught_import_in_window(H, SPACECRAFT_DESIGNER_WINDOW)
		return
	if (sheet.draught_code && !sheet.spacecraft_plan_kind())
		spacecraft_designer_status(H, "The sheet already holds another drawing.")
		return
	var/export = href_list["craft"] == "export"
	var/save = export || href_list["craft"] == "save"
	if (!save)
		if (!isnull(last_preview) && world.time < last_preview + SPACECRAFT_DESIGNER_PREVIEW_GAP)
			return
		last_preview = world.time
	// spacecraft_plan_from_code() refuses a slot off the grid or the decks, a
	// key that is no module, a slot written twice and more slots than a
	// plan holds.
	var/code = href_list["code"]
	if (!istext(code) || length(code) > DESIGN_CODE_CRAFT_MAX)
		spacecraft_designer_status(H, "The drawing could not be read.")
		return
	var/datum/spacecraft_plan/D = spacecraft_plan_from_code(code)
	if (!D)
		spacecraft_designer_status(H, "The drawing could not be read.")
		return
	D.name = spacecraft_plan_clean_name(href_list["name"])
	spacecraft_designer_stats(H, D)
	if (save)
		sheet.take_spacecraft(D)
		spacecraft_designer_status(H, "Saved on the sheet.")
		if (export)
			sheet.draught_export(H, D.name)
	qdel(D)

// Raw string: no DM interpolation inside, and never a double quote followed
// by a closing brace. Plain ES5 for the embedded browser. One @@DATA@@.
/// Returns the HTML page source of the spacecraft designer.
/proc/spacecraft_designer_page()
	return @{"<!DOCTYPE html>
<html><head><meta charset='utf-8'><meta http-equiv='X-UA-Compatible' content='IE=edge'><title>Spacecraft plan</title><style>
html,body{height:100%}
body{background:#211c16;color:#e9dfc8;font-family:Verdana,sans-serif;font-size:12px;margin:0;overflow:hidden}
#wrap{display:flex;align-items:flex-start;padding:6px 8px 0 8px}
#plan{flex:0 0 474px;width:474px;margin-right:10px}
#side{flex:0 0 282px;width:282px;margin-right:10px}
#info{flex:1 1 0;min-width:0}
.sec{border:1px solid #66513b;background:#30271e;margin-bottom:8px}
.sec h2{font-size:13px;margin:0;padding:5px 8px;border-bottom:2px solid #b48c4d}
.sec h2 span{float:right;font-size:11px;font-weight:normal;color:#bfae96;margin-top:1px}
.sec .in{padding:6px 8px}
button{background:#4a3a2a;color:#e9dfc8;border:1px solid #806040;margin:0;padding:3px 7px;cursor:pointer;font-family:Verdana,sans-serif;font-size:11px}
button:hover{border-color:#ffd985}
button.on{background:#b48c4d;color:#211c16;border-color:#ffd985}
button.go{flex:none;white-space:nowrap;background:#6b4d1f;border-color:#b48c4d;font-weight:bold;font-size:12px;padding:5px 14px}
input,select{background:#1d1916;color:#e9dfc8;border:1px solid #806040;font-family:Verdana,sans-serif;font-size:11px;height:22px;box-sizing:border-box;padding:1px 3px}
button.cd{flex:none;white-space:nowrap;margin-right:4px}
.row{display:flex;align-items:center;margin-bottom:5px}
.row label{flex:0 0 50px;color:#bfae96;font-size:11px}
.hint{color:#b0a080;font-size:11px;line-height:1.35}
.lbl{color:#b0a080;font-size:10px;text-align:center;letter-spacing:1px;text-transform:uppercase}
img.pic{image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor;vertical-align:middle}
.chip{display:inline-block;background:#211c16;border:1px solid #b48c4d;border-radius:3px;min-width:16px;text-align:center;font-size:12px;line-height:18px;height:18px;color:#ffd985;font-weight:bold}

/* The plan */
#dks{display:flex;margin:0 0 5px 0}
#dks .lbl{flex:none;width:44px;text-align:left;line-height:12px;padding-top:5px;letter-spacing:0}
#dks button{flex:1 1 0;min-width:0;height:36px;margin-right:4px;padding:2px 4px;text-align:left;line-height:13px;position:relative;box-sizing:border-box}
#dks button:last-child{margin-right:0}
#dks button b{display:block;font-size:12px}
#dks button u{display:block;text-decoration:none;font-size:10px;color:#bfae96}
#dks button.on u{color:#3a2a14}
#dks button i{position:absolute;right:4px;top:3px;font-style:normal;font-size:9px;letter-spacing:0.5px;text-transform:uppercase;color:#ffd985;border:1px solid #b48c4d;border-radius:2px;line-height:11px;padding:0 3px;background:#211c16}
#board{display:flex;justify-content:center;align-items:center;margin:2px 0}
#mid{display:flex;align-items:center;justify-content:center}
#mid .lbl{flex:none;width:9px;line-height:11px;word-wrap:break-word;letter-spacing:0}
#g{position:relative;background:#0b1018;border:2px solid #0f0c09;margin:0 3px;-webkit-user-select:none;-ms-user-select:none;user-select:none}
.t{position:absolute;box-sizing:border-box;cursor:pointer;overflow:hidden;background-color:#3b4046;background-size:100% 100%;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor}
.t .fl{position:absolute;left:6px;top:6px;right:6px;bottom:6px;background-color:#6d7379;background-size:50% 50%;border:1px solid #14100c;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor}
.t .p{position:absolute;left:50%;top:50%;width:64px;height:64px;margin:-32px 0 0 -32px}
.t .pl{position:absolute;left:50%;top:50%;width:18px;height:18px;margin:-10px 0 0 -10px;line-height:18px;font-size:12px}
.t .k{position:absolute;left:2px;top:1px;font-size:9px;font-weight:bold;color:#ffd985;background:#211c16;border:1px solid #806040;border-radius:2px;line-height:10px;padding:0 2px}
.t.none{background:none;border:1px dashed #1f2c3c}
.t.none:hover{border:1px solid #ffd985}
/* The deck below, seen faintly through an empty slot */
.t.gh{border:1px dashed #3a4c60}
.t.gh .gb{position:absolute;left:0;top:0;right:0;bottom:0;opacity:0.26;background-color:#3b4046;background-size:100% 100%;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor}
.t.gh.nd{border:1px dashed #9fd49a}
.t.gh.nd .gb{opacity:0.42}
.t i{position:absolute;left:0;right:0;bottom:2px;text-align:center;font-style:normal;font-size:9px;letter-spacing:1px;text-transform:uppercase;color:#7f93a8}
.t.gh.nd i{color:#9fd49a}
.t .up{position:absolute;left:0;right:0;top:2px;text-align:center;font-size:9px;letter-spacing:1px;text-transform:uppercase;color:#9fd49a}
/* A node's deck hatch: a shaft to the deck over or under it, or none */
.t .sh{position:absolute;left:8px;right:8px;bottom:8px;text-align:center;font-size:9px;font-weight:bold;letter-spacing:0.5px;line-height:12px;border-radius:2px;background:#16261a;border:1px solid #6caa68;color:#c4e8c0}
.t .sh.no{background:#3a2a1a;border-color:#c9a52e;color:#f2dc8f}
.t .ring{position:absolute;left:0;top:0;right:0;bottom:0;pointer-events:none}
.t:hover .ring{box-shadow:inset 0 0 0 1px #ffd985}
.hx{position:absolute;width:22px;height:22px;margin:-11px 0 0 -11px;pointer-events:none;border:1px solid #ffd985;box-sizing:border-box;background:#3b4046;background-size:100% 100%;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor;z-index:2}
.hx.out{border:2px solid #7fb0d0;z-index:3}
.oa{position:absolute;width:20px;height:20px;margin:-10px 0 0 -10px;line-height:20px;text-align:center;font-size:15px;color:#7fb0d0;pointer-events:none;z-index:3}

/* Figures */
#stats{min-height:70px;line-height:1.4}
.fg{display:flex;margin:2px 0 6px 0}
.fg div{flex:1 1 0;background:#262019;border:1px solid #54432f;padding:3px 0;text-align:center;margin-right:4px}
.fg div:last-child{margin-right:0}
.fg b{display:block;font-size:15px;color:#ffd985}
.fg b.bad{color:#f3a26a}
.fg span{font-size:10px;color:#bfae96}
.pf{display:flex;align-items:baseline;line-height:1.45;cursor:help}
.pf i{flex:0 0 70px;font-style:normal;color:#bfae96;font-size:11px}
.pf b{flex:1 1 auto;min-width:0;font-weight:normal}
.pf b em{font-style:normal;font-weight:bold;color:#ffd985}
.pf:hover i{color:#ffd985}
#st{flex:1 1 auto;min-width:0;color:#ffd985;margin-left:9px;font-size:11px;line-height:1.25}

/* Palette */
.ph{color:#bfae96;font-size:11px;margin:5px 0 3px 0}
.pal{display:flex;flex-wrap:wrap}
.pal button{display:flex;align-items:center;text-align:left;width:138px;height:38px;line-height:12px;padding:1px 4px 1px 3px;margin:0 3px 3px 0;overflow:hidden;box-sizing:border-box}
.pal button .ic{flex:none;width:32px;height:32px;margin-right:6px;text-align:center;background:#6d7379;background-size:50% 50%;border:1px solid #14100c;box-sizing:border-box;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor}
.pal button .ic.x{background:#0b1018;border:1px dashed #33465a}
.pal button .ic .chip{margin-top:5px}
.pal button .nm{flex:1 1 auto;min-width:0}
.pal button .nm u{display:block;text-decoration:none;font-size:10px;color:#bfae96}
.pal button.on .nm u{color:#3a2a14}

/* Module and Checks */
#part{height:216px;overflow:auto;line-height:1.35;box-sizing:border-box}
.pn{font-size:13px;font-weight:bold;margin-bottom:4px;display:flex;align-items:center}
.pn .ic{flex:none;margin-right:7px;background:#6d7379;background-size:50% 50%;border:1px solid #14100c;line-height:0;image-rendering:pixelated;-ms-interpolation-mode:nearest-neighbor}
.pn .ic.x{background:none;border:0;line-height:normal}
.pn .w{flex:1 1 auto}
.pn span.s{font-size:11px;font-weight:normal;color:#bfae96;margin-left:8px}
.pr{display:flex;margin-top:2px}
.pr i{flex:0 0 38px;font-style:normal;color:#b48c4d;font-size:11px;padding-top:1px}
.pr span{flex:1 1 auto;min-width:0}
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
<div class='sec'><h2>Spacecraft plan<span id='dims'></span></h2><div class='in'>
<div id='dks'></div>
<div class='lbl'>north</div>
<div id='board'><div id='mid'><div class='lbl'>west</div><div id='g'></div><div class='lbl'>east</div></div></div>
<div class='lbl'>south</div>
</div></div>
<div class='sec'><h2>Figures<span id='figk'></span></h2><div class='in'><div id='stats'><span class='hint'>Reckoning...</span></div></div></div>
</div>

<div id='side'>
<div class='row'><label for='nm'>Name</label><input id='nm' maxlength='40' style='flex:1 1 auto;min-width:0' onchange='changed()' onkeyup='changed()'></div>
<div class='ph'>Modules <span class='hint'>- one to a slot; side by side they dock</span></div><div class='pal' id='pm'></div>
<div class='row' style='margin-top:4px'><button onclick='undo()' style='margin-right:3px'>Undo</button><button onclick='redo()' style='margin-right:8px'>Redo</button><span class='hint' style='white-space:nowrap'>Start from&nbsp;</span><select id='ex' style='flex:1 1 auto;min-width:0;margin-right:4px'><option value=''>-</option></select><button onclick='loadExample()'>Load</button></div>
<div class='row'><button class='go' onclick='send(1)'>Save to the sheet</button><span id='st'></span></div>
<div class='row' style='margin-bottom:0'><button class='cd' onclick='exportCode()' title='Save the drawing on the sheet and show its design code to copy'>Export code</button><button class='cd' onclick='importCode()' title='Paste a design code; it replaces what is drawn on this sheet'>Import code</button></div>
<div class='hint' style='margin-top:7px'>Click or drag over slots to draw with the picked module. Right-click clears a slot. A ship has one bridge, where her orbital helm stands: drawing it again moves it.</div>
<div class='hint' style='margin-top:6px'>Pick a deck above the plan; deck 1 is the lowest. Decks join through a node over a node. The deck below shows faintly through empty slots, so the nodes can be lined up.</div>
<div class='hint' style='margin-top:6px'>An airlock's outer hatch (ringed in blue) faces away from the one module it docks to.</div>
<div class='hint' style='margin-top:6px'>To build her, unfold the bridge, set an orbital helm in it and use this sheet on the helm with the module kits aboard.</div>
<div class='ph' style='margin-top:9px'>In flight <span class='hint'>- as drawn, on a full tank; hover a line</span></div><div id='perf'></div>
</div>

<div id='info'>
<div class='sec'><h2>Module</h2><div class='in' id='part'></div></div>
<div class='sec' style='margin-bottom:0'><h2>Checks<span id='chkn'></span></h2><div class='in' id='checks'><span class='hint'>Reckoning...</span></div></div>
</div>

</div><script>var DATA=@@DATA@@;
var REF=DATA.REF,SIDE=DATA.SIDE,DECKS=DATA.DECKS,MAX=DATA.MAX,DECKMAX=DATA.DECKMAX,PIECES=DATA.PIECES,EXAMPLES=DATA.EXAMPLES||[],PICS=DATA.PICS||[],HELP=DATA.HELP||{};
var cells={},DECK=1,cur='H',hist=[],fut=[],timer=null,lastSent=0,T=84,OUT=[];
var CHK=[],lit=-1,pin=-1,peek=null,stroke=false,stroked=false;
var LEVEL={error:['Fix','#ff6f3c'],warning:['Warning','#ffd23f'],note:['Note','#fff6dc']};
// The furniture that tells each module apart, for the palette.
var HAS={H:'her helm, two bunks',Q:'two bunks',G:'two trays',W:'a workbench',S:'two crates',N:'a deck hatch',A:'a way out'};
function $(i){return document.getElementById(i);}
function esc(s){return (s+'').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/'/g,'&#39;');}
// A cell is deck,col,row, as the plan's own cells are.
function key(d,c,r){return d+','+c+','+r;}
function row(list,k){for(var i=0;i<list.length;i++)if(list[i][0]==k)return list[i];return null;}
function several(n,one){return n+' '+one+(n==1?'':'s');}
function cap(s){s=s+'';return s.charAt(0).toUpperCase()+s.substring(1);}
function whole(n,most){return n>=1&&n<=most&&n==Math.round(n);}
function inGrid(d,c,r){return whole(d,DECKS)&&whole(c,SIDE)&&whole(r,SIDE);}

// ---- Pictures ----
function hasPic(n){for(var i=0;i<PICS.length;i++)if(PICS[i]==n)return true;return false;}
function src(n){return hasPic(n)?'crad_'+n+'.png':null;}
function noPic(i){var s=document.createElement('span');s.className=i.getAttribute('data-c')||'chip';s.innerHTML=i.alt;i.parentNode.replaceChild(s,i);}
function floorCss(){var s=src('floor');return s?'background-image:url('+s+');':'';}
// A module's picture on a square of floor, n pixels a side; the eraser is open space.
function pic(k,n){var s,h;
if(k=='x')return '<span class="ic x" style="width:'+n+'px;height:'+n+'px"><span class="chip" style="margin-top:'+Math.round((n-20)/2)+'px">&#215;</span></span>';
s=src('mod_'+k);h=s?'<img class="pic" width="'+(n-2)+'" height="'+(n-2)+'" src="'+s+'" alt="'+esc(k)+'" onerror="noPic(this)">':'<span class="chip" style="margin-top:'+Math.round((n-20)/2)+'px">'+esc(k)+'</span>';
return '<span class="ic" style="display:inline-block;width:'+n+'px;height:'+n+'px;'+floorCss()+'">'+h+'</span>';}
function nameOf(k){if(k=='x')return 'eraser';var r=row(PIECES,k);return r?r[1]:k;}

// ---- The plan ----
function deckOf(at){return +((at+'').split(',')[0]);}
function count(d){var n=0,k;for(k in cells)if(!d||deckOf(k)==d)n++;return n;}
function bridgeDeck(){for(var k in cells)if(cells[k]=='H')return deckOf(k);return 0;}
function usedDecks(){var n=0,d;for(d=1;d<=DECKS;d++)if(count(d))n++;return n;}
// The deck a plan opens on: the bridge's, or the lowest that holds a module.
function homeDeck(){var d=bridgeDeck();if(d)return d;for(d=1;d<=DECKS;d++)if(count(d))return d;return 1;}
function load(sheet){var i,t;$('nm').value=sheet[0];cells={};for(i=0;i<sheet[1].length;i++){t=sheet[1][i];if(inGrid(+t[0],+t[1],+t[2])&&row(PIECES,t[3]))cells[key(+t[0],+t[1],+t[2])]=t[3];}DECK=homeDeck();}
function snap(){var o={},k;for(k in cells)o[k]=cells[k];return {c:o,d:DECK};}
function back(s){cells=s.c;DECK=s.d;}
function push(s){hist.push(s||snap());if(hist.length>60)hist.shift();fut=[];}
function undo(){if(!hist.length){status('Nothing to undo.');return;}fut.push(snap());back(hist.pop());status('');OUT=[];draw();changed();}
function redo(){if(!fut.length){status('Nothing to redo.');return;}hist.push(snap());back(fut.pop());status('');OUT=[];draw();changed();}
function tool(t){cur=t;marks();part();}
function deck(d){if(!whole(d,DECKS)||d==DECK)return;DECK=d;draw();mark();}
// Draws on one slot of the shown deck. A drag is one stroke: Undo takes all of it back.
function apply(c,r,right,drag){var at=key(DECK,c,r),was=cells[at]||'',k=right?'x':cur,before,o;if(!inGrid(DECK,c,r))return;if(!drag)status('');
if(k=='x'){if(!was)return;before=snap();delete cells[at];}
else{if(was==k||!row(PIECES,k))return;
if(!was&&count()>=MAX){status('A ship has '+MAX+' modules at most on all her decks. Any more and she is a station.');return;}
if(!was&&count(DECK)>=DECKMAX){status('A ship has '+DECKMAX+' modules at most on one deck. Put the next on another deck, joined by a node over a node.');return;}
before=snap();
// One bridge: the old one makes way, whatever deck it is on.
if(k=='H')for(o in cells)if(cells[o]=='H')delete cells[o];
cells[at]=k;}
if(!(drag&&stroked))push(before);stroked=true;
OUT=[];draw();changed();}
function down(c,r,e){e=e||window.event;if(e.button==2)return;stroke=true;stroked=false;apply(c,r,0,0);if(e.preventDefault)e.preventDefault();}
function over(c,r,e){e=e||window.event;if(!stroke)return;if(e.buttons!==undefined&&!(e.buttons&1)){stroke=false;return;}if(cur=='H')return;apply(c,r,0,1);}
document.onmouseup=function(){stroke=false;};
function loadExample(){var i=$('ex').value;if(i==='')return;push();load(EXAMPLES[+i]);status('');OUT=[];draw();changed();}

// ---- Drawing ----
// The way an airlock's outer hatch faces, as the server reckons it.
function outAt(c,r){for(var i=0;i<OUT.length;i++)if(OUT[i][0]==DECK&&OUT[i][1]==c&&OUT[i][2]==r)return OUT[i];return null;}
function arrow(o){return o[3]>0?'&#8594;':(o[3]<0?'&#8592;':(o[4]>0?'&#8595;':'&#8593;'));}
function facing(o){return o[3]>0?'east':(o[3]<0?'west':(o[4]>0?'south':'north'));}
// A node's shaft: the decks its hatch leads to, a node over or under it.
function shaft(d,c,r){var up=cells[key(d+1,c,r)]=='N',dn=cells[key(d-1,c,r)]=='N';
if(up&&dn)return ['&#9650; '+(d+1)+' &#9660; '+(d-1),'a shaft up to deck '+(d+1)+' and down to deck '+(d-1)];
if(up)return ['&#9650; deck '+(d+1),'a shaft up to deck '+(d+1)];
if(dn)return ['&#9660; deck '+(d-1),'a shaft down to deck '+(d-1)];
return null;}
function tile(c,r){var k=cells[key(DECK,c,r)],lo=cells[key(DECK-1,c,r)],hi=cells[key(DECK+1,c,r)],ow,sf,x=(c-1)*T,y=(r-1)*T,st='left:'+x+'px;top:'+y+'px;width:'+T+'px;height:'+T+'px;',h='',s,cls='t',what;
if(k){s=src('hull');if(s)st+='background-image:url('+s+');';
h+='<span class="fl" style="'+floorCss()+'"></span>';s=src('mod_'+k);
h+=s?'<img class="pic p" src="'+s+'" alt="'+esc(k)+'" data-c="chip pl" onerror="noPic(this)">':'<span class="chip pl">'+esc(k)+'</span>';
h+='<span class="k">'+esc(k)+'</span>';what=nameOf(k);
if(k=='N'){sf=shaft(DECK,c,r);h+=sf?'<span class="sh">'+sf[0]+'</span>':'<span class="sh no">no shaft</span>';what+=sf?', '+sf[1]:', its deck hatch leading nowhere: no node over or under it';}
ow=k=='A'?outAt(c,r):null;if(ow)what+=', its outer hatch facing '+facing(ow);}
else if(lo){cls+=' none gh'+(lo=='N'?' nd':'');s=src('hull');
h+='<span class="gb" style="'+(s?'background-image:url('+s+');':'')+'"><span class="fl" style="'+floorCss()+'"></span>';s=src('mod_'+lo);
h+=(s?'<img class="pic p" src="'+s+'" alt="'+esc(lo)+'" data-c="chip pl" onerror="noPic(this)">':'<span class="chip pl">'+esc(lo)+'</span>')+'</span>';
h+='<i>'+(lo=='N'?'node below':'deck '+(DECK-1))+'</i>';
what='open space; the '+nameOf(lo)+' on deck '+(DECK-1)+' lies under it'+(lo=='N'?': a node here makes a shaft between the decks':'');}
else{cls+=' none';what='open space';}
if(!k&&hi=='N'){h+='<span class="up">node above</span>';what+=(lo?'; ':': ')+'a node on deck '+(DECK+1)+' lies over it';}
h+='<span class="ring"></span>';
return '<div class="'+cls+'" id="c_'+c+'_'+r+'" style="'+st+'" title="'+esc(cap(what))+'" onmousedown="down('+c+','+r+',event)" onmouseover="over('+c+','+r+',event)" oncontextmenu="apply('+c+','+r+',1,0);return false;">'+h+'</div>';}
// The hatch two docked modules share, on the wall between them.
function hatches(){var h='',r,c,o,s=src('hatch'),st=s?'background-image:url('+s+');':'';
for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++){if(!cells[key(DECK,c,r)])continue;
if(cells[key(DECK,c+1,r)])h+='<span class="hx" style="left:'+(c*T)+'px;top:'+((r-0.5)*T)+'px;'+st+'"></span>';
if(cells[key(DECK,c,r+1)])h+='<span class="hx" style="left:'+((c-0.5)*T)+'px;top:'+(r*T)+'px;'+st+'"></span>';}
// An airlock's outer hatch, just inside the wall it faces, and the way out past it.
for(r=0;r<OUT.length;r++){o=OUT[r];if(o[0]!=DECK||cells[key(o[0],o[1],o[2])]!='A')continue;
h+='<span class="hx out" style="left:'+((o[1]-0.5+o[3]*0.5)*T-o[3]*12)+'px;top:'+((o[2]-0.5+o[4]*0.5)*T-o[4]*12)+'px;'+st+'"></span>';
if(inGrid(DECK,o[1]+o[3],o[2]+o[4])&&!cells[key(DECK,o[1]+o[3],o[2]+o[4])])h+='<span class="oa" style="left:'+((o[1]-0.5+o[3]*0.5)*T+o[3]*13)+'px;top:'+((o[2]-0.5+o[4]*0.5)*T+o[4]*13)+'px">'+arrow(o)+'</span>';}
return h;}
// The deck switcher: each deck's modules, and the deck the bridge is on.
function decks(){var h='<div class="lbl">decks, lowest first</div>',d,n,b=bridgeDeck();
for(d=1;d<=DECKS;d++){n=count(d);h+='<button id="dk_'+d+'"'+(d==DECK?' class="on"':'')+' onclick="deck('+d+')" title="Show deck '+d+(d==1?', the lowest':'')+(d==b?': the bridge is here':'')+'"><b>Deck '+d+'</b><u>'+(n?several(n,'module'):'empty')+'</u>'+(d==b?'<i>bridge</i>':'')+'</button>';}
$('dks').innerHTML=h;}
function draw(){var g=$('g'),h='',r,c,u=usedDecks();
g.style.width=(SIDE*T)+'px';g.style.height=(SIDE*T)+'px';
for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++)h+=tile(c,r);g.innerHTML=h+hatches();decks();
$('dims').innerHTML='deck '+DECK+' of '+DECKS+' &middot; '+several(count(),'module')+' on '+several(u,'deck');light();}
function pbtn(k){var n=k=='x'?'eraser':nameOf(k).replace(/ module$/,''),u=k=='x'?'open space':(HAS[k]||'');return '<button id="t_'+k+'" onclick="tool(\''+k+'\')">'+pic(k,32)+'<span class="nm">'+esc(cap(n))+(u?'<u>'+esc(u)+'</u>':'')+'</span></button>';}
function palette(){var h='',i;for(i=0;i<PIECES.length;i++)h+=pbtn(PIECES[i][0]);h+=pbtn('x');$('pm').innerHTML=h;marks();}
function marks(){var b=document.getElementsByTagName('button'),i;for(i=0;i<b.length;i++)if(b[i].id.indexOf('t_')==0)b[i].className=b[i].id=='t_'+cur?'on':'';}

// ---- Talking to the server ----
function code(){var nm=$('nm').value.replace(/[\/;,]/g,' ').replace(/^\s+|\s+$/g,'').replace(/ /g,'_'),t=[],d,r,c,k;if(!nm)nm='spacecraft';
for(d=1;d<=DECKS;d++)for(r=1;r<=SIDE;r++)for(c=1;c<=SIDE;c++){k=cells[key(d,c,r)];if(k)t.push(d+','+c+','+r+','+k);}
return 'C13CRAFT/1/'+nm+'/'+t.join(';');}
// Export saves like Save and then shows the code; Import asks for one.
function exportCode(){send('export');}
function importCode(){if(timer){clearTimeout(timer);timer=null;}location.href='byond://?src='+REF+';craft=import';}
function send(save){if(timer){clearTimeout(timer);timer=null;}lastSent=new Date().getTime();if(save)status('Saving...');
location.href='byond://?src='+REF+';craft='+(save=='export'?'export':save?'save':'preview')+';code='+encodeURIComponent(code())+';name='+encodeURIComponent($('nm').value);}
// The server answers once per 0.3 s: wait out the gap, so the last change
// is never the one it skips.
function changed(){if(timer)clearTimeout(timer);var wait=Math.max(300,450-(new Date().getTime()-lastSent));timer=setTimeout(function(){timer=null;send(0);},wait);}
function status(t){$('st').innerHTML=t;}
function craftStatus(t){status(esc(t));}
function parse(s){var A=null;try{A=JSON.parse(s);}catch(e){A=null;}
if(!A){s=(s+'').replace(/\+/g,' ');try{s=decodeURIComponent(s);}catch(e2){}try{A=JSON.parse(s);}catch(e3){A=null;}}
return A;}
// The server's answer: the figures, the airlocks' outer hatches and the findings.
function craftPlan(s){var A=parse(s),o,i,k;if(!A)return;
OUT=[];if(A.locks)for(i=0;i<A.locks.length;i++){k=A.locks[i];if(inGrid(+k[0],+k[1],+k[2])&&Math.abs(+k[3])+Math.abs(+k[4])==1)OUT.push([+k[0],+k[1],+k[2],+k[3],+k[4]]);}
o='<div class="fg"><div><b'+(A.count>A.max?' class="bad"':'')+'>'+(+A.count)+'</b><span>modules of '+(+A.max)+'</span></div><div><b>'+(+A.decks)+'</b><span>'+(A.decks==1?'deck':'decks')+' of '+DECKS+'</span></div><div><b>'+(+A.bunks)+'</b><span>bunks</span></div><div><b>'+(+A.steel)+'</b><span>steel for kits</span></div></div>';
o+='<div><span class="hint">Kits</span> &nbsp;Her helm builds her to plan from <b>'+esc(A.kits)+'</b>.</div>';
k='';var f;if(A.figures)for(i=0;i<A.figures.length;i++){f=A.figures[i];k+='<div class="pf" title="'+esc(f[2]||'')+'"><i>'+esc(f[0])+'</i><b>'+esc(f[1]).replace(/(\d[\d.]*)/g,'<em>$1</em>')+'</b></div>';}
$('perf').innerHTML=k;
$('stats').innerHTML=o;$('figk').innerHTML=A.bridge?'bridge on deck '+(+A.bridge):'no bridge yet';
draw();checks(A.checks||[]);}

// ---- The Module and Checks panels ----
function finding(){var i=lit>=0?lit:pin;return i>=0&&CHK[i]?CHK[i]:null;}
function part(){var f=finding(),k,H,R=[['what','What'],['use','Use'],['how','How']],i,why,h;
if(f&&f.part){k=f.part;why='named by the check';}
else if(peek){k=peek.substring(1);why=peek.charAt(0)=='t'?(k==cur?'picked to draw with':'click to pick it'):(peek.charAt(0)=='g'?'on the deck below':'on the plan');}
else{k=cur;why='picked to draw with';}
H=HELP[k];
h='<div class="pn">'+pic(k,34)+'<span class="w">'+esc(cap(nameOf(k)))+'<span class="s">'+why+'</span></span></div>';
if(H)for(i=0;i<R.length;i++)if(H[R[i][0]])h+='<div class="pr"><i>'+R[i][1]+'</i><span>'+esc(H[R[i][0]])+'</span></div>';
$('part').innerHTML=h;}
// A finding's cells by deck: [the number on each deck, 1 to DECKS].
function byDeck(f){var n=[],i,d;for(d=0;d<=DECKS;d++)n.push(0);for(i=0;i<f.cells.length;i++){d=deckOf(f.cells[i]);if(whole(d,DECKS))n[d]++;}return n;}
// Rings a finding's slots on the shown deck, and the decks that hold the rest.
function light(){var g=$('g'),f=finding(),d=g.getElementsByTagName('div'),i,p,td,col,s,n,b;
for(i=0;i<d.length;i++){s=d[i].lastChild;if(s&&s.className=='ring'){s.style.outline='';s.style.boxShadow='';}}
n=f?byDeck(f):null;col=f?LEVEL[f.level][1]:'';
for(i=1;i<=DECKS;i++){b=$('dk_'+i);if(b)b.style.boxShadow=n&&n[i]&&i!=DECK?'0 0 0 2px '+col:'';}
if(!f)return;
for(i=0;i<f.cells.length;i++){p=(f.cells[i]+'').split(',');if(+p[0]!=DECK)continue;td=$('c_'+p[1]+'_'+p[2]);if(!td||!td.lastChild)continue;s=td.lastChild;
s.style.outline='3px solid '+col;s.style.outlineOffset='-4px';s.style.boxShadow='inset 0 0 0 5px rgba(20,12,6,0.75)';}}
// Where a finding's slots are: on the shown deck, and which decks hold the others.
function where(i){var n=byDeck(CHK[i]),d,o=[],here=n[DECK],t;
for(d=1;d<=DECKS;d++)if(d!=DECK&&n[d])o.push(n[d]+' on deck '+d);
if(i==pin)t=here?'&#9679; ringed on this deck':'&#9679; none on this deck';
else t=here?'&#9675; '+several(here,'slot')+' on this deck':'&#9675; none on this deck';
return t+(o.length?', '+o.join(', '):'');}
function mark(){var i,b,f,w;for(i=0;i<CHK.length;i++){b=$('ck_'+i);if(!b)continue;f=CHK[i];
b.className='ck '+f.level+(f.cells.length||f.part?' has':'')+(i==pin?' pin':'')+(i==lit?' lit':'');w=$('wh_'+i);if(w)w.innerHTML=where(i);}}
function show(i){lit=i;mark();part();light();}
// Keeping a finding ringed turns to the first deck that holds one of its slots.
function keep(i){var n,d;pin=pin==i?-1:i;
if(pin>=0){n=byDeck(CHK[pin]);if(!n[DECK])for(d=1;d<=DECKS;d++)if(n[d]){DECK=d;draw();break;}}
mark();part();light();}
function hook(i){var b=$('ck_'+i);b.onmouseenter=b.onfocus=function(){show(i);};b.onmouseleave=b.onblur=function(){if(lit==i)show(-1);};b.onclick=function(){keep(i);};}
function checks(A){var i,f,was=CHK[pin]?CHK[pin].text:null,n=[0,0,0],h='',p=[];
if(!A||!A.length)A=[];
CHK=[];lit=-1;pin=-1;for(i=0;i<A.length;i++){f={level:LEVEL[A[i].level]?A[i].level:'note',text:A[i].text||'',cells:A[i].cells||[],part:A[i].part||''};CHK.push(f);if(was!==null&&f.text==was)pin=i;n[f.level=='error'?0:(f.level=='warning'?1:2)]++;}
if(n[0])h+='<div class="vd bad"><b>Not ready to build.</b> '+several(n[0],'thing')+' to fix first.</div>';
else h+='<div class="vd"><b>Ready to build.</b> As drawn her helm can build her to plan.'+(n[1]?'<div class="also">'+several(n[1],'warning')+' below will not stop her being built, but read '+(n[1]==1?'it':'them')+' first.</div>':'')+'</div>';
for(i=0;i<CHK.length;i++){f=CHK[i];h+='<div tabindex="0" id="ck_'+i+'" class="ck"'+(f.cells.length?' title="Click to keep it ringed on the plan; click again to let go"':'')+'><span class="tag">'+LEVEL[f.level][0]+'</span><span class="tx">'+esc(f.text)+(f.cells.length?'<span class="wh" id="wh_'+i+'"></span>':'')+'</span></div>';}
$('checks').innerHTML=h;if(n[0])p.push(n[0]+' to fix');if(n[1])p.push(several(n[1],'warning'));if(n[2])p.push(several(n[2],'note'));$('chkn').innerHTML=p.join(' &middot; ');
for(i=0;i<CHK.length;i++)hook(i);
mark();part();light();fit();}
// Pointing at a module in the palette or a slot shows what it is; an empty
// slot shows the module under it on the deck below.
document.onmouseover=function(e){e=e||window.event;var b=e.target||e.srcElement,k=null,p,v;if(stroke)return;
while(b&&b!=document.body){if(b.id){
if(b.id.indexOf('t_')==0){k='t'+b.id.substring(2);break;}
if(b.id.indexOf('c_')==0){p=b.id.split('_');v=cells[key(DECK,p[1],p[2])];if(v)k='c'+v;else{v=cells[key(DECK-1,p[1],p[2])];k=v?'g'+v:null;}break;}}
b=b.parentNode;}
if(k!=peek){peek=k;part();}};
// The panels fill the window's height, whatever it is.
function fit(){var h=(window.innerHeight||document.documentElement.clientHeight||720),c=$('checks'),top=c.getBoundingClientRect().top;c.style.height=Math.max(120,h-top-9)+'px';}
window.onresize=fit;
(function(){var e=$('ex'),j,o;for(j=0;j<EXAMPLES.length;j++){o=document.createElement('option');o.value=j;o.innerHTML=esc(EXAMPLES[j][0]);e.appendChild(o);}
load(DATA.START);cur=PIECES.length?PIECES[0][0]:'x';palette();draw();part();fit();changed();})();
</script></body></html>"}

#undef SPACECRAFT_DESIGNER_WINDOW
#undef SPACECRAFT_DESIGNER_PREVIEW_GAP
