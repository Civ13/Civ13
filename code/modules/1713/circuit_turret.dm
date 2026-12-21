// Circuit turret (Digital Computing, the Space Engineers-style vehicle plan,
// automatic guns): a turret mount circuit shell (wiremod/shell/turret_mount.dm)
// set on the tile of a gun rest or turret lets an integrated circuit lay and
// fire its gun at a target it picks, for example from a view sensor.
//
// Friend or foe is physical, as on every persistent world (the real-life
// parity rule): the mount holds fire on whoever carries an IFF badge, and on
// an aircraft whose transponder, that answers with a code wired into it.
// Nothing reads who someone is: a stolen badge walks past, a lost one gets its
// owner shot. Shots go through fire_unattended() (unattended_fire.dm), so
// protected ground never fires and each shot is logged.
//
// The logic lives here so the wiremod fixture only needs stubs.

#define TURRET_MOUNT_SIGHT 10
#define IFF_BADGE_CODE_MAX 999

/// Returns the gun rest or turret with a gun on T, or null.
/proc/turret_mount_gun_holder(turf/T, atom/who = null)
	if (!T)
		return null
	for (var/obj/structure/spring_gun/S in storey_contents(T, who))
		if (S.held_gun)
			return S
	for (var/obj/structure/turret/U in storey_contents(T, who))
		if (!U.broken && U.weapons.len >= U.selected_weapon && istype(U.weapons[U.selected_weapon], /obj/item/weapon/gun/projectile))
			return U
	return null

/// Returns the gun held by holder (a gun rest or turret), or null.
/proc/turret_mount_gun(obj/structure/holder)
	if (istype(holder, /obj/structure/spring_gun))
		var/obj/structure/spring_gun/S = holder
		return S.held_gun
	if (istype(holder, /obj/structure/turret))
		var/obj/structure/turret/U = holder
		return U.weapons[U.selected_weapon]
	return null

/// Returns the IFF codes target answers with: IFF badges it carries, or its aircraft's transponder.
/proc/iff_codes_of(atom/target)
	. = list()
	if (istype(target, /obj/structure/vehicleparts/axis/aircraft))
		var/obj/structure/vehicleparts/axis/aircraft/A = target
		var/obj/item/aircraft_transponder/X = A.transponder()
		if (X && X.iff_code)
			. |= X.iff_code
		return
	if (!ismovable(target))
		return
	var/list/search = list(target)
	var/searched = 0
	while (search.len && searched < 200)
		var/atom/movable/AM = search[search.len]
		search.len--
		searched++
		if (istype(AM, /obj/item/iff_badge))
			var/obj/item/iff_badge/B = AM
			if (B.iff_code)
				. |= B.iff_code
		for (var/atom/movable/inner in AM.contents)
			search += inner

/// Returns TRUE when target answers with any of codes.
/proc/iff_friend(atom/target, list/codes)
	if (!length(codes))
		return FALSE
	var/list/wanted = list()
	for (var/code in codes)
		var/n = isnum(code) ? code : text2num("[code]")
		if (n)
			wanted |= round(n)
	for (var/code in iff_codes_of(target))
		if (code in wanted)
			return TRUE
	return FALSE

/// Fires the gun on T at target unless target answers with one of codes. Returns "fired", "friend", "unseen", "no gun" or "not ready".
/proc/turret_mount_fire(turf/T, atom/target, list/codes, setter = "a circuit", atom/who = null)
	var/obj/structure/holder = turret_mount_gun_holder(T, who)
	if (!holder)
		return "no gun"
	var/turf/aim = get_turf(target)
	if (!aim || aim == T || aim.z != T.z || get_dist(T, aim) > TURRET_MOUNT_SIGHT || !(target in view(TURRET_MOUNT_SIGHT, T)))
		return "unseen"
	if (iff_friend(target, codes))
		return "friend"
	var/obj/item/weapon/gun/projectile/G = turret_mount_gun(holder)
	if (istype(holder, /obj/structure/spring_gun))
		holder.dir = get_dir(T, aim)
		holder.update_icon()
	else
		var/obj/structure/turret/U = holder
		U.azimuth = round(sea_bearing_angle(T, aim))
		U.distance = clamp(get_dist(T, aim), 1, U.max_aim_distance())
		U.update_dir()
	G.dir = holder.dir
	return G.fire_unattended(aim, holder, setter) ? "fired" : "not ready"

/// Returns the rounds left in the gun on T, or null when there is none.
/proc/turret_mount_ammo(turf/T, atom/who = null)
	var/obj/item/weapon/gun/projectile/G = turret_mount_gun(turret_mount_gun_holder(T, who))
	if (!G)
		return null
	. = 0
	for (var/obj/item/ammo_casing/C in G.loaded)
		if (C.BB)
			.++
	if (G.ammo_magazine)
		for (var/obj/item/ammo_casing/C in G.ammo_magazine.stored_ammo)
			if (C.BB)
				.++

// ---- IFF badge -----------------------------------------------------------------------

/obj/item/iff_badge
	name = "IFF badge"
	desc = "A clip-on radio badge that answers a turret's challenge with a code. A circuit turret wired with the same code holds fire on whoever carries it. Use it in your hand to set its code."
	icon = 'icons/obj/device.dmi'
	icon_state = "radio_transmitter"
	w_class = ITEM_SIZE_TINY
	var/iff_code = 0 // 0: none set

/obj/item/iff_badge/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, "Its code is [iff_code ? iff_code : "not set"].")

/obj/item/iff_badge/attack_self(mob/living/user)
	var/code = player_input(user, "Badge code (1 to [IFF_BADGE_CODE_MAX], 0 for none):", name, iff_code, "num", null, TRUE)
	if (isnull(code) || QDELETED(src) || loc != user)
		return
	iff_code = clamp(round(code), 0, IFF_BADGE_CODE_MAX)
	to_chat(user, SPAN_NOTICE("You set \the [src] to code [iff_code ? iff_code : "none"]."))

#undef TURRET_MOUNT_SIGHT
#undef IFF_BADGE_CODE_MAX
