// Crew rounds: players join a department, and that department's head gives
// them a post (Station Crew, Deep Crew). The head can do every job in the
// department; posts are handed out by the head, or when the head is absent by
// the next authority up the chain (for Station Crew the Head of Personnel,
// then the Captain). Anyone still without a post after the grace time gets one
// from the duty roster, by their own wishes (post_wishes.dm), unless the roster
// is hire_only and someone aboard can hire them.
//
// Game-neutral framework code: a mode declares its departments as
// /datum/department subtypes and calls crew_roster_start(types). Jobs in the
// lobby are one per department head and one per department crew
// (/datum/job/civilian/crew_round).

#define CREW_ASSIGN_GRACE (3 MINUTES)
#define CREW_ASSIGN_AUTO (6 MINUTES)
#define CREW_TASKS_MAX 12

/datum/department
	var/id = "department"
	var/name = "Department"
	// The head's post title.
	var/head_title = "Head"
	// Posts the head hands out, in the order newcomers are offered them.
	var/list/posts = list()
	var/colour = "#808080"
	// Departments whose head may hand out this department's posts when its own
	// head is absent, nearest first. A department with the personnel authority
	// (Station Crew: Service) or the top authority (Command) is added for every
	// department automatically.
	var/list/fallback_ids = null
	// TRUE for the department that stands in for any absent head first.
	var/personnel_authority = FALSE
	// TRUE for the department at the top of the chain.
	var/top_authority = FALSE
	// list("text" = task, "by" = name, "done" = name or null)
	var/list/tasks = list()

/// A member of a crew round: their mind, department, post and how they got it.
/datum/crew_member
	var/datum/mind/mind = null
	var/datum/department/department = null
	var/post = null
	var/head = FALSE
	var/joined_at = 0
	var/assigned_by = null
	// The posts they would like, best first, as "department id:post" (post_wishes.dm).
	var/list/wishes = null
	var/grace_warned = FALSE

/// Returns the running crew roster, or null when this round is not a crew round.
/proc/crew_roster()
	return crew_roster_holder().roster

/datum/crew_roster_holder
	var/datum/crew_roster/roster = null

/proc/crew_roster_holder()
	var/static/datum/crew_roster_holder/holder = null
	if (!holder)
		holder = new
	return holder

/// Starts a crew roster with one department of each type in department_types. Returns it.
/proc/crew_roster_start(list/department_types)
	var/datum/crew_roster_holder/H = crew_roster_holder()
	if (H.roster)
		qdel(H.roster)
	H.roster = new /datum/crew_roster(department_types)
	crew_assistants_start()
	return H.roster

/datum/crew_roster
	var/list/departments = list() // id -> /datum/department, in declared order
	var/list/members = list() // /datum/crew_member
	// TRUE when posts are only hired: the duty roster hands out a post only
	// while nobody aboard can hire for that department (Extended station).
	var/hire_only = FALSE

/datum/crew_roster/New(list/department_types)
	..()
	for (var/path in department_types)
		var/datum/department/D = new path
		departments[D.id] = D

/datum/crew_roster/Destroy()
	for (var/datum/crew_member/M in members)
		M.mind = null
	members.Cut()
	departments.Cut()
	return ..()

/datum/crew_roster/proc/department(id)
	return departments[id]

/// The member record for mind, or null.
/datum/crew_roster/proc/member(datum/mind/mind)
	for (var/datum/crew_member/M in members)
		if (M.mind == mind)
			return M
	return null

/// Adds mind to department id, as its head when head is TRUE, with the posts they would like. Returns the member record.
/datum/crew_roster/proc/join(datum/mind/mind, id, head = FALSE, list/wishes = null)
	var/datum/department/D = departments[id]
	if (!istype(mind) || !D)
		return null
	var/datum/crew_member/M = member(mind)
	if (!M)
		M = new
		M.mind = mind
		members += M
	M.department = D
	M.head = head
	M.joined_at = world.time
	M.grace_warned = FALSE
	M.wishes = wishes ? wishes.Copy() : null
	M.assigned_by = null
	if (head)
		M.post = D.head_title
		M.assigned_by = "the round"
		mind.assigned_role = D.head_title
	else
		M.post = null
		mind.assigned_role = D.name
		addtimer(CALLBACK(src, PROC_REF(grace_check), M), CREW_ASSIGN_GRACE)
		addtimer(CALLBACK(src, PROC_REF(auto_assign), M), CREW_ASSIGN_AUTO)
	crew_issue_badge(M) // access.dm
	crew_access_refresh(M)
	crew_issue_headset(M) // crew_comms.dm
	crew_retire_assistant(id, TRUE)
	return M

/// Takes mind off the roster (they left the round or the department).
/datum/crew_roster/proc/leave(datum/mind/mind)
	var/datum/crew_member/M = member(mind)
	if (!M)
		return FALSE
	members -= M
	M.mind = null
	return TRUE

/// The head of department id who is aboard and alive, or null.
/datum/crew_roster/proc/present_head(id)
	for (var/datum/crew_member/M in members)
		if (M.head && M.department?.id == id && crew_member_present(M))
			return M
	return null

/// The chain of departments whose head may hand out department D's posts, nearest first.
/datum/crew_roster/proc/authority_chain(datum/department/D)
	. = list(D)
	for (var/fid in D.fallback_ids)
		var/datum/department/F = departments[fid]
		if (F)
			. |= F
	for (var/fid in departments)
		var/datum/department/F = departments[fid]
		if (F.personnel_authority)
			. |= F
	for (var/fid in departments)
		var/datum/department/F = departments[fid]
		if (F.top_authority)
			. |= F

/// The member who decides department D's posts right now: the first present head up the chain.
/datum/crew_roster/proc/deciding_member(datum/department/D)
	for (var/datum/department/A in authority_chain(D))
		var/datum/crew_member/M = present_head(A.id)
		if (M)
			return M
	return null

/// TRUE when actor may hand out, change or take away target's post.
/datum/crew_roster/proc/can_assign(datum/mind/actor, datum/crew_member/target)
	if (!target || target.head)
		return FALSE
	var/datum/crew_member/decider = deciding_member(target.department)
	return decider && decider.mind == actor

/// Gives target the post. by is who did it (a mind, or text). Returns TRUE on success.
/datum/crew_roster/proc/assign(datum/crew_member/target, post, by)
	if (!target || target.head || !(post in target.department.posts))
		return FALSE
	target.post = post
	target.assigned_by = istype(by, /datum/mind) ? by:name : "[by]"
	target.mind?.assigned_role = post
	var/mob/living/L = target.mind?.current
	if (L)
		to_chat(L, SPAN_NOTICE("<b>You are now the [target.department.name] [post].</b> Assigned by [target.assigned_by]."))
	crew_access_refresh(target) // access.dm
	crew_comms_refresh(target) // crew_comms.dm
	return TRUE

/// Takes target's post away; they stay in the department, waiting for a new one.
/datum/crew_roster/proc/unassign(datum/crew_member/target, by)
	if (!target || target.head || !target.post)
		return FALSE
	target.post = null
	target.assigned_by = null
	target.mind?.assigned_role = target.department.name
	var/mob/living/L = target.mind?.current
	if (L)
		to_chat(L, SPAN_WARNING("[istype(by, /datum/mind) ? by:name : by] took away your post. You are waiting for a new one in [target.department.name]."))
	crew_access_refresh(target) // access.dm
	crew_comms_refresh(target) // crew_comms.dm
	return TRUE

/// Moves target to department id without a post.
/datum/crew_roster/proc/transfer(datum/crew_member/target, id, by)
	var/datum/department/D = departments[id]
	if (!target || target.head || !D || D == target.department)
		return FALSE
	target.department = D
	target.post = null
	target.assigned_by = null
	target.mind?.assigned_role = D.name
	var/mob/living/L = target.mind?.current
	if (L)
		to_chat(L, SPAN_NOTICE("You were moved to [D.name]. Its head will give you a post."))
	crew_access_refresh(target) // access.dm
	crew_comms_refresh(target) // crew_comms.dm
	return TRUE

/// After the grace time, tells whoever decides that target is still waiting for a post.
/datum/crew_roster/proc/grace_check(datum/crew_member/target)
	if (QDELETED(src) || !(target in members) || target.post || target.head)
		return FALSE
	target.grace_warned = TRUE
	var/datum/crew_member/decider = deciding_member(target.department)
	var/mob/living/L = decider?.mind?.current
	if (L)
		var/list/wished = target.wished_posts()
		to_chat(L, SPAN_NOTICE("[target.mind?.name] is still waiting for a [target.department.name] post[wished.len ? " and would like [english_list(wished, and_text = " or ")]" : ""]. Use a [target.department.name] console to give them one."))
	return TRUE

/// Returns the post the duty roster gives target: their best wish that nobody aboard holds, else their first wish, else a post nobody holds, else the department's first.
/datum/crew_roster/proc/duty_post(datum/crew_member/target)
	var/list/posts = target.department.posts
	var/list/held = list()
	for (var/datum/crew_member/M in members)
		if (M != target && M.department == target.department && M.post && crew_member_present(M))
			held |= M.post
	var/list/wished = target.wished_posts()
	for (var/post in wished)
		if (!(post in held))
			return post
	if (wished.len)
		return wished[1]
	for (var/post in posts)
		if (!(post in held))
			return post
	return posts.len ? posts[1] : null

/// After the auto time, gives target a post from the duty roster.
/datum/crew_roster/proc/auto_assign(datum/crew_member/target)
	if (QDELETED(src) || !(target in members) || target.post || target.head)
		return FALSE
	if (hire_only && deciding_member(target.department))
		// Ask again later: if everyone who could hire leaves, the duty roster steps in.
		grace_check(target)
		addtimer(CALLBACK(src, PROC_REF(auto_assign), target), CREW_ASSIGN_AUTO)
		return FALSE
	var/post = duty_post(target)
	return post ? assign(target, post, "the duty roster") : FALSE

/// Adds a task to department D's board. Returns the task, or null when the board is full.
/datum/crew_roster/proc/add_task(datum/department/D, text, by)
	text = copytext(trim("[text]"), 1, 201)
	if (!D || !length(text) || D.tasks.len >= CREW_TASKS_MAX)
		return null
	var/list/task = list("text" = text, "by" = "[by]", "done" = null)
	D.tasks += list(task)
	return task

/// Marks task index on department D's board done by who.
/datum/crew_roster/proc/finish_task(datum/department/D, index, who)
	if (!D || index < 1 || index > D.tasks.len)
		return FALSE
	var/list/task = D.tasks[index]
	if (task["done"])
		return FALSE
	task["done"] = "[who]"
	return TRUE

/// Clears done tasks from department D's board.
/datum/crew_roster/proc/clear_done_tasks(datum/department/D)
	for (var/list/task in D.tasks.Copy())
		if (task["done"])
			D.tasks -= list(task)

/// The crew manifest: every department with its head and members, as HTML.
/datum/crew_roster/proc/manifest_html()
	var/list/html = list()
	for (var/id in departments)
		var/datum/department/D = departments[id]
		html += "<b><font color='[D.colour]'>[html_encode(D.name)]</font></b><br>"
		var/any = FALSE
		for (var/datum/crew_member/M in members)
			if (M.department != D)
				continue
			any = TRUE
			var/state = crew_member_present(M) ? "" : " (absent)"
			html += "&nbsp;&nbsp;[html_encode(M.mind?.name || "Unknown")] - [html_encode(M.post || "waiting for a post")][state]<br>"
		if (!any)
			html += "&nbsp;&nbsp;Nobody.<br>"
	return html.Join()

/// TRUE when member M has a living body with a player in it.
/proc/crew_member_present(datum/crew_member/M)
	var/mob/living/L = M?.mind?.current
	return istype(L) && !QDELETED(L) && L.stat != DEAD && L.ckey

// ---------------------------------------------------------------- lobby jobs

// One lobby job per department head and one per department crew. A mode's
// jobs subtype these, set department_id, head, allowed_maps and the kit.
/datum/job/civilian/crew_round
	title = "Crew"
	var/department_id = null
	var/head = FALSE

/// Puts H on the crew roster in this job's department. Call from equip().
/datum/job/civilian/crew_round/proc/join_roster(mob/living/human/H)
	var/datum/crew_roster/R = crew_roster()
	if (!R || !H?.mind)
		return null
	var/datum/crew_member/M = R.join(H.mind, department_id, head, H.client?.prefs?.crew_posts)
	if (M && !head)
		H.add_note("Department", "You are in [M.department.name]. Its head ([M.department.head_title]) gives you a post from a [M.department.name] console; if nobody does within [CREW_ASSIGN_AUTO / (1 MINUTE)] minutes, the duty roster gives you one. Pick the posts you would like under Crew posts in Character Setup.")
	else if (M)
		H.add_note("Department", "You head [M.department.name]. You can do every job in it. Give your crew their posts and tasks from a [M.department.name] console.")
	return M

#undef CREW_ASSIGN_GRACE
#undef CREW_ASSIGN_AUTO
#undef CREW_TASKS_MAX
