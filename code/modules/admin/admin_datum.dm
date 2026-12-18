var/list/admin_datums = list()

/datum/admins
	var/rank			= "Temporary Admin"
	var/client/owner	= null
	var/rights = FALSE
	var/fakekey			= null

	var/datum/weakref/marked_datum_weak

	/// This admin's own admin-link token (href_token.dm). Rotated whenever the datum is made.
	var/href_token

	/// How many proc-browser calls this admin is running (href_token.dm). Lives here
	/// because /datum/admins cannot be edited in the variable viewer.
	var/admin_proc_call_depth = 0

/// Returns the rank name shown in OOC for this admin.
/datum/admins/proc/OOC_rank()
	switch (rank)
		if ("Admiral")
			return "Admiral"
		if ("Captain")
			return "Captain"
		if ("Sergeant")
			return "Sergeant"
		if ("HeadAdmin")
			return "Headmin"
		if ("DebugHost")
			return "Host"
	return rank

/// Returns the datum this admin has marked, or null if it is gone.
/datum/admins/proc/marked_datum()
	if (marked_datum_weak)
		return marked_datum_weak.resolve()

/datum/admins/New(initial_rank = "Temporary Admin", initial_rights = FALSE, ckey)

	if (!ckey)
		error("Admin datum created without a ckey argument. Datum has been deleted")
		qdel(src)
		return

	// A non-coder admin can reach New() through the proc browser. Making an admin
	// datum is how rights are granted, so it is only allowed from real code.
	if (IsAdminAdvancedProcCall())
		var/msg = " has tried to elevate permissions!"
		message_admins("[key_name_admin(usr)][msg]", key_name_admin(usr))
		log_admin("[key_name(usr)][msg]")
		qdel(src)
		return

	rank = initial_rank
	rights = initial_rights
	href_token = GenerateToken()

	if (rights == FALSE)
		rights = admin_ranks[ckeyEx(rank)]

//	to_chat(world, "rights #1: [rights]")

	if (istext(rights))
		rights = text2num(rights)

	admin_datums[ckey] = src

/// Links this admin datum to client C and gives them the admin verbs.
/datum/admins/proc/associate(client/C)
	if (istype(C))
		owner = C
		owner.holder = src
		owner.add_admin_verbs()
		admins |= C

/// Unlinks this admin datum from its client and removes the admin verbs, remembering it for re-admin.
/datum/admins/proc/disassociate()
	if (owner)
		admins -= owner
		owner.remove_admin_verbs()
		owner.deadmin_holder = owner.holder
		owner.holder = null

/// Restores the admin rights of a client that deadmined, with their verbs.
/datum/admins/proc/reassociate()
	if (owner)
		admins |= owner
		owner.holder = src
		owner.deadmin_holder = null
		owner.add_admin_verbs()


/// Temporarily removes this client's admin rights. Returns TRUE.
/client/proc/deadmin()
	if (holder)
		holder.disassociate()
	return TRUE
