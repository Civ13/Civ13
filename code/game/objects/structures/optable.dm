/obj/structure/optable
	name = "Operating Table"
	desc = "Used for advanced medical procedures."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "operating_table"
	density = TRUE
	anchored = 1.0
	var/mob/living/human/victim = null
	var/strapped = 0.0
	not_movable = FALSE
	not_disassemblable = TRUE

/obj/structure/optable/New()
	..()
	processing_objects += src

/obj/structure/optable/Del()
	processing_objects -= src
	..()

//	spawn(100) //Wont the MC just call this process() before and at the 10 second mark anyway?
//		process()

/obj/structure/optable/ex_act(severity)

	switch(severity)
		if (1.0)
			//SN src = null
			qdel(src)
			return
		if (2.0)
			if (prob(50))
				//SN src = null
				qdel(src)
				return
		if (3.0)
			if (prob(25))
				density = FALSE
		else
	return

/obj/structure/optable/attack_hand(mob/user as mob)
	return

/obj/structure/optable/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (air_group || (height==0)) return TRUE

	if (istype(mover) && mover.checkpass(PASSTABLE))
		return TRUE
	else
		return FALSE


/obj/structure/optable/MouseDrop_T(obj/O as obj, mob/user as mob)

	if ((!( istype(O, /obj/item/weapon) ) || user.get_active_hand() != O))
		return
	user.drop_item()
	if (O.loc != loc)
		step(O, get_dir(O, src))
	return

/// Returns TRUE when someone is lying on the table.
/obj/structure/optable/proc/check_victim()
	for (var/mob/living/human/M in storey_contents(loc, src))
		if (M.lying)
			return TRUE
	src.victim = null
	return FALSE

/obj/structure/optable/process()
	check_victim()

/// Puts C on the table, as done by user. Returns FALSE when not allowed.
/obj/structure/optable/proc/take_victim(mob/living/human/C, mob/living/human/user as mob)
	if (!C || !persistence_movement_allowed(C, loc)) return FALSE
	if (C == user)
		user.visible_message("[user] climbs on \the [src].","You climb on \the [src].")
	else
		visible_message("<span class='notice'>\The [C] has been laid on \the [src] by [user].</span>", 3)
	C.resting = TRUE
	if (!C.persistence_set_loc(loc)) return FALSE
	for (var/obj/O in src)
		O.loc = loc
	add_fingerprint(user)

/obj/structure/optable/MouseDrop_T(mob/target, mob/user)

	var/mob/living/M = user
	if (user.stat || user.restrained() || !ishuman(target) || !check_table(target))
		return
	if (istype(M))
		take_victim(target,user)
	else
		return ..()

/obj/structure/optable/verb/climb_on()
	set name = "Climb On Table"
	set category = null
	set src in oview(1)

	if (usr.stat || !ishuman(usr) || usr.restrained() || !check_table(usr))
		return

	take_victim(usr,usr)

/obj/structure/optable/attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
	if (istype(W, /obj/item/weapon/grab))
		var/obj/item/weapon/grab/G = W
		if (ishuman(G.affecting) && check_table(G.affecting))
			take_victim(G.affecting,usr)
			qdel(W)
			return

/// Returns TRUE when the table is free for patient, warning if it is occupied.
/obj/structure/optable/proc/check_table(mob/living/human/patient as mob)
	if (check_victim())
		to_chat(usr, "<span class='warning'>\The [src] is already occupied!</span>")
		return FALSE
	if (patient.buckled)
		to_chat(usr, "<span class='notice'>Unbuckle \the [patient] first!</span>")
		return FALSE
	return TRUE


/obj/structure/medicalbed
	name = "medical bed"
	desc = "A bed that heals you up. The future is wonderful."
	icon = 'icons/obj/surgery.dmi'
	icon_state = "operating_table"
	anchored = TRUE
	can_buckle = TRUE
	buckle_dir = SOUTH
	buckle_lying = TRUE
	not_movable = FALSE
	density = FALSE
	opacity = FALSE
	not_disassemblable = FALSE
