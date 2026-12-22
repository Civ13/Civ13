// ============================================================
// Turrets and fittings on a crossing vehicle (docs/edge-crossings.md)
// ------------------------------------------------------------
// A tank or armoured car driven over a border takes its turret along whole:
// the turret's type, facing, aim and damage, the guns mounted in it with
// what they hold (a loaded shell, a belt in the machine gun) as generic
// travel records (region_travel_generic.dm), and the crew seats fitted to
// it. The far land builds a new turret of the same type, takes out whatever
// its maker fits in a new one, and mounts the carried guns and seats again.
//
// Shell racks, radios and lamps standing on the vehicle ride with the
// crates and closets aboard (vehicle_transfer.dm "structures").
// ============================================================

// Most guns mounted in one carried turret.
#define EXTRACTION_TURRET_WEAPONS 4

/// Returns TRUE for a fitting that rides a crossing vehicle whole: a shell rack, a radio or a lamp.
/proc/extraction_vehicle_fitting_path(path)
	return ispath(path, /obj/structure/shellrack) || ispath(path, /obj/structure/radio) || ispath(path, /obj/structure/lamp) || ispath(path, /obj/structure/cargo_hold)

/// Returns the turret crew seat S is fitted to, or null.
/proc/extraction_turret_of_seat(obj/S)
	if (istype(S, /obj/structure/bed/chair/gunner))
		var/obj/structure/bed/chair/gunner/G = S
		return G.turret
	if (istype(S, /obj/structure/bed/chair/loader))
		var/obj/structure/bed/chair/loader/L = S
		return L.turret
	if (istype(S, /obj/structure/bed/chair/commander))
		var/obj/structure/bed/chair/commander/K = S
		return K.turret
	return null

/// Returns the crew seats fitted to turret U.
/proc/extraction_turret_seats(obj/structure/turret/U)
	. = list()
	for (var/obj/S in list(U.gunner_seat, U.loader_seat, U.commander_seat))
		. += S

/// Returns TRUE when turret U stands on a frame of vehicle A.
/proc/extraction_turret_on(obj/structure/turret/U, obj/structure/vehicleparts/axis/A)
	if (!isturf(U.loc))
		return FALSE
	for (var/obj/structure/vehicleparts/frame/F in U.loc)
		if (F.axis == A)
			return TRUE
	return FALSE

/// Returns TRUE when seat path P is a turret crew seat.
/proc/extraction_turret_seat_role(P)
	if (ispath(P, /obj/structure/bed/chair/gunner))
		return "gunner"
	if (ispath(P, /obj/structure/bed/chair/loader))
		return "loader"
	if (ispath(P, /obj/structure/bed/chair/commander))
		return "commander"
	return null

// The record of turret U relative to origin, or the reason it cannot go.
/// Returns the crossing record of turret U, or text saying why it cannot travel.
/proc/extraction_turret_entry(obj/structure/turret/U, turf/origin, list/crew)
	if (U.is_firing)
		return "it is firing"
	if (length(U.weapons) > EXTRACTION_TURRET_WEAPONS)
		return "it carries too many guns"
	for (var/atom/movable/child in U.contents)
		if (!extraction_light_drawing(child) && !(child in U.weapons))
			return "something loose is inside it"
	var/list/weapons = list()
	for (var/atom/movable/W in U.weapons)
		if (W.loc != U)
			return "\the [W] is not mounted in it"
		var/entry = sea_crossing_cargo_entry(W)
		if (!islist(entry))
			return "\the [W]: [entry]"
		weapons += list(entry)
	var/list/seats = list()
	for (var/obj/structure/bed/chair/S in extraction_turret_seats(U))
		if (get_turf(S) != get_turf(U))
			return "\the [S] has come away from it"
		if (S.buckled_mob && !(S.buckled_mob in crew))
			return "[S.buckled_mob] is sitting in \the [S]"
		seats += list(list("[S.type]", S.anchored ? 1 : 0))
	var/turf/T = get_turf(U)
	return list("type" = "[U.type]", "dx" = T.x - origin.x, "dy" = T.y - origin.y, "dir" = U.dir,
		"azimuth" = U.azimuth, "distance" = U.distance, "selected" = U.selected_weapon, "broken" = U.broken ? 1 : 0,
		"name" = copytext(U.name, 1, 81), "icon" = U.turret_icon, "color" = U.turret_color, "weapons" = weapons, "seats" = seats,
		"turret_x" = U.turret_x, "turret_y" = U.turret_y)

/// Returns TRUE when the turret records L are well formed and stand on root parts of nodes.
/proc/extraction_turrets_valid(list/L, list/nodes, reach)
	if (!islist(L) || !L.len || L.len > 2)
		return FALSE
	for (var/list/E in L)
		if (!extraction_turret_entry_valid(E, reach))
			return FALSE
		var/on_board = FALSE
		for (var/list/N in nodes)
			if (!N["parent"] && N["dx"] == E["dx"] && N["dy"] == E["dy"] && extraction_vehicle_frame_path(text2path(N["type"])))
				on_board = TRUE
		if (!on_board)
			return FALSE
	return TRUE

/// Returns TRUE when E is a well formed turret record.
/proc/extraction_turret_entry_valid(list/E, reach)
	// turret_x and turret_y (a converted car's centred turret) came later: optional.
	if (!islist(E) || (E.len != 13 && E.len != 15) || !istext(E["type"]) || !ispath(text2path(E["type"]), /obj/structure/turret))
		return FALSE
	for (var/key in list("dx", "dy"))
		if (!isnum(E[key]) || round(E[key]) != E[key] || abs(E[key]) > reach)
			return FALSE
	if (!(E["dir"] in cardinal) || (E["broken"] != 0 && E["broken"] != 1))
		return FALSE
	for (var/key in list("azimuth", "distance", "selected"))
		if (!isnum(E[key]) || abs(E[key]) > 1000)
			return FALSE
	if (E.len == 15)
		for (var/key in list("turret_x", "turret_y"))
			if (!isnum(E[key]) || abs(E[key]) > 256)
				return FALSE
	if (!istext(E["name"]) || !length(E["name"]) || length(E["name"]) > 80)
		return FALSE
	if ((!isnull(E["icon"]) && (!istext(E["icon"]) || length(E["icon"]) > 64)) || (!isnull(E["color"]) && (!istext(E["color"]) || length(E["color"]) > 16)))
		return FALSE
	var/list/W = E["weapons"]
	if (!islist(W) || W.len > EXTRACTION_TURRET_WEAPONS)
		return FALSE
	for (var/list/G in W)
		if (!sea_crossing_cargo_valid(G))
			return FALSE
		var/list/R = region_travel_generic_record(G[2], TRUE)
		var/path = islist(R) ? text2path(R["t"]) : null
		if (!ispath(path, /obj/structure/cannon) && !ispath(path, /obj/item/weapon/gun))
			return FALSE
	var/list/S = E["seats"]
	if (!islist(S) || S.len > 3)
		return FALSE
	var/list/roles = list()
	for (var/list/seat in S)
		if (!islist(seat) || seat.len != 2 || !istext(seat[1]) || (seat[2] != 0 && seat[2] != 1))
			return FALSE
		var/role = extraction_turret_seat_role(text2path(seat[1]))
		if (!role || (role in roles))
			return FALSE
		roles += role
	return TRUE

// Builds turret record E on T, its guns and seats with it. Returns it, or null.
/// Rebuilds the turret saved in record E on turf T and returns it, or null.
/proc/extraction_turret_build(list/E, turf/T)
	if (!istype(T))
		return null
	var/path = text2path(E["type"])
	var/obj/structure/turret/U = new path(T)
	U.should_save = FALSE
	// What its maker fits in a new one gives way to what it carried.
	for (var/obj/S in extraction_turret_seats(U))
		qdel(S)
	SET_LAZY_ON(U, gunner_seat, null)
	SET_LAZY_ON(U, loader_seat, null)
	SET_LAZY_ON(U, commander_seat, null)
	for (var/atom/movable/child in U.contents.Copy())
		if (!extraction_light_drawing(child))
			qdel(child)
	U.weapons = list()
	U.dir = E["dir"]
	U.name = E["name"]
	U.turret_icon = E["icon"]
	if (E["color"])
		U.turret_color = E["color"]
	U.azimuth = E["azimuth"]
	U.distance = E["distance"]
	U.broken = !!E["broken"]
	if (isnum(E["turret_x"]))
		U.turret_x = E["turret_x"]
		U.turret_y = E["turret_y"]
	for (var/list/G in E["weapons"])
		var/atom/movable/gun = sea_crossing_cargo_build(G, T)
		if (!gun)
			extraction_turret_scrap(U)
			return null
		gun.forceMove(U)
		gun.should_save = FALSE
		if (istype(gun, /obj/item/weapon/gun/projectile/automatic/stationary))
			gun.anchored = TRUE
		U.weapons += gun
	for (var/list/seat in E["seats"])
		var/seat_path = text2path(seat[1])
		var/obj/structure/bed/chair/S = new seat_path(T)
		S.should_save = FALSE
		S.anchored = !!seat[2]
		switch (extraction_turret_seat_role(seat_path))
			if ("gunner")
				var/obj/structure/bed/chair/gunner/G = S
				SET_LAZY_ON(U, gunner_seat, G)
				G.setup(U)
			if ("loader")
				var/obj/structure/bed/chair/loader/L = S
				SET_LAZY_ON(U, loader_seat, L)
				L.setup(U)
			if ("commander")
				var/obj/structure/bed/chair/commander/K = S
				SET_LAZY_ON(U, commander_seat, K)
				K.setup(U)
	U.selected_weapon = clamp(round(E["selected"]), 1, max(1, U.weapons.len))
	U.update_icon()
	return U

/// Deletes turret U with its guns and seats.
/proc/extraction_turret_scrap(obj/structure/turret/U)
	for (var/obj/S in extraction_turret_seats(U))
		qdel(S)
	for (var/atom/movable/child in U.contents.Copy())
		if (!extraction_light_drawing(child))
			qdel(child)
	qdel(U)

#undef EXTRACTION_TURRET_WEAPONS
