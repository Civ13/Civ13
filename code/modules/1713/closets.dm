/obj/structure/closet/cabinet
	name = "cabinet"
	desc = "Old will forever be in fashion."
	icon_state = "cabinet_closed"
	icon_closed = "cabinet_closed"
	icon_opened = "cabinet_open"

/obj/structure/closet/cabinet/ceiling
	name = "cabinet"
	desc = "Old will forever be in fashion."
	icon_state = "cabinet_closed_ceiling"
	icon_closed = "cabinet_closed_ceiling"
	icon_opened = "cabinet_open_ceiling"
	anchored = TRUE
	store_mobs = FALSE

/obj/structure/closet/cabinet/first_aid
	name = "first-aid closet"
	desc = "A wall-mounted storage unit for first-aid supplies."
	icon_state = "medical_wall"
	icon_closed = "medical_wall"
	icon_opened = "medical_wall_open"
	anchored = TRUE
	density =  FALSE
	wall_mounted = TRUE
	storage_capacity = 2
	store_mobs = FALSE
	New()
		..()
		new /obj/item/weapon/storage/firstaid/advsmall(src)

/obj/structure/closet/cabinet/defibrillator
	name = "defibrillator closet"
	desc = "A wall-mounted storage unit for a defibrillator."
	icon_state = "defib_wall"
	icon_closed = "defib_wall"
	icon_opened = "defib_wall_open"
	anchored = TRUE
	density =  FALSE
	wall_mounted = TRUE
	storage_capacity = 1
	store_mobs = FALSE
	New()
		..()
		new /obj/item/weapon/defibrillator/loaded(src)

/obj/structure/closet/cabinet/extinguisher_cabinet
	name = "extinguisher cabinet"
	desc = "A small wall mounted cabinet designed to hold a fire extinguisher."
	icon_state = "extinguisher_closed"
	icon_closed = "extinguisher_closed"
	icon_opened = "extinguisher_empty"
	anchored = TRUE
	density = FALSE
	wall_mounted = TRUE
	storage_capacity = 2
	var/obj/item/weapon/reagent_containers/glass/fire_extinguisher/has_extinguisher // carried

/obj/structure/closet/cabinet/extinguisher_cabinet/New()
	..()
	has_extinguisher = new/obj/item/weapon/reagent_containers/glass/fire_extinguisher(src)

/obj/structure/closet/cabinet/extinguisher_cabinet/attackby(obj/item/O, mob/user)
	if(!ishuman(user))
		return
	if(istype(O, /obj/item/weapon/reagent_containers/glass/fire_extinguisher))
		if(!has_extinguisher && opened)
			user.remove_from_mob(O)
			contents += O
			has_extinguisher = O
			to_chat(user, "<span class='notice'>You place [O] in [src].</span>")
			playsound(src.loc, 'sound/effects/extin.ogg', 50, 0)
			density = FALSE
		else
			opened = !opened
	else
		opened = !opened
	update_icon()

/obj/structure/closet/cabinet/extinguisher_cabinet/attack_hand(mob/user)
	if(!ishuman(user))
		return
	if(has_extinguisher)
		user.put_in_hands(has_extinguisher)
		to_chat(user, "<span class='notice'>You take [has_extinguisher] from [src].</span>")
		playsound(src.loc, 'sound/effects/extout.ogg', 50, 0)
		has_extinguisher = null
		opened = 1
	else
		opened = !opened
	update_icon()

/obj/structure/closet/cabinet/extinguisher_cabinet/open()
	if (opened || !can_open())
		return FALSE
	// Release stray contents and occupants while keeping the cabinet's own stock.
	dump_contents(has_extinguisher)
	opened = TRUE
	density = FALSE
	update_icon()
	playsound(loc, open_sound, 100, TRUE, -3)
	return TRUE

/obj/structure/closet/cabinet/extinguisher_cabinet/close()
	if (!opened || !can_close())
		return FALSE
	opened = FALSE
	density = FALSE
	update_icon()
	playsound(loc, close_sound, 100, TRUE, -3)
	return TRUE

/obj/structure/closet/cabinet/extinguisher_cabinet/persistence_restore_finished()
	..()
	density = FALSE
	// Older saves can point to stock that the generic lid spilled onto the floor.
	if (has_extinguisher && has_extinguisher.loc != src)
		has_extinguisher = null
	update_icon()

/obj/structure/closet/cabinet/extinguisher_cabinet/update_icon()
	if(!opened)
		icon_state = "extinguisher_closed"
		return
	if(has_extinguisher)
		icon_state = "extinguisher_full"
	else
		icon_state = "extinguisher_empty"

/obj/structure/closet/cabinet/extinguisher_cabinet/AltClick(mob/user)
	if (!ishuman(user) || user.incapacitated() || !user.Adjacent(src))
		return
	opened = !opened
	update_icon()

///////////////Hide-outs//////////////////

/obj/structure/closet/hideout
	name = "strange leaves"
	desc = "Something looks fishy here..."
	icon = 'icons/obj/hideout.dmi'
	icon_state = "pine_closed"
	icon_closed = "pine_closed"
	icon_opened = "pine_open"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/closet/hideout/pine
	name = "strange leaves"
	desc = "Something looks fishy here..."
	icon = 'icons/obj/hideout.dmi'
	icon_state = "pine_closed"
	icon_closed = "pine_closed"
	icon_opened = "pine_open"
	anchored = TRUE
	density = FALSE

/obj/structure/closet/hideout/beach
	name = "strange leaves"
	desc = "Something looks fishy here..."
	icon = 'icons/obj/hideout.dmi'
	icon_state = "beach_closed"
	icon_closed = "beach_closed"
	icon_opened = "beach_open"
	anchored = TRUE
	density = FALSE

/obj/structure/closet/hideout/autumn
	name = "strange leaves"
	desc = "Something looks fishy here..."
	icon = 'icons/obj/hideout.dmi'
	icon_state = "autumn_closed"
	icon_closed = "autumn_closed"
	icon_opened = "autumn_open"
	anchored = TRUE
	density = FALSE


/obj/structure/closet/cabinet/update_icon()
	if (!opened)
		icon_state = icon_closed
	else
		icon_state = icon_opened

/obj/structure/closet/chemical
	name = "chemical closet"
	desc = "Store dangerous chemicals in here."
	icon_state = "medical1"
	icon_closed = "medical"
	icon_opened = "medicalopen"

	New()
		..()
		new /obj/item/weapon/storage/box/pillbottles(src)
		new /obj/item/weapon/storage/box/pillbottles(src)
