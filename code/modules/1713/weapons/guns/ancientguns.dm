///for fire lances, hand cannons, arquebuses

obj/item/weapon/gun/projectile/ancient
	name = "ancient handgun"
	desc = "An ancient handheld blackpowder gun"
	icon = 'icons/obj/guns/ancient.dmi'
	icon_state = "handcannon"
	item_state = "musket"
	w_class = ITEM_SIZE_HUGE
	throw_range = 3
	throw_speed = 2
	force = 13
	throwforce = 8
	max_shells = 1 //duh
	slot_flags = SLOT_SHOULDER
	caliber = "stoneball"
	shake_strength = 5 //extra kickback
	handle_casings = REMOVE_CASINGS
	load_method = SINGLE_CASING
	ammo_type = /obj/item/ammo_casing/stoneball
	load_shell_sound = 'sound/weapons/guns/interact/clip_reload.ogg'
	gun_type = GUN_TYPE_RIFLE
	attachment_slots = ATTACH_BARREL
	KD_chance = KD_CHANCE_HIGH
	stat = "rifle"
	move_delay = 5
	fire_delay = 12
	var/lighted = FALSE
	var/gunpowder = FALSE
	var/bullet = FALSE
	var/one_handed = FALSE // fires with the other hand full
	gtype = "rifle"
	accuracy = 5

	load_delay = 200

obj/item/weapon/gun/projectile/ancient/firelance
	name = "fire lance"
	desc = "A spear with a gunpowder container near the tip, that can be filled with gunpowder and projectiles."
	icon_state = "firelance0"
	item_state = "firelance"
	shake_strength = 4
	throw_speed = 4
	throw_range = 7
	cooldownw = 11
	force = 25
	throwforce = 12
	sharp = TRUE
	edge = TRUE

	load_delay = 150

obj/item/weapon/gun/projectile/ancient/handcannon
	name = "handcannon"
	desc = "A crude handcannon, consisting on an iron barrel with a wood stock attached."
	icon_state = "handcannon"
	item_state = "handcannon"

obj/item/weapon/gun/projectile/ancient/arquebus
	name = "arquebus"
	desc = "An iron barrel attached to a wood stock, with a piece of metal in the middle to hold the arquebus still, increasing accuracy."
	icon_state = "arquebus"
	item_state = "arquebus"
	attachment_slots = ATTACH_IRONSIGHTS
	fire_delay = 9
	shake_strength = 4

obj/item/weapon/gun/projectile/ancient/matchlock
	name = "matchlock musket"
	desc = "A musket using the matchlock system, where lighted match acts as the fuse, activated by a trigger."
	icon_state = "matchlock"
	item_state = "matchlock"
	attachment_slots = ATTACH_IRONSIGHTS
	fire_delay = 3
	shake_strength = 3

obj/item/weapon/gun/projectile/ancient/jezailmatchlock
	name = "Jezail matchlock musket"
	desc = "An Arabic musket using the matchlock system, where lighted match acts as the fuse, activated by a trigger."
	icon_state = "matchlock_jezail"
	item_state = "matchlock"
	attachment_slots = ATTACH_IRONSIGHTS
	fire_delay = 3.2
	shake_strength = 2.8

obj/item/weapon/gun/projectile/ancient/tanegashima
	name = "tanegashima"
	desc = "A musket using the matchlock system, where lighted match acts as the fuse, activated by a trigger. This one being Japanese, introduced to them via the Portuguese."
	icon_state = "tanegashima"
	item_state = "tanegashima"
	attachment_slots = ATTACH_IRONSIGHTS
	fire_delay = 3
	shake_strength = 3

obj/item/weapon/gun/projectile/ancient/matchlock/arquebus
	name = "matchlock arquebus"
	desc = "A light matchlock long gun. The burning match drops into the pan when the trigger is pulled."
	icon_state = "matchlock_arquebus"
	item_state = "arquebus"

obj/item/weapon/gun/projectile/ancient/matchlock/arquebus/forkrest
	name = "rested matchlock arquebus"
	desc = "A matchlock arquebus with a forked rest to prop the barrel on. Steadier to aim, slower to carry."
	icon_state = "matchlock_arquebus_forkrest"
	accuracy = 6
	move_delay = 6

obj/item/weapon/gun/projectile/ancient/matchlock/caliver
	name = "caliver"
	desc = "A matchlock musket made to one standard bore, so one size of ball fits every caliver."
	icon_state = "matchlock_caliver"

obj/item/weapon/gun/projectile/ancient/matchlock/musketoon
	name = "matchlock musketoon"
	desc = "A short matchlock musket for riders and boat crews. Handier to carry, less accurate."
	icon_state = "matchlock_musketoon"
	item_state = "musketoon"
	w_class = ITEM_SIZE_LARGE
	accuracy = 4
	move_delay = 4

obj/item/weapon/gun/projectile/ancient/matchlock/carabine
	name = "matchlock pistol"
	desc = "A short matchlock pistol that fires with one hand."
	icon_state = "matchlock_carabine"
	item_state = "pistol"
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_HOLSTER|SLOT_POCKET|SLOT_BELT
	gun_type = GUN_TYPE_PISTOL
	stat = "pistol"
	gtype = "pistol"
	KD_chance = KD_CHANCE_LOW
	one_handed = TRUE
	accuracy = 3
	move_delay = 3
	shake_strength = 2

obj/item/weapon/gun/projectile/ancient/matchlock/handgonne
	name = "matchlock handgonne"
	desc = "A small hand cannon fitted with a matchlock, light enough to fire with one hand."
	icon_state = "matchlock_handgonne"
	item_state = "pistol"
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_HOLSTER|SLOT_POCKET|SLOT_BELT
	gun_type = GUN_TYPE_PISTOL
	stat = "pistol"
	gtype = "pistol"
	KD_chance = KD_CHANCE_LOW
	one_handed = TRUE
	accuracy = 3
	move_delay = 3
	shake_strength = 2

obj/item/weapon/gun/projectile/ancient/matchlock/istinggar
	name = "istinggar"
	desc = "A matchlock musket of the Malay world, long in the barrel with a curved butt."
	icon_state = "istinggar"

obj/item/weapon/gun/projectile/ancient/matchlock/huochai
	name = "huochai shouqiang"
	desc = "A Chinese matchlock hand gun, its match held in a serpentine over the pan."
	icon_state = "huochai_shougiang"
	item_state = "pistol"
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_HOLSTER|SLOT_POCKET|SLOT_BELT
	gun_type = GUN_TYPE_PISTOL
	stat = "pistol"
	gtype = "pistol"
	KD_chance = KD_CHANCE_LOW
	one_handed = TRUE
	accuracy = 3
	move_delay = 3
	shake_strength = 2

obj/item/weapon/gun/projectile/ancient/tanegashima/hinawaju
	name = "hinawaju"
	desc = "A long Japanese matchlock musket, the foot soldier's tanegashima."
	icon_state = "tanegashima_hinawaju"

obj/item/weapon/gun/projectile/ancient/tanegashima/bajozutsu
	name = "bajozutsu"
	desc = "A Japanese matchlock horse pistol, fired with one hand from the saddle."
	icon_state = "tanegashima_bajozutsu"
	item_state = "pistol"
	w_class = ITEM_SIZE_SMALL
	slot_flags = SLOT_HOLSTER|SLOT_POCKET|SLOT_BELT
	gun_type = GUN_TYPE_PISTOL
	stat = "pistol"
	gtype = "pistol"
	KD_chance = KD_CHANCE_LOW
	one_handed = TRUE
	accuracy = 3
	move_delay = 3
	shake_strength = 2

/obj/item/weapon/gun/projectile/ancient/attack_self(mob/user)
	return

/obj/item/weapon/gun/projectile/ancient/attackby(obj/W as obj, mob/user as mob)
	if (istype(W, /obj/item/flashlight))
		var/obj/item/flashlight/FL = W
		if (gunpowder && bullet && !lighted && FL.on)
			lighted = TRUE
			var/turf/target = null
			var/dirpick = 6
			if (istype(src, /obj/item/weapon/gun/projectile/ancient/firelance))
				dirpick = 4
			if (user.dir == NORTH)
				target = locate(user.x,user.y+dirpick,user.z)
			else if (user.dir == SOUTH)
				target = locate(user.x,user.y-dirpick,user.z)
			else if (user.dir == EAST)
				target = locate(user.x+dirpick,user.y,user.z)
			else if (user.dir == WEST)
				target = locate(user.x-dirpick,user.y,user.z)
			if (target)
				afterattack(target, user, FALSE)
			return
	else if (istype(W, /obj/item/weapon/reagent_containers))
		if (gunpowder)
			to_chat(user, "<span class='notice'>The [src] is already packed with gunpowder.</span>")
			return
		else if (!W.reagents.has_reagent("gunpowder",1))
			to_chat(user, "<span class = 'notice'>You need enough gunpowder in a gunpowder container in your hands to fill \the [src].</span>")
			return
		else
			to_chat(user, "<span class='notice'>You begin packing \the [src] with gunpowder...</span>")
			if (ishuman(user))
				var/mob/living/human/H = user
				if (do_after(user, (60 / H.getStatCoeff(stat)), src, can_move = TRUE))
					if (!gunpowder)
						if (W.reagents.has_reagent("gunpowder",1))
							to_chat(user, "<span class='notice'>You finish packing \the [src] with gunpowder.</span>")
							W.reagents.remove_reagent("gunpowder",1)
							gunpowder = TRUE
							return
						else
							to_chat(user, "<span class = 'notice'>You need enough gunpowder in a gunpowder container in your hands to fill \the [src].</span>")
							return
			else
				if (do_after(user, 60, src, can_move = TRUE))
					if (!gunpowder)
						if (W.reagents.has_reagent("gunpowder",1))
							to_chat(user, "<span class='notice'>You finish packing \the [src] with gunpowder.</span>")
							W.reagents.remove_reagent("gunpowder",1)
							gunpowder = TRUE
							return
						else
							to_chat(user, "<span class = 'notice'>You need enough gunpowder in a gunpowder container in your hands to fill \the [src].</span>")
							return
	else if (istype(W, /obj/item/ammo_casing/musketball))
		// A paper cartridge holds the charge and the ball: tear it, pour, ram.
		if (gunpowder || bullet)
			to_chat(user, "<span class='notice'>\The [src] is already charged.</span>")
			return
		to_chat(user, "<span class='notice'>You begin loading \the [src] with \the [W]...</span>")
		if (!do_after(user, ancient_load_delay(user), src, can_move = TRUE) || QDELETED(W) || W.loc != user || gunpowder || bullet)
			return
		gunpowder = TRUE
		ancient_chamber(new /obj/item/ammo_casing/musketball, user)
		qdel(W)
	else if (ancient_ball_casing(W))
		var/obj/item/stack/ammopart/ST = W
		if (!gunpowder)
			to_chat(user, "<span class='notice'>You need to put in the gunpowder first.</span>")
			return
		if (bullet)
			to_chat(user, "<span class='notice'>There is already a projectile inside.</span>")
			return
		to_chat(user, "<span class='notice'>You begin loading \the [src] with \the [W]...</span>")
		if (!do_after(user, ancient_load_delay(user), src, can_move = TRUE) || QDELETED(ST) || ST.loc != user || bullet)
			return
		var/casing_type = ancient_ball_casing(ST)
		ancient_chamber(new casing_type, user)
		ST.use(1)
	else
		..()

// The round a loose ball loads as: stone shot, or a lead musket ball.
/// Returns the casing type for the ammo part W, or null when it is not a ball.
/obj/item/weapon/gun/projectile/ancient/proc/ancient_ball_casing(obj/item/W)
	if (istype(W, /obj/item/stack/ammopart/stoneball))
		return /obj/item/ammo_casing/stoneball
	if (istype(W, /obj/item/stack/ammopart/musketball))
		return /obj/item/ammo_casing/musketball
	return null

/// Returns the time user takes to load the gun, shorter with higher stats.
/obj/item/weapon/gun/projectile/ancient/proc/ancient_load_delay(mob/user)
	if (ishuman(user))
		var/mob/living/human/H = user
		return 100 / H.getStatCoeff(stat)
	return 100

/// Loads the casing C into the gun for user and updates its icon.
/obj/item/weapon/gun/projectile/ancient/proc/ancient_chamber(obj/item/ammo_casing/C, mob/user)
	to_chat(user, "<span class='notice'>You load \the [src].</span>")
	bullet = TRUE
	loaded += C
	if (istype(src, /obj/item/weapon/gun/projectile/ancient/firelance))
		icon_state = "firelance1"
	if (istype(src, /obj/item/weapon/gun/projectile/ancient/matchlock) || istype(src, /obj/item/weapon/gun/projectile/ancient/tanegashima))
		icon_state = "[initial(icon_state)]_cocked"
	if (istype(src, /obj/item/weapon/gun/projectile/ancient/tanegashima))
		lighted = TRUE

/obj/item/weapon/gun/projectile/ancient/special_check(mob/user)
	if (ishuman(user))
		var/mob/living/human/H = user
		if (H.faction_text == INDIANS)
			to_chat(user, "<span class='warning'>You don't know how to use this.</span>")
			return FALSE
	if (!gunpowder)
		to_chat(user, "<span class='warning'>You can't fire \the [src] without gunpowder!</span>")
		return FALSE
	if (!bullet)
		to_chat(user, "<span class='warning'>You can't fire \the [src] without a projectile!</span>")
		return FALSE
	if (!lighted && !istype(src, /obj/item/weapon/gun/projectile/ancient/matchlock) && !istype(src, /obj/item/weapon/gun/projectile/ancient/tanegashima))
		to_chat(user, "<span class='warning'>You can't fire \the [src] without lighting it!</span>")
		return FALSE
	if (!one_handed && !(user.has_empty_hand(both = FALSE)) && (istype(src, /obj/item/weapon/gun/projectile/ancient/matchlock) || istype(src, /obj/item/weapon/gun/projectile/ancient/tanegashima)))
		to_chat(user, "<span class='warning'>You need both hands to fire \the [src]!</span>")
		return FALSE
	return ..()

/obj/item/weapon/gun/projectile/ancient/unload_ammo(mob/user, var/allow_dump=1)
	return

/obj/item/weapon/gun/projectile/ancient/handle_post_fire()
	..()
	loaded = list()
	chambered = null
	gunpowder = FALSE
	lighted = FALSE
	bullet = FALSE
	if (istype(src, /obj/item/weapon/gun/projectile/ancient/firelance))
		icon_state = "firelance0"
	if (istype(src, /obj/item/weapon/gun/projectile/ancient/matchlock) || istype(src, /obj/item/weapon/gun/projectile/ancient/tanegashima))
		icon_state = initial(icon_state)
	spawn (1)
		new/obj/effect/effect/smoke/chem(get_step(src, dir))
	spawn (5)
		new/obj/effect/effect/smoke/chem(get_step(src, dir))
	spawn (12)
		new/obj/effect/effect/smoke/chem(get_step(src, dir))