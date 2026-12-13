// Stance and speed are separate controls. Stance is standing, crouched (the
// sneaking gait, m_intent "stealth") or prone (m_intent "proning"); speed is
// walking, running or sprinting. Crouched and prone bodies move at their own
// pace, so the walk or run picked while standing is kept in stance_speed and
// comes back on standing up. Picking a speed while crouched or prone stands
// the body up first, the way breaking into a sprint always has.

/mob/living/human/var/tmp/stance_speed = "walk"

/// Returns this body's stance: "stand", "crouch" or "prone".
/mob/living/human/proc/current_stance()
	if (m_intent == "proning")
		return "prone"
	if (m_intent == "stealth")
		return "crouch"
	return "stand"

/// Returns this body's speed: "walk", "run" or "sprint"; crouched or prone bodies report the speed they will stand up at.
/mob/living/human/proc/current_speed()
	if (current_stance() != "stand")
		return stance_speed == "run" ? "run" : "walk"
	if (m_intent == "run")
		return sprinting ? "sprint" : "run"
	return "walk"

/// Moves this body to stance ("stand", "crouch" or "prone"). Returns TRUE when it changed.
/mob/living/human/proc/set_stance(stance)
	if (stat == DEAD || stat == UNCONSCIOUS)
		return FALSE
	var/was = current_stance()
	if (stance == was || !(stance in list("stand", "crouch", "prone")))
		return FALSE
	if (was == "stand")
		stance_speed = (m_intent == "run") ? "run" : "walk"
	sprinting = FALSE
	if (was == "prone" && facing_dir)
		set_face_dir()
	switch (stance)
		if ("prone")
			m_intent = "proning"
			prone = TRUE
			facing_dir = dir
			dir = prone_facing_dir(dir)
		if ("crouch")
			m_intent = "stealth"
			prone = FALSE
		else
			m_intent = (stance_speed == "run" && !legcuffed) ? "run" : "walk"
			prone = FALSE
	update_posture_transform()
	update_move_intent_hud()
	return TRUE

/// Lowers (step 1: stand, crouch, prone) or raises (step -1) this body's stance one level.
/mob/living/human/proc/step_stance(step = 1)
	var/list/order = list("stand", "crouch", "prone")
	var/at = order.Find(current_stance()) + step
	if (at < 1 || at > order.len)
		return FALSE
	return set_stance(order[at])

/// Sets this body's speed ("walk", "run" or "sprint"), standing it up first when crouched or prone. Returns TRUE when it changed.
/mob/living/human/proc/set_speed(speed)
	if (stat == DEAD || stat == UNCONSCIOUS || !(speed in list("walk", "run", "sprint")))
		return FALSE
	if (legcuffed && speed != "walk")
		to_chat(src, "<span class='notice'>You are legcuffed! You cannot run until you get [legcuffed] removed!</span>")
		speed = "walk"
	var/before = "[current_stance()] [current_speed()]"
	if (current_stance() != "stand")
		stance_speed = (speed == "walk") ? "walk" : "run"
		set_stance("stand")
	switch (speed)
		if ("sprint")
			if (!is_sprinting() && !start_sprint())
				m_intent = "run"
		if ("run")
			sprinting = FALSE
			m_intent = "run"
		else
			sprinting = FALSE
			m_intent = "walk"
	stance_speed = (m_intent == "run") ? "run" : "walk"
	update_move_intent_hud()
	return before != "[current_stance()] [current_speed()]"

/// Steps this body's speed forward (walk, run, sprint, walk) or back with step -1; sprint is skipped while too winded to start one.
/mob/living/human/proc/step_speed(step = 1)
	var/list/order = list("walk", "run", "sprint")
	var/at = order.Find(current_speed())
	for (var/i in 1 to order.len)
		at = ((at - 1 + step + order.len) % order.len) + 1
		if (order[at] == "sprint" && !can_start_sprint(FALSE))
			continue
		return set_speed(order[at])
	return FALSE
