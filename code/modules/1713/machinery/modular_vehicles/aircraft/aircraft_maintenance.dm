// ============================================================
// Plane maintenance (docs/vehicle-maintenance.md, part 5)
// ------------------------------------------------------------
// The airframe damage pool (aircraft_damage.dm) is split into three groups of
// sections: the fuselage (nose, cockpit, cabin), the wings (with any nacelles
// on them) and the tail. airframe_damage stays the total, so the hull still
// fails at the same figure; section_damage says where the damage is.
//
// - Worn wings lengthen the takeoff roll and lower the ceiling; failing wings
//   keep the plane below cruise height; torn-through wings (condition 0) will
//   not lift it at all. A welding tool on a section mends that section first.
// - The landing gear wears a little with every landing, more on open ground
//   and most on a rough landing. Worn gear buckles on a rough landing, and
//   failing gear buckles on any landing off a runway. A welding tool mends it.
// - A propeller or rotor wears with running time in the air (about 40 hours
//   of flight wears a set out) and is chipped by hits on its section. Worn
//   blades slow the plane and its climb; broken blades give no thrust: the
//   engine of a plane stops, a helicopter comes down. A spare set and a
//   wrench swap them on the ground with the engine stopped.
// - The canopy glass cracks only from hits on the cockpit, and a cracked
//   canopy shatters at the next. While it is whole it keeps ground fire off
//   the pilot; open, a hit on the cockpit can wound them. A sheet of glass
//   mends a crack; two refit a lost canopy (aircraft_bailout.dm).
//
// The Inspect vehicle window (vehicle_inspection.dm) covers aircraft: on the
// ground it queues these jobs, in flight it shows condition only.
// ============================================================

#define AIRFRAME_PART_FULL 100
#define AIRFRAME_PART_WORN 60
#define AIRFRAME_PART_FAILING 25
// Damage that tears one group of sections through.
#define AIRFRAME_SECTION_STRENGTH 75
#define AIRFRAME_WELD_REPAIR 50
// About 40 hours of flight wears a set of blades out.
#define AIRCRAFT_BLADE_WEAR_PER_SECOND 0.0007
#define AIRCRAFT_BLADE_HIT_CHANCE 50
#define AIRCRAFT_BLADE_HIT_WEAR 25
#define AIRCRAFT_BLADE_SWAP_TIME (8 SECONDS)
#define AIRCRAFT_GEAR_RUNWAY_WEAR 0.5
#define AIRCRAFT_GEAR_FIELD_WEAR 1.5
#define AIRCRAFT_GEAR_ROUGH_WEAR 4
#define AIRCRAFT_CANOPY_CRACK_CHANCE 30
#define AIRCRAFT_CANOPY_MEND_TIME (4 SECONDS)
#define VEHICLE_SPARE_BLADES_REACH 2

/obj/structure/vehicleparts/axis/aircraft
	// Damage per group ("fuselage", "wings", "tail"); sums to airframe_damage.
	var/list/section_damage = null

/obj/structure/vehicleparts/frame/car/aircraft
	// The propeller or rotor over this section, if it carries one.
	var/blade_condition = AIRFRAME_PART_FULL
	// TRUE while the canopy over this cockpit is cracked.
	var/canopy_cracked = FALSE

// ---- Spare blades ----

/obj/item/aircraft_blades
	name = "propeller"
	desc = "A two-blade laminated wooden propeller with brass tips. Hold it with a wrench in your other hand and use it on a grounded plane's propeller to swap the blades."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "propeller"
	w_class = ITEM_SIZE_HUGE
	var/blade_kind = "propeller"
	var/condition = AIRFRAME_PART_FULL

/obj/item/aircraft_blades/rotor
	name = "rotor blades"
	desc = "A set of long helicopter rotor blades. Hold them with a wrench in your other hand and use them on a grounded helicopter's rotor mast to swap the blades."
	icon_state = "rotor_blades"
	blade_kind = "rotor"

/obj/item/aircraft_blades/examine(mob/user, distance)
	. = ..()
	if (condition < AIRFRAME_PART_FULL)
		to_chat(user, SPAN_NOTICE("They are [vehicle_part_band(condition)] ([round(condition)]%)."))

// ---- Sections ----

/// Returns the group this section belongs to: "wings", "tail" or "fuselage".
/obj/structure/vehicleparts/frame/car/aircraft/proc/airframe_group()
	var/t = "[type]"
	if (findtext(t, "/tail"))
		return "tail"
	if (findtext(t, "/wing") || findtext(t, "nacelle") || findtext(t, "twin_engine") || findtext(t, "jet_engine"))
		return "wings"
	return "fuselage"

/// Returns "propeller" or "rotor" when this section carries blades, else null.
/obj/structure/vehicleparts/frame/car/aircraft/proc/blade_kind()
	if (findtext("[type]", "/aft/mast"))
		return "rotor"
	if (prop_state && !findtext(prop_state, "jet"))
		return "propeller"
	return null

/// Returns the section's blade condition, 0 to 100.
/obj/structure/vehicleparts/frame/car/aircraft/proc/blade_part_condition()
	return clamp(blade_condition, 0, AIRFRAME_PART_FULL)

/// Returns the groups this aircraft has sections in.
/obj/structure/vehicleparts/axis/aircraft/proc/airframe_groups()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		. |= F.airframe_group()

/// Returns section_damage brought in line with airframe_damage (tests and older saves set only the total).
/obj/structure/vehicleparts/axis/aircraft/proc/section_damages()
	if (!islist(section_damage))
		section_damage = list("fuselage" = 0, "wings" = 0, "tail" = 0)
	var/sum = 0
	for (var/g in section_damage)
		sum += section_damage[g]
	if (airframe_damage <= 0)
		for (var/g in section_damage)
			section_damage[g] = 0
	else if (sum <= 0)
		section_damage["fuselage"] = airframe_damage
	else if (abs(sum - airframe_damage) > 0.01)
		var/scale = airframe_damage / sum
		for (var/g in section_damage)
			section_damage[g] *= scale
	return section_damage

/// Returns the condition of a group of sections, 0 to 100.
/obj/structure/vehicleparts/axis/aircraft/proc/section_condition(group)
	var/list/D = section_damages()
	return clamp(AIRFRAME_PART_FULL - (D[group] || 0) * AIRFRAME_PART_FULL / AIRFRAME_SECTION_STRENGTH, 0, AIRFRAME_PART_FULL)

/// Adds amount of damage to a group of sections and to the airframe total.
/obj/structure/vehicleparts/axis/aircraft/proc/damage_section(group, amount)
	if (amount <= 0)
		return
	var/before = vehicle_part_band(section_condition(group))
	var/list/D = section_damages()
	D[group] = (D[group] || 0) + amount
	airframe_damage += amount
	if (vehicle_part_band(section_condition(group)) != before)
		refresh_airframe_icons()

/// Mends up to amount of damage, on group first or else the worst group. Returns how much was mended.
/obj/structure/vehicleparts/axis/aircraft/proc/mend_section(group, amount)
	var/list/D = section_damages()
	if (!group || (D[group] || 0) <= 0)
		group = null
		var/worst = 0
		for (var/g in D)
			if (D[g] > worst)
				worst = D[g]
				group = g
	if (!group)
		return 0
	var/take = min(amount, D[group])
	D[group] -= take
	airframe_damage = max(0, airframe_damage - take)
	refresh_airframe_icons()
	return take

/// Redraws every section, for a change of worn look.
/obj/structure/vehicleparts/axis/aircraft/proc/refresh_airframe_icons()
	for (var/obj/structure/vehicleparts/frame/F in frames())
		F.update_icon()

/// Adds the worn or torn look and a cracked canopy to the section's drawn images.
/obj/structure/vehicleparts/frame/car/aircraft/proc/add_airframe_overlays()
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft()
	if (!A)
		return
	var/list/marks = list()
	var/band = vehicle_part_band(A.section_condition(airframe_group()))
	if (band == "worn")
		marks += "airframe_worn"
	else if (band != "good")
		marks += "airframe_torn"
	var/obj/structure/vehicleparts/frame/car/aircraft/C = A.canopy_frame()
	if (C && C.canopy_cracked && !C.canopy_gone && A.canopy_glass_frame() == src)
		marks += "canopy_cracked"
	for (var/state in marks)
		// Drawn only where the section's own sprite is, so nothing hangs in the air.
		var/image/I = image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state=state)
		I.blend_mode = BLEND_INSET_OVERLAY
		I.appearance_flags = RESET_COLOR
		if (!noroof && roof && roof.icon_state)
			roof.overlays += I
		else
			overlays += I

/// Returns the image of this section's blades as they look now, or null to draw the usual ones.
/obj/structure/vehicleparts/frame/car/aircraft/proc/broken_blades_image()
	if (blade_part_condition() > 0 || !prop_state)
		return null
	return image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="[prop_state]_broken", layer=11.2, dir=dir)

// ---- Wings ----

/// Returns the condition of the wings, or 100 for an aircraft without any.
/obj/structure/vehicleparts/axis/aircraft/proc/wing_condition()
	if (!("wings" in airframe_groups()))
		return AIRFRAME_PART_FULL
	return section_condition("wings")

/// Returns how much longer worn wings make the takeoff roll.
/obj/structure/vehicleparts/axis/aircraft/proc/wing_roll_factor()
	var/c = wing_condition()
	if (c < AIRFRAME_PART_FAILING)
		return 1.5
	if (c < AIRFRAME_PART_WORN)
		return 1.25
	return 1

/// Returns the highest altitude the wings will carry the aircraft to.
/obj/structure/vehicleparts/axis/aircraft/proc/aircraft_ceiling()
	var/c = wing_condition()
	if (c < AIRFRAME_PART_FAILING)
		return AIRCRAFT_SURFACE_CEILING
	if (c < AIRFRAME_PART_WORN)
		return AIRCRAFT_MAX_ALTITUDE - 2
	return AIRCRAFT_MAX_ALTITUDE

// ---- Landing gear ----

/// Returns the condition of the worst wheel of the landing gear.
/obj/structure/vehicleparts/axis/aircraft/proc/gear_condition()
	. = AIRFRAME_PART_FULL
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		. = min(., W.part_condition())

/// Wears every wheel of the landing gear by amount. Returns TRUE when one gave out.
/obj/structure/vehicleparts/axis/aircraft/proc/wear_landing_gear(amount)
	. = FALSE
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		if (W.broken)
			continue
		var/before = W.condition
		W.condition = max(0, W.condition - amount)
		if (W.condition <= 0)
			W.give_out()
			. = TRUE
		else if (before >= AIRFRAME_PART_WORN && W.condition < AIRFRAME_PART_WORN)
			W.update_icon()

/// Breaks the whole landing gear.
/obj/structure/vehicleparts/axis/aircraft/proc/buckle_landing_gear()
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		W.broken = TRUE
		W.condition = 0
		W.update_icon()

/// Wears the gear for a rough landing. Called from rough_landing().
/obj/structure/vehicleparts/axis/aircraft/proc/rough_landing_gear_wear()
	return wear_landing_gear(AIRCRAFT_GEAR_ROUGH_WEAR)

/// Mends one welding pass of damage on group, or the worst group. Returns how much was mended.
/obj/structure/vehicleparts/axis/aircraft/proc/weld_section(group)
	return mend_section(group, AIRFRAME_WELD_REPAIR)

/// Wears the gear for a smooth landing; failing gear buckles off a runway. Called from descend().
/obj/structure/vehicleparts/axis/aircraft/proc/landing_gear_touchdown(runway)
	if (!runway && gear_condition() < AIRFRAME_PART_FAILING)
		buckle_landing_gear()
		visible_message(SPAN_DANGER("\The [src]'s worn landing gear folds under it on the open ground!"))
		pilot_message(SPAN_WARNING("The landing gear is broken. Weld it to fix it."))
		return
	if (wear_landing_gear(runway ? AIRCRAFT_GEAR_RUNWAY_WEAR : AIRCRAFT_GEAR_FIELD_WEAR))
		pilot_message(SPAN_WARNING("The landing gear gives out. Weld it to fix it."))

// ---- Propellers and rotors ----

/// Returns the sections that carry blades.
/obj/structure/vehicleparts/axis/aircraft/proc/blade_frames()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.blade_kind())
			. += F

/// Returns the condition of the worst set of blades, or 100 with none.
/obj/structure/vehicleparts/axis/aircraft/proc/worst_blades()
	. = AIRFRAME_PART_FULL
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in blade_frames())
		. = min(., F.blade_part_condition())

/// Returns TRUE when every set of blades is broken, so nothing gives thrust.
/obj/structure/vehicleparts/axis/aircraft/proc/blades_thrust_lost()
	var/list/B = blade_frames()
	if (!B.len)
		return FALSE
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in B)
		if (F.blade_part_condition() > 0)
			return FALSE
	return TRUE

/// Returns how much slower worn blades make each tile flown.
/obj/structure/vehicleparts/axis/aircraft/proc/blade_pace_factor()
	var/c = worst_blades()
	if (c < AIRFRAME_PART_FAILING)
		return 1.25
	if (c < AIRFRAME_PART_WORN)
		return 1.1
	return 1

/// Returns how many fewer levels per tile worn blades climb.
/obj/structure/vehicleparts/axis/aircraft/proc/blade_climb_penalty()
	return worst_blades() < AIRFRAME_PART_WORN ? 1 : 0

/// Wears section F's blades by amount, breaking them at 0.
/obj/structure/vehicleparts/axis/aircraft/proc/wear_blades(obj/structure/vehicleparts/frame/car/aircraft/F, amount)
	if (!F || F.blade_condition <= 0)
		return
	var/before = F.blade_condition
	F.blade_condition = max(0, F.blade_condition - amount)
	if (F.blade_condition > 0)
		if (before >= AIRFRAME_PART_WORN && F.blade_condition < AIRFRAME_PART_WORN)
			pilot_message(SPAN_WARNING("The [F.blade_kind()] is worn: she climbs and flies slower."))
		return
	F.update_icon()
	F.visible_message(SPAN_DANGER("The [F.blade_kind()] of \the [src] shatters!"))
	if (!blades_thrust_lost())
		return
	if (F.blade_kind() == "rotor" && airborne())
		crash_land("a shattered rotor")
		return
	if (engine && engine.on)
		engine.on = FALSE
		engine.update_icon()
		pilot_message(SPAN_DANGER("The engine races and dies with nothing to turn! Get her down."))

/// A hit on section F may chip its blades.
/obj/structure/vehicleparts/axis/aircraft/proc/blades_hit(obj/structure/vehicleparts/frame/car/aircraft/F)
	if (istype(F) && F.blade_kind() && prob(AIRCRAFT_BLADE_HIT_CHANCE))
		wear_blades(F, AIRCRAFT_BLADE_HIT_WEAR)

/// Wears every turning set of blades by one second of flight. Called from burn_flight_fuel().
/obj/structure/vehicleparts/axis/aircraft/proc/wear_blades_second()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in blade_frames())
		wear_blades(F, AIRCRAFT_BLADE_WEAR_PER_SECOND)

/// Returns why the aircraft cannot take off for its parts, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/flight_part_refusal()
	if (blades_thrust_lost())
		var/list/B = blade_frames()
		var/obj/structure/vehicleparts/frame/car/aircraft/F = B[1]
		return "The [F.blade_kind()] is broken. Swap the blades on the ground."
	if (wing_condition() <= 0)
		return "The wings are torn through. Weld them before taking off."
	// A wing still folded (vehicle_joints.dm).
	return wing_fold_refusal()

/// Returns the reason H cannot swap blades B onto this section, or null.
/obj/structure/vehicleparts/frame/car/aircraft/proc/blade_swap_refusal(obj/item/aircraft_blades/B, mob/living/human/H)
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft()
	if (!A || !blade_kind())
		return "There are no blades on this section."
	if (!istype(B) || B.blade_kind != blade_kind())
		return "Those blades don't fit a [blade_kind()]."
	if (A.airborne())
		return "She must be on the ground to swap the blades."
	if (A.engine && A.engine.on)
		return "Stop the engine first."
	if (B.condition <= blade_part_condition())
		return "The fitted blades are in no worse shape than those."
	if (istype(H) && !is_tool(H.get_inactive_hand(), TOOL_WRENCH))
		return "You need a wrench in your other hand."
	return null

/// Swaps this section's blades for B by hand. Returns TRUE when swapped.
/obj/structure/vehicleparts/frame/car/aircraft/proc/swap_blades_by(obj/item/aircraft_blades/B, mob/living/human/H)
	var/why = blade_swap_refusal(B, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts unbolting the [blade_kind()] of \the [src]..."))
	if (!do_after(H, trade_time(H, AIRCRAFT_BLADE_SWAP_TIME, "mechanic"), src) || blade_swap_refusal(B, H))
		return FALSE
	var/old = blade_part_condition()
	var/spare_type = B.type
	H.drop_from_inventory(B)
	blade_condition = B.condition
	qdel(B)
	if (old > 0)
		var/obj/item/aircraft_blades/O = new spare_type(get_turf(H))
		O.condition = old
	H.visible_message(SPAN_NOTICE("[H] bolts new blades onto \the [src][old > 0 ? "" : " and throws the broken ones away"]."))
	update_icon()
	return TRUE

// ---- Canopy ----

/// A hit on the cockpit: cracks or shatters the canopy, or wounds an exposed pilot.
/obj/structure/vehicleparts/axis/aircraft/proc/canopy_hit(obj/structure/vehicleparts/frame/car/aircraft/C, damage)
	if (!C || C != canopy_frame())
		return
	if (C.canopy_gone)
		var/mob/living/L = driver
		if (istype(L) && get_turf(L) == get_turf(C))
			L.adjustBruteLoss(max(1, round(damage / 2)))
			to_chat(L, SPAN_DANGER("A shot comes in through the open cockpit!"))
		return
	if (!prob(AIRCRAFT_CANOPY_CRACK_CHANCE))
		return
	if (C.canopy_cracked)
		C.canopy_gone = TRUE
		C.canopy_cracked = FALSE
		C.visible_message(SPAN_DANGER("The canopy of \the [C] shatters!"))
	else
		C.canopy_cracked = TRUE
		C.visible_message(SPAN_WARNING("The canopy of \the [C] cracks!"))
	refresh_airframe_icons()

/// Returns the section that draws the canopy's glass: on the light plane family the windscreen is drawn on the section ahead of the cockpit.
/obj/structure/vehicleparts/axis/aircraft/proc/canopy_glass_frame()
	var/obj/structure/vehicleparts/frame/car/aircraft/C = canopy_frame()
	if (!istype(C, /obj/structure/vehicleparts/frame/car/aircraft/cockpit))
		return C
	var/list/v = inspect_dir_vector()
	var/turf/T = locate(C.x + v[1], C.y + v[2], C.z)
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in T)
		if (F.axis == src)
			return F
	return C

/// Mends a cracked canopy with a sheet of glass. Returns TRUE when it handled the item.
/obj/structure/vehicleparts/frame/car/aircraft/proc/canopy_mend_by(obj/item/I, mob/living/human/H)
	if (!canopy_cracked || canopy_gone || !istype(I, /obj/item/stack/material/glass))
		return FALSE
	var/obj/structure/vehicleparts/axis/aircraft/A = aircraft()
	if (A && A.airborne())
		to_chat(H, SPAN_WARNING("She must be on the ground to mend her canopy."))
		return TRUE
	var/obj/item/stack/material/glass/G = I
	H.visible_message(SPAN_NOTICE("[H] starts replacing the cracked pane of \the [src]'s canopy."))
	if (!do_after(H, AIRCRAFT_CANOPY_MEND_TIME, src) || !canopy_cracked || !G.use(1))
		return TRUE
	canopy_cracked = FALSE
	A = aircraft()
	if (A)
		A.refresh_airframe_icons()
	H.visible_message(SPAN_NOTICE("[H] mends the canopy of \the [src]."))
	return TRUE

// ---- Examine ----

/// Tells user what wears on the aircraft beyond the airframe total.
/obj/structure/vehicleparts/axis/aircraft/proc/maintenance_examine(mob/user)
	for (var/group in list("wings", "tail"))
		if (!(group in airframe_groups()))
			continue
		var/band = vehicle_part_band(section_condition(group))
		if (band != "good")
			to_chat(user, SPAN_WARNING("The [group] are [band == "broken" ? "torn through" : band]."))
	var/gear = vehicle_part_band(gear_condition())
	if (gear == "worn" || gear == "failing")
		to_chat(user, SPAN_WARNING("The landing gear is [gear]."))
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in blade_frames())
		var/band = vehicle_part_band(F.blade_part_condition())
		if (band != "good")
			to_chat(user, SPAN_WARNING("The [F.blade_kind()] is [band]."))
	var/obj/structure/vehicleparts/frame/car/aircraft/C = canopy_frame()
	if (C && C.canopy_cracked && !C.canopy_gone)
		to_chat(user, SPAN_WARNING("The canopy is cracked."))

// ---- The Inspect vehicle window (vehicle_inspection.dm) ----

/obj/structure/vehicleparts/axis/aircraft/inspect_covered()
	return TRUE

/obj/structure/vehicleparts/axis/aircraft/ready_label()
	return "Ready to fly"

/obj/structure/vehicleparts/axis/aircraft/drive_needs()
	. = list()
	if (!istype(src, /obj/structure/vehicleparts/axis/aircraft/glider))
		if (!engine)
			. += "an engine"
		else
			if (engine.broken)
				. += "the engine repaired"
			if (istype(engine, /obj/structure/engine/internal))
				var/obj/structure/engine/internal/E = engine
				if (!E.fueltank)
					. += "a fuel tank"
				else if (E.fuel_start_refusal())
					. += "fuel"
			if (machine_broken_slot(engine))
				. += "a new engine part"
	if (!wheel)
		. += "a pilot's seat"
	if (landing_gear_broken())
		. += "the landing gear mended"
	for (var/group in airframe_groups())
		if (section_condition(group) <= 0)
			. += "the [group] welded"
	if (blades_thrust_lost())
		. += "new blades"

/// Returns the first section of group, for a job's place.
/obj/structure/vehicleparts/axis/aircraft/proc/group_frame(group)
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.airframe_group() == group)
			return F
	return null

/// Returns the section under the worst wheel of the landing gear, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/worst_gear_frame()
	var/obj/structure/vehicleparts/movement/worst = null
	for (var/obj/structure/vehicleparts/movement/W in wheels)
		if (!worst || W.part_condition() < worst.part_condition())
			worst = W
	return worst ? worst.connected : null

/obj/structure/vehicleparts/axis/aircraft/kind_sections(mob/user)
	var/aloft = airborne()
	var/list/sections = list()
	var/list/rows = engine_rows()
	sections += list(panel_section("Engine, fuel and seat", rows = rows))
	rows = list()
	for (var/group in list("fuselage", "wings", "tail"))
		if (!(group in airframe_groups()))
			continue
		var/c = section_condition(group)
		var/band = vehicle_part_band(c)
		rows += list(panel_row(capitalize(group), band == "broken" ? "Torn through" : "[capitalize(band)] ([round(c)]%)", band == "good" ? "good" : "warn", c < 100 ? list(panel_button("Weld", "job", job_id("weld_airframe", group_frame(group)))) : null))
	var/gear = gear_condition()
	var/gear_band = vehicle_part_band(gear)
	rows += list(panel_row("Landing gear", gear_band == "broken" ? "Broken" : "[capitalize(gear_band)] ([round(gear)]%)", gear_band == "good" ? "good" : "warn", gear_band != "good" ? list(panel_button("Mend", "job", job_id("mend_gear", worst_gear_frame()))) : null))
	sections += list(panel_section("Airframe", rows = rows))
	rows = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in blade_frames())
		var/c = F.blade_part_condition()
		var/band = vehicle_part_band(c)
		var/col = frame_col(F)
		rows += list(panel_row(capitalize("[col ? "[col] " : ""][F.blade_kind()]"), band == "broken" ? "Broken" : "[capitalize(band)] ([round(c)]%)", band == "good" ? "good" : "warn", c < 100 ? list(panel_button("Replace", "job", job_id("swap_blades", F))) : null))
	var/obj/structure/vehicleparts/frame/car/aircraft/C = canopy_frame()
	if (istype(C))
		if (C.canopy_gone)
			rows += list(panel_row("Canopy", "Gone: the pilot is open to fire", "warn", list(panel_button("Refit", "job", job_id("refit_canopy", C)))))
		else if (C.canopy_cracked)
			rows += list(panel_row("Canopy", "Cracked", "warn", list(panel_button("Mend", "job", job_id("mend_canopy", C)))))
		else
			rows += list(panel_row("Canopy", "Whole", "good"))
	if (rows.len)
		sections += list(panel_section("Blades and canopy", rows = rows))
	for (var/side in list("front", "left", "right", "back"))
		rows = body_rows(side, TRUE)
		if (rows.len)
			sections += list(panel_section("Body: [side == "back" ? "rear" : side][side == "left" || side == "right" ? " side" : ""]", rows = rows))
	if (aloft)
		// In flight the window shows condition only.
		for (var/list/S in sections)
			S["notes"] = list("In flight: land to work on her.")
			for (var/list/R in S["rows"])
				R -= "buttons"
	return sections

/obj/structure/vehicleparts/axis/aircraft/all_jobs(mob/living/human/H)
	. = list()
	if (airborne())
		return
	var/datum/vehicle_jobs/probe = new(H, src)
	if (engine && engine.broken)
		. += list(list("repair_engine", null, null))
	if (engine && istype(engine, /obj/structure/engine/internal))
		var/obj/structure/engine/internal/E = engine
		if (!E.fueltank)
			. += list(list("fit_tank", null, null))
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/T in inspect_tanks())
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in T.loc
		for (var/i = 1 to T.holes)
			. += list(list("patch_tank", F, null))
	if (!wheel)
		. += list(list("fit_seat", null, null))
	for (var/group in airframe_groups())
		var/list/D = section_damages()
		var/passes = round((D[group] || 0) / AIRFRAME_WELD_REPAIR, 1)
		if ((D[group] || 0) > 0)
			passes = max(1, passes)
		for (var/i = 1 to passes)
			. += list(list("weld_airframe", group_frame(group), null))
	if (gear_condition() < AIRFRAME_PART_WORN)
		. += list(list("mend_gear", worst_gear_frame(), null))
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in blade_frames())
		if (F.blade_part_condition() < AIRFRAME_PART_WORN)
			. += list(list("swap_blades", F, null))
	var/obj/structure/vehicleparts/frame/car/aircraft/C = canopy_frame()
	if (istype(C) && (C.canopy_gone || C.canopy_cracked))
		. += list(list(C.canopy_gone ? "refit_canopy" : "mend_canopy", C, null))
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/side in F.worn_wall_sides())
			. += list(list("mend_wall", F, side))
	var/list/doable = list()
	for (var/list/job in .)
		if (!probe.missing(job))
			doable += list(job)
	qdel(probe)
	return doable

/// Returns spare blades of kind the worker can reach in better shape than condition, or null.
/datum/vehicle_jobs/proc/spare_blades(kind, condition)
	for (var/obj/item/aircraft_blades/B in sources())
		if (B.blade_kind == kind && B.condition > condition)
			return B
	for (var/obj/item/aircraft_blades/B in range(VEHICLE_SPARE_BLADES_REACH, worker))
		if (B.blade_kind == kind && B.condition > condition && !storey_out_of_reach(worker, B))
			return B
	return null

/obj/structure/vehicleparts/axis/aircraft/extra_job_missing(list/job, datum/vehicle_jobs/Q)
	var/kind = job[1]
	var/obj/structure/vehicleparts/frame/car/aircraft/F = job[2]
	if (!(kind in list("weld_airframe", "mend_gear", "swap_blades", "mend_canopy", "refit_canopy")))
		return null
	if (airborne())
		return "to be on the ground"
	switch (kind)
		if ("weld_airframe", "mend_gear")
			return Q.find_item(null, TOOL_WELDER) ? null : "a welding tool"
		if ("swap_blades")
			if (!istype(F) || !F.blade_kind())
				return "blades to swap"
			if (engine && engine.on)
				return "the engine stopped"
			if (!Q.spare_blades(F.blade_kind(), F.blade_part_condition()))
				return F.blade_kind() == "rotor" ? "spare rotor blades" : "a spare propeller"
			return Q.find_item(null, TOOL_WRENCH) ? null : "a wrench"
		if ("mend_canopy")
			return Q.find_item(/obj/item/stack/material/glass) ? null : "a glass sheet"
		if ("refit_canopy")
			for (var/obj/item/stack/material/glass/G in Q.sources())
				if (G.amount >= 2)
					return null
			return "two glass sheets"
	return null

/obj/structure/vehicleparts/axis/aircraft/extra_do_job(list/job, datum/vehicle_jobs/Q)
	var/kind = job[1]
	var/obj/structure/vehicleparts/frame/car/aircraft/F = job[2]
	var/mob/living/human/H = Q.worker
	if (!istype(F) || !H)
		return FALSE
	switch (kind)
		if ("weld_airframe")
			var/obj/item/W = Q.find_item(null, TOOL_WELDER)
			var/before = airframe_damage
			if (before <= 0 || !Q.ready_hands(W))
				return FALSE
			F.attackby(W, H)
			return airframe_damage < before
		if ("mend_gear")
			var/obj/item/W = Q.find_item(null, TOOL_WELDER)
			if (!F.mwheel || !Q.ready_hands(W))
				return FALSE
			return F.mwheel.weld_mend(W, H)
		if ("swap_blades")
			var/obj/item/aircraft_blades/B = Q.spare_blades(F.blade_kind(), F.blade_part_condition())
			var/obj/item/W = Q.find_item(null, TOOL_WRENCH, B)
			if (!B || !Q.ready_hands(B, W))
				return FALSE
			return F.swap_blades_by(B, H)
		if ("mend_canopy", "refit_canopy")
			var/obj/item/stack/material/glass/G = Q.find_item(/obj/item/stack/material/glass)
			if (!Q.ready_hands(G))
				return FALSE
			F.canopy_refit(G, H)
			return !F.canopy_gone && !F.canopy_cracked
	return FALSE

#undef AIRFRAME_PART_FULL
#undef AIRFRAME_PART_WORN
#undef AIRFRAME_PART_FAILING
#undef AIRFRAME_SECTION_STRENGTH
#undef AIRFRAME_WELD_REPAIR
#undef AIRCRAFT_BLADE_WEAR_PER_SECOND
#undef AIRCRAFT_BLADE_HIT_CHANCE
#undef AIRCRAFT_BLADE_HIT_WEAR
#undef AIRCRAFT_BLADE_SWAP_TIME
#undef AIRCRAFT_GEAR_RUNWAY_WEAR
#undef AIRCRAFT_GEAR_FIELD_WEAR
#undef AIRCRAFT_GEAR_ROUGH_WEAR
#undef AIRCRAFT_CANOPY_CRACK_CHANCE
#undef AIRCRAFT_CANOPY_MEND_TIME
#undef VEHICLE_SPARE_BLADES_REACH
