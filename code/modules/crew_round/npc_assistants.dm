// Autonomous NPC department assistants for unstaffed essential departments in
// crew rounds (Station Crew, Deep Crew).
//
// When Engineering, Medical or Security has zero live human crew aboard and an
// active alarm task sits on its board (or injured crew lie near Medical), a
// single NPC assistant deploys by that department's console to watch the post,
// call out board faults, bandage wounded crew or guard against intruders. The
// moment a human player joins that department, its assistant steps aside.

#define CREW_ASSISTANT_TICK (15 SECONDS)

var/global/list/crew_npc_assistants = null
var/global/crew_assistant_timer = null

/mob/living/simple_animal/hostile/human/crew_assistant
	name = "station assistant"
	desc = "A stand-in crew assistant covering an unstaffed department post until relief arrives."
	faction = "Crew"
	behaviour = "defends"
	starves = FALSE
	speak_chance = 0
	maxHealth = 100
	health = 100
	melee_damage_lower = 10
	melee_damage_upper = 16
	attacktext = "strikes"
	should_save = FALSE
	var/tmp/department_id = ""
	var/tmp/turf/post_turf = null
	var/tmp/next_report_at = 0

/mob/living/simple_animal/hostile/human/crew_assistant/New()
	..()
	should_save = FALSE

/mob/living/simple_animal/hostile/human/crew_assistant/Destroy()
	if (islist(crew_npc_assistants) && length(department_id) && crew_npc_assistants[department_id] == src)
		crew_npc_assistants -= department_id
	post_turf = null
	return ..()

/mob/living/simple_animal/hostile/human/crew_assistant/FindTarget(list/precomputed_targets = null)
	if (department_id != "security")
		return null
	var/list/candidates = islist(precomputed_targets) ? precomputed_targets : ListTargets(aggro_vision_range)
	for (var/atom/A in candidates)
		if (!isliving(A) || A == src || !SA_attackable(A))
			continue
		var/mob/living/L = A
		if (L.stat != CONSCIOUS || storey_of(L) != storey_of(src) || ishuman(L))
			continue
		if (istype(L, /mob/living/simple_animal/hostile) && L.faction != faction)
			return L
	return null

/// Configures the assistant's title and role for department_id.
/mob/living/simple_animal/hostile/human/crew_assistant/proc/configure_for_department(id, turf/anchor)
	department_id = id
	post_turf = anchor
	switch (id)
		if ("engineering")
			name = "Engineering Technician (Assistant)"
			role = "soldier"
		if ("medical")
			name = "Medical Orderly (Assistant)"
			role = "medic"
		if ("security")
			name = "Security Watchman (Assistant)"
			role = "guard"
			melee_damage_lower = 14
			melee_damage_upper = 20

/// Runs one maintenance/orderly patrol step for this department assistant.
/mob/living/simple_animal/hostile/human/crew_assistant/proc/tick_assistant(datum/department/D)
	if (QDELETED(src) || stat != CONSCIOUS || !D)
		return
	if (department_id == "medical" && !action_running)
		for (var/mob/living/human/H in view(7, src))
			if (H.stat != DEAD && H.getTotalDmg() > 25)
				target_action = "moving"
				npc_set_combat_target(null)
				target_obj = H
				do_movement(H)
				help_patient()
				return
	if (department_id == "engineering" && world.time >= next_report_at)
		for (var/list/task in D.tasks)
			if (!task["done"] && istext(task["text"]))
				next_report_at = world.time + 60 SECONDS
				say("Active fault on the Engineering board: [task["text"]]")
				break
	if (post_turf && get_dist(src, post_turf) > 5 && !moving && !action_running && !target_mob)
		do_movement(post_turf)

/// TRUE when department id currently has at least one present human player aboard.
/proc/crew_department_has_live_humans(datum/crew_roster/R, id)
	if (!R)
		return FALSE
	for (var/datum/crew_member/M in R.members)
		if (M.department && M.department.id == id && crew_member_present(M))
			var/mob/living/L = M.mind ? M.mind.current : null
			if (L && (L.client || M.joined_at))
				return TRUE
	return FALSE

/// TRUE when an unstaffed essential department needs a stand-in NPC assistant right now.
/proc/crew_department_needs_assistant(datum/department/D, obj/structure/department_console/console)
	if (!D || !console)
		return FALSE
	for (var/list/task in D.tasks)
		if (!task["done"])
			return TRUE
	if (D.id == "medical")
		for (var/mob/living/human/H in range(10, console))
			if (H.stat != DEAD && H.getTotalDmg() > 25)
				return TRUE
	return FALSE

/// Locates an anchored department console serving department id, or null.
/proc/crew_find_department_console(id)
	if (!islist(crew_department_consoles))
		return null
	for (var/obj/structure/department_console/C in crew_department_consoles.Copy())
		if (QDELETED(C))
			crew_department_consoles -= C
			continue
		if (C.department_id == id && isturf(C.loc))
			return C
	return null

/// Retires the stand-in assistant for department id immediately when human crew join.
/proc/crew_retire_assistant(id, announce = FALSE)
	if (!islist(crew_npc_assistants) || !crew_npc_assistants[id])
		return
	var/mob/living/simple_animal/hostile/human/crew_assistant/A = crew_npc_assistants[id]
	crew_npc_assistants -= id
	if (!QDELETED(A))
		if (announce && A.stat == CONSCIOUS)
			A.say("Relief crew on deck, stepping aside.")
		qdel(A)

/// Starts the periodic crew assistant check loop once a crew roster starts.
/proc/crew_assistants_start()
	if (crew_assistant_timer)
		deltimer(crew_assistant_timer)
	crew_assistant_timer = addtimer(CALLBACK(GLOBAL_PROC, PROC_REF(crew_assistants_tick)), CREW_ASSISTANT_TICK, TIMER_STOPPABLE | TIMER_LOOP)

/// Periodic maintenance check: deploys or retires stand-in assistants for unstaffed departments.
/proc/crew_assistants_tick()
	var/datum/crew_roster/R = crew_roster()
	if (!R || !ticker || ticker.current_state != GAME_STATE_PLAYING)
		if (islist(crew_npc_assistants))
			for (var/id in crew_npc_assistants.Copy())
				crew_retire_assistant(id, FALSE)
		return
	if (!crew_npc_assistants)
		crew_npc_assistants = list()
	for (var/id in list("engineering", "medical", "security"))
		var/datum/department/D = R.department(id)
		if (!D)
			crew_retire_assistant(id, FALSE)
			continue
		if (crew_department_has_live_humans(R, id))
			crew_retire_assistant(id, TRUE)
			continue
		var/mob/living/simple_animal/hostile/human/crew_assistant/existing = crew_npc_assistants[id]
		if (existing && !QDELETED(existing) && existing.stat != DEAD)
			existing.tick_assistant(D)
			continue
		crew_npc_assistants -= id
		var/obj/structure/department_console/console = crew_find_department_console(id)
		if (!console || !crew_department_needs_assistant(D, console))
			continue
		var/turf/spawn_turf = null
		for (var/d in cardinal)
			var/turf/T = get_step(console.loc, d)
			if (T && !T.density)
				spawn_turf = T
				break
		if (!spawn_turf)
			continue
		var/mob/living/simple_animal/hostile/human/crew_assistant/A = new(spawn_turf)
		A.configure_for_department(id, spawn_turf)
		crew_npc_assistants[id] = A
		A.tick_assistant(D)

#undef CREW_ASSISTANT_TICK
