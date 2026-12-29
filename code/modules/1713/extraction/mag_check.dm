// Magazine ammo-packing and magazine/chamber fullness checks for EFT raids.

/// Returns a plain-English fullness estimate for magazine M without revealing an exact bullet count.
/proc/extraction_magazine_estimate(obj/item/ammo_magazine/M)
	if (!istype(M))
		return "unknown"
	var/cur = islist(M.stored_ammo) ? M.stored_ammo.len : 0
	var/cap = max(1, M.max_ammo)
	if (cur <= 0)
		return "Empty"
	if (cur >= cap)
		return "Full"
	var/ratio = cur / cap
	if (ratio >= 0.75)
		return "Almost full"
	if (ratio >= 0.55)
		return "More than half"
	if (ratio >= 0.40)
		return "About half"
	if (ratio >= 0.15)
		return "Less than half"
	return "Almost empty"

/// Checks magazine fullness and chamber status on G, reporting to H.
/proc/extraction_check_weapon_ammo(mob/living/human/H, obj/item/weapon/gun/projectile/G)
	if (!istype(H) || !istype(G))
		return FALSE
	var/chamber_text = G.chambered ? "A round is chambered." : "The chamber is empty."
	var/mag_text = G.ammo_magazine ? "Magazine feels [lowertext(extraction_magazine_estimate(G.ammo_magazine))]." : "No magazine inserted."
	to_chat(H, "[G.name]: [chamber_text] [mag_text]")
	return TRUE

/// Packs up to max_rounds from source_mag into target_mag one round at a time with realistic pacing.
/proc/extraction_pack_magazine(mob/living/human/H, obj/item/ammo_magazine/target_mag, obj/item/ammo_magazine/source_mag, max_rounds = 10)
	if (!istype(H) || !istype(target_mag) || !istype(source_mag) || target_mag == source_mag)
		return 0
	if (target_mag.caliber != source_mag.caliber)
		to_chat(H, "Caliber mismatch: [source_mag.name] does not fit [target_mag.name].")
		return 0
	var/packed = 0
	var/cap = max(1, target_mag.max_ammo)
	while (packed < max_rounds && target_mag.stored_ammo.len < cap && source_mag.stored_ammo.len > 0)
		if (!do_after(H, 4, target_mag, can_move = TRUE))
			break
		if (QDELETED(target_mag) || QDELETED(source_mag) || target_mag.stored_ammo.len >= cap || !source_mag.stored_ammo.len)
			break
		var/obj/item/ammo_casing/C = source_mag.stored_ammo[source_mag.stored_ammo.len]
		source_mag.stored_ammo -= C
		C.forceMove(target_mag)
		target_mag.stored_ammo += C
		packed++
	target_mag.update_icon()
	source_mag.update_icon()
	if (packed > 0)
		to_chat(H, "Packed [packed] round\s into [target_mag.name] ([extraction_magazine_estimate(target_mag)]).")
	return packed

/mob/living/human/verb/check_mag_and_chamber()
	set name = "Check Magazine & Chamber"
	set category = "Combat"
	var/obj/item/held = get_active_hand()
	if (istype(held, /obj/item/weapon/gun/projectile))
		extraction_check_weapon_ammo(src, held)
		return
	if (istype(held, /obj/item/ammo_magazine))
		var/obj/item/ammo_magazine/M = held
		to_chat(src, "[M.name]: [extraction_magazine_estimate(M)].")
		return
	to_chat(src, "Hold a firearm or magazine to check its ammo.")
