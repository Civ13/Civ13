// Characters driven by agents (docs/agent-control.md#characters).
//
// Two kinds: characters an agent spawns for the host (no ckey, owned by that
// agent) and a player's own character after the player opts in with the
// "Toggle AI Control" verb (any agent with the characters scope may drive it
// until the player takes control). Agents act through the same mob procs a
// player's input reaches: movement, say, emote, clicks and hand actions, so
// ordinary range, cooldown and mechanic rules apply.

#define AGENT_CHARACTER_MESSAGES 100
#define AGENT_CHARACTER_QUEUE_MAX 64
#define AGENT_CHARACTER_QUEUE_BATCH 32
#define AGENT_CHARACTER_SPEECH_DELAY 10
#define AGENT_CHOICE_WINDOW 300 // ticks a step's prompt answer stays valid
#define AGENT_WATCH_WINDOW 600 // ticks since an agent last listed its characters for it to count as watching
#define AGENT_CHARACTER_PROMPTS 16
#define AGENT_CHARACTER_SOUNDS 32
#define AGENT_ITEM_ROWS 40 // held and carried things told with their amounts
#define AGENT_CHARACTER_REPEAT_MAX 30
#define AGENT_SCREEN_VALUE 2000 // characters one screen press may carry: a paragraph on paper
#define AGENT_QUEUE_GUARD_TTL 300 // one observed queue ticket is valid for at most 30 seconds
#define AGENT_SIGHT_LOOSE 96 // loose things one look names, the nearest first. All within arm's reach count, however many
#define AGENT_SIGHT_STANDING 96 // and things that stand or grow there. Whatever lives is always named
#define AGENT_SIGHT_PILES 3 // so many piles of one stuff on one tile get a row each, the rest are counted on the last of them

/datum/agent_character
	var/mob/living/body
	var/owner_agent // spawned characters: the agent that owns them
	var/handover_ckey // opted-in characters: the player who allowed it
	var/handover_owner // exact durable slot at consent
	var/handover_discord_link
	var/client/handover_client
	var/managed_worker
	var/datum/agent_identity/session_agent // dedicated identity, with no client or human consent grant
	var/obj/structure/region_gate/land_edge/managed_edge // the current on-foot crossing, if any
	var/datum/managed_sea_passage/managed_sea // the current helm action, if any
	var/session_owner
	var/session_ref // unique to this grant, never carried by the body or save
	var/managed_home_until
	var/datum/agent_sea_crossing/sea_crossing_order
	var/handover_dispatches = 0
	var/pending_choice // answer for the next game prompt (WWinput) during one step
	var/pending_choice_until = 0 // world.time after which that answer is stale
	var/list/messages = list()
	var/message_serial = 0
	var/next_action = 0
	var/next_speech = 0
	var/list/queue = list()
	var/list/queue_results = list()
	var/queue_serial = 0
	var/queue_running = FALSE
	var/queue_generation = 0 // cancellation invalidates repeats and sleeping steps
	var/queue_guard
	var/queue_guard_at = 0
	var/queue_guard_agent
	var/list/queue_request_ids = list() // bounded duplicate-id guard; consumed observation guards never replay
	var/list/queue_active // a running game proc may sleep after leaving queue
	var/awaiting_driver = FALSE // spawned by an admin verb; no autopilot has looked through its eyes yet
	var/requested_goal // what the admin asked the character to do
	var/last_driven = 0 // world.time an agent last addressed this character (character_arg); a watcher adopts one left idle
	var/list/prompts = list() // prompts the game raised that no step answered (docs/agent-control.md#prompts)
	var/prompt_serial = 0
	var/list/sounds = list() // sounds the character heard (docs/agent-control.md#sounds)
	var/sound_serial = 0
	var/list/seen // ref -> signature of the last observe's nearby rows, for change lists
	var/seen_rev = 0
	var/turf/room_judged_at // where room_judged() last looked round
	var/room_judged_until = 0
	var/list/room_row

/// Records a text message the character saw, keeping only the most recent ones.
/datum/agent_character/proc/capture(message)
	var/text = agent_plain_text(message)
	if (!length(trim(text)))
		return
	message_serial++
	messages += list(list("id" = message_serial, "time" = world.time, "text" = text))
	if (messages.len > AGENT_CHARACTER_MESSAGES)
		messages.Cut(1, 2)

// A prompt (WWinput) the character could not answer from its step: what was asked
// and what it took instead, so the agent can repeat the step with choose.
/// Records a prompt shown to the character, with its title, text and choices.
/datum/agent_character/proc/note_prompt(message, title, list/choices, kind, taken)
	prompt_serial++
	var/list/row = list("id" = prompt_serial, "time" = world.time, "title" = agent_plain_text("[title]"), "text" = copytext(agent_plain_text("[message]"), 1, 301))
	if (choices)
		var/list/names = list()
		for (var/choice in choices)
			if (names.len >= 40)
				break
			names += copytext(agent_plain_text("[choice]"), 1, 65)
		row["choices"] = names
	else if (istext(kind))
		row["kind"] = kind
	row["took"] = isnull(taken) || taken == FALSE ? null : "[taken]"
	prompts += list(row)
	if (prompts.len > AGENT_CHARACTER_PROMPTS)
		prompts.Cut(1, 2)

// A sound played near the character (playsound reaches clients only; this is
// the agent's ear). label is the sound's name or file without folder and extension.
/// Records a sound the character heard, with direction offset, volume and kind.
/datum/agent_character/proc/hear_sound(turf/source, label, vol, kind)
	var/turf/here = get_turf(body)
	if (!here || !source)
		return
	sound_serial++
	var/list/row = list("id" = sound_serial, "time" = world.time, "sound" = label, "dx" = source.x - here.x, "dy" = source.y - here.y, "volume" = round(vol))
	if (findtext(label, "footstep"))
		row["footsteps"] = TRUE
	if (kind)
		row["kind"] = kind
	sounds += list(row)
	if (sounds.len > AGENT_CHARACTER_SOUNDS)
		sounds.Cut(1, 2)

// What kind of sound a file is, from its folder: gunshot, explosion, animal, voice, footsteps or null.
/// Returns the kind of a sound (footsteps, gunshot, explosion, animal, voice and so on) from its path.
/proc/agent_sound_kind(requested, soundin)
	var/path = lowertext("[requested] [soundin]")
	if (findtext(path, "footstep"))
		return "footsteps"
	if (findtext(path, "guns/fire/"))
		return "gunshot"
	if (findtext(path, "explosion") || findtext(path, "explo_") || findtext(path, "artillery") || findtext(path, "new_exp_"))
		return "explosion"
	if (findtext(path, "sound/animals/"))
		return "animal"
	if (findtext(path, "sound/voice/") || findtext(path, "sound/effects/emotes/") || findtext(path, "sound/vo/"))
		return "voice"
	return null

/// Returns a short label for a sound taken from its file name.
/proc/agent_sound_label(requested, soundin)
	var/text = istext(requested) ? requested : "[soundin]"
	var/slash = findlasttext(text, "/")
	if (slash)
		text = copytext(text, slash + 1)
	var/dot = findlasttext(text, ".")
	if (dot > 1)
		text = copytext(text, 1, dot)
	return copytext(text, 1, 65)

// Called by playsound() after it reached the clients in range.
/// Lets every agent character in range of source hear a sound, unless deaf or excluded.
/proc/agent_hear_sound(turf/source, requested, soundin, vol, extrarange, list/excluded, footstep_storey = null)
	if (!source || !vol || vol <= 0)
		return
	var/label = agent_sound_label(requested, soundin)
	var/kind = agent_sound_kind(requested, soundin)
	for (var/mob/living/M in agent_characters)
		if (M.ear_deaf > 0 || (excluded && excluded.Find(M)))
			continue
		var/turf/T = get_turf(M)
		if (!T || T.z != source.z || get_dist(T, source) > (7 * 3) + extrarange)
			continue
		// Never put a through-floor footstep's exact tile into the agent event list.
		if (!isnull(footstep_storey) && (length(loft_pieces) || aloft_any()) && storey_footstep_barriers(source, footstep_storey, T, storey_of(M)))
			continue
		var/datum/agent_character/C = agent_characters[M]
		C.hear_sound(source, label, vol, kind)

// Queue step "until": stop repeating once this holds.
/// Returns TRUE when the stop condition of queue step is met (message heard, item held or amount reached).
/datum/agent_character/proc/until_met(list/step)
	var/list/until = step["until"]
	if (!islist(until))
		return FALSE
	if (istext(until["message"]))
		for (var/list/message in messages)
			if (message["id"] > step["message_from"] && findtext(message["text"], until["message"]))
				return TRUE
	var/obj/item/held = body.get_active_hand()
	if (istext(until["holding"]) && held && findtext(held.name, until["holding"]))
		return TRUE
	if (isnum(until["amount"]) && istype(held, /obj/item/stack))
		var/obj/item/stack/S = held
		if (S.amount >= until["amount"])
			return TRUE
	return FALSE

/// Returns TRUE when agent A may drive this character.
/datum/agent_character/proc/can_drive(datum/agent_identity/A)
	if (session_agent)
		return A == session_agent && handover_current(queue_generation)
	if (handover_ckey)
		if (managed_worker ? A.name != managed_worker : agent_control.autospawns[A.name])
			return FALSE
		return handover_current(queue_generation)
	return owner_agent == A.name && !agent_control.autospawns[A.name]

/// Whether this is the agent's own saved character, the one that lives on through restarts.
/datum/agent_character/proc/lasting()
	var/mob/living/human/own = body
	return owner_agent && istype(own) && own.persistence_owner_ckey && own.persistence_owner_ckey == agent_account_for(owner_agent) ? TRUE : FALSE

// What Judge This Room tells a player about the room they stand in: which comforts it has and which it lacks.
/// Returns the judgement of the room the body stands in, or null outside one. It looks again after 5 seconds or a step.
/datum/agent_character/proc/room_judged()
	var/turf/here = get_turf(body)
	if (here == room_judged_at && world.time < room_judged_until)
		return room_row
	room_judged_at = here
	room_judged_until = world.time + 5 SECONDS
	room_row = null
	var/list/judged = home_comfort_judge(here, body)
	if (judged["tiles"])
		var/list/found = judged["have"]
		var/list/have = list()
		var/list/missing = list()
		for (var/comfort in home_comfort_categories)
			if (found[comfort])
				have += comfort
			else
				missing += comfort
		room_row = list("tier" = home_tier_name(judged["tier"]), "points" = judged["points"], "tiles" = judged["tiles"], "have" = have, "missing" = missing)
	return room_row

/// Whether this record is still the body's current controller.
/datum/agent_character/proc/still_registered()
	return agent_characters[body] == src

/// Whether this controller can accept or start this specific queue step.
/datum/agent_character/proc/permits_queue_step(list/step)
	return TRUE

/// The current session must still own this exact body and slot.
/datum/agent_character/proc/handover_owner_current()
	if (sea_crossing_order?.owns_offline_sailor())
		return TRUE
	if (QDELETED(body) || body.stat == DEAD || !handover_client || body.client != handover_client || handover_client.ckey != handover_ckey || handover_client.owner_key() != handover_owner)
		return FALSE
	if (ishuman(body))
		var/mob/living/human/H = body
		if (H.persistence_owner_ckey && H.persistence_owner_ckey != handover_owner)
			return FALSE
	return TRUE

/// One release path for explicit reclaim and authority loss.
/datum/agent_character/proc/end_handover(reason)
	if (!(handover_ckey || session_agent) || agent_character_for(body) != src)
		return FALSE
	agent_characters -= body
	handover_client = null
	sea_crossing_order?.stop_approach(reason)
	sea_crossing_order = null
	cancel_queue(reason)
	return TRUE

/datum/agent_character/proc/handover_current(generation, force = FALSE)
	if (session_agent)
		if (force)
			agent_control.reload()
		if (generation != queue_generation || agent_character_for(body) != src)
			return FALSE
		if (managed_crossing_held())
			return FALSE // reserved for the crossing until escrow decides or the traveller stays
		if (agent_control.managed_session_owner(session_agent) == session_owner && world.time < managed_home_until && agent_managed_body_local(body, session_owner) && !body.client && !body.key)
			return TRUE
		end_handover("cancelled: managed session custody or enrollment changed")
		return FALSE
	if (!handover_ckey)
		return TRUE
	if (generation != queue_generation || agent_character_for(body) != src)
		return FALSE
	var/reason
	if (force)
		agent_control.reload()
	if (!agent_control.allow_handover || !handover_owner_current() || !is_discord_id(handover_discord_link))
		reason = "AI control ended because the host or character session changed."
	else if (managed_worker && (agent_control.managed_worker(handover_owner) != managed_worker || world.time >= managed_home_until || !agent_managed_body_local(body, handover_owner)))
		reason = "AI control ended because the dedicated player binding or regional custody changed."
	else if (!managed_worker && (handover_owner in agent_control.player_bindings))
		reason = "This character now requires dedicated worker consent."
	else
		reason = agent_player_link_refusal(handover_owner, handover_discord_link, force)
	if (!reason)
		return TRUE
	if (end_handover("cancelled: [reason]") && body?.client)
		to_chat(body, SPAN_NOTICE(reason))
	return FALSE

/// Rechecks even an idle handover while it belongs to this exact character.
/datum/agent_character/proc/watch_handover()
	agent_control.reload()
	if (sea_crossing_order && world.time >= sea_crossing_order.until)
		end_handover("cancelled: the assigned crossing expired")
		return
	if (!handover_current(queue_generation))
		return
	if (managed_worker)
		if (!refresh_managed_home())
			if (end_handover("cancelled: regional custody could not be confirmed"))
				to_chat(body, SPAN_NOTICE("AI control ended because regional custody could not be confirmed."))
			return
		if (!handover_current(queue_generation, TRUE))
			return
	addtimer(CALLBACK(src, PROC_REF(watch_handover)), 5 SECONDS)

/// Timed actions retain the handover present at admission, without adopting a replacement grant.
/proc/agent_handover_in_progress(mob/user)
	var/datum/agent_character/C = agent_character_for(user)
	return C?.handover_dispatches ? C : faction_work_handover(user)

/// Marks game calls made by a player handover while leaving idle consent independent of manual work.
/datum/agent_character/proc/dispatch_handover(datum/callback/action)
	if (!handover_ckey && !session_agent)
		return action.Invoke()
	handover_dispatches++
	try
		. = action.Invoke()
	catch (var/exception/E)
		handover_dispatches--
		throw E
	handover_dispatches--

/// Returns the agent character record for mob M, or null.
/proc/agent_character_for(mob/M)
	if (!agent_characters.len || !M)
		return null
	return agent_characters[M]

// What a window or a slow job remembers to know that the same hands still hold
// the body: the client a person plays from, or the agent character record.
/// Returns the client playing mob M, or its agent character, or null when nobody controls it.
/proc/control_session(mob/M)
	if (!M)
		return null
	if (M.client)
		return M.client.mob == M ? M.client : null
	return agent_character_for(M)

/// Removes deleted mobs from the agent character list.
/datum/agent_control/proc/prune_characters()
	for (var/mob/M in agent_characters.Copy())
		if (QDELETED(M))
			agent_characters -= M

/datum/agent_control/proc/dedicated_session(datum/agent_identity/A)
	for (var/mob/M in agent_characters)
		var/datum/agent_character/C = agent_characters[M]
		if (C.session_agent == A)
			return C
	return null

/// Returns the character record named in req, if agent A controls it. Fails otherwise.
/datum/agent_control/proc/character_arg(datum/agent_identity/A, list/req, allow_disconnect = FALSE, allow_inactive = FALSE)
	prune_characters()
	var/datum/agent_character/C
	if ("managed_character" in A.scopes)
		C = dedicated_session(A)
		if (C?.session_ref != req["character"])
			C = null
	else
		var/mob/living/M = agent_resolve_target(req["character"])
		C = agent_characters[M]
		if (!C && allow_disconnect && ishuman(M))
			C = disconnect_character(M)
		if (!C && allow_inactive)
			C = inactive_slot_job_for(M)
	if (!C || !C.can_drive(A))
		agent_fail("forbidden", "that character is not under this agent's control")
	C.last_driven = world.time
	if (C.lasting())
		var/mob/living/human/own = C.body
		own.note_played_now() // it lives here as a player does, so what it knows counts for the land's era (era_loss.dm)
	return C

/datum/agent_character/proc/issue_queue_guard(datum/agent_identity/A)
	queue_guard = md5("[world.realtime]-[world.time]-[rand(1, 1000000000)]-[agent_ref(src)]-[seen_rev]")
	queue_guard_at = world.time
	queue_guard_agent = A.name

/// Returns the direction named by text. Fails if it is not a direction.
/proc/agent_dir(text)
	switch (lowertext("[text]"))
		if ("north", "n", "up") return NORTH
		if ("south", "s", "down") return SOUTH
		if ("east", "e", "right") return EAST
		if ("west", "w", "left") return WEST
		if ("northeast", "ne") return NORTHEAST
		if ("northwest", "nw") return NORTHWEST
		if ("southeast", "se") return SOUTHEAST
		if ("southwest", "sw") return SOUTHWEST
	agent_fail("bad_args", "dir must be north, south, east, west or a diagonal")

// Late-join jobs open on this map, as the join menu would offer them.
/// Returns the titles of jobs that agent characters can currently take on this map.
/proc/agent_map_jobs()
	. = list()
	if (!job_master || !map)
		return
	for (var/datum/job/J in job_master.occupations)
		if (!J.title || !(map.ID in J.allowed_maps) || !J.spawn_location || !findtext(J.spawn_location, "JoinLate"))
			continue
		if (!map.job_enabled_specialcheck(J))
			continue
		if (J.total_positions != -1 && J.current_positions >= J.total_positions)
			continue
		. |= J.title

// A stowed item by name or type path: pockets, then bags, pouches and harnesses, then other worn things (not clothing in hands). A worn thing also by its ref.
/// Returns the carried item of H whose name or type matches wanted, or null.
/proc/agent_find_carried(mob/living/human/H, wanted)
	wanted = lowertext(trim("[wanted]"))
	if (!length(wanted))
		return null
	var/list/candidates = list()
	for (var/obj/item/I in list(H.l_store, H.r_store))
		candidates += I
	for (var/obj/item/weapon/storage/S in agent_worn_holds(H))
		for (var/obj/item/I in S.contents)
			candidates += I
	for (var/obj/item/I in H.get_equipped_items())
		if (I != H.l_hand && I != H.r_hand)
			candidates += I
	for (var/slot_name in agent_equip_slot_names()) // what hangs over the shoulder is not among those
		var/obj/item/I = H.get_equipped_item(region_travel_slots[slot_name])
		if (I)
			candidates |= I
	if (findtext(wanted, "\[0x") == 1) // the ref of what is worn, as character_observe lists it
		for (var/obj/item/I in candidates)
			if (lowertext(agent_ref(I)) == wanted)
				return I
		return null
	if (findtext(wanted, "/obj/item/") == 1) // its type, as character_observe lists it: the biggest of several piles
		var/kind = text2path(wanted)
		var/obj/item/stack/pile
		for (var/obj/item/I in candidates)
			if (!kind || I.type != kind)
				continue
			if (!istype(I, /obj/item/stack))
				return I
			var/obj/item/stack/S = I
			if (!pile || S.amount > pile.amount)
				pile = S
		return pile
	for (var/obj/item/I in candidates)
		if (lowertext(I.name) == wanted)
			return I
	for (var/obj/item/I in candidates)
		if (findtext(lowertext(I.name), wanted))
			return I
	return null

/// Returns TRUE when title is a job agent characters may take.
/proc/agent_job_allowed(title)
	return title in agent_map_jobs()

/// Agent action that spawns a new character for the agent, within its character limit.
/datum/agent_control/proc/act_character_spawn(datum/agent_identity/A, list/req)
	if (autospawns[A.name] || ("managed_character" in A.scopes))
		agent_fail("normal_player_setup", "This agent uses a persistent character. Create or continue it through the ordinary player setup.")
	prune_characters()
	// "start": a new life where the map would start a new player (agent_lifecycle.dm).
	var/new_life = req["start"] ? TRUE : FALSE
	if (new_life)
		adopt_travellers(A)
		var/mob/living/human/alive = agent_living_body(A)
		if (alive)
			var/datum/agent_character/mine = agent_character_for(alive)
			if (!mine)
				agent_fail("limit", "this agent's character is here but cannot be taken up yet")
			agent_claim_body(A, alive)
			return character_state(mine)
		if (req["type"])
			agent_fail("bad_args", "a new life is always a human")
	var/owned = 0
	for (var/mob/living/M in agent_characters)
		var/datum/agent_character/C = agent_characters[M]
		if (C.owner_agent == A.name && M.stat != DEAD)
			owned++
	if (owned >= max_characters)
		agent_fail("limit", "this agent already controls [owned] of [max_characters] allowed characters")
	var/path = req["type"] ? text2path("[req["type"]]") : /mob/living/human
	if (!ispath(path, /mob/living))
		agent_fail("bad_type", "type must be a /mob/living path")
	var/turf/T = new_life ? agent_life_start(A) : get_turf(agent_resolve_target(req["target"]))
	if (!T)
		agent_fail("bad_target", "target has no turf")
	// A job gives the character a late joiner's kit, name and spawn point.
	var/job_title = istext(req["job"]) ? trim(req["job"]) : (new_life ? "Nomad" : null)
	if (job_title)
		if (!ispath(path, /mob/living/human))
			agent_fail("bad_type", "a job needs a human character")
		if (!agent_job_allowed(job_title))
			agent_fail("bad_job", "jobs on this map: [jointext(agent_map_jobs(), ", ")]")
	// "origin": one of this land's peoples, as a player picks theirs on joining.
	var/origin_wish = istext(req["origin"]) ? lowertext(trim(req["origin"])) : null
	if (origin_wish)
		var/list/peoples = (map && land_has_origins(map.ID)) ? land_peoples(map.ID) : list()
		var/list/offered = list()
		var/found = FALSE
		for (var/people in peoples)
			var/datum/origin/O = peoples[people]
			offered += O.id
			if (O.id == origin_wish || lowertext(O.name) == origin_wish)
				origin_wish = O.id
				found = TRUE
		if (!ispath(path, /mob/living/human) || !found)
			agent_fail("bad_origin", offered.len ? "peoples of this land: [jointext(offered, ", ")]" : "this land has no peoples to choose from")
	var/list/before = list()
	for (var/mob/living/L in T) // any storey: compares the whole tile before and after
		before += L
	var/mob/living/M
	// Take a job slot the way AssignRole does for players; a failed join gives it back.
	var/datum/job/reserved = job_title ? job_master.GetJob(job_title) : null
	if (reserved)
		reserved.current_positions++
	try
		M = new path(T)
		if (origin_wish && ishuman(M))
			var/mob/living/human/born = M
			born.origin_wish = origin_wish // read by choose_origin when the character picks a map identity
		// A mind holds the job's notes; without one the join path complains it is missing.
		if (!M.mind)
			var/datum/mind/agent_mind = new /datum/mind("agent_[A.name]")
			agent_mind.name = M.real_name
			SET_LAZY_ON(agent_mind, original, M)
			agent_mind.transfer_to(M)
		if (job_title && !job_master.EquipRank(M, job_title, TRUE))
			agent_fail("bad_job", "[job_title] could not be equipped")
		// "stay": keep the job's kit but start at the target rather than the job's spawn point.
		if (job_title && (req["stay"] || new_life) && get_turf(M) != T)
			M.forceMove(T)
		if (istext(req["name"]) && length(trim(req["name"])))
			var/new_name = sanitize(copytext(req["name"], 1, 33))
			M.fully_replace_character_name(M.real_name, new_name)
			// Humans pick a map identity (nomads_spawn) half a second after New.
			spawn(6)
				if (!QDELETED(M) && M.real_name != new_name)
					M.fully_replace_character_name(M.real_name, new_name)
	catch(var/exception/E)
		if (reserved)
			reserved.current_positions = max(0, reserved.current_positions - 1)
		// A runtime in New leaves a half-built, untracked body; remove it.
		for (var/mob/living/L in T) // any storey: compares the whole tile before and after
			if (!(L in before) && istype(L, path) && !L.client)
				qdel(L)
		throw E
	var/datum/agent_character/C = new
	C.body = M
	C.owner_agent = A.name
	agent_characters[M] = C
	// Dream Seeker takes an animate_movement change a tick late, so it must be off before the first step.
	if (ishuman(M))
		var/mob/living/human/HB = M
		HB.human_tile_slide_claim()
	if (new_life)
		C.awaiting_driver = TRUE // the watcher plays a new life at once
		agent_begin_life(A, M)
	var/turf/at = get_turf(M)
	audit(A, "character_spawn", "[M] ([agent_ref(M)], [M.type][job_title ? ", [job_title]" : ""]) at [at.x],[at.y],[at.z]")
	return character_state(C)

/// Agent action that lists the characters the agent controls.
/datum/agent_control/proc/act_character_list(datum/agent_identity/A, list/req)
	prune_characters()
	adopt_travellers(A) // characters that arrived from another region (agent_travel.dm)
	var/list/out = list()
	for (var/mob/living/M in agent_characters.Copy())
		var/datum/agent_character/C = agent_characters[M]
		if (!C || !C.can_drive(A))
			continue
		var/list/row = agent_encode(M)
		if (C.session_agent)
			row["ref"] = C.session_ref
		row["kind"] = (C.managed_worker || C.session_agent) ? "managed" : (C.handover_ckey ? "handover" : "spawned")
		if (C.handover_ckey && !C.managed_worker)
			row["player"] = C.handover_ckey
			row["player_connected"] = M.client ? TRUE : FALSE
		if (C.sea_crossing_order?.sleep_ready && !C.sea_crossing_order.started)
			row["sea_crossing"] = C.sea_crossing_order.route[1]
		row["stat"] = M.stat
		if (C.lasting())
			row["lasting"] = TRUE // saved as the agent's own character, so a restart keeps it
		if (C.awaiting_driver)
			row["waiting"] = TRUE
			row["goal"] = C.requested_goal
		else if (!C.handover_ckey || C.managed_worker)
			row["idle"] = round((world.time - C.last_driven) / 10) // seconds since any run addressed it
			if (C.requested_goal)
				row["goal"] = C.requested_goal
		out += list(row)
	last_watch[A.name] = world.time
	audit_read(A, "character_list")
	// Restricted leases are separate so normal autoplay does not acquire these characters.
	var/list/protected = list()
	if (A == disconnect_controller())
		for (var/account in disconnect_protection_leases)
			var/datum/agent_character/disconnect/C = disconnect_protection_leases[account]
			if (C.can_drive(A))
				protected += list(list("ref" = agent_ref(C.body), "expires_in" = C.expires_at - world.time))
	// Characters that left through a region gate, and where to follow them.
	var/list/result = list("characters" = out, "allow_handover" = allow_handover, "departed" = agent_departure_rows(A.name))
	if (protected.len)
		result["disconnect_protection"] = protected
	if (A == inactive_slot_controller())
		var/list/available = list()
		for (var/account in inactive_slot_jobs)
			var/datum/agent_character/inactive_slot/J = inactive_slot_jobs[account]
			if (J.can_drive(A))
				available += list(list("ref" = agent_ref(J.body), "job" = J.grant_id))
		result["inactive_jobs"] = available
	return result

/// Returns a list describing the character's state: health, hands, stance and status.
/datum/agent_control/proc/character_state(datum/agent_character/C, brief = FALSE)
	var/mob/living/M = C.body
	var/list/out = agent_encode(M)
	out["stat"] = M.stat
	out["health"] = M.health
	out["max_health"] = M.maxHealth
	out["busy"] = M.may_do_after ? FALSE : TRUE
	var/list/driving = agent_driving_row(M) // the driver's seat HUD: gear, direction, engine, height
	if (driving)
		out["driving"] = driving
	if (brief)
		return out
	out["dir"] = dir2text(M.dir)
	out["intent"] = M.a_intent
	out["stance"] = agent_stance_row(M) // HUD toggles: movement mode, defense, tactic, secondary attack, aim
	out["active_hand"] = M.hand ? "left" : "right"
	out["left_hand"] = agent_encode(M.l_hand)
	out["right_hand"] = agent_encode(M.r_hand)
	var/obj/item/stack/held_stack = M.get_active_hand()
	if (istype(held_stack))
		agent_refresh_recipes(held_stack, M)
	if (istype(held_stack) && held_stack.recipes)
		out["craftable"] = agent_stack_recipes(held_stack, TRUE)
	out["can_move"] = M.canmove && !M.restrained() && !M.buckled && M.stat == CONSCIOUS
	if (M.buckled)
		out["buckled"] = agent_encode(M.buckled) // the bed, chair or saddle that holds the character: the resist step leaves it
	if (los_up_tree(M))
		out["up_tree"] = agent_ref(M.climbed_tree) // Climb Down or any step leaves it
	// walk_to: the route being walked, and how the last one ended.
	if (M.click_route)
		var/datum/click_route/R = M.click_route
		out["route"] = list("goal" = list(R.goal.x, R.goal.y, R.goal.z), "steps_left" = R.left())
	if (M.click_route_last)
		out["route_last"] = M.click_route_last
	if (C.sea_crossing_order?.sleep_ready && !C.sea_crossing_order.started)
		out["sea_crossing"] = list("destination" = C.sea_crossing_order.route[1], "action" = "sail_crossing")
	var/list/remotes = agent_remote_rows(M)
	if (remotes.len)
		out["remote_controls"] = remotes
	var/obj/structure/vehicle/riding = agent_vehicle_of(M)
	if (riding)
		out["vehicle"] = agent_vehicle_row(riding, M)
		out["can_steer"] = (riding.driver == M && M.stat == CONSCIOUS && !agent_vehicle_stalled(riding)) ? TRUE : FALSE
	var/area/area = get_area(M)
	if (area)
		out["area"] = area.name
	for (var/stat_name in list("nutrition", "calories", "malnourishment", "water", "bladder", "stamina", "mood", "bodytemperature"))
		if (stat_name in M.vars)
			out[stat_name] = agent_encode(M.vars[stat_name])
	if (istype(M, /mob/living/human))
		var/mob/living/human/H = M
		var/list/worn = list()
		for (var/obj/item/I in H.get_equipped_items())
			worn += I.name
		out["worn"] = worn
		var/list/slots = list() // what sits in which slot
		for (var/slot_name in agent_equip_slot_names())
			var/obj/item/I = H.get_equipped_item(region_travel_slots[slot_name])
			if (I)
				slots[slot_name] = agent_worn_row(I)
		out["worn_slots"] = slots
		out["dress"] = agent_dress_row(H)
		// The rest of a player's needs bars, for need-driven routines (tools/agent-control/needs.py).
		out["max_nutrition"] = H.max_nutrition
		out["max_water"] = H.max_water
		out["hygiene"] = H.hygiene
		if (H.dirty_hands && !H.gloves) // the hand on a player's hunger icon: a meal eaten with it can poison
			out["dirty_hands"] = TRUE
		out["feels"] = H.mfd_sick_word(H.painchecks()) // fine, sick all over or very sick: what looking at oneself tells of poison
		out["bowels"] = H.bowels
		out["stamina"] = H.stats["stamina"][1]
		out["max_stamina"] = H.stats["stamina"][2]
		// Where the mood settles when left alone, and what moves that: a click on the mood icon tells a player.
		out["mood_rest"] = round(H.mood_resting_level())
		if (islist(H.mood_rest_parts) && H.mood_rest_parts.len)
			out["mood_rest_parts"] = H.mood_rest_parts.Copy()
		agent_character_prerequisites(H, out)
		out["resting"] = H.resting ? TRUE : FALSE
		out["asleep"] = H.inducedSSD ? TRUE : FALSE // deep sleep: only Wake Up (do "wake") ends it
		out["nude"] = H.is_nude() ? TRUE : FALSE
		var/list/carried = list()
		var/list/holds = agent_worn_holds(H)
		for (var/obj/item/weapon/storage/S in holds)
			for (var/obj/item/I in S.contents)
				if (carried.len < 24)
					carried += "[I.name] (in [holds[S]])"
		for (var/obj/item/I in list(H.l_store, H.r_store))
			if (carried.len < 24)
				carried += "[I.name] (pocket)"
		out["carried"] = carried
		// Stack counts and container contents for what she holds and carries (recipes and tanning need amounts).
		var/list/details = list()
		for (var/obj/item/I in list(H.l_hand, H.r_hand, H.l_store, H.r_store))
			details += agent_item_detail(I)
		for (var/obj/item/weapon/storage/S in holds)
			for (var/obj/item/I in S.contents)
				if (details.len < AGENT_ITEM_ROWS)
					var/list/detail = agent_item_detail(I)
					detail[1]["in"] = holds[S]
					details += detail
		out["items"] = details
		if (H.original_job_title)
			out["job"] = H.original_job_title
		if (C.owner_agent && !C.handover_ckey)
			var/list/ways = agent_land_ways(H)
			if (ways.len)
				out["ways"] = ways
		// What the Known Languages window and the Origin note tell a player.
		var/origin = H.origin_summary()
		if (origin)
			out["origin"] = origin
		out["languages"] = H.language_rows()
		// Injuries a player would see on the health doll: bleeding first, so the agent can stop blood loss.
		var/list/wounds = agent_wound_rows(H)
		out["wounds"] = wounds
		// A serious illness kills within about 20 minutes unless a medicine course (herbs, antibiotics) runs.
		if (H.disease && H.disease_type && H.disease_type != "none")
			var/list/illness = list("type" = H.disease_type, "severe" = H.is_severe_disease() ? TRUE : FALSE, "progression" = H.disease_progression, "course" = round(H.disease_course))
			if (H.is_severe_disease())
				illness["stage"] = H.disease_progression >= 900 ? "critical" : (H.disease_progression >= 180 ? "worsening" : "early")
				illness["treated"] = H.disease_course > 0 ? TRUE : FALSE
			if (H.ingested)
				illness["remedy"] = round(H.ingested.get_reagent_amount("herbal_remedy"), 0.1)
			out["illness"] = illness
		// Verbs a player has in the right-click menu and verb panels (lie down, give, point, an item's own verbs).
		out["verbs"] = agent_verb_names(H)
		out["item_verbs"] = agent_item_verbs(H)
		out["blood"] = round(H.vessel ? H.vessel.get_reagent_amount("blood") : 0)
	return out

// Small projections of the stat panel, Check Diet, Check scholarship and the
// two early recipe gates the autopilot knows how to use. Only the controlled
// human is read. Reading does not advance diet tracking or study progress.
/proc/agent_character_prerequisites(mob/living/human/H, list/out)
	var/list/skills = list()
	for (var/skill in list("crafting", "farming", "medical", "strength", "dexterity", "swimming"))
		if (islist(H.stats[skill]))
			skills[skill] = round(H.getStatCoeff(skill), 0.01)
	out["skills"] = skills
	var/list/diet = list()
	for (var/group in diet_groups)
		diet[group] = diet_level_word(H.diet_reserve(group))
	out["diet"] = diet
	out["calorie_reserve"] = H.calorie_word()
	out["stamina_capacity"] = H.diet_stamina_cap()
	out["diet_training_bonus"] = round(H.diet_fitness_bonus() * 100)
	var/list/wall_skill = recipe_skill_need_named("log wall", /obj/covers/wood_wall/log_build)
	if (wall_skill)
		var/level = H.getStatCoeff(wall_skill[1])
		out["log_wall_skill"] = list("have" = round(level * 100), "need" = round(wall_skill[2] * 100), "ok" = level >= wall_skill[2] ? TRUE : FALSE)
	if (!map || !research_nodes.len)
		return
	out["recipe_gates"] = list("digging_stick" = crafting_recipe_allowed(H, "/obj/item/weapon/plough/digging_stick") ? TRUE : FALSE, "sharpen_flint" = crafting_recipe_allowed(H, "/obj/item/weapon/flint/sharpened") ? TRUE : FALSE)
	out["recipe_gates"]["pickaxe"] = crafting_recipe_allowed(H, "/obj/item/weapon/material/pickaxe") ? TRUE : FALSE
	out["recipe_gates"]["pickaxe_head"] = crafting_recipe_allowed(H, "/obj/item/weapon/material/part/pickaxe") ? TRUE : FALSE
	out["recipe_gates"]["tool_handle"] = crafting_recipe_allowed(H, "/obj/item/weapon/material/handle") ? TRUE : FALSE
	if (!map.recipe_knowledge_enabled())
		return
	var/list/known = clean_recipe_node_ids(H.known_recipe_nodes)
	var/list/learning = list("book_mode" = map.book_research_enabled() ? TRUE : FALSE, "exempt" = H.recipe_knowledge_exempt() ? TRUE : FALSE, "known" = known.Copy(), "known_total" = known.len, "basic_tools_known" = ("basic_tools" in known) ? TRUE : FALSE, "basic_tools_studied" = H.study_percent("basic_tools"))
	out["research"] = learning
	if (learning["book_mode"])
		var/list/open = agent_open_subjects(H)
		learning["open"] = open
		learning["advances"] = agent_advancing_subjects(open)
		learning["era"] = map.ordinal_age
		var/list/scholarship = list()
		for (var/discipline in scholar_disciplines)
			scholarship[discipline] = round(H.scholar_level(discipline))
		out["scholarship"] = scholarship

// Injured limbs of a human, as an agent sees them (zone is the zone selector's name,
// limb_name; organ_tag is "limb" for every external organ): on itself from the health doll, on
// someone next to it from what examining them shows (bleeding, breaks, bandages).
/// Returns rows describing the injured limbs of H: damage, bleeding, breaks and care state.
/proc/agent_wound_rows(mob/living/human/H)
	var/list/wounds = list()
	for (var/obj/item/organ/external/E in H.organs)
		var/bleeding = (E.status & ORGAN_BLEEDING) ? TRUE : FALSE
		var/broken = (E.status & ORGAN_BROKEN) ? TRUE : FALSE
		var/artery = (E.status & ORGAN_ARTERY_CUT) ? TRUE : FALSE
		var/out_of_joint = E.dislocated == 2 // the limb itself, not one below it
		if (!bleeding && !broken && !artery && !out_of_joint && !E.tourniquet && E.get_damage() < 5)
			continue
		var/list/row = list("zone" = E.limb_name || E.organ_tag, "name" = E.name, "damage" = round(E.get_damage()), "bleeding" = bleeding, "bandaged" = E.is_bandaged() ? TRUE : FALSE, "broken" = broken)
		// A deep wound stays open until it is bandaged, a small one closes by itself: "bandaged" alone doesn't tell them apart.
		row["open"] = E.has_open_wound()
		// Field-care state: a cut artery wants a bandage tied as a tourniquet
		// (the first bandage click does it), a break wants a splint.
		if (artery)
			row["artery_cut"] = TRUE
		if (E.tourniquet)
			row["tourniquet"] = TRUE
		if (E.status & ORGAN_SPLINTED)
			row["splinted"] = TRUE
		if (out_of_joint)
			row["dislocated"] = TRUE
		if (E.has_infected_wound() || E.germ_level >= INFECTION_LEVEL_ONE)
			row["infected"] = TRUE
		if (E.wounds.len && E.is_salved())
			row["salved"] = TRUE
		// The hand of their own that is held on it: it bleeds slower while that hand stays empty.
		for (var/hand in list("l_hand", "r_hand"))
			if (H.self_pressure_hand_limb(hand) == E)
				row["pressed"] = hand == "l_hand" ? "left" : "right"
		wounds += list(row)
	return wounds

/// Returns TRUE when somebody or something solid stands on T, on M's own storey, so that M can't step there now.
/proc/agent_tile_taken(turf/T, mob/M)
	for (var/atom/movable/A in storey_contents(T, M))
		if (A.density && A != M)
			return TRUE
	return FALSE

/// Returns the terrain height of the ground within 4 tiles of here, a list per row from south to north, west to east. Null: water, rock or no land.
/proc/agent_ground_heights(turf/here)
	. = list()
	for (var/dy in -4 to 4)
		var/list/row = list()
		for (var/dx in -4 to 4)
			var/turf/T = locate(here.x + dx, here.y + dy, here.z)
			var/unfit = !T || T.density || istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/dirt/underground)
			row += list(unfit ? null : terrain_height_at(T))
		. += list(row)

/// Leaves the furthest things out of a character_observe reply that is too long to send, but nothing that lives. Returns FALSE when none is left to leave out.
/proc/agent_look_shortened(list/look)
	var/list/nearby = islist(look) ? look["nearby"] : null
	var/list/here_row = islist(look) ? look["here"] : null
	if (!islist(nearby) || !islist(here_row))
		return FALSE
	var/before = nearby.len
	for (var/i = before, i > 16 && before - nearby.len < 16, i--)
		var/list/row = nearby[i]
		if (row["mob"])
			continue
		here_row[row["item"] ? "unlisted" : "unlisted_standing"]++
		if (row["item"] && abs(row["dx"]) <= 1 && abs(row["dy"]) <= 1)
			here_row["unlisted_near"]++ // else every loose thing within reach is named
		nearby.Cut(i, i + 1)
	return nearby.len < before

/// Agent action that reports what a character sees nearby, within a radius, plus new messages and sounds.
/datum/agent_control/proc/act_character_observe(datum/agent_identity/A, list/req)
	var/datum/agent_character/C = character_arg(A, req, allow_disconnect = TRUE, allow_inactive = TRUE)
	if (istype(C, /datum/agent_character/inactive_slot))
		var/datum/agent_character/inactive_slot/J = C
		return J.observe_job(A)
	var/mob/living/M = C.body
	var/radius = clamp(round(text2num("[req["radius"]]") || 5), 1, 7)
	var/since = text2num("[req["since"]]") || 0
	var/brief = req["brief"] == TRUE || req["brief"] == 1 // asked over and over while it works or walks
	var/list/signatures = list()
	C.awaiting_driver = FALSE // an autopilot is driving it now
	audit_read(A, "character_observe", "[M] ([agent_ref(M)])")
	var/turf/here = get_turf(M)
	// Up in a loft or down in a cellar or the rock: what a player there would see (agent_storeys.dm). Null on the ground.
	var/datum/agent_storey_sight/sight = agent_storey_sight(M, radius)
	var/list/nearby = list()
	var/loose_rows = 0
	var/standing_rows = 0
	var/unlisted = 0 // loose things in view past the list
	var/unlisted_standing = 0 // and standing ones
	var/list/piles = list() // the piles named so far, by stuff and tile
	if (here)
		for (var/atom/movable/AM in view(radius, M))
			if (AM == M || !isturf(AM.loc) || AM.invisibility > M.see_invisible || !AM.name)
				continue
			if (sight && !sight.sees(AM))
				continue
			// A trapdoor hidden under a rug or furniture, unless it knows (trapdoor_covers.dm).
			if (trapdoor_cover_hidden_from(AM, M))
				continue
			var/turf/T = get_turf(AM)
			var/pile_key = null
			if (istype(AM, /obj/item) && !AM.anchored)
				if (brief && !AM.density)
					continue
				if (istype(AM, /obj/item/stack))
					pile_key = "[AM.type] [AM.name] [T.x],[T.y]"
					var/list/piled = piles[pile_key]
					if (piled && piled.len >= AGENT_SIGHT_PILES)
						var/obj/item/stack/another = AM
						var/list/top = piled[piled.len]
						var/list/under = top["more"] || list("piles" = 0, "amount" = 0)
						under["piles"]++
						under["amount"] += another.amount
						top["more"] = under
						continue
				if (loose_rows >= AGENT_SIGHT_LOOSE && get_dist(M, AM) > 1) // what lies within arm's reach is always named
					unlisted++
					continue
				loose_rows++
			else if (!ismob(AM))
				if (standing_rows >= AGENT_SIGHT_STANDING)
					unlisted_standing++
					continue
				if (!brief || AM.density || istype(AM, /obj/structure/oven))
					standing_rows++
			var/list/row = list("ref" = agent_ref(AM), "name" = AM.name, "type" = "[AM.type]", "dx" = T.x - here.x, "dy" = T.y - here.y)
			if (pile_key)
				if (!piles[pile_key])
					piles[pile_key] = list()
				piles[pile_key] += list(row)
			if (AM.density)
				row["dense"] = TRUE
			if (brief)
				// Only what can end the work or bar the way: animals and people, walls and fires.
				if (ismob(AM))
					var/mob/beast = AM
					row["mob"] = TRUE
					row["stat"] = beast.stat
				else if (istype(AM, /obj/structure/oven))
					var/obj/structure/oven/O = AM
					row["lit"] = O.on ? TRUE : FALSE
				else if (!AM.density)
					continue
				nearby += list(row)
				continue
			if (istype(AM, /obj/item) && !AM.anchored)
				var/obj/item/loose = AM
				row["item"] = TRUE
				row["size"] = loose.get_storage_cost() + 0 // the room it takes in a bag
			if (istype(AM, /obj/structure/branch))
				var/obj/structure/branch/B = AM
				// A fallen branch is not an item: grab intent takes its leaves, harm intent strips a cleared one into a stick.
				row["branch"] = B.leaves ? "leafy" : (B.branched ? "cleared" : "bare")
			if (istype(AM, /obj/structure/wild/forage))
				var/obj/structure/wild/forage/plant = AM
				row["ripe"] = (plant.portions > 0 && !plant.forage_dormant()) ? TRUE : FALSE
			if (istype(AM, /obj/structure/wild) && !istype(AM, /obj/structure/wild/rock))
				var/obj/structure/wild/W = AM
				// Trees and plants say whether harm intent can break a branch off them right now.
				if (W.max_branches > 0 || istype(W, /obj/structure/wild/tree) || istype(W, /obj/structure/wild/palm) || istype(W, /obj/structure/wild/jungle))
					row["branches"] = W.branches
				if (tree_climbable(W) && tree_grown_enough(W))
					row["climbable"] = TRUE // Climb Tree goes up it, out of reach of most animals (tree_climbing.dm)
			if (ismob(AM))
				var/mob/other = AM
				row["mob"] = TRUE
				row["stat"] = other.stat
				// Someone hurt nearby: what a player sees on them, so the agent can offer first aid.
				if (ishuman(other) && other.stat != DEAD)
					var/list/hurt = agent_wound_rows(other)
					if (hurt.len)
						row["wounds"] = hurt
				// Whether an animal may be somebody's: tamed, being fed, ridden, led or named. No game for a hunter.
				else if (istype(other, /mob/living/simple_animal) && other.stat != DEAD)
					var/mob/living/simple_animal/animal = other
					row["kept"] = animal.may_be_kept() ? 1 : 0
			if (istype(AM, /obj/item/stack))
				var/obj/item/stack/ST = AM
				row["amount"] = ST.amount
			if (istype(AM, /obj/structure/converter/tanning))
				// What the rack holds: wet hides are still drying, dry hides are ready to take off by hand.
				var/obj/item/stack/material/rack_hide = locate(/obj/item/stack/material) in AM.contents
				row["holds"] = rack_hide ? "[rack_hide.name] x[rack_hide.amount]" : "nothing"
			if (istype(AM, /obj/structure/vehicle))
				// Boats: seats, cargo, fuel and engine, so one can be boarded, supplied or refuelled.
				var/list/boat_row = agent_vehicle_row(AM, M)
				for (var/key in boat_row)
					if (!(key in list("ref", "name", "type", "x", "y", "z")))
						row[key] = boat_row[key]
			if (istype(AM, /obj/structure/oven))
				// Cooking and stone-boiling need a lit fire with fuel left.
				var/obj/structure/oven/O = AM
				row["lit"] = O.on ? TRUE : FALSE
				row["fuel"] = round(O.fuel, 0.1)
				if (flood_douses(O))
					row["flooded"] = TRUE // a river in flood or the tide stands on it: it won't light before the water goes down
				if (istype(O, /obj/structure/oven/fireplace))
					var/obj/structure/oven/fireplace/F = O
					row["burn_minutes_estimate"] = F.burn_minutes_estimate()
			if (istype(AM, /obj/structure/stone_age_trap) && !istype(AM, /obj/structure/stone_age_trap/pit))
				// What examining the trap tells a player (stone_age_traps.dm): caught, set or sprung, or a weir's fish.
				// An empty hand on a set trap takes it up, so the agent must know which it is before using one.
				var/obj/structure/stone_age_trap/TR = AM
				TR.settle()
				if (istype(TR, /obj/structure/stone_age_trap/weir))
					var/obj/structure/stone_age_trap/weir/WR = TR
					row["fish"] = WR.fish
				else
					row["trap"] = TR.catch_type ? "caught" : (TR.armed ? "set" : "sprung")
				if (TR.setter_name && TR.setter_name == M.real_name)
					row["mine"] = TRUE
			if (istype(AM, /obj/structure/sink))
				// Puddles and dirty wells carry cholera; a clean well does not.
				var/obj/structure/sink/SK = AM
				row["sickness"] = (istype(SK, /obj/structure/sink/puddle) || SK.dirty) ? 1 : 0
				var/list/well = SK.agent_well_row(M) // brings its water up to date too
				for (var/key in well)
					row[key] = well[key]
				if (SK.heat_dried() || SK.volume <= 0)
					row["dry"] = TRUE
			if (AM.reagents && istype(AM, /obj/item) && AM.is_open_container() && within_reach(M, AM, 2))
				agent_tell_liquids(AM, row) // a mug or a bucket that stands beside it
			if (!ismob(AM) && within_reach(M, AM))
				var/list/near_verbs = agent_verb_names(AM, 10)
				near_verbs -= "Remember This" // everything has these two
				near_verbs -= "Pick up"
				if (near_verbs.len)
					row["verbs"] = near_verbs
			if (istype(AM, /obj/item/weapon/storage) && within_reach(M, AM))
				row["contents"] = agent_container_contents(AM) // what opening it shows; click an item ref to take it
			else if (ishuman(M) && istype(AM, /obj/structure))
				// Chests, racks, open crates and parts cabinets: what this character knows is inside (agent_storage_fetch.dm).
				var/atom/kept_in = agent_storage_holder(AM)
				if (kept_in)
					row["container"] = TRUE
					var/list/known = agent_known_contents(M, kept_in)
					if (known.len)
						row["contents"] = known
			var/list/at_work = AM.agent_work_row() // furnaces, anvils, mills, engines, molds (agent_stations.dm)
			for (var/key in at_work)
				row[key] = at_work[key]
			if (istype(AM, /obj/structure/simple_door))
				// Open or shut, which side is inside, locks, bars, bolt and who holds it.
				row["door"] = agent_door_row(AM, M)
			if (istype(AM, /obj/roof))
				var/obj/roof/R = AM
				row["supported"] = R.is_supported() ? TRUE : FALSE // the same rule collapse_check uses
			// Change lists compare what is there, not where it is relative to the character.
			var/list/signature = row.Copy()
			signature -= "dx"
			signature -= "dy"
			signatures[row["ref"]] = "[json_encode(signature)]@[T.x],[T.y],[T.z]"
			nearby += list(row)
	var/list/surroundings = list()
	var/obj/structure/vehicle/steering = null
	var/lifejacket = FALSE
	if (ishuman(M))
		var/mob/living/human/HM = M
		steering = HM.driver ? HM.driver_vehicle : null
		lifejacket = istype(HM.wear_suit, /obj/item/clothing/suit/lifejacket)
	if (here)
		for (var/d in list(NORTH, SOUTH, EAST, WEST))
			var/turf/T = get_step(here, d)
			if (!T)
				surroundings[dir2text(d)] = "edge"
				continue
			if (sight)
				surroundings[dir2text(d)] = sight.side(T)
				continue
			var/blocked = T.density
			if (!blocked)
				for (var/atom/movable/AM in storey_contents(T, M))
					if (AM.density && AM != M)
						blocked = TRUE
						break
			var/deep = agent_deep_water(T)
			if (steering)
				// Driving: open water is the way on, and land stops the boat.
				blocked = blocked || !is_open_water(T)
			else if (deep && !lifejacket)
				blocked = TRUE // deep water stops a walker; it needs a boat
			var/list/side = list("turf" = T.name, "type" = "[T.type]", "blocked" = blocked ? TRUE : FALSE)
			if (deep)
				side["deep_water"] = TRUE
			// River floodwater (river_flood.dm): how deep it stands there, so she can tell higher ground.
			var/side_flood = flood_band_at(T)
			if (side_flood != FLOOD_BAND_NONE)
				side["flood"] = flood_band_name(side_flood)
				side["flood_band"] = side_flood
			surroundings[dir2text(d)] = side
	// Deep water beside the character, corners included, and the way out of it for one who swims.
	var/list/deep_sides = list()
	var/list/shore = null
	if (here && !steering && !lifejacket && !sight)
		for (var/d in alldirs)
			if (agent_deep_water(get_step(here, d)))
				deep_sides += dir2text(d)
		if (agent_deep_water(here) && !M.buckled)
			var/turf/land = agent_nearest_shore(here)
			shore = list("dx" = land ? land.x - here.x : null, "dy" = land ? land.y - here.y : null)
	// The nearest tile of each kind of terrain, so water and the like can be clicked.
	var/list/terrain = list()
	if (here && !brief && !sight?.below)
		var/list/nearest = list()
		for (var/turf/T in view(radius, M))
			if (T == here || !T.name || (sight && !sight.sees_ground(T)))
				continue
			var/d = get_dist(here, T)
			// Clean and contaminated water look alike; list the nearest of each.
			var/kind = T.name
			if (istype(T, /turf/floor/beach/water))
				var/turf/floor/beach/water/W = T
				if (W.water_germ_level() > 0)
					kind = "[T.name] (unclean)"
			// Snow-covered ground looks like the bare kind but cannot be cut or gathered; list the nearest of each.
			else if (T.has_snow_cover())
				kind = "[T.name] (snow)"
			var/seam = agent_seam_at(T)
			if (seam)
				kind = "[T.name] ([seam] seam)"
			else if (agent_bedrock_at(T))
				kind = "[T.name] (bedrock)"
			else if (istype(T, /turf/floor/dirt/underground) && !istype(T, /turf/floor/dirt/underground/empty))
				// Rock whose opened tile would cave in is a kind of its own, so the nearest that stays up is listed too.
				var/turf/floor/dirt/underground/U = T
				var/list/firm = nearest[kind]
				if (firm && d >= firm["d"])
					continue
				if (!U.mine_supported())
					kind = "[T.name] (unstable)"
			// A tile somebody stands on, or something solid, is listed only when there is no free one of its kind.
			var/list/best = nearest[kind]
			if (best && !best["taken"] && d >= best["d"])
				continue
			var/taken = agent_tile_taken(T, M)
			if (!best || taken < best["taken"] || (taken == best["taken"] && d < best["d"]))
				nearest[kind] = list("d" = d, "turf" = T, "taken" = taken)
		for (var/turf_name in nearest)
			if (terrain.len >= 16)
				break
			var/turf/T = nearest[turf_name]["turf"]
			var/list/row = list("ref" = "turf:[T.x],[T.y],[T.z]", "name" = T.name, "type" = "[T.type]", "dx" = T.x - here.x, "dy" = T.y - here.y)
			if (nearest[turf_name]["taken"])
				row["taken"] = TRUE
			if (T.has_snow_cover())
				row["snow"] = TRUE
			var/seam = agent_seam_at(T)
			if (seam)
				row["seam"] = seam // the ore a pickaxe brings up here
			else if (agent_bedrock_at(T))
				row["bedrock"] = TRUE // and here only stone
			if (istype(T, /turf/floor/beach/water))
				var/turf/floor/beach/water/W = T
				row["sickness"] = W.water_germ_level()
				if (W.salty)
					row["salty"] = TRUE
			if (istype(T, /turf/floor/dirt/underground) && !istype(T, /turf/floor/dirt/underground/empty))
				var/turf/floor/dirt/underground/U = T
				row["safe_to_mine"] = U.mine_supported() ? TRUE : FALSE // would the opened tile stay up
			terrain += list(row)
	var/list/heard = list()
	for (var/list/message in C.messages)
		if (message["id"] > since)
			heard += list(message)
	var/queue_since = text2num("[req["queue_since"]]") || 0
	var/list/here_row = here ? list("turf" = here.name, "type" = "[here.type]", "height" = terrain_height_at(here), "light" = round(here.get_lumcount(), 0.01)) : null
	if (sight)
		sight.tell_here(here_row)
	else if (istype(here, /turf/floor/dirt/underground))
		var/turf/floor/dirt/underground/U = here
		var/area/HA = get_area(U)
		if (HA && HA.location == AREA_INSIDE)
			here_row["cave_supported"] = U.mine_supported() ? TRUE : FALSE
	if (here_row)
		here_row["season"] = season // as in the Context Display
		// What the foraging panel tells a player: whether food can be found in this ground now, and which seeds.
		if (!sight && map?.foraging_active() && foraging_site(here) && foraging_available(here))
			if (foraging_offers(here, FORAGE_FOOD))
				here_row["forage"] = TRUE
			if (radius >= 4)
				var/list/seeds = list()
				for (var/obj/item/stack/farming/seeds/kind as anything in foraging_finds(here, FORAGE_SEEDS))
					seeds += lowertext(initial(kind.name))
				if (seeds.len)
					here_row["seeds"] = seeds
		if (deep_sides.len)
			here_row["deep_sides"] = deep_sides
		if (radius >= 4 && C.lasting())
			if (!sight)
				here_row["ground"] = agent_ground_heights(here) // for choosing where to build
			var/list/room = C.room_judged()
			if (room)
				here_row["home"] = room
		if (ishuman(M))
			var/mob/living/human/HM = M
			if (istype(HM.loft_floor, /obj/structure/loft/built/roof_top))
				here_row["on_roof"] = TRUE // it ends at the edge: Climb Down is the way off
		if (!brief) // more than one look can name, always the furthest
			here_row["unlisted"] = unlisted
			here_row["unlisted_standing"] = unlisted_standing
		if (shore)
			here_row["swimming"] = shore // dx, dy to the nearest ground that holds a walker, null when none is near
		var/here_flood = sight ? FLOOD_BAND_NONE : flood_band_at(here)
		if (here_flood != FLOOD_BAND_NONE)
			here_row["flood"] = flood_band_name(here_flood)
			here_row["flood_band"] = here_flood
	C.issue_queue_guard(A)
	if (brief)
		return list("brief" = TRUE, "self" = character_state(C, TRUE), "here" = here_row, "surroundings" = surroundings, "nearby" = nearby, "last_message" = C.message_serial, "queue" = C.queue_state(queue_since), "time" = world.time)
	var/list/out = list("self" = character_state(C), "here" = here_row, "surroundings" = surroundings, "nearby" = nearby, "terrain" = terrain, "messages" = heard, "last_message" = C.message_serial, "queue" = C.queue_state(queue_since), "time" = world.time)
	if (istype(C, /datum/agent_character/disconnect))
		var/datum/agent_character/disconnect/D = C
		var/settling = !!disconnect_bed_settling?[D.account]
		out["disconnect_protection"] = list("can_settle_bed" = !settling && !!D.assigned_bed_here(), "settling" = settling)
	if (ishuman(M) && (C.owner_agent || C.session_agent == A) && !C.handover_ckey && map)
		var/mob/living/human/owned = M
		var/region = shard_group?.enabled ? shard_group.region : map.ID
		var/realm = shard_group?.enabled ? shard_group.group : null
		var/identity
		if (region && realm && C.session_agent == A)
			identity = owned.managed_memory_character(A, C.session_owner, realm)
		else if (region && C.owner_agent)
			identity = owned.agent_memory_character(C.owner_agent)
		if (identity)
			out["memory_identity"] = list("character" = identity, "region" = "[region]", "realm" = realm)
	// since_rev: only nearby rows that appeared or changed since that observe, and the refs that left.
	var/since_rev = text2num("[req["since_rev"]]")
	if (isnum(since_rev) && since_rev > 0 && since_rev == C.seen_rev && islist(C.seen))
		var/list/changed = list()
		for (var/list/row in nearby)
			if (C.seen[row["ref"]] != signatures[row["ref"]])
				changed += list(row)
		var/list/gone = list()
		for (var/ref in C.seen)
			if (!(ref in signatures))
				gone += ref
		out["nearby"] = changed
		out["nearby_removed"] = gone
		out["nearby_unchanged"] = nearby.len - changed.len
		out["changes_since"] = since_rev
	C.seen = signatures
	out["rev"] = ++C.seen_rev
	var/prompt_since = text2num("[req["prompt_since"]]") || 0
	var/list/prompts = list()
	for (var/list/prompt in C.prompts)
		if (prompt["id"] > prompt_since)
			prompts += list(prompt)
	out["prompts"] = prompts
	out["last_prompt"] = C.prompt_serial
	var/sound_since = text2num("[req["sound_since"]]") || 0
	var/footsteps = req["footsteps"] == TRUE || req["footsteps"] == 1
	var/list/heard_sounds = list()
	for (var/list/sound_row in C.sounds)
		if (sound_row["id"] > sound_since && (footsteps || !sound_row["footsteps"]))
			heard_sounds += list(sound_row)
	out["sounds"] = heard_sounds
	out["last_sound"] = C.sound_serial
	// Menu windows the character was shown (docs/agent-control.md#windows).
	out["windows"] = C.window_rows(text2num("[req["window_since"]]") || 0)
	out["last_window"] = C.window_serial
	// Machine screens (NanoUI and tgui) the character has open (docs/agent-control.md#screens).
	out["screens"] = agent_screen_rows(C.body)
	return out

// Actions a character can take, directly or from its queue.
/// Returns the list of actions an agent character can perform.
/proc/agent_character_actions()
	return list("move", "face", "say", "emote", "click", "use", "craft", "equip", "take", "examine", "drop", "swap_hand", "intent", "resist", "board", "disembark", "drag", "verb", "throw", "ooc", "bug_report", "topic", "close_window", "stance", "drive", "screen", "walk_to", "wake", "sail_crossing")

// Ticks until the character may take this action: the agent pacing plus the
// mob's own click cooldown (next_move/next_click) and a speech spacing.
/// Returns how many ticks the character must still wait before it can perform action. break_off steps away from timed work.
/datum/agent_character/proc/wait_for(action, break_off = FALSE)
	var/ready = world.time
	if (action in list("move", "walk_to", "click", "use", "craft", "equip", "take", "drop", "board", "disembark", "drag", "verb", "throw", "topic", "drive", "screen"))
		ready = max(ready, next_action)
		// Timed work (do_after) in progress: acting now would cancel it. A driver's buttons do not: a log is kept on the road.
		if (!body.may_do_after && action != "drive" && !(break_off && action == "move"))
			ready = max(ready, world.time + 2)
	if (action in list("click", "use", "craft", "verb", "throw", "topic", "screen"))
		ready = max(ready, body.next_move, body.next_click + 1)
	if (action in list("say", "emote", "ooc", "bug_report"))
		ready = max(ready, next_speech)
	return max(0, ready - world.time)

/// Agent action that performs one action for a character, failing if it is still on cooldown.
/datum/agent_control/proc/act_character_act(datum/agent_identity/A, list/req)
	var/datum/agent_character/C = character_arg(A, req)
	var/action = lowertext("[req["do"]]")
	var/wait = (action in agent_character_actions()) ? C.wait_for(action, req["break_off"] == TRUE || req["break_off"] == 1) : 0
	if (wait)
		agent_fail("cooldown", "wait [wait] ticks")
	if (action != "say") // speech changes nothing an observation guards, and the voice thread speaks between turns
		C.queue_guard = null // manual actions invalidate an earlier autopilot observation
	return C.dispatch_handover(CALLBACK(src, PROC_REF(perform_step), A, C, req))

// One character action. Callers check wait_for() first. Clicks, use and
// crafting can start timed work (do_after); a Topic reply must not sleep, so
// direct calls run them in the background and the queue runs them in place.
/// Performs one character action step for agent A and returns the result. Fails on unknown actions.
/datum/agent_control/proc/perform_step(datum/agent_identity/A, datum/agent_character/C, list/req, from_queue = FALSE)
	var/mob/living/M = C.body
	var/generation = C.queue_generation
	if (!C.handover_current(generation))
		agent_fail("forbidden", "that character is not under this agent's control")
	// Topic calls have no usr; click, pull and emote paths read it as the actor.
	usr = M
	var/action = lowertext("[req["do"]]")
	var/detail = ""
	if (!(action in agent_character_actions()))
		agent_fail("bad_args", "unknown character action")
	if (C.sea_crossing_order && action != "sail_crossing")
		agent_fail("forbidden", "this character has been assigned only one sea crossing")
	// expect_name: refuse when the ref now names something else (a recycled ref or a swapped object).
	if (istext(req["expect_name"]) && length(req["expect_name"]) && !isnull(req["target"]))
		var/atom/expected = agent_resolve_target(req["target"])
		var/actual = isatom(expected) ? expected.name : "[expected]"
		if (!findtext(actual, req["expect_name"]))
			agent_fail("target_changed", "the target is now [actual], not [req["expect_name"]]")
	// A step may carry the answers to the prompts it raises (a shovel asks what to dig).
	C.pending_answers = agent_choose_arg(req)
	C.next_answer()
	C.pending_choice_until = world.time + AGENT_CHOICE_WINDOW
	switch (action)
		if ("move")
			var/d = agent_dir(req["dir"])
			// Driving a boat: the move steers it (docs/agent-control.md#boats).
			if (ishuman(M))
				var/mob/living/human/driving = M
				if (driving.driver && driving.driver_vehicle)
					return agent_drive_step(A, C, driving.driver_vehicle, d)
			// The player's movement rules, timing and costs (agent_movement.dm).
			// hold: ticks an arrow key stays down for held turret and drone controls.
			return agent_walk_step(A, C, d, from_queue, clamp(round(text2num("[req["hold"]]") || 5), 1, 50))
		if ("walk_to")
			// Click-to-move routing: one step of the planned route per call (agent_movement.dm).
			return agent_walk_to_step(A, C, req, from_queue)
		if ("face")
			var/d = agent_dir(req["dir"])
			M.set_dir(d)
			detail = dir2text(d)
		if ("say")
			var/message = copytext(agent_text_arg(req, "text", 256), 1, 257)
			M.say(message)
			C.next_speech = world.time + AGENT_CHARACTER_SPEECH_DELAY
			detail = message
		if ("emote")
			var/message = copytext(agent_text_arg(req, "text", 256), 1, 257)
			M.custom_emote(1, html_encode(message))
			C.next_speech = world.time + AGENT_CHARACTER_SPEECH_DELAY
			detail = message
		if ("wake")
			// The Wake Up verb needs a client, so an agent body in deep sleep (a restored
			// sleeper, or one put to bed) would otherwise never wake. Same 30 seconds.
			if (!ishuman(M))
				agent_fail("bad_target", "only people sleep")
			var/mob/living/human/sleeper = M
			if (!sleeper.inducedSSD)
				agent_fail("not_asleep", sleeper.sleeping ? "not deeply asleep: just wait" : "already awake")
			if (persistence_sleep_transfer_blocked())
				agent_fail("busy", "wait for the world save or load to finish")
			spawn(300)
				if (C.handover_current(generation, TRUE) && sleeper && !QDELETED(sleeper))
					sleeper.finish_wake_up()
			detail = "waking in 30 seconds"
		if ("ooc")
			// Reaches every player, the other regions and Discord, so it needs its own scope.
			if (!A.has_scope("ooc"))
				agent_fail("forbidden", "Requires scope ooc.")
			var/message = copytext(agent_text_arg(req, "text", 256), 1, 257)
			if (!agent_ooc_say("[M.real_name] (AI)", "agent-[A.name]", message))
				agent_fail("ooc_closed", "OOC is muted or the line was empty")
			C.next_speech = world.time + AGENT_CHARACTER_SPEECH_DELAY
			detail = message
		if ("bug_report")
			// Goes into the in-game bug report queue (code/modules/bug_reports) as
			// "<character> (AI)". An admin still approves it before anything reaches GitHub.
			if (!A.has_scope("bug_report"))
				agent_fail("forbidden", "Requires scope bug_report.")
			var/key = ckey("agent-[A.name]")
			var/why = bug_reports.refusal_for(key)
			if (why)
				agent_fail("bug_report_refused", why)
			var/datum/bug_report/R = bug_reports.add_from(key, "[M.real_name] (AI)", "[M.real_name] (AI, agent [A.name])", M, null,
				agent_text_arg(req, "title", 80), agent_text_arg(req, "what", 2000), "[req["steps"]]", "[req["expected"]]")
			C.next_speech = world.time + AGENT_CHARACTER_SPEECH_DELAY
			game_log("AGENT", "[A.name] filed bug report #[R.id] as [M] ([agent_ref(M)]): [R.title]")
			return list("report" = R.id, "title" = R.title, "self" = character_state(C))
		if ("click")
			var/atom/target = agent_resolve_target(req["target"])
			if (!isatom(target) || !(target in view(7, M)) && !(target in M.contents) && !(get_turf(target) in view(7, M)) && !agent_click_reaches_container(M, target))
				agent_fail("out_of_view", "the target is not visible to this character")
			// A blow meant for a living animal: a blade that meets a dead one butchers it, which takes seconds in the middle of a fight.
			if (req["alive"] && ismob(target))
				var/mob/foe = target
				if (foe.stat == DEAD)
					return list("done" = action, "skipped" = "[foe] is dead", "self" = character_state(C, TRUE))
			var/params = ""
			if (req["modifier"] in list("shift", "ctrl", "alt", "middle"))
				params = "[req["modifier"]]=1"
			// The body part a click aims at (the zone selector): bandages and attacks use it.
			if (req["zone"] in list("head", "eyes", "mouth", "chest", "groin", "l_arm", "r_arm", "l_hand", "r_hand", "l_leg", "r_leg", "l_foot", "r_foot"))
				M.targeted_organ = req["zone"]
				M.combat_stance_doll_clicked() // an aimed zone takes manual control, as on the doll
			C.next_action = world.time + 2
			detail = "[target] ([agent_ref(target)]) [params]"
			// Out of a chest, rack, open crate or parts cabinet next to the character (agent_storage_fetch.dm).
			var/datum/callback/take = (!params && agent_structure_storage_click(M, target)) ? CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(agent_take_from_structure_storage), M, target) : null
			if (from_queue)
				if (take)
					take.Invoke()
				else
					M.ClickOn(target, params)
			else
				spawn(0)
					if (!C.handover_current(generation))
						return
					usr = M
					C.dispatch_handover(take || CALLBACK(M, TYPE_PROC_REF(/mob, ClickOn), target, params))
		if ("use")
			var/obj/item/I = M.get_active_hand()
			if (!I)
				agent_fail("empty_hand", "nothing in the active hand")
			C.next_action = world.time + 2
			// alternate: the Activate Secondary Object key (gear down, switch weapon, drone special).
			var/secondary = req["alternate"] == TRUE || req["alternate"] == 1
			detail = secondary ? "[I] (secondary)" : "[I]"
			if (from_queue)
				if (secondary)
					I.secondary_attack_self(M)
				else
					I.attack_self(M)
			else
				spawn(0)
					if (!C.handover_current(generation))
						return
					usr = M
					if (secondary)
						C.dispatch_handover(CALLBACK(I, TYPE_PROC_REF(/obj/item, secondary_attack_self), M))
					else
						C.dispatch_handover(CALLBACK(I, TYPE_PROC_REF(/obj/item, attack_self), M))
		if ("craft")
			var/obj/item/stack/S = M.get_active_hand()
			if (istype(S))
				agent_refresh_recipes(S, M)
			if (!istype(S) || !S.recipes)
				agent_fail("bad_args", "hold a stack of material to craft from it")
			var/wanted = agent_text_arg(req, "recipe", 128)
			var/list/found = agent_find_recipe(S, wanted)
			if (!found)
				agent_fail("not_found", "no recipe [wanted] for [S]; see craftable in character_observe")
			var/datum/stack_recipe/R = found["recipe"]
			// Most recipes make one at a time, and Topic() refuses a bigger number without a word.
			var/most = R.max_res_amount > 1 ? max(1, round(R.max_res_amount / max(1, R.res_amount))) : 1
			var/amount = clamp(round(text2num("[req["amount"]]") || 1), 1, min(most, max(1, round(S.amount / max(1, R.req_amount)))))
			var/list/href = list("make" = "[found["index"]]", "multiplier" = "[amount]")
			if (found["sublist"])
				href["sublist"] = "[found["sublist"]]"
			C.next_action = world.time + 5
			detail = "[R.title] x[amount] from [S]"
			if (from_queue)
				S.Topic("", href)
			else
				spawn(0)
					if (!C.handover_current(generation))
						return
					usr = M
					C.dispatch_handover(CALLBACK(src, PROC_REF(craft_character_topic), S, href))
		if ("equip")
			var/obj/item/I = M.get_active_hand()
			if (!I)
				agent_fail("empty_hand", "nothing in the active hand")
			if (!ishuman(M))
				agent_fail("bad_type", "only humans can equip items")
			var/mob/living/human/H = M
			if (!isnull(req["slot"]))
				agent_equip_slot(H, I, req["slot"]) // a chosen slot, as dragging onto it does
				C.next_action = world.time + 2
				detail = "[I] to [req["slot"]]"
				return list("done" = action, "self" = character_state(C))
			H.equip_active_item()
			C.next_action = world.time + 2
			if (I.loc == M && (I == M.l_hand || I == M.r_hand) && !agent_stow_in_bag(H, I))
				agent_fail("no_slot", "there is nowhere free to put [I]")
			detail = "[I]"
		if ("examine")
			var/atom/target = agent_resolve_target(req["target"])
			if (!isatom(target) || !(target in view(7, M)) && !(target in M.contents) && !(get_turf(target) in view(7, M)))
				agent_fail("out_of_view", "the target is not visible to this character")
			M.examinate(target)
			detail = "[target]"
		if ("take")
			// Take a stowed item (pocket, belt, bag) back into the empty active hand.
			if (!ishuman(M))
				agent_fail("bad_type", "only humans carry items")
			var/mob/living/human/H = M
			if (H.get_active_hand())
				agent_fail("hands_full", "the active hand must be empty to take something")
			var/obj/item/I = agent_find_carried(H, req["item"])
			if (!I)
				agent_fail("not_carried", "no carried item called [req["item"]]")
			if (istype(I.loc, /obj/item/weapon/storage))
				var/obj/item/weapon/storage/S = I.loc
				S.remove_from_storage(I, get_turf(H))
			else if (!H.unEquip(I))
				agent_fail("stuck", "[I] cannot be taken off")
			if (!H.put_in_active_hand(I))
				agent_fail("hands_full", "[I] could not be put in the hand")
			C.next_action = world.time + 2
			detail = "[I]"
		if ("drop")
			M.drop_item()
			C.next_action = world.time + 2
		if ("swap_hand")
			M.swap_hand()
		if ("intent")
			var/intent = lowertext("[req["intent"]]")
			if (!(intent in list(I_HELP, I_DISARM, I_GRAB, I_HARM)))
				agent_fail("bad_args", "intent must be help, disarm, grab or harm")
			M.a_intent = intent
			detail = intent
		if ("resist")
			M.attempt_resist()
		if ("board")
			detail = agent_board(C, req, from_queue)
		if ("disembark")
			detail = agent_disembark(C, from_queue)
		if ("drag")
			detail = agent_drag(C, req, from_queue)
		if ("verb")
			detail = agent_run_verb(C, req, from_queue)
		if ("throw")
			detail = agent_throw(C, req, from_queue)
		if ("topic")
			detail = agent_window_topic(C, req, from_queue)
		if ("close_window")
			detail = agent_window_close(C, req)
		if ("stance")
			detail = agent_stance(C, req)
		if ("drive")
			detail = agent_drive(C, req)
		if ("screen")
			detail = agent_screen(C, req, from_queue)
		if ("sail_crossing")
			if (!from_queue)
				agent_fail("use_queue", "queue the crossing so the helm can wait for escrow")
			if (!C.sea_crossing_order || req["destination"] != C.sea_crossing_order.route[1])
				agent_fail("forbidden", "the owner has not assigned that destination")
			var/why = C.sea_crossing_order.execute(A)
			return why ? list("done" = action, "refusal" = why) : list("done" = action, "departed" = TRUE)
		else
			agent_fail("bad_args", "do must be one of [jointext(agent_character_actions(), ", ")]")
	log_admin("AGENT [A.name]: character_act [action] as [M] ([agent_ref(M)]) [detail]")
	return list("done" = action, "self" = character_state(C))

/datum/agent_control/proc/craft_character_topic(obj/item/stack/S, list/href)
	S.Topic("", href)

// Material stacks pick their recipe list for the user when the menu opens
// (era, faction, race); do the same before reading or using it.
/// Refreshes the recipe list of stack S for the person M.
/proc/agent_refresh_recipes(obj/item/stack/S, mob/M)
	var/obj/item/stack/material/MS = S
	if (istype(MS) && MS.material && ishuman(M))
		MS.recipes = MS.material.get_recipes_civs(M)

// Recipes a held stack offers, as "title" or "group/title".
/// Returns the recipe names of stack S with amounts, only buildable ones if buildable_only is set.
/proc/agent_stack_recipes(obj/item/stack/S, buildable_only = FALSE)
	. = list()
	for (var/E in S.recipes)
		if (istype(E, /datum/stack_recipe))
			var/datum/stack_recipe/R = E
			if (!buildable_only || S.amount >= R.req_amount)
				. += "[R.title] ([R.req_amount])"
		else if (istype(E, /datum/stack_recipe_list))
			var/datum/stack_recipe_list/L = E
			for (var/datum/stack_recipe/R in L.recipes)
				if (!buildable_only || S.amount >= R.req_amount)
					. += "[L.title]/[R.title] ([R.req_amount])"
		if (length(.) >= 60)
			break

// Matches "title", "group/title" or either with the "(n)" cost suffix.
/// Finds the recipe of stack S matching the wanted name. Returns the recipe position, or null.
/proc/agent_find_recipe(obj/item/stack/S, wanted)
	wanted = lowertext(trim(wanted))
	var/list/found = agent_find_titled_recipe(S, wanted) // some titles end in brackets of their own, as "musket ball (x2)" does
	if (found)
		return found
	var/paren = findlasttext(wanted, " (")
	return paren ? agent_find_titled_recipe(S, copytext(wanted, 1, paren)) : null

/// Finds the recipe of stack S with this lowercase title, "group/title" for one in a group. Returns its position, or null.
/proc/agent_find_titled_recipe(obj/item/stack/S, wanted)
	var/group = null
	var/slash = findtext(wanted, "/")
	if (slash)
		group = copytext(wanted, 1, slash)
		wanted = copytext(wanted, slash + 1)
	for (var/i in 1 to S.recipes.len)
		var/E = S.recipes[i]
		if (istype(E, /datum/stack_recipe) && !group)
			var/datum/stack_recipe/R = E
			if (lowertext(R.title) == wanted)
				return list("recipe" = R, "index" = i)
		else if (istype(E, /datum/stack_recipe_list))
			var/datum/stack_recipe_list/L = E
			if (group && lowertext(L.title) != group)
				continue
			for (var/j in 1 to L.recipes.len)
				var/datum/stack_recipe/R = L.recipes[j]
				if (istype(R) && lowertext(R.title) == wanted)
					return list("recipe" = R, "index" = j, "sublist" = i)
	return null

// ---------------------------------------------------------------------------
// Action queue. An agent submits a plan of steps; the server runs them in
// order, waiting for each step's cooldown, so the agent need not poll per step.

/// Agent action that queues, clears or cancels a character's list of actions.
/datum/agent_control/proc/act_character_queue(datum/agent_identity/A, list/req)
	var/datum/agent_character/C = character_arg(A, req, allow_disconnect = TRUE, allow_inactive = TRUE)
	if (istype(C, /datum/agent_character/disconnect) && isnull(req["guard"]))
		agent_fail("bad_args", "disconnect protection actions require an observation guard")
	var/list/steps = req["actions"]
	var/datum/agent_character/inactive_slot/J = istype(C, /datum/agent_character/inactive_slot) ? C : null
	if (J && (req["job"] != J.grant_id || isnull(req["guard"]) || !islist(steps) || steps.len != 1 || req["clear"]))
		agent_fail("forbidden", "An inactive job requires its exact grant and one guarded action.")
	var/clear = req["clear"] == TRUE || req["clear"] == 1
	var/cancel_id = req["cancel_request_id"]
	if (!isnull(cancel_id) && (!clear || !istext(cancel_id) || !length(cancel_id) || length(cancel_id) > 64))
		agent_fail("bad_args", "cancel_request_id requires clear and a request id")
	if (!isnull(steps) && !islist(steps))
		agent_fail("bad_args", "actions must be a list")
	if (!isnull(req["clear"]) && req["clear"] != TRUE && req["clear"] != FALSE)
		agent_fail("bad_args", "clear must be a boolean")
	if (!isnull(req["stop_on_failure"]) && req["stop_on_failure"] != TRUE && req["stop_on_failure"] != FALSE)
		agent_fail("bad_args", "stop_on_failure must be a boolean")
	// Guarded autopilot calls consume one recent observation, never a replay.
	if (!isnull(req["guard"]))
		if (!istext(req["_request_id"]) || !length(req["_request_id"]) || length(req["_request_id"]) > 64)
			agent_fail("bad_args", "guarded actions need a request_id")
		if (!istext(req["guard"]) || !C.queue_guard || req["guard"] != C.queue_guard || C.queue_guard_agent != A.name || world.time < C.queue_guard_at || world.time - C.queue_guard_at > AGENT_QUEUE_GUARD_TTL)
			agent_fail("stale_action", "Observe again; this queue guard is stale or already consumed.")
		if (req["_request_id"] in C.queue_request_ids)
			agent_fail("duplicate_action", "This request id was already accepted.")
		if (clear && steps && steps.len)
			agent_fail("bad_args", "guarded cancellation cannot include a replacement plan")
		if (!clear && (C.queue_running || C.queue.len || !C.body.may_do_after))
			agent_fail("action_pending", "Wait for the current action to finish before submitting another.")
	var/list/checked = list()
	if (steps && steps.len)
		if (steps.len > AGENT_CHARACTER_QUEUE_BATCH)
			agent_fail("bad_args", "at most [AGENT_CHARACTER_QUEUE_BATCH] actions per request")
		if ((!clear ? C.queue.len : 0) + steps.len > AGENT_CHARACTER_QUEUE_MAX)
			agent_fail("queue_full", "the queue holds at most [AGENT_CHARACTER_QUEUE_MAX] steps; [C.queue.len] are pending")
		for (var/list/step in steps)
			var/list/clean = check_step(step)
			if (clean["do"] == "settle_bed" && (!istype(C, /datum/agent_character/disconnect) || steps.len != 1))
				agent_fail("forbidden", "settle_bed must be the only action in a disconnect protection plan")
			if (!C.permits_queue_step(clean))
				agent_fail("forbidden", "this action is not allowed in disconnect protection")
			if (J && !J.allows_job_step(clean))
				agent_fail("forbidden", "This action is unavailable under the current inactive-slot assignment.")
			if (!J && (clean["do"] in list("gather_flint", "study_toolmaking")))
				agent_fail("forbidden", "This action is reserved for inactive-slot jobs.")
			checked += list(clean)
		if (checked.len != steps.len)
			agent_fail("bad_args", "each action must be an object")
		if (C.sea_crossing_order && (checked.len != 1 || checked[1]["do"] != "sail_crossing" || checked[1]["destination"] != C.sea_crossing_order.route[1]))
			agent_fail("forbidden", "queue only the one crossing assigned by the owner")
		if (C.sea_crossing_order && (!C.sea_crossing_order.sleep_ready || C.sea_crossing_order.started || C.queue_running || C.queue.len))
			agent_fail("action_pending", "the assigned crossing is settling, queued or underway")
	// No mutations, including clear, take place until the whole replacement validates.
	C.queue_guard = null
	if (!isnull(req["guard"]))
		C.queue_request_ids += req["_request_id"]
		if (C.queue_request_ids.len > AGENT_CHARACTER_QUEUE_MAX)
			C.queue_request_ids.Cut(1, 2)
	if (clear)
		log_admin("AGENT [A.name]: character_queue cleared [C.queue.len] steps for [C.body] ([agent_ref(C.body)])")
		C.cancel_queue("cancelled: queue cleared", cancel_id)
	var/list/added = list()
	var/stop_on_failure = req["stop_on_failure"] != FALSE && req["stop_on_failure"] != 0
	for (var/list/step in checked)
		step["id"] = ++C.queue_serial
		step["agent"] = A.name
		step["identity"] = A // any config replacement invalidates accepted old authority
		step["request_id"] = req["_request_id"]
		step["stop_on_failure"] = stop_on_failure
		C.queue += list(step)
		added += step["id"]
	if (added.len)
		log_admin("AGENT [A.name]: character_queue [added.len] steps for [C.body] ([agent_ref(C.body)])")
		if (!C.queue_running)
			spawn(0)
				run_queue(C)
	return list("state" = "accepted", "request_id" = req["_request_id"], "queued" = added, "queue" = C.queue_state())

// Validates a queued step up front so a typo fails the request, not step 7.
/// Checks one queued action step and returns it in cleaned form. Fails if it is invalid.
/datum/agent_control/proc/check_step(list/step)
	if (!islist(step))
		agent_fail("bad_args", "each action must be an object")
	var/action = lowertext("[step["do"]]")
	var/list/out = list("do" = action)
	if (action == "settle_bed")
		return out // No client-supplied bed, location, delay or repeat is used.
	if (action == "gather_flint")
		agent_resolve_target(step["target"])
		out["target"] = step["target"]
		return out
	if (action == "study_toolmaking")
		return out
	if (action == "wait")
		var/ticks = text2num("[step["ticks"]]")
		if (!isnum(ticks) || ticks < 1 || ticks > 600)
			agent_fail("bad_args", "wait needs ticks 1-600 (deciseconds)")
		out["ticks"] = round(ticks)
		return out
	if (!(action in agent_character_actions()))
		agent_fail("bad_args", "do must be wait or one of [jointext(agent_character_actions(), ", ")]")
	if (action == "sail_crossing")
		if (!region_id_valid(step["destination"]) || step["until"] || (!isnull(step["repeat"]) && step["repeat"] != 1))
			agent_fail("bad_args", "sail_crossing needs a region ID and may run only once")
		out["destination"] = step["destination"]
		return out
	if (action in list("move", "face"))
		agent_dir(step["dir"])
	if (action == "walk_to")
		if (isnull(step["target"]) && (!isnum(text2num("[step["x"]]")) || !isnum(text2num("[step["y"]]"))))
			agent_fail("bad_args", "walk_to needs target or x and y")
		if (!isnull(step["target"]))
			agent_resolve_target(step["target"])
		// The storey to walk to at x,y (storey_routes.dm): 0 the ground, 1 a loft or upper deck, -1 a hold.
		if (!isnull(step["storey"]))
			var/storey = text2num("[step["storey"]]")
			if (!isnum(storey) || storey != round(storey) || abs(storey) > 99)
				agent_fail("bad_args", "walk_to storey must be a whole number")
			out["storey"] = storey
		// A flight: she runs on when bitten or when another beast comes near, as somebody holding the key does.
		if (step["flee"])
			out["flee"] = TRUE
	if (action in list("say", "emote", "ooc"))
		agent_text_arg(step, "text", 256)
	if (action == "bug_report")
		agent_text_arg(step, "title", 80)
		agent_text_arg(step, "what", 2000)
	if (action in list("click", "examine", "board", "drag", "throw"))
		agent_resolve_target(step["target"])
	if (action == "verb")
		agent_text_arg(step, "name", 64)
		if (!isnull(step["target"]))
			agent_resolve_target(step["target"])
		if (!isnull(step["onto"]))
			agent_resolve_target(step["onto"])
	if (action == "drag")
		agent_resolve_target(step["onto"])
	if (action == "craft")
		agent_text_arg(step, "recipe", 128)
	if (action == "take")
		agent_text_arg(step, "item", 128)
	if (action in list("topic", "close_window"))
		agent_text_arg(step, "window", 64)
	if (action == "stance" && isnull(step["move"]) && isnull(step["defense"]) && isnull(step["tactic"]) && isnull(step["secondary"]) && isnull(step["face_lock"]) && isnull(step["aim"]))
		agent_fail("bad_args", "stance takes move, defense, tactic, secondary, face_lock or aim")
	if (action == "drive" && !(lowertext("[step["control"]]") in list("forward", "reverse", "turn_left", "turn_right", "gear_up", "gear_down", "climb", "descend")))
		agent_fail("bad_args", "drive control must be forward, reverse, turn_left, turn_right, gear_up, gear_down, climb or descend")
	if (action == "screen")
		var/which = step["screen"]
		if (!isnum(which) && (!istext(which) || !length(which) || length(which) > 64))
			agent_fail("bad_args", "screen needs screen (a number or title from character_observe screens)")
		out["screen"] = which
		if (step["close"] == TRUE || step["close"] == 1)
			out["close"] = TRUE
		else if (!isnull(step["page"]))
			var/page = text2num("[step["page"]]")
			if (!isnum(page) || page < 1 || page != round(page))
				agent_fail("bad_args", "screen page must be a whole number from 1")
			out["page"] = page
		else
			out["act"] = agent_text_arg(step, "act", 32)
			var/value = step["value"]
			if (!isnull(value))
				if (!isnum(value) && (!istext(value) || length(value) > AGENT_SCREEN_VALUE))
					agent_fail("bad_args", "screen value must be a number or at most [AGENT_SCREEN_VALUE] characters")
				out["value"] = value
			for (var/key in list("kind", "language", "field"))
				if (!isnull(step[key]))
					out[key] = agent_text_arg(step, key, 64)
	if (action == "topic" && isnull(step["link"]) && isnull(step["label"]))
		agent_fail("bad_args", "topic needs link (a number) or label")
	if (action == "intent" && !(step["intent"] in list(I_HELP, I_DISARM, I_GRAB, I_HARM)))
		agent_fail("bad_args", "intent must be help, disarm, grab or harm")
	agent_choose_arg(step)
	if (!isnull(step["expect_name"]))
		agent_text_arg(step, "expect_name", 64)
	if (!isnull(step["repeat"]))
		var/repeat = text2num("[step["repeat"]]")
		if (!isnum(repeat) || repeat < 1 || repeat > AGENT_CHARACTER_REPEAT_MAX)
			agent_fail("bad_args", "repeat must be 1-[AGENT_CHARACTER_REPEAT_MAX]")
		out["repeat"] = round(repeat)
	if (!isnull(step["until"]))
		var/list/until = step["until"]
		if (!islist(until) || !until.len)
			agent_fail("bad_args", "until must be an object with message, holding or amount")
		var/list/kept_until = list()
		for (var/key in until)
			if (key in list("message", "holding"))
				kept_until[key] = copytext(agent_text_arg(until, key, 64), 1, 65)
			else if (key == "amount")
				var/amount = text2num("[until[key]]")
				if (!isnum(amount) || amount < 1)
					agent_fail("bad_args", "until amount must be a positive number")
				kept_until[key] = round(amount)
			else
				agent_fail("bad_args", "until takes message, holding or amount")
		out["until"] = kept_until
	for (var/key in list("x", "y", "dir", "text", "target", "onto", "modifier", "intent", "recipe", "amount", "item", "choose", "zone", "name", "expect_name", "window", "link", "label", "move", "defense", "tactic", "secondary", "face_lock", "aim", "slot", "control", "alternate", "alive"))
		if (!isnull(step[key]))
			out[key] = step[key]
	return out

/// Returns the character's queue state: pending steps, running flag and results since the given id.
/datum/agent_character/proc/queue_state(since = 0)
	var/list/pending = list()
	for (var/list/step in queue)
		pending += list(list("id" = step["id"], "do" = step["do"]))
	var/list/done = list()
	for (var/list/result in queue_results)
		if (result["id"] > since)
			done += list(result)
	return list("pending" = pending, "running" = queue_running ? TRUE : FALSE, "results" = done, "guard" = queue_guard)

/// Records the result of a queued step, keeping results in id order.
/datum/agent_character/proc/record(list/step, ok, detail)
	var/list/receipt = list("state" = "completed", "request_id" = step["request_id"], "id" = step["id"], "do" = step["do"], "ok" = ok ? TRUE : FALSE, "detail" = detail, "time" = world.time)
	// A cancelled suffix may finish before the running step returns. Keep id order.
	var/at = queue_results.len + 1
	for (var/i = 1, i <= queue_results.len, i++)
		var/list/previous = queue_results[i]
		if (previous["id"] >= step["id"])
			at = i
			break
	queue_results.Insert(at, list(receipt))
	if (queue_results.len > AGENT_CHARACTER_QUEUE_MAX)
		queue_results.Cut(1, 2)

// Pending steps receive terminal receipts. A running game proc is not rolled back;
// its result is cancelled after it returns, and it cannot repeat or revive a plan.
/// Cancels the character's queued actions (all, or those of one request), recording detail as the reason.
/datum/agent_character/proc/cancel_queue(detail, request_id)
	if (!request_id || (queue_active && queue_active["request_id"] == request_id))
		queue_generation++
		drop_answers()
		pending_choice_until = 0
	queue_guard = null
	var/list/kept = list()
	for (var/list/rest in queue)
		if (!request_id || rest["request_id"] == request_id)
			record(rest, FALSE, detail)
		else
			kept += list(rest)
	queue = kept

/// Runs the character's queued actions one after another until the queue is empty or cancelled.
/datum/agent_control/proc/run_queue(datum/agent_character/C)
	if (C.queue_running)
		return
	C.queue_running = TRUE
	while (C.queue.len)
		var/mob/living/M = C.body
		if (QDELETED(M) || !C.still_registered())
			C.cancel_queue("cancelled: character released or gone")
			break
		var/list/step = C.queue[1]
		C.queue_active = step
		var/generation = C.queue_generation
		var/action = step["do"]
		reload()
		var/datum/agent_identity/A = agents[step["agent"]]
		if (!A || A != step["identity"] || (!A.has_scope("characters") && C.session_agent != A) || !C.can_drive(A))
			C.cancel_queue("forbidden: the agent no longer controls this character")
			break
		if (!C.permits_queue_step(step))
			C.cancel_queue("cancelled: the step no longer fits the permitted lease")
			break
		if (action == "settle_bed")
			C.queue.Cut(1, 2)
			var/datum/agent_character/disconnect/D = C
			var/started = D.start_bed_settling()
			C.record(step, started, started ? "settling started" : "assigned bed became unavailable")
			break
		if (action == "wait")
			C.queue.Cut(1, 2)
			sleep(step["ticks"])
			reload()
			A = agents[step["agent"]]
			var/datum/agent_character/disconnect/D = istype(C, /datum/agent_character/disconnect) ? C : null
			if (!A || A != step["identity"] || (!A.has_scope("characters") && C.session_agent != A) || !C.can_drive(A) || !C.handover_current(generation, TRUE) || (D && !D.discord_link_current(TRUE)))
				C.cancel_queue("forbidden: the agent no longer controls this character")
			if (generation != C.queue_generation || !C.still_registered())
				C.record(step, FALSE, "cancelled: wait interrupted")
			else
				C.record(step, TRUE, "waited [step["ticks"]] ticks")
			continue
		var/wait = C.wait_for(action)
		if (wait)
			sleep(wait)
			continue
		C.queue.Cut(1, 2)
		try
			if (istype(C, /datum/agent_character/inactive_slot))
				var/datum/agent_character/inactive_slot/J = C
				if (action == "study_toolmaking")
					J.study_toolmaking(step)
				else
					J.gather_flint(step)
				break
			if (isnull(step["message_from"]))
				step["message_from"] = C.message_serial
			var/list/result = C.dispatch_handover(CALLBACK(src, PROC_REF(perform_step), A, C, step, TRUE))
			if (action == "sail_crossing")
				C.record(step, !!result["departed"], result["refusal"] || "Crossing recorded in escrow")
				break
			if (!C.handover_current(generation) || generation != C.queue_generation || !C.still_registered())
				C.record(step, FALSE, "cancelled: running action returned; effects may already have happened")
				continue
			var/count = (step["count"] || 0) + 1
			step["count"] = count
			var/repeat = step["repeat"] || 1
			var/stopped = C.until_met(step)
			if (action == "walk_to")
				// A route runs one step per call until it arrives or stops.
				if (!result["route_done"])
					C.queue.Insert(1, list(step))
				else
					C.record(step, result["arrived"] ? TRUE : FALSE, result["route_result"])
					if (!result["arrived"] && step["stop_on_failure"])
						for (var/list/rest in C.queue)
							C.record(rest, FALSE, "skipped: the route stopped")
						C.queue.Cut()
						break
			else if (result["moved"] == FALSE)
				C.record(step, TRUE, repeat > 1 ? "blocked after [count]" : "blocked")
				if (step["stop_on_failure"])
					for (var/list/rest in C.queue)
						C.record(rest, FALSE, "skipped: an earlier move was blocked")
					C.queue.Cut()
					break
			else if (result["skipped"])
				C.record(step, TRUE, "skipped: [result["skipped"]]")
			else if (count < repeat && !stopped)
				C.queue.Insert(1, list(step)) // repeats run when the cooldown allows, one per tick
			else
				C.record(step, TRUE, repeat > 1 || step["until"] ? "done x[count][stopped ? " (until met)" : ""]" : "done")
		catch(var/exception/E)
			var/detail = E.name == "agent_control_error" ? E.desc : "runtime_error:[E.name] ([E.file]:[E.line])"
			C.record(step, FALSE, detail)
			if (step["stop_on_failure"] && generation == C.queue_generation)
				for (var/list/rest in C.queue)
					C.record(rest, FALSE, "skipped: an earlier step failed")
				C.queue.Cut()
				break
		// At most one queued step per tick for each character.
		sleep(1)
	C.queue_active = null
	C.queue_running = FALSE

/// Agent action that releases a character, handing it back to its player or optionally deleting it.
/datum/agent_control/proc/act_character_release(datum/agent_identity/A, list/req)
	var/datum/agent_character/C = character_arg(A, req)
	var/mob/living/M = C.body
	agent_characters -= M
	C.cancel_queue("cancelled: character released")
	C.queue.Cut() // explicit empty queue before returning control
	if (C.session_agent)
		audit(A, "character_release", "ended a dedicated managed session")
		return list("released" = TRUE, "deleted" = FALSE)
	if (C.handover_ckey)
		if (M.client)
			to_chat(M, "<span class='notice'>The AI has handed control of your character back to you.</span>")
		audit(A, "character_release", "handed [M] back to [C.handover_ckey]")
		return list("released" = TRUE)
	var/delete = req["delete"] == TRUE || req["delete"] == 1
	audit(A, "character_release", "[M] ([agent_ref(M)])[delete ? " deleted" : ""]")
	if (delete && !M.client)
		qdel(M)
	return list("released" = TRUE, "deleted" = delete ? TRUE : FALSE)

// ---------------------------------------------------------------------------
// Player opt-in. Added to clients only while handover is enabled.

/// Player verb that lets a server AI agent play your character, or takes control back.
/client/proc/toggle_agent_control()
	set category = "OOC"
	set name = "Toggle AI Control"
	set desc = "Let a server AI agent play your character, or take control back."
	var/mob/living/M = mob
	var/datum/agent_character/C = agent_character_for(M)
	if (C?.handover_ckey == ckey && ckey)
		agent_human_input()
		log_admin("AGENT handover: [key_name(src)] took back control of [M].")
		return
	agent_control.reload()
	if (!agent_control.enabled() || !agent_control.allow_handover || !ckey || IsGuestKey(key))
		to_chat(src, "<span class='warning'>AI control is not enabled for this player.</span>")
		return
	if (!istype(M) || M.stat == DEAD)
		to_chat(src, "<span class='warning'>You need a living character to hand over.</span>")
		return
	if (C)
		to_chat(src, "<span class='warning'>This character is already under server AI control.</span>")
		return
	var/owner = owner_key()
	var/worker = agent_control.managed_worker(owner)
	if ((owner in agent_control.player_bindings) && !worker)
		to_chat(src, SPAN_WARNING("The character's dedicated AI binding is unavailable."))
		return
	var/refusal = agent_player_link_refusal(owner, null, TRUE)
	if (refusal)
		to_chat(src, SPAN_WARNING(refusal))
		return
	var/linked_id = agent_player_discord_link(owner)
	var/driver = worker || "a server AI agent"
	var/input_serial = agent_input_serial
	if (alert(src, "Let [driver] control [M.real_name]? Your next gameplay input or Toggle AI Control will take control back.", "AI Control", "Hand over", "Cancel") != "Hand over")
		return
	agent_control.reload()
	if (!agent_control.enabled() || !agent_control.allow_handover || mob != M || M.stat == DEAD || owner_key() != owner || agent_characters[M] || input_serial != agent_input_serial)
		return
	if (((owner in agent_control.player_bindings) && !worker) || agent_control.managed_worker(owner) != worker)
		return
	refusal = agent_player_link_refusal(owner, linked_id, TRUE)
	if (refusal)
		to_chat(src, SPAN_WARNING(refusal))
		return
	C = new
	C.body = M
	C.handover_ckey = ckey
	C.handover_owner = owner
	C.handover_discord_link = linked_id
	C.handover_client = src
	C.managed_worker = worker
	if (worker)
		var/home_confirmed = C.refresh_managed_home()
		agent_control.reload()
		if (!home_confirmed || world.time >= C.managed_home_until || agent_control.managed_worker(owner) != worker || !agent_control.allow_handover || !agent_managed_body_local(M, owner) || agent_character_for(M) || agent_player_link_refusal(owner, linked_id, TRUE))
			to_chat(src, SPAN_WARNING("Your character's home, custody, or AI binding could not be confirmed."))
			qdel(C)
			return
		C.awaiting_driver = TRUE
	if (!C.handover_owner_current())
		qdel(C)
		return
	disconnect_protection_owner = null
	disconnect_protection_link = null
	agent_characters[M] = C
	addtimer(CALLBACK(C, TYPE_PROC_REF(/datum/agent_character, watch_handover)), 5 SECONDS)
	to_chat(src, "<span class='notice'>[driver] may now control [M.real_name]. Use Toggle AI Control again to take it back.</span>")
	log_admin("AGENT handover: [key_name(src)] handed [M] ([agent_ref(M)]) to server agents.")
	message_admins("[key_name_admin(src)] handed their character to server AI agents.")

/// Gives or removes the AI control toggle verb for client C depending on server settings.
/datum/agent_control/proc/update_handover_verbs(client/C)
	var/datum/agent_character/current = agent_character_for(C.mob)
	if ((allow_handover && agents.len) || (current?.handover_ckey && current.handover_ckey == C.ckey))
		C.verbs |= /client/proc/toggle_agent_control
		C.verbs |= /client/proc/assign_agent_sea_crossing
	else
		C.verbs -= /client/proc/toggle_agent_control
		C.verbs -= /client/proc/assign_agent_sea_crossing
	if (disconnect_controller() || C.disconnect_protection_owner)
		C.verbs |= /client/proc/toggle_disconnect_protection
	else
		C.verbs -= /client/proc/toggle_disconnect_protection

/// Startup hook that loads the agent settings and adds the spawn AI character verb to the admin fun verbs.
/hook/startup/proc/agent_control_startup()
	agent_control.reload()
	admin_verbs_fun |= /client/proc/spawn_ai_character
	return TRUE

// ---------------------------------------------------------------------------
// Admin verb: spawn a synthetic character for a server agent to play. The
// character is spawned exactly as the agent's own character_spawn would, then
// waits until an autopilot started with --watch for that agent picks it up.

/// Admin verb that spawns a character for a server AI agent to play.
/client/proc/spawn_ai_character()
	set category = "Fun"
	set name = "Spawn AI Character"
	set desc = "Spawn a synthetic character for a server AI agent to play."
	if (!check_rights(R_FUN))
		return
	agent_control.reload()
	var/list/choices = list()
	for (var/agent_name in agent_control.agents)
		var/datum/agent_identity/A = agent_control.agents[agent_name]
		if (A.has_scope("characters") && !agent_control.autospawns[agent_name])
			choices += agent_name
	if (!choices.len)
		to_chat(src, SPAN_WARNING("No configured agent can spawn a synthetic character. Managed agents need ordinary player setup."))
		return
	var/agent_name = choices.len == 1 ? choices[1] : input(src, "Which agent plays the character?", "AI character") as null|anything in choices
	if (!agent_name)
		return
	var/name = input(src, "Character name", "AI character", "Scout") as null|text
	if (isnull(name))
		return
	var/goal = input(src, "What should the character try to do?", "AI character", "Survive, explore, gather food and be friendly to other players.") as null|text
	if (isnull(goal))
		return
	var/turf/T = get_turf(mob)
	if (!T)
		to_chat(src, SPAN_WARNING("You need to be on the map to place a character."))
		return
	var/list/req = list("target" = "turf:[T.x],[T.y],[T.z]", "name" = name)
	var/list/jobs = agent_map_jobs()
	if (jobs.len)
		var/job = ("Nomad" in jobs) ? "Nomad" : input(src, "Join as which job?", "AI character") as null|anything in jobs
		if (!job)
			return
		req["job"] = job
		var/where = input(src, "Where should [name] start?", "AI character") as null|anything in list("My location", "The job's spawn point")
		if (!where)
			return
		if (where == "My location")
			req["stay"] = TRUE
	var/datum/agent_identity/A = agent_control.agents[agent_name]
	if (!A)
		return
	var/list/state
	try
		state = agent_control.act_character_spawn(A, req)
	catch(var/exception/E)
		to_chat(src, SPAN_WARNING("The character could not be spawned: [istype(E) && E.name == "agent_control_error" ? E.desc : "[E]"]"))
		return
	var/mob/living/M = locate(state["ref"])
	var/datum/agent_character/C = agent_characters[M]
	if (!C)
		return
	C.awaiting_driver = TRUE
	// Plain text: the autopilot hands it to the model as written. Encode it only for the log.
	C.requested_goal = copytext(trim(replacetext(replacetext(replacetext(goal, ascii2text(13), " "), "\n", " "), "\t", " ")), 1, 257)
	log_admin("[key_name(src)] spawned AI character [M] ([agent_ref(M)]) for agent [agent_name]: [html_encode(C.requested_goal)]")
	message_admins("[key_name_admin(src)] spawned AI character [M] for agent [agent_name].")
	var/last = agent_control.last_watch[agent_name]
	if (isnull(last) || world.time - last > AGENT_WATCH_WINDOW)
		to_chat(src, SPAN_WARNING("[M] is in play, but no autopilot is watching agent [agent_name], so [M] will stand still until the host runs autopilot.py --watch for that agent (docs/agent-control.md)."))
	else
		to_chat(src, SPAN_NOTICE("[M] is in play. The autopilot watching agent [agent_name] will take over within a few seconds."))

#undef AGENT_CHARACTER_MESSAGES
#undef AGENT_ITEM_ROWS
#undef AGENT_SIGHT_LOOSE
#undef AGENT_SIGHT_STANDING
#undef AGENT_SIGHT_PILES
#undef AGENT_SCREEN_VALUE
#undef AGENT_WATCH_WINDOW

/// Returns a list describing item I for agents: name, stack amount, condition and open container contents.
/proc/agent_item_detail(obj/item/I)
	if (!istype(I))
		return list()
	var/list/row = list("name" = I.name, "type" = "[I.type]", "size" = I.get_storage_cost() + 0) // the room it takes in a bag
	if (istype(I, /obj/item/stack))
		var/obj/item/stack/ST = I
		row["amount"] = ST.amount
	else
		var/condition = I.mfd_condition()
		if (!isnull(condition))
			row["condition"] = round(100 * condition) // percent, as the GEAR page tells a player
	var/list/at_work = I.agent_work_row() // a mold or smelting pot: fired, and the metal in it
	for (var/key in at_work)
		row[key] = at_work[key]
	if (I.reagents && I.is_open_container())
		agent_tell_liquids(I, row)
	return list(row)

/// Notes in row what open vessel A holds, and how much it takes.
/proc/agent_tell_liquids(atom/A, list/row)
	var/list/liquids = list()
	for (var/datum/reagent/R in A.reagents.reagent_list)
		liquids[R.id] = round(R.volume, 0.1)
	row["liquids"] = liquids
	row["volume"] = A.reagents.maximum_volume
