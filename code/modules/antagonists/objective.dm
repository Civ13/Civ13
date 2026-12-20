// Objectives: what an antagonist (or a team) is out to do, checked at the
// end of the round. A round mode picks them; admins can add and edit them
// from the antagonists panel.

/datum/objective
	// Shown to admins choosing an objective kind.
	var/name = "objective"
	var/explanation_text = "Nothing."
	var/datum/mind/owner = null
	var/datum/team/team = null
	var/datum/antagonist/antagonist = null
	var/datum/mind/target = null
	var/target_amount = 0
	// Set by hand: custom objectives, and admins marking any objective done.
	var/completed = FALSE
	var/admin_forced = FALSE
	// Admins can pick this kind from the panel.
	var/admin_addable = TRUE

/datum/objective/New(text)
	..()
	if (text)
		explanation_text = text

/datum/objective/Destroy()
	antagonist?.objectives -= src
	team?.objectives -= src
	antagonist = null
	team = null
	owner = null
	target = null
	return ..()

/// The minds answering for this objective: the team's members, or the owner.
/datum/objective/proc/get_owners()
	. = team ? team.members.Copy() : list()
	if (owner)
		. |= owner

/// TRUE when the objective is met. Kinds override check(); admins can force it.
/datum/objective/proc/check_completion()
	if (admin_forced)
		return completed
	return check()

/datum/objective/proc/check()
	return completed

/// Rewrites explanation_text after the target changes.
/datum/objective/proc/update_explanation_text()
	return

/// TRUE when possible is a fair target: someone else, playing, alive and a person.
/datum/objective/proc/is_valid_target(datum/mind/possible)
	if (!istype(possible) || (possible in get_owners()))
		return FALSE
	var/mob/living/human/H = possible.current
	return istype(H) && !QDELETED(H) && H.stat != DEAD && H.ckey

/// Picks a random fair target not in blacklist. Returns it, or null when nobody fits.
/datum/objective/proc/find_target(list/blacklist = null)
	var/list/possible = list()
	for (var/datum/mind/M in ticker?.minds)
		if (!(M in blacklist) && is_valid_target(M) && unique_target(M))
			possible += M
	target = possible.len ? pick(possible) : null
	update_explanation_text()
	return target

/// TRUE when no other objective of this kind held by the same owners already names M.
/datum/objective/proc/unique_target(datum/mind/M)
	for (var/datum/mind/O in get_owners())
		for (var/datum/objective/other in O.get_all_objectives())
			if (other != src && other.type == type && other.target == M)
				return FALSE
	return TRUE

/// Lets an admin change the objective. Kinds with a target ask for one.
/datum/objective/proc/admin_edit(mob/admin)
	return

/// TRUE when M has a living body.
/proc/objective_mind_alive(datum/mind/M)
	var/mob/living/L = M?.current
	return istype(L) && !QDELETED(L) && L.stat != DEAD

/// The name to call a target by in an objective.
/proc/objective_target_name(datum/mind/M)
	if (!M)
		return "nobody"
	var/role = M.assigned_role ? ", the [M.assigned_role]" : ""
	return "[M.name][role]"

// ---------------------------------------------------------------- kinds

/datum/objective/assassinate
	name = "assassinate"

/datum/objective/assassinate/update_explanation_text()
	explanation_text = target ? "Kill [objective_target_name(target)]." : "Free objective."

/datum/objective/assassinate/check()
	return !target || !objective_mind_alive(target)

/datum/objective/protect
	name = "protect"

/datum/objective/protect/update_explanation_text()
	explanation_text = target ? "Keep [objective_target_name(target)] alive until the end of the round." : "Free objective."

/datum/objective/protect/check()
	return !target || objective_mind_alive(target)

/datum/objective/survive
	name = "survive"
	explanation_text = "Stay alive until the end of the round."

/datum/objective/survive/check()
	for (var/datum/mind/M in get_owners())
		if (!objective_mind_alive(M))
			return FALSE
	return TRUE

// Hold an item of steal_type (anywhere on your person or in what you carry)
// at the end of the round.
/datum/objective/steal
	name = "steal"
	var/steal_type = null
	var/steal_name = null

/datum/objective/steal/proc/set_item(path, item_name)
	steal_type = path
	steal_name = item_name
	update_explanation_text()

/datum/objective/steal/update_explanation_text()
	explanation_text = steal_type ? "Steal [steal_name || "\a [initial(steal_type:name)]"] and have it on you at the end of the round." : "Free objective."

/datum/objective/steal/check()
	if (!steal_type)
		return TRUE
	for (var/datum/mind/M in get_owners())
		if (objective_mind_alive(M) && objective_holds_type(M.current, steal_type))
			return TRUE
	return FALSE

/// TRUE when holder carries an object of path, searching containers up to five deep.
/proc/objective_holds_type(atom/holder, path, depth = 5)
	if (!holder || depth <= 0)
		return FALSE
	for (var/atom/movable/A in holder.contents)
		if (istype(A, path))
			return TRUE
		if (A.contents.len && objective_holds_type(A, path, depth - 1))
			return TRUE
	return FALSE

// Free text an admin writes; an admin marks it done.
/datum/objective/custom
	name = "custom"
