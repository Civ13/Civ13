// ============================================================
// Vehicle part condition (docs/vehicle-maintenance.md)
// ------------------------------------------------------------
// Every part a land vehicle needs has a condition from 0 to 100, and loses it
// only for a reason a driver would expect. Nothing wears while it stands still
// and nothing breaks at random.
//
// - Wheels and tracks wear with every tile driven: firm ground the least,
//   rough ground (grass, dirt, rock, snow) and sand twice as fast, mud and
//   standing water three times. A worn set (under 60) slows the vehicle a
//   little, a failing one (under 25) more, and at 0 the wheel gives out and
//   the vehicle stops, as a broken wheel always has. A welding tool mends a
//   broken or worn wheel back to full.
// - A fuel tank on a frame that is shot may be holed. Each hole lets out fuel
//   with every tile driven, never while parked. A piece of cloth, rubber or
//   plastic patches one hole.
// - Walls and glass lose health only to hits (bullet_act, ex_act and the
//   other damage sources). A worn wall that still stands is mended in place:
//   steel and a welding tool for a wall, a sheet of glass for a window or a
//   windshield. Each piece gives back VEHICLE_WALL_MEND_HEALTH, up to what
//   the wall held when it was new.
//
// What a wall held new is recorded per wall type the first time the frame
// draws it (note_wall_full(), called from update_icon()), so frames built from
// a sheet and premade frames both know their full health. A wall breached and
// welded shut keeps its record, since the record is kept by type.
// ============================================================

#define VEHICLE_PART_FULL 100
#define VEHICLE_PART_WORN 60
#define VEHICLE_PART_FAILING 25
// About 30 hours of road driving at a car's usual pace wears a set out.
#define VEHICLE_GEAR_WEAR_PER_TILE 0.0003
#define VEHICLE_GEAR_ROUGH 2
#define VEHICLE_GEAR_MUD 3
#define VEHICLE_GEAR_WORN_DELAY 1.05
#define VEHICLE_GEAR_FAILING_DELAY 1.15
#define VEHICLE_GEAR_MEND_TIME 200
#define VEHICLE_TANK_MAX_HOLES 3
#define VEHICLE_TANK_LEAK_PER_TILE 0.5
#define VEHICLE_TANK_HOLE_CHANCE 10
#define VEHICLE_TANK_SHELL_HOLE_CHANCE 50
#define VEHICLE_TANK_PATCH_TIME (4 SECONDS)
#define VEHICLE_WALL_MEND_HEALTH 30
#define VEHICLE_WALL_MEND_TIME (5 SECONDS)

// ---- Wheels and tracks ----

/obj/structure/vehicleparts/movement
	// 0 to VEHICLE_PART_FULL. A broken wheel is at 0.
	var/condition = VEHICLE_PART_FULL

/// Returns the condition band of a part at condition: "good", "worn", "failing" or "broken".
/proc/vehicle_part_band(condition)
	if (condition <= 0)
		return "broken"
	if (condition < VEHICLE_PART_FAILING)
		return "failing"
	if (condition < VEHICLE_PART_WORN)
		return "worn"
	return "good"

/// Returns this wheel's condition, counting a broken wheel as 0.
/obj/structure/vehicleparts/movement/proc/part_condition()
	return broken ? 0 : clamp(condition, 0, VEHICLE_PART_FULL)

/// Returns this wheel's condition as a share of new, 0 to 1.
/obj/structure/vehicleparts/movement/proc/part_share()
	return part_condition() / VEHICLE_PART_FULL

/// Mends the wheel or track back to full condition.
/obj/structure/vehicleparts/movement/proc/mend()
	broken = FALSE
	condition = VEHICLE_PART_FULL
	update_icon()

/// Breaks the wheel or track: condition 0 and the broken flag the movement loop checks.
/obj/structure/vehicleparts/movement/proc/give_out()
	// A run-flat insert keeps it turning once (vehicle_wheel_upgrades.dm).
	if (upgrade_limp())
		return
	broken = TRUE
	condition = 0
	update_icon()

/// Returns how many times faster than firm ground the ground under T wears running gear.
/proc/vehicle_ground_wear(turf/T)
	if (!T)
		return 1
	if (T.vehicle_soft_ground())
		var/turf/floor/F = T
		if (istype(F) && (F.muddy || standing_water_delay(F) > 0))
			return VEHICLE_GEAR_MUD
		if (istype(T, /turf/floor/dirt/underground/mud) || istype(T, /turf/floor/dirt/flooded) || istype(T, /turf/floor/dirt/ploughed/flooded) || istype(T, /turf/floor/trench/flooded))
			return VEHICLE_GEAR_MUD
		return VEHICLE_GEAR_ROUGH
	if (istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt) || istype(T, /turf/floor/rocky) || istype(T, /turf/floor/winter) || istype(T, /turf/floor/trench) || istype(T, /turf/floor/broken_floor))
		return VEHICLE_GEAR_ROUGH
	return 1

/// Wears the wheel by one tile driven over T. Returns TRUE when it gave out.
/obj/structure/vehicleparts/movement/proc/wear_tile(turf/T)
	if (broken)
		return FALSE
	var/before = condition
	condition = max(0, condition - VEHICLE_GEAR_WEAR_PER_TILE * vehicle_ground_wear(T) * upgrade_wear_factor(T))
	if (condition > 0)
		// Redraw as it turns worn, so it looks it.
		if (before >= VEHICLE_PART_WORN && condition < VEHICLE_PART_WORN)
			update_icon()
		return FALSE
	give_out()
	return broken

/// Wears the running gear and drains holed fuel tanks for one tile driven. Called from movementloop().
/obj/structure/vehicleparts/axis/proc/wear_running_gear()
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		if (W.wear_tile(get_turf(W)))
			visible_message(SPAN_DANGER("\The [W.name] of \the [name] gives out!"))
			if (W.connected)
				W.connected.update_icon()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in F.loc) // any storey: store_aboard() checks the storey
			if (store_aboard(T, F))
				T.leak_tile()
	// Driving charges the battery (vehicle_electrics.dm).
	charge_battery_tile()

/// Returns the step delay factor for the worst wheel or track: 1 when all are in good condition.
/obj/structure/vehicleparts/axis/proc/running_gear_delay_factor()
	var/worst = VEHICLE_PART_FULL
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		worst = min(worst, W.part_condition())
	if (worst <= 0)
		return 1
	if (worst < VEHICLE_PART_FAILING)
		return VEHICLE_GEAR_FAILING_DELAY
	if (worst < VEHICLE_PART_WORN)
		return VEHICLE_GEAR_WORN_DELAY
	return 1

/// Adds the worn look to the wheel's drawn image I when it is worn or failing.
/obj/structure/vehicleparts/movement/proc/add_wear_overlay(image/I)
	// Chains, mud tread or grousers (vehicle_wheel_upgrades.dm).
	add_upgrade_overlay(I)
	var/c = part_condition()
	if (!I || c <= 0 || c >= VEHICLE_PART_WORN)
		return
	var/image/worn = image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state=(ntype == "track" ? "track_worn" : "wheel_worn"), dir=I.dir)
	worn.appearance_flags = RESET_COLOR
	// Only over the wheel or track itself: a track end fills part of its tile.
	worn.blend_mode = BLEND_INSET_OVERLAY
	I.overlays += worn

/// Welds a broken or worn wheel back to full. Returns TRUE when it handled the tool.
/obj/structure/vehicleparts/movement/proc/weld_mend(obj/item/I, mob/living/human/H)
	if (!istype(H) || !is_tool(I, TOOL_WELDER) || part_condition() >= VEHICLE_PART_WORN)
		return FALSE
	var/what = wconfig ? wconfig.type_name : type_name
	H.visible_message("[H] starts repairing \the [what]...")
	if (!do_after(H, trade_time(H, VEHICLE_GEAR_MEND_TIME, "mechanic"), connected ? connected : src))
		return TRUE
	if (QDELETED(src) || part_condition() >= VEHICLE_PART_WORN)
		return TRUE
	H.visible_message("[H] successfully repairs \the [what].")
	mend()
	if (connected)
		connected.update_icon()
	// A plane's landing gear is one part.
	if (istype(axis, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/plane = axis
		plane.mend_landing_gear()
	return TRUE

// ---- Fuel tanks ----

/obj/item/weapon/reagent_containers/glass/barrel/fueltank
	// Bullet holes, each leaking fuel as the vehicle drives.
	var/holes = 0

/// Holes the tank once, up to VEHICLE_TANK_MAX_HOLES. Returns TRUE when a new hole was made.
/obj/item/weapon/reagent_containers/glass/barrel/fueltank/proc/hole()
	if (holes >= VEHICLE_TANK_MAX_HOLES)
		return FALSE
	holes++
	visible_message(SPAN_DANGER("\The [src] is holed and starts to leak!"))
	for (var/obj/structure/vehicleparts/frame/F in loc)
		F.update_icon()
	return TRUE

/// Lets out fuel for one tile driven with holes in the tank.
/obj/item/weapon/reagent_containers/glass/barrel/fueltank/proc/leak_tile()
	if (holes <= 0 || !reagents || reagents.total_volume <= 0)
		return
	reagents.remove_any(holes * VEHICLE_TANK_LEAK_PER_TILE)

/// Returns TRUE when a fuel tank on this frame's tile is holed.
/obj/structure/vehicleparts/frame/proc/leaking_tank()
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in loc) // any storey: a vehicle's parts share its frame's tile
		if (T.holes > 0)
			return TRUE
	return FALSE

/// Returns TRUE when I can patch a hole in a fuel tank.
/proc/vehicle_tank_patch(obj/item/I)
	return istype(I, /obj/item/stack/material/cloth) || istype(I, /obj/item/stack/material/rubber) || istype(I, /obj/item/stack/material/plastic)

/// Patches one hole with the stack S in H's hand. Returns TRUE when it took the action.
/obj/item/weapon/reagent_containers/glass/barrel/fueltank/proc/patch_hole(obj/item/stack/S, mob/living/human/H)
	if (holes <= 0 || !istype(S) || !vehicle_tank_patch(S))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts patching a hole in \the [src]."))
	if (!do_after(H, VEHICLE_TANK_PATCH_TIME, src) || QDELETED(src) || holes <= 0 || !S.use(1))
		return TRUE
	holes--
	H.visible_message(SPAN_NOTICE("[H] patches a hole in \the [src]."))
	for (var/obj/structure/vehicleparts/frame/F in loc)
		F.update_icon()
	return TRUE

/obj/item/weapon/reagent_containers/glass/barrel/fueltank/examine(mob/user, distance = -1)
	. = ..()
	if (holes > 0)
		to_chat(user, SPAN_WARNING("It is holed in [holes] place\s and leaks fuel as the vehicle drives. Cloth, rubber or plastic patches a hole."))

// ---- Walls and glass ----

/obj/structure/vehicleparts/frame
	// Wall type -> the health that wall had when the frame first drew it.
	var/list/wall_full = null

/// Records the full health of each wall type the frame has not seen before. Called from update_icon().
/obj/structure/vehicleparts/frame/proc/note_wall_full()
	for (var/list/wall in list(w_front, w_back, w_left, w_right))
		if (wall.len < 5 || !wall[1] || wall[7])
			continue
		if (wall_full && !isnull(wall_full[wall[1]]))
			continue
		if (wall[5] <= 0)
			continue
		LAZYINITLIST(wall_full)
		wall_full[wall[1]] = wall[5]

/// Returns the health the wall on side had when new, or its current health when that is unknown.
/obj/structure/vehicleparts/frame/proc/wall_full_health(side)
	var/list/wall = wall_list(side)
	if (!wall || !wall[1])
		return 0
	var/full = wall_full ? wall_full[wall[1]] : null
	return max(isnum(full) ? full : 0, wall[5])

/// Returns the sides whose standing walls have lost health.
/obj/structure/vehicleparts/frame/proc/worn_wall_sides()
	. = list()
	for (var/side in list("front", "back", "left", "right"))
		var/list/wall = wall_list(side)
		if (!wall || !wall[1] || wall[7] || wall[5] <= 0)
			continue
		if (wall[5] < wall_full_health(side))
			. += side

/// Returns the sides with worn walls that I mends: glass for windows, steel for the rest.
/obj/structure/vehicleparts/frame/proc/mendable_wall_sides(obj/item/I)
	. = list()
	for (var/side in worn_wall_sides())
		var/list/wall = wall_list(side)
		var/glass = vehicle_wall_glass(wall)
		if (glass && istype(I, /obj/item/stack/material/glass))
			. += side
		else if (!glass && istype(I, /obj/item/stack/material/steel))
			. += side

/// Gives the wall on side back VEHICLE_WALL_MEND_HEALTH, up to its full health. Returns the health gained.
/obj/structure/vehicleparts/frame/proc/mend_wall(side)
	var/list/wall = wall_list(side)
	if (!wall || !wall[1] || wall[7] || wall[5] <= 0)
		return 0
	var/full = wall_full_health(side)
	var/before = wall[5]
	wall[5] = min(full, before + VEHICLE_WALL_MEND_HEALTH)
	update_icon()
	return wall[5] - before

// ---- Hooks ----

/// Holes a fuel tank on this frame's tile when a projectile hits. Called from bullet_act().
/obj/structure/vehicleparts/frame/proc/parts_hit(obj/item/projectile/proj)
	var/chance = istype(proj, /obj/item/projectile/shell) ? VEHICLE_TANK_SHELL_HOLE_CHANCE : VEHICLE_TANK_HOLE_CHANCE
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in loc) // any storey: a vehicle's parts share its frame's tile
		if (prob(chance))
			T.hole()
	electrics_hit(proj)

/// Patches holed tanks and mends worn walls and glass on this frame. Returns TRUE when it took the action.
/obj/structure/vehicleparts/frame/proc/parts_attackby(obj/item/I, mob/living/human/H)
	if (!istype(H) || !I || !(Adjacent(H) || get_turf(H) == get_turf(src)))
		return FALSE
	// A padlock through the wheel (vehicle_part_locks.dm).
	if (wheel_lock_attackby(I, H))
		return TRUE
	// A car alarm in or out (vehicle_theft.dm).
	if (alarm_attackby(I, H))
		return TRUE
	// Snow chains, mud tyres, run-flats and grousers (vehicle_wheel_upgrades.dm).
	if (istype(I, /obj/item/wheel_upgrade))
		fit_wheel_upgrade_by(I, H)
		return TRUE
	// Battery, headlights, jacks and wheel swaps (vehicle_electrics.dm).
	if (electrics_attackby(I, H))
		return TRUE
	// Doors, glass and panels on and off (vehicle_body_parts.dm).
	if (body_parts_attackby(I, H))
		return TRUE
	if (vehicle_tank_patch(I))
		for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in loc) // any storey: a vehicle's parts share its frame's tile
			if (T.holes > 0)
				return T.patch_hole(I, H)
	if (mwheel && mwheel.weld_mend(I, H))
		return TRUE
	var/list/sides = mendable_wall_sides(I)
	if (!sides.len)
		return FALSE
	var/obj/item/stack/material/S = I
	if (istype(S, /obj/item/stack/material/steel))
		var/obj/item/W = H.get_inactive_hand()
		if (!W || !is_tool(W, TOOL_WELDER))
			to_chat(H, SPAN_WARNING("Hold a welding tool in your other hand to weld the steel on."))
			return TRUE
	var/side = pick_side(H, sides, "mend")
	if (side)
		mend_wall_by(side, S, H)
	return TRUE

// Shared by the hand and the Inspect vehicle window (vehicle_inspection.dm).
/// H mends the wall on side with one sheet of S. Returns TRUE when it was mended.
/obj/structure/vehicleparts/frame/proc/mend_wall_by(side, obj/item/stack/material/S, mob/living/human/H)
	H.visible_message(SPAN_NOTICE("[H] starts mending the [side] of \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_WALL_MEND_TIME, "mechanic"), src) || QDELETED(S) || !(side in mendable_wall_sides(S)))
		return FALSE
	if (!S.use(1))
		return FALSE
	mend_wall(side)
	H.visible_message(SPAN_NOTICE("[H] mends the [side] of \the [src]."))
	return TRUE

/// Tells user the condition of this frame's wheel, tank and walls. Called from examine().
/obj/structure/vehicleparts/frame/proc/condition_examine(mob/user)
	if (mwheel)
		var/band = vehicle_part_band(mwheel.part_condition())
		if (band != "good")
			to_chat(user, SPAN_WARNING("The [mwheel.ntype] here is [band]."))
	for (var/side in worn_wall_sides())
		var/list/wall = wall_list(side)
		var/share = round(100 * wall[5] / max(1, wall_full_health(side)))
		to_chat(user, SPAN_WARNING("The [side] [vehicle_wall_glass(wall) ? "glass" : "wall"] is damaged ([share]%)."))
	electrics_examine(user)
	outbreak_car_examine(user) // outbreak/car_trade.dm
	wheel_lock_examine(user)
	alarm_examine(user)

#undef VEHICLE_PART_FULL
#undef VEHICLE_PART_WORN
#undef VEHICLE_PART_FAILING
#undef VEHICLE_GEAR_WEAR_PER_TILE
#undef VEHICLE_GEAR_ROUGH
#undef VEHICLE_GEAR_MUD
#undef VEHICLE_GEAR_WORN_DELAY
#undef VEHICLE_GEAR_FAILING_DELAY
#undef VEHICLE_GEAR_MEND_TIME
#undef VEHICLE_TANK_MAX_HOLES
#undef VEHICLE_TANK_LEAK_PER_TILE
#undef VEHICLE_TANK_HOLE_CHANCE
#undef VEHICLE_TANK_SHELL_HOLE_CHANCE
#undef VEHICLE_TANK_PATCH_TIME
#undef VEHICLE_WALL_MEND_HEALTH
#undef VEHICLE_WALL_MEND_TIME
