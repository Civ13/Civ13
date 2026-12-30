// Frontier Anti-Titan weapons, Pilot primaries, Pilot ordnance, and Data Knife.

// ---- Anti-Titan Weapons ----

/obj/item/weapon/titanfall_antititan
	name = "anti-Titan launcher"
	desc = "Heavy Frontier anti-armor weapon."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "charge_rifle"
	item_state = "charge_rifle"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_LARGE
	var/ammo = 8
	var/max_ammo = 8
	var/titan_damage = 140
	var/infantry_damage = 45
	var/fire_delay = 15
	var/next_fire = 0
	var/weapon_kind = "charge_rifle"

/obj/item/weapon/titanfall_antititan/charge_rifle
	name = "Charge Rifle"
	desc = "Directed-energy anti-Titan beam rifle. Charges briefly before firing a high-penetration thermal beam."
	icon_state = "charge_rifle"
	ammo = 15
	max_ammo = 15
	titan_damage = 135
	infantry_damage = 75
	fire_delay = 18
	weapon_kind = "charge_rifle"

/obj/item/weapon/titanfall_antititan/archer
	name = "Archer Heavy Rocket"
	desc = "Lock-on anti-Titan missile launcher. Locks onto Titan heat signatures for heavy armor damage."
	icon_state = "archer"
	item_state = "archer"
	ammo = 6
	max_ammo = 6
	titan_damage = 220
	infantry_damage = 60
	fire_delay = 25
	weapon_kind = "archer"

/obj/item/weapon/titanfall_antititan/mgl
	name = "MGL Mag Launcher"
	desc = "Magnetic grenade launcher whose rounds curve toward heavy Titan armor and machinery."
	icon_state = "mgl"
	item_state = "mgl"
	ammo = 12
	max_ammo = 12
	titan_damage = 110
	infantry_damage = 40
	fire_delay = 10
	weapon_kind = "mgl"

/obj/item/weapon/titanfall_antititan/thunderbolt
	name = "LG-97 Thunderbolt EMP"
	desc = "Fires an electromagnetic plasma sphere that arcs EMP bolts into nearby Titans and shields."
	icon_state = "thunderbolt"
	item_state = "thunderbolt"
	ammo = 6
	max_ammo = 6
	titan_damage = 160
	infantry_damage = 35
	fire_delay = 22
	weapon_kind = "thunderbolt"

/obj/item/weapon/titanfall_antititan/afterattack(atom/target, mob/user, proximity)
	if (!istype(user, /mob/living/human) || !target || target == user)
		return
	if (world.time < next_fire)
		return
	if (ammo <= 0)
		to_chat(user, "[name] is out of ammunition.")
		return
	var/mob/living/human/H = user
	next_fire = world.time + fire_delay
	ammo--
	var/turf/T = get_turf(target)
	if (!T)
		return
	shot_drawn(H, T)
	var/hit_titan = FALSE
	var/obj/structure/titan/target_titan = istype(target, /obj/structure/titan) ? target : (locate() in T) // any storey
	if (target_titan)
		target_titan.take_titan_damage(titan_damage, name)
		hit_titan = TRUE
		pilot_charge_titan_meter(H, 12, "Anti-Titan hit")
		H.visible_message("<span class='danger'>[H] fires [name] into [target_titan]!</span>")
	else if (isliving(target))
		var/mob/living/L = target
		L.adjustBruteLoss(infantry_damage)
		L.updatehealth()
		pilot_charge_titan_meter(H, 5, "combat hit")
		H.visible_message("<span class='warning'>[H] fires [name] at [L]!</span>")
	if (weapon_kind == "thunderbolt")
		for (var/obj/structure/titan/near_t in range(3, T))
			if (near_t != target_titan)
				near_t.take_titan_damage(75, "Thunderbolt EMP arc")
				hit_titan = TRUE
	if (!hit_titan && !isliving(target))
		H.visible_message("<span class='warning'>[H] discharges [name] toward [target].</span>")

// ---- Frontier Pilot Primaries ----

/obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4/r201
	name = "R-201 Carbine"
	desc = "Standard-issue Frontier assault carbine with steady recoil and reliable mid-range handling."

/obj/item/weapon/gun/projectile/submachinegun/mp40/mp5/car_smg
	name = "C.A.R. SMG"
	desc = "Combat Advanced Round submachine gun tuned for high-speed hipfire while wallrunning."

/obj/item/weapon/gun/projectile/semiautomatic/svd/kraber
	name = "Kraber-AP Sniper"
	desc = "Heavy anti-materiel bolt rifle chambered in high-velocity armor-piercing rounds."

// ---- Pilot Ordnance ----

/obj/item/weapon/frontier_ordnance
	name = "Frontier ordnance"
	desc = "Tactical Pilot grenade."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "arc_grenade"
	item_state = "arc_grenade"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	var/ordnance_kind = "arc_grenade"

/obj/item/weapon/frontier_ordnance/arc_grenade
	name = "Arc Grenade"
	desc = "EMP grenade that strips Titan shields and briefly stuns hostile electronics."
	ordnance_kind = "arc_grenade"

/obj/item/weapon/frontier_ordnance/firestar
	name = "Firestar"
	desc = "Throwing thermite star that burns fiercely on impact."
	icon_state = "firestar"
	item_state = "firestar"
	ordnance_kind = "firestar"

/obj/item/weapon/frontier_ordnance/gravity_star
	name = "Gravity Star"
	desc = "Micro-singularity star that pulls nearby enemies inward before detonating."
	icon_state = "gravity_star"
	item_state = "gravity_star"
	ordnance_kind = "gravity_star"

/obj/item/weapon/frontier_ordnance/afterattack(atom/target, mob/user, proximity)
	if (!istype(user, /mob/living/human) || !target || target == user)
		return
	var/turf/T = get_turf(target)
	if (!T)
		return
	var/mob/living/human/H = user
	H.unEquip(src, TRUE)
	throw_drawn(H, T)
	forceMove(T)
	H.visible_message("<span class='warning'>[H] hurls [name] at [target]!</span>")
	switch (ordnance_kind)
		if ("arc_grenade")
			for (var/obj/structure/titan/GT in range(3, T))
				GT.shield = 0
				GT.take_titan_damage(45, "Arc Grenade EMP")
			for (var/mob/living/M in range(3, T))
				if (M != H)
					M.Weaken(2)
					M.adjustBurnLoss(15)
		if ("firestar")
			for (var/mob/living/M in range(2, T))
				M.adjustBurnLoss(45)
			for (var/obj/structure/titan/FT in range(2, T))
				FT.take_titan_damage(95, "Firestar thermite")
		if ("gravity_star")
			for (var/mob/living/M in range(3, T))
				if (M != H)
					var/turf/from = M.loc
					step_towards(M, T)
					M.pull_drawn(from)
					M.adjustBruteLoss(25)
	qdel(src)

// ---- Data Knife (hacks enemy Spectres) ----

/obj/item/weapon/data_knife
	name = "Data Knife"
	desc = "Frontier combat blade with an encrypted jack for hacking Spectres and security consoles."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "data_knife"
	item_state = "data_knife"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_SMALL
	force = 18

/// Issues H's selected Frontier Primary, Anti-Titan weapon, Ordnance, and Data Knife.
/proc/frontier_issue_pilot_arsenal(mob/living/human/H)
	if (!istype(H))
		return FALSE
	var/turf/T = get_turf(H)
	if (!T)
		return FALSE
	var/primary_path = /obj/item/weapon/gun/projectile/submachinegun/m16/commando/m4/r201
	if (H.pilot_primary_pref == "car_smg")
		primary_path = /obj/item/weapon/gun/projectile/submachinegun/mp40/mp5/car_smg
	else if (H.pilot_primary_pref == "kraber")
		primary_path = /obj/item/weapon/gun/projectile/semiautomatic/svd/kraber
	var/at_path = /obj/item/weapon/titanfall_antititan/charge_rifle
	switch (H.pilot_antititan_pref)
		if ("archer") at_path = /obj/item/weapon/titanfall_antititan/archer
		if ("mgl") at_path = /obj/item/weapon/titanfall_antititan/mgl
		if ("thunderbolt") at_path = /obj/item/weapon/titanfall_antititan/thunderbolt
	var/ord_path = /obj/item/weapon/frontier_ordnance/arc_grenade
	if (H.pilot_ordnance_pref == "firestar")
		ord_path = /obj/item/weapon/frontier_ordnance/firestar
	else if (H.pilot_ordnance_pref == "gravity_star")
		ord_path = /obj/item/weapon/frontier_ordnance/gravity_star
	new primary_path(T)
	new at_path(T)
	new ord_path(T)
	new /obj/item/weapon/data_knife(T)
	to_chat(H, "Issued Frontier Pilot loadout to your bay deck.")
	return TRUE
