// ============================================================
// Driving a carriage over a shared map edge (docs/americas-regions.md)
// ------------------------------------------------------------
// A carriage whose team has reached the border of a land that carries on
// (region_edge.dm) cannot step further; its driver is asked instead. On a
// yes the driver gets down and leaves as an ordinary region traveller, and
// the carriage goes in their payload as a record: its type and condition, the
// team in harness (kind, name, health) and the crates on its seats with what
// is shut inside them. The far side builds it a few tiles in, facing inland,
// team harnessed and crates loaded, and the driver climbs back up.
//
// Packing is all or nothing, like a ship (naval/ship_crossing.dm): passengers
// get down and walk, and anything aboard that cannot be rebuilt exactly (a
// barrel, a wild or laden animal, a hitched cart) is named and keeps the
// carriage on this side. The carriage is taken off the ground the moment it
// is recorded, so nothing aboard can change afterwards: it is held inside the
// gate, and a driver who could not leave gets the very same carriage back
// where it stood. It is deleted only once the driver has gone.
//
// An optional fifth record field (an associative list; older four-field
// records still load) carries the carriage's crossing id, name, papers
// (crew register) and pace, each draft animal's kept state (hunger, breed
// traits) and each crate's name and lock. The id lets a replayed departure
// remove exactly the carriage that left. The driver arrives holding the reins
// and the team keeps the pace it had, as far as it can pull.
// ============================================================

#define REGION_EDGE_WAGON_ASK_COOLDOWN 300
#define REGION_EDGE_WAGON_TEAM_MAX 4
#define REGION_EDGE_WAGON_SEATS 5
#define REGION_EDGE_WAGON_CRATE_ITEMS_MAX 60
#define REGION_EDGE_WAGON_PAPERS_MAX 20000
#define REGION_EDGE_WAGON_CORNER_REACH 24

// Carriages with a crossing id, filled on demand (no eager global init).
var/global/list/region_edge_wagons

// Saved scalar, carried in the wagon record's extras. Not a runtime ref.
/obj/structure/vehicle/carriage/var/region_crossing_id = null

/// Returns this carriage's region crossing id, creating it if needed.
/obj/structure/vehicle/carriage/proc/ensure_region_crossing_id()
	if (!region_edge_wagons)
		region_edge_wagons = list()
	region_edge_wagons |= src
	if (!region_edge_bike_id_valid(region_crossing_id))
		region_crossing_id = md5("carriage|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return region_crossing_id

// Animal vars kept across a crossing when the animal has them (horse breeding,
// livestock lines, hunger). Scalars only. A proc, not a global list.
/proc/region_edge_wagon_animal_vars()
	return list("simplehunger", "gender", "female", "horse_speed", "stamina", "foal", "grown_at", "foal_due", "sire_type", "shod", "shoe_wear", "adult_state", "stock_productivity", "stock_constitution", "stock_generation", "stock_sire_productivity", "stock_sire_constitution", "stock_sire_generation", "stock_dam_productivity", "stock_sire_seen")

/proc/region_edge_wagon_safe_text(t, maxlen = 64)
	return istext(t) && length(t) <= maxlen && !findtext(t, "<") && !findtext(t, "\"")

/proc/region_edge_wagon_animal_state(mob/living/simple_animal/A)
	var/list/out = list()
	for (var/key in region_edge_wagon_animal_vars())
		if (!(key in A.vars))
			continue
		var/v = A.vars[key]
		if (ispath(v))
			v = "[v]"
		if (isnull(v) || isnum(v) || region_edge_wagon_safe_text(v))
			out[key] = v
	return out

/proc/region_edge_wagon_animal_state_valid(list/S)
	if (!islist(S))
		return FALSE
	var/list/allowed = region_edge_wagon_animal_vars()
	for (var/key in S)
		if (!(key in allowed))
			return FALSE
		var/v = S[key]
		if (!(isnull(v) || isnum(v) || region_edge_wagon_safe_text(v)))
			return FALSE
		if (key == "sire_type" && istext(v) && !ispath(text2path(v), /mob/living/simple_animal))
			return FALSE
	return TRUE

/proc/region_edge_wagon_animal_apply(mob/living/simple_animal/A, list/S)
	if (!region_edge_wagon_animal_state_valid(S))
		return
	for (var/key in S)
		if (!(key in A.vars))
			continue
		var/v = S[key]
		if (key == "sire_type" && istext(v))
			v = text2path(v)
		A.vars[key] = v
	if (istype(A, /mob/living/simple_animal/horse))
		var/mob/living/simple_animal/horse/horse = A
		horse.horse_apply_age()

// A crate's name, old-style lock and fitted lock as plain fields.
/proc/region_edge_wagon_crate_state(obj/structure/closet/crate/crate)
	var/list/out = list("locked" = crate.locked ? 1 : 0, "code" = isnum(crate.custom_code) ? crate.custom_code : 0)
	if (region_edge_wagon_safe_text(crate.name, 40) && length(crate.name))
		out["name"] = crate.name
	var/datum/lock/L = crate.fitted_lock
	if (istype(L))
		var/list/lock = list("kind" = L.kind, "family" = L.family, "code" = L.code, "combo" = L.combo, "locked" = L.locked ? 1 : 0, "owner_name" = L.owner_name, "tied_by" = L.tied_by, "item_type" = L.item_type ? "[L.item_type]" : null, "hardness" = crate.lock_hardness)
		if (islist(L.known_by))
			lock["known_by"] = L.known_by.Copy()
		if (islist(L.refuses))
			lock["refuses"] = L.refuses.Copy()
		out["lock"] = lock
	return out

/proc/region_edge_wagon_crate_state_valid(list/S)
	if (!islist(S) || !isnum(S["locked"]) || !isnum(S["code"]))
		return FALSE
	if (!isnull(S["name"]) && !(region_edge_wagon_safe_text(S["name"], 40) && length(S["name"])))
		return FALSE
	var/list/L = S["lock"]
	if (isnull(L))
		return TRUE
	if (!islist(L) || !istext(L["kind"]) || !isnum(L["code"]) || !isnum(L["locked"]) || !isnum(L["hardness"]))
		return FALSE
	for (var/key in list("family", "combo", "owner_name", "tied_by", "item_type"))
		if (!isnull(L[key]) && !region_edge_wagon_safe_text(L[key]))
			return FALSE
	if (!isnull(L["item_type"]) && !ispath(text2path(L["item_type"]), /obj/item/fitted_lock))
		return FALSE
	for (var/key in list("known_by", "refuses"))
		if (isnull(L[key]))
			continue
		var/list/names = L[key]
		if (!islist(names) || names.len > 50)
			return FALSE
		for (var/n in names)
			if (!region_edge_wagon_safe_text(n))
				return FALSE
	return TRUE

/proc/region_edge_wagon_crate_apply(obj/structure/closet/crate/crate, list/S)
	if (!region_edge_wagon_crate_state_valid(S))
		return
	if (S["name"])
		crate.name = S["name"]
	crate.locked = S["locked"]
	crate.custom_code = S["code"]
	var/list/L = S["lock"]
	if (!islist(L))
		return
	var/datum/lock/lock = new
	lock.kind = L["kind"]
	lock.family = L["family"]
	lock.code = L["code"]
	lock.combo = L["combo"]
	lock.locked = !!L["locked"]
	lock.owner_name = L["owner_name"]
	lock.tied_by = L["tied_by"]
	lock.item_type = L["item_type"] ? text2path(L["item_type"]) : null
	if (islist(L["known_by"]))
		var/list/known = L["known_by"]
		lock.known_by = known.Copy()
	if (islist(L["refuses"]))
		var/list/refuses = L["refuses"]
		lock.refuses = refuses.Copy()
	crate.lock_hardness = L["hardness"]
	host_set_lock(crate, lock)

/obj/structure/region_gate/land_edge
	// The carriage this driver got down from, until it is recorded.
	var/obj/structure/vehicle/carriage/wagon = null
	// Its record once taken off the ground, with where and how it stood.
	var/list/wagon_record = null
	var/turf/wagon_from = null
	var/wagon_facing = SOUTH
	// The recorded carriage, team and crates, held here until the driver left.
	var/list/wagon_held = null
	// The pace the team had when the driver was asked.
	var/wagon_gear = 0

// Records the carriage and takes it off the ground. Null when there is none.
/obj/structure/region_gate/land_edge/proc/pack_wagon(mob/living/human/H)
	if (!wagon || QDELETED(wagon))
		return null
	var/record = region_edge_wagon_record(wagon)
	if (!islist(record))
		return null
	var/list/fields = record
	if (fields.len >= 5 && islist(fields[5]) && wagon_gear)
		var/list/extra = fields[5]
		extra["gear"] = clamp(round(wagon_gear), 0, 3)
	wagon_record = record
	wagon_from = get_turf(wagon)
	wagon_facing = wagon.facing
	// Held, not deleted: a refused or abandoned crossing gives it back intact.
	wagon.stopmovementloop()
	wagon_held = list(wagon) + wagon.team.Copy()
	for (var/atom/movable/A in wagon.seats)
		wagon_held += A
	for (var/atom/movable/A in wagon_held)
		A.forceMove(src)
	wagon = null
	return wagon_record

// The driver has gone: the held carriage leaves this side for good.
/obj/structure/region_gate/land_edge/proc/wagon_departed()
	var/obj/structure/vehicle/carriage/C = length(wagon_held) ? wagon_held[1] : null
	if (istype(C) && !QDELETED(C))
		region_edge_wagon_strip(C)
	wagon_held = null
	wagon_record = null

// A driver who stayed, or could not leave, gets the carriage back as it was.
/obj/structure/region_gate/land_edge/proc/release_wagon()
	var/obj/structure/vehicle/carriage/C = length(wagon_held) ? wagon_held[1] : null
	if (istype(C) && !QDELETED(C) && C.loc == src && wagon_from)
		for (var/atom/movable/A in wagon_held)
			if (!QDELETED(A) && A.loc == src)
				A.forceMove(wagon_from)
		C.lay_out()
		C.update_fittings()
	else if (wagon_record && wagon_from)
		region_edge_wagon_build(wagon_record, wagon_from, wagon_facing)
	wagon_held = null
	wagon_record = null
	wagon = null

// ---------------------------------------------------------------- the record

/proc/region_edge_wagon_draft_ok(path)
	return ispath(path, /mob/living/simple_animal/horse) || ispath(path, /mob/living/simple_animal/cattle)

// list(type, health, team, cargo) for a carriage nobody sits on, or a sentence
// saying what keeps it from crossing. team is a list of list(type, name,
// health); cargo a list of list(seat, crate type, list(list(kind, amount))).
/proc/region_edge_wagon_record(obj/structure/vehicle/carriage/C, mob/living/human/allowed_driver = null)
	if (!istype(C) || QDELETED(C) || !isturf(C.loc))
		return "There is no carriage to take across."
	if (C.driver && C.driver != allowed_driver)
		return "Someone else holds the reins."
	if (C.hitched_cart)
		return "Unhitch the cart behind \the [C] first; a cart crosses pulled by hand."
	var/list/team = list()
	var/list/team_state = list()
	var/list/crate_state = list()
	for (var/mob/living/simple_animal/A in C.team)
		if (QDELETED(A) || A.stat == DEAD || A.wild || A.rider || !region_edge_wagon_draft_ok(A.type))
			return "\The [A] cannot make the crossing in harness. Take it out first."
		for (var/atom/movable/M in A)
			return "\The [A] carries something. Unload it first."
		var/label = (istext(A.name) && length(A.name) <= 40 && !findtext(A.name, "<") && !findtext(A.name, "\"")) ? A.name : initial(A.name)
		team += list(list("[A.type]", label, clamp(round(A.health), 1, A.maxHealth)))
		team_state += list(region_edge_wagon_animal_state(A))
	var/list/cargo = list()
	for (var/seat = 1 to REGION_EDGE_WAGON_SEATS)
		var/atom/movable/A = C.seats[seat]
		if (!A)
			continue
		if (ismob(A))
			return "Passengers have to get down and walk across themselves."
		var/obj/structure/closet/crate/crate = A
		if (!istype(crate) || crate.opened)
			return "\The [A] cannot cross on \the [C]. Only shut crates can; unload it first."
		var/list/held = list()
		for (var/atom/movable/M in crate)
			if (region_travel_ignorable(M))
				continue
			var/list/entry = istype(M, /obj/item) ? region_travel_worn_entry(M) : null
			if (!entry)
				return "\The [crate] on \the [C] cannot cross with [M.name] in it. Take that out first."
			held += list(entry)
		if (held.len > REGION_EDGE_WAGON_CRATE_ITEMS_MAX)
			return "\The [crate] on \the [C] holds too much to cross."
		cargo += list(list(seat, "[crate.type]", held))
		crate_state += list(region_edge_wagon_crate_state(crate))
	var/list/extra = list("id" = C.ensure_region_crossing_id(), "gear" = clamp(C.gear, 0, 3), "team" = team_state, "crates" = crate_state)
	if (region_edge_wagon_safe_text(C.name, 40) && length(C.name))
		extra["name"] = C.name
	var/datum/craft_register/papers = C.craft ? C.craft.register : null
	if (papers && papers.party)
		var/text = papers.register_state()
		if (length(text) > REGION_EDGE_WAGON_PAPERS_MAX)
			return "The papers of \the [C] are too long to carry across."
		extra["papers"] = text
	var/list/upkeep = C.upkeep_record()
	if (length(upkeep))
		extra["upkeep"] = upkeep
	var/list/record = list("[C.type]", clamp(round(C.health), 1, initial(C.health)), team, cargo, extra)
	return region_edge_wagon_valid(record) ? record : "\The [C] cannot make the crossing."

/proc/region_edge_wagon_valid(list/R)
	if (!islist(R) || (R.len != 4 && R.len != 5) || !istext(R[1]) || !isnum(R[2]))
		return FALSE
	if (R.len == 5 && !region_edge_wagon_extra_valid(R[5], R[3], R[4]))
		return FALSE
	var/obj/structure/vehicle/carriage/path = text2path(R[1])
	if (!ispath(path, /obj/structure/vehicle/carriage) || R[2] < 1 || R[2] > initial(path.health) || R[2] != round(R[2]))
		return FALSE
	var/list/team = R[3]
	var/list/cargo = R[4]
	if (!islist(team) || team.len > REGION_EDGE_WAGON_TEAM_MAX || !islist(cargo) || cargo.len > REGION_EDGE_WAGON_SEATS)
		return FALSE
	var/horses = 0
	for (var/entry in team)
		var/list/M = entry
		if (!region_edge_mount_valid(M, TRUE) || !region_edge_wagon_draft_ok(text2path(M[1])))
			return FALSE
		if (ispath(text2path(M[1]), /mob/living/simple_animal/horse))
			horses++
	// One kind to a team, as the harness asks.
	if (horses && horses != team.len)
		return FALSE
	var/list/seats = list()
	for (var/entry in cargo)
		var/list/L = entry
		if (!islist(L) || L.len != 3 || !isnum(L[1]) || L[1] < 1 || L[1] > REGION_EDGE_WAGON_SEATS || L[1] != round(L[1]) || (L[1] in seats))
			return FALSE
		seats += L[1]
		if (!istext(L[2]) || !ispath(text2path(L[2]), /obj/structure/closet/crate))
			return FALSE
		var/list/held = L[3]
		if (!islist(held) || held.len > REGION_EDGE_WAGON_CRATE_ITEMS_MAX)
			return FALSE
		for (var/item in held)
			var/list/E = item
			if (!islist(E) || E.len != 2 || !region_travel_worn_valid(E[1], E[2]))
				return FALSE
	return TRUE

// The optional fifth field; every key may be missing.
/proc/region_edge_wagon_extra_valid(list/X, list/team, list/cargo)
	if (!islist(X))
		return FALSE
	if (!isnull(X["id"]) && !region_edge_bike_id_valid(X["id"]))
		return FALSE
	if (!isnull(X["name"]) && !(region_edge_wagon_safe_text(X["name"], 40) && length(X["name"])))
		return FALSE
	if (!isnull(X["papers"]) && (!istext(X["papers"]) || length(X["papers"]) > REGION_EDGE_WAGON_PAPERS_MAX))
		return FALSE
	if (!isnull(X["gear"]) && (!isnum(X["gear"]) || X["gear"] < 0 || X["gear"] > 3 || X["gear"] != round(X["gear"])))
		return FALSE
	if (!isnull(X["upkeep"]) && !upkeep_record_ok(X["upkeep"]))
		return FALSE
	var/list/T = X["team"]
	if (!isnull(T))
		if (!islist(T) || !islist(team) || T.len != team.len)
			return FALSE
		for (var/S in T)
			if (!region_edge_wagon_animal_state_valid(S))
				return FALSE
	var/list/K = X["crates"]
	if (!isnull(K))
		if (!islist(K) || !islist(cargo) || K.len != cargo.len)
			return FALSE
		for (var/S in K)
			if (!region_edge_wagon_crate_state_valid(S))
				return FALSE
	return TRUE

// Takes a recorded carriage off the ground with its team and loaded crates.
/proc/region_edge_wagon_strip(obj/structure/vehicle/carriage/C)
	var/turf/T = get_turf(C)
	for (var/atom/movable/A in C.team.Copy() + C.seats.Copy())
		if (!A)
			continue
		C.let_off(A, T)
		if (ismob(A) && !istype(A, /mob/living/simple_animal))
			continue
		for (var/atom/movable/M in A)
			qdel(M)
		qdel(A)
	qdel(C)

// Builds the recorded carriage with its corner at T, facing that way.
/proc/region_edge_wagon_build(list/R, turf/T, facing)
	if (!region_edge_wagon_valid(R) || !istype(T))
		return null
	var/path = text2path(R[1])
	var/obj/structure/vehicle/carriage/C = new path(T)
	if (facing in cardinal)
		C.facing = facing
		C.apply_shape()
	C.health = R[2]
	var/list/X = R.len >= 5 ? R[5] : list()
	C.upkeep_apply(X["upkeep"])
	if (region_edge_bike_id_valid(X["id"]))
		C.region_crossing_id = X["id"]
		C.ensure_region_crossing_id()
	if (X["name"])
		C.name = X["name"]
	if (X["papers"])
		var/datum/craft_register/papers = craft_register_restore(X["papers"])
		if (papers)
			var/datum/craft/vehicle/carriage/craft = C.carriage_craft()
			craft.register = papers
			C.register_state = X["papers"]
			if (length(papers.name))
				craft.name = papers.name
	var/list/team_state = X["team"]
	var/list/crate_state = X["crates"]
	var/index = 0
	for (var/list/M in R[3])
		index++
		var/mob/living/simple_animal/A = region_edge_mount_build(M, T, TRUE)
		if (A)
			if (islist(team_state))
				region_edge_wagon_animal_apply(A, team_state[index])
			C.hitch(A)
	index = 0
	for (var/list/L in R[4])
		index++
		var/crate_path = text2path(L[2])
		var/obj/structure/closet/crate/crate = new crate_path(T)
		// A shut crate takes in what lies on its tile; that is not its load.
		for (var/atom/movable/M in crate)
			M.forceMove(T)
		for (var/list/E in L[3])
			var/obj/item/I = region_travel_make_worn(E[1], E[2], T)
			if (I)
				I.forceMove(crate)
		crate.update_capacity(length(crate.contents))
		if (islist(crate_state))
			region_edge_wagon_crate_apply(crate, crate_state[index])
		crate.update_icon()
		C.take_seat(crate, L[1])
	C.lay_out()
	C.update_fittings()
	return C

// The corner for an arriving carriage near T: clear ground for its footprint
// and its team's lane, facing that way. Null when nowhere nearby is clear.
/proc/region_edge_wagon_corner(turf/T, facing, team_size)
	var/lane = team_size ? 4 : 0
	for (var/reach = 0 to REGION_EDGE_WAGON_CORNER_REACH)
		for (var/dx = -reach to reach)
			for (var/dy = -reach to reach)
				if (max(abs(dx), abs(dy)) != reach)
					continue
				var/turf/corner = locate(T.x + dx, T.y + dy, T.z)
				if (!corner)
					continue
				var/list/cells = carriage_cells(corner.x, corner.y, corner.z, facing, lane)
				if (!cells)
					continue
				var/clear = TRUE
				for (var/turf/cell in cells)
					if (!region_edge_ground(cell, TRUE))
						clear = FALSE
						break
					for (var/atom/movable/M in storey_contents_at(cell, 0))
						if (M.density && !istype(M, /atom/movable/lighting_overlay))
							clear = FALSE
							break
					if (!clear)
						break
				if (clear)
					return corner
	return null

// ---------------------------------------------------------------- leaving

// Called when a driven carriage cannot step off the map. TRUE when its driver
// initiated a crossing (the local step itself does not happen).
/obj/structure/vehicle/carriage/proc/region_edge_reached(m_dir)
	var/mob/living/human/H = driver
	var/list/links = region_edge_links()
	if (!istype(H) || !links || z != map.edge_crossing_z || m_dir != facing)
		return FALSE
	var/side = null
	for (var/name in links)
		if (region_edge_dir(name) == m_dir)
			side = name
	if (!side)
		return FALSE
	// Only on the land itself, and only once its lane touches the border.
	var/a = (side == "north" || side == "south") ? x : y
	var/id = region_edge_destination(side, a)
	var/list/span = id ? region_edge_span(side, id) : null
	if (!span || a < span[1] || a + 1 > span[2])
		return FALSE
	if (H.region_edge_asking || world.time < H.region_edge_asked_at + REGION_EDGE_WAGON_ASK_COOLDOWN)
		return FALSE
	if (!H.client && !agent_travel_account(H))
		return FALSE
	H.region_edge_asking = TRUE
	H.region_edge_asked_at = world.time
	H.region_edge_drive(side, src)
	return TRUE

// Crosses asynchronously, like region_edge_cross() for a walker.
/mob/living/human/proc/region_edge_drive(side, obj/structure/vehicle/carriage/C)
	set waitfor = FALSE
	var/record = region_edge_wagon_record(C, src)
	if (!islist(record))
		to_chat(src, SPAN_WARNING(record))
		region_edge_asking = FALSE
		return
	var/turf/T = get_turf(C)
	var/id = region_edge_destination(side, region_edge_along(side, T))
	if (!id)
		region_edge_asking = FALSE
		return
	var/obj/structure/region_gate/land_edge/gate = new(T)
	gate.destination = id
	gate.crossing = list(side, region_edge_fraction(side, id, T), id)
	// The reins cannot travel in a hand: the driver gets down for the crossing.
	gate.wagon_gear = C.gear
	C.stopmovementloop()
	C.let_off(src, T)
	if (!buckled && !driver_vehicle && loc == T)
		gate.wagon = C
		gate.travel(src)
	// travel() returns once they left or were refused.
	if (QDELETED(src) && gate.wagon_record)
		log_game("Region travel: a carriage ([gate.wagon_record[1]]) crossed the edge with its driver.")
		gate.wagon_departed()
	if (!QDELETED(gate))
		qdel(gate)
	if (!QDELETED(src))
		region_edge_asking = FALSE
		region_edge_asked_at = world.time

// ---------------------------------------------------------------- arriving

/proc/region_edge_wagon_arrived(mob/living/human/H, list/P, side)
	if (!islist(P["wagon"]))
		return
	var/facing = turn(region_edge_dir(side), 180)
	var/list/team = P["wagon"][3]
	var/turf/corner = region_edge_wagon_corner(get_turf(H), facing, length(team))
	var/crowded = !corner
	if (crowded)
		corner = get_turf(H)
	var/obj/structure/vehicle/carriage/C = region_edge_wagon_build(P["wagon"], corner, facing)
	if (!C)
		return
	if (crowded)
		to_chat(H, SPAN_WARNING("The ground here is crowded; \the [C] may need room cleared before the team can pull it."))
	// The driver arrives on the bench, at the pace the team had.
	if (!H.buckled && !H.driver_vehicle && C.take_reins(H))
		var/list/X = length(P["wagon"]) >= 5 ? P["wagon"][5] : null
		var/pace = (islist(X) && isnum(X["gear"])) ? min(X["gear"], carriage_top_gear(C.team_pull())) : 0
		if (pace > 0 && C.load_ratio() <= 4 /* CARRIAGE_MAX_LOAD_RATIO, carriage.dm */)
			C.gear = pace
			C.startmovementloop()
		to_chat(H, SPAN_NOTICE("You drove \the [C] across[C.gear ? " and keep going at a [carriage_gear_names[C.gear]]" : ""]."))
	else
		to_chat(H, SPAN_NOTICE("You drove \the [C] across. Free a hand and climb back up to take the reins."))

// A departure replayed after a reload: the save still holds the carriage.
/proc/region_edge_wagon_replayed(mob/living/human/H, list/P)
	if (!region_edge_wagon_valid(P["wagon"]))
		return
	var/path = text2path(P["wagon"][1])
	var/list/X = length(P["wagon"]) >= 5 ? P["wagon"][5] : null
	var/id = islist(X) ? X["id"] : null
	// Never substitute a nearby carriage for an unidentified departure.
	if (!region_edge_bike_id_valid(id))
		log_game("Region travel: skipped carriage departure cleanup; legacy record has no carriage ID.")
		return
	var/obj/structure/vehicle/carriage/match = null
	for (var/obj/structure/vehicle/carriage/C in region_edge_wagons)
		if (QDELETED(C) || C.region_crossing_id != id)
			continue
		if (match)
			log_game("Region travel: skipped carriage departure cleanup for [id]; duplicate carriage ID.")
			return
		match = C
	if (!match || match.type != path || !isturf(match.loc) || (match.driver && match.driver != H))
		log_game("Region travel: skipped carriage departure cleanup for [id]; no eligible checkpoint match.")
		return
	log_game("Region travel: replayed the crossing of the carriage [match.name] ([id]); it leaves again.")
	if (match.driver)
		match.let_off(match.driver, get_turf(match))
	region_edge_wagon_strip(match)

#undef REGION_EDGE_WAGON_ASK_COOLDOWN
#undef REGION_EDGE_WAGON_TEAM_MAX
#undef REGION_EDGE_WAGON_SEATS
#undef REGION_EDGE_WAGON_CRATE_ITEMS_MAX
#undef REGION_EDGE_WAGON_PAPERS_MAX
#undef REGION_EDGE_WAGON_CORNER_REACH
