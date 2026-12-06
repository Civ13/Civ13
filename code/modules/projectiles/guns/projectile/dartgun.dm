//default dart
/obj/item/projectile/bullet/chemdart
	name = "dart"
	icon_state = "dart"
	damage = 5
	sharp = TRUE
	embed = TRUE //the dart is shot fast enough to pierce space suits, so I guess splintering inside the target can be a thing. Should be rare due to low damage.
	var/reagent_amount = 15
	kill_count = 15 //shorter range

	muzzle_type = null

/obj/item/projectile/bullet/chemdart/New()
	reagents = new/datum/reagents(reagent_amount)
	reagents.my_atom = src

/obj/item/projectile/bullet/chemdart/on_hit(var/atom/target, var/blocked = FALSE, var/def_zone = null)
	if(blocked < 2 && isliving(target))
		var/mob/living/L = target
		if(L.can_inject(target_zone=def_zone))
			reagents.trans_to_mob(L, reagent_amount, CHEM_BLOOD)


//bone dart
/obj/item/projectile/bullet/chemdart/bone
	name = "bone dart"
	icon_state = "bdart"
	damage = 2.5
	reagent_amount = 7

//DARTS WHAT HOLD CHEMICALS
/obj/item/ammo_casing/chemdart
	name = "chemical dart"
	desc = "A small hardened, hollow dart."
	icon_state = "dart"
	caliber = "dart"
	projectile_type = /obj/item/projectile/bullet/chemdart

/obj/item/ammo_casing/chemdart/expend()
	qdel(src)

/obj/item/ammo_casing/chemdart/bone
	name = "bone dart"
	desc = "A small hardened, hollow dart."
	icon_state = "bdart"
	projectile_type = /obj/item/projectile/bullet/chemdart/bone

//BASE FANCY DART GUN MAGAZINE
/obj/item/ammo_magazine/chemdart
	name = "dart cartridge"
	desc = "A rack of hollow darts."
	icon_state = "darts"
	item_state = "darts"
	mag_type = MAGAZINE
	caliber = "dart"
	ammo_type = /obj/item/ammo_casing/chemdart
	max_ammo = 10
	multiple_sprites = TRUE

/obj/item/ammo_magazine/chemdart/mag
	name = "dart magazine"
	desc = "A magazine of hollow darts."
	icon_state = "dartmag"
	item_state = "dartmag"
	mag_type = MAGAZINE
	caliber = "dart"
	ammo_type = /obj/item/ammo_casing/chemdart
	max_ammo = 5
	multiple_sprites = TRUE

//IMAGINARY DARTGUN BASE
/obj/item/weapon/gun/projectile/dartgun
	icon = 'icons/obj/guns/dartgun.dmi'
	base_icon = "blowgun"
	var/list/beakers = list() //All containers inside the gun.
	var/list/mixing = list() //Containers being used for mixing.
	var/max_beakers = 1
	var/container_type = /obj/item/weapon/reagent_containers
	var/list/starting_chems = null
	move_delay=2
	fire_delay=6
	burst=1
	max_shells = 1
	muzzle_flash = FALSE


//FANCY DART GUN
/obj/item/weapon/gun/projectile/dartgun/dartgun
	name = "dart gun"
	desc = "Zeng-Hu Pharmaceutical's entry into the arms market, the Z-H P Artemis is a gas-powered dart gun capable of delivering chemical cocktails swiftly across short distances."

	icon_state = "dartgun-empty"

	item_state = null
	base_icon = "dartgun-empty"
	w_class = ITEM_SIZE_LARGE
	load_method = SINGLE_CASING|MAGAZINE
	load_delay = 8
	slot_flags = SLOT_BELT
	ammo_type = /obj/item/ammo_casing/chemdart
	weight = 3
	force = 10
	throwforce = 20
	attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE
	caliber = "dart"
	fire_sound = 'sound/weapons/guns/interact/garandload.ogg'
	shake_strength = FALSE
	magazine_type = /obj/item/ammo_magazine/chemdart
	auto_eject = FALSE
	gtype = "none"
	beakers = list() //All containers inside the gun.
	mixing = list() //Containers being used for mixing.
	max_beakers = 3
	container_type = /obj/item/weapon/reagent_containers/glass/beaker
	muzzle_flash = FALSE

/obj/item/weapon/gun/projectile/dartgun/New()
	..()
	if(starting_chems)
		for(var/chem in starting_chems)
			var/obj/B = new container_type(src)
			B.reagents.add_reagent(chem, 60)
			beakers += B
	update_icon()

/obj/item/weapon/gun/projectile/dartgun/dartgun/update_icon()
	icon_state = "dartgun-[ammo_magazine ? round(ammo_magazine.stored_ammo.len, 2) : "empty"]"


	//BLOWGUN
/obj/item/weapon/gun/projectile/dartgun/blowgun
	name = "blow gun"
	desc = "A bamboo tube used to spit single darts."
	icon_state = "blowgun"
	base_icon = "blowgun"
	item_state = "blowgun"
	w_class = ITEM_SIZE_NORMAL
	load_method = SINGLE_CASING
	load_delay = 4
	slot_flags = SLOT_BELT
	ammo_type = /obj/item/ammo_casing/chemdart
	weight = 0.9
	force = 3
	throwforce = 20
	caliber = "dart"
	fire_sound = 'sound/weapons/guns/fire/Crossbow.ogg'
	bulletinsert_sound = 'sound/items/matchstick_hit.ogg'
	shake_strength = 0
	auto_eject = FALSE
	gtype = "none"
	max_beakers = 1
	beakers = list() //All containers inside the gun.
	mixing = list() //Containers being used for mixing.
	container_type = /obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot
	muzzle_flash = FALSE

/obj/item/weapon/gun/projectile/dartgun/consume_next_projectile()
	. = ..()
	var/obj/item/projectile/bullet/chemdart/dart = .
	if(istype(dart))
		fill_dart(dart)

/obj/item/weapon/gun/projectile/dartgun/examine(mob/user)
	//update_icon()
	//if (!..(user, 2))
	//	return
	..()
	if (beakers.len)
		to_chat(user, "<span class = 'notice'>[src] contains:</span>")
		for(var/obj/item/weapon/reagent_containers/B in beakers)
			if(B.reagents && B.reagents.reagent_list.len)
				for(var/datum/reagent/R in B.reagents.reagent_list)
					to_chat(user, "<span class = 'notice'>[R.volume] units of [R.name]</span>")

/obj/item/weapon/gun/projectile/dartgun/attackby(obj/item/I as obj, mob/user as mob)
	if (..()) // handle attachments
		return TRUE

	if(istype(I, /obj/item/weapon/reagent_containers))
		if(!istype(I, container_type))
			to_chat(user, "<span class = 'notice'>[I] doesn't seem to fit into [src].</span>")
			return
		if(beakers.len >= max_beakers)
			to_chat(user, "<span class = 'notice'>[src] already has [max_beakers] beakers in it - another one isn't going to fit!</span>")
			return
		var/obj/item/weapon/reagent_containers/B = I
		user.drop_item()
		B.loc = src
		beakers += B
		to_chat(user, "<span class = 'notice'>You slot [B] into [src].</span>")
		updateUsrDialog()
		return TRUE
	..()

//fills the given dart with reagents
/// Fills dart with reagents from the mixed beakers.
/obj/item/weapon/gun/projectile/dartgun/proc/fill_dart(var/obj/item/projectile/bullet/chemdart/dart)
	if(mixing.len)
		var/mix_amount = dart.reagent_amount/mixing.len
		for(var/obj/item/weapon/reagent_containers/B in mixing)
			B.reagents.trans_to_obj(dart, mix_amount)

/obj/item/weapon/gun/projectile/dartgun/attack_self(mob/user)
	ui_interact(user)

/obj/item/weapon/gun/projectile/dartgun/ui_actions(ui_key)
	if (ui_key != "main")
		return ..()
	return list("mix", "stop_mix", "eject", "eject_cart")

// Mixing control: each inserted container with its contents, and the dart cartridge.
/obj/item/weapon/gun/projectile/dartgun/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	if (ui_key != "main")
		return ..()
	var/list/items = list()
	var/i = 1
	for (var/obj/item/weapon/reagent_containers/B in beakers)
		var/list/contents_text = list()
		if (B.reagents && B.reagents.reagent_list.len)
			for (var/datum/reagent/R in B.reagents.reagent_list)
				contents_text += "[R.volume] units of [R.name]"
		var/mixed = check_beaker_mixing(B)
		var/beaker_ref = "\ref[B]"
		items += list(panel_item("[B] [i]", contents_text.len ? jointext(contents_text, ", ") : "Empty", list(
			panel_button(mixed ? "Mixing" : "Not mixing", mixed ? "stop_mix" : "mix", beaker_ref, selected = mixed),
			panel_button("Eject", "eject", beaker_ref))))
		i++
	var/list/sections = list(panel_section("Containers", items = items, empty = "There is no container inserted!"))
	if (ammo_magazine)
		var/shots = ammo_magazine.stored_ammo ? ammo_magazine.stored_ammo.len : 0
		sections += list(panel_section("Dart cartridge", rows = list(
			panel_row("Shots", shots ? "[shots] remaining" : "Empty", shots ? null : "warn", list(panel_button("Eject", "eject_cart"))))))
	open_panel(user, "[name] mixing control", 440, 380, sections, ui = ui, force_open = force_open)

/// Returns TRUE when beaker B is selected for mixing.
/obj/item/weapon/gun/projectile/dartgun/proc/check_beaker_mixing(var/obj/item/B)
	if(!mixing || !beakers)
		return FALSE
	for(var/obj/item/M in mixing)
		if(M == B)
			return TRUE
	return FALSE

// Resolve only against the containers still attached to this gun. Stale panel
// actions must not be interpreted as positions in a reordered list.
/// Returns the attached beaker matching beaker_ref, or null.
/obj/item/weapon/gun/projectile/dartgun/proc/attached_beaker_with_ref(beaker_ref)
	for (var/obj/item/weapon/reagent_containers/B in beakers)
		if (!QDELETED(B) && B.loc == src && "\ref[B]" == beaker_ref)
			return B
	return null

/obj/item/weapon/gun/projectile/dartgun/Topic(href, href_list)
	if (..()) return TRUE
	add_fingerprint(usr)
	if (href_list["stop_mix"])
		var/obj/item/weapon/reagent_containers/B = attached_beaker_with_ref(href_list["stop_mix"])
		if (B)
			mixing -= B
	else if (href_list["mix"])
		var/obj/item/weapon/reagent_containers/B = attached_beaker_with_ref(href_list["mix"])
		if (B)
			mixing |= B
	else if (href_list["eject"])
		var/obj/item/weapon/reagent_containers/B = attached_beaker_with_ref(href_list["eject"])
		if (B)
			to_chat(usr, "You remove [B] from [src].")
			mixing -= B
			beakers -= B
			B.loc = get_turf(src)
	else if (href_list["eject_cart"])
		unload_ammo(usr)
	updateUsrDialog()
	return

/obj/item/weapon/gun/projectile/dartgun/bolt
	name = "bolt action dart gun"
	desc = "A single shot dart gun operated by bolt."
	icon_state = "dartbolt"
	base_icon = "dartbolt"
	item_state = "dartbolt"
	w_class = ITEM_SIZE_LARGE
	load_method = SINGLE_CASING
	max_shells = 1
	load_delay = 8
	slot_flags = SLOT_SHOULDER
	ammo_type = /obj/item/ammo_casing/chemdart
	weight = 4.5
	force = 10
	throwforce = 20
	attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE
	caliber = "dart"
	fire_sound = 'sound/weapons/guns/interact/garandload.ogg'
	shake_strength = 0
	auto_eject = TRUE
	gtype = "none"
	max_beakers = 1
	beakers = list() //All containers inside the gun.
	mixing = list() //Containers being used for mixing.
	container_type = /obj/item/weapon/reagent_containers/glass/bottle
	var/bolt_open = TRUE
	var/bolt_safety = TRUE

/obj/item/weapon/gun/projectile/dartgun/bolt/update_icon()

	if (loaded.len >= max_shells)
		icon_state = base_icon
	else
		icon_state = "[base_icon]_open"
	update_held_icon()
	return


/obj/item/weapon/gun/projectile/dartgun/mag
	name = "semi-automatic dart gun"
	desc = "A single shot dart gun operated by bolt."
	icon_state = "magdart"

	item_state = null
	base_icon = "magdart"
	w_class = ITEM_SIZE_LARGE
	load_method = SINGLE_CASING|MAGAZINE
	load_delay = 8
	slot_flags = SLOT_SHOULDER
	ammo_type = /obj/item/ammo_casing/chemdart
	weight = 3
	force = 10
	throwforce = 20
	attachment_slots = ATTACH_IRONSIGHTS|ATTACH_SCOPE
	caliber = "dart"
	fire_sound = 'sound/weapons/guns/interact/garandload.ogg'
	shake_strength = 0
	magazine_type = /obj/item/ammo_magazine/chemdart/mag
	auto_eject = TRUE
	gtype = "none"
	beakers = list() //All containers inside the gun.
	mixing = list() //Containers being used for mixing.
	max_beakers = 1
	container_type = /obj/item/weapon/reagent_containers/glass/bottle
	starting_chems = null

/obj/item/weapon/gun/projectile/dartgun/mag/update_icon()
	if (ammo_magazine)
		icon_state = base_icon
		item_state = base_icon
	else
		icon_state = "[base_icon]_open"
		item_state = base_icon
	update_held_icon()
	return
