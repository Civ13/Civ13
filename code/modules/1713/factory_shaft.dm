// Factory belts on shaft power (torque networks PR 6, Val 2026-12-06).
//
// A shaft belt drive runs belts from a line shaft or a prime mover instead of
// a cable, and a geared feeder arm swings off a shaft. Each is a load on the
// drive like any workshop machine: it needs a minimum torque before it turns
// and draws power while it does, and a shaft belt drive needs more of both the
// more cargo its belts carry. Short of power the belts run slower and the arm
// swings slower; short of torque they stall. Canvas belts and the bucket
// elevator bring belt lines to the mill age, and the shaft gauge reads a
// drive's torque and load at a glance.
//
// Nothing here ticks on its own: the drives and arms already step with the
// factory belt process, and they ask the shaft every FACTORY_SHAFT_CHECK. A
// real step (wear on the shaft's parts, engines billed) happens at most every
// FACTORY_SHAFT_REAL_STEP and only while there is work.

#define FACTORY_SHAFT_CHECK 50 // deciseconds between looks at the shaft
#define FACTORY_SHAFT_REAL_STEP 600 // deciseconds between real (wearing, billing) steps
#define FACTORY_SHAFT_DRIVE_TORQUE 200 // Nm an empty shaft belt drive needs
#define FACTORY_SHAFT_CARGO_TORQUE 40 // Nm more for each item on its belts
#define FACTORY_SHAFT_CARGO_CAP 50 // items past which the load grows no more
#define FACTORY_SHAFT_CARGO_PER_DRAW 8 // items on its belts per extra unit of draw
#define FACTORY_SHAFT_MIN_SHARE 0.25 // slowest an arm short of power swings, as a share of full speed
#define FACTORY_SHAFT_TILE_SLOTS 4 // slot moves that carry an item across a tile and off it

/// Returns the share of full speed a shaft load runs at (0 when it stalls or
/// nothing drives it), from a mechanical_drive_load() list.
/proc/factory_shaft_share(list/load)
	if (load[DRIVE_LOAD_BEST] >= 1 || load[DRIVE_LOAD_STALLED])
		return 0
	return min(1, load[DRIVE_LOAD_POWER] / max(1, load[DRIVE_LOAD_DRAW]))

//////////////////////////////////////////////////////////////////////////////
// Shaft belt drive

/obj/structure/factory_drive/shaft
	name = "shaft belt drive"
	desc = "A timber gearbox with a wide belt drum. Fasten it beside a line shaft or a prime mover and switch it on, and every belt within five tiles runs off the shaft. It needs more torque the more its belts carry; short of power its belts run slower."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "shaft_belt_drive"
	flammable = TRUE
	powerneeded = 0
	drive_range = 5
	drive_draw = 0
	drive_torque_min = FACTORY_SHAFT_DRIVE_TORQUE
	var/tmp/shaft_share = 0
	var/tmp/shaft_next_check = 0
	var/tmp/shaft_next_real = 0

/obj/structure/factory_drive/shaft/persistence_runtime_var(key)
	if (key == "shaft_share" || key == "shaft_next_check" || key == "shaft_next_real")
		return TRUE
	return ..()

/obj/structure/factory_drive/shaft/update_icon()
	icon_state = (on && powered) ? "shaft_belt_drive_on" : "shaft_belt_drive"

/obj/structure/factory_drive/shaft/examine(mob/user, distance)
	..(user, distance)
	if (on)
		to_chat(user, SPAN_NOTICE("For the [shaft_cargo()] items on its belts it needs [drive_torque_min] Nm and [mechanical_kw_text(drive_draw)][powered ? ", and runs them at [round(shaft_share * 100)]% speed" : ""]."))

/obj/structure/factory_drive/shaft/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		to_chat(user, SPAN_WARNING("\The [src] runs off a shaft, not a cable. Fasten it beside a line shaft or a prime mover."))
		return
	return ..()

/obj/structure/factory_drive/shaft/attack_hand(mob/user)
	..()
	shaft_next_check = 0

/obj/structure/factory_drive/shaft/drive_stop()
	..()
	drive_draw = 0
	shaft_share = 0

// Four slots cross a tile, so a belt never needs more than that a step; short
// of power it gets fewer and takes more than a step a tile.
/obj/structure/factory_drive/shaft/belt_slots(base)
	return max(1, round(min(base, FACTORY_SHAFT_TILE_SLOTS) * shaft_share))

// Loose items on a belt's tile count, up to the four it carries, so cargo
// waiting on a belt that has not run yet is reckoned too.
/// Returns how many items lie on the belts this drive runs.
/obj/structure/factory_drive/shaft/proc/shaft_cargo()
	. = 0
	for (var/obj/structure/factory_belt/B in range(drive_range, src))
		var/on_belt = 0
		for (var/obj/item/I in storey_contents(B.loc, B))
			if (factory_belt_cargo_item(I) && ++on_belt >= FACTORY_SHAFT_TILE_SLOTS)
				break
		. += on_belt

/// Sets this drive's torque and draw on the shaft for the cargo it carries.
/obj/structure/factory_drive/shaft/proc/shaft_set_load(items)
	drive_torque_min = FACTORY_SHAFT_DRIVE_TORQUE + FACTORY_SHAFT_CARGO_TORQUE * min(items, FACTORY_SHAFT_CARGO_CAP)
	drive_draw = 1 + round(min(items, FACTORY_SHAFT_CARGO_CAP) / FACTORY_SHAFT_CARGO_PER_DRAW)

/obj/structure/factory_drive/shaft/drive_step()
	if (!on || !anchored || !isturf(loc) || machine_broken_slot(src))
		drive_stop()
		update_icon()
		return
	if (world.time < shaft_next_check)
		return
	shaft_next_check = world.time + FACTORY_SHAFT_CHECK
	var/items = shaft_cargo()
	shaft_set_load(items)
	var/real = items && world.time >= shaft_next_real
	if (real)
		shaft_next_real = world.time + FACTORY_SHAFT_REAL_STEP
		mechanical_drive_wear(list(src))
	shaft_share = factory_shaft_share(mechanical_drive_load(src, real))
	var/was_powered = powered
	powered = shaft_share > 0
	if (powered == was_powered)
		return
	if (powered)
		factory_powered_drives |= src
		for (var/obj/structure/factory_belt/B in range(drive_range, src))
			B.belt_wake()
	else
		factory_powered_drives -= src
	update_icon()

//////////////////////////////////////////////////////////////////////////////
// Geared feeder arm

/obj/structure/factory_arm/geared
	name = "geared feeder arm"
	desc = "A swing arm on a geared turntable. Fasten it beside a line shaft or a prime mover and switch it on: it lifts one item at a time from the tile behind it and sets it down on the tile in front. Short of power it swings slower. While it is off, use the Rotate verbs to turn it, or a wrench to fasten or unfasten it."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "geared_arm"
	powerneeded = 0
	swing_time = 30
	drive_draw = 0
	drive_torque_min = 300
	var/tmp/shaft_share = 0
	var/tmp/shaft_next_check = 0
	var/tmp/shaft_next_real = 0

/obj/structure/factory_arm/geared/persistence_runtime_var(key)
	if (key == "shaft_share" || key == "shaft_next_check" || key == "shaft_next_real")
		return TRUE
	return ..()

/obj/structure/factory_arm/geared/update_icon()
	icon_state = (on && powered) ? "geared_arm_on" : "geared_arm"

/obj/structure/factory_arm/geared/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		to_chat(user, SPAN_WARNING("\The [src] runs off a shaft, not a cable. Fasten it beside a line shaft or a prime mover."))
		return
	return ..()

/obj/structure/factory_arm/geared/arm_stop()
	..()
	drive_draw = 0
	shaft_share = 0
	shaft_next_check = 0

/obj/structure/factory_arm/geared/arm_power()
	if (machine_broken_slot(src))
		shaft_share = 0
		return FALSE
	drive_draw = 1
	if (world.time >= shaft_next_check)
		shaft_next_check = world.time + FACTORY_SHAFT_CHECK
		var/real = world.time >= shaft_next_real
		if (real)
			shaft_next_real = world.time + FACTORY_SHAFT_REAL_STEP
			mechanical_drive_wear(list(src))
		shaft_share = factory_shaft_share(mechanical_drive_load(src, real))
	return shaft_share > 0

/obj/structure/factory_arm/geared/arm_swing_time()
	return round(swing_time / max(FACTORY_SHAFT_MIN_SHARE, shaft_share))

//////////////////////////////////////////////////////////////////////////////
// Canvas belt: the mill-age belt, half the speed of a steel one.

/obj/structure/factory_belt/canvas
	name = "canvas belt"
	desc = "A sailcloth belt stretched over wooden rollers. It carries loose items toward the arrow at half the pace of a steel belt, a tile every two seconds, and needs a running belt drive nearby. Use a wrench to turn it."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "canvas_belt"
	flammable = TRUE
	belt_slot_speed = 2
	assembly_type = /obj/item/factory_belt_assembly/canvas

/obj/item/factory_belt_assembly/canvas
	name = "canvas belt assembly"
	desc = "A rolled sailcloth belt on its rollers. Use it on an adjacent floor tile to lay a belt that runs away from you."
	color = "#d8c8a0"
	belt_type = /obj/structure/factory_belt/canvas

//////////////////////////////////////////////////////////////////////////////
// Bucket elevator: a belt of buckets that lifts what reaches it to the level
// above, onto a belt, into a machine or crate, or onto the floor there.

/obj/structure/factory_belt/bucket_elevator
	name = "bucket elevator"
	desc = "A timber leg with a belt of buckets inside. Whatever reaches its hopper, from a belt or an arm on any side, is lifted to the level above and set on the belt, machine or crate there, or on the floor. It needs a running belt drive nearby."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "bucket_elevator"
	density = TRUE
	layer = 3
	flammable = TRUE
	belt_slot_speed = 2
	takes_any_side = TRUE
	assembly_type = /obj/item/factory_belt_assembly/bucket_elevator

/obj/structure/factory_belt/bucket_elevator/entry_slot(from_dir)
	return 1

/obj/structure/factory_belt/bucket_elevator/examine(mob/user, distance)
	..(user, distance)
	if (!GetAbove(src))
		to_chat(user, SPAN_WARNING("There is no level above it to lift to."))

/// Returns the turf the elevator lifts to, or null.
/obj/structure/factory_belt/bucket_elevator/proc/lift_turf()
	return GetAbove(src)

/obj/structure/factory_belt/bucket_elevator/export_to(obj/item/I, d)
	var/turf/T = lift_turf()
	if (!T || T.density || istype(T, /turf/floor/broken_floor))
		return FALSE
	var/obj/structure/factory_belt/next = storey_locate(/obj/structure/factory_belt, T, src)
	if (next)
		return hand_to_belt(I, next, 0)
	for (var/obj/O in storey_contents(T, src))
		if (istype(O, /obj/item) || O.factory_accepts(I, 0) <= 0)
			continue
		if (O.factory_insert(I, 0) <= 0)
			continue
		if (QDELETED(I) || I.loc != loc)
			cargo[cargo.len] = null
			factory_reset_cargo_offset(I)
		return TRUE
	for (var/atom/movable/AM in storey_contents(T, src))
		if (AM.density)
			return FALSE
	if (!factory_place_on_turf(I, T))
		return FALSE
	cargo[cargo.len] = null
	factory_reset_cargo_offset(I)
	return TRUE

/obj/item/factory_belt_assembly/bucket_elevator
	name = "bucket elevator assembly"
	desc = "The knocked-down leg of a bucket elevator. Use it on an adjacent floor tile to stand it there, hopper toward you; it lifts to the level above."
	icon = 'icons/obj/transmission.dmi'
	icon_state = "bucket_elevator"
	belt_type = /obj/structure/factory_belt/bucket_elevator
	lay_backwards = TRUE

//////////////////////////////////////////////////////////////////////////////
// Shaft gauge: a length of iron shaft with a dial that reads the drive.

/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge
	name = "shaft gauge"
	desc = "A length of iron line shaft carrying a brass dial. Tap the glass to read the drive it is part of: the torque it gives and how much of it the machines take. The needle stands in the red when a machine stalls."
	icon_state = "shaft_gauge_0"

/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge/after_load()
	..()
	icon_state = "shaft_gauge_0"

/// Moves the needle to the drive's load and returns that load.
/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge/proc/read_gauge()
	var/list/load = mechanical_drive_load(src, FALSE)
	var/level = 0
	if (load[DRIVE_LOAD_STALL_COUNT])
		icon_state = "shaft_gauge_stall"
		return load
	if (load[DRIVE_LOAD_BEST] < 1 && load[DRIVE_LOAD_TORQUE] > 0)
		level = clamp(round(4 * load[DRIVE_LOAD_TORQUE_USED] / load[DRIVE_LOAD_TORQUE], 1), 0, 4)
	icon_state = "shaft_gauge_[level]"
	return load

/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge/examine(mob/user, distance)
	..(user, distance)
	read_gauge()

/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge/attack_hand(mob/living/human/H)
	if (!istype(H) || !anchored)
		return ..()
	var/list/load = read_gauge()
	if (load[DRIVE_LOAD_BEST] >= 1)
		to_chat(H, SPAN_NOTICE("The needle rests at nought: nothing turns this shaft."))
		return
	to_chat(H, SPAN_NOTICE("You tap the glass. The needle reads [load[DRIVE_LOAD_TORQUE_USED]] of [load[DRIVE_LOAD_TORQUE]] Nm."))
	mechanical_drive_report(load, H)

#undef FACTORY_SHAFT_CHECK
#undef FACTORY_SHAFT_REAL_STEP
#undef FACTORY_SHAFT_DRIVE_TORQUE
#undef FACTORY_SHAFT_CARGO_TORQUE
#undef FACTORY_SHAFT_CARGO_CAP
#undef FACTORY_SHAFT_CARGO_PER_DRAW
#undef FACTORY_SHAFT_MIN_SHARE
#undef FACTORY_SHAFT_TILE_SLOTS
