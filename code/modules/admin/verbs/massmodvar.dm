/// Debug verb that edits a variable on all instances of an object's type, exact or including subtypes.
/client/proc/cmd_mass_modify_object_variables(atom/A, var/var_name)
	set category = "Debug"
	set name = "Mass Edit Variables"
	set desc = "(target) Edit all instances of a target item's variables"

	var/method = FALSE	//0 means strict type detection while TRUE means this type and all subtypes (IE: /obj/item with this set to TRUE will set it to ALL itms)

	if (!check_rights(R_VAREDIT))	return

	if (A && A.type)
		if (typesof(A.type))
			switch(input("Strict object type detection?") as null|anything in list("Strictly this type","This type and subtypes", "Cancel"))
				if ("Strictly this type")
					method = FALSE
				if ("This type and subtypes")
					method = TRUE
				if ("Cancel")
					return
				if (null)
					return

	massmodify_variables(A, var_name, method)



/// Sets the variable var_name to a chosen value on every matching instance of O's type. method TRUE includes subtypes.
/client/proc/massmodify_variables(var/atom/O, var/var_name = "", var/method = FALSE)
	if (!check_rights(R_VAREDIT))	return

	var/list/locked = list("vars", "key", "ckey", "client")

	for (var/p in forbidden_varedit_object_types)
		if ( istype(O,p) )
			to_chat(usr, "<span class = 'red'>It is forbidden to edit this object's variables.</span>")
			return

	var/list/names = list()
	for (var/V in O.vars)
		names += V

	names = sortList(names)

	var/variable = ""

	if (!var_name)
		variable = input("Which var?","Var") as null|anything in names
	else
		variable = var_name

	if (!variable)	return
	var/default
	var/var_value = O.vars[variable]
	var/dir

	if (variable == "holder" || (variable in locked))
		if (!check_rights(R_DEBUG))	return

	if (isnull(var_value))
		to_chat(usr, "Unable to determine variable type.")

	else if (isnum(var_value))
		to_chat(usr, "Variable appears to be <b>NUM</b>.")
		default = "num"
		dir = TRUE

	else if (istext(var_value))
		to_chat(usr, "Variable appears to be <b>TEXT</b>.")
		default = "text"

	else if (isloc(var_value))
		to_chat(usr, "Variable appears to be <b>REFERENCE</b>.")
		default = "reference"

	else if (isicon(var_value))
		to_chat(usr, "Variable appears to be <b>ICON</b>.")
		var_value = "\icon[getFlatIcon(var_value)]"
		default = "icon"

	else if (istype(var_value,/atom) || istype(var_value,/datum))
		to_chat(usr, "Variable appears to be <b>TYPE</b>.")
		default = "type"

	else if (istype(var_value,/list))
		to_chat(usr, "Variable appears to be <b>LIST</b>.")
		default = "list"

	else if (istype(var_value,/client))
		to_chat(usr, "Variable appears to be <b>CLIENT</b>.")
		default = "cancel"

	else
		to_chat(usr, "Variable appears to be <b>FILE</b>.")
		default = "file"

	to_chat(usr, "Variable contains: [var_value]")
	if (dir)
		switch(var_value)
			if (1)
				dir = "NORTH"
			if (2)
				dir = "SOUTH"
			if (4)
				dir = "EAST"
			if (8)
				dir = "WEST"
			if (5)
				dir = "NORTHEAST"
			if (6)
				dir = "SOUTHEAST"
			if (9)
				dir = "NORTHWEST"
			if (10)
				dir = "SOUTHWEST"
			else
				dir = null
		if (dir)
			to_chat(usr, "If a direction, direction is: [dir]")

	var/class = input("What kind of variable?","Variable Type",default) as null|anything in list("text",
		"num","type","icon","file","empty list", "proccall","edit referenced object","restore to default")

	if (!class)
		return

	var/original_name

	if (!istype(O, /atom))
		original_name = "\ref[O] ([O])"
	else
		original_name = O:name

	switch(class)

		if ("restore to default")
			O.vars[variable] = initial(O.vars[variable])
			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

		if ("edit referenced object")
			return .(O.vars[variable])

		if ("text")
			var/new_value = input("Enter new text:","Text",O.vars[variable]) as text|null//todo: sanitize ???
			if (new_value == null) return
			O.vars[variable] = new_value

			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]
			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

		if ("num")
			var/new_value = input("Enter new number:","Num",\
					O.vars[variable]) as num|null
			if (new_value == null) return

			if (variable=="light_range")
				O.set_light(new_value)
			else
				O.vars[variable] = new_value

			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							if (variable=="light_range")
								M.set_light(new_value)
							else
								M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							if (variable=="light_range")
								A.set_light(new_value)
							else
								A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							if (variable=="light_range")
								A.set_light(new_value)
							else
								A.vars[variable] = O.vars[variable]

			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							if (variable=="light_range")
								M.set_light(new_value)
							else
								M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							if (variable=="light_range")
								A.set_light(new_value)
							else
								A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							if (variable=="light_range")
								A.set_light(new_value)
							else
								A.vars[variable] = O.vars[variable]

		if ("type")
			var/new_value
			new_value = input("Enter type:","Type",O.vars[variable]) as null|anything in typesof(/obj,/mob,/area,/turf)
			if (new_value == null) return
			O.vars[variable] = new_value
			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]
			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

		if ("file")
			var/new_value = input("Pick file:","File",O.vars[variable]) as null|file
			if (new_value == null) return
			O.vars[variable] = new_value

			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = O.vars[variable]

				else if (istype(O.type, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

				else if (istype(O.type, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]
			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							M.vars[variable] = O.vars[variable]

				else if (istype(O.type, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

				else if (istype(O.type, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

		if ("icon")
			var/new_value = input("Pick icon:","Icon",O.vars[variable]) as null|icon
			if (new_value == null) return
			O.vars[variable] = new_value
			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = O.vars[variable]

			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if (M.type == O.type)
							M.vars[variable] = O.vars[variable]

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if (A.type == O.type)
							A.vars[variable] = O.vars[variable]

		if ("empty list")

			if (method)
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = list()

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = list()

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = list()

			else
				if (istype(O, /mob))
					for (var/mob/M in mob_list)
						if ( istype(M , O.type) )
							M.vars[variable] = list()

				else if (istype(O, /obj))
					for (var/obj/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = list()

				else if (istype(O, /turf))
					for (var/turf/A in world)
						if ( istype(A , O.type) )
							A.vars[variable] = list()

		if ("proccall")
			var/proccall = input("Call what procedure?") as text
			var/result = call(proccall)()
			var/cont = input("[proccall]() returned [result]. Continue?") in list("Yes", "No")
			if (cont == "Yes")
				if (method)
					if (istype(O, /mob))
						for (var/mob/M in mob_list)
							if ( istype(M , O.type) )
								M.vars[variable] = result

					else if (istype(O, /obj))
						for (var/obj/A in world)
							if ( istype(A , O.type) )
								A.vars[variable] = result

					else if (istype(O, /turf))
						for (var/turf/A in world)
							if ( istype(A , O.type) )
								A.vars[variable] = result

				else
					if (istype(O, /mob))
						for (var/mob/M in mob_list)
							if ( istype(M , O.type) )
								M.vars[variable] = result

					else if (istype(O, /obj))
						for (var/obj/A in world)
							if ( istype(A , O.type) )
								A.vars[variable] = result

					else if (istype(O, /turf))
						for (var/turf/A in world)
							if ( istype(A , O.type) )
								A.vars[variable] = result

	log_admin("[key_name(src)] mass modified [original_name]'s [variable] to [O.vars[variable]]")
	message_admins("[key_name_admin(src)] mass modified [original_name]'s [variable] to [O.vars[variable]]", key_name_admin(src))
