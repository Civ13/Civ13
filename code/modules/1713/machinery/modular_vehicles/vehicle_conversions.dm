// ============================================================
// Conversions: car to tank and back (docs/vehicle-maintenance.md, part 4c)
// ------------------------------------------------------------
// A hand-built car becomes a tank in three jobs, all by hand or from the
// Inspect vehicle window:
//
// - Axis swap: with the vehicle stopped, its engine off and at least one
//   corner on a jack, a loose axis of the other kind (a heavy axis for a car,
//   a car axis for a heavy vehicle) standing beside it takes the old one's
//   place. The vehicle is taken apart and assembled again round the new axis
//   in the same facing, keeping its name, paint, battery, key and sheet tag;
//   the old axis is left loose where the new one stood. The heavy axis
//   carries 2500 weight, is slower and crushes what it drives over, and its
//   crew leave by the hatch: all the rules the heavy axis already has.
// - Armour plates bolt onto open outer sides of a heavy vehicle, like body
//   panels (vehicle_body_parts.dm), and give the armour of the stock tank
//   wall. Plates a player fitted come off again with a wrench; a stock tank's
//   own armour does not.
// - Turret: a built tank turret beside a heavy vehicle is set on its middle
//   frame with any loose tank cannon, machine gun and crew seats beside it,
//   and fitted (vehicle_turret.dm, fit_parts()). It is drawn centred on the
//   hull (centre_turret()).
// - Gun mount: a jeep, car or truck takes a gun mount instead, the way a
//   technical carries its gun, with a loose emplaced machine gun and a
//   gunner's seat beside it. A roof gun mount is a ring over a sunroof cut in
//   the middle of the roof: the gun and the gunner stand up through the
//   hatch, and the roof stays on. A rear gun mount is a pintle clamped to the
//   back of the vehicle, centred across it, with the gun over the tailgate;
//   the back row becomes an open bed and the gunner stands in it, forward of
//   the gun. Either gun draws above the roof.
// ============================================================

#define VEHICLE_SWAP_TIME (20 SECONDS)
#define VEHICLE_TURRET_TIME (10 SECONDS)
#define VEHICLE_CONVERT_REACH 2
// A fitted gun mount, and the gunner standing at it, draw over the roof (9.9 to 11) and under deck riders (11.5).
#define GUN_MOUNT_LAYER 11.3
#define GUN_MOUNT_GUNNER_LAYER 11.25
#define GUN_MOUNT_GUNNER_OVER_LAYER 11.35
#define GUN_MOUNT_HATCH_LAYER 11.05
// How far a rear mount's pintle sits behind the middle of the back row, in pixels.
#define GUN_MOUNT_REAR_PUSH 14
// Where the gunner stands from the gun, in pixels along the vehicle: forward of a rear gun, inside the
// back; just behind a roof gun, in the hatch.
#define GUN_MOUNT_REAR_GUNNER_AHEAD 12
#define GUN_MOUNT_ROOF_GUNNER_BEHIND 4

/obj/item/vehicle_body_part/armour_plate
	name = "armour plate"
	desc = "A thick rolled steel plate drilled for bolts. It goes on an open side of a heavy vehicle and gives the cover of a tank's own armour. Hold it with a wrench in your other hand and use it on the frame."
	icon_state = "armour_plate"
	default_wall = "c_armoredwall"

/obj/structure/vehicleparts/frame
	// Sides holding armour plates a player bolted on; only these come off.
	var/list/plated = null

/// Returns TRUE when this frame's vehicle takes armour plates: a heavy axis.
/obj/structure/vehicleparts/frame/proc/armour_allowed()
	return istype(axis, /obj/structure/vehicleparts/axis/heavy)

// ------------------------------------------------------------ axis swap

/// Returns TRUE when A is a heavy axis.
/proc/vehicle_axis_heavy(obj/structure/vehicleparts/axis/A)
	return istype(A, /obj/structure/vehicleparts/axis/heavy)

/// Returns a loose, unassembled axis of the other kind beside this vehicle, or null.
/obj/structure/vehicleparts/axis/proc/swap_candidate()
	var/want_heavy = !vehicle_axis_heavy(src)
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/vehicleparts/axis/N in range(VEHICLE_CONVERT_REACH, F))
			if (N == src || N.components.len)
				continue
			if (!istype(N, /obj/structure/vehicleparts/axis/car) && !istype(N, /obj/structure/vehicleparts/axis/heavy))
				continue
			if (vehicle_axis_heavy(N) == want_heavy)
				return N
	return null

/// Returns why H cannot swap this vehicle's axis for N, or null.
/obj/structure/vehicleparts/axis/proc/swap_refusal(obj/structure/vehicleparts/axis/N, mob/living/human/H)
	if (!uses_starter())
		return "only cars and heavy vehicles change axis"
	if (!N)
		return "set a loose [vehicle_axis_heavy(src) ? "car" : "heavy"] axis beside it first"
	var/why = take_apart_refusal(H)
	if (why)
		return why
	if (!jacked_frame())
		return "put a jack under it first"
	return null

/// Swaps this vehicle onto axis N in the same facing. Returns null on success, or why it could not.
/obj/structure/vehicleparts/axis/proc/swap_axis(obj/structure/vehicleparts/axis/N)
	var/facing = dir
	var/turf/here = get_turf(src)
	var/turf/there = get_turf(N)
	if (!here || !there)
		return "there is no room"
	var/old_name = name
	var/old_color = color
	take_apart()
	N.forceMove(here)
	forceMove(there)
	N.name = old_name
	N.color = old_color
	var/why = N.assemble(facing)
	if (why)
		N.take_apart()
		N.name = initial(N.name)
		N.color = initial(N.color)
		N.forceMove(there)
		forceMove(here)
		name = old_name
		color = old_color
		assemble(facing)
		return why
	N.battery_charge = battery_charge
	battery_charge = initial(battery_charge)
	N.vehicle_sheet_code = vehicle_sheet_code
	vehicle_sheet_code = null
	if (keyed_vehicle_id)
		N.keyed_vehicle_id = keyed_vehicle_id
		N.key_generation = key_generation
		keyed_vehicle_id = null
		key_generation = 0
		if (N.engine)
			SET_LAZY_ON(N.engine, key_axis, N)
	name = initial(name)
	color = initial(color)
	if (GLOB.nanomanager)
		GLOB.nanomanager.close_uis(src)
	return null

/// H swaps this vehicle onto the loose axis beside it. Returns the new axis, or null.
/obj/structure/vehicleparts/axis/proc/swap_axis_by(mob/living/human/H)
	var/obj/structure/vehicleparts/axis/N = swap_candidate()
	var/why = swap_refusal(N, H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't change its axis: [why]."))
		return null
	H.visible_message(SPAN_NOTICE("[H] starts changing \the [src] onto \the [N]."))
	if (!do_after(H, trade_time(H, VEHICLE_SWAP_TIME, "mechanic"), src) || QDELETED(N) || swap_refusal(N, H))
		return null
	why = swap_axis(N)
	if (why)
		to_chat(H, SPAN_WARNING("It would not go back together on \the [N]: [why]. It is back on its old axis."))
		return null
	log_game("[key_name(H)] changed the vehicle [N.name] onto a [vehicle_axis_heavy(N) ? "heavy" : "car"] axis at [N.x],[N.y],[N.z].")
	H.visible_message(SPAN_NOTICE("[H] changes \the [N] onto its new axis."))
	return N

// ------------------------------------------------------------ turret

// ------------------------------------------------------------ gun mount

/obj/structure/turret/built/gun_mount
	name = "roof gun mount"
	desc = "A steel ring with a pintle, for a sunroof cut through the middle of a jeep's, car's or truck's roof. Set it beside the vehicle with an emplaced machine gun and a gunner's seat, then fit it from the Inspect vehicle window: the gunner stands up through the hatch and the roof stays on."
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "gun_mount"
	turret_icon = ""
	// Unfitted only: once fitted, place_gunner_seat() stands the gunner inside the vehicle.
	gunner_x = 0
	gunner_y = -8
	rotation_speed = 0.2
	/// "roof": over a sunroof in the middle of the roof. "rear": on a pintle at the back.
	var/placement = "roof"

/obj/structure/turret/built/gun_mount/rear
	name = "rear gun mount"
	desc = "A steel pintle on a clamp that bolts to the back of a jeep, car or truck. Set it beside the vehicle with an emplaced machine gun and a gunner's seat, then fit it from the Inspect vehicle window: the gun sits over the tailgate, centred, and the back becomes an open bed the gunner stands in."
	icon_state = "gun_mount_rear"
	placement = "rear"

/obj/structure/turret/built/gun_mount/lacking()
	. = list()
	if (!turret_machine_gun())
		. += "an emplaced machine gun"
	if (!gunner_seat)
		. += "a gunner's seat"

/obj/structure/turret/built/gun_mount/fit()
	. = ..()
	// A pintle carries a machine gun, never a tank cannon.
	var/turf/T = get_turf(src)
	for (var/obj/structure/cannon/modern/tank/C in weapons)
		weapons -= C
		C.forceMove(T)
		.--
	update_icon()

/obj/structure/turret/built/gun_mount/update_icon()
	..()
	underlays.Cut()
	var/fitted = !!(locate(/obj/structure/vehicleparts/frame) in loc)
	layer = fitted ? GUN_MOUNT_LAYER : initial(layer)
	var/obj/item/weapon/gun/projectile/automatic/stationary/G = turret_machine_gun()
	if (!G)
		icon = initial(icon)
		icon_state = initial(icon_state)
		return
	// The gun on its mount, drawn as a pintle-mounted gun of its kind (no tripod or carriage),
	// over a hatch ring on the roof or a pintle clamp on the back. The gun turns with its
	// aim; the ring or clamp turns with the vehicle, so each heading has its own one-way state.
	icon = 'icons/obj/vehicles/vehicle_maintenance.dmi'
	icon_state = "mounted_[gun_mount_family(G)]"
	var/obj/structure/vehicleparts/frame/F = locate() in loc
	var/heading = lowertext(dir2text(F ? F.dir : SOUTH))
	// Aimed north the gun's breech would cover the head of the gunner standing in the hatch behind it.
	var/mob/living/human/H = gunner_seat ? gunner_seat.buckled_mob : null
	if (placement == "roof" && istype(H) && !isnull(H.gun_mount_old_layer))
		H.draw_at_layer(dir == NORTH ? GUN_MOUNT_GUNNER_OVER_LAYER : GUN_MOUNT_GUNNER_LAYER)
	if (placement == "roof")
		underlays += image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="sunroof_ring_[heading]", layer=fitted ? GUN_MOUNT_HATCH_LAYER : FLOAT_LAYER)
	else
		underlays += image(icon='icons/obj/vehicles/vehicle_maintenance.dmi', icon_state="gun_mount_rear_[heading]", layer=fitted ? GUN_MOUNT_HATCH_LAYER : FLOAT_LAYER)

/// Returns which mounted-gun sprite stands for G: "heavy" (12.7 mm), "water" (water-cooled),
/// "autocannon", "gatling" or "medium".
/proc/gun_mount_family(obj/item/weapon/gun/projectile/automatic/stationary/G)
	if (istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/m2browning) || istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/dshk) || istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/nsvt))
		return "heavy"
	if (istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/maxim) || istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/mg08) || istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/vickers))
		return "water"
	if (istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/autocannon) || istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/solothurn))
		return "autocannon"
	if (istype(G, /obj/item/weapon/gun/projectile/automatic/stationary/gatling))
		return "gatling"
	return "medium"

// The gunner stands inside the vehicle whichever way the gun points: in the
// hatch just behind a roof gun, or in the back, forward of a rear gun.
/obj/structure/turret/built/gun_mount/place_gunner_seat(obj/structure/bed/chair/gunner/S)
	var/obj/structure/vehicleparts/frame/F = locate() in loc
	if (!F)
		return
	var/fx = (F.dir & EAST) ? 1 : ((F.dir & WEST) ? -1 : 0)
	var/fy = (F.dir & NORTH) ? 1 : ((F.dir & SOUTH) ? -1 : 0)
	var/ahead = placement == "rear" ? GUN_MOUNT_REAR_GUNNER_AHEAD : -GUN_MOUNT_ROOF_GUNNER_BEHIND
	S.pixel_x = pixel_x + fx * ahead
	S.pixel_y = pixel_y + fy * ahead

// The gunner stands at the mount, over the roof: raised while seated, put back when they leave.
/mob/living/human/var/tmp/gun_mount_old_layer = null

/// Returns the mask state that hides this human below a roof gun mount's or turret's hatch, or null.
/mob/living/human/proc/gun_hatch_mask_state()
	return in_roof_hatch() ? "gunner_hatch_mask" : null

/obj/structure/turret/built/gun_mount/gunner_seat_changed(mob/living/seated, mob/living/left)
	var/mob/living/human/H = left
	if (istype(H) && !isnull(H.gun_mount_old_layer))
		H.draw_at_layer(H.gun_mount_old_layer)
		H.gun_mount_old_layer = null
		H.update_fire(1)
	H = seated
	// Only through a sunroof: at a rear mount the gunner stands down in the open bed.
	if (placement == "roof" && istype(H) && (locate(/obj/structure/vehicleparts/frame) in loc))
		if (isnull(H.gun_mount_old_layer))
			H.gun_mount_old_layer = creature_depth_true_layer(H)
		H.draw_at_layer(dir == NORTH ? GUN_MOUNT_GUNNER_OVER_LAYER : GUN_MOUNT_GUNNER_LAYER)
		// Only the upper body shows above the hatch (gunner_hatch_mask through the water mask, update_icons.dm).
		H.update_fire(1)

/// Returns the frame a gun mount goes on: the middle frame for a roof mount, else the rear frame nearest the centre line.
/obj/structure/vehicleparts/axis/proc/mount_frame(placement = "rear")
	if (placement == "roof")
		return middle_frame()
	var/across = (dir == EAST || dir == WEST)
	var/sum = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		sum += across ? F.y : F.x
		n++
	if (!n)
		return null
	var/obj/structure/vehicleparts/frame/best = null
	var/best_d = 1000
	for (var/obj/structure/vehicleparts/frame/F in components)
		if (frame_row(F) != "rear")
			continue
		var/d = abs((across ? F.y : F.x) - sum / n)
		if (d < best_d)
			best_d = d
			best = F
	return best ? best : middle_frame()

/// Returns a built tank turret standing on this vehicle's frames, or null.
/obj/structure/vehicleparts/axis/proc/fitted_turret()
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/obj/structure/turret/built/B = locate() in get_turf(F) // any storey: a vehicle's parts share its frame's tile
		if (B)
			return B
	return null

/// Returns any turret, built or factory fitted, standing on this vehicle's frames, or null.
/obj/structure/vehicleparts/axis/proc/carried_turret()
	. = fitted_turret()
	if (.)
		return
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/obj/structure/turret/T = locate() in get_turf(F) // any storey: a vehicle's parts share its frame's tile
		if (T)
			return T
	return null

/// Returns the turret a crew seat already belongs to, or null.
/proc/seat_turret(obj/structure/bed/chair/C)
	if (istype(C, /obj/structure/bed/chair/gunner))
		var/obj/structure/bed/chair/gunner/G = C
		return G.turret
	if (istype(C, /obj/structure/bed/chair/loader))
		var/obj/structure/bed/chair/loader/L = C
		return L.turret
	if (istype(C, /obj/structure/bed/chair/commander))
		var/obj/structure/bed/chair/commander/K = C
		return K.turret
	return null

/// Returns the frame nearest the middle of the vehicle, where a turret goes.
/obj/structure/vehicleparts/axis/proc/middle_frame()
	var/sx = 0
	var/sy = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		sx += F.x
		sy += F.y
		n++
	if (!n)
		return null
	var/obj/structure/vehicleparts/frame/best = null
	var/best_d = 1000
	for (var/obj/structure/vehicleparts/frame/F in components)
		var/d = abs(F.x - sx / n) + abs(F.y - sy / n)
		if (d < best_d)
			best_d = d
			best = F
	return best

/// Returns a loose structure of type path beside this vehicle that nobody uses, or null.
/obj/structure/vehicleparts/axis/proc/loose_beside(path)
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/S in range(VEHICLE_CONVERT_REACH, F))
			if (!istype(S, path))
				continue
			// A built turret stands anchored on its own; it is loose when no vehicle carries it.
			if (istype(S, /obj/structure/turret/built))
				if (locate(/obj/structure/vehicleparts/frame) in get_turf(S))
					continue
			else if (S.anchored)
				continue
			if (istype(S, /obj/structure/bed/chair))
				var/obj/structure/bed/chair/C = S
				if (C.buckled_mob || seat_turret(C))
					continue
			return S
	return null

/// Returns why H cannot fit a turret to this vehicle now, or null.
/obj/structure/vehicleparts/axis/proc/turret_refusal(mob/living/human/H)
	if (non_dismantlable)
		return "this vehicle cannot be refitted"
	if (moving || currentspeed || (engine && engine.on))
		return "stop it and switch the engine off first"
	if (H && keyed_vehicle_id && !key_access(H))
		return "you need its key to refit it"
	var/datum/craft/vehicle/C = craft_of_axis(src, FALSE)
	if (H && C && C.register && C.register.party && !C.register.is_owner(H))
		return "it is registered to [party_train_party_name(C.register.party)]"
	var/heavy = vehicle_axis_heavy(src)
	var/obj/structure/turret/built/B = fitted_turret()
	if (!B)
		var/obj/structure/turret/T = carried_turret()
		if (T)
			return "it already carries \the [T]"
	if (B)
		var/list/lacks = B.lacking()
		if (!lacks.len)
			return "its [B.name] is already fitted"
		if (!loose_beside(/obj/structure/cannon/modern/tank) && !loose_beside(/obj/structure/bed/chair/gunner) && !loose_beside(/obj/item/weapon/gun/projectile/automatic/stationary))
			return "its [B.name] still needs [english_list(lacks)] beside the vehicle"
		return null
	if (heavy)
		if (!loose_beside(/obj/structure/turret/built))
			return "set a tank turret beside it first"
		return null
	if (!loose_beside(/obj/structure/turret/built/gun_mount))
		return loose_beside(/obj/structure/turret/built) ? "a car carries a gun mount, not a tank turret" : "set a gun mount beside it first"
	return null

/// Returns the loose turret or gun mount this vehicle would take: a heavy vehicle prefers a tank turret.
/obj/structure/vehicleparts/axis/proc/loose_turret()
	if (vehicle_axis_heavy(src))
		for (var/obj/structure/turret/built/B in loose_turrets())
			if (!istype(B, /obj/structure/turret/built/gun_mount))
				return B
	return loose_beside(/obj/structure/turret/built/gun_mount)

/// Returns every loose built turret beside the vehicle.
/obj/structure/vehicleparts/axis/proc/loose_turrets()
	. = list()
	for (var/obj/structure/vehicleparts/frame/F in components)
		for (var/obj/structure/turret/built/B in range(VEHICLE_CONVERT_REACH, F))
			if (!(locate(/obj/structure/vehicleparts/frame) in get_turf(B)))
				. |= B

/// Sets a loose turret on the middle frame, brings the loose cannon and seats onto its tile and fits them. Returns the turret, or null.
/obj/structure/vehicleparts/axis/proc/fit_turret()
	var/obj/structure/turret/built/B = fitted_turret()
	if (!B)
		B = loose_turret()
		var/obj/structure/turret/built/gun_mount/GM = B
		var/obj/structure/vehicleparts/frame/M = istype(GM) ? mount_frame(GM.placement) : middle_frame()
		if (!B || !M)
			return null
		B.forceMove(get_turf(M))
	var/mount = istype(B, /obj/structure/turret/built/gun_mount)
	var/turf/T = get_turf(B)
	var/list/parts = mount ? list(/obj/structure/bed/chair/gunner) : list(/obj/structure/cannon/modern/tank, /obj/structure/bed/chair/gunner, /obj/structure/bed/chair/loader, /obj/structure/bed/chair/commander)
	for (var/path in parts)
		var/obj/structure/S = loose_beside(path)
		if (S && get_turf(S) != T)
			S.forceMove(T)
	for (var/obj/item/weapon/gun/projectile/automatic/stationary/G in range(VEHICLE_CONVERT_REACH, T))
		if (turret_can_take_gun(G) && !G.anchored)
			G.forceMove(T)
			break
	fit_parts()
	B.fit()
	if (!mount)
		centre_turret(B)
		return B
	var/obj/structure/turret/built/gun_mount/GM = B
	if (GM.placement == "roof")
		// A hatch through the roof: the gunner can climb out onto it too (vehicle_decks.dm).
		centre_turret(B)
		var/obj/structure/vehicleparts/frame/F = locate(/obj/structure/vehicleparts/frame) in T
		if (F)
			F.sunroof = TRUE
	else
		// The back row becomes an open bed the gunner stands in, like a technical's.
		centre_turret(B, TRUE, GUN_MOUNT_REAR_PUSH)
		for (var/obj/structure/vehicleparts/frame/F in components)
			if (frame_row(F) == "rear" && !F.noroof)
				F.noroof = TRUE
				F.update_icon()
	if (GM.gunner_seat && GM.gunner_seat.buckled_mob)
		GM.gunner_seat_changed(GM.gunner_seat.buckled_mob)
	return B

/// Offsets turret B so it draws over the middle of the hull, not over the one frame it stands on.
/// across_only keeps a gun mount on its own row, centred only across the vehicle;
/// rear_push then moves it that many pixels further back, over the tailgate.
/obj/structure/vehicleparts/axis/proc/centre_turret(obj/structure/turret/B, across_only = FALSE, rear_push = 0)
	var/turf/T = get_turf(B)
	var/sx = 0
	var/sy = 0
	var/n = 0
	for (var/obj/structure/vehicleparts/frame/F in components)
		sx += F.x
		sy += F.y
		n++
	if (!T || !n)
		return
	// Pixels from the turret's tile to the hull's middle, on the map.
	var/wx = round((sx / n - T.x) * world.icon_size)
	var/wy = round((sy / n - T.y) * world.icon_size)
	if (across_only)
		if (dir == EAST || dir == WEST)
			wx = 0
		else
			wy = 0
	if (rear_push)
		wx -= ((dir & EAST) ? 1 : ((dir & WEST) ? -1 : 0)) * rear_push
		wy -= ((dir & NORTH) ? 1 : ((dir & SOUTH) ? -1 : 0)) * rear_push
	// turret_x and turret_y are kept as the vehicle faces south (turret.dm update_dir()).
	switch (dir)
		if (NORTH)
			B.turret_x = -wx
			B.turret_y = -wy
		if (WEST)
			B.turret_x = -wy
			B.turret_y = wx
		if (EAST)
			B.turret_x = wy
			B.turret_y = -wx
		else
			B.turret_x = wx
			B.turret_y = wy
	B.update_icon()

/// H fits a turret to this vehicle. Returns TRUE when something was fitted.
/obj/structure/vehicleparts/axis/proc/fit_turret_by(mob/living/human/H)
	var/why = turret_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING("You can't fit a turret: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] starts fitting a turret to \the [src]."))
	if (!do_after(H, trade_time(H, VEHICLE_TURRET_TIME, "mechanic"), middle_frame()) || turret_refusal(H))
		return FALSE
	var/obj/structure/turret/built/B = fit_turret()
	if (!B)
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] fits \the [B] to \the [src]."))
	to_chat(H, SPAN_NOTICE(B.fitting_text()))
	return TRUE

// ------------------------------------------------------------ the window

/// Returns the Inspect window rows for the axis and turret.
/obj/structure/vehicleparts/axis/proc/conversion_rows()
	. = list()
	var/heavy = vehicle_axis_heavy(src)
	if (non_dismantlable)
		. += list(panel_row("Axis", heavy ? "Heavy axis (tank), locked" : "Car axis, locked", "good"))
		var/obj/structure/turret/LT = carried_turret()
		. += list(panel_row(LT ? capitalize(LT.name) : (heavy ? "Turret" : "Gun mount"), LT ? "Fitted" : "None (cannot be refitted)", LT ? "good" : "muted"))
		return
	. += list(panel_row("Axis", heavy ? "Heavy axis (tank)" : "Car axis", "good", list(panel_button(heavy ? "Swap for a car axis" : "Swap for a heavy axis", "job", job_id("swap_axis")))))
	var/obj/structure/turret/T = carried_turret()
	if (T && !istype(T, /obj/structure/turret/built))
		. += list(panel_row(capitalize(T.name), "Fitted", "good"))
		return
	var/obj/structure/turret/built/B = fitted_turret()
	var/label = B ? capitalize(B.name) : (heavy ? "Turret" : "Gun mount")
	if (B)
		var/list/lacks = B.lacking()
		. += list(panel_row(label, lacks.len ? "Needs [english_list(lacks)]" : "Fitted", lacks.len ? "warn" : "good", lacks.len ? list(panel_button("Fit parts", "job", job_id("fit_turret"))) : null))
	else
		. += list(panel_row(label, "None", "muted", list(panel_button("Fit", "job", job_id("fit_turret")))))

#undef VEHICLE_SWAP_TIME
#undef VEHICLE_TURRET_TIME
#undef VEHICLE_CONVERT_REACH
#undef GUN_MOUNT_LAYER
#undef GUN_MOUNT_GUNNER_LAYER
#undef GUN_MOUNT_GUNNER_OVER_LAYER
#undef GUN_MOUNT_HATCH_LAYER
#undef GUN_MOUNT_REAR_PUSH
#undef GUN_MOUNT_REAR_GUNNER_AHEAD
#undef GUN_MOUNT_ROOF_GUNNER_BEHIND
