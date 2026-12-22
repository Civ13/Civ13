// Buried sites (docs/buried-sites.md): a lost place cut into a land's own rock
// under the X of a treasure map, with no world of its own.
//
// Digging at the X opens old steps down. At that moment the whole place is laid
// in one rock storey (multiz/storey_rock.dm) under the ground, and after the
// visit all of it is taken away again and the rock is as it was:
//
// - The steps (/obj/structure/loft_stairs/buried) are the site. They hold its
//   plan, its turn and what has been opened or taken, and they are the only
//   thing of it a save holds. Every floor, wall and furnishing is should_save
//   FALSE and is laid again from the plan after a load, so a site can never be
//   left in a save without the steps that remove it.
// - A site is only laid where that storey of the rock is untouched for its whole
//   box (buried_site_problem), and no one digs into or out of the box while it
//   is open (buried_site_at, asked by rock_storey_dig_refusal and
//   rock_steps_refusal). So what was there before is known: nothing.
// - It closes BURIED_EMPTY_MINUTES after the last explorer leaves, or after
//   BURIED_OPEN_MINUTES whatever happens, or when its steps go for any reason.
//   Everyone still below and everything they left is brought up to the steps;
//   then every piece is deleted.
// - buried_site_residue then looks at every tile of the box for anything still
//   on that storey. The result is logged, and anything found is deleted and
//   reported to admins.
//
// Plans are /datum/buried_plan, one file each: buried_tomb.dm, buried_barrow.dm,
// buried_cistern.dm, buried_church.dm, buried_mine.dm and buried_bunker.dm. Gates,
// water, bad air and the other working parts are in buried_works.dm; written records
// of what is there and the maps from one site to the next in buried_records.dm.
// tests/buried_sites/ compares a land before a site and after it, in the world
// and in its save.

#define BURIED_EMPTY_MINUTES 10
#define BURIED_OPEN_MINUTES 1440
#define BURIED_STOREY_DEEPEST -8 // the top band of the rock
#define BURIED_PICK_TRIES 300 // spots looked at for an X
#define BURIED_PICK_WANTED 12 // spots that fit, out of which the most remote is taken
#define BURIED_FAR 60 // an X this far from towns and buildings is far enough
#define BURIED_BUILT_LOOK 30 // how far round a spot built things are looked for
#define BURIED_CLIMATE_SAMPLES 60 // spots looked at to learn a land's climates

// The open sites, or null while there are none.
var/global/list/buried_sites = null
// TRUE while the minute step is scheduled.
var/global/buried_sites_ticking = FALSE

/// Returns every plan: id = plan.
/proc/buried_plans()
	var/static/list/plans
	if (!plans)
		plans = list()
		for (var/path in subtypesof(/datum/buried_plan))
			var/datum/buried_plan/P = new path
			plans[P.id] = P
	return plans

/// Returns the plan called id ("tomb"), or null.
/proc/buried_plan(id)
	var/list/plans = buried_plans()
	return plans[id]

// A land only holds what people could have left there before its own time: no
// bunker lies under a land that has not reached the age of one.
/// Returns the id of a site for a new map of this land, other than not_id: one that belongs in its climate and is no younger than its age.
/proc/buried_plan_choose(not_id = null)
	var/z = underground_surface_z()
	var/list/climates = list()
	for (var/i = 1 to BURIED_CLIMATE_SAMPLES)
		var/turf/T = locate(rand(1, world.maxx), rand(1, world.maxy), z)
		var/area/A = T ? get_area(T) : null
		if (A && A.location == AREA_OUTSIDE)
			climates[A.climate] = TRUE
	var/list/suited = list()
	var/list/possible = list()
	var/list/plans = buried_plans()
	for (var/id in plans)
		var/datum/buried_plan/P = plans[id]
		if (id == not_id || (map && map.ordinal_age < P.min_age))
			continue
		possible += id
		for (var/climate in P.climates)
			if (climates[climate])
				suited += id
				break
	return suited.len ? pick(suited) : (possible.len ? pick(possible) : null)

//////// Plans ////////

// A plan is drawn from above, north up: rows holds one letter a tile, "." for
// rock. Cells are counted from 0 at the top left. The way in is the bottom end.
/datum/buried_plan
	var/id = null
	var/name = "buried place"
	var/map_note = "" // what a treasure map says about it
	var/list/rows = null
	var/entry_x = 0 // the cell under the X, where the steps come down
	var/entry_y = 0
	var/wall_state = "" // icons/turf/walls.dmi state, joined by a number
	var/wall_name = "stone wall"
	var/wall_desc = ""
	var/list/floors = null // letter = list(icon state, name, description)
	var/list/blocks = null // letter = the wall piece that shuts that tile until it is opened
	var/list/rough = null // letters dug through bare rock, with no dressed wall round them
	var/list/things = null // list(x, y, key), each laid by its key
	var/owner_marks = TRUE // its finds bear its owner's name
	var/list/records = null // furnishing key = the discipline a written record of it belongs to (buried_records.dm)
	var/clue = null // the find that may hold a map to another site
	var/rubble_tint = null // the colour of its fallen stone
	var/list/climates = null // where it belongs; null: anywhere
	var/min_age = 0 // the age a land must have reached to hold it
	var/age_word = "ancient" // what its finds are called
	var/steps_name = "old stone steps"
	var/steps_desc = "A long flight of worn steps going down into the dark. The roof over them is cracked right across."
	var/steps_icon = 'icons/obj/stairs.dmi'
	var/steps_state = "sandstone_stairs"
	var/steps_leave = "You climb the old steps back into the open."
	var/list/other_walls = null // letter = list(wall state, name, description): the walls round those floors
	// Working parts (buried_works.dm).
	var/list/water = null // letter = share of the height under water (1: to the ceiling)
	var/water_desc = "Cold, still water. It can be pumped out or bailed."
	var/list/bad_air = null // letter = "blackdamp" or "firedamp"
	var/list/works = null // key of a thing to work = list(seconds, what is seen, letters it dries or airs and keys it opens or lights...)

/// Returns the letter at cell x, y, or "." outside the plan.
/datum/buried_plan/proc/letter(x, y)
	if (y < 0 || y >= rows.len || x < 0)
		return "."
	var/row = rows[y + 1]
	return x < length(row) ? copytext(row, x + 1, x + 2) : "."

/// Returns the width of the plan in tiles.
/datum/buried_plan/proc/width()
	return length(rows[1])

/// Returns the type, name, description, icon, icon state, density, tint, top state and, if it changes, the state it has afterwards, of the furnishing called key.
/datum/buried_plan/proc/thing(key)
	return null

/// Returns what the find called key gives site's opener, as list(list(type, amount or metal), ...).
/datum/buried_plan/proc/finds(key)
	return list()

/// Returns the name of the person this site belonged to, for its inscriptions.
/datum/buried_plan/proc/owner_name()
	return "someone long forgotten"

/// Returns the turf of plan P's cell x, y with its steps on X, turned over left to right when flip.
/proc/buried_cell_turf(datum/buried_plan/P, turf/X, x, y, flip)
	return locate(X.x + (x - P.entry_x) * (flip ? -1 : 1), X.y + P.entry_y - y, X.z)

//////// Where a site can go ////////

/// Returns why P cannot be laid on storey under X, or null: the rock must be untouched over its whole box and a tile round it.
/proc/buried_site_problem(datum/buried_plan/P, turf/X, storey, flip)
	for (var/y in -1 to P.rows.len)
		for (var/x in -1 to P.width())
			var/turf/T = buried_cell_turf(P, X, x, y, flip)
			if (!T)
				return "The land ends there."
			if (rock_dug(T, storey) || rock_face_here(T, storey))
				return "The rock there has been dug."
			var/why = rock_storey_dig_refusal(T, storey)
			if (why)
				return why
	return null

/// Returns list(storey, flip) for the shallowest way P fits under X, or null.
/proc/buried_site_fit(datum/buried_plan/P, turf/X)
	if (!P || !X)
		return null
	var/list/ways = list()
	for (var/flip in list(FALSE, TRUE))
		if (buried_ground_clear(P, X, flip))
			ways += flip
	for (var/storey = ROCK_STOREY_TOP, storey >= BURIED_STOREY_DEEPEST, storey--)
		for (var/flip in ways)
			if (!buried_site_problem(P, X, storey, flip))
				return list(storey, flip)
	return null

// What spoils every storey of a tile, so most spots are ruled out in one pass.
/// TRUE when no wall, water or lava lies on the land over P's box under X.
/proc/buried_ground_clear(datum/buried_plan/P, turf/X, flip)
	var/turf/one = buried_cell_turf(P, X, -1, -1, flip)
	var/turf/two = buried_cell_turf(P, X, P.width(), P.rows.len, flip)
	if (!one || !two)
		return FALSE
	for (var/turf/T in block(one, two))
		if (T.opacity || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava))
			return FALSE
	return TRUE

/// Returns the open site whose box holds storey of T, or null.
/proc/buried_site_at(turf/T, storey)
	if (!buried_sites || !T)
		return null
	for (var/obj/structure/loft_stairs/buried/S in buried_sites)
		if (S.storey == storey && S.z == T.z && T.x >= S.min_x && T.x <= S.max_x && T.y >= S.min_y && T.y <= S.max_y)
			return S
	return null

// What the wilds put there themselves, which says nothing about people living near.
/// TRUE when S is part of the wild land.
/proc/buried_wild(obj/structure/S)
	return istype(S, /obj/structure/wild) || istype(S, /obj/structure/sink/puddle) || istype(S, /obj/structure/loft) || istype(S, /obj/structure/rock_face)

// Towns are read straight from the saved marks (faction towns), so a land
// without any costs nothing. Unmarked settlements show by their roofs, and by
// anything built close by.
/// Returns how many tiles T lies from the nearest marked town, roof or built thing, at most cap.
/proc/buried_settlement_distance(turf/T, cap = BURIED_FAR)
	. = cap
	if (!T)
		return 0
	var/list/state = map ? map.faction_recruitment : null
	var/list/towns = islist(state) ? state["towns"] : null
	if (islist(towns))
		for (var/faction in towns)
			for (var/list/town in towns[faction])
				for (var/list/place in town["places"])
					if (place["z"] != T.z)
						continue
					. = min(., max(place["x1"] - T.x, T.x - place["x2"], place["y1"] - T.y, T.y - place["y2"], 0))
	for (var/image/roof in roofs_list)
		var/turf/at = get_turf(roof.loc)
		if (at && at.z == T.z)
			. = min(., max(abs(at.x - T.x), abs(at.y - T.y)))
	if (. <= 1)
		return
	for (var/turf/N in range(min(., BURIED_BUILT_LOOK), T))
		if (get_dist(N, T) < . && buried_built_on(N))
			. = get_dist(N, T)

/// TRUE when someone built or ploughed on the ground at T.
/proc/buried_built_on(turf/T)
	if (istype(T, /turf/floor/dirt/ploughed) || (locate(/obj/covers) in T) || (locate(/obj/roof) in T))
		return TRUE
	for (var/obj/structure/S in T) // any storey
		if (S.anchored && !buried_wild(S))
			return TRUE
	return FALSE

/// Returns open ground of this land under which P fits, as far from towns and buildings as can be found, or null.
/proc/buried_site_pick(datum/buried_plan/P)
	var/z = underground_surface_z()
	var/margin = max(P.width(), P.rows.len) + 2
	if (!P || world.maxx <= margin * 2 || world.maxy <= margin * 2)
		return null
	var/turf/best = null
	var/best_score = -1
	var/found = 0
	for (var/i = 1 to BURIED_PICK_TRIES)
		var/turf/T = locate(rand(margin, world.maxx - margin), rand(margin, world.maxy - margin), z)
		if (!T || ruin_map_site_problem(T))
			continue
		var/area/A = get_area(T)
		if (!A || A.location != AREA_OUTSIDE || istype(A, /area/caribbean/no_mans_land))
			continue
		if (!buried_site_fit(P, T))
			continue
		var/away = buried_settlement_distance(T)
		var/fits = !P.climates || (A.climate in P.climates)
		if (away >= BURIED_FAR && fits)
			return T
		// Distance from people counts first; the right climate only settles near ties.
		var/score = away + (fits ? 5 : 0)
		if (score > best_score)
			best = T
			best_score = score
		if (++found >= BURIED_PICK_WANTED)
			break
	return best

//////// The steps: the site itself ////////

/obj/structure/loft_stairs/buried
	name = "old stone steps"
	desc = "A long flight of worn steps going down into the dark. The roof over them is cracked right across."
	icon = 'icons/obj/stairs.dmi'
	icon_state = "sandstone_stairs"
	dir = NORTH
	storey = ROCK_STOREY_TOP
	from_storey = 0
	no_floor_text = "They are blocked with fallen stone."
	// Kept in a save: with these the whole site is laid again after a load.
	var/plan_id = "tomb"
	var/flip = FALSE
	var/owner = "" // whose place it was
	var/list/done = null // cells opened, sprung or emptied: "x,y" = TRUE
	var/entered = FALSE
	var/empty_minutes = 0
	var/open_minutes = 0
	// Worked out as it is laid.
	var/tmp/list/pieces = null
	var/tmp/laid = 0
	var/tmp/min_x = 0
	var/tmp/max_x = 0
	var/tmp/min_y = 0
	var/tmp/max_y = 0
	var/tmp/closing = FALSE

/obj/structure/loft_stairs/buried/persistence_runtime_var(key)
	return key == "pieces" || key == "laid" || key == "min_x" || key == "max_x" || key == "min_y" || key == "max_y" || key == "closing" || ..()

/obj/structure/loft_stairs/buried/ex_act(severity)
	return

/obj/structure/loft_stairs/buried/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("Once everyone has been out for [BURIED_EMPTY_MINUTES] minutes the roof settles and the hole fills in. Anything left down there by explorers is found beside the steps."))

/obj/structure/loft_stairs/buried/climb_refusal(mob/living/human/H)
	return closing || !laid ? "The steps are choked with falling earth." : null

/// Returns the key of cell x, y in done.
/proc/buried_cell_key(x, y)
	return "[x],[y]"

/// TRUE when cell x, y has been opened, sprung or emptied.
/obj/structure/loft_stairs/buried/proc/cell_done(x, y)
	return !!(done && done[buried_cell_key(x, y)])

/// Notes that cell x, y has been opened, sprung or emptied.
/obj/structure/loft_stairs/buried/proc/cell_mark(x, y)
	if (!done)
		done = list()
	done[buried_cell_key(x, y)] = TRUE

/// Digs the steps of a site of plan id on X. Returns them, or null when the rock there has no room for it.
/proc/buried_site_open(turf/X, id)
	var/datum/buried_plan/P = buried_plan(id)
	var/list/fit = buried_site_fit(P, X)
	if (!fit)
		return null
	var/obj/structure/loft_stairs/buried/S = new(X)
	S.plan_id = id
	S.storey = fit[1]
	S.flip = fit[2]
	S.owner = P.owner_name()
	S.lay()
	return S

/// Lays the whole site under the steps. Returns the pieces laid.
/obj/structure/loft_stairs/buried/proc/lay()
	var/datum/buried_plan/P = buried_plan(plan_id)
	var/turf/X = get_turf(src)
	if (!P || !X || laid)
		return 0
	dir = NORTH
	name = P.steps_name
	desc = P.steps_desc
	icon = P.steps_icon
	icon_state = P.steps_state
	pieces = list()
	var/turf/one = buried_cell_turf(P, X, -1, -1, flip)
	var/turf/two = buried_cell_turf(P, X, P.width(), P.rows.len, flip)
	min_x = min(one.x, two.x)
	max_x = max(one.x, two.x)
	min_y = min(one.y, two.y)
	max_y = max(one.y, two.y)
	LAZYDISTINCTADD(buried_sites, src)
	for (var/y in 0 to P.rows.len - 1)
		for (var/x in 0 to P.width() - 1)
			lay_cell(P, X, x, y)
	for (var/list/entry in P.things)
		lay_thing(P, X, entry[1], entry[2], entry[3])
	lay_water_and_air(P, X)
	for (var/turf/T in block(locate(min_x, min_y, z), locate(max_x, max_y, z)))
		rock_sight_bump(T)
	laid = pieces.len
	buried_sites_tick_start()
	return laid

/// Lays the floor or wall of cell x, y, if it has one.
/obj/structure/loft_stairs/buried/proc/lay_cell(datum/buried_plan/P, turf/X, x, y)
	var/turf/T = buried_cell_turf(P, X, x, y, flip)
	var/letter = P.letter(x, y)
	var/steps = x == P.entry_x && y == P.entry_y
	if (letter != "." && !steps)
		var/block = P.blocks[letter]
		if (block && !cell_done(x, y))
			lay_wall(P, T, x, y, block)
		else
			lay_floor(P, T, letter)
		return
	// Rock beside a floor is a wall; the rest is left as it is.
	var/dressed = FALSE
	var/beside = FALSE
	for (var/dy in -1 to 1)
		for (var/dx in -1 to 1)
			var/near = P.letter(x + dx, y + dy)
			if (near == ".")
				continue
			beside = TRUE
			if (!(near in P.rough))
				dressed = TRUE
	if (steps)
		lay_wall(P, T, x, y, /obj/structure/rock_face/buried/steps)
	else if (beside)
		lay_wall(P, T, x, y, dressed ? /obj/structure/rock_face/buried : /obj/structure/rock_face/buried/rough)

/obj/structure/loft_stairs/buried/proc/lay_floor(datum/buried_plan/P, turf/T, letter)
	var/list/look = P.floors[letter]
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (F)
		qdel(F)
	var/obj/structure/loft/cellar/rock/buried/R = new(T)
	R.icon_state = look[1]
	R.name = look[2]
	R.desc = look[3]
	SET_WEAK_ON(R, in_site, src)
	R.leave_text = P.steps_leave
	R.rock_floor_on(storey)
	pieces += R
	return R

/obj/structure/loft_stairs/buried/proc/lay_wall(datum/buried_plan/P, turf/T, x, y, path)
	// A gallery dug beside the site may have left a natural face here.
	var/obj/structure/rock_face/F = rock_face_at(T, storey)
	if (F)
		qdel(F)
	var/obj/structure/rock_face/buried/W = new path(T)
	SET_WEAK_ON(W, in_site, src)
	W.cell_x = x
	W.cell_y = y
	W.storey_fitting_put(storey)
	W.wall_look(P)
	pieces += W
	return W

/obj/structure/loft_stairs/buried/proc/lay_thing(datum/buried_plan/P, turf/X, x, y, key)
	var/list/look = P.thing(key)
	var/turf/T = buried_cell_turf(P, X, x, y, flip)
	var/path = look[1]
	var/obj/structure/buried_piece/B = new path(T)
	SET_WEAK_ON(B, in_site, src)
	B.cell_x = x
	B.cell_y = y
	B.piece = key
	B.name = look[2]
	B.desc = replacetext(look[3], "%OWNER%", owner)
	B.icon = look[4]
	B.icon_state = look[5]
	B.density = look[6]
	B.color = look[7]
	if (look.len > 8)
		B.after_state = look[9]
	B.storey_fitting_put(storey)
	if (look[8])
		var/image/top = image(look[4], look[8])
		top.pixel_y = 32
		top.layer = B.layer + 0.01
		B.overlays += top
	pieces += B
	if (cell_done(x, y))
		B.was_done()
	B.piece_ready()
	return B

/// Opens the shut cell of wall piece W: its floor is laid where it stood.
/obj/structure/loft_stairs/buried/proc/open_wall(obj/structure/rock_face/buried/W)
	var/datum/buried_plan/P = buried_plan(plan_id)
	var/turf/T = get_turf(W)
	cell_mark(W.cell_x, W.cell_y)
	pieces -= W
	qdel(W)
	lay_floor(P, T, P.letter(W.cell_x, W.cell_y))
	laid = pieces.len
	rock_sight_bump(T)

//////// Who is down there ////////

/// Returns every mob standing on the site's storey.
/obj/structure/loft_stairs/buried/proc/people()
	. = list()
	for (var/turf/T in block(locate(min_x, min_y, z), locate(max_x, max_y, z)))
		for (var/mob/M in T) // any storey
			if (storey_of(M) == storey)
				. += M

/// TRUE when M is someone awake and exploring, for whom the site stays open.
/obj/structure/loft_stairs/buried/proc/explorer(mob/living/human/M)
	return istype(M) && M.stat != DEAD && loft_walker_driven(M)

/proc/buried_sites_tick_start()
	if (buried_sites_ticking || !length(buried_sites))
		return
	buried_sites_ticking = TRUE
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(buried_sites_minute)), 1 MINUTES)

/// Once a minute while a site is open: closes those whose visit is over.
/proc/buried_sites_minute()
	buried_sites_ticking = FALSE
	if (!length(buried_sites))
		buried_sites = null
		return
	for (var/obj/structure/loft_stairs/buried/S in buried_sites.Copy())
		S.minute()
	buried_sites_tick_start()

/// Counts a minute of this site and closes it when its time is up.
/obj/structure/loft_stairs/buried/proc/minute()
	if (closing || !laid)
		return
	var/list/below = people()
	var/exploring = 0
	for (var/mob/M in below)
		if (explorer(M))
			exploring++
			entered = TRUE
	open_minutes++
	note_dry_water()
	empty_minutes = exploring ? 0 : empty_minutes + 1
	if (entered && empty_minutes >= BURIED_EMPTY_MINUTES)
		close("its explorers left")
		return
	var/left = BURIED_OPEN_MINUTES - open_minutes
	if (left <= 0)
		close("it stood open too long")
		return
	if (left == 10 || left == 5 || left == 1)
		for (var/mob/M in below)
			to_chat(M, SPAN_DANGER("Grit pours from the ceiling. The roof will come down in about [left] minute\s: get out."))

//////// Taking it away ////////

/// Returns the ground beside the steps where the people and things from below come up.
/obj/structure/loft_stairs/buried/proc/surface_turf()
	var/turf/X = get_turf(src)
	for (var/turf/T in orange(1, X))
		if (!T.density && !istype(T, /turf/floor/beach/water) && !(locate(/obj/covers) in T))
			var/blocked = FALSE
			for (var/obj/O in storey_contents_at(T, 0))
				if (O.density)
					blocked = TRUE
					break
			if (!blocked)
				return T
	return X

/// Brings mob M up from the site to the ground at up.
/obj/structure/loft_stairs/buried/proc/bring_up_mob(mob/M, turf/up)
	if (ishuman(M))
		var/mob/living/human/H = M
		H.loft_leave(null, "moved")
	else if (istype(M, /mob/living/simple_animal))
		var/mob/living/simple_animal/A = M
		A.npc_loft_leave(null)
	M.loft_floor = null
	M.forceMove(up)
	to_chat(M, SPAN_DANGER("The roof is coming down! You scramble up the steps into the open as the place falls in behind you."))

/// Brings thing A up from the site to the ground at up. Returns FALSE for marks and effects, which are not worth bringing.
/obj/structure/loft_stairs/buried/proc/bring_up_thing(atom/movable/A, turf/up)
	if (istype(A, /obj/item))
		var/obj/item/I = A
		I.loft_item_lift()
		I.forceMove(up)
		return TRUE
	if (istype(A, /obj/structure) || istype(A, /obj/machinery))
		var/obj/S = A
		S.storey_fitting_put(0)
		S.forceMove(up)
		return TRUE
	return FALSE

/// Takes the whole site away and puts the rock back as it was. Never sleeps. Returns what was left behind (none, unless something is wrong).
/obj/structure/loft_stairs/buried/proc/close(why)
	if (closing)
		return 0
	closing = TRUE
	var/turf/X = get_turf(src)
	if (!X || !pieces)
		LAZYREMOVE(buried_sites, src)
		return 0
	var/turf/up = surface_turf()
	var/list/area = block(locate(min_x, min_y, z), locate(max_x, max_y, z))
	var/people = 0
	for (var/mob/M in people())
		bring_up_mob(M, up)
		people++
	var/list/own = list()
	for (var/atom/movable/A in pieces)
		own[A] = TRUE
	var/things = 0
	for (var/turf/T in area)
		for (var/atom/movable/A in T) // any storey
			// Natural rock stays: a gallery dug up to the site's edge made it.
			if (A == src || own[A] || QDELETED(A) || A.type == /obj/structure/rock_face || storey_of(A) != storey)
				continue
			if (bring_up_thing(A, up))
				things++
			else
				qdel(A)
	var/removed = 0
	for (var/atom/movable/A in pieces)
		if (!QDELETED(A))
			removed++
			qdel(A)
	pieces = null
	LAZYREMOVE(buried_sites, src)
	// A gallery someone dug up to the site's edge gets its natural rock back.
	for (var/turf/T in area)
		for (var/turf/N in orange(1, T))
			if ((N.x < min_x || N.x > max_x || N.y < min_y || N.y > max_y) && rock_dug(N, storey))
				rock_face_make(T, storey)
				break
		rock_sight_bump(T)
	var/list/left = buried_site_residue(area, storey)
	log_game("Buried site at [X.x],[X.y],[X.z] storey [storey] closed: [why]. Pieces laid [laid], removed [removed], left [left.len]. Brought up [people] people and [things] things.")
	if (left.len)
		for (var/atom/movable/A in left)
			qdel(A)
		message_admins("The buried site at [X.x],[X.y],[X.z] left [left.len] things in the rock when it closed. They were deleted.")
	X.visible_message(SPAN_WARNING("The ground shudders. The old steps drop away and the hole fills in."))
	if (!QDELETED(src))
		qdel(src)
	return left.len

// Steps gone any other way (deleted, blown away, their tile replaced) take the site with them.
/obj/structure/loft_stairs/buried/Destroy()
	if (!closing && laid)
		close("its steps were removed")
	LAZYREMOVE(buried_sites, src)
	return ..()

/// Returns everything on storey over the turfs in area but natural rock faces beside a dug gallery: after a site has closed, none.
/proc/buried_site_residue(list/area, storey)
	. = list()
	for (var/turf/T in area)
		for (var/atom/movable/A in T) // any storey
			if (QDELETED(A) || storey_of(A) != storey)
				continue
			if (A.type == /obj/structure/rock_face)
				var/beside = FALSE
				for (var/turf/N in orange(1, T))
					if (rock_dug(N, storey))
						beside = TRUE
						break
				if (beside)
					continue
			. += A

//////// After a load ////////

/obj/structure/loft_stairs/buried/after_load()
	..()
	LAZYDISTINCTADD(buried_sites, src)

/// After the world loads: lays every saved site again and puts the people saved in it back on their storey.
/proc/buried_sites_restore()
	. = 0
	for (var/obj/structure/loft_stairs/buried/S in buried_sites)
		if (QDELETED(S) || S.laid)
			continue
		// A plan the game no longer has: only the steps came back, so only they go.
		if (!S.lay())
			qdel(S)
			continue
		.++
		for (var/turf/T in block(locate(S.min_x, S.min_y, S.z), locate(S.max_x, S.max_y, S.z)))
			for (var/mob/living/human/H in T) // any storey
				if (H.loft_wake_missed == S.storey)
					H.loft_wake_missed = 0
					H.loft_wake_on(S.storey)

//////// Pieces: none of them is ever saved ////////

/obj/structure/loft/cellar/rock/buried
	name = "stone floor"
	desc = "Flagstones laid long ago."
	color = null
	should_save = FALSE
	room_for_fittings = FALSE
	label_text = "In a buried place - take the steps to climb out"
	climb_text = "You go down the old steps, a long way, into the dark."
	leave_text = "You climb the old steps back into the open."
	edge_text = "Dressed stone, set too tight to get a hand behind."
	var/tmp/obj/structure/loft_stairs/buried/in_site = null
	var/tmp/obj/structure/buried_piece/trap/trap = null

/obj/structure/loft/cellar/rock/buried/persistence_runtime_var(key)
	return key == "in_site" || key == "trap" || ..()

/obj/structure/loft/cellar/rock/buried/ex_act(severity)
	return

/obj/structure/loft/cellar/rock/buried/storey_stepped(mob/living/human/H)
	..()
	if (in_site && in_site.explorer(H))
		in_site.entered = TRUE
		in_site.empty_minutes = 0
	if (trap && ishuman(H))
		trap.stepped_on(H)

/obj/structure/loft/cellar/rock/buried/Destroy()
	SET_WEAK(in_site, null)
	SET_WEAK(trap, null)
	return ..()

/obj/structure/rock_face/buried
	name = "stone wall"
	natural = FALSE
	var/tmp/obj/structure/loft_stairs/buried/in_site = null
	var/tmp/cell_x = 0
	var/tmp/cell_y = 0

/obj/structure/rock_face/buried/persistence_runtime_var(key)
	return key == "in_site" || key == "cell_x" || key == "cell_y" || ..()

/obj/structure/rock_face/buried/rock_face_kept_update()
	should_save = FALSE

/obj/structure/rock_face/buried/rock_face_look()
	return

/obj/structure/rock_face/buried/Destroy()
	SET_WEAK(in_site, null)
	return ..()

/// Gives this wall its look from plan P, joined to the walls round it.
/obj/structure/rock_face/buried/proc/wall_look(datum/buried_plan/P)
	var/list/look = P.wall_look_at(cell_x, cell_y)
	name = look[2]
	desc = look[3]
	icon_state = "[look[1]][wall_joins(P)]"

/// Returns the number of the wall picture that joins the walls round this one: 1 north, 2 south, 4 east, 8 west.
/obj/structure/rock_face/buried/proc/wall_joins(datum/buried_plan/P)
	. = 0
	var/list/ways = list("1" = list(0, -1), "2" = list(0, 1), "4" = list(1, 0), "8" = list(-1, 0))
	for (var/bit in ways)
		var/list/step = ways[bit]
		if (P.wall_at(cell_x + step[1] * (step[1] && in_site.flip ? -1 : 1), cell_y + step[2]))
			. += text2num(bit)

/// Returns the state, name and description of the wall at cell x, y: that of the first floor beside it with walls of its own, or the plan's.
/datum/buried_plan/proc/wall_look_at(x, y)
	if (other_walls)
		for (var/dy in list(0, 1, -1))
			for (var/dx in list(0, 1, -1))
				var/list/look = other_walls[letter(x + dx, y + dy)]
				if (look)
					return look
	return list(wall_state, wall_name, wall_desc)

/// TRUE when cell x, y is a wall: rock beside a floor.
/datum/buried_plan/proc/wall_at(x, y)
	if (letter(x, y) != "." || (x == entry_x && y == entry_y))
		return x == entry_x && y == entry_y
	for (var/dy in -1 to 1)
		for (var/dx in -1 to 1)
			if (letter(x + dx, y + dy) != ".")
				return TRUE
	return FALSE

/obj/structure/rock_face/buried/attackby(obj/item/W, mob/user)
	if (is_tool(W, TOOL_PICKAXE) || is_tool(W, TOOL_SHOVEL))
		to_chat(user, SPAN_WARNING("\The [src] holds the roof up. Breaking it would bring everything down on you."))
		return TRUE
	return attack_hand(user)

/// Feels along the wall for anything loose.
/obj/structure/rock_face/buried/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user) || mining)
		return
	mining = TRUE
	to_chat(user, SPAN_NOTICE("You run your hands over \the [src]..."))
	if (do_after(user, 25, src) && !QDELETED(src) && in_site)
		wall_searched(user)
	mining = FALSE

/obj/structure/rock_face/buried/proc/wall_searched(mob/living/human/user)
	to_chat(user, SPAN_NOTICE("The stones are cold and set fast."))

// The robbers' tunnel: bare earth and rock.
/obj/structure/rock_face/buried/rough/wall_look(datum/buried_plan/P)
	name = "rough rock"
	desc = "Rock hacked away in a hurry. Loose stones hang over your head."

// The foot of the steps, seen from below.
/obj/structure/rock_face/buried/steps/wall_look(datum/buried_plan/P)
	name = P.steps_name
	desc = "The way up to the open air."
	icon = P.steps_icon
	icon_state = P.steps_state
	dir = NORTH

/obj/structure/rock_face/buried/steps/attackby(obj/item/W, mob/user)
	return attack_hand(user)

/obj/structure/rock_face/buried/steps/attack_hand(mob/living/human/user)
	if (!istype(user) || !in_site || !Adjacent(user))
		return
	if (get_turf(user) != in_site.top_turf())
		to_chat(user, SPAN_NOTICE("Stand at the foot of \the [src] to climb."))
		return
	if (user.buckled || !user.canmove)
		to_chat(user, SPAN_WARNING("You can't climb right now."))
		return
	user.loft_descend(in_site)

// Shut until someone finds it. It looks like the wall it stands in.
/obj/structure/rock_face/buried/hidden/wall_searched(mob/living/human/user)
	user.visible_message(SPAN_NOTICE("[user] leans on the wall and a block of it grinds back into the dark!"), SPAN_NOTICE("Cold air blows through a crack no wider than a hair. You lean on the block and it grinds back into the dark!"))
	playsound(get_turf(src), 'sound/effects/rocksfalling.ogg', 50, TRUE)
	log_game("[key_name(user)] found the hidden way of the buried site at [in_site.x],[in_site.y],[in_site.z].")
	in_site.open_wall(src)

// Fallen stone, or a way walled up: cleared by hand, quicker with a tool.
/obj/structure/rock_face/buried/blocked
	name = "fallen stone"
	desc = "The roof came down here long ago. It can be dug clear by hand, or faster with a shovel or a pickaxe."
	icon = 'icons/obj/structures.dmi'
	icon_state = "debris1"
	var/tmp/clear_time = 200

/obj/structure/rock_face/buried/blocked/wall_look(datum/buried_plan/P)
	icon_state = pick("debris1", "debris2", "debris4")
	color = P.rubble_tint

/obj/structure/rock_face/buried/blocked/attackby(obj/item/W, mob/user)
	if (ishuman(user))
		clear_away(user, (is_tool(W, TOOL_PICKAXE) || is_tool(W, TOOL_SHOVEL) || is_tool(W, TOOL_CROWBAR)) ? 0.4 : 1)
	return TRUE

/obj/structure/rock_face/buried/blocked/attack_hand(mob/living/human/user)
	if (istype(user) && Adjacent(user))
		clear_away(user, 1)

/// Clears this blockage for user, taking share of its full time.
/obj/structure/rock_face/buried/blocked/proc/clear_away(mob/living/human/user, share)
	if (mining)
		to_chat(user, SPAN_WARNING("Someone is already clearing it."))
		return
	mining = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts clearing \the [src]."), SPAN_NOTICE("You start clearing \the [src]."))
	playsound(get_turf(src), 'sound/effects/pickaxe.ogg', 60, TRUE)
	if (!do_after(user, clear_time * share, src) || QDELETED(src) || !in_site)
		mining = FALSE
		return
	to_chat(user, SPAN_NOTICE("You clear a way through."))
	in_site.open_wall(src)

/obj/structure/rock_face/buried/blocked/sealed
	name = "sealed doorway"
	desc = "A doorway bricked up with mud brick. The plaster is stamped all over with the same seal."
	icon = 'icons/obj/claystuff.dmi'
	icon_state = "cementwall_inc1"
	color = "#ffd796"
	clear_time = 300

/obj/structure/rock_face/buried/blocked/sealed/wall_look(datum/buried_plan/P)
	desc = "A doorway bricked up with mud brick. The plaster is stamped all over with one seal: [in_site.owner]."

//////// Furnishings ////////

/obj/structure/buried_piece
	name = "old thing"
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	should_save = FALSE
	var/piece = "" // its key in the plan
	var/after_state = null // its picture once opened, lit or worked
	var/tmp/obj/structure/loft_stairs/buried/in_site = null
	var/tmp/cell_x = 0
	var/tmp/cell_y = 0
	var/tmp/busy = FALSE

/obj/structure/buried_piece/persistence_runtime_var(key)
	return key == "in_site" || key == "cell_x" || key == "cell_y" || key == "busy" || ..()

/obj/structure/buried_piece/ex_act(severity)
	return

/obj/structure/buried_piece/Destroy()
	SET_WEAK(in_site, null)
	return ..()

/obj/structure/buried_piece/attackby(obj/item/W, mob/user)
	return attack_hand(user)

/obj/structure/buried_piece/attack_hand(mob/user)
	return

/// Shows this piece as it is after it was opened, sprung or emptied.
/obj/structure/buried_piece/proc/was_done()
	return

/// Called once the piece is in its place on its storey.
/obj/structure/buried_piece/proc/piece_ready()
	return

// Something to open or pick up. What is in it is made when it is opened, so
// nothing unopened exists to be left behind.
/obj/structure/buried_piece/find
	var/open_time = 40
	var/open_state = null // null: it is picked up whole
	var/empty_name = null

/obj/structure/buried_piece/find/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user) || busy || !in_site || in_site.closing)
		return
	if (in_site.cell_done(cell_x, cell_y))
		to_chat(user, SPAN_NOTICE("It has been emptied."))
		return
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] reaches for \the [src]."), SPAN_NOTICE(open_state ? "You work \the [src] open..." : "You lift \the [src] with care..."))
	var/ok = do_after(user, open_time, src)
	busy = FALSE
	if (!ok || QDELETED(src) || !in_site || in_site.closing || in_site.cell_done(cell_x, cell_y))
		return
	in_site.cell_mark(cell_x, cell_y)
	var/list/found = give_finds(get_turf(user), storey_of(user))
	log_game("[key_name(user)] took [english_list(found)] from the buried site at [in_site.x],[in_site.y],[in_site.z].")
	to_chat(user, SPAN_GREEN_BOLD("You find [english_list(found)]!"))
	was_done()

/// Makes what this find holds on storey at T. Returns their names.
/obj/structure/buried_piece/find/proc/give_finds(turf/T, on_storey)
	. = list()
	var/datum/buried_plan/P = buried_plan(in_site.plan_id)
	for (var/list/lot in P.finds(piece))
		var/path = lot[1]
		var/obj/item/I
		if (path == "book")
			I = buried_book(T, lot[2], lot[3], lot[4])
			I.loft_item_put_up(on_storey)
			. += "\a [I]"
			continue
		if (ispath(path, /obj/item/stack))
			I = rock_storey_drop(T, on_storey, path, lot[2])
			. += "[lot[2]] [I.name]"
			continue
		I = lot.len > 1 ? new path(T, lot[2]) : new path(T)
		buried_antique(I, in_site.owner, P)
		I.loft_item_put_up(on_storey)
		. += "\a [I]"
	if (piece == P.clue)
		var/obj/item/sea_treasure_map/ruin/M = buried_clue(T, P)
		if (M)
			M.loft_item_put_up(on_storey)
			. += "\a [M]"

/obj/structure/buried_piece/find/coffin
	open_time = 80
	open_state = "sarcophagus_open"
	empty_name = "opened coffin"

/obj/structure/buried_piece/find/chest
	open_state = "log_chest"
	empty_name = "empty chest"

/obj/structure/buried_piece/find/chest/wood
	open_state = "wood_chest_opened"

// Set on the table it shares a tile with.
/obj/structure/buried_piece/find/raised
	pixel_y = 12

/obj/structure/buried_piece/find/raised/piece_ready()
	layer += 0.01

/obj/structure/buried_piece/find/was_done()
	if (!open_state)
		in_site.pieces -= src
		in_site.laid = in_site.pieces.len
		qdel(src)
		return
	icon_state = after_state || open_state
	if (empty_name)
		name = empty_name
	desc = "Opened and emptied."

/// Marks I as something owned by owner and found in a site of plan P: jewellery by its engraving, anything else by its name and description.
/proc/buried_antique(obj/item/I, owner, datum/buried_plan/P)
	if (istype(I, /obj/item/clothing/accessory/jewellery))
		var/obj/item/clothing/accessory/jewellery/J = I
		if (P.owner_marks)
			J.engraving = owner
		J.update_icon()
		return
	if (istype(I, /obj/item/clothing/head/circlet))
		var/obj/item/clothing/head/circlet/C = I
		if (P.owner_marks)
			C.engraving = owner
		C.update_icon()
		return
	I.name = "[P.age_word] [I.name]"
	// "an old watch", "some old binoculars"
	I.gender = istype(I, /obj/item/weapon/attachment/scope) ? PLURAL : NEUTER
	I.desc = "[I.desc] [P.owner_marks ? "It comes from the [P.name] of [owner]." : "It was found in \a [P.name] under the ground."]"

// Lit with any open flame. The light goes out with the piece.
/obj/structure/buried_piece/brazier
	after_state = "sandstone_brazier1"
	var/fuel = "oil" // what still burns in it
	var/reach = 4
	var/glow = "#FCDA7C"

/obj/structure/buried_piece/brazier/candles
	fuel = "wax"
	reach = 3

/// Lights it.
/obj/structure/buried_piece/brazier/proc/light_up()
	set_light(reach, 1, glow)
	icon_state = after_state

/obj/structure/buried_piece/brazier/attackby(obj/item/W, mob/user)
	if (light_range)
		to_chat(user, SPAN_NOTICE("It is burning already."))
		return TRUE
	if (!isflamesource(W))
		return ..()
	light_up()
	user.visible_message(SPAN_NOTICE("[user] lights the old [fuel] in \the [src]."), SPAN_NOTICE("You touch \the [W] to the old [fuel] and it catches."))
	return TRUE

/obj/structure/buried_piece/brazier/attack_hand(mob/user)
	if (!light_range)
		to_chat(user, SPAN_NOTICE("There is still [fuel] in it. An open flame would light it."))

// Traps are told by the floor under them when someone steps there (storey_stepped).
/obj/structure/buried_piece/trap/piece_ready()
	var/obj/structure/loft/cellar/rock/buried/R = loft_at(get_turf(src), storey_fitting)
	if (istype(R))
		SET_WEAK_ON(R, trap, src)

/obj/structure/buried_piece/trap/proc/stepped_on(mob/living/human/H)
	return

// A pit under a mat of palm leaves, or one long since open.
/obj/structure/buried_piece/trap/pit
	var/covered = TRUE
	var/deep = 14

/obj/structure/buried_piece/trap/pit/open
	covered = FALSE
	deep = 20

/obj/structure/buried_piece/trap/pit/was_done()
	covered = FALSE
	icon_state = "pit_open"
	name = "pit"
	desc = "A deep pit cut across the way. Walk, don't run, to climb down and out of it unhurt."

/obj/structure/buried_piece/trap/pit/stepped_on(mob/living/human/H)
	if (!covered && H.m_intent == "walk")
		to_chat(H, SPAN_NOTICE("You climb down into the pit and out the other side."))
		return
	if (covered)
		in_site.cell_mark(cell_x, cell_y)
		was_done()
	H.visible_message(SPAN_DANGER("[H] falls into the pit!"), SPAN_DANGER("The floor goes from under you and you fall into a pit!"))
	playsound(get_turf(src), 'sound/effects/thud.ogg', 70, TRUE)
	H.apply_damage(deep, BRUTE, pick("l_leg", "r_leg"), H.run_armor_check("l_leg", "melee"), used_weapon = "a fall")
	H.Weaken(4)

/obj/structure/buried_piece/trap/pit/attack_hand(mob/user)
	if (!covered || !ishuman(user) || !Adjacent(user))
		return
	if (!do_after(user, 15, src) || QDELETED(src) || !covered)
		return
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	to_chat(user, SPAN_NOTICE("You pull the matting aside. There is a deep pit under it."))

// A loose slab that lets stones go from the roof. A wedge under it stops it.
/obj/structure/buried_piece/trap/slab
	var/set_to_fall = TRUE
	var/safe_state = "pressure_plate_pressed"
	var/safe_name = "slab"
	var/safe_desc = "A slab that no longer moves."
	var/fall_seen = "The slab sinks under %WHO% and stones crash down from the roof!"
	var/fall_felt = "The slab sinks under your foot and stones crash down on you!"
	var/wedge_text = "A piece of wood or stone would wedge it."
	var/wedged_text = "You wedge the slab in place."
	var/touch_text = "It shifts a little under your hand, and something grates in the roof. A piece of wood or stone would wedge it."

/obj/structure/buried_piece/trap/slab/was_done()
	set_to_fall = FALSE
	icon_state = safe_state
	name = safe_name
	desc = safe_desc

/obj/structure/buried_piece/trap/slab/stepped_on(mob/living/human/H)
	if (!set_to_fall)
		return
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	playsound(get_turf(src), 'sound/effects/rocksfalling.ogg', 75, TRUE)
	H.visible_message(SPAN_DANGER(replacetext(fall_seen, "%WHO%", "[H]")), SPAN_DANGER(fall_felt))
	var/zone = pick("head", "chest")
	H.apply_damage(25, BRUTE, zone, H.run_armor_check(zone, "melee"), used_weapon = "falling stones")
	H.Weaken(3)

/obj/structure/buried_piece/trap/slab/attackby(obj/item/W, mob/user)
	if (!set_to_fall || !ishuman(user))
		return TRUE
	if (!istype(W, /obj/item/stack/material/wood) && !istype(W, /obj/item/stack/material/stone))
		to_chat(user, SPAN_NOTICE(wedge_text))
		return TRUE
	var/obj/item/stack/S = W
	if (!do_after(user, 40, src) || QDELETED(src) || !set_to_fall || !S.use(1))
		return TRUE
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	to_chat(user, SPAN_NOTICE(wedged_text))
	return TRUE

/obj/structure/buried_piece/trap/slab/attack_hand(mob/user)
	if (set_to_fall)
		to_chat(user, SPAN_WARNING(touch_text))

#undef BURIED_EMPTY_MINUTES
#undef BURIED_OPEN_MINUTES
#undef BURIED_STOREY_DEEPEST
#undef BURIED_PICK_TRIES
#undef BURIED_PICK_WANTED
#undef BURIED_FAR
#undef BURIED_BUILT_LOOK
#undef BURIED_CLIMATE_SAMPLES
