// Antagonists: a role a mind holds on top of its job, with objectives, an
// optional team, a greeting and a line in the round-end report. Modelled on
// /tg/station's antag datums (by way of Pocket Stronghold 13) but Civ13's
// own: entries live in repositories (core/core/datums/repository.dm), not global
// lists, and a round mode decides which antagonists it hands out.
//
// A new antagonist kind is a subtype: set name and roundend_category, give
// objectives in on_gain() (call ..() first) and write greet().

/// Returns the repository of every antagonist role held this round, by antag_id.
/proc/antagonist_repository()
	return repository("antagonists", /datum/repository/antagonists)

/// Returns every antagonist role held this round, oldest first.
/proc/antagonist_roles()
	var/list/roles = antagonist_repository().all()
	return sortTim(roles, /proc/cmp_antagonist_age)

/proc/cmp_antagonist_age(datum/antagonist/A, datum/antagonist/B)
	return A.antag_number - B.antag_number

// Antagonists stay listed until removed, even when their mind is gone, so
// the round-end report can still name them.
/datum/repository/antagonists
	id_field = "antag_id"

/datum/repository/antagonists/make_backend()
	return new /datum/cache_backend/memory

/datum/antagonist
	var/name = "Antagonist"
	var/antag_id = null
	var/antag_number = 0
	// The round-end report groups antagonists sharing a category under one heading.
	var/roundend_category = "other antagonists"
	var/show_in_roundend = TRUE
	var/datum/mind/owner = null
	var/datum/team/team = null
	// Gaining or losing the role says nothing to the player.
	var/silent = FALSE
	// Another antagonist role of a kind in this list cannot be held at once.
	var/list/incompatible = null
	var/list/datum/objective/objectives = list()
	// Notes an admin or the role keeps for the player.
	var/antag_memory = ""
	// Shown over the antagonist to admins with the antagonist overlay on.
	var/hud_label = null
	var/hud_colour = "#ff4040"
	// Admins can hand this role out from the antagonists panel.
	var/admin_addable = TRUE

/datum/antagonist/New()
	..()
	var/static/made = 0
	made++
	antag_number = made
	antag_id = "antag-[made]"
	antagonist_repository().add(src)

/datum/antagonist/Destroy()
	antagonist_repository().remove(src)
	if (owner)
		LAZYREMOVE(owner.antag_datums, src)
	owner = null
	for (var/datum/objective/O in objectives)
		if (O.antagonist == src)
			O.antagonist = null
	objectives.Cut()
	return ..()

/// TRUE when new_owner can take this role.
/datum/antagonist/proc/can_be_owned(datum/mind/new_owner)
	if (!istype(new_owner) || new_owner.has_antag_datum(type, TRUE))
		return FALSE
	for (var/datum/antagonist/A in new_owner.antag_datums)
		if (is_type_in_list(A, incompatible) || is_type_in_list(src, A.incompatible))
			return FALSE
	return TRUE

/// Called by add_antag_datum() once owner is set: greets, applies effects and joins the team.
/datum/antagonist/proc/on_gain()
	SHOULD_CALL_PARENT(TRUE)
	if (!owner)
		CRASH("[src] ran on_gain() without a mind")
	var/datum/team/T = get_team()
	if (T)
		T.add_member(owner)
	sync_special_role()
	if (owner.current)
		apply_innate_effects(owner.current)
	if (!silent)
		greet()
		announce_objectives()
	update_notes()
	antagonist_hud_refresh()

/// Called by remove_antag_datum(): undoes on_gain() and deletes the role.
/datum/antagonist/proc/on_removal()
	SHOULD_CALL_PARENT(TRUE)
	if (owner)
		if (owner.current)
			remove_innate_effects(owner.current)
		LAZYREMOVE(owner.antag_datums, src)
		var/datum/team/T = get_team()
		if (T)
			T.remove_member(owner)
		if (!silent && owner.current)
			farewell()
		owner.notes -= notes_title()
		sync_special_role()
	antagonist_hud_refresh()
	qdel(src)

/// Keeps the mind's old special_role text in step with the roles it holds.
/datum/antagonist/proc/sync_special_role()
	if (!owner)
		return
	var/datum/antagonist/first = LAZYLEN(owner.antag_datums) ? owner.antag_datums[1] : null
	owner.special_role = first ? first.name : null

/// Called by the mind when it moves to another body.
/datum/antagonist/proc/on_body_transfer(mob/living/old_body, mob/living/new_body)
	SHOULD_CALL_PARENT(TRUE)
	if (old_body)
		remove_innate_effects(old_body)
	if (new_body)
		apply_innate_effects(new_body)

/// Gives body-bound abilities. Override for kinds that have them.
/datum/antagonist/proc/apply_innate_effects(mob/living/body)
	return

/// Takes body-bound abilities away again.
/datum/antagonist/proc/remove_innate_effects(mob/living/body)
	return

/// Returns the team this role belongs to, or null.
/datum/antagonist/proc/get_team()
	return team

/// Puts this role in team T.
/datum/antagonist/proc/set_team(datum/team/T)
	team = T

/// Tells the player what they are. Override for each kind.
/datum/antagonist/proc/greet()
	to_chat(owner.current, SPAN_DANGER("<big>You are a [name].</big>"))

/// Tells the player the role is gone.
/datum/antagonist/proc/farewell()
	to_chat(owner.current, SPAN_DANGER("<big>You are no longer a [name].</big>"))

/// Adds O to this role's objectives and tells the player unless quiet.
/datum/antagonist/proc/add_objective(datum/objective/O, quiet = FALSE)
	if (!istype(O) || (O in objectives))
		return null
	objectives += O
	O.antagonist = src
	if (!O.owner && !O.team)
		O.owner = owner
	update_notes()
	if (!quiet && owner?.current)
		to_chat(owner.current, SPAN_DANGER("New objective: [O.explanation_text]"))
	return O

/// Removes O from this role's objectives.
/datum/antagonist/proc/remove_objective(datum/objective/O)
	if (!(O in objectives))
		return FALSE
	objectives -= O
	if (O.antagonist == src)
		O.antagonist = null
	update_notes()
	return TRUE

/// Every objective this role answers for: its own, then its team's.
/datum/antagonist/proc/all_objectives()
	. = objectives.Copy()
	var/datum/team/T = get_team()
	if (T)
		for (var/datum/objective/O in T.objectives)
			. |= O

/// Lists the objectives to the player.
/datum/antagonist/proc/announce_objectives()
	var/list/all = all_objectives()
	if (!all.len || !owner?.current)
		return
	to_chat(owner.current, "<b>Your objectives:</b>")
	var/n = 0
	for (var/datum/objective/O in all)
		n++
		to_chat(owner.current, "<b>[n].</b> [O.explanation_text]")

/// The character notes section this role writes its objectives into.
/datum/antagonist/proc/notes_title()
	return "[name] ([antag_id])"

/// Rewrites the role's section of the character notes.
/datum/antagonist/proc/update_notes()
	if (!owner)
		return
	var/list/lines = list()
	var/n = 0
	for (var/datum/objective/O in all_objectives())
		n++
		lines += "[n]. [O.explanation_text]"
	if (length(antag_memory))
		lines += antag_memory
	owner.notes[notes_title()] = lines.len ? lines : list("No objectives.")

/// TRUE when every objective is complete (or there are none).
/datum/antagonist/proc/succeeded()
	for (var/datum/objective/O in all_objectives())
		if (!O.check_completion())
			return FALSE
	return TRUE

/// This role's lines in the round-end report.
/datum/antagonist/proc/roundend_report()
	var/list/report = list()
	report += antagonist_player_line(owner)
	var/n = 0
	for (var/datum/objective/O in objectives)
		n++
		report += "<b>Objective [n]:</b> [O.explanation_text] [O.check_completion() ? "<span class='notice'>Done.</span>" : "<span class='warning'>Failed.</span>"]"
	if (succeeded())
		report += "<span class='notice'><b>The [name] succeeded.</b></span>"
	else
		report += "<span class='warning'><b>The [name] failed.</b></span>"
	return report.Join("<br>")

/// Extra admin panel text for this role: codes, counts and the like.
/datum/antagonist/proc/admin_panel_data()
	return ""

/// Called when an admin hands out this role from the panel.
/datum/antagonist/proc/admin_add(datum/mind/new_owner, mob/admin)
	if (!new_owner.add_antag_datum(src))
		to_chat(admin, SPAN_WARNING("[new_owner.name] cannot be a [name] now."))
		return FALSE
	message_admins("[key_name_admin(admin)] made [key_name_admin(new_owner.current || new_owner.key)] a [name].")
	log_admin("[key_name(admin)] made [key_name(new_owner.current || new_owner.key)] a [name].")
	return TRUE

/// Called when an admin removes this role from the panel.
/datum/antagonist/proc/admin_remove(mob/admin)
	message_admins("[key_name_admin(admin)] removed [name] from [key_name_admin(owner?.current || owner?.key)].")
	log_admin("[key_name(admin)] removed [name] from [key_name(owner?.current || owner?.key)].")
	on_removal()

// An admin-made antagonist with a name and objectives of the admin's choosing.
/datum/antagonist/custom
	roundend_category = "custom antagonists"

/// The report line naming a mind: character, key and how they ended.
/proc/antagonist_player_line(datum/mind/M)
	if (!M)
		return "<b>Someone</b> (gone)"
	var/mob/living/L = M.current
	var/how = "gone"
	if (L && !QDELETED(L))
		how = L.stat == DEAD ? "died" : "survived"
	return "<b>[M.name || "Unknown"]</b> ([M.key || "no key"]) [how]"

// ---------------------------------------------------------------- minds

/datum/mind
	var/list/datum/antagonist/antag_datums = null

/// Gives this mind an antagonist role: a type path or an instance. Returns the role, or null.
/datum/mind/proc/add_antag_datum(datum_type_or_instance, datum/team/team = null)
	var/datum/antagonist/A = datum_type_or_instance
	if (ispath(A, /datum/antagonist))
		A = new A
	if (!istype(A))
		return null
	if (!A.can_be_owned(src))
		if (A != datum_type_or_instance)
			qdel(A)
		return null
	A.owner = src
	LAZYADD(antag_datums, A)
	if (team)
		A.set_team(team)
	A.on_gain()
	return A

/// Removes this mind's first role of type datum_type. Returns TRUE when one was removed.
/datum/mind/proc/remove_antag_datum(datum_type)
	var/datum/antagonist/A = has_antag_datum(datum_type)
	if (!A)
		return FALSE
	A.on_removal()
	return TRUE

/// Removes every antagonist role from this mind.
/datum/mind/proc/remove_all_antag_datums()
	for (var/datum/antagonist/A in antag_datums?.Copy())
		A.on_removal()

/// Returns this mind's first role of datum_type (subtypes count unless exact), or null.
/datum/mind/proc/has_antag_datum(datum_type, exact = FALSE)
	for (var/datum/antagonist/A in antag_datums)
		if (exact ? A.type == datum_type : istype(A, datum_type))
			return A
	return null

/// TRUE when this mind holds any antagonist role.
/datum/mind/proc/is_antagonist()
	return LAZYLEN(antag_datums) > 0

/// Every objective of every role this mind holds.
/datum/mind/proc/get_all_objectives()
	. = list()
	for (var/datum/antagonist/A in antag_datums)
		. |= A.all_objectives()

/// Lets each role move its body-bound effects when the mind changes body.
/datum/mind/proc/antag_body_transfer(mob/living/old_body, mob/living/new_body)
	for (var/datum/antagonist/A in antag_datums)
		A.on_body_transfer(old_body, new_body)
	antagonist_hud_refresh()
