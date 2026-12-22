// Insulation: a roof alone no longer keeps you warm.
//
// An inside (roofed) tile belongs to a room: the roofed tiles reachable
// without crossing a wall, door or window, the same rooms home comfort
// judges. What bounds the room decides how well it holds its warmth:
// - Each edge tile has a value (building_insulation_edge): mapped walls are
//   well-insulated stone (1), caves better, earth and clay walls good, stone
//   and timber less, metal and glass poor.
// - An open door, an empty window frame or a roofed tile open to the outside
//   is a gap. A room with a gap is draughty and keeps half its value.
// - A roof with nothing round it only keeps off the wind (a few degrees).
// get_temp() pulls an inside tile towards 10-22 C by up to 40 C times the
// room's value. A fire, stove or engine in the room heats it, divided by the
// room's size and kept by its insulation; in the open a fire only warms
// people right beside it (nearby_heat_source).
//
// Insulation you add:
// - A wall lined on its inside with straw, cloth or wool (two of them on a
//   built wall, not on harm intent) holds more warmth.
// - A closed curtain closes a doorway or covers a window; it bounds a room.
// - A tapestry hung on a wall, and rugs or boards over most of the floor,
//   add a little.
//
// Thermal mass: heavy walls (cob, adobe, stone, concrete, earth) soak up the
// day's heat and give it back at night, so they take most of the day and night
// swing (climate_daily_offset) and part of a heat wave or blizzard out of the
// room. Light walls (timber, thatch, metal, glass) follow the air outside. The
// price of mass is that a fire takes more to warm the room.
//
// So each material trades off: cob is warm and heavy but slow to raise and
// weathers bare; adobe is the heaviest and quick to lay but insulates less;
// stone is strongest and heavy but cold without a lining; timber is quick and
// fairly warm but light and burns.
//
// Each room is surveyed when someone in it first asks, and the answer is kept
// for BUILDING_ROOM_KEEP, so nothing scans the map on a timer.

#define BUILDING_ROOM_LIMIT 400
#define BUILDING_ROOM_KEEP 100
/// Degrees an inside tile moves towards comfort per unit of insulation.
#define BUILDING_INSULATION_DEGREES 40
/// Degrees a bare roof shelters from the wind.
#define BUILDING_ROOF_SHELTER 5
/// Tiles of room one unit of heat warms fully at insulation 1.
#define BUILDING_HEAT_TILES 30
/// What a closed curtain in a doorway or empty frame is worth.
#define BUILDING_CURTAIN_VALUE 0.35
/// What a closed curtain adds over glazing that already seals the room.
#define BUILDING_GLAZED_CURTAIN_BONUS 0.2
#define BUILDING_LINING_COST 2
/// Share of a fire's warmth the heaviest walls soak up instead of the room.
#define BUILDING_MASS_HEAT_SOAK 0.3
/// Share of a heat wave or blizzard the heaviest walls keep out.
#define BUILDING_MASS_WEATHER_SHARE 0.5

var/global/list/building_room_of = list()

/datum/building_room
	var/list/turfs = list()
	var/expires = 0
	/// Average insulation over the room's edge, before draughts.
	var/insulation = 0
	var/draughty = FALSE
	var/gaps = 0
	var/edges = 0
	/// How far the room's fires lift it towards 22 C, 0 to 1.
	var/heat = 0
	var/list/heat_by_storey
	/// Average thermal mass over the room's edge, 0 (light) to 1 (heavy).
	var/thermal_mass = 0

/// Returns the part of the surveyed room warmth supplied on this floor.
/datum/building_room/proc/heat_on_storey(storey)
	return storey ? (heat_by_storey?["[storey]"] || 0) : heat

/// Degrees this room moderates the outside temperature by.
/datum/building_room/proc/moderation()
	return max(BUILDING_ROOF_SHELTER, round(BUILDING_INSULATION_DEGREES * effective_insulation()))

/// Returns the room's insulation, halved when the room is draughty.
/datum/building_room/proc/effective_insulation()
	return draughty ? insulation / 2 : insulation

/// Returns the room's thermal mass, less when draughts bypass the walls.
/datum/building_room/proc/effective_mass()
	return draughty ? thermal_mass * 0.75 : thermal_mass

/// The room around T, surveyed or remembered, or null when T is not inside a room.
/proc/building_room_at(turf/T)
	if (!T || !home_turf_inside(T))
		return null
	var/datum/building_room/R = building_room_of[T]
	if (R && world.time < R.expires)
		return R
	if (R)
		for (var/turf/old in R.turfs)
			if (building_room_of[old] == R)
				building_room_of -= old
	R = building_room_survey(T)
	if (!R)
		return null
	for (var/turf/inside in R.turfs)
		building_room_of[inside] = R
	return R

/// Surveys the enclosed room around start and returns it, or null when start is not inside a room.
/proc/building_room_survey(turf/start)
	if (home_turf_bounds_room(start))
		return null
	var/datum/building_room/R = new
	R.expires = world.time + BUILDING_ROOM_KEEP
	var/list/turfs = R.turfs
	var/list/seen = list()
	seen[start] = TRUE
	turfs += start
	var/total = 0
	var/mass = 0
	var/i = 1
	while (i <= turfs.len && turfs.len < BUILDING_ROOM_LIMIT)
		var/turf/T = turfs[i]
		i++
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (!N || seen[N])
				continue
			seen[N] = TRUE
			if (home_turf_bounds_room(N))
				var/value = building_insulation_edge(N, T, dir)
				R.edges++
				total += value
				if (value > 0)
					mass += building_thermal_mass_edge(N)
				if (value <= 0)
					R.gaps++
			else if (home_turf_inside(N))
				turfs += N
				if (turfs.len >= BUILDING_ROOM_LIMIT)
					break
			else
				// Roofed floor that runs straight out under the sky.
				R.edges++
				R.gaps++
	R.insulation = R.edges ? total / R.edges : 0
	R.thermal_mass = R.edges ? mass / R.edges : 0
	// Rugs, boards or carpet over most of the floor keep a little more in.
	var/covered = 0
	for (var/turf/F in turfs)
		if (home_floor_covered(F))
			covered++
	if (covered * 2 >= turfs.len)
		R.insulation += 0.05
	R.draughty = R.gaps > 0
	R.heat = building_room_heat(R)
	// Earth tubes and heat pumps (ground_heat.dm).
	building_room_ground_survey(R)
	// Vent grilles served by air units (hvac_ducts.dm).
	building_room_hvac_survey(R)
	// Electric heaters and air conditioners (room_climate.dm).
	building_room_climate_survey(R)
	return R

/// How well what stands on an edge tile holds warmth in. from and dir are the
/// room tile it was reached from and the way to it, for what hangs on the wall.
/proc/building_insulation_edge(turf/N, turf/from = null, dir = 0)
	if (!N)
		return 0
	var/value = building_insulation_edge_base(N)
	if (value > 0 && from && building_tapestry_on(from, dir))
		value += 0.1
	return value

/// Returns the base insulation of the edge at turf N, based on walls, curtains and doors.
/proc/building_insulation_edge_base(turf/N)
	if (N.density)
		if (istype(N, /turf/wall/rockwall))
			return 1.2
		return 1
	var/curtained = FALSE
	for (var/obj/structure/curtain/CU in storey_contents_at(N, 0))
		if (CU.opacity)
			curtained = TRUE
			break
	for (var/obj/structure/simple_door/D in storey_contents_at(N, 0))
		if (D.door_seals_room())
			var/door_value = building_insulation_material(D.material ? D.material.name : "wood") * 0.8
			if (curtained && istype(D, /obj/structure/simple_door/key_door/anyone/casement))
				door_value += BUILDING_GLAZED_CURTAIN_BONUS
			return door_value
		// Open shutters can expose an intact pane on the same tile.
		if (!istype(D, /obj/structure/simple_door/key_door/anyone/window_shutters))
			return curtained ? BUILDING_CURTAIN_VALUE : 0
	for (var/obj/covers/C in N)
		if (C.wall)
			if (C.incomplete)
				return 0.3
			// Log walls (log_wall_building.dm): thick and tight once chinked,
			// draughty through the gaps until then.
			// Linings and plaster (wall_layers.dm) add to what the wall is made of.
			if (istype(C, /obj/covers/wood_wall/log))
				var/obj/covers/wood_wall/log/L = C
				return (L.chinked || C.wall_plaster ? 0.8 : 0.5) + C.wall_layer_bonus()
			return building_insulation_material(C.material) + C.wall_layer_bonus()
	for (var/obj/structure/window/W in storey_contents_at(N, 0))
		if (istype(W, /obj/structure/window/barrier))
			return building_insulation_material(W.structure_impact_material() || "dirt")
		return 0.3 + (curtained ? BUILDING_GLAZED_CURTAIN_BONUS : 0)
	// An empty window frame or doorway, closed only by a curtain if anything.
	return curtained ? BUILDING_CURTAIN_VALUE : 0

/// How much heat what stands on edge tile N stores, 0 (light) to 1 (heavy).
/proc/building_thermal_mass_edge(turf/N)
	if (!N)
		return 0
	if (N.density)
		if (istype(N, /turf/wall/rockwall))
			return 1
		return 0.6
	for (var/obj/structure/simple_door/D in storey_contents_at(N, 0))
		if (D.door_seals_room())
			return building_thermal_mass_material(D.material ? D.material.name : "wood") * 0.5
	for (var/obj/covers/C in N)
		if (C.wall)
			if (C.incomplete)
				return 0.2
			if (istype(C, /obj/covers/wood_wall/log))
				return 0.35
			return building_thermal_mass_material(C.material)
	for (var/obj/structure/window/W in storey_contents_at(N, 0))
		if (istype(W, /obj/structure/window/barrier))
			return building_thermal_mass_material(W.structure_impact_material() || "dirt")
		return 0.05
	return 0

/// Returns the thermal mass of material name, 0 (light) to 1 (heavy).
/proc/building_thermal_mass_material(name)
	switch (lowertext("[name]"))
		if ("adobe")
			return 0.85
		if ("cob")
			return 0.8
		if ("concrete", "cement", "reinforced concrete")
			return 0.8
		if ("stone", "brick", "sandstone", "marble", "granite", "basalt", "limestone", "rock")
			return 0.75
		if ("dirt", "earth", "clay", "mud", "sandbag", "turf")
			return 0.7
		if ("snow", "ice")
			return 0.3
		if ("wood")
			return 0.2
		if ("steel", "iron", "metal", "aluminium", "bronze", "copper", "lead")
			return 0.15
		if ("thatch", "straw", "hide", "leather", "bamboo", "cloth", "canvas", "paper", "glass")
			return 0.05
	return 0.4

/// Degrees the room's walls take off the outside air at A: most of the day
/// and night swing and part of the weather's push, by how heavy they are.
/proc/building_room_mass_offset(datum/building_room/R, atom/A, area/where)
	if (!R || !where)
		return 0
	var/mass = R.effective_mass()
	if (mass <= 0)
		return 0
	var/clouded = weather_intensity_at(A) > 0
	var/swing = climate_daily_offset(where.climate, time_of_day, clouded)
	// The rest of the way the air stands from the season's mean is the weather's doing.
	var/push = outdoor_air_temperature(A, where) - climate_mean_at(where.climate, season, climate_season_fraction()) - swing
	return (swing + push * BUILDING_MASS_WEATHER_SHARE) * mass

/// Whether a tapestry hangs on T facing dir.
/proc/building_tapestry_on(turf/T, dir)
	for (var/obj/structure/painting_frame/F in storey_contents_at(T, 0))
		if (F.dir == dir && istype(F.held_canvas(), /obj/item/canvas/woven/tapestry))
			return TRUE
	return FALSE

// ---- wall linings -------------------------------------------------------

/obj/covers/var/insulation_lining = null

/// Returns the lining kind (straw, wool or cloth) of item W, or null when it is not lining material.
/proc/building_lining_kind(obj/item/W)
	if (istype(W, /obj/item/stack/material/straw))
		return "straw"
	if (istype(W, /obj/item/stack/material/wool))
		return "wool"
	if (istype(W, /obj/item/stack/material/cloth))
		return "cloth"
	if (istype(W, /obj/item/stack/material/leaf))
		return "leaf matting"
	if (istype(W, /obj/item/stack/material/pelt))
		return "fur"
	if (istype(W, /obj/item/stack/material/fiberglass))
		return "mineral wool"
	if (istype(W, /obj/item/stack/material/plastic))
		return "foam board"
	return null

/// Returns the insulation bonus of lining kind.
/proc/building_lining_bonus(kind)
	switch (kind)
		if ("leaf matting")
			return 0.1
		if ("straw", "cloth")
			return 0.15
		if ("fur")
			return 0.2
		if ("wool")
			return 0.25
		if ("mineral wool")
			return 0.35
		if ("foam board")
			return 0.4
	return 0

/// Lines this wall with the stack S for user, adding insulation.
/obj/covers/proc/building_line_wall(obj/item/stack/S, mob/living/user)
	var/kind = building_lining_kind(S)
	if (insulation_lining)
		to_chat(user, SPAN_WARNING("\The [src] is already lined with [insulation_lining]."))
		return
	if (wall_plaster)
		to_chat(user, SPAN_WARNING("Strip the plaster off \the [src] with a crowbar before you line it."))
		return
	var/node = wall_lining_node(kind)
	if (node && !research_node_known(user, node))
		to_chat(user, SPAN_WARNING("You don't know how to line a wall with that."))
		return
	if (S.amount < BUILDING_LINING_COST)
		to_chat(user, SPAN_WARNING("You need [BUILDING_LINING_COST] [S.name] to line \the [src]."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts packing [kind] against \the [src]."), SPAN_NOTICE("You start lining \the [src] with [kind] to keep the warmth in."))
	if (!do_after(user, 40, src) || QDELETED(src) || QDELETED(S) || insulation_lining || S.amount < BUILDING_LINING_COST)
		return
	S.use(BUILDING_LINING_COST)
	insulation_lining = kind
	user.visible_message(SPAN_NOTICE("[user] lines \the [src] with [kind]."), SPAN_NOTICE("You line \the [src] with [kind]."))

/// Returns the insulation value of material name.
/proc/building_insulation_material(name)
	switch (lowertext("[name]"))
		if ("dirt", "earth", "clay", "mud", "sandbag", "snow", "ice", "turf")
			return 0.9
		if ("cob")
			return 0.85
		if ("adobe")
			return 0.75
		if ("thatch", "straw", "hide", "leather")
			return 0.75
		if ("stone", "brick", "sandstone", "marble", "granite", "basalt", "limestone", "rock")
			return 0.7
		if ("wood")
			return 0.7
		if ("concrete", "cement", "reinforced concrete")
			return 0.7
		if ("bamboo", "cloth", "canvas", "paper")
			return 0.4
		if ("steel", "iron", "metal", "aluminium", "bronze", "copper", "lead")
			return 0.3
		if ("glass")
			return 0.2
	return 0.6

/// Heat a lit source gives its room.
/proc/building_heat_power(obj/O)
	if (istype(O, /obj/structure/brazier))
		var/obj/structure/brazier/B = O
		return B.on ? 1 : 0
	if (istype(O, /obj/structure/heatsource))
		var/obj/structure/heatsource/HS = O
		return HS.on ? 1 : 0
	if (istype(O, /obj/structure/oven/fireplace))
		var/obj/structure/oven/fireplace/FP = O
		return FP.on ? 2 : 0
	if (istype(O, /obj/structure/oven/big))
		var/obj/structure/oven/big/OB = O
		return OB.on ? 3 : 0
	if (istype(O, /obj/structure/engine))
		var/obj/structure/engine/EN = O
		return EN.on ? 1 : 0
	if (istype(O, /obj/structure/chimney)) // the fire below, carried up (storey_chimney.dm)
		var/obj/structure/chimney/CH = O
		return CH.chimney_heat()
	return 0

/// Returns how warm the room R is, from 0 to 1, from the heat sources inside it.
/proc/building_room_heat(datum/building_room/R)
	var/scale = BUILDING_HEAT_TILES * R.effective_insulation() / max(1, R.turfs.len)
	// Heavy walls soak up part of the fire before the room warms.
	scale *= 1 - BUILDING_MASS_HEAT_SOAK * R.effective_mass()
	var/power = 0
	R.heat_by_storey = null
	for (var/turf/T in R.turfs)
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			var/source_power = building_heat_power(S)
			if (source_power <= 0 || storey_heat_carrier(S))
				continue
			var/storey = storey_of(S)
			if (!storey)
				power += source_power
				continue
			LAZYINITLIST(R.heat_by_storey)
			var/key = "[storey]"
			R.heat_by_storey[key] = min(1, (R.heat_by_storey[key] || 0) + source_power * scale)
	return min(1, power * scale)

/// A few words on how a room holds its warmth, for Judge This Room.
/proc/building_room_warmth_text(datum/building_room/R, storey = 0)
	if (!R)
		return null
	var/eff = R.effective_insulation()
	var/word = "barely sheltered from the wind"
	if (eff >= 0.85)
		word = "very well insulated"
	else if (eff >= 0.65)
		word = "well insulated"
	else if (eff >= 0.45)
		word = "fairly insulated"
	else if (eff >= 0.2)
		word = "poorly insulated"
	var/text = "It is [word]"
	if (R.draughty)
		text += ", and draughty: [R.gaps == 1 ? "a gap" : "[R.gaps] gaps"] in its walls, an open door or an empty window let the warmth out"
	text += "."
	var/mass = R.effective_mass()
	if (mass >= 0.6)
		text += " Its heavy walls even out the heat of the day and the cold of the night."
	else if (mass <= 0.25)
		text += " Its light walls follow the heat of the day and the cold of the night."
	var/heat = R.heat_on_storey(storey)
	if (heat >= 1)
		text += " Its fire keeps it warm."
	else if (heat > 0)
		text += " Its fire is too small for it to keep it warm."
	text += building_room_ground_text(R)
	text += building_room_hvac_text(R)
	text += building_room_climate_text(R)
	return text

#undef BUILDING_ROOM_LIMIT
#undef BUILDING_ROOM_KEEP
#undef BUILDING_INSULATION_DEGREES
#undef BUILDING_ROOF_SHELTER
#undef BUILDING_HEAT_TILES
#undef BUILDING_CURTAIN_VALUE
#undef BUILDING_GLAZED_CURTAIN_BONUS
#undef BUILDING_LINING_COST
#undef BUILDING_MASS_HEAT_SOAK
#undef BUILDING_MASS_WEATHER_SHARE
