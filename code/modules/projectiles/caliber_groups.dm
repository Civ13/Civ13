// Consolidated caliber families and universal feed derivation (lazy tables).

/// Maps a legacy or specific caliber string to one of the 12 era-staged caliber groups.
/proc/caliber_to_group(caliber_id)
	if (!caliber_id)
		return null
	var/static/list/map_table
	if (!map_table)
		map_table = list(
			// Blackpowder (Era 3)
			"musketball" = CAL_GROUP_BP_BALL,
			"stoneball" = CAL_GROUP_BP_BALL,
			"musketball_pistol" = CAL_GROUP_BP_PISTOL,
			"blunderbuss" = CAL_GROUP_BP_SHOT,
			// Light pistol (Era 4+)
			"a41" = CAL_GROUP_PISTOL_LIGHT,
			"a32" = CAL_GROUP_PISTOL_LIGHT,
			"a32acp" = CAL_GROUP_PISTOL_LIGHT,
			"a38" = CAL_GROUP_PISTOL_LIGHT,
			"a380acp" = CAL_GROUP_PISTOL_LIGHT,
			"a9x18" = CAL_GROUP_PISTOL_LIGHT,
			"a9x19" = CAL_GROUP_PISTOL_LIGHT,
			"c9mm_jap_revolver" = CAL_GROUP_PISTOL_LIGHT,
			"c8mmnambu" = CAL_GROUP_PISTOL_LIGHT,
			"a8x27" = CAL_GROUP_PISTOL_LIGHT,
			"a762x38" = CAL_GROUP_PISTOL_LIGHT,
			"a762x25" = CAL_GROUP_PISTOL_LIGHT,
			"a765x25" = CAL_GROUP_PISTOL_LIGHT,
			"a57x28" = CAL_GROUP_PISTOL_LIGHT,
			// Heavy pistol (Era 4+)
			"a43" = CAL_GROUP_PISTOL_HEAVY,
			"a44" = CAL_GROUP_PISTOL_HEAVY,
			"a44magnum" = CAL_GROUP_PISTOL_HEAVY,
			"a44p" = CAL_GROUP_PISTOL_HEAVY,
			"a45" = CAL_GROUP_PISTOL_HEAVY,
			"a45acp" = CAL_GROUP_PISTOL_HEAVY,
			"a455" = CAL_GROUP_PISTOL_HEAVY,
			"a357" = CAL_GROUP_PISTOL_HEAVY,
			"a50ae" = CAL_GROUP_PISTOL_HEAVY,
			// Shotgun (Era 4+)
			"12gauge" = CAL_GROUP_SHOTGUN_12GA,
			// Early rifle (Era 4)
			"a4570" = CAL_GROUP_RIFLE_EARLY,
			"a577" = CAL_GROUP_RIFLE_EARLY,
			"a8x53" = CAL_GROUP_RIFLE_EARLY,
			"a8x50" = CAL_GROUP_RIFLE_EARLY,
			"a8x50_weak" = CAL_GROUP_RIFLE_EARLY,
			"a765x53" = CAL_GROUP_RIFLE_EARLY,
			// Full-power rifle (Era 5)
			"a65x50" = CAL_GROUP_RIFLE_FULL,
			"a65x50_weak" = CAL_GROUP_RIFLE_FULL,
			"a65x52" = CAL_GROUP_RIFLE_FULL,
			"a7x57" = CAL_GROUP_RIFLE_FULL,
			"a77x58" = CAL_GROUP_RIFLE_FULL,
			"a77x58_wood" = CAL_GROUP_RIFLE_FULL,
			"a792x57" = CAL_GROUP_RIFLE_FULL,
			"a792x57_weak" = CAL_GROUP_RIFLE_FULL,
			"a762x54" = CAL_GROUP_RIFLE_FULL,
			"a762x54_weak" = CAL_GROUP_RIFLE_FULL,
			"a303" = CAL_GROUP_RIFLE_FULL,
			"a303_weak" = CAL_GROUP_RIFLE_FULL,
			"a3006" = CAL_GROUP_RIFLE_FULL,
			"a3006_weak" = CAL_GROUP_RIFLE_FULL,
			"a762x51" = CAL_GROUP_RIFLE_FULL,
			"a762x51_weak" = CAL_GROUP_RIFLE_FULL,
			// Intermediate heavy (Era 6)
			"a762x33" = CAL_GROUP_RIFLE_INT_HEAVY,
			"a762x39" = CAL_GROUP_RIFLE_INT_HEAVY,
			"a792x33" = CAL_GROUP_RIFLE_INT_HEAVY,
			"a9x39" = CAL_GROUP_RIFLE_INT_HEAVY,
			// Intermediate light (Era 7)
			"a556x45" = CAL_GROUP_RIFLE_INT_LIGHT,
			"a545x39" = CAL_GROUP_RIFLE_INT_LIGHT,
			"a58x42" = CAL_GROUP_RIFLE_INT_LIGHT,
			// Anti-materiel (Era 6+)
			"a50cal" = CAL_GROUP_ANTI_MATERIEL,
			"a127" = CAL_GROUP_ANTI_MATERIEL,
			"a145" = CAL_GROUP_ANTI_MATERIEL,
			"a15115" = CAL_GROUP_ANTI_MATERIEL,
			"a792x94" = CAL_GROUP_ANTI_MATERIEL,
			// Autocannon (Era 6+)
			"a20" = CAL_GROUP_AUTOCANNON,
			"a25" = CAL_GROUP_AUTOCANNON,
			"a30" = CAL_GROUP_AUTOCANNON,
			"a35" = CAL_GROUP_AUTOCANNON,
			"a40" = CAL_GROUP_AUTOCANNON,
		)
	return map_table[caliber_id]

/// Maps legacy _weak machine-gun caliber strings back to their standard cartridge caliber.
/proc/normalize_weak_caliber(caliber_id)
	var/static/list/weak_map
	if (!weak_map)
		weak_map = list(
			"a762x51_weak" = "a762x51",
			"a762x54_weak" = "a762x54",
			"a792x57_weak" = "a792x57",
			"a303_weak" = "a303",
			"a8x50_weak" = "a8x50",
			"a65x50_weak" = "a65x50",
			"a3006_weak" = "a3006",
		)
	return weak_map[caliber_id] || caliber_id

/// Returns TRUE when two calibers match: exact on round maps, group-compatible on persistent worlds.
/proc/ammo_caliber_matches(gun_cal, ammo_cal, gun_group = null, ammo_group = null)
	if (gun_cal == ammo_cal)
		return TRUE
	if (!real_life_parity_world())
		return FALSE
	var/g = gun_group || caliber_to_group(gun_cal)
	var/a = ammo_group || caliber_to_group(ammo_cal)
	return !!(g && a && g == a)

/// Lazily derives the universal FEED_* class for a magazine, clip, belt or box.
/proc/derive_feed_class_for_mag(obj/item/ammo_magazine/AM)
	if (!istype(AM))
		return null
	if (AM.feed_class)
		return AM.feed_class
	if (AM.pouch)
		return FEED_POUCH
	if (AM.is_box)
		return FEED_BOX
	if (AM.clip)
		return FEED_CLIP
	if (AM.belt)
		return FEED_BELT
	if (AM.mag_type == SPEEDLOADER)
		return FEED_SPEEDLOADER
	if (AM.max_ammo >= 50)
		return FEED_DRUM_MAG
	var/grp = AM.caliber_group || caliber_to_group(AM.caliber)
	if (grp == CAL_GROUP_ANTI_MATERIEL || grp == CAL_GROUP_AUTOCANNON)
		return FEED_HEAVY_MAG
	if (grp == CAL_GROUP_PISTOL_LIGHT || grp == CAL_GROUP_PISTOL_HEAVY)
		return (AM.max_ammo <= 18) ? FEED_PISTOL_MAG : FEED_SMG_MAG
	return FEED_RIFLE_MAG

/// Lazily derives the universal FEED_* class for a projectile gun.
/proc/derive_feed_class_for_gun(obj/item/weapon/gun/projectile/G)
	if (!istype(G))
		return null
	if (G.feed_class)
		return G.feed_class
	if (G.magazine_type && ispath(G.magazine_type, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/M = G.magazine_type
		if (initial(M.belt))
			return FEED_BELT
		if (initial(M.clip))
			return FEED_CLIP
		if (initial(M.is_box))
			return FEED_BOX
		if (initial(M.mag_type) == SPEEDLOADER)
			return FEED_SPEEDLOADER
		if (initial(M.max_ammo) >= 50)
			return FEED_DRUM_MAG
	var/grp = G.caliber_group || caliber_to_group(G.caliber)
	if (grp == CAL_GROUP_ANTI_MATERIEL || grp == CAL_GROUP_AUTOCANNON)
		return FEED_HEAVY_MAG
	if (G.stat == "pistol")
		return (G.load_method & SPEEDLOADER) ? FEED_SPEEDLOADER : FEED_PISTOL_MAG
	if (G.stat == "smg" && (grp == CAL_GROUP_PISTOL_LIGHT || grp == CAL_GROUP_PISTOL_HEAVY))
		return FEED_SMG_MAG
	return FEED_RIFLE_MAG

/// Returns the list of all 10 universal feed classes.
/proc/universal_feed_classes()
	var/static/list/feeds
	if (!feeds)
		feeds = list(
			FEED_POUCH,
			FEED_BOX,
			FEED_CLIP,
			FEED_SPEEDLOADER,
			FEED_PISTOL_MAG,
			FEED_SMG_MAG,
			FEED_RIFLE_MAG,
			FEED_DRUM_MAG,
			FEED_BELT,
			FEED_HEAVY_MAG,
		)
	return feeds

/// Wraps >=2 matching rounds into a disposable paper packet that deletes itself once empty.
/proc/wrap_paper_ammo_packet(mob/user, list/rounds)
	if (!user || !islist(rounds) || rounds.len < 2)
		return null
	var/obj/item/ammo_casing/first = rounds[1]
	if (!istype(first))
		return null
	var/obj/item/ammo_magazine/ammo_magazine = new /obj/item/ammo_magazine/ammo_box/paper(get_turf(user))
	ammo_magazine.disposable = TRUE
	ammo_magazine.is_box = TRUE
	ammo_magazine.caliber = first.caliber
	ammo_magazine.caliber_group = first.caliber_group || caliber_to_group(first.caliber)
	ammo_magazine.max_ammo = rounds.len
	ammo_magazine.name = "[first.name] packet ([rounds.len])"
	for (var/obj/item/ammo_casing/C in rounds)
		if (istype(C) && !QDELETED(C))
			C.loc = ammo_magazine
			ammo_magazine.stored_ammo += C
	if (istype(ammo_magazine, /obj/item/ammo_magazine/ammo_box/paper))
		var/obj/item/ammo_magazine/ammo_box/paper/PP = ammo_magazine
		PP.packet_filled = TRUE
	ammo_magazine.update_icon()
	user.put_in_hands(ammo_magazine)
	return ammo_magazine

/obj/item/ammo_casing/after_load()
	..()
	if (real_life_parity_world() && findtext(caliber, "_weak"))
		caliber = normalize_weak_caliber(caliber)
	if (!caliber_group && caliber)
		caliber_group = caliber_to_group(caliber)

/obj/item/ammo_magazine/after_load()
	..()
	if (real_life_parity_world() && findtext(caliber, "_weak"))
		caliber = normalize_weak_caliber(caliber)
	if (!caliber_group && caliber)
		caliber_group = caliber_to_group(caliber)
	if (!feed_class)
		feed_class = derive_feed_class_for_mag(src)

/obj/item/weapon/gun/projectile/after_load()
	..()
	if (real_life_parity_world() && findtext(caliber, "_weak"))
		caliber = normalize_weak_caliber(caliber)
	if (!caliber_group && caliber)
		caliber_group = caliber_to_group(caliber)
	if (!feed_class)
		feed_class = derive_feed_class_for_gun(src)

/// Returns the lazy registry of 15 consolidated Era 3-7 firearm archetypes mapped to verified research nodes.
/proc/firearm_archetypes()
	var/static/list/archetypes
	if (!archetypes)
		archetypes = list(
			"matchlock" = list("node" = "gunsmithing", "era" = 3, "optic_mount" = null, "under_mount" = null),
			"flintlock" = list("node" = "gunsmithing", "era" = 3, "optic_mount" = null, "under_mount" = null),
			"caplock" = list("node" = "rifling", "era" = 4, "optic_mount" = null, "under_mount" = null),
			"singleshot" = list("node" = "rifling", "era" = 4, "optic_mount" = MOUNT_OPTIC_HISTORIC, "under_mount" = MOUNT_UNDER_CLAMP),
			"lever_rifle" = list("node" = "rifling", "era" = 4, "optic_mount" = MOUNT_OPTIC_HISTORIC, "under_mount" = MOUNT_UNDER_CLAMP),
			"revolver" = list("node" = "rifling", "era" = 4, "optic_mount" = null, "under_mount" = null),
			"shotgun" = list("node" = "rifling", "era" = 4, "optic_mount" = MOUNT_OPTIC_HISTORIC, "under_mount" = MOUNT_UNDER_CLAMP),
			"bolt_rifle" = list("node" = "cartridge_ammo", "era" = 5, "optic_mount" = MOUNT_OPTIC_HISTORIC, "under_mount" = MOUNT_UNDER_CLAMP),
			"semi_pistol" = list("node" = "cartridge_ammo", "era" = 5, "optic_mount" = null, "under_mount" = null),
			"emplaced_mg" = list("node" = "cartridge_ammo", "era" = 5, "optic_mount" = MOUNT_OPTIC_HISTORIC, "under_mount" = MOUNT_UNDER_CLAMP),
			"semi_rifle" = list("node" = "selfloading_firearms", "era" = 6, "optic_mount" = MOUNT_OPTIC_DOVETAIL, "under_mount" = MOUNT_UNDER_CLAMP),
			"smg" = list("node" = "selfloading_firearms", "era" = 6, "optic_mount" = MOUNT_OPTIC_DOVETAIL, "under_mount" = MOUNT_UNDER_CLAMP),
			"anti_materiel" = list("node" = "selfloading_firearms", "era" = 6, "optic_mount" = MOUNT_OPTIC_DOVETAIL, "under_mount" = MOUNT_UNDER_CLAMP),
			"assault_rifle" = list("node" = "automatic_weapons", "era" = 7, "optic_mount" = MOUNT_OPTIC_PICATINNY, "under_mount" = MOUNT_UNDER_PICATINNY),
			"lmg" = list("node" = "automatic_weapons", "era" = 7, "optic_mount" = MOUNT_OPTIC_PICATINNY, "under_mount" = MOUNT_UNDER_PICATINNY),
		)
	return archetypes
