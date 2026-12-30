// The party controller for a nomad visit. One runs at a time (nomad_raid).
//
// Raid:  march -> parley -> (tribute paid: loot the tribute) or assault ->
//        loot -> leave.
// Trade: march -> trade -> leave; attacking or robbing traders -> assault ->
//        leave.
// Any state flees to leave when the leader falls or half the party is down.
//
// The controller gives orders to its NPCs; their own combat AI does the
// fighting. A coordinator (agent control, nomad_coordinator.dm) can voice the
// leader and choose tactics, but only through order(), which enforces the
// same limits on it as on everything else.

/datum/nomad_raid
	should_save = FALSE
	var/tmp/kind = "raid" // raid or trade
	var/tmp/list/visited = list() // ckeys who came to the stall
	var/tmp/wants = null // a kind of goods asked for by telegraph (nomad_requests.dm)
	var/tmp/state = "march" // march, parley, trade, assault, loot, leave, ended
	var/tmp/clan
	var/tmp/started_by
	var/tmp/mob/living/simple_animal/hostile/human/nomad_raider/leader
	var/tmp/list/members = list()
	var/tmp/initial_size = 0
	var/tmp/turf/target
	var/tmp/turf/home
	var/tmp/list/walk_route // turfs from home to the target, when the party walks
	var/tmp/list/waypoints = list() // member = the route turf they are walking to now
	var/tmp/leave_planned = FALSE // walk_route now leads home
	var/tmp/next_retarget = 0
	var/tmp/edge
	var/tmp/list/target_ckeys = list()
	var/tmp/started_at = 0
	var/tmp/state_at = 0
	var/tmp/next_decide = 0
	var/tmp/hostile = FALSE // members may pick fights
	var/tmp/mob/living/focus // preferred target, set by the coordinator or a theft
	var/tmp/tactic = "advance" // advance, hold or flank while fighting
	var/tmp/last_seen_foe = 0
	var/tmp/outcome = ""
	var/tmp/list/last_health = list()
	var/tmp/list/struck = list() // ckeys already marked for striking first
	var/tmp/list/loot_target = list() // member = item or closet
	var/tmp/list/done_looting = list()
	var/tmp/stolen = 0
	var/tmp/fallen = 0
	var/tmp/escaped = 0
	var/tmp/escaped_items = 0
	// Raid tribute.
	var/tmp/tribute_base = 0
	var/tmp/tribute_demand = 0
	var/tmp/list/tribute_ignore = list()
	var/tmp/list/tribute_items = list()
	var/tmp/warned_short = FALSE
	// Trade.
	var/tmp/list/stall = list() // turfs where goods lie
	var/tmp/list/goods = list() // item = price
	var/tmp/list/base_price = list() // item = price when laid out
	var/tmp/list/credit = list() // ckey = worth paid and not yet spent
	var/tmp/list/payments = list() // ckey = items paid, newest last
	var/tmp/list/thieves = list() // ckey = list(world.time, item)
	var/tmp/list/payment_ignore = list()
	var/tmp/sold = 0
	// Coordinator and log.
	var/tmp/list/events = list() // list(id, kind, text)
	var/tmp/event_serial = 0
	var/tmp/voice_seen = -1e9
	var/tmp/list/pending_cue // list(text, emote, deadline)
	var/tmp/next_speech = 0

/datum/nomad_raid/persistence_runtime_var(key)
	return TRUE

// ---------------------------------------------------------------------------
// Log, speech and the coordinator's view.

/// Appends an event of kind kind_of with text to the visit's event log, trimming old entries.
/datum/nomad_raid/proc/event(kind_of, text)
	event_serial++
	events += list(list("id" = event_serial, "kind" = kind_of, "text" = "[text]"))
	if (events.len > NOMAD_RAID_LOG_MAX)
		events.Cut(1, 2)

/// Logs text to the admin log and admins, and records it as a state event.
/datum/nomad_raid/proc/log_event(text)
	log_admin("NOMAD [uppertext(kind)] ([clan]): [text]")
	message_admins("Nomad [kind] ([clan]): [text]")
	event("state", text)

/// Changes the visit to new_state and logs the reason. Does nothing when unchanged or ended.
/datum/nomad_raid/proc/set_state(new_state, reason)
	if (state == new_state || state == "ended")
		return
	state = new_state
	state_at = world.time
	log_event("[new_state] - [reason]")

/// Records a line spoken by speaker that the nomads heard.
/datum/nomad_raid/proc/heard(mob/living/speaker, text)
	event("heard", "[speaker.real_name] ([speaker.ckey]): [copytext(text, 1, 201)]")

/// Returns TRUE when a coordinator voice was seen recently.
/datum/nomad_raid/proc/voice_active()
	return world.time - voice_seen < NOMAD_RAID_VOICE_SEEN

/// Returns TRUE when the leader exists and is conscious.
/datum/nomad_raid/proc/leader_ok()
	return leader && !QDELETED(leader) && leader.stat == CONSCIOUS

/// Makes the leader say text now, with an optional emote gesture. Returns FALSE when the leader cannot.
/datum/nomad_raid/proc/say_now(text, emote = null)
	if (!leader_ok())
		return FALSE
	next_speech = world.time + 3 SECONDS
	leader.say(text, leader.language)
	// Players may not share the leader's language; a gesture always reads.
	if (emote)
		leader.custom_emote(1, emote)
	event("said", text)
	return TRUE

// A line the leader should say now. An attached coordinator gets a few
// seconds to say it in its own words; otherwise it is said as written.
/// Queues or speaks a leader line text, waiting if a coordinator voice is active.
/datum/nomad_raid/proc/cue(text, emote = null)
	event("cue", text)
	if (voice_active())
		pending_cue = list(text, emote, world.time + NOMAD_RAID_VOICE_GRACE)
		return
	say_now(text, emote)

// ---------------------------------------------------------------------------
// Building the party.

// Returns null on success, else why it could not start.
/// Sets up the visit at turf target for the listed ckeys, with the given size, starter and kind.
/datum/nomad_raid/proc/setup(turf/_target, list/ckeys, size, by, _kind = "raid")
	kind = _kind == "trade" ? "trade" : "raid"
	target = _target
	target_ckeys = ckeys ? ckeys.Copy() : list()
	started_by = by
	clan = pick(nomad_raid_clans())
	// A target the party cannot walk to (an island) is reached by raft (nomad_boats.dm).
	var/list/site = plan_crossing(nomad_raid_edge_site(target))
	if (!site)
		return "no open, unseen ground near a map edge on that level"
	home = site["turf"]
	edge = site["edge"]
	// The NPC pathfinder gives up on long or winding walks (frozen sea with
	// open holes, mountains), and the party then pushes straight at the
	// target until it is stuck. Plan the whole walk once and hand it out in
	// short legs instead.
	plan_walk(home, target)
	// The leader stands nearest the target so followers never block the march.
	var/list/spots = sail_path ? list(home) : list()
	for (var/turf/T in sail_path ? list() : range(2, home))
		if (T == home || !nomad_raid_spawn_error(T))
			var/i = 1
			while (i <= spots.len && get_dist(spots[i], target) <= get_dist(T, target))
				i++
			spots.Insert(i, T)
	size = clamp(round(size), NOMAD_RAID_MIN_MEMBERS, NOMAD_RAID_MAX_MEMBERS)
	for (var/i = 1, i <= size, i++)
		add_member(spots[((i - 1) % spots.len) + 1], i == 1)
	initial_size = members.len
	if (!leader)
		return "the party could not be created"
	started_at = world.time
	state_at = world.time
	tribute_base = max(8, NOMAD_RAID_TRIBUTE_PER_RAIDER * members.len)
	tribute_demand = tribute_base
	return null

/// Spawns a nomad raider at T, optionally as the leader, armed for the current age.
/datum/nomad_raid/proc/add_member(turf/T, is_leader)
	var/mob/living/simple_animal/hostile/human/nomad_raider/M = new(T)
	M.party = src
	M.is_leader = is_leader
	M.arm_for_age(map ? map.ordinal_age : 0)
	if (kind == "trade")
		M.name = is_leader ? "[clan] trader" : "[clan] guard"
		M.desc = "A travelling trader and their guards, wary but willing to deal."
	else
		M.name = is_leader ? "[clan] chieftain" : "[clan] raider"
	M.real_name = M.name
	if (kind == "raid" && prob(NOMAD_RAID_CUFF_CHANCE))
		M.give_cuffs(map ? map.ordinal_age : 0)
	members += M
	last_health[M] = M.health
	if (is_leader)
		leader = M
	return M

/// Starts the visit: logs it, sets cooldowns and warns players of the approach.
/datum/nomad_raid/proc/begin()
	log_event("started by [started_by]: [members.len] [kind == "trade" ? "traders" : "raiders"] from the [edge] edge at [home.x],[home.y],[home.z] toward [target.x],[target.y],[target.z] ([target_ckeys.len ? jointext(target_ckeys, ", ") : "no named players"])")
	for (var/ckey in target_ckeys)
		nomad_raid_cooldowns[ckey] = world.realtime
	nomad_raid_save_cooldowns()
	var/warning = kind == "trade" ? "Caravan bells sound in the distance to the [edge]. Someone is coming." : "War horns sound in the distance to the [edge]. Someone is coming."
	for (var/mob/living/human/H in nomad_raid_defenders_near(target))
		to_chat(H, SPAN_DANGER(warning))
	if (sail_path)
		log_event("crossing by raft from [home.x],[home.y] to land at [landing.x],[landing.y]")
		launch_boats()
	spawn(0)
		run_loop()

/// Runs the visit's tick loop until it ends, skipping ticks during saves.
/datum/nomad_raid/proc/run_loop()
	while (state != "ended")
		if (!persistence_active_operation && !persistence_save_in_progress)
			try
				tick()
			catch (var/exception/E)
				log_event("stopped by an error: [E] [E.file]:[E.line]")
				remove_all("error")
		sleep(NOMAD_RAID_STEP)

/// Returns the list of living raiders in the visit.
/datum/nomad_raid/proc/alive_members()
	var/list/out = list()
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in members)
		if (!QDELETED(M) && M.stat != DEAD)
			out += M
	return out

// ---------------------------------------------------------------------------
// Orders to the NPCs.

/// Returns TRUE when L counts as a foe the nomads should fight.
/datum/nomad_raid/proc/foe_ok(mob/living/L)
	if (!istype(L) || L.stat != CONSCIOUS || (L in members) || istype(L, /mob/living/simple_animal/hostile/human/nomad_raider))
		return FALSE
	if (ishuman(L))
		return !nomad_raid_bound(L) // a bound prisoner is no longer fought
	// Animals only when they are already fighting a member.
	if (istype(L, /mob/living/simple_animal))
		var/mob/living/simple_animal/SA = L
		return SA.target_mob in members
	return FALSE

/// Sets whether the party is hostile and updates every member's behaviour.
/datum/nomad_raid/proc/set_hostile(on)
	hostile = on ? TRUE : FALSE
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive_members())
		M.behaviour = hostile ? "hostile" : "defends"
		if (!hostile)
			M.target_mob = null
			M.stance = HOSTILE_STANCE_IDLE

/// Orders raider M to move toward dest.
/datum/nomad_raid/proc/order_move(mob/living/simple_animal/hostile/human/nomad_raider/M, atom/dest)
	var/turf/T = get_turf(dest)
	if (!M || !T || M.stat != CONSCIOUS || T.z != M.z)
		return
	M.pathfind_target = T
	if (get_dist(M, T) > 1 && (!M.moving || M.target_obj != T))
		M.do_movement(T)

// The players a visit was aimed at may have moved on; the march follows the
// nearest of them who is still active on this level. Never sleeps.
/// Moves the visit's target to follow the players it is after, when they have moved away.
/datum/nomad_raid/proc/retarget()
	if (!target_ckeys.len || sail_path || !leader_ok() || world.time < next_retarget)
		return
	next_retarget = world.time + NOMAD_RAID_RETARGET
	var/turf/best = null
	for (var/client/C in clients)
		if (!(C.ckey in target_ckeys) || !nomad_raid_defender(C.mob))
			continue
		var/turf/at = get_turf(C.mob)
		if (at.z == target.z && (!best || get_dist(at, leader) < get_dist(best, leader)))
			best = at
	retarget_to(best)

// Moves the target to where the players are now, when they have left it.
/// Retargets the visit to now_at and plans a new route. Returns TRUE when it changed.
/datum/nomad_raid/proc/retarget_to(turf/now_at)
	if (!now_at || !target || now_at.z != target.z || get_dist(now_at, target) <= NOMAD_RAID_PARLEY_RANGE)
		return FALSE
	target = now_at
	plan_walk(get_turf(leader), target)
	event("retarget", "following [jointext(target_ckeys, ", ")] to [target.x],[target.y]")
	return TRUE

// Plans the walk from start to dest, or clears it (then members path straight there).
/// Plans a walking route from start to dest and clears the waypoints.
/datum/nomad_raid/proc/plan_walk(turf/start, turf/dest)
	walk_route = (start && dest && !sail_path) ? agent_route_search(start, dest, NOMAD_RAID_ROUTE_REACH, FALSE) : null
	waypoints = list()

// Walks M toward dest along walk_route, one short leg at a time. Off the
// route (after a fight, or with no route) it paths to dest directly.
/// Moves raider M toward dest along the planned route using waypoints.
/datum/nomad_raid/proc/route_move(mob/living/simple_animal/hostile/human/nomad_raider/M, turf/dest)
	var/turf/W = waypoints[M]
	if (!W || get_dist(M, W) <= 2 || get_dist(M, W) > NOMAD_RAID_ROUTE_LEG * 2)
		W = route_waypoint(M, dest)
		waypoints[M] = W
	order_move(M, W)

// The route turf one leg ahead of the route turf nearest M, or dest itself.
/// Returns the next waypoint along the route for M toward dest.
/datum/nomad_raid/proc/route_waypoint(mob/M, turf/dest)
	if (!islist(walk_route) || walk_route.len < 2 || !M)
		return dest
	var/turf/at = get_turf(M)
	var/nearest = 0
	var/nearest_dist = 0
	for (var/i = 1, i <= walk_route.len, i++)
		var/d = get_dist(at, walk_route[i])
		if (!nearest || d < nearest_dist)
			nearest = i
			nearest_dist = d
	if (nearest_dist > NOMAD_RAID_ROUTE_LEG)
		return dest
	var/i = nearest + NOMAD_RAID_ROUTE_LEG
	if (i >= walk_route.len)
		return dest
	return walk_route[i]

/// Stops raider M from moving or following a target.
/datum/nomad_raid/proc/order_halt(mob/living/simple_animal/hostile/human/nomad_raider/M)
	if (!M)
		return
	M.pathfind_target = null
	M.target_obj = null
	M.moving = FALSE

/// Orders every raider farther than reach from the leader to move to the leader.
/datum/nomad_raid/proc/follow_leader(list/alive, reach = 2)
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive)
		if (M == leader)
			continue
		if (get_dist(M, leader) > reach)
			order_move(M, leader)
		else
			order_halt(M)

// ---------------------------------------------------------------------------
// The controller pass.

/// Runs one visit tick: checks members, then runs the handler for the current state.
/datum/nomad_raid/proc/tick()
	var/hurt = FALSE
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in members.Copy())
		if (QDELETED(M))
			members -= M
			continue
		if (M.stat == DEAD)
			continue
		if (M.health < last_health[M])
			// A wolf bite is not the settlement's answer; people, thrown
			// things and anything unattributed still count.
			if (!M.lastattacker || ishuman(M.lastattacker) || !ismob(M.lastattacker))
				hurt = TRUE
			note_attacker(M)
		last_health[M] = M.health
	var/list/alive = alive_members()
	if (!alive.len)
		finish("every member fell")
		return
	if (world.time - started_at > (kind == "trade" ? NOMAD_TRADE_TOTAL_LIMIT : NOMAD_RAID_TOTAL_LIMIT))
		remove_all("time limit")
		return
	if (pending_cue && world.time >= pending_cue[3])
		var/list/C = pending_cue
		pending_cue = null
		say_now(C[1], C[2])
	var/decide = world.time >= next_decide
	if (decide)
		next_decide = world.time + NOMAD_RAID_DECIDE
	if (state != "leave" && (!leader_ok() || alive.len * 2 <= initial_size))
		if (leader_ok())
			cue("Fall back! Back to the wilds!")
		set_state("leave", leader_ok() ? "half the party is down" : "the leader is down")
		if (kind == "raid")
			for (var/mob/living/human/H in nomad_raid_defenders_near(target))
				accolade_meet_mob(H, "defender")
		set_hostile(FALSE)
	switch (state)
		if ("sail")
			tick_sail(alive)
		if ("march")
			tick_march(alive, hurt, decide)
		if ("parley")
			tick_parley(alive, hurt, decide)
		if ("trade")
			tick_trade(alive, hurt, decide)
		if ("assault")
			tick_assault(alive, decide)
		if ("loot")
			tick_loot(alive, decide)
		if ("leave")
			tick_leave(alive)

// Striking a party that had not drawn weapons costs reputation, once a visit.
/// Counts an attack on raider M by a player against that player's reputation, once.
/datum/nomad_raid/proc/note_attacker(mob/living/simple_animal/hostile/human/nomad_raider/M)
	var/mob/living/human/H = M.lastattacker
	if (hostile || !istype(H) || !H.ckey || (H.ckey in struck))
		return
	struck += H.ckey
	nomad_rep_record(H.ckey, "attack")
	event("reputation", "[H.ckey] struck first")

// Players who can plainly see the party coming: within NOMAD_RAID_SIGHTED_RANGE
// of the leader with a clear view of them. Standing at the target, anyone in
// parley range counts, so a settlement behind walls is still met.
/// Returns the defenders who can see the leader, from candidates or those nearby.
/datum/nomad_raid/proc/sighted_by(list/candidates = null)
	var/list/out = list()
	if (!leader_ok())
		return out
	if (!candidates)
		candidates = nomad_raid_defenders_near(get_turf(leader), NOMAD_RAID_PARLEY_RANGE)
	var/at_target = target && get_dist(leader, target) <= 3
	for (var/mob/living/human/H in candidates)
		if (at_target || (get_dist(H, leader) <= NOMAD_RAID_SIGHTED_RANGE && ai_check_los(H, leader)))
			out += H
	return out

// Raiders meeting a wanted player attack once that player can see them.
// Returns TRUE if they did.
/// Checks whether any seen defender is wanted and turns hostile if so. Returns TRUE when it did.
/datum/nomad_raid/proc/wanted_check(list/seen = null)
	if (kind != "raid" || !leader_ok())
		return FALSE
	if (!seen)
		seen = sighted_by()
	var/list/wanted = list()
	for (var/mob/living/human/W in seen)
		if (nomad_rep_score(W.ckey) <= NOMAD_REP_WANTED)
			wanted += W
	if (!wanted.len)
		return FALSE
	var/mob/living/human/H = wanted[1]
	focus = H
	cue("[H.real_name]! The clans know you. Kill them!", "points their weapon straight at [H.real_name].")
	start_assault("[H.ckey] is wanted by the clans")
	return TRUE

/// Starts an assault for reason, making the party hostile.
/datum/nomad_raid/proc/start_assault(reason)
	tribute_ignore = list()
	payment_ignore = list()
	set_state("assault", reason)
	set_hostile(TRUE)
	last_seen_foe = world.time

/// Handles one tick of the march state, assaulting when attacked or parleying on arrival.
/datum/nomad_raid/proc/tick_march(list/alive, hurt, decide)
	if (hurt)
		cue(kind == "trade" ? "Bandits! Guards, to me!" : "They strike first! Kill them!")
		start_assault("attacked on the march")
		return
	if (world.time - state_at > NOMAD_RAID_MARCH_LIMIT)
		set_state("leave", "the march took too long")
		return
	if (decide)
		// Walk on until someone can plainly see the party coming, so a raid
		// or caravan never stops (or strikes) out of the players' sight.
		var/list/near = sighted_by()
		if (wanted_check(near))
			return
		if (near.len)
			if (kind == "trade")
				begin_trade()
			else
				begin_parley()
			return
		retarget()
		if (get_dist(leader, target) <= 3 && !nomad_raid_defenders_near(target).len)
			set_state("leave", "nobody was home")
			return
	route_move(leader, target)
	follow_leader(alive)

// ---------------------------------------------------------------------------
// Raid: parley, assault, loot.

/// Starts a parley with the defenders, halting the party and noting loose items nearby.
/datum/nomad_raid/proc/begin_parley()
	set_state("parley", "defenders in sight")
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive_members())
		order_halt(M)
	warned_short = FALSE
	// Loose items already lying nearby are not tribute, even if the leader
	// shuffles next to them; each is remembered with the turf it lies on, so
	// one a defender picks up and lays at the leader's feet still counts.
	tribute_ignore = list()
	for (var/obj/item/I in range(NOMAD_RAID_PARLEY_RANGE, leader))
		tribute_ignore[I] = I.loc
	for (var/mob/living/human/H in nomad_raid_defenders_near(get_turf(leader), NOMAD_RAID_PARLEY_RANGE))
		if (nomad_rep_score(H.ckey) >= NOMAD_REP_FRIEND)
			tribute_demand = max(accept_floor(), round(tribute_demand / 2))
			cue("[H.real_name] is a friend of the [clan]. For their sake, half the usual tribute - lay it at my feet.", "nods at [H.real_name].")
			return
	// Speak to the nearest awake defender, so the demand is not aimed at
	// whoever happens to lie nearest the target.
	var/mob/living/human/who = null
	for (var/mob/living/human/H in nomad_raid_defenders_near(get_turf(leader), NOMAD_RAID_PARLEY_RANGE))
		if (!who || get_dist(leader, H) < get_dist(leader, who))
			who = H
	if (who)
		leader.set_dir(get_dir(leader, who))
	cue("[who ? "[who.real_name]! " : ""]We are the [clan]. Lay tribute at my feet - tools, metal, food - and we walk away. Refuse, and we take everything.", "points at [who ? who.real_name : "the defenders"], then at the ground at their own feet, and raises their weapon.")

/// Returns the total value of the tribute items lying near the leader.
/datum/nomad_raid/proc/tribute_value()
	var/total = 0
	tribute_items = list()
	for (var/obj/item/I in range(1, leader))
		if (tribute_ignore[I] == I.loc || storey_out_of_reach(leader, I))
			continue
		var/worth = nomad_raid_worth(I)
		if (worth)
			total += worth
			tribute_items += I
	return total

/// Accepts the tribute, improving reputation of the defenders and ending the demand.
/datum/nomad_raid/proc/accept_tribute(reason)
	outcome = "tribute paid"
	tribute_ignore = list()
	for (var/mob/living/human/H in nomad_raid_defenders_near(get_turf(leader), NOMAD_RAID_PARLEY_RANGE))
		nomad_rep_record(H.ckey, "tribute")
	cue("Wise. The [clan] remembers its friends.")
	set_state("loot", reason)

/// Handles one tick of the parley state, taking tribute or assaulting.
/datum/nomad_raid/proc/tick_parley(list/alive, hurt, decide)
	if (hurt)
		cue("So be it! Take them!")
		start_assault("attacked during parley")
		return
	follow_leader(alive)
	if (!decide)
		return
	if (wanted_check())
		return
	if (tribute_value() >= tribute_demand)
		accept_tribute("tribute paid")
		return
	var/elapsed = world.time - state_at
	if (!warned_short && elapsed > NOMAD_RAID_PARLEY_TIME - 30 SECONDS)
		warned_short = TRUE
		cue("Not enough. Your time runs short.", "counts on their fingers and glares.")
	if (elapsed > NOMAD_RAID_PARLEY_TIME)
		cue("Then we take it! Kill them!")
		start_assault("tribute refused")

/// Returns TRUE when any foe is near the raiders or the target.
/datum/nomad_raid/proc/foes_near()
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive_members())
		if (M.target_mob && foe_ok(M.target_mob))
			return TRUE
	for (var/mob/living/human/H in range(NOMAD_RAID_FIGHT_RANGE, target))
		if (foe_ok(H))
			return TRUE
	return FALSE

// Followers without a fight of their own move by the current tactic.
/// Handles one tick of the assault state, ending the fight when it runs long or no foes remain.
/datum/nomad_raid/proc/tick_assault(list/alive, decide)
	if (world.time - state_at > NOMAD_RAID_ASSAULT_LIMIT)
		end_fight("the fight ran long")
		return
	if (focus && (QDELETED(focus) || focus.stat != CONSCIOUS))
		focus = null
	if (!decide)
		return
	var/side = 1
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive)
		if (capture_step(M))
			continue
		if (M.target_mob && foe_ok(M.target_mob))
			if (ishuman(M.target_mob))
				quarry[M] = M.target_mob
			continue
		if (chase_step(M))
			continue
		switch (tactic)
			if ("hold")
				if (get_dist(M, leader) > 2)
					order_move(M, leader)
			if ("flank")
				// Swing wide on alternating sides of the target.
				var/d = turn(get_dir(home, target), side * 90)
				side = -side
				var/turf/T = nomad_raid_offset(target, d, 5)
				order_move(M, T ? T : target)
			else
				var/atom/dest = (focus && !M.npc_target_unreachable(focus)) ? focus : target
				if (dest && !M.npc_target_unreachable(dest))
					order_move(M, dest)
	if (foes_near() || quarry_left())
		last_seen_foe = world.time
	else if (world.time - last_seen_foe > NOMAD_RAID_QUIET_LIMIT)
		end_fight("no one left standing to fight")

/// Ends the fight for reason, moving on to leaving or looting.
/datum/nomad_raid/proc/end_fight(reason)
	if (kind == "trade")
		cue("Enough. We go, and we will not come back.")
		set_hostile(FALSE)
		set_state("leave", reason)
		return
	cue("Grab what you can carry!")
	set_state("loot", reason)

// The tribute if it was paid, else the best loose item or an unlocked crate near the target.
/// Picks an item for raider M to take as loot, or null.
/datum/nomad_raid/proc/pick_loot(mob/living/simple_animal/hostile/human/nomad_raider/M)
	var/list/claimed = list()
	for (var/mob/other in loot_target)
		claimed += loot_target[other]
	if (outcome == "tribute paid")
		for (var/obj/item/I in tribute_items)
			if (!QDELETED(I) && isturf(I.loc) && !(I in claimed) && I.w_class <= M.carry_space())
				return I
		return null
	var/atom/best
	var/best_worth = 0
	for (var/obj/item/I in range(NOMAD_RAID_LOOT_RANGE, target))
		if ((I in claimed) || storey_out_of_reach(M, I))
			continue
		if (I.w_class > M.carry_space())
			continue
		var/worth = nomad_raid_worth(I) * 10 - get_dist(M, I)
		if (worth > best_worth)
			best = I
			best_worth = worth
	if (best)
		return best
	for (var/obj/structure/closet/C in range(NOMAD_RAID_LOOT_RANGE, target))
		if (!C.opened && !C.locked && !C.welded && !(C in claimed) && !storey_out_of_reach(M, C))
			return C
	return null

/// Handles one tick of the loot state, with raiders taking items.
/datum/nomad_raid/proc/tick_loot(list/alive, decide)
	if (world.time - state_at > NOMAD_RAID_LOOT_LIMIT)
		set_hostile(FALSE)
		set_state("leave", "looting ran long")
		return
	if (!decide)
		return
	if (outcome == "tribute paid")
		set_hostile(FALSE)
	var/working = FALSE
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive)
		if (captives[M] && capture_step(M))
			working = TRUE // finish stripping a prisoner before looting
			continue
		if (M in done_looting)
			continue
		if (M.target_mob && foe_ok(M.target_mob))
			working = TRUE
			continue
		var/atom/goal = loot_target[M]
		if (!goal || QDELETED(goal) || (istype(goal, /obj/item) && !isturf(goal.loc)))
			goal = pick_loot(M)
			loot_target[M] = goal
			if (!goal)
				done_looting += M
				continue
		working = TRUE
		if (get_dist(M, goal) > 1)
			order_move(M, goal)
			continue
		if (istype(goal, /obj/structure/closet))
			var/obj/structure/closet/C = goal
			C.open()
		else if (M.take_item(goal))
			stolen++
		loot_target[M] = null
	if (!working)
		if (outcome != "tribute paid")
			cue("We have what we came for.")
		set_hostile(FALSE)
		set_state("leave", "looting done")

/// Handles one tick of the leave state, sending raiders to the edge to depart.
/datum/nomad_raid/proc/tick_leave(list/alive)
	if (world.time - state_at > NOMAD_RAID_LEAVE_LIMIT)
		remove_all("the walk home ran long")
		return
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in alive)
		var/turf/at = get_turf(M)
		if ((get_dist(at, home) <= 3 || get_dist(at, target) > 40) && !ecology_visible_to_players(at, NOMAD_RAID_VIEW_MARGIN))
			escape(M)
			continue
		if (leave_by_boat(M))
			continue
		if (!M.target_mob)
			if (!leave_planned)
				plan_walk(get_turf(M), home)
				leave_planned = TRUE
			route_move(M, home)
	sail_step()
	if (!alive_members().len)
		finish(outcome ? outcome : "the party left")

// Leaves the map with what it carries.
/// Removes raider M, who has escaped, counting the items it carried.
/datum/nomad_raid/proc/escape(mob/living/simple_animal/hostile/human/nomad_raider/M)
	escaped++
	for (var/obj/item/I in M.carried)
		if (!QDELETED(I) && I.loc == M)
			escaped_items++
			qdel(I)
	M.carried.Cut()
	members -= M
	waypoints -= M
	captives -= M
	quarry -= M
	qdel(M)

// A fallen member drops everything it carried.
/// Records that raider M fell, dropping what it carried and any cuffs.
/datum/nomad_raid/proc/member_fell(mob/living/simple_animal/hostile/human/nomad_raider/M)
	fallen++
	M.drop_carried()
	M.lose_cuffs()
	captives -= M
	quarry -= M
	// Killing traders or their guards is remembered; killing raiders is not.
	var/mob/living/human/H = M.lastattacker
	if (kind == "trade" && istype(H) && H.ckey)
		nomad_rep_record(H.ckey, "kill")
		event("reputation", "[H.ckey] killed [M.name]")
	event("fell", "[M.name] fell")

// Ends with everyone gone: survivors drop what they carry, so nothing is lost.
/// Removes all raiders, dropping what they carry, and ends the visit for reason.
/datum/nomad_raid/proc/remove_all(reason)
	pack_up()
	for (var/mob/living/simple_animal/hostile/human/nomad_raider/M in members.Copy())
		if (!QDELETED(M))
			M.drop_carried()
			M.party = null
			qdel(M)
	members.Cut()
	finish(reason)

/// Orders the party to give up and go home for reason.
/datum/nomad_raid/proc/send_home(reason)
	if (state == "ended")
		return
	cue("Enough. We go.")
	pack_up()
	set_hostile(FALSE)
	set_state("leave", reason)

/// Ends the visit, clears boats and logs the outcome for reason.
/datum/nomad_raid/proc/finish(reason)
	if (state == "ended")
		return
	state = "ended"
	clear_boats()
	log_event("ended - [reason]. [escaped] of [initial_size] left the map with [escaped_items] items; [fallen] fell; [stolen] items taken; [sold] goods sold.")
	if (nomad_raid == src)
		nomad_raid = null

/// Returns a one-line status of the visit for admins.
/datum/nomad_raid/proc/status_text()
	var/list/alive = alive_members()
	var/extra = kind == "trade" ? ", [goods.len] goods on the stall, [sold] sold" : ", tribute demand [tribute_demand], [stolen] items taken"
	return "[clan] [kind]: [state] for [round((world.time - state_at) / 10)] s, [alive.len] of [initial_size] standing[extra], target [target.x],[target.y],[target.z][voice_active() ? ", coordinator attached" : ""]."

// Starts a visit on a turf. Returns null on success, else why not.
/// Starts a nomad visit at target for the listed ckeys, returning an error text or null on success.
/proc/start_nomad_raid(turf/target, list/ckeys, size, by, kind = "raid", wants = null)
	if (nomad_raid)
		return "a visit is already running"
	if (!target)
		return "no target"
	if (persistence_active_operation || persistence_save_in_progress)
		return "a world save is running"
	nomad_raid_load_cooldowns()
	var/datum/nomad_raid/R = new
	var/error = R.setup(target, ckeys, size, by, kind)
	if (error)
		R.remove_all("could not start: [error]")
		qdel(R)
		return error
	R.wants = wants
	nomad_raid = R
	R.begin()
	return null
