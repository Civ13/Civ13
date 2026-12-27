// The planners of the play-in-Discord page (tools/discord_activity): every kind of design
// sheet (naval/draught_kinds.dm), served and checked with no sheet, pen or character. The pages, readers and
// checks are the game's own. Nothing is kept, built or pegged: a design leaves as its
// design code, and importing it in the game holds it to the land's rules like any other.

#define DISCORD_PLAN_PART 24000
#define DISCORD_PLAN_MAX_BYTES 2000000
#define DISCORD_PLAN_MAX_ANSWERS 20 // answers still being read in parts

/// Returns how the page of a design kind is made and answered, or null for an unknown kind.
/proc/discord_plan_row(kind)
	switch (kind)
		if ("SHIP")
			return list("html" = /proc/ship_designer_html, "stats" = /proc/ship_designer_stats, "status" = /proc/ship_designer_status, "saved" = /proc/ship_designer_saved, "clean" = /proc/ship_draught_clean_name, "sprites" = ship_designer_sprites, "sprite" = "")
		if ("SUB")
			return list("html" = /proc/sub_designer_html, "stats" = /proc/sub_designer_stats, "status" = /proc/sub_designer_status, "clean" = /proc/sub_draught_clean_name, "sprites" = sub_designer_sprites, "sprite" = "subd_fit_")
		if ("CAR")
			return list("html" = /proc/vehicle_designer_html, "stats" = /proc/vehicle_designer_stats, "status" = /proc/vehicle_designer_status, "clean" = /proc/vehicle_draught_clean_name, "examples" = /proc/vehicle_draught_examples, "sprites" = vehicle_designer_sprites, "sprite" = "vehd_")
		if ("AIR")
			return list("html" = /proc/air_designer_html, "stats" = /proc/air_designer_stats, "status" = /proc/air_designer_status, "clean" = /proc/air_draught_clean_name, "examples" = /proc/air_draught_examples, "sprites" = air_designer_sprites(), "sprite" = "aird_")
		if ("TRAIN")
			return list("html" = /proc/train_designer_html, "stats" = /proc/train_designer_stats, "status" = /proc/train_designer_status, "clean" = /proc/train_draught_clean_name, "examples" = /proc/train_draught_examples, "sprites" = train_designer_sprites(), "sprite" = "traind_")
		if ("RAIL")
			return list("html" = /proc/rail_designer_html, "stats" = /proc/rail_designer_stats, "status" = /proc/rail_designer_status, "saved" = /proc/rail_designer_saved, "clean" = /proc/rail_plan_clean_name, "blank" = /datum/rail_plan)
		if ("STATION")
			return list("html" = /proc/station_designer_html, "stats" = /proc/station_designer_stats, "status" = /proc/station_designer_status, "clean" = /proc/station_plan_clean_name, "examples" = /proc/station_plan_examples, "sprites" = station_designer_sprites(), "sprite" = "stad_")
		if ("SEABASE")
			return list("html" = /proc/seabase_designer_html, "stats" = /proc/seabase_designer_stats, "status" = /proc/seabase_designer_status, "clean" = /proc/seabase_plan_clean_name, "examples" = /proc/seabase_plan_examples, "sprites" = seabase_designer_sprites(), "sprite" = "sead_")
		if ("CRAFT")
			return list("html" = /proc/spacecraft_designer_html, "stats" = /proc/spacecraft_designer_stats, "status" = /proc/spacecraft_designer_status, "clean" = /proc/spacecraft_plan_clean_name, "examples" = /proc/spacecraft_plan_examples, "sprites" = spacecraft_designer_sprites(), "sprite" = "crad_")
		if ("ROCKET")
			return list("html" = /proc/rocket_designer_html, "stats" = /proc/rocket_designer_stats, "status" = /proc/rocket_designer_status, "clean" = /proc/rocket_plan_clean_name, "examples" = /proc/rocket_plan_examples)
		if ("HOUSE")
			return list("html" = /proc/house_designer_html, "stats" = /proc/house_designer_stats, "status" = /proc/house_designer_status, "saved" = /proc/house_designer_saved, "clean" = /proc/house_plan_clean_name, "blank" = /datum/house_plan)
		if ("WATER")
			return list("html" = /proc/waterworks_designer_html, "blank" = /datum/waterworks_plan)
		if ("MECH", "HARBOR") // drawn by the world one click at a time
			return list()

/// Reads a design code of this kind, held to the length its sheet accepts. Fails the request when it can't be read.
/proc/discord_plan_read(kind, code)
	var/list/K = draught_kinds[kind]
	var/datum/D
	if (istext(code) && length(code) <= K["max"] && design_code_kind(code) == kind)
		D = call(K["read"])(code)
	if (!D)
		agent_fail("bad_design", "That [K["name"]] design code could not be read.")
	return D

/// Returns the drawing an empty sheet of this kind opens with, null for a ship.
/proc/discord_plan_blank(kind, list/row)
	if (kind == "SUB")
		return new /datum/sub_draught(5)
	var/blank = row["blank"]
	if (blank)
		return new blank
	if (!row["examples"])
		return null
	var/list/examples = call(row["examples"])()
	var/datum/D = examples[1]
	examples -= D
	for (var/datum/E in examples)
		qdel(E)
	D:name = draught_kinds[kind]["name"]
	return D

/// Answers one request of the planners page as a list for JSON.
/proc/discord_plan_answer(list/req)
	var/op = req["op"]
	var/list/kinds = list()
	if (op == "kinds")
		for (var/kind in draught_kinds)
			var/list/K = draught_kinds[kind]
			kinds += list(list(kind, K["name"], K["max"]))
		return list("kinds" = kinds)
	var/kind = req["kind"]
	var/list/row = istext(kind) && draught_kinds[kind] ? discord_plan_row(kind) : null
	if (!row)
		agent_fail("bad_request", "Unknown kind of design.")
	if (req["format"] == "json" && (op in list("page", "check", "act")))
		var/datum/JD
		var/list/payload_state = design_planner_unpack_state(req["payload"])
		if (op == "page")
			JD = length(req["code"]) ? discord_plan_read(kind, req["code"]) : (discord_plan_blank(kind, row) || design_planner_default_plan(kind))
		else if (op == "act" && req["action"] == "load_preset" && length(req["code"]))
			JD = discord_plan_read(kind, req["code"])
		else if (payload_state)
			var/datum/base = length(req["code"]) ? discord_plan_read(kind, req["code"]) : (discord_plan_blank(kind, row) || design_planner_default_plan(kind))
			JD = design_planner_plan_from_state(kind, payload_state, base, req["name"])
			if (base)
				qdel(base)
			if (!JD)
				agent_fail("bad_design", "That [draught_kinds[kind]["name"]] drawing could not be read.")
		else
			JD = discord_plan_read(kind, req["code"])
		var/saving = (op == "check" && !!req["save"]) || (op == "act" && req["action"] == "save")
		if (row["clean"] && istext(req["name"]))
			JD:name = call(row["clean"])(req["name"])
		var/jcode = JD:to_code()
		var/jname = JD:name
		var/list/forecast_obj = null
		var/note = saving ? "Saved in the app." : (op == "check" ? "Checked." : "")
		if (op == "act" && req["action"] == "forecast" && kind == "MECH" && istype(JD, /datum/contraption_plan))
			var/datum/contraption_plan/CM = JD
			var/list/forecast_lines = CM.forecast(req["trigger"], !!text2num(req["back"]))
			forecast_obj = list("trigger_id" = req["trigger"], "lines" = forecast_lines)
			note = forecast_lines.len ? jointext(forecast_lines, " ") : "No cords run from that trigger."
		var/list/snap = design_planner_snapshot(kind, JD, null, 1, note)
		if (islist(forecast_obj) && islist(snap["state"]) && islist(snap["state"]["graph"]))
			snap["state"]["graph"]["forecast"] = forecast_obj
		qdel(JD)
		return list(
			"mode" = "json",
			"template" = "design_planner.tmpl",
			"kind" = kind,
			"title" = draught_kinds[kind]["title"],
			"code" = jcode,
			"name" = jname,
			"note" = note,
			"data" = snap,
		)
	if (kind == "MECH")
		return discord_plan_contraption(req)
	if (kind == "HARBOR")
		return discord_plan_harbor(req)
	var/datum/design_desk/desk = new
	. = list("calls" = desk.calls)
	switch (op)
		if ("page")
			var/datum/D = length(req["code"]) ? discord_plan_read(kind, req["code"]) : discord_plan_blank(kind, row)
			.["html"] = call(row["html"])(null, D)
			var/list/pictures = list()
			for (var/key in row["sprites"])
				pictures["[row["sprite"]][key][findtext(key, ".png") ? "" : ".png"]"] = "[row["sprites"][key]]"
			.["pictures"] = pictures
			if (kind == "SHIP")
				var/datum/shown = ship_designer_shown(D)
				qdel(D)
				D = shown
			if (row["stats"])
				call(row["stats"])(desk, D)
			qdel(D)
		if ("check")
			var/datum/D = discord_plan_read(kind, req["code"])
			var/save = !!req["save"]
			if (row["clean"] && istext(req["name"]))
				D:name = call(row["clean"])(req["name"])
			.["code"] = D:to_code()
			.["name"] = D:name
			if (kind == "WATER")
				waterworks_designer_layout(desk, save ? "Saved on the sheet." : "Layout checked.", D)
			else
				call(row["stats"])(desk, D)
				if (save)
					if (row["saved"])
						call(row["saved"])(desk)
					call(row["status"])(desk, "Saved on the sheet.")
			qdel(D)
		if ("room")
			if (kind != "HOUSE")
				agent_fail("bad_request", "Only a house has rooms.")
			var/list/asked = req.Copy()
			asked["kind"] = req["room"]
			house_designer_room(desk, asked)
		else
			agent_fail("bad_request", "op must be kinds, page, check, room or step")

/// The contraption planner after one link was followed: its page, design code, tool and chosen trigger.
/proc/discord_plan_contraption(list/req)
	var/datum/contraption_designer/E = new
	E.plan = length(req["code"]) ? discord_plan_read("MECH", req["code"]) : new /datum/contraption_plan
	if (istext(req["tool"]) && (contraption_plan_parts()[req["tool"]] || (req["tool"] in list("tie", "erase", "test", "back"))))
		E.tool = req["tool"]
	if (E.tool == "tie" && istext(req["selection"]) && contraption_plan_cell_valid(req["selection"]) && E.plan.role(req["selection"]) == "trigger")
		E.selection = req["selection"]
	if (req["op"] == "step" && istext(req["action"]) && istext(req["value"]) && length(req["value"]) <= 11)
		E.work_draft(req["action"], req["value"])
	. = list("html" = E.page_html(), "code" = E.plan.to_code(), "name" = E.plan.name, "tool" = E.tool, "selection" = E.selection)
	qdel(E)

/// The harbor planner after one link was followed: its page and design code.
/proc/discord_plan_harbor(list/req)
	var/datum/harbor_designer/A = new
	A.plan = length(req["code"]) ? discord_plan_read("HARBOR", req["code"]) : new /datum/harbor_plan
	if (req["op"] == "step" && istext(req["action"]) && istext(req["value"]))
		A.work_plan(req["action"], req["value"])
	. = list("html" = A.page_html(), "code" = A.plan.to_code(), "name" = A.plan.name)
	qdel(A)

/datum/agent_control
	var/list/discord_plans // answer id -> its text, until the last part is read
	var/discord_plan_id = 0

/// Agent action: one answer for the planners page, or one more part of an answer being read.
/datum/agent_control/proc/act_discord_plan(datum/agent_identity/A, list/req)
	LAZYINITLIST(discord_plans)
	var/id = req["answer"]
	var/part = 1
	var/text
	if (!isnull(id))
		id = "[id]"
		text = discord_plans[id]
		part = round(text2num("[req["part"]]") || 0)
		if (!text)
			agent_fail("answer_gone", "That answer has been read or dropped.")
	else
		var/list/answer
		// Designs are drawn here for any land, so nothing is hidden for being too new.
		design_any_age = TRUE
		try
			answer = discord_plan_answer(req)
		catch (var/exception/E)
			design_any_age = FALSE
			throw E
		design_any_age = FALSE
		text = json_encode(answer)
		if (length(text) > DISCORD_PLAN_MAX_BYTES)
			agent_fail("too_large", "That answer is too large to send.")
		id = "[++discord_plan_id]"
	// Cut by characters, so a name in any script is never split inside a character.
	var/parts = max(1, -round(-length_char(text) / DISCORD_PLAN_PART))
	if (part < 1 || part > parts)
		agent_fail("bad_request", "part must be from 1 to [parts]")
	if (part == parts)
		discord_plans -= id
	else if (part == 1)
		if (discord_plans.len >= DISCORD_PLAN_MAX_ANSWERS)
			discord_plans.Cut(1, 2)
		discord_plans[id] = text
	var/start = (part - 1) * DISCORD_PLAN_PART + 1
	return list("answer" = id, "part" = part, "parts" = parts, "text" = copytext_char(text, start, start + DISCORD_PLAN_PART))

#undef DISCORD_PLAN_PART
#undef DISCORD_PLAN_MAX_BYTES
#undef DISCORD_PLAN_MAX_ANSWERS
