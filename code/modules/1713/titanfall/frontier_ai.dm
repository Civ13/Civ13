// Frontier AI Units: Drop-Pod Squad Spawners, Grunts, Spectres (+ Data Knife hacking),
// Stalkers, Reapers, and Boss Auto-Titans.

/mob/living/simple_animal/hostile/human/frontier
	name = "Frontier Grunt"
	desc = "Regular Frontier infantry deployed via orbital drop-pod."
	health = 90
	maxHealth = 90
	var/titan_meter_reward = 5
	var/hacked_owner_ckey = ""

/mob/living/simple_animal/hostile/human/frontier/death()
	var/mob/living/human/killer = lastattacker
	if (istype(killer))
		pilot_charge_titan_meter(killer, titan_meter_reward, "[name] kill")
	return ..()

/mob/living/simple_animal/hostile/human/frontier/grunt
	name = "IMC Grunt"
	desc = "Armored Frontier rifleman operating in drop-pod fireteams."
	health = 90
	maxHealth = 90
	titan_meter_reward = 5

/mob/living/simple_animal/hostile/human/frontier/spectre
	name = "Spectre combat droid"
	desc = "Robotic Frontier infantry unit. Vulnerable to Data Knife hacking."
	health = 135
	maxHealth = 135
	titan_meter_reward = 8

/mob/living/simple_animal/hostile/human/frontier/spectre/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/weapon/data_knife) && istype(user, /mob/living/human) && stat != DEAD)
		var/mob/living/human/H = user
		var/h_key = H.ckey ? H.ckey : "\ref[H]"
		if (hacked_owner_ckey == h_key)
			to_chat(H, "[src] is already linked to your IFF.")
			return TRUE
		H.visible_message("<span class='notice'>[H] jams a Data Knife into [src]'s cortical port!</span>")
		if (!do_after(H, 20, src))
			return TRUE
		if (QDELETED(src) || stat == DEAD)
			return TRUE
		hacked_owner_ckey = h_key
		faction = H.faction
		name = "Hacked Spectre"
		pilot_charge_titan_meter(H, 10, "Spectre hack")
		to_chat(H, "<span class='notice'>[src] IFF overwritten! It now fights for your side.</span>")
		return TRUE
	return ..()

/mob/living/simple_animal/hostile/human/frontier/stalker
	name = "Stalker assault droid"
	desc = "Heavy robotic infantry with an unstable power pack that detonates on destruction."
	health = 190
	maxHealth = 190
	titan_meter_reward = 10

/mob/living/simple_animal/hostile/human/frontier/stalker/death()
	var/turf/T = get_turf(src)
	if (T)
		visible_message("<span class='danger'>[src]'s power pack overloads and explodes!</span>")
		for (var/mob/living/M in range(1, T))
			if (M != src)
				M.adjustBurnLoss(35)
	return ..()

/mob/living/simple_animal/hostile/human/frontier/reaper
	name = "Frontier Reaper"
	desc = "Heavy jump-capable autonomous mini-Titan armed with twin plasma cannons."
	health = 380
	maxHealth = 380
	titan_meter_reward = 18

/mob/living/simple_animal/hostile/human/frontier/boss_titan
	name = "Apex Boss Auto-Titan"
	desc = "Autonomous mercenary Titan guarding the Frontier sector."
	health = 650
	maxHealth = 650
	titan_meter_reward = 35

// Orbital Drop-Pod Squad Spawner
/obj/structure/frontier_drop_pod
	name = "orbital drop-pod"
	desc = "Charred orbital infantry drop-pod."
	icon = 'icons/obj/titanfall.dmi'
	icon_state = "drop_pod"
	anchored = TRUE
	density = TRUE
	var/squad_kind = "grunt"
	var/deployed = FALSE

/// Spawns a Frontier AI squad beside this drop-pod.
/obj/structure/frontier_drop_pod/proc/deploy_squad(count = 3)
	if (deployed)
		return 0
	deployed = TRUE
	var/turf/T = get_turf(src)
	if (!T)
		return 0
	var/unit_path = /mob/living/simple_animal/hostile/human/frontier/grunt
	switch (squad_kind)
		if ("spectre") unit_path = /mob/living/simple_animal/hostile/human/frontier/spectre
		if ("stalker") unit_path = /mob/living/simple_animal/hostile/human/frontier/stalker
		if ("reaper") unit_path = /mob/living/simple_animal/hostile/human/frontier/reaper
	var/spawned = 0
	for (var/i in 1 to count)
		var/turf/spot = T
		for (var/turf/cand in range(1, T))
			if (!cand.density)
				spot = cand
				break
		new unit_path(spot)
		spawned++
	visible_message("<span class='warning'>[src] blows its hatches, deploying [spawned] Frontier unit\s!</span>")
	return spawned
