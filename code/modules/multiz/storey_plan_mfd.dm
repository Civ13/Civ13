// ============================================================
// The building plan display (docs/vehicle-mfd.md "Building plan")
// ------------------------------------------------------------
// A pop-out display of the building around a player, one storey at a time:
// a floor plan (PLAN) and what holds each floor up (SUPPORT). It is a display
// of the shared MFD frame (code/modules/mfd/mfd.dm) of kind "building".
//
// What it shows is what the player could find out by walking round:
//   - The footprint is the tiles they can walk to on their own storey and the
//     tiles beside them, by the same rule the house planner's trace uses
//     (house_trace_seen in house_plan_trace.dm, loft_walkable up on a loft).
//     A shut door stops it, so a locked room stays blank on every storey.
//   - It shows nobody but the viewer.
//   - A storey below the floor (a crawlspace or a cellar) is listed only to
//     someone down there, or when a way down to it stands in the footprint.
//
// The storeys are the loft storeys of the viewer's level (cellars, the room,
// lofts) and those of each building level above it (building_levels.dm), over
// the same footprint, from the bottom up. A ship's decks are left out: her own
// displays cover them.
//
// Cost: nothing runs per tick. The plan is a snapshot taken when the display
// opens and taken again when a storey piece comes or goes, a floor sags, or
// STOREY_PLAN_REFRESH has passed, and never more often than
// STOREY_PLAN_MIN_GAP. The support answers (storey_support_info,
// building_slab_info) share one memo for every viewer, emptied when any
// storey changes or after STOREY_PLAN_REFRESH. The plan's rows are sent to
// the window only when they change; the timed reading carries the viewer's
// position and the chosen storey. Nothing here is saved.
// ============================================================

#define STOREY_PLAN_REACH 12          // tiles each way from the viewer the footprint may run
#define STOREY_PLAN_MAX_STOREYS 10    // storeys one plan lists
#define STOREY_PLAN_MIN_GAP 20        // deciseconds between two snapshots of one display
#define STOREY_PLAN_REFRESH 100       // deciseconds a snapshot (and the support memo) is kept at most

// Goes up whenever a storey piece comes or goes, a floor starts or stops
// sagging, or supports are checked again: every open plan is taken again.
var/global/storey_plan_epoch = 0

/// Marks every building plan out of date.
/proc/storey_plan_changed()
	storey_plan_epoch++

/// Returns the support memo shared by every building plan, emptied when it is out of date.
/proc/storey_plan_memo()
	var/static/list/memo
	var/static/memo_epoch = -1
	var/static/memo_time = 0
	if (!memo || memo_epoch != storey_plan_epoch || world.time > memo_time + STOREY_PLAN_REFRESH)
		memo = list()
		memo_epoch = storey_plan_epoch
		memo_time = world.time
	return memo

// ---------------------------------------------------------------- opening it

/// Player verb: opens the building plan display.
/mob/living/human/verb/building_plan_display()
	set name = "Building Plan"
	set category = "IC"
	set desc = "Open a plan of the building you are in, one storey at a time, with what holds each floor up."
	if (usr != src)
		return
	storey_plan_open(src)

/// Opens a building plan display for H. Returns null when it opened, or a refusal text (also told to H).
/proc/storey_plan_open(mob/living/human/H)
	if (!istype(H))
		return "There is nothing to show."
	var/why = storey_plan_indoors(H) ? null : "You are not inside a building."
	if (!why)
		// Both of a player's displays share one survey; none is kept once they are shut.
		var/datum/mfd_frame/F = mfd_frame()
		var/obj/storey_plan_survey/survey = null
		var/free_slot = 0
		if (!F.viewer_ok(H))
			why = "There is nothing to show."
		else
			for (var/i in 1 to F.slots)
				var/datum/mfd/V = vehicle_mfd_of(H, i)
				if (!V)
					if (!free_slot)
						free_slot = i
				else if (istype(V.source, /obj/storey_plan_survey))
					survey = V.source
			if (!free_slot)
				why = "Every display is open already."
		if (!why)
			var/made = !survey
			if (made)
				survey = new /obj/storey_plan_survey(null, H)
			why = vehicle_mfd_open(H, survey, free_slot)
			if (why && made)
				qdel(survey)
	if (why)
		to_chat(H, SPAN_WARNING(why))
	return why

/// Returns TRUE when H stands inside a building: under a roof or a storey, up on one, or on a building level's floor.
/proc/storey_plan_indoors(mob/living/human/H)
	var/turf/T = get_turf(H)
	if (!T || H.stat == DEAD)
		return FALSE
	if (below_deck_hull_at(T))
		return FALSE
	if (storey_of(H))
		return TRUE
	if (locate(/obj/roof) in T)
		return TRUE
	for (var/obj/structure/loft/P in T)
		if (!QDELETED(P) && P.storey > 0)
			return TRUE
	for (var/obj/covers/C in T)
		if (!QDELETED(C) && C.building_roof())
			return TRUE
	return FALSE

// ---------------------------------------------------------------- the display source

// What the frame shows: one for each player with a plan open, kept out of the
// world (loc null) and held only by their displays, so it goes when they are
// shut. The character itself already shows the personal display.
/obj/storey_plan_survey
	name = "building plan"
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/mob/living/human/owner = null
	// The last snapshot: see storey_plan_take().
	var/list/snapshot = null
	var/taken_at = -1000
	var/taken_epoch = -1
	// Where the owner stood for it: "x,y,z,storey".
	var/taken_from = null
	// The plan sheet they held for it, and what was drawn on it.
	var/taken_sheet = ""
	// Counts up with each snapshot, so the window knows when the rows changed.
	var/rev = 0

/obj/storey_plan_survey/New(loc, mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/obj/storey_plan_survey/Destroy()
	SET_WEAK(owner, null)
	snapshot = null
	return ..()

/obj/storey_plan_survey/mfd_closed(mob/user, datum/mfd/view)
	if (!mfd_source_still_open(src, view))
		qdel(src)

/obj/storey_plan_survey/mfd_kind()
	return "building"

/obj/storey_plan_survey/mfd_pages(mob/user)
	if (user != owner)
		return null
	return list("PLAN", "SUPPORT", "SERVICES", "WATER", "EXITS", "SHEET")

/obj/storey_plan_survey/mfd_usable(mob/user)
	return user == owner && !QDELETED(owner) && owner.stat != DEAD && storey_plan_indoors(owner)

/obj/storey_plan_survey/mfd_title(mob/user)
	return "BUILDING PLAN"

/obj/storey_plan_survey/mfd_reading(page, mob/user, datum/mfd/view)
	var/list/S = storey_plan_current()
	if (!S)
		return list("none" = "There is nothing built here to draw.")
	var/list/entries = S["storeys"]
	var/shown = view.setting("storey", S["here"])
	if (!isnum(shown) || shown < 1 || shown > entries.len)
		shown = S["here"]
		view.set_setting("storey", shown)
	var/list/R = list(
		"rev" = rev,
		"here" = S["here"],
		"storey" = shown,
		"me" = S["me"],
		"w" = S["w"],
		"h" = S["h"],
		"names" = S["names"],
		"faults" = S["faults"],
		"faults_by" = S["faults_by"],
		"sheet" = S["sheet"])
	// The rows go when they changed, the window has not had them yet, or a repeat resend is due.
	var/sent = "[rev]/[page]"
	var/repeat_due = view && !view.client_ready && view.last_reading_sent && (world.time - view.last_reading_sent >= mfd_frame().repeat)
	if (!view || view.setting("sent") != sent || repeat_due)
		if (view)
			view.set_setting("sent", sent)
			view.set_setting("steady_reset", TRUE)
		R["storeys"] = entries
		if (page == "SUPPORT")
			R["supports"] = S["supports"]
	return R

/obj/storey_plan_survey/mfd_order(page, order, value, mob/user, datum/mfd/view)
	var/list/S = storey_plan_current()
	if (!S)
		return "There is nothing built here to draw."
	var/list/entries = S["storeys"]
	var/shown = view.setting("storey", S["here"])
	switch (order)
		if ("up")
			if (shown >= entries.len)
				return "There is no storey above."
			view.set_setting("storey", shown + 1)
			return null
		if ("down")
			if (shown <= 1)
				return "There is no storey below."
			view.set_setting("storey", shown - 1)
			return null
		if ("storey")
			var/n = text2num(value)
			if (!isnum(n) || n < 1 || n > entries.len)
				return "There is no such storey."
			view.set_setting("storey", n)
			return null
		if ("here")
			view.set_setting("storey", S["here"])
			return null
		if ("sync")
			if (view)
				view.set_setting("sent", null)
			return null
		if ("trace")
			// Tracing draws the storey the viewer stands on, with a sheet and a pen in hand (house_plan_trace.dm).
			if (shown != S["here"])
				return "Tracing draws the storey you stand on: show that one, or go up or down to the one you want."
			var/obj/item/ship_draught/blank = storey_plan_trace_sheet(owner)
			if (!blank)
				return "Hold a blank sheet or a house plan, and a pen or pencil, to trace this storey."
			blank.house_trace_menu(owner)
			return null
		if ("designer")
			var/obj/item/ship_draught/plan_sheet = storey_plan_trace_sheet(owner, TRUE)
			if (!plan_sheet)
				return "Hold a house plan, and a pen or pencil, to open it in the house designer."
			var/list/E = entries[clamp(shown, 1, entries.len)]
			plan_sheet.open_house_designer(owner, E["plan"] || 1)
			return null
		if ("fish_cable", "fish_pipe")
			// Fishing a run through a wall of the storey stood on (storey_plan_fish.dm).
			if (shown != S["here"])
				return "Fish runs through the walls of the storey you stand on: show that one."
			var/turf/T = storey_plan_tile(S, shown, value)
			var/atom/W = T ? service_wall_at(T, entries[shown]["s"]) : null
			if (!W)
				return "Pick a built wall on the plan to fish a run through."
			return order == "fish_cable" ? storey_fish_cable(owner, W) : storey_fish_pipe(owner, W)
		if ("inspect")
			var/list/xy = splittext("[value]", ",")
			if (xy.len != 2)
				return null
			if (page == "SHEET")
				return storey_plan_sheet_text(S, shown, text2num(xy[1]), text2num(xy[2]), storey_plan_sheet_of(owner))
			return storey_plan_inspect(S, shown, text2num(xy[1]), text2num(xy[2]), page)
	return "Nothing answers."

/// The turf at "col,row" of entry n of snapshot S, or null.
/proc/storey_plan_tile(list/S, n, value)
	var/list/xy = splittext("[value]", ",")
	if (xy.len != 2)
		return null
	var/col = text2num(xy[1])
	var/row = text2num(xy[2])
	var/list/entries = S["storeys"]
	if (!isnum(col) || !isnum(row) || col < 0 || row < 0 || col >= S["w"] || row >= S["h"] || n < 1 || n > entries.len)
		return null
	var/list/E = entries[n]
	var/list/F = E["f"]
	if (copytext(F[row + 1], col + 1, col + 2) == " ")
		return null
	return locate(S["ox"] + col, S["oy"] - row, E["z"])

/// Returns the snapshot for the owner as they stand now, taking a new one when it is out of date.
/obj/storey_plan_survey/proc/storey_plan_current()
	var/turf/T = get_turf(owner)
	if (!T)
		return null
	var/obj/item/ship_draught/sheet = storey_plan_sheet_of(owner)
	var/sheet_key = sheet ? "\ref[sheet]:[md5(sheet.draught_code)]:[sheet.peg_x],[sheet.peg_y],[sheet.peg_z]" : ""
	var/from = "[T.x],[T.y],[T.z],[storey_of(owner)]"
	// A sheet taken up, put down or drawn on shows at once.
	if (sheet_key != taken_sheet)
		taken_at = -1000
	if (snapshot && world.time < taken_at + STOREY_PLAN_MIN_GAP)
		return snapshot
	if (!snapshot || taken_epoch != storey_plan_epoch || taken_from != from || world.time > taken_at + STOREY_PLAN_REFRESH)
		var/list/fresh = storey_plan_take(owner)
		taken_at = world.time
		taken_epoch = storey_plan_epoch
		// Standing somewhere new redraws only the marker unless the plan itself changed.
		var/same = snapshot && fresh && storey_plan_same(snapshot, fresh)
		taken_from = from
		taken_sheet = sheet_key
		if (same)
			snapshot["me"] = fresh["me"]
			snapshot["here"] = fresh["here"]
		else
			snapshot = fresh
			rev++
	return snapshot

/// Returns TRUE when two snapshots draw the same plan (only the viewer may have moved).
/proc/storey_plan_same(list/A, list/B)
	if (A["ox"] != B["ox"] || A["oy"] != B["oy"] || A["z"] != B["z"] || A["w"] != B["w"] || A["h"] != B["h"] || A["sheet"] != B["sheet"])
		return FALSE
	return json_encode(A["storeys"]) == json_encode(B["storeys"]) && json_encode(A["names"]) == json_encode(B["names"]) && json_encode(A["supports"]) == json_encode(B["supports"])

// ---------------------------------------------------------------- the snapshot

/// The footprint H can survey: an associative list of turfs on H's level.
/proc/storey_plan_footprint(mob/living/human/H)
	var/turf/start = get_turf(H)
	if (!start)
		return list()
	var/s = storey_of(H)
	var/x1 = start.x - STOREY_PLAN_REACH
	var/x2 = start.x + STOREY_PLAN_REACH - 1
	var/y1 = start.y - STOREY_PLAN_REACH + 1
	var/y2 = start.y + STOREY_PLAN_REACH
	if (!s)
		return house_trace_seen(start, x1, y1, x2, y2)
	// Up on a loft or down in a cellar: walk that storey's floor.
	. = list()
	var/list/reached = list(start)
	var/list/queue = list(start)
	var/at = 1
	while (at <= queue.len)
		var/turf/Q = queue[at++]
		for (var/d in cardinal)
			var/turf/N = get_step(Q, d)
			if (!N || N.x < x1 || N.x > x2 || N.y < y1 || N.y > y2 || (N in reached))
				continue
			if (!storey_plan_walkable(N, s))
				continue
			reached += N
			queue += N
	for (var/turf/R in reached)
		for (var/turf/N in range(1, R))
			if (N.x >= x1 && N.x <= x2 && N.y >= y1 && N.y <= y2)
				.[N] = TRUE

/// Returns TRUE when someone on storey can walk onto T up there (the people standing there do not count).
/proc/storey_plan_walkable(turf/T, storey)
	var/found = FALSE
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != storey)
			continue
		if (L.blocks)
			return FALSE
		found = TRUE
	if (!found)
		return FALSE
	for (var/obj/structure/F in T) // any storey: the storey is checked below
		if (F.storey_fitting == storey && F.density && !QDELETED(F))
			return FALSE
	return TRUE

/// Takes a snapshot of the building around H. Returns null when there is nothing to draw.
/proc/storey_plan_take(mob/living/human/H)
	var/turf/here = get_turf(H)
	if (!here)
		return null
	var/list/seen = storey_plan_footprint(H)
	if (!seen.len)
		return null
	var/x1 = here.x
	var/x2 = here.x
	var/y1 = here.y
	var/y2 = here.y
	for (var/turf/T in seen)
		x1 = min(x1, T.x)
		x2 = max(x2, T.x)
		y1 = min(y1, T.y)
		y2 = max(y2, T.y)
	var/w = x2 - x1 + 1
	var/h = y2 - y1 + 1
	// The columns of the building the viewer can see, the same on every level.
	var/list/columns = list()
	for (var/turf/T in seen)
		columns["[T.x - x1],[y2 - T.y]"] = TRUE
	var/list/memo = storey_plan_memo()
	var/my_storey = storey_of(H)
	var/list/entries = list()
	var/list/names = list()
	var/list/faults = list()
	var/list/faults_by = list("SUPPORT" = list(), "SERVICES" = list(), "WATER" = list(), "EXITS" = list(), "SHEET" = list())
	var/obj/item/ship_draught/sheet = storey_plan_sheet_of(H)
	var/datum/house_plan/plan = sheet ? sheet.house_plan() : null
	var/sheet_name = plan ? plan.name : null
	var/list/supports = list()
	var/here_index = 1
	var/z = here.z
	var/level = 0
	while (z && level < 8 && entries.len < STOREY_PLAN_MAX_STOREYS)
		var/list/storeys = storey_plan_storeys_on(z, x1, y2, w, h, columns, level ? null : my_storey)
		if (level && !storeys.len)
			break
		for (var/s in storeys)
			if (entries.len >= STOREY_PLAN_MAX_STOREYS)
				break
			var/list/E = storey_plan_entry(z, s, level, x1, y2, w, h, columns, memo)
			entries[++entries.len] = E
			names += storey_plan_name(level, s, z, x1, y2, w, h, columns)
			faults += E["bad"]
			faults_by["SUPPORT"] += E["bad"]
			faults_by["SERVICES"] += E["vbad"]
			faults_by["WATER"] += E["abad"]
			faults_by["EXITS"] += E["xbad"]
			faults_by["SHEET"] += storey_plan_sheet_layers(E, plan, sheet, x1, y2, w, h)
			if (z == here.z && s == my_storey)
				here_index = entries.len
		storey_plan_supports(supports, z, level, x1, y2, w, h, columns)

		z = building_upper_z(z)
		level++
	if (plan)
		qdel(plan)
	if (!entries.len)
		return null
	return list(
		"ox" = x1, "oy" = y2, "z" = here.z, "w" = w, "h" = h,
		"me" = list(here.x - x1, y2 - here.y),
		"here" = here_index,
		"storeys" = entries,
		"names" = names,
		"faults" = faults,
		"faults_by" = faults_by,
		"supports" = supports,
		"sheet" = sheet_name)

/// The storeys with something on them over the footprint on level z, from the bottom up. mine is the viewer's storey on their own level, null on another.
/proc/storey_plan_storeys_on(z, ox, oy, w, h, list/columns, mine)
	var/list/found = list()
	var/ground = FALSE
	var/list/ways_down = list()
	for (var/key in columns)
		var/list/xy = splittext(key, ",")
		var/turf/T = locate(ox + text2num(xy[1]), oy - text2num(xy[2]), z)
		if (!T)
			continue
		if (!building_open_turf(T) || (locate(/obj/covers) in T))
			ground = TRUE
		for (var/obj/structure/loft/P in T)
			if (!QDELETED(P) && P.storey && !below_deck_hull_at(T))
				found["[P.storey]"] = P.storey
		for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
			if (!QDELETED(S) && S.storey < S.from_storey)
				ways_down["[S.storey]"] = TRUE
	if (ground)
		found["0"] = 0
	. = list()
	var/list/order = list()
	for (var/k in found)
		order += found[k]
	// Bottom up.
	while (order.len)
		var/low = order[1]
		for (var/n in order)
			if (n < low)
				low = n
		order -= low
		// Below the floor: only for someone down there, or where a way down is in sight.
		if (low < 0 && low != mine && !ways_down["[low]"])
			continue
		. += low
	// A house taller than one plan lists: the storeys nearest the viewer's own.
	var/list/all = .
	if (all.len > STOREY_PLAN_MAX_STOREYS && !isnull(mine))
		var/at = all.Find(mine) || 1
		var/first = min(max(1, at - round(STOREY_PLAN_MAX_STOREYS / 2)), all.len - STOREY_PLAN_MAX_STOREYS + 1)
		. = all.Copy(first, first + STOREY_PLAN_MAX_STOREYS)

/// The name of storey s of level (0 the viewer's own) on z.
/proc/storey_plan_name(level, s, z, ox, oy, w, h, list/columns)
	var/base = level ? "Level [level + 1]" : ""
	if (!s)
		return level ? base : "Ground floor"
	if (s < 0)
		var/cellar = FALSE
		for (var/key in columns)
			var/list/xy = splittext(key, ",")
			var/obj/structure/loft/P = loft_at(locate(ox + text2num(xy[1]), oy - text2num(xy[2]), z), s)
			if (P && P.earth_bound)
				cellar = TRUE
				break
		var/word = cellar ? "Cellar" : "Crawlspace"
		if (s < -1)
			word += " [-s]"
		return level ? "[base], [lowertext(word)]" : word
	return level ? "[base], loft [s]" : "Loft [s]"

// One character a tile for each layer, a row a string, north first:
//   f (floor): " " none, "o" open air, "n" natural ground, "w" boards,
//              "s" stone, "c" concrete, "e" dug earth, "k" crawlspace
//   p (piece): " " none, and the house plan keys (house_trace_piece):
//              T S C walls (timber, stone, concrete), D door, N M windows,
//              R roof support, P Y Q pillars, B K W F braces, U stairs, H ladder,
//              X a solid wall of the level itself (rock, a mapped wall);
//              and on storeys: "^" a way up, "v" a way down, "x" where one
//              arrives, "f" folded stairs, "E" a fitting built up there
//   g (grade): " " not a floor that is held up, "g" held with a storey or more
//              to spare, "a" held at its limit, "r" sagging or held by nothing,
//              "n" held by a hull or as laid
//   v (services): " " none, "c" cable, "p" pipe, "s" line shaft, cable risers "u" up,
//              "d" down, "b" both ways, "!" joined to nothing; gear boxes "U"
//              up, "D" down, "B" both, "?" meshing with nothing
//   a (water):   " " no floor, "0" dry, "1" a few inches, "2" knee-deep,
//              "3" chest-deep, "4" full to the ceiling (storey_water_text)
//   x (exits):   " " nothing more, "h" a step off onto the hill beside
// A storey with no way off it to the ground counts as an exits fault
// ("noexit"); the faults of a page are "bad" (SUPPORT), "vbad" (SERVICES),
// "abad" (WATER, chest-deep or worse) and "xbad" (EXITS).
/// The rows of storey s on level z over the footprint, and how many of its tiles are at fault ("bad").
/proc/storey_plan_entry(z, s, level, ox, oy, w, h, list/columns, list/memo)
	var/list/F = list()
	var/list/P = list()
	var/list/G = list()
	var/list/V = list()
	var/list/A = list()
	var/list/X = list()
	var/bad = 0
	var/vbad = 0
	var/abad = 0
	var/way_off = !s && !level
	for (var/row = 0, row < h, row++)
		var/f = ""
		var/p = ""
		var/g = ""
		var/v = ""
		var/a = ""
		var/x = ""
		for (var/col = 0, col < w, col++)
			if (!columns["[col],[row]"])
				f += " "
				p += " "
				g += " "
				v += " "
				a += " "
				x += " "
				continue
			var/turf/T = locate(ox + col, oy - row, z)
			var/list/cell = s ? storey_plan_loft_cell(T, s, memo) : storey_plan_room_cell(T, level, memo)
			f += cell[1]
			p += cell[2]
			g += cell[3]
			if (cell[3] == "r")
				bad++
			var/service = storey_plan_service_key(T, s)
			v += service
			if (service == "!" || service == "?")
				vbad++
			var/water = cell[1] == " " || cell[1] == "o" ? " " : storey_plan_water_key(T, s)
			a += water
			if (water == "3" || water == "4")
				abad++
			var/step = s > 0 && cell[1] != " " && storey_plan_hill_step(T, s) ? "h" : " "
			x += step
			if (step == "h" || storey_plan_way_off(cell[2], s, level))
				way_off = TRUE
		F += f
		P += p
		G += g
		V += v
		A += a
		X += x
	return list("s" = s, "z" = z, "lv" = level, "f" = F, "p" = P, "g" = G, "v" = V, "a" = A, "x" = X,
		"bad" = bad, "vbad" = vbad, "abad" = abad, "noexit" = !way_off, "xbad" = way_off ? 0 : 1)

/// TRUE when piece key on storey s of level is a way off that storey toward the ground.
/proc/storey_plan_way_off(piece, s, level)
	if (piece == "x" || piece == "f" || piece == "U" || piece == "H")
		return TRUE
	if (s > 0)
		return piece == "v"
	if (s < 0)
		return piece == "^"
	// The room of a building level: stairs or a ladder down.
	return piece == "v"

/// The services key of storey s on T: risers and gear boxes first, then shafts, then cables, then pipes.
/proc/storey_plan_service_key(turf/T, s)
	for (var/obj/item/connector/riser/R in T) // any storey: the storey is checked below
		if (!R.anchored || QDELETED(R) || storey_of(R) != s)
			continue
		return storey_plan_link_key(R, R.riser_partners(), "u", "d", "b", "!")
	for (var/obj/structure/workshop_machine/transmission/gear_box/B in T) // any storey: the storey is checked below
		if (QDELETED(B) || storey_of(B) != s)
			continue
		return storey_plan_link_key(B, B.linked_parts(), "U", "D", "B", "?")
	for (var/obj/structure/workshop_machine/transmission/line_shaft/L in T) // any storey: the storey is checked below
		if (!QDELETED(L) && storey_of(L) == s)
			return "s"
	for (var/obj/structure/cable/C in T) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of(C) == s)
			return "c"
	for (var/obj/structure/O in T) // any storey: the storey is checked below
		if (!QDELETED(O) && storey_of(O) == s && building_service_pipe(O))
			return "p"
	return " "

/// up, down, both or none as A's partners lie above or below it.
/proc/storey_plan_link_key(atom/A, list/partners, up, down, both, none)
	var/above = FALSE
	var/below = FALSE
	var/mine = storey_of(A)
	for (var/atom/P in partners)
		if (P.z != A.z)
			if (P.z == building_upper_z(A.z) || P.z == multiz_level_above(A.z))
				above = TRUE
			else
				below = TRUE
		else if (storey_of(P) > mine)
			above = TRUE
		else
			below = TRUE
	if (above && below)
		return both
	if (above)
		return up
	if (below)
		return down
	return none

/// Returns the share (0 dry to 1 full) of water standing on storey s of T.
/proc/storey_plan_water_share(turf/T, s)
	if (s)
		return storey_water_share(T, s)
	var/depth = flood_depth_at(T)
	return depth > 0 ? clamp(depth / STOREY_HEIGHT_LEVELS, 0, 1) : 0

/// The water key of storey s on T, in the bands of storey_water_text.
/proc/storey_plan_water_key(turf/T, s)
	var/share = storey_plan_water_share(T, s)
	if (share < 0.05)
		return "0"
	if (share < STOREY_WATER_WET)
		return "1"
	if (share < 0.6)
		return "2"
	if (share < STOREY_WATER_FULL)
		return "3"
	return "4"

/// TRUE when someone on storey s on T can step off onto the hill beside it.
/proc/storey_plan_hill_step(turf/T, s)
	if (!map || !map.terrain_height_file)
		return FALSE
	for (var/d in cardinal)
		if (storey_hill_level_with(get_step(T, d), T, s))
			return TRUE
	return FALSE

/// list(floor, piece, grade) for the room (storey 0) on T.
/proc/storey_plan_room_cell(turf/T, level, list/memo)
	if (!T)
		return list(" ", " ", " ")
	var/floor = house_trace_floor(T)
	if (!floor)
		floor = building_open_turf(T) ? "o" : "n"
	var/piece = T.density ? "X" : house_trace_piece(T)
	var/grade = " "
	if (level)
		// A floor on a building level is held by the slab under it.
		for (var/obj/covers/C in T)
			if (QDELETED(C) || C.wall)
				continue
			var/obj/roof/R = C.building_roof()
			if (!R)
				continue
			grade = storey_plan_grade(building_slab_info(get_turf(R), memo), R.sagging)
			break
	if (!piece)
		piece = storey_plan_stairs_key(T, 0)
	if (!piece)
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			if (S.storey_fitting == 0 && S.anchored && S.density && !QDELETED(S) && !istype(S, /obj/structure/loft) && !istype(S, /obj/structure/loft_stairs))
				piece = "E"
				break
	return list(floor, piece || " ", grade)

/// list(floor, piece, grade) for loft storey s on T.
/proc/storey_plan_loft_cell(turf/T, s, list/memo)
	if (!T)
		return list(" ", " ", " ")
	var/floor = " "
	var/piece = null
	var/obj/structure/loft/base = null
	for (var/obj/structure/loft/L in T)
		if (QDELETED(L) || L.storey != s)
			continue
		if (L.blocks)
			piece = L.building_support_tier() >= BUILDING_TIER_CLAY ? "S" : "T"
			continue
		base = L
		if (istype(L, /obj/structure/loft/crawlspace))
			floor = "k"
		else if (L.earth_bound)
			floor = "e"
		else
			floor = L.wooden ? "w" : "s"
	if (!piece)
		piece = storey_plan_stairs_key(T, s)
	if (!piece)
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			if (S.storey_fitting == s && !QDELETED(S))
				piece = istype(S, /obj/structure/simple_door) ? "D" : "E"
				break
	var/grade = " "
	if (base && s > 0)
		if (!base.structural)
			grade = "n"
		else
			grade = storey_plan_grade(storey_support_info(T, s, memo), base.storey_sagging())
	return list(floor, piece || " ", grade)

/// The key of a way between storeys on T as seen from storey s, or null.
/proc/storey_plan_stairs_key(turf/T, s)
	for (var/obj/structure/loft_stairs/S in T) // any storey: stairs carry the storeys they join
		if (QDELETED(S) || S.from_storey != s)
			continue
		if (istype(S, /obj/structure/loft_stairs/folding))
			var/obj/structure/loft_stairs/folding/FS = S
			if (FS.folded)
				return "f"
		return S.storey > s ? "^" : "v"
	for (var/obj/structure/loft_stairs/S in range(1, T))
		if (!QDELETED(S) && S.storey == s && S.top_turf() == T)
			return "x"
	return null

/// The grade of a floor held as info (list(storey, strength)) says.
/proc/storey_plan_grade(list/info, sagging = FALSE)
	if (sagging || !info)
		return "r"
	var/spare = info[2] - info[1]
	if (spare >= 1)
		return "g"
	return "a"

/// Adds to supports every support on level z within the footprint: list(col, row, entry level, storey, reach, tier).
/proc/storey_plan_supports(list/supports, z, level, ox, oy, w, h, list/columns)
	for (var/key in columns)
		var/list/xy = splittext(key, ",")
		var/col = text2num(xy[1])
		var/row = text2num(xy[2])
		var/turf/T = locate(ox + col, oy - row, z)
		if (!T)
			continue
		var/tier = T.building_support_tier()
		if (tier)
			supports[++supports.len] = list(col, row, level, 0, building_support_reach(T), tier)
		for (var/atom/movable/A in T) // any storey: each support is listed with its storey
			if (ismob(A))
				continue
			tier = A.building_support_tier()
			if (tier)
				supports[++supports.len] = list(col, row, level, storey_of(A), building_support_reach(A), tier)

// ---------------------------------------------------------------- the plan sheet in hand

/// The house plan sheet H holds with its site known (pegged out or traced), or null.
/proc/storey_plan_sheet_of(mob/living/human/H)
	for (var/obj/item/ship_draught/D in list(H.get_active_hand(), H.get_inactive_hand()))
		if (D.peg_z && length(D.draught_code) && D.house_plan_kind())
			return D
	return null

// The SHEET page: what the plan on the sheet asks for on each tile of the
// storey shown, against what stands there (build_marker_built, as a peg
// strikes off its wants). Rows added to entry E:
//   pp: the plan's piece key on the tile (house plan keys), "l" loft boards
//       only, "r" roofing only, "f" a floor only, " " nothing planned
//   ps: " " nothing planned, "+" all built, "~" some built, "-" none built
/// Adds the plan sheet rows to entry E. Returns how many tiles still want work.
/proc/storey_plan_sheet_layers(list/E, datum/house_plan/plan, obj/item/ship_draught/sheet, ox, oy, w, h)
	if (!plan || !sheet)
		return 0
	var/s = plan.storey_at(E["z"], E["s"], sheet.peg_z)
	if (s < 1)
		return 0
	E["plan"] = s
	E["plan_name"] = house_plan_storey_name(s)
	var/list/PP = list()
	var/list/PS = list()
	var/left = 0
	var/storey = E["s"]
	for (var/row = 0, row < h, row++)
		var/pp = ""
		var/ps = ""
		for (var/col = 0, col < w, col++)
			var/x = ox + col - sheet.peg_x
			var/y = sheet.peg_y - (oy - row)
			var/list/wants = plan.in_grid(s, x, y) ? plan.tile_wants(s, x, y) : list()
			if (!wants.len)
				pp += " "
				ps += " "
				continue
			var/key = plan.piece_key(s, x, y)
			if (!key)
				var/first = build_marker_want_kind(wants[1])
				key = first == "loftfloor" ? "l" : (first == "roof" ? "r" : "f")
			pp += key
			var/turf/T = locate(ox + col, oy - row, E["z"])
			var/built = 0
			for (var/want in wants)
				if (build_marker_built(build_marker_want_kind(want), T, storey))
					built++
			if (built == wants.len)
				ps += "+"
			else
				ps += built ? "~" : "-"
				left++
		PP += pp
		PS += ps
	E["pp"] = PP
	E["ps"] = PS
	return left

/// What the held plan sheet asks for on the tile at col, row of entry n, and what of it stands, in words.
/proc/storey_plan_sheet_text(list/S, n, col, row, obj/item/ship_draught/sheet)
	if (!sheet)
		return "Hold a house plan that is pegged out or traced here to check it."
	var/list/entries = S["storeys"]
	if (!isnum(col) || !isnum(row) || n < 1 || n > entries.len || col < 0 || row < 0 || col >= S["w"] || row >= S["h"])
		return null
	var/list/E = entries[n]
	if (!E["plan"])
		return "The plan does not reach this storey."
	var/datum/house_plan/plan = sheet.house_plan()
	if (!plan)
		return null
	var/s = E["plan"]
	var/x = S["ox"] + col - sheet.peg_x
	var/y = sheet.peg_y - (S["oy"] - row)
	var/list/wants = plan.in_grid(s, x, y) ? plan.tile_wants(s, x, y) : list()
	var/turf/T = locate(S["ox"] + col, S["oy"] - row, E["z"])
	qdel(plan)
	if (!wants.len || !T)
		return "The plan wants nothing here."
	var/list/done = list()
	var/list/todo = list()
	for (var/want in wants)
		if (build_marker_built(build_marker_want_kind(want), T, E["s"]))
			done += build_marker_want_label(want)
		else
			todo += build_marker_want_label(want)
	if (!todo.len)
		return "Built as planned: [english_list(done)]."
	if (!done.len)
		return "The plan wants [english_list(todo)] here."
	return "Built: [english_list(done)]. Still wanted: [english_list(todo)]."

/// A sheet in H's hands to trace onto: a house plan, or (unless plan_only) a blank sheet. A house plan wins.
/proc/storey_plan_trace_sheet(mob/living/human/H, plan_only = FALSE)
	var/obj/item/ship_draught/blank = null
	for (var/obj/item/ship_draught/D in list(H.get_active_hand(), H.get_inactive_hand()))
		if (length(D.draught_code) && D.house_plan_kind())
			return D
		if (!plan_only && !length(D.draught_code))
			blank = D
	return blank

// ---------------------------------------------------------------- inspecting a tile

/// What holds the floor of the tile at col, row of entry n up, in words.
/proc/storey_plan_inspect(list/S, n, col, row, page = "SUPPORT")
	if (!isnum(col) || !isnum(row) || col < 0 || row < 0 || col >= S["w"] || row >= S["h"])
		return null
	var/list/entries = S["storeys"]
	if (n < 1 || n > entries.len)
		return null
	var/list/E = entries[n]
	var/list/F = E["f"]
	var/f = copytext(F[row + 1], col + 1, col + 2)
	if (f == " ")
		return "You have not seen that part of the building."
	var/s = E["s"]
	var/z = E["z"]
	var/level = E["lv"]
	var/turf/T = locate(S["ox"] + col, S["oy"] - row, z)
	if (!T)
		return null
	switch (page)
		if ("WATER")
			return storey_water_text(storey_plan_water_share(T, s)) || "It is dry."
		if ("SERVICES")
			var/wall = storey_plan_wall_text(T, s) // storey_plan_fish.dm
			return wall ? "[wall][storey_plan_service_key(T, s) == "c" || storey_plan_service_key(T, s) == "p" ? "" : " [storey_plan_service_text(T, s)]"]" : storey_plan_service_text(T, s)
		if ("EXITS", "PLAN")
			return storey_plan_piece_text(T, s, E, col, row)
	var/list/memo = storey_plan_memo()
	if (s > 0)
		var/obj/structure/loft/base = storey_structural_at(T, s)
		if (!base)
			return "There is no floor here on this storey."
		if (!base.structural)
			return "This floor is carried by the hull or as laid, not by supports."
		var/list/info = storey_support_info(T, s, memo)
		var/atom/holder = storey_plan_holder(T, s, memo)
		var/text = storey_plan_held_text(T, holder, info)
		if (base.storey_sagging())
			text += " It sags: put a wall, beam or pillar under it, or get off it."
		return text
	if (s < 0)
		return "Under the floor: the earth holds it."
	if (level)
		for (var/obj/covers/C in T)
			if (QDELETED(C) || C.wall)
				continue
			var/obj/roof/R = C.building_roof()
			if (R)
				var/list/info = building_slab_info(get_turf(R), memo)
				var/text = storey_plan_held_text(T, null, info)
				if (R.sagging)
					text += " The slab under it sags."
				return text
		return "There is no floor here on this level."
	return building_founded(T) ? "Founded ground: it carries any height of building." : "Soft ground: walls on it carry no more than [BUILDING_UNFOUNDED_STOREYS] storeys without a stone or concrete floor under them."

/// What runs through storey s on T, in words.
/proc/storey_plan_service_text(turf/T, s)
	var/key = storey_plan_service_key(T, s)
	switch (key)
		if ("u", "d", "b")
			return "A cable riser joins the cables here to the [key == "b" ? "storeys above and below" : (key == "u" ? "storey above" : "storey below")]."
		if ("!")
			return "A cable riser with no partner: secure another on the same spot a storey up or down."
		if ("U", "D", "B")
			return "A gear box carries drive to the [key == "B" ? "storeys above and below" : (key == "U" ? "storey above" : "storey below")]."
		if ("?")
			return "A gear box meshing with nothing: set another directly above or below it."
		if ("s")
			return "A line shaft runs here."
		if ("c")
			return "A cable runs here."
		if ("p")
			return "A pipe runs here."
	return "Nothing runs here."

/// What stands on storey s on T, in words, for PLAN and EXITS.
/proc/storey_plan_piece_text(turf/T, s, list/E, col, row)
	var/list/P = E["p"]
	var/list/X = E["x"]
	if (X && copytext(X[row + 1], col + 1, col + 2) == "h")
		return "You can step off here onto the hill beside the house."
	switch (copytext(P[row + 1], col + 1, col + 2))
		if ("^")
			return "A way up to the next storey."
		if ("v")
			return "A way down to the storey below."
		if ("x")
			return "Stairs or a hatch arrive here from another storey."
		if ("f")
			return "Stairs folded up into the ceiling: pull them down to use them."
		if ("U")
			return "Stairs to another level."
		if ("H")
			return "A ladder to another level."
		if ("D")
			return "A door."
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (!ismob(A) && A.name && storey_of(A) == s && (istype(A, /obj/structure) || istype(A, /obj/covers)) && !istype(A, /obj/structure/loft))
			return "\The [A]."
	return E["noexit"] ? "There is no way off this storey in the part you can see." : "Nothing stands here."

/// The support whose chain holds the floor of storey s on T best, or null. Mirrors storey_support_info.
/proc/storey_plan_holder(turf/T, s, list/memo)
	var/list/best = null
	var/atom/holder = null
	for (var/atom/A in range(3, T))
		var/tier = A.building_support_tier()
		if (!tier || get_dist(A, T) > building_support_reach(A) || storey_of(A) != s - 1)
			continue
		var/list/under = s - 1 > 0 ? storey_piece_base(get_turf(A), s - 1, memo) : building_support_base(A, memo)
		if (!under)
			continue
		var/height = under[1] + 1
		var/cap = min(tier, under[2])
		if (height > cap)
			continue
		if (!best || cap > best[2])
			best = list(height, cap)
			holder = A
	return holder

/// Words for a floor on T held by holder (or by the hill when null) as info says.
/proc/storey_plan_held_text(turf/T, atom/holder, list/info)
	if (!info)
		return "Nothing holds this floor up. A built wall holds the boards next to it, a stone pillar two tiles out and a wooden beam three."
	var/carries = info[2] >= BUILDING_GROUND_STRENGTH ? "any height" : "[info[2]] storey\s"
	var/where = "the hillside beside it"
	if (holder)
		var/dist = get_dist(holder, T)
		where = dist ? "\the [holder] [dist] tile\s [dir2text(get_dir(T, holder))]" : "\the [holder] under it"
	var/spare = info[2] - info[1]
	var/margin = spare >= 1 ? "with room to spare" : "at its limit"
	return "Held by [where]. The chain carries [carries]; this floor is the [building_storey_name(info[1])] storey, [margin]."

#undef STOREY_PLAN_REACH
#undef STOREY_PLAN_MAX_STOREYS
#undef STOREY_PLAN_MIN_GAP
#undef STOREY_PLAN_REFRESH
