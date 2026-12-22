// Free Scav runs: a raid as a Scav with a random kit that costs nothing and is
// not missed when it is lost, once every twenty minutes. What a raider does as a
// Scav changes their Scav standing, which is their standing with the fence.

/// Minutes between free Scav runs at a standing of 0.
#define EXTRACTION_SCAV_WAIT 20

/// Returns how many minutes profile P waits between free Scav runs: 20, down to 10 at full standing and up to 30 at the worst.
/proc/extraction_scav_wait(list/P)
	return EXTRACTION_SCAV_WAIT - round(extraction_standing(P, "fence") / 10)

/// Returns how many minutes until profile P can go on a free Scav run, 0 when it can now.
/proc/extraction_scav_minutes_left(list/P)
	return isnum(P["scav_ready"]) ? clamp(P["scav_ready"] - extraction_minutes_now(), 0, extraction_scav_wait(P)) : 0

/// Returns TRUE when Scavs in the district attack profile P whichever side they came as.
/proc/extraction_scavs_hate(list/P)
	return extraction_standing(P, "fence") <= -20

/// Returns TRUE when Scavs who hunt PMCs leave profile P alone.
/proc/extraction_scavs_like(list/P)
	return extraction_standing(P, "fence") >= 50

/// Notes in profile P that its raider got out of the map called map_id alive.
/proc/extraction_left_alive(list/P, map_id)
	extraction_tasks_advance(P, "extract", map_id)
	if (P["scav_run"])
		extraction_tasks_advance(P, "scav_run", map_id)
		extraction_change_standing(P, "fence", 2)
	P -= "scav_run"

/// Returns how a kill changes the Scav standing of a raider on raid_faction's side.
/proc/extraction_kill_standing(raid_faction, target, target_faction)
	if (raid_faction != "Scav") return 0
	if (target == "scavenger") return -4
	if (target == "raider" && target_faction == "Scav") return -8
	return 1

/// Tells H how their Scav standing changed from before.
/obj/map_metadata/extraction_survival/proc/tell_standing(mob/living/human/H, before)
	var/now = extraction_standing(H.extraction_session.profile, "fence")
	if (now == before) return
	to_chat(H, "Your Scav standing [now > before ? "rose" : "fell"] to [now].")
	if (now <= -20 && before > -20) to_chat(H, "Scavs will now attack you on sight.")
	else if (now > -20 && before <= -20) to_chat(H, "Scavs no longer attack you on sight.")

/// Changes S's Scav standing by amount and saves it.
/obj/map_metadata/extraction_survival/proc/change_scav_standing(datum/extraction_session/S, amount)
	if (!S?.active()) return FALSE
	var/before = extraction_standing(S.profile, "fence")
	var/list/candidate = S.copy_profile()
	extraction_change_standing(candidate, "fence", amount)
	if (!S.commit(candidate)) return FALSE
	tell_standing(S.body, before)
	return TRUE

/// Credits whoever killed the raider H, once, before H's raid is written off.
/obj/map_metadata/extraction_survival/proc/credit_raider_kill(mob/living/human/H)
	var/mob/living/human/killer = H.last_harmed
	if (!istype(killer)) killer = H.lastattacker
	if (!istype(killer) || killer == H || !owned(killer)) return FALSE
	return credit_kill(killer.extraction_session, "raider", H.extraction_session.profile["raid_faction"])

/// Returns the guns a free Scav kit can hold, worst first, each with its ammunition.
/proc/extraction_scav_guns()
	var/static/list/guns = list(
		/obj/item/weapon/gun/projectile/pistol/makarov = /obj/item/ammo_magazine/makarov,
		/obj/item/weapon/gun/projectile/pistol/m9beretta = /obj/item/ammo_magazine/m9beretta,
		/obj/item/weapon/gun/projectile/semiautomatic/sks = /obj/item/ammo_magazine/sks,
		/obj/item/weapon/gun/projectile/shotgun/pump/remington870 = /obj/item/ammo_magazine/shellbox,
		/obj/item/weapon/gun/projectile/pistol/mp443 = /obj/item/ammo_magazine/mp443,
		/obj/item/weapon/gun/projectile/submachinegun/mp40/mp5 = /obj/item/ammo_magazine/mp40/mp5,
		/obj/item/weapon/gun/projectile/submachinegun/ak47 = /obj/item/ammo_magazine/ak47)
	return guns

/// Returns a random Scav kit of new items for a raider with the given Scav standing: a gun, ammunition, a bag and some supplies.
/proc/extraction_scav_kit(standing = 0)
	var/list/guns = extraction_scav_guns()
	// The two best guns come from a good name among Scavs.
	var/path = guns[rand(1, clamp(guns.len - 2 + round(standing / 25), 1, guns.len))]
	. = list(new path)
	for (var/i in 1 to rand(1, 3))
		var/ammunition = guns[path]
		. += new ammunition
	. += new /obj/item/weapon/storage/backpack/civbag
	var/supply = pick(/obj/item/stack/medical/bruise_pack/bint, /obj/item/stack/medical/bruise_pack/gauze)
	. += new supply(null, 2, FALSE)
	if (extraction_raid_conditions()["night"]) . += new /obj/item/flashlight
	if (prob(50)) . += new /obj/item/weapon/reagent_containers/food/drinks/can/water
	if (prob(20 + max(0, standing) / 2)) . += new /obj/item/clothing/head/helmet/modern/ssh_68

/// Sends H on a free Scav run with a random kit. Returns FALSE when they can't go.
/obj/map_metadata/extraction_survival/proc/deploy_scav_run(mob/living/human/H)
	if (!supply_access(H) || !extraction_raid_markers.len) return FALSE
	var/datum/extraction_session/S = H.extraction_session
	var/left = extraction_scav_minutes_left(S.profile)
	if (left)
		to_chat(H, "Your next Scav run is ready in [left] minute\s.")
		return FALSE
	if (player_roots(H).len)
		to_chat(H, "A Scav run starts with its own kit. Put everything you carry down first, clothes too.")
		return FALSE
	if (!save_home(S)) return FALSE
	var/turf/destination = raid_arrival_turf()
	var/list/plan = S.plan_raid(list(), "Scav")
	if (!destination || !plan || raid_items.len + 32 > 2048) return FALSE
	var/list/candidate = plan["candidate"]
	candidate["scav_run"] = TRUE
	candidate["scav_ready"] = extraction_minutes_now() + extraction_scav_wait(candidate)
	S.transitioning = TRUE
	if (!S.commit(candidate))
		S.transitioning = FALSE
		return FALSE
	leave_party(S.owner)
	var/list/kit = extraction_scav_kit(extraction_standing(S.profile, "fence"))
	var/obj/item/weapon/storage/backpack/bag = locate() in kit
	for (var/obj/item/I in kit)
		codec.set_raid_provenance(I, FALSE)
		if (I == bag) H.equip_to_slot_or_del(I, slot_back)
		else if (istype(I, /obj/item/weapon/gun)) H.put_in_hands(I)
		else if (istype(I, /obj/item/clothing/head)) H.equip_to_slot_or_del(I, slot_head)
		else I.forceMove(bag)
	for (var/obj/item/I in player_roots(H)) track_loot(I)
	H.forceMove(destination)
	H.status_flags &= ~GODMODE
	room_raid_benefits(H)
	S.transitioning = FALSE
	to_chat(H, "You are a Scav on this raid. Leave alive to keep what you carry. Killing other Scavs lowers your Scav standing. Use Ways Out to list the extraction points. [conditions_text()]")
	return TRUE

/// Returns text describing profile P's Scav standing and what it changes.
/proc/extraction_scav_standing_text(list/P)
	var/standing = extraction_standing(P, "fence")
	. = "Your Scav standing is [standing], from -100 to 100. "
	if (extraction_scavs_hate(P)) . += "Scavs attack you on sight until it is above -20. "
	else if (extraction_scavs_like(P)) . += "Scavs leave you alone even when you come as a PMC. "

/// Asks H whether to start a free Scav run, and starts it.
/obj/map_metadata/extraction_survival/proc/offer_scav_run(mob/living/human/H)
	if (!supply_access(H)) return
	var/list/P = H.extraction_session.profile
	var/left = extraction_scav_minutes_left(P)
	var/text = "[extraction_scav_standing_text(P)]Go in as a Scav with a random kit. You risk nothing of your own, and you keep whatever you carry out. "
	if (left)
		WWalert(H, "[text]Your next run is ready in [left] minute\s.", "Scav run")
		return
	if (WWinput(H, "[text]You can go again [extraction_scav_wait(P)] minutes after you start.", "Scav run", "Cancel", list("Go", "Cancel")) == "Go") deploy_scav_run(H)

#undef EXTRACTION_SCAV_WAIT
