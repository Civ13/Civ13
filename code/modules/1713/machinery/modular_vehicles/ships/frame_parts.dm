/// Returns TRUE when I can build a wall on this frame: steel on a steel frame, logs or planks on a wood one.
/obj/structure/vehicleparts/frame/ship/proc/takes_wall_material(obj/item/I)
	if (istype(src, /obj/structure/vehicleparts/frame/ship/steel))
		return istype(I, /obj/item/stack/material/steel)
	return istype(I, /obj/item/stack/material/wood) || istype(I, /obj/item/stack/material/woodplank)

/obj/structure/vehicleparts/frame/ship/attackby(var/obj/item/I, var/mob/living/human/H)
	if (!I || !H)
		return
	if (takes_wall_material(I) && !axis)
		var/obj/item/stack/material/S = I
		var/list/optlist = list("Cancel")
		if (w_left[1] == "")
			optlist += "left"
		if (w_right[1] == "")
			optlist += "right"
		if (w_front[1] == "")
			optlist += "front"
		if (w_back[1] == "")
			optlist += "back"

		if (optlist.len <= 1)
			return

		var/choice1 = WWinput(H, "Which side to add a wall?", "Wall Creation", "Cancel", optlist)
		var/choice2 = 0
		if (choice1 == "Cancel")
			return
		else
			choice2 = player_input(H, "How thick should the armor be? 1 [S] = 5mm. 0 to 50mm.", null, null, "num", null, FALSE)
			if (!isnum(choice2))
				return
			else if (choice2 <= 0)
				return
			else if (choice2 > 50)
				return
			else if (choice2/5 > S.amount)
				to_chat(H, "<span class='warning'>Not enough [S]!</span>")
				return

		var/choice3 = WWinput(H, "Which type of wall?", "Wall Creation", "Cancel", list("Cancel","wall","crenelated wall","open window"))
		if (choice3 == "Cancel")
			return
		// Re-check after the prompts so a lagged repeat click cannot pay twice.
		// Every side costs 1 sheet per 5mm, as the thickness prompt says.
		if (!pay_for_wall(S, H, choice1, choice2/5))
			to_chat(H, "<span class='warning'>You can no longer build that wall.</span>")
			return

		if (choice1 == "left")
			if (choice3 == "crenelated wall")
				w_left = list("boat_port2",TRUE,TRUE,choice2,choice2*0.75,FALSE,TRUE)
			else if (choice3 == "open window")
				w_left = list("boat_port1",TRUE,TRUE,choice2,choice2,FALSE,FALSE)
			else
				w_left = list("boat_port0",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "right")
			if (choice3 == "crenelated wall")
				w_right = list("boat_port2",TRUE,TRUE,choice2,choice2*0.75,FALSE,TRUE)
			else if (choice3 == "open window")
				w_right = list("boat_port1",TRUE,TRUE,choice2,choice2,FALSE,FALSE)
			else
				w_right = list("boat_port0",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "front")
			if (choice3 == "crenelated wall")
				w_front = list("boat_port2",TRUE,TRUE,choice2,choice2*0.75,FALSE,TRUE)
			else if (choice3 == "open window")
				w_front = list("boat_port1",TRUE,TRUE,choice2,choice2,FALSE,FALSE)
			else
				w_front = list("boat_port0",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		else if (choice1 == "back")
			if (choice3 == "crenelated wall")
				w_back = list("boat_port2",TRUE,TRUE,choice2,choice2*0.75,FALSE,TRUE)
			else if (choice3 == "open window")
				w_back = list("boat_port1",TRUE,TRUE,choice2,choice2,FALSE,FALSE)
			else
				w_back = list("boat_port0",TRUE,TRUE,choice2,choice2*1.5,FALSE,FALSE)
		update_icon()

	else
		..()

/obj/structure/vehicleparts/frame/ship/lwall
	w_left = list("boat_port2",TRUE,TRUE,20,15,FALSE,TRUE)

/obj/structure/vehicleparts/frame/ship/rwall
	w_right = list("boat_port2",TRUE,TRUE,20,15,FALSE,TRUE)

/obj/structure/vehicleparts/frame/ship/front
	w_front = list("boat_port1",TRUE,TRUE,20,20,FALSE,FALSE)

/obj/structure/vehicleparts/frame/ship/bow
	w_front = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_left = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_right = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/ship/stern
	w_back = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_left = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_right = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/ship/back
	w_back = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/ship/bl
	w_back = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_left = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
/obj/structure/vehicleparts/frame/ship/br
	w_back = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_right = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)

/obj/structure/vehicleparts/frame/ship/fl
	w_front = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_left = list("boat_port2",TRUE,TRUE,20,15,FALSE,TRUE)
/obj/structure/vehicleparts/frame/ship/fr
	w_front = list("boat_port0",TRUE,TRUE,20,30,FALSE,FALSE)
	w_right = list("boat_port2",TRUE,TRUE,20,15,FALSE,TRUE)