// ============================================================
// Ammo feed (Space Engineers-style vehicle plan, shared onboard cargo)
// ------------------------------------------------------------
// A belt feed (Automatic Weapons) fitted to a turret or a gun rest reloads
// its magazine-fed gun when the magazine runs dry: it drops the empty
// magazine and pulls a full one that fits from the stores. On a vehicle that
// is any store aboard (vehicle_store.dm); off one, a crate, locker, hold or
// barrel on the gun's own tile or next to it. Goods never move without the
// feed: a gun with none is still loaded by hand.
//
// The feed has no hand on it, so a store whose fitted lock holds it shut
// gives it nothing (vehicle_store_open_to()). It works for a seated gunner
// (turret.dm fire()) and for every unattended shot (unattended_fire.dm), so
// rests, lever-fired turrets, gun directors and circuit turrets all use it.
// ============================================================

/obj/item/ammo_feed
	name = "belt feed"
	desc = "A sprung feed tray and guide chute for a mounted gun. Fitted to a turret or gun rest, it reloads a magazine-fed gun from the stores when the magazine runs dry: from anything stowed aboard a vehicle, or from a crate or locker beside the gun. Use a screwdriver on the mount to take it off."
	icon = 'icons/obj/ammo.dmi'
	icon_state = "maximbelt-0"
	w_class = ITEM_SIZE_NORMAL

/obj/structure/turret
	var/obj/item/ammo_feed/ammo_feed = null // carried

/obj/structure/spring_gun
	var/obj/item/ammo_feed/ammo_feed = null // carried

/// Returns the belt feed fitted to host (a turret or gun rest), or null.
/proc/ammo_feed_of(atom/host)
	if (istype(host, /obj/structure/turret))
		var/obj/structure/turret/T = host
		return T.ammo_feed
	if (istype(host, /obj/structure/spring_gun))
		var/obj/structure/spring_gun/S = host
		return S.ammo_feed
	return null

/// Sets the belt feed of host to F (null takes it off).
/proc/ammo_feed_set(atom/host, obj/item/ammo_feed/F)
	if (istype(host, /obj/structure/turret))
		var/obj/structure/turret/T = host
		T.ammo_feed = F
	else if (istype(host, /obj/structure/spring_gun))
		var/obj/structure/spring_gun/S = host
		S.ammo_feed = F

/// Fits a belt feed in hand to host, or takes one off with a screwdriver. Returns TRUE when it handled the click.
/proc/ammo_feed_fit(atom/host, obj/item/I, mob/living/human/user)
	if (!istype(user) || !(istype(host, /obj/structure/turret) || istype(host, /obj/structure/spring_gun)))
		return FALSE
	var/obj/item/ammo_feed/F = ammo_feed_of(host)
	if (istype(I, /obj/item/ammo_feed))
		if (F)
			to_chat(user, SPAN_WARNING("\The [host] already has a belt feed."))
			return TRUE
		if (!user.unEquip(I))
			return TRUE
		I.forceMove(host)
		ammo_feed_set(host, I)
		user.visible_message(SPAN_NOTICE("[user] fits \a [I] to \the [host]."))
		return TRUE
	if (F && is_tool(I, TOOL_SCREWDRIVER))
		ammo_feed_set(host, null)
		F.forceMove(get_turf(host))
		user.put_in_hands(F)
		playsound(get_turf(host), 'sound/items/Screwdriver.ogg', 40, TRUE)
		user.visible_message(SPAN_NOTICE("[user] takes \the [F] off \the [host]."))
		return TRUE
	return FALSE

/// Returns TRUE when magazine M has a live round and fits gun G.
/proc/ammo_feed_fits(obj/item/weapon/gun/projectile/G, obj/item/ammo_magazine/M)
	if (!istype(M) || QDELETED(M) || M.mag_type != MAGAZINE || !(G.load_method & MAGAZINE))
		return FALSE
	if (G.caliber != M.caliber && !(M.type in G.good_mags))
		return FALSE
	if (G.bad_magazine_types.Find(M.type))
		return FALSE
	if (M.ammo_mag != G.ammo_mag && G.ammo_mag != "default")
		return FALSE
	for (var/obj/item/ammo_casing/C in M.stored_ammo)
		if (C.BB)
			return TRUE
	return FALSE

/// Returns TRUE when gun G holds a live round to fire.
/proc/ammo_feed_gun_live(obj/item/weapon/gun/projectile/G)
	if (G.chambered && G.chambered.BB)
		return TRUE
	for (var/obj/item/ammo_casing/C in G.loaded)
		if (C.BB)
			return TRUE
	if (G.ammo_magazine)
		for (var/obj/item/ammo_casing/C in G.ammo_magazine.stored_ammo)
			if (C.BB)
				return TRUE
	return FALSE

/// Returns a magazine that fits gun G from the stores the feed of host reaches, or null.
/proc/ammo_feed_find(atom/host, obj/item/weapon/gun/projectile/G)
	var/turf/T = get_turf(host)
	if (!T)
		return null
	var/obj/structure/vehicleparts/axis/A = vehicle_axis_at(T)
	var/list/holders = list()
	if (A)
		for (var/obj/item/ammo_magazine/M in A.store_loose())
			if (ammo_feed_fits(G, M))
				return M
		holders = A.vehicle_store()
	else
		for (var/turf/near in range(1, T))
			for (var/obj/O in near) // any storey: same_storey() checks the storey
				if (O.vehicle_store_kind() && same_storey(O, host))
					holders += O
	for (var/obj/O in holders)
		if (!vehicle_store_open_to(O, null))
			continue
		for (var/obj/item/ammo_magazine/M in O.vehicle_store_items())
			if (ammo_feed_fits(G, M))
				return M
	return null

/// Reloads gun G on host from the stores when host has a belt feed and G's magazine is dry. Returns TRUE when it loaded a magazine.
/proc/ammo_feed_reload(atom/host, obj/item/weapon/gun/projectile/G)
	if (!istype(G) || !ammo_feed_of(host) || ammo_feed_gun_live(G))
		return FALSE
	var/obj/item/ammo_magazine/M = ammo_feed_find(host, G)
	if (!M)
		return FALSE
	var/turf/T = get_turf(host)
	if (G.ammo_magazine)
		var/obj/item/ammo_magazine/empty = G.ammo_magazine
		G.ammo_magazine = null
		empty.forceMove(T)
		empty.update_icon()
	if (istype(M.loc, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/S = M.loc
		S.remove_from_storage(M, G)
	M.forceMove(G)
	G.ammo_magazine = M
	G.update_icon()
	playsound(T, G.reload_sound ? G.reload_sound : 'sound/weapons/guns/interact/MGReloadGeneric.ogg', 50, TRUE)
	return TRUE
