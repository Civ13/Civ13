
/// Opens the proc browser on a nearby object so an admin can call its procs. Needs debug rights.
/client/proc/callproc_target(atom/A in range(7))
	set category = "Debug"
	set name = "Advanced ProcCall Target"
	set desc = "Browse and call the procs of an object near you."

	if (!check_rights(R_DEBUG)) return
	if (config.debugparanoid && !check_rights(R_ADMIN)) return

	proc_browser_open(A)

/// Asks for arguments and calls a proc on `target` (or a global proc without one).
/// `procname` skips the name prompt; `arg_text` is the proc's argument list, shown in the argument prompts.
/client/proc/callproc_targetpicked(hastarget, datum/target, procname = null, arg_text = "")

	// this needs checking again here because VV's 'Call Proc' option directly calls this proc with the target datum
	if (!check_rights(R_DEBUG)) return
	if (config.debugparanoid && !check_rights(R_ADMIN)) return

	var/returnval = null

	if (!procname)
		procname = input("Proc name", "Proc") as null|text
	if (!procname) return
	var/list/arg_names = arg_text ? splittext(arg_text, ",") : list()

	if (hastarget)
		if (!target)
			to_chat(usr, "Your callproc target no longer exists.")
			return
		if (!hascall(target, procname))
			to_chat(usr, "\The [target] has no call [procname]()")
			return

	var/list/arguments = list()
	var/done = FALSE
	var/current = null

	while (!done)
		if (hastarget && !target)
			to_chat(usr, "Your callproc target no longer exists.")
			return
		var/arg_label = arguments.len < arg_names.len ? trim(arg_names[arguments.len + 1]) : ""
		var/prompt = arg_label ? "Type of argument [arguments.len+1] of [procname]([arg_text]): [arg_label]" : "Type of [arguments.len+1]\th variable"
		switch(input(prompt, "argument [arguments.len+1]") as null|anything in list(
				"finished", "null", "text", "num", "type", "obj reference", "mob reference",
				"area/turf reference", "icon", "file", "client", "mob's area", "marked datum"))
			if (null)
				return

			if ("finished")
				done = TRUE

			if ("null")
				current = null

			if ("text")
				current = input("Enter text for [arguments.len+1]\th argument") as null|text
				if (isnull(current)) return

			if ("num")
				current = input("Enter number for [arguments.len+1]\th argument") as null|num
				if (isnull(current)) return

			if ("type")
				current = input("Select type for [arguments.len+1]\th argument") as null|anything in typesof(/obj, /mob, /area, /turf)
				if (isnull(current)) return

			if ("obj reference")
				current = input("Select object for [arguments.len+1]\th argument") as null|obj in world
				if (isnull(current)) return

			if ("mob reference")
				current = input("Select mob for [arguments.len+1]\th argument") as null|mob in world
				if (isnull(current)) return

			if ("area/turf reference")
				current = input("Select area/turf for [arguments.len+1]\th argument") as null|area|turf in world
				if (isnull(current)) return

			if ("icon")
				current = input("Provide icon for [arguments.len+1]\th argument") as null|icon
				if (isnull(current)) return

			if ("file")
				current = input("Provide file for [arguments.len+1]\th argument") as null|file
				if (isnull(current)) return

			if ("client")
				current = input("Select client for [arguments.len+1]\th argument") as null|anything in clients
				if (isnull(current)) return

			if ("mob's area")
				var/mob/M = input("Select mob to take area for [arguments.len+1]\th argument") as null|mob in world
				if (!M) return
				current = get_area(M)
				if (!current)
					switch(WWinput(src, "\The [M] appears to not have an area; do you want to pass null instead?", "Callproc", "Yes", list("Yes", "Cancel")))
						if ("Yes")
							; // do nothing
						if ("Cancel")
							return

			if ("marked datum")
				current = holder.marked_datum()
				if (!current)
					switch(WWinput(src, "You do not currently have a marked datum; do you want to pass null instead?", "Callproc", "Yes", list("Yes", "Cancel")))
						if ("Yes")
							; // do nothing
						if ("Cancel")
							return
		if (!done)
			arguments += current

	if (hastarget)
		if (!target)
			to_chat(usr, "Your callproc target no longer exists.")
			return
		var/M = "[key_name(src)] called [target]'s [procname]() with [arguments.len ? "the arguments [list2params(arguments)]" : "no arguments"]."
		log_admin(M)
		message_admins(M)
		returnval = null
		BeginAdminProcCall()
		if (arguments.len)
			returnval = call(target, procname)(arglist(arguments))
		else
			returnval = call(target, procname)()
		EndAdminProcCall()
	else
		var/M = "[key_name(src)] called [procname]() with [arguments.len ? "the arguments [list2params(arguments)]" : "no arguments"]."
		log_admin(M)
		message_admins(M)
		BeginAdminProcCall()
		returnval = call(procname)(arglist(arguments))
		EndAdminProcCall()


	to_chat(usr, "<span class='info'>[procname]() returned: [isnull(returnval) ? "null" : returnval]</span>")

