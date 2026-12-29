/mob/var/velocity = 0
/mob/var/velocity_lastdir = -1 // turning makes you lose TRUE or 2 velocity
/mob/var/run_delay_maximum = 1.9

/mob/var/ghost_velocity = 0
/// Returns the movement delay for this mob based on its ghost velocity setting.
/mob/proc/movement_delay()
	switch (ghost_velocity)
		if (0)
			return 0.7
		if (1)
			return 0.5
		if (2)
			return 0.3
	return 0.3 // failsafe for instant movement bullshit

/// Returns the delay between running steps, shorter as the mob builds up velocity.
/mob/proc/get_run_delay()
	switch (velocity)
		if (0 to 3)
			. = run_delay_maximum
		if (4 to 7)
			. = run_delay_maximum/1.03 // 3% faster
		if (8 to 11)
			. = run_delay_maximum/1.06 // 6% faster
		if (12 to INFINITY)
			. = run_delay_maximum/1.09 // 9% faster
	return .

/// Returns the delay between walking steps.
/mob/proc/get_walk_delay()
	return get_run_delay() * 1.5

/// Returns the delay between sneaking steps.
/mob/proc/get_stealth_delay()
	return get_run_delay() * 3

/// Returns the delay between steps while crawling prone.
/mob/proc/get_prone_delay()
	return get_run_delay() * 7

// On-foot encumbrance. This is a reference for slowdown bands, not a
// limit on what can be picked up. Keep the old weak/average thresholds;
// training above average now raises the thresholds twice as quickly.
/// Returns the carried weight reference used for slowdown, scaled from a strength value.
/proc/movement_carry_reference(strength)
	if (strength > 1)
		return 59 * strength
	return (((strength - 1) / 2) + 1) * 59

/// Returns the movement slowdown for carrying weight against reference. A heavy load always slows.
/proc/movement_carry_slowdown(weight, reference, heavy)
	if (weight == 0 && !heavy)
		return 0
	if ((weight > reference * 0.25 || heavy) && weight <= reference * 0.50)
		return 0.33
	if (weight > reference * 0.50 && weight <= reference * 0.65)
		return 0.44
	if (weight > reference * 0.65 && weight <= reference * 0.75)
		return 0.55
	if (weight > reference * 0.75 && weight <= reference * 0.85)
		return 0.66
	if (weight > reference * 0.85 && weight <= reference * 0.90)
		return 0.77
	if (weight > reference * 0.90 && weight <= reference * 0.95)
		return 0.88
	if (weight > reference * 0.95)
		return 0.99
	return 0

/// Returns the total movement slowdown from the weight of what this human carries. Fills report with details when given.
/mob/living/human/proc/carried_movement_slowdown(list/report = null)
	var/weight = 0
	var/reference = movement_carry_reference(getStatCoeff("strength")) * divine_carry_m() // divine_domains.dm
	var/heavy = FALSE
	for (var/obj/item/I in contents)
		if (I.heavy)
			heavy = TRUE
		weight += I.get_weight()
		if (istype(I, /obj/item/weapon/storage))
			for (var/obj/item/II in I.contents)
				weight += II.get_weight()
	if (report)
		report["weight"] = weight
		report["comfort"] = reference * 0.25
		report["heavy"] = heavy
	return movement_carry_slowdown(weight, reference, heavy)

/mob/living/human/var/last_run_delay = -1
/mob/living/human/var/next_calculate_run_delay = -1
/mob/living/human/get_run_delay()
	. = ..()
	if (last_run_delay != -1 && world.time < next_calculate_run_delay)
		return last_run_delay
	. *= 1 + carried_movement_slowdown()
	. *= leader_order_move_mult()
	last_run_delay = .
	next_calculate_run_delay = world.time + 5

/mob/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)

	if (air_group || (height==0)) return TRUE

	if (ismob(mover))
		var/mob/moving_mob = mover
		// On different storeys of a loft (loft_storeys.dm): no collision.
		if ((moving_mob.loft_floor || loft_floor) && storey_of(moving_mob) != storey_of(src))
			return TRUE
		if ((other_mobs && moving_mob.other_mobs))
			return TRUE
		return (!mover.density || !density || lying || prone)
	else
		return (!mover.density || !density || lying || prone)

/// Delays this mob's client from moving again until timeout ticks from now.
/mob/proc/setMoveCooldown(var/timeout)
	if (client)
		client.move_delay = max(world.time + timeout, client.move_delay)

/client/North()
	..()

/client/South()
	..()

/client/West()
	..()

/client/East()
	..()

/// Returns input turned to match the client's view orientation, in the given direction of rotation.
/client/proc/client_dir(input, direction=-1)
	return turn(input, direction*dir2angle(dir))

/client/Northeast()
	diagonal_action(NORTHEAST)
/client/Northwest()
	diagonal_action(NORTHWEST)
/client/Southeast()
	diagonal_action(SOUTHEAST)
/client/Southwest()
	diagonal_action(SOUTHWEST)

/// Handles a diagonal key press by swapping hands, using the held item, toggling throw mode or dropping the item.
/client/proc/diagonal_action(direction)
	agent_human_input()
	if (istype(mob?.loc, /obj/structure/descent_craft)) // landing_party/descent_stations.dm
		var/obj/structure/descent_craft/lander = mob.loc
		if (lander.corner_key(mob, direction))
			return
	switch(client_dir(direction, TRUE))
		if (NORTHEAST)
			swap_hand()
			return
		if (SOUTHEAST)
			attack_self()
			return
		if (SOUTHWEST)
			if (ishuman(usr))
				var/mob/living/human/C = usr
				C.toggle_throw_mode()
			else
				to_chat(usr, SPAN_RED("This mob type cannot throw items."))
			return
		if (NORTHWEST)
			if (ishuman(usr))
				var/mob/living/human/C = usr
				if (!C.get_active_hand())
					to_chat(usr, SPAN_RED("You have nothing to drop in your hand."))
					return
				drop_item()
			else
				to_chat(usr, SPAN_RED("This mob type cannot drop items."))
			return

///This gets called when you press the delete button.
/client/verb/delete_key_pressed()
	set hidden = TRUE
	agent_human_input()
	if (!usr.pulling)
		to_chat(usr, SPAN_NOTICE("You are not pulling anything."))
		return
	usr.stop_pulling()

/// Hidden verb that swaps the active hand of a human.
/client/verb/swap_hand()
	set hidden = TRUE
	agent_human_input()
	if (istype(mob, /mob/living/human))
		mob:swap_hand()
	return



/// Hidden verb that uses the held item in hand.
/client/verb/attack_self()
	set hidden = TRUE
	agent_human_input()
	if (mob && isliving(mob) && !travel_hold_input(mob))
		var/mob/living/L = mob
		L.mode()
	return


/// Hidden verb that toggles throw mode for a conscious human.
/client/verb/toggle_throw_mode()
	set hidden = TRUE
	agent_human_input()
	if (!istype(mob, /mob/living/human) || travel_hold_input(mob))
		return
	if (!mob.stat && isturf(mob.loc) && !mob.restrained())
		mob:toggle_throw_mode()
	else
		return


/// Hidden verb that drops the item in the active hand.
/client/verb/drop_item()
	set hidden = TRUE
	agent_human_input()
	if (mob.stat == CONSCIOUS && isturf(mob.loc) && !travel_hold_input(mob))
		var/obj/item/held = mob.get_active_hand()
		if (held && held.player_drop_refused(mob))
			return
		return mob.drop_item()
	return


/client/Center()
	agent_human_input()
	return

///This proc should never be overridden elsewhere at /atom/movable to keep directions sane.
/atom/movable/Move(newloc, direct)
	if (!persistence_movement_allowed(src, newloc))
		return FALSE
	var/list/los_move_contexts = null
	#if CIV13_ROOT_TREE_PRESENTATION
	los_move_contexts = los_invalidate_movement(src)
	#endif
	var/datum/subtile_pull_pair/paired_move = subtile_pull_ownership.owners[src]
	if (paired_move)
		var/datum/subtile_pull_capability/P = paired_move.issued
		if (!P || !P.consume(src, newloc, direct, P.after["sx"], P.after["sy"]))
			return FALSE
		var/atom/previous_location = loc
		var/previous_direction = dir
		. = ..(newloc, direct, P.after["sx"], P.after["sy"])
		if (!src || isDeleted(src))
			return .
		if (direct != previous_direction)
			dir = previous_direction
			set_dir(direct)
		l_move_time = world.time
		if (previous_location != loc && previous_location && previous_location.z == z)
			last_move = get_dir(previous_location, loc)
		los_refresh_moved_viewer(src, FALSE, los_move_contexts)
		return .
	if (istype(src, /mob/living/simple_animal))
		var/mob/living/simple_animal/npc = src
		if (npc.npc_subtile_pulse)
			var/datum/npc_subtile_pulse/P = npc.npc_subtile_take_pulse(newloc, direct)
			if (!P)
				return FALSE
			var/atom/old_location = loc
			var/old_direction = dir
			var/datum/npc_subtile_large_frame/large_frame
			if (npc.npc_subtile_large_exit_enabled)
				large_frame = npc.npc_subtile_begin_large_frame(P)
				if (!large_frame)
					return FALSE
				try
					. = ..(newloc, direct, P.sx, P.sy)
				catch (var/exception/large_move_error)
					large_frame.close()
					throw large_move_error
				var/large_frame_faulted = large_frame.faulted
				var/exception/large_frame_fault = large_frame.fault
				large_frame.close()
				if (large_frame_faulted)
					throw large_frame_fault
			else
				. = ..(newloc, direct, P.sx, P.sy)
			P.engine_return = .
			if (!npc || isDeleted(npc))
				return .
			if (direct != old_direction)
				dir = old_direction
				set_dir(direct)
			l_move_time = world.time
			if (old_location != loc && old_location && old_location.z == z)
				last_move = get_dir(old_location, loc)
			los_refresh_moved_viewer(src, FALSE, los_move_contexts)
			return .
		// A pulled animal stays draggable: the rope's pixel slide claims the
		// offset after every move, so refusing owned offsets froze it after
		// one pulse and the hold broke.
		if (npc.npc_subtile_offset_owned && (step_x || step_y) && !npc.pulledby)
			return FALSE
	var/atom/ride_from = loc // Where a rider stood before this move (hoof dust).
	var/datum/human_subtile_pulse/subtile_pulse
	var/mob/living/human/subtile_actor
	var/subtile_realign = FALSE
	if (ishuman(src))
		subtile_actor = src
		if (subtile_actor.human_subtile_pulse)
			subtile_pulse = subtile_actor.human_subtile_take_pulse(newloc, direct)
			if (!subtile_pulse)
				return FALSE
		else if (subtile_actor.human_subtile_offset_owned && (step_x || step_y))
			// Only a body that can still walk keeps its owned offset. A downed,
			// dead, clientless or pulled body must stay draggable: the plain
			// Move below lands it on a tile under native collision.
			if (subtile_actor.client && !subtile_actor.stat && !subtile_actor.lying && !subtile_actor.pulledby)
				return FALSE
			subtile_realign = TRUE
	if (!subtile_pulse && (direct & (direct - 1)))
		// Split into two straight steps. It returned nothing here, so step() read
		// every diagonal as blocked and pathing took a side step and back in the
		// same tick (a raptor drawn half a tile off, all modes video).
		var/atom/diagonal_from = loc
		if (direct & TRUE)
			if (direct & 4)
				if (step(src, NORTH))
					step(src, EAST)
				else
					if (step(src, EAST))
						step(src, NORTH)
			else
				if (direct & 8)
					if (step(src, NORTH))
						step(src, WEST)
					else
						if (step(src, WEST))
							step(src, NORTH)
		else
			if (direct & 2)
				if (direct & 4)
					if (step(src, SOUTH))
						step(src, EAST)
					else
						if (step(src, EAST))
							step(src, SOUTH)
				else
					if (direct & 8)
						if (step(src, SOUTH))
							step(src, WEST)
						else
							if (step(src, WEST))
								step(src, SOUTH)
		. = loc != diagonal_from
	else
		var/atom/A = loc
		var/from_step_x = step_x
		var/from_step_y = step_y

		var/olddir = dir //we can't override this without sacrificing the rest of movable/New()
		if (subtile_pulse)
			. = ..(newloc, direct, subtile_pulse.sx, subtile_pulse.sy)
			subtile_pulse.engine_return = .
			if (!subtile_actor || isDeleted(subtile_actor))
				return .
			// Stand on the tile under the body's centre (a load restore checks
			// the exact native placement first and files it afterwards).
			if (!subtile_pulse.restoring)
				subtile_actor.human_subtile_anchor()
			if (!subtile_pulse.restoring && subtile_actor.human_subtile_transaction)
				var/dx = (x - subtile_pulse.before["x"]) * 32 + step_x - subtile_pulse.before["sx"]
				var/dy = (y - subtile_pulse.before["y"]) * 32 + step_y - subtile_pulse.before["sy"]
				subtile_actor.human_subtile_transaction.total_distance += abs(dx) + abs(dy)
				if (dx || dy)
					subtile_actor.human_subtile_offset_owned = TRUE
		else
			var/mob/living/simple_animal/wide = src
			if (istype(wide) && !isnull(wide.wide_bound_left) && (args.len < 3 || isnull(args[3])))
				// Keeps the offset its bounds need (wide_bodies.dm).
				wide.wide_body_stand()
				. = ..(newloc, direct, step_x, step_y)
			else
				. = ..()
			// A pulled body slid by the rope stands on its centre tile too.
			if (subtile_actor && !isDeleted(subtile_actor))
				subtile_actor.human_subtile_anchor()
			// Animals draw their whole-tile steps as slides (smooth_draw.dm).
			else if (istype(src, /mob/living/simple_animal))
				var/mob/living/simple_animal/stepper = src
				stepper.npc_tile_step_moved(A, from_step_x, from_step_y)
		if (direct != olddir)
			dir = olddir
			set_dir(direct)
		l_move_time = world.time
		if ((A != loc && A && A.z == z))
			last_move = get_dir(A, loc)
	if (subtile_realign && subtile_actor && !isDeleted(subtile_actor) && !step_x && !step_y)
		subtile_actor.human_subtile_offset_owned = FALSE
	if (istype(src, /mob/living/human))
		var/mob/living/human/H = src
		if (H.riding == TRUE && !isnull(H.riding_mob))
			if (H.pulling)
				H.stop_pulling()
			if (!H.human_subtile_mount_follow())
				H.riding_mob.forceMove(H.loc)
			H.riding_mob.dir = H.dir
			if (ride_from != H.loc && isturf(ride_from))
				hoof_dust(H.riding_mob, ride_from)
				H.ride_charge_step(ride_from)
	los_refresh_moved_viewer(src, FALSE, los_move_contexts)
	return

/// Moves the object this mob is remote controlling one step in direct.
/client/proc/Move_object(direct)
	if (mob && mob.control_object)
		if (mob.control_object.density)
			step(mob.control_object,direct)
			if (!mob.control_object)	return
			mob.control_object.dir = direct
		else
			mob.control_object.forceMove(get_step(mob.control_object,direct))
	return


/mob/var/next_snow_message = -1
/mob/var/next_mud_message = -1
/mob/var/next_stamina_message = -1
/mob/var/next_gracewall_message = -1
/mob/var/next_cannotmove_message = -1
/mob/var/list/next_change_dir = null

/// Reuse the legacy movement cleanup before smooth admission can reject a
/// stale grab at an owned offset. Never remove a live or in-progress grab.
/mob/proc/prune_destroyed_grab_list()
	if (!grab_list || !grab_list.len)
		return
	for (var/datum/D in grab_list.Copy())
		if (D.gcDestroyed)
			grab_list -= D

/client/Move(n, direct, ordinal = FALSE, fine_step = FALSE, human_input = TRUE)
	if (human_input)
		agent_human_input()
	// One-shot: only the movementMachine's held-key continuation sets this.
	var/subtile_chain_time = human_subtile_chain_time
	human_subtile_chain_time = null

	// This mob's level is being saved (restart_transaction.dm).
	if ((persistence_frozen_levels.len || persistence_handover_arrivals) && persistence_input_frozen(src))
		return
	// Leaving for another land (travel_hold.dm).
	if (travel_hold_input(mob))
		return
	// Nobody boards a ship or craft whose crew are leaving (travel_hold.dm).
	if (travel_holds && mob && travel_hold_bars_step(mob, get_step(mob, direct)))
		return

	// these checks occur once in the movement process, but they currently have to be rewritten here due to initial movements
	if (!canmove)
		return

	if (moving)
		return

	if (world.time < move_delay)
		return

	if (!mob)
		return // Moved here to avoid nullrefs below
	// A player still in a dead body leaves it as a spirit on the first key.
	// This comes before the crawl, posture and smooth-movement checks below:
	// a dead body lies down, so they refused every key and the player stayed
	// stuck on the body's tile.
	if (isliving(mob) && mob.stat == DEAD)
		mob.ghostize()
		return
	// Inside a personal submersible the keys steer it (naval/personal_submersible.dm).
	if (istype(mob.loc, /obj/structure/submersible))
		var/obj/structure/submersible/sub = mob.loc
		move_delay = world.time + 1
		sub.relaymove(mob, direct)
		return
	// In a lander on its way down the keys that are held lean it (landing_party/descent.dm).
	if (istype(mob.loc, /obj/structure/descent_craft))
		return
	// Crawling in an air duct, the keys crawl along it (hvac_ducts.dm).
	if (istype(mob.loc, /obj/structure/hvac_duct))
		var/obj/structure/hvac_duct/duct = mob.loc
		move_delay = world.time + 1
		duct.relaymove(mob, direct)
		return
	// A wizard without a body drifts through walls (station_wizard/wizard_effects.dm).
	if (istype(mob.loc, /obj/structure/wizard_jaunt))
		var/obj/structure/wizard_jaunt/jaunt = mob.loc
		move_delay = world.time + 1
		jaunt.relaymove(mob, direct)
		return
	// A body left between whole pixels would refuse every input; snap it back.
	if (ishuman(mob))
		var/mob/living/human/fraction_actor = mob
		fraction_actor.human_subtile_snap_fraction()
	// Plain held keys slide freely when this body can; otherwise they take the
	// ordinary tile path (pulling, driving, confusion, trench edges, legacy mode).
	if (fine_step == FINE_STEP_FREE)
		fine_step = FALSE
		if (ishuman(mob))
			var/mob/living/human/free_actor = mob
			// Confusion staggers the slide instead of forcing a tile step.
			if (free_actor.confused && prob(40))
				direct = pick(cardinal)
				n = get_step(free_actor, direct)
				ordinal = FALSE
			free_actor.human_subtile_initialize_default(direct)
			if (free_actor.human_subtile_fine_ready(direct) && (free_actor.human_subtile_climb_ready() || !free_actor.human_subtile_trench_near(direct)))
				fine_step = FINE_STEP_HELD
	if (ishuman(mob))
		var/mob/living/human/subtile_input_actor = mob
		subtile_input_actor.prune_destroyed_grab_list()
		// A paid crawl retains admission even after early collision/posture exit.
		if (subtile_input_actor.human_subtile_transaction && subtile_input_actor.human_subtile_transaction.paid_posture)
			return FALSE
		if (fine_step)
			subtile_input_actor.human_subtile_initialize_default(direct)
			if (!subtile_input_actor.human_subtile_fine_ready(direct))
				return FALSE
		subtile_input_actor.human_subtile_prepare_ui_movement()
		if (!subtile_input_actor.human_subtile_input_supported(direct))
			human_subtile_release_visuals()
			return FALSE
		if (!subtile_input_actor.human_subtile_eligible(direct) && !subtile_input_actor.human_subtile_pull_ready(direct))
			human_subtile_release_visuals()
	else
		human_subtile_release_visuals()
		if (fine_step)
			return FALSE

	if (!mob.next_change_dir)
		mob.next_change_dir = list(
			num2text(NORTH) = -1,
			num2text(SOUTH) = -1,
			num2text(EAST) = -1,
			num2text(WEST) = -1,
			num2text(NORTHEAST) = -1,
			num2text(SOUTHEAST) = -1,
			num2text(NORTHWEST) = -1,
			num2text(SOUTHWEST) = -1)

	if (direct != mob.dir && world.time < mob.next_change_dir[num2text(direct)])
		return

	// relocate or gib chucklefucks who somehow cross the wall
	if (map && map.check_caribbean_block(mob, mob.loc))
		if (!map.special_relocate(mob))
			if (job_master)
				job_master.relocate(mob)
		return

	for (var/obj/structure/noose/N in storey_contents(get_turf(mob), mob))
		if (N.hanging == mob)
			return

	// Hanging from an edge: climb up toward it or let go (gap_jump.dm).
	if (ishuman(mob))
		var/mob/living/human/hanger = mob
		if (hanger.edge_hang_from)
			move_delay = world.time + 5
			hanger.edge_hang_move(direct)
			return

	// Up on a loft storey: walk across it or down its stairs (loft_storeys.dm).
	if (mob.loft_floor && ishuman(mob))
		var/mob/living/human/loft_walker = mob
		var/loft_delay = loft_walker.loft_step_delay(FALSE, direct)
		move_delay = world.time + loft_delay
		loft_walker.loft_step(direct, loft_delay)
		return

	// Aboard an aircraft or airship in the sky: walk across its frames or deck
	// (aircraft_surface_flight.dm). A pedal airship's rider steers it instead.
	if (mob.aloft_in && ishuman(mob) && !istype(mob.aloft_in, /obj/structure/vehicle/bicycle/airship) && aloft_aboard(mob))
		var/mob/living/human/aloft_walker = mob
		move_delay = world.time + mob.movement_delay()
		aloft_walker.aloft_step(direct)
		return

	// On top of a vehicle: walk across its roof or jump off (vehicle_decks.dm).
	if (mob.vehicle_deck && ishuman(mob))
		var/mob/living/human/deck_rider = mob
		if (deck_rider.vehicle_deck_busy)
			return
		move_delay = world.time + mob.movement_delay()
		deck_rider.vehicle_deck_step(direct)
		return

	// Up a tree: a movement key climbs down (tree_climbing.dm).
	if (mob.climbed_tree && ishuman(mob))
		var/mob/living/human/tree_climber = mob
		// While looking into the distance the keys turn the view instead.
		if (tree_climber.looking)
			tree_climber.tree_look_turn(direct)
			return
		tree_climber.start_climb_down()
		return

	if (mob.prone && istype(n, /turf))
		var/turf/floor/F = n
		if (F.Adjacent(mob))
			mob.proning(F)
			return

	if (mob.lying && istype(n, /turf))
		var/turf/floor/F = n
		if (F.Adjacent(mob))
			mob.scramble(F)
			return

	var/mob_is_observer = istype(mob, /mob/observer)
	var/mob_is_living = istype(mob, /mob/living)
	var/mob_is_human = istype(mob, /mob/living/human)
	var/mob_loc = mob.loc
	var/mob/input_actor = mob
	var/subtile_deadline = null
	var/distance_fraction = (fine_step == FINE_STEP_NUDGE) ? (2 / 32) : 1


	// prevent passing the invisible wall: now supports diagonals :agony:
	var/list/dirs = list()

	switch (direct)
		if (NORTHEAST)
			dirs += NORTH
			dirs += EAST
		if (NORTHWEST)
			dirs += NORTH
			dirs += WEST
		if (SOUTHEAST)
			dirs += SOUTH
			dirs += EAST
		if (SOUTHWEST)
			dirs += SOUTH
			dirs += WEST
		else
			dirs += direct

	for (var/refdir in dirs)
		var/turf/ref = get_step(mob, refdir)

		if (ref && map && map.check_caribbean_block(mob, ref))
			mob.dir = direct
			if (world.time >= mob.next_gracewall_message)
				to_chat(mob, SPAN_WARNING("You cannot pass the invisible wall until the <b>Grace Period</b> has ended."))
				mob.next_gracewall_message = world.time + 10
			return FALSE

	var/turf/t1 = n

	if (mob_is_observer && t1 && storey_locate(/obj/noghost, t1, mob))
		if (!mob.client.holder || !check_rights(R_MOD, user = mob))
			mob.dir = direct
			return

	if (mob_is_human)
		var/mob/living/human/H = mob
		if (H.crouching)
			return

	if (mob_is_observer)
		var/turf/t = get_step(mob, direct)
		if (!t)
			return

	if (mob.control_object)	Move_object(direct)

	if (mob.incorporeal_move && mob_is_observer)
		if (mob.velocity_lastdir == direct && mob.lastMovedRecently(5))
			mob.ghost_velocity = min(mob.ghost_velocity+1, 2)
		else
			mob.ghost_velocity = 0
		mob.velocity_lastdir = direct
		mob.last_movement = world.time
		move_delay = world.time + mob.movement_delay()
		Process_Incorpmove(direct)
		return

/*	// handle possible Eye movement
	if (mob.eyeobj)
		return mob.EyeMove(n,direct)
*/
	if (mob.transforming)	return//This is sota the goto stop mobs from moving var

	if (mob_is_living)
		var/mob/living/L = mob
		if (L.incorporeal_move)//Move though walls
			if (mob.velocity_lastdir == direct && mob.lastMovedRecently(5))
				mob.ghost_velocity = min(mob.ghost_velocity+1, 2)
			else
				mob.ghost_velocity = 0
			mob.last_movement = world.time
			move_delay = world.time + mob.movement_delay()
			Process_Incorpmove(direct)
			return

	if (Process_Grab())	return

	// Lying in a bathtub, a direction climbs out that way (bathtubs.dm).
	if (istype(mob.buckled, /obj/structure/shower/bathtub))
		move_delay = world.time + 5
		return mob.buckled.relaymove(mob, direct)

	// In a tread wheel or on a treadmill, the facing key strides in place and
	// any other steps off (training_course.dm).
	if (istype(mob.buckled, /obj/structure/treadwheel))
		move_delay = world.time + mob.movement_delay()
		return mob.buckled.relaymove(mob, direct)

	// Clamped to a module pod's hull, the keys fly it (orbit_pods.dm).
	if (istype(mob.buckled, /obj/structure/orbit_pod))
		move_delay = world.time + 2
		return mob.buckled.relaymove(mob, direct)

	if (!mob.canmove)
		return

	if (mob_is_living)
		for (var/obj/structure/window_frame/W in storey_contents(mob.loc, mob))
			mob.visible_message(SPAN_WARNING("[mob] starts climbing through the window frame."), SPAN_WARNING("You start climbing through the window frame."))
			mob.canmove = FALSE
			var/oloc = mob.loc
			sleep(rand(8,12))
			mob.canmove = TRUE
			if (mob.lying || mob.stat == DEAD || mob.stat == UNCONSCIOUS || mob.loc != oloc)
				return
			mob.visible_message(SPAN_WARNING("[mob] climbs through the window frame."), SPAN_WARNING("You climb through the window frame."))
			W.cut_climber(mob)
			break

	// we can probably move now, so update our eye for ladders
	if (mob_is_human)
		var/mob/living/human/H = mob
		H.update_laddervision(null)
		H.stop_looking_up()

	if (!mob.lastarea)
		mob.lastarea = get_area(mob_loc)


	else if (isturf(mob_loc))
		if (mob.restrained()) //Why being pulled while cuffed prevents you from moving
			for (var/mob/M in range(mob, 1))
				if (M.pulling == mob)
					if (!M.restrained() && M.stat == 0 && M.canmove && mob.Adjacent(M))
						if (world.time >= mob.next_cannotmove_message)
							to_chat(src, SPAN_NOTICE("You're restrained! You can't move!"))
							mob.next_cannotmove_message = world.time + 10
						return FALSE
					else
						M.stop_pulling()

		if (mob.pinned.len)
			if (world.time >= mob.next_cannotmove_message)
				to_chat(src, SPAN_NOTICE("You're pinned to a wall by [mob.pinned[1]]!"))
				mob.next_cannotmove_message = world.time + 10
			return FALSE

		// A firm grip on your hand keeps you beside whoever holds it (grab_hand_hold.dm).
		var/mob/firm_holder = mob.hand_hold_leash_blocks(n)
		if (firm_holder)
			if (world.time >= mob.next_cannotmove_message)
				to_chat(src, SPAN_WARNING("[firm_holder] has a firm grip on your hand! Resist to pull free."))
				mob.next_cannotmove_message = world.time + 10
			return FALSE

		move_delay = world.time + mob.movement_delay()//set move delay


		var/turf/floor/F = mob_loc
		var/F_is_valid_floor = istype(F)
		var/standing_on_snow = 0

		var/mob/living/human/H = mob
		if (F && ishuman(H) && F_is_valid_floor && isnull(H.riding_mob))

			var/area/F_area = get_area(F)
			var/snow = !(locate(/obj/covers) in F)
			// Puddles, a flooded deck or river floodwater (flood_effects.dm).
			standing_on_snow = standing_water_delay(F)
			standing_on_snow *= footwear_terrain_mult(H, "wade")
			var/soil_moisture = F.may_become_muddy ? weather_soil_moisture_at(F) : 0
			var/w_class = WEATHER_NONE
			var/w_look = ""
			if (F.may_become_muddy || F.muddy)
				w_class = weather_at(F)
				w_look = weather_look_at(F)
			if (!snow)
				F.muddy = FALSE
			else if ((w_class == WEATHER_WET && findtext(w_look, "rain")) || w_class == WEATHER_EXTREME || soil_moisture >= 0.35)
				if (F.may_become_muddy)
					if (rain_soaks_ground(F_area))
						F.muddy = TRUE
					else
						F.muddy = FALSE
				else
					F.muddy = FALSE
			else
				F.muddy = FALSE
			var/snow_message = ""
			var/snow_span = "warning"
			var/has_snow = F.has_snow_cover()

			if (has_snow && snow && !H.lizard)
				standing_on_snow = 1
				if (prob(50))
					standing_on_snow = 1.25
					snow_message = "You're slowed down a bit by the snow."
				else
					standing_on_snow = 1.75
					snow_message = "You're slowed down quite a bit by the snow."
					snow_span = "warning"
				var/snow_footwear = footwear_terrain_mult(H, "snow")
				standing_on_snow *= snow_footwear * F.snow_depth_factor()
				if (snow_footwear <= 0.4)
					snow_message = "Your [H.shoes.name] keep you on top of the snow."
					snow_span = "notice"

			//Radiation Burns NOT IMPLEMENTED YET
			/*
			if(F_area.weather == WEATHER_ACIDRAIN)
				var/limb = rand(0, 6)
				switch(limb)
					if(0)
						H.apply_damage(damage*0.5*head_exposure, BURN, "head", FALSE, FALSE, "Fire")
					if(1)
						H.apply_damage(damage*0.4*chest_exposure, BURN, "chest", FALSE, FALSE, "Fire")
					if(2)
						H.apply_damage(damage*0.4*groin_exposure, BURN, "groin", FALSE, FALSE, "Fire")
					if(3)
						H.apply_damage(damage*0.2*legs_exposure, BURN, "l_leg", FALSE, FALSE, "Fire")
					if(4)
						H.apply_damage(damage*0.2*legs_exposure, BURN, "r_leg", FALSE, FALSE, "Fire")
					if(5)
						H.apply_damage(damage*0.15*arms_exposure, BURN, "l_arm", FALSE, FALSE, "Fire")
					if(6)
						H.apply_damage(damage*0.15*arms_exposure, BURN, "r_arm", FALSE, FALSE, "Fire")
			*/
/* OLD CODE - TO BE REACTIVATED WHEN WE GET SNOW LEVELS
				switch (S.amount)
					if (0.01 to 0.8) // more than none and up to ~1/4 feet
						standing_on_snow = TRUE
						snow_message = "You're slowed down a little by the snow."
					if (0.08 to 0.16) // up to ~1/2 feet
						standing_on_snow = 1.25
						snow_message = "You're slowed down a bit by the snow."
					if (0.16 to 0.30) // up to a ~1 foot
						standing_on_snow = 1.75
						snow_message = "You're slowed down quite a bit by the snow."
						snow_span = "warning"
					if (0.30 to 0.75) // ~ 2 to 2.5 feet
						standing_on_snow = 2.25
						snow_message = "You're seriously being slowed down by the snow. It's almost hard to walk in."
						snow_span = "warning"
					if (0.75 to 1.22) // up to 4 feet!
						standing_on_snow = 4.5
						snow_message = "There's way too much snow here to properly move."
						snow_span = "danger"
					if (1.22 to INFINITY) // no way we can go through this easily
						standing_on_snow = 18
						snow_message = "There's way too much snow here to move!"
						snow_span = "danger"
*/
				if (snow_message && world.time >= mob.next_snow_message)
					to_chat(mob, "<span class = '[snow_span]'>[snow_message]</span>")
					mob.next_snow_message = world.time+100

			else if (F.muddy && !H.lizard && (w_look != "" || soil_moisture >= 0.35))
				if (w_class == WEATHER_EXTREME && findtext(w_look, "monsoon"))
					standing_on_snow = rand(4,5)
				else if (w_look != "")
					standing_on_snow = rand(2,3)
				else
					// Lingering mud after rain eases off smoothly as the soil dries toward 0.35.
					var/mud_wet = clamp((soil_moisture - 0.35) / 0.65, 0.25, 1)
					standing_on_snow = rand(2,3) * mud_wet
				standing_on_snow *= footwear_terrain_mult(H, "mud")
				if (world.time >= mob.next_mud_message)
					to_chat(mob, SPAN_WARNING("The mud slows you down."))
					mob.next_mud_message = world.time+100
					if (ishuman(mob))
						var/mob/living/human/perp = mob
						var/obj/item/organ/external/l_foot = perp.get_organ("l_foot")
						var/obj/item/organ/external/r_foot = perp.get_organ("r_foot")
						var/hasfeet = TRUE
						if ((!l_foot || l_foot.is_stump()) && (!r_foot || r_foot.is_stump()))
							hasfeet = FALSE
						if (hasfeet && perp.shoes && !perp.buckled)//Adding blood to shoes
							var/obj/item/clothing/shoes/S = perp.shoes
							if (istype(S))
								S.blood_color = "#70543E"
								S.track_blood = max(5,S.track_blood)
								if (!S.blood_overlay)
									S.generate_blood_overlay()
								if (!S.blood_DNA)
									S.blood_DNA = list()
									S.blood_overlay.color = "#70543E"
									S.overlays += S.blood_overlay
								if (S.blood_overlay && S.blood_overlay.color != "#70543E")
									S.blood_overlay.color = "#70543E"
									S.overlays.Cut()
									S.overlays += S.blood_overlay
			if (!H.crab)
				if (istype(F, /turf/floor/beach/water))
					move_delay += H.water_step_delay(F)
					if (H.swim_skill_applies(F) && !H.buckled)
						H.body_motion_swim_stroke()
				else
					move_delay += F.move_delay
			if (istype(F, /turf/floor/trench/flooded))
				standing_on_snow = rand(2,3) * footwear_terrain_mult(H, "wade")
				mob.next_mud_message = world.time+100
			// Snowshoes are clumsy anywhere but on snow.
			if (!(has_snow && snow))
				standing_on_snow += footwear_offsnow_slowdown(H, F)
			// Outdoor gale headwind slows movement; tailwind gives a modest push.
			if (F_area && F_area.location == AREA_OUTSIDE)
				var/wind_ms = weather_wind_ms_at(F)
				if (wind_ms >= 14 && !door_turf_indoors(F) && !(locate(/obj/roof) in F))
					var/mx = (direct & EAST) ? 1 : ((direct & WEST) ? -1 : 0)
					var/my = (direct & NORTH) ? 1 : ((direct & SOUTH) ? -1 : 0)
					if (mx || my)
						var/wvx = weather_wind_raw_x
						var/wvy = weather_wind_raw_y
						var/wlen = sqrt(wvx * wvx + wvy * wvy)
						if (wlen >= 0.1)
							var/mlen = (mx && my) ? 1.4142 : 1
							var/align = (mx * wvx + my * wvy) / (mlen * wlen)
							var/gale = clamp((wind_ms - 14) / 10, 0.25, 1.5)
							if (align < 0)
								standing_on_snow += (-align) * gale * 1.5
							else if (align > 0)
								standing_on_snow -= min(0.5, align * gale * 0.4)
			footwear_ice_slip_check(H, F, distance_fraction)
		if (mob.velocity_lastdir != -1)
			if (direct != mob.velocity_lastdir)
				mob.velocity = max(mob.velocity-pick(1,2), FALSE)

		switch(mob.m_intent)
			if ("run")
				if (fine_step != FINE_STEP_NUDGE)
					mob.velocity = min(mob.velocity+1, 15)
				mob.velocity_lastdir = direct
				// A sprint is a faster run that burns stamina hard (sprint.dm).
				var/sprint_step = mob_is_human && H.is_sprinting()
				var/run_pace = 1
				if (mob_is_human)
					var/run_cost = distance_fraction * (sprint_step ? SPRINT_STAMINA_MULT : 1) * (H.find_trait("Flat Footed") ? 2 : 1)
					run_pace = H.pay_running_effort(run_cost)
				move_delay += mob.get_run_delay() / (sprint_step ? SPRINT_SPEED_MULT : 1) / run_pace + standing_on_snow
				if (mob_is_human)
					var/upkeep = sprint_step ? SPRINT_UPKEEP_MULT : 1
					H.burn_food(0.005 * distance_fraction * upkeep)
					H.water -= 0.005 * distance_fraction * upkeep
					if (sprint_step)
						H.sprint_stamina_check()
					if (H.bodytemperature < H.species.body_temperature)
						H.bodytemperature += 0.66 * distance_fraction * upkeep
			if ("walk")
				move_delay += mob.get_walk_delay() + standing_on_snow
				if (mob_is_human)
					H.burn_food(0.002 * distance_fraction)
					H.water -= 0.002 * distance_fraction
			if ("stealth")
				move_delay += mob.get_stealth_delay() + standing_on_snow
				if (mob_is_human)
					H.burn_food(0.004 * distance_fraction)
					H.water -= 0.004 * distance_fraction
			if ("proning")
				move_delay += standing_on_snow
				if (mob_is_human)
					H.burn_food(0.0015 * distance_fraction)
					H.water -= 0.0015 * distance_fraction
		// Hills: climbing costs time, going downhill saves it (terrain_height.dm).
		// Free slides follow the hill from the body's exact spot and carry
		// downhill momentum; tile steps use the per-tile curve.
		if (mob_is_living && !mob.buckled && isturf(mob_loc) && isturf(n))
			if (mob_is_human && fine_step)
				move_delay += terrain_free_slope_delay(H, n, direct, move_delay - world.time, fine_step == FINE_STEP_HELD)
			else
				move_delay += terrain_slope_delay(mob_loc, n, move_delay - world.time)
		if (mob.drowsyness > 0)
			move_delay += 3

		if (istype(mob.l_hand, /obj/item/weapon/material/spear/sarissa))
			var/obj/item/weapon/material/spear/sarissa/sari = mob.l_hand
			if (sari.deployed == TRUE)
				move_delay += 6
		if (istype(mob.r_hand, /obj/item/weapon/material/spear/sarissa))
			var/obj/item/weapon/material/spear/sarissa/sari = mob.r_hand
			if (sari.deployed == TRUE)
				move_delay += 6
		if (mob.pulling)

			// A step interrupted mid-tile west or south leaves loc two tiles
			// from the pulled object while the bodies still touch, and a thing
			// dragged off the grid can sit diagonally with both corners blocked.
			var/pull_touching = (mob.step_x || mob.step_y || mob.pulling.step_x || mob.pulling.step_y) && isturf(mob.pulling.loc) && mob.pulling.z == mob.z && bounds_dist(mob, mob.pulling) < 32
			if (!mob.pulling.Adjacent(mob) && !pull_touching)
				mob.stop_pulling()

			else if (istype(mob.pulling, /mob))
				move_delay += 1.25 * mob.pull_drag_mult()
				if (istype(mob.pulling, /mob/living/human))
					var/mob/living/human/HH = mob.pulling
					for (var/obj/structure/noose/N in storey_contents(get_turf(HH), HH))
						if (N.hanging == HH)
							mob.stop_pulling()

			else if (istype(mob.pulling, /obj/item/weapon/gun/projectile/automatic/stationary))
				move_delay += 1.00 * mob.pull_drag_mult()

			else if (istype(mob.pulling, /obj/structure))
				var/obj/structure/pulled_structure = mob.pulling
				move_delay += pulled_structure.drag_delay(mob) * mob.pull_drag_mult()

		var/terrain_started_running = mob.m_intent == "run"
		if (mob_is_human)
			if (H.getStat("stamina") == (H.getMaxStat("stamina")/2) && H.m_intent == "run" && world.time >= H.next_stamina_message)
				to_chat(H, SPAN_WARNING("You're starting to tire from running so much."))
				H.next_stamina_message = world.time + 20

			if (H.getStat("stamina") <= 0 && H.m_intent == "run")
				to_chat(H, SPAN_WARNING("You're too tired to keep running."))
				if (H.m_intent != "walk")
					H.m_intent = "walk" // Incase we don't set the intent to walk somehow, force-set it here...
					if (mob.HUDneed.Find("m_intent")) // Find the movement intent in the HUDneed list() on mob_defines.
						var/obj/screen/intent/I = mob.HUDneed["m_intent"] // Set a variable to access that movement intent.
						I.update_icon() // Updates the HUD icon to 'walk'.

		var/tickcomp = FALSE //moved this out here so we can use it for vehicles
		if (config.Tickcomp)
			// move_delay -= 1.3 //~added to the tickcomp calculation below
			tickcomp = ((1/(world.tick_lag))*1.3) - 1.3
			move_delay += tickcomp

		if (mob.pulledby || mob.buckled) // Wheelchair driving!
			if (istype(mob.buckled, /obj/structure/bed/chair/wheelchair))
				if (mob_is_human)
					var/mob/living/human/driver = mob
					var/obj/item/organ/external/l_hand = driver.get_organ("l_hand")
					var/obj/item/organ/external/r_hand = driver.get_organ("r_hand")
					if ((!l_hand || l_hand.is_stump()) && (!r_hand || r_hand.is_stump()))
						return // No hands to drive your chair? Tough luck!
				//drunk wheelchair driving
				if (mob.confused && prob(40))
					direct = pick(cardinal)
				move_delay += 2
				return mob.buckled.relaymove(mob,direct)

		// Choose the mounted cart cost once before the smooth/legacy step split.
		if (mob_is_human)
			move_delay += H.ridden_handcart_drag()

		// A preceding climb wait/callback may have changed the body or links.
		if (fine_step && (mob != input_actor || !H.human_subtile_fine_ready(direct)))
			return FALSE

		// Use an outward movement command, not entry onto the rim, as consent.
		if (mob_is_human && mob == input_actor && fine_step != FINE_STEP_NUDGE && !H.confused && !H.control_object && !H.grab_list?.len && H.region_edge_step(direct))
			return FALSE

		// Snapshot the approach immediately before the move: held input may
		// yield, and a partial slide can move without crossing a tile boundary.
		var/turf/slope_origin
		var/slope_start_x
		var/slope_start_y
		if (mob_is_human && mob == input_actor && !H.buckled && !H.riding && isturf(H.loc) && isturf(n) && terrain_steep_step(H.loc, n))
			slope_origin = H.loc
			slope_start_x = H.step_x
			slope_start_y = H.step_y

		//We are now going to move
		moving = TRUE

		/* this is runtiming somehow, sometimes. But no errors. Now it's in a try-catch block so the var moving is always reset
		 * should fix the movement bug - Kachnov */
		try
			if (!mob.grab_list)
				mob.grab_list = list()
			mob.prune_destroyed_grab_list()

			//Something with grabbing things
			if (mob.grab_list.len)
			//	move_delay = max(move_delay, world.time + 7)
				move_delay += mob.grab_move_delay()
				var/list/L = mob.ret_grab()
				if (istype(L, /list))
					if (L.len == 2)
						L -= mob
						var/mob/M = L[1]
						if (M)
							for (var/obj/structure/noose/N in storey_contents(get_turf(M), M))
								if (N.hanging == M)
									goto skipgrab

							if ((get_dist(mob, M) <= 1 || M.loc == mob.loc))
								var/turf/T = mob.loc
								. = ..()
								if (isturf(M.loc))
									var/diag = get_dir(mob, M)
									if ((diag - 1) & diag)
									else
										diag = null
									if ((get_dist(mob, M) > 1 || diag))
										step(M, get_dir(M.loc, T))
					else
						for (var/mob/M in L)
							M.other_mobs = TRUE
							if (mob != M)
								M.animate_movement = 3
						for (var/mob/M in L)
							spawn(0)
								step(M, direct)
								return
							spawn(1)
								M.other_mobs = null
								M.animate_movement = 2
								return

			else if (!fine_step && mob.confused && prob(40))
				step(mob, pick(cardinal))
			else
				if (mob_is_human && (H.human_subtile_eligible(direct) || H.human_subtile_pull_ready(direct)))
					subtile_deadline = H.human_subtile_deadline(move_delay, world.time, ordinal)
					if (fine_step == FINE_STEP_NUDGE)
						subtile_deadline = world.time + max(world.tick_lag, (subtile_deadline - world.time) * distance_fraction)
						// Reserve before callbacks: repeat input/failure cannot refund it.
						move_delay = subtile_deadline
						. = H.SelfMove(n, direct, subtile_deadline, FINE_STEP_NUDGE)
					else
						// A step from an interrupted offset only travels to the next
						// alignment, so it costs that share of a tile, not a whole one.
						if (!fine_step && !H.human_subtile_pull_ready(direct))
							var/remaining_fraction = H.human_subtile_remaining_fraction(direct)
							if (remaining_fraction < 1)
								subtile_deadline = world.time + max(world.tick_lag, (subtile_deadline - world.time) * remaining_fraction)
						// Continue a held key from the previous step's deadline, not
						// from the tick this Move happened to run in. Held steps keep
						// the pace players had before chaining (see human_subtile_held_pace).
						if (isnum(subtile_chain_time) && subtile_chain_time <= world.time && world.time - subtile_chain_time < world.tick_lag && !H.human_subtile_pull_ready(direct))
							var/held_deadline = subtile_chain_time + H.human_subtile_held_pace(subtile_deadline - world.time)
							if (held_deadline > world.time)
								subtile_deadline = held_deadline
								H.human_subtile_chain_start = subtile_chain_time
						if (fine_step)
							// Held precision slides one tile's distance at the ordinary
							// pace. Releasing the chord stops it, and the unused part
							// of the interval is not charged as a cooldown.
							move_delay = subtile_deadline
							. = H.SelfMove(n, direct, subtile_deadline, FINE_STEP_HELD)
							if (H.human_subtile_fine_released_at == world.time)
								subtile_deadline = world.time
						else
							. = H.SelfMove(n, direct, subtile_deadline)
						H.human_subtile_chain_start = null
				else if (!fine_step)
					. = mob.SelfMove(n, direct)
			if (!isnull(subtile_deadline) && (mob != input_actor || input_actor.client != src))
				moving = FALSE
				return FALSE

			skipgrab:
			if (slope_origin && !QDELETED(H) && mob == H && H.client == src && !H.stat && !H.buckled && !H.riding && !H.throwing && isturf(H.loc))
				terrain_completed_step(H, slope_origin, n, slope_start_x, slope_start_y, direct, distance_fraction, move_delay - world.time, terrain_started_running)

			#define STOMP_TIME 1

			// Fine positioning is not a tile stomp: tiny boundary oscillations must
			// not multiply attacks by the shorter precision-input cooldown.
			// wall stomping is bad
			if ((fine_step != FINE_STEP_NUDGE) && t1 && !t1.density && !locate_dense_type(t1.contents, /obj/structure))

				//Step on nerds in our way
				if (mob_is_human)
					if (H.a_intent == I_HARM)
						for (var/mob/living/L in storey_contents(mob.loc, mob))
							if (L.lying && L != H && !istype(L, /mob/living/simple_animal/mosquito)) // you could step on yourself, this fixes it - Kachnov
								H.visible_message("<span class = 'danger'>[H] steps on [L]!</span>")
								playsound(mob.loc, 'sound/effects/gore/fallsmash.ogg', 35, TRUE)
								L.adjustBruteLoss(rand(0.2,1))
								if (ishuman(L))
									L.emote("painscream")
//								H.next_change_dir[num2text(opposite_direction(direct))] = world.time + (STOMP_TIME*3)
//								H.movement_northsouth = null
//								H.movement_eastwest = null
//								movementMachine_clients -= src
//								sleep(STOMP_TIME)
								break
					else
						for (var/mob/living/L in storey_contents(mob.loc, mob))
							if (L.lying && L != H)
								H.visible_message("<span class = 'warning'>[H] steps over \the [L].</span>", "<span class = 'warning'>You step over \the [L].</span>", "You hear a step.")

			#undef STOMP_TIME

			// make animals acknowledge us
			if (mob_is_human)
				for (var/mob/living/simple_animal/complex_animal/C in living_complex_animal_list)
					var/dist_x = abs(mob.x - C.x)
					var/dist_y = abs(mob.y - C.y)
					if (dist_x <= 10 && dist_y <= 10)
						C.onHumanMovement(mob)

			for (var/obj/item/weapon/grab/G in mob.grab_list)
				if (G.state == GRAB_NECK)
					mob.set_dir(reverse_dir[direct])
				G.adjust_position()

			for (var/obj/item/weapon/grab/G in mob.grabbed_by)
				G.adjust_position()
		catch (var/exception/E)
			pass(E)

		moving = FALSE

		if (!isnull(subtile_deadline) && (mob != input_actor || !input_actor || input_actor.client != src))
			return FALSE
		mob.last_movement = world.time
		if (ishuman(mob))
			var/mob/living/human/strider = mob
			strider.body_motion_stride()
		if (!isnull(subtile_deadline))
			move_delay = subtile_deadline
			return .

		var/t_movement_speed_multiplier = mob.movement_speed_multiplier
		if (mob.find_trait("Slowness"))
			t_movement_speed_multiplier *= 0.85
		else if (mob.find_trait("Agile"))
			t_movement_speed_multiplier *= 1.15
		else if (mob.original_job_title == "Tuy Phai")
			t_movement_speed_multiplier *= 1.25
		if (mob.find_trait("Gigantism"))
			t_movement_speed_multiplier *= 0.9
		if (move_delay > world.time)
			move_delay -= world.time
		move_delay /= t_movement_speed_multiplier
		if (ordinal)
			move_delay *= ROOT2_FAST
		move_delay += world.time

		return .

	return

#define NO_ACCURACY_MOVEMENT_CHECKS
/// Returns TRUE when this mob moved within threshold ticks, or within its normal step delay when threshold is not given.
/mob/proc/lastMovedRecently(threshold, accuracy_check = FALSE)
	if (accuracy_check)
		#ifdef NO_ACCURACY_MOVEMENT_CHECKS
		return FALSE
		#endif

	var/default_threshold = movement_delay()
	if (ishuman(src))
		default_threshold = get_walk_delay()
	if (m_intent == "run")
		default_threshold = get_run_delay()
	if (abs(world.time - last_movement) <= (threshold ? threshold+0.1 : default_threshold+0.1))
		return TRUE
	return FALSE
#undef NO_ACCURACY_MOVEMENT_CHECKS

/// Moves this mob to turf n in direction direct as a deliberate step.
/mob/proc/SelfMove(turf/n, direct)
	return Move(n, direct)

///Process_Incorpmove
///Called by client/Move()
///Allows mobs to run though walls
/client/proc/Process_Incorpmove(direct)
	var/turf/mobloc = get_turf(mob)

	switch(mob.incorporeal_move)
		if (1)
			var/turf/step = get_step(mob, direct)
			mob.dir = direct
			if (!mob.incorporeal_step_allowed(step)) // spirit_observe.dm: walls stop spirits
				return
			mob.forceMove(step)
		if (2)
			if (prob(50))
				var/locx
				var/locy
				switch(direct)
					if (NORTH)
						locx = mobloc.x
						locy = (mobloc.y+2)
						if (locy>world.maxy)
							return
					if (SOUTH)
						locx = mobloc.x
						locy = (mobloc.y-2)
						if (locy<1)
							return
					if (EAST)
						locy = mobloc.y
						locx = (mobloc.x+2)
						if (locx>world.maxx)
							return
					if (WEST)
						locy = mobloc.y
						locx = (mobloc.x-2)
						if (locx<1)
							return
					else
						return
				mob.forceMove(locate(locx,locy,mobloc.z))
				spawn(0)
					var/limit = 2//For only two trailing shadows.
					for (var/turf/T in getline(mobloc, mob.loc))
						spawn(0)
							anim(T,mob,'icons/mob/mob.dmi',,"shadow",,mob.dir)
						limit--
						if (limit<=0)	break
			else
				spawn(0)
					anim(mobloc,mob,'icons/mob/mob.dmi',,"shadow",,mob.dir)
				mob.forceMove(get_step(mob, direct))
			mob.dir = direct
	// Crossed is always a bit iffy
	for (var/obj/S in mob.loc)
		if (istype(S,/obj/effect/step_trigger))
			S.Crossed(mob)

	var/area/A = get_area(mob)
	if (A)
		A.Entered(mob)
	if (isturf(mob.loc))
		var/turf/T = mob.loc
		T.Entered(mob)
	mob.Post_Incorpmove()
	return TRUE

/// Hook run after incorporeal movement. Does nothing by default.
/mob/proc/Post_Incorpmove()
	return

/// Returns TRUE when there is something solid nearby to push off, or grippy shoes on a floor without gravity.
/mob/proc/Check_Dense_Object() //checks for anything to push off in the vicinity. also handles magboots on gravity-less floors tiles

	var/shoegrip = Check_Shoegrip()

	for (var/turf/T in trange(1,src)) //we only care for non-space turfs
		if (T.density)	//walls work
			return TRUE
		else
			var/area/A = T.loc
			if (A.has_gravity || shoegrip)
				return TRUE

	for (var/obj/O in orange(1, src))
		if (O && O.density && O.anchored)
			return TRUE

	return FALSE

/// Returns TRUE when this mob has shoes that grip the floor. Always FALSE by default.
/mob/proc/Check_Shoegrip()
	return FALSE

/// Returns the chance to slip, or FALSE when the mob is unconscious or has gripping shoes.
/mob/proc/slip_chance(var/prob_slip = 5)
	if (stat)
		return FALSE
	if (Check_Shoegrip())
		return FALSE
	return prob_slip

// loop-based movement magic
/mob/var/movement_eastwest = null
/mob/var/movement_northsouth = null
/// The held axes came from Alt+direction: slide by offset instead of by tile.
/mob/var/tmp/movement_fine = FALSE
/// A held Alt+direction starts sliding at this time; a quick tap only nudges.
/client/var/tmp/fine_offset_glide_at = 0

/// Returns the combined direction of the movement keys currently held, steering any active click route.
/mob/proc/held_movement_direction()
	if (click_route)
		click_route.steer()
	return (movement_northsouth || 0) | (movement_eastwest || 0)

/// A bump chop or bump mine consumes the held movement key that walked into
/// the tree or rock: the player stops pushing that way (and cannot nudge out of
/// the work wait) until the key is released and pressed again. Other held axes
/// keep moving, so a diagonal walk slides along. Movement macros do not repeat.
/mob/proc/halt_held_movement_toward(atom/A)
	var/held = (movement_northsouth || 0) | (movement_eastwest || 0)
	var/toward = held & get_dir(src, A)
	if (!toward)
		toward = held & dir
	if (!toward)
		toward = held
	if (toward & (NORTH|SOUTH))
		movement_northsouth = null
	if (toward & (EAST|WEST))
		movement_eastwest = null
	if (!movement_northsouth && !movement_eastwest)
		movement_fine = FALSE

/// The fine_step value the movementMachine passes for this mob's held keys.
/mob/proc/held_fine_step()
	if (movement_fine)
		return FINE_STEP_HELD
	return ishuman(src) ? FINE_STEP_FREE : FALSE

/// when a client changes mobs or logs out they stop moving
/mob/Logout()
	click_route_cancel()
	movement_eastwest = null
	movement_northsouth = null
	movement_fine = FALSE
	..()

/// Internal verb run when the move-up key is pressed. Starts moving north.
/client/verb/startmovingup()
	set name = ".startmovingup"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(NORTH, TRUE))
		return
	if (mob)
		mob.click_route_cancel() // a movement key takes over from a route
		mob.movement_northsouth = NORTH
		mob.movement_fine = FALSE
		try
			Move(get_step(mob, NORTH), NORTH, FALSE, mob.held_fine_step(), human_input = FALSE)
		catch (var/E)
			pass(E)
		if (istype(mob, /mob/living/human))
			var/mob/living/human/H = mob
			if (H.football && H.football.owner == H)
				H.football.update_movement()
			for(var/obj/item/vehicleparts/wheel/modular/MW in view_key_controls(H))
				if (MW && MW.control && MW.control.axis && MW.control.axis.reverse && MW.control.axis.currentspeed == 0 && !MW.control.axis.moving)
					to_chat(H, "You switch into forward.")
					playsound(H.loc, 'sound/effects/lever.ogg',65, TRUE)
					MW.control.axis.reverse = FALSE
			for(var/obj/item/turret_controls/C in view_key_controls(H))
				C.increase_distance(1)
			for(var/obj/item/drone_controller/RC in H)
				if(H.using_drone)
					RC.start_move_drone(NORTH)
			if (H.driver && H.driver_vehicle)
				// One-tile vehicles steer towards the keys (craft/vehicle_free_steer.dm).
				if (!H.driver_vehicle.free_steer_key(H, NORTH))
					H.dir = NORTH
					H.driver_vehicle.dir = NORTH
					H.driver_vehicle.updatepassdir()
				if (!H.driver_vehicle.wheeled)
					H.driver_vehicle.processmove(NORTH)
			else if (mob.prone)
				mob.dir = prone_facing_dir(mob.dir)
				H.update_posture_transform()


/// Internal verb run when the move-down key is pressed. Starts moving south.
/client/verb/startmovingdown()
	set name = ".startmovingdown"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(SOUTH, TRUE))
		return
	if (mob)
		mob.click_route_cancel() // a movement key takes over from a route
		mob.movement_northsouth = SOUTH
		mob.movement_fine = FALSE
		try
			Move(get_step(mob, SOUTH), SOUTH, FALSE, mob.held_fine_step(), human_input = FALSE)
		catch (var/E)
			pass(E)
		if (istype(mob, /mob/living/human))
			var/mob/living/human/H = mob
			if (H.football && H.football.owner == H)
				H.football.update_movement()
			for(var/obj/item/vehicleparts/wheel/modular/MW in view_key_controls(H))
				if (MW && MW.control && MW.control.axis && !MW.control.axis.reverse && MW.control.axis.currentspeed == 0 && !MW.control.axis.moving)
					to_chat(H, "You switch into reverse.")
					playsound(H.loc, 'sound/effects/lever.ogg',65, TRUE)
					MW.control.axis.reverse = TRUE
			for(var/obj/item/turret_controls/C in view_key_controls(H))
				C.increase_distance(-1)
			for(var/obj/item/drone_controller/RC in H)
				if(H.using_drone)
					RC.start_move_drone(SOUTH)
			if (H.driver && H.driver_vehicle)
				// One-tile vehicles steer towards the keys (craft/vehicle_free_steer.dm).
				if (!H.driver_vehicle.free_steer_key(H, SOUTH))
					H.dir = SOUTH
					H.driver_vehicle.dir = SOUTH
					H.driver_vehicle.updatepassdir()
				if (!H.driver_vehicle.wheeled)
					H.driver_vehicle.processmove(SOUTH)
			else if (mob.prone)
				mob.dir = prone_facing_dir(mob.dir)
				H.update_posture_transform()
/// Internal verb run when the move-right key is pressed. Starts moving east.
/client/verb/startmovingright()
	set name = ".startmovingright"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(EAST, TRUE))
		return
	if (mob)
		mob.click_route_cancel() // a movement key takes over from a route
		mob.movement_eastwest = EAST
		mob.movement_fine = FALSE
		try
			Move(get_step(mob, EAST), EAST, FALSE, mob.held_fine_step(), human_input = FALSE)
		catch (var/E)
			pass(E)
		if (istype(mob, /mob/living/human))
			var/mob/living/human/H = mob
			if (H.football && H.football.owner == H)
				H.football.update_movement()
			for(var/obj/item/vehicleparts/wheel/modular/MW in view_key_controls(H))
				MW.turndir(mob,"right")
			for(var/obj/item/turret_controls/C in view_key_controls(H))
				if (!C.is_rotating)
					C.start_rotation(1)
				else
					if (C.rotating_dir == -1)
						C.stop_rotation()

			for(var/obj/item/drone_controller/RC in H)
				if(H.using_drone)
					RC.start_move_drone(EAST)
			if (H.driver && H.driver_vehicle)
				// One-tile vehicles steer towards the keys (craft/vehicle_free_steer.dm).
				if (!H.driver_vehicle.free_steer_key(H, EAST))
					H.dir = EAST
					H.driver_vehicle.dir = EAST
					H.driver_vehicle.updatepassdir()
				if (!H.driver_vehicle.wheeled)
					H.driver_vehicle.processmove(EAST)
			else if (mob.prone)
				mob.dir = prone_facing_dir(mob.dir)
				H.update_posture_transform()
/// Internal verb run when the move-left key is pressed. Starts moving west.
/client/verb/startmovingleft()
	set name = ".startmovingleft"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(WEST, TRUE))
		return
	if (mob)
		mob.click_route_cancel() // a movement key takes over from a route
		mob.movement_eastwest = WEST
		mob.movement_fine = FALSE
		try
			Move(get_step(mob, WEST), WEST, FALSE, mob.held_fine_step(), human_input = FALSE)
		catch (var/E)
			pass(E)
		if (istype(mob, /mob/living/human))
			var/mob/living/human/H = mob
			if (H.football && H.football.owner == H)
				H.football.update_movement()
			for(var/obj/item/vehicleparts/wheel/modular/MW in view_key_controls(H))
				MW.turndir(mob,"left")
			for(var/obj/item/turret_controls/C in view_key_controls(H))
				if (!C.is_rotating)
					C.start_rotation(-1)
				else
					if (C.rotating_dir == 1)
						C.stop_rotation()
			for(var/obj/item/drone_controller/RC in H)
				if(H.using_drone)
					RC.start_move_drone(WEST)
			if (H.driver && H.driver_vehicle)
				// One-tile vehicles steer towards the keys (craft/vehicle_free_steer.dm).
				if (!H.driver_vehicle.free_steer_key(H, WEST))
					H.dir = WEST
					H.driver_vehicle.dir = WEST
					H.driver_vehicle.updatepassdir()
				if (!H.driver_vehicle.wheeled)
					H.driver_vehicle.processmove(WEST)
			else if (mob.prone)
				mob.dir = prone_facing_dir(mob.dir)
				H.update_posture_transform()
/// Internal verb run when the move-up key is released. Stops moving north.
/client/verb/stopmovingup()
	set name = ".stopmovingup"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(NORTH, FALSE))
		return
	if (mob && mob.movement_northsouth == NORTH)
		mob.movement_northsouth = null
		for(var/obj/item/drone_controller/RC in mob.contents)
			if(mob.using_drone)
				RC.stop_move_drone()

/// Internal verb run when the move-down key is released. Stops moving south.
/client/verb/stopmovingdown()
	set name = ".stopmovingdown"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(SOUTH, FALSE))
		return
	if (mob && mob.movement_northsouth == SOUTH)
		mob.movement_northsouth = null
		for(var/obj/item/drone_controller/RC in mob.contents)
			if(mob.using_drone)
				RC.stop_move_drone()

/// Internal verb run when the move-right key is released. Stops moving east.
/client/verb/stopmovingright()
	set name = ".stopmovingright"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(EAST, FALSE))
		return
	if (mob && mob.movement_eastwest == EAST)
		mob.movement_eastwest = null
		for(var/obj/item/turret_controls/C in mob)
			C.stop_rotation()
		for(var/obj/item/drone_controller/RC in mob.contents)
			if(mob.using_drone)
				RC.stop_move_drone()

/// Internal verb run when the move-left key is released. Stops moving west.
/client/verb/stopmovingleft()
	set name = ".stopmovingleft"
	set instant = TRUE
	agent_human_input()
	if (view_key_turned(WEST, FALSE))
		return
	if (mob && mob.movement_eastwest == WEST)
		mob.movement_eastwest = null
		for(var/obj/item/turret_controls/C in mob)
			C.stop_rotation()
		for(var/obj/item/drone_controller/RC in mob.contents)
			if(mob.using_drone)
				RC.stop_move_drone()

/// Alt+direction: a press nudges 2 pixels at once; holding the chord past
/// FINE_OFFSET_GLIDE_DELAY slides by offset at the ordinary walking or running
/// pace (movementMachine), and releasing it stops within one 2px pulse. The
/// held axes use the same key-up lifecycle as ordinary movement, so release,
/// logout and body handoff clear them exactly as they clear held walking.
/client/verb/fine_offset_start(direction as num)
	set name = ".fine-offset-start"
	set hidden = TRUE
	set instant = TRUE
	agent_human_input()
	if (!mob || !(direction in list(NORTH, SOUTH, EAST, WEST, NORTHEAST, NORTHWEST, SOUTHEAST, SOUTHWEST)))
		return FALSE
	// A turned view (naval/sea_view.dm) moves the way the keys point on the screen.
	var/key = direction
	direction = sea_view_key_world_dir(direction, dir)
	mob.click_route_cancel()
	// Release ordinary held axes through their lifecycle, including drone/turret
	// stop hooks, before they become precision axes.
	if (!mob.movement_fine || !mob.held_movement_direction())
		stopmovingup()
		stopmovingdown()
		stopmovingright()
		stopmovingleft()
		// Adding a second axis to a running slide keeps it sliding.
		fine_offset_glide_at = world.time + FINE_OFFSET_GLIDE_DELAY
	if (free_view && free_view.walk_turned())
		direction = free_view.walk_add(key)
	if (direction & (NORTH | SOUTH))
		mob.movement_northsouth = direction & (NORTH | SOUTH)
	if (direction & (EAST | WEST))
		mob.movement_eastwest = direction & (EAST | WEST)
	mob.movement_fine = TRUE
	var/held = mob.held_movement_direction()
	return Move(get_step(mob, held), held, !!(held & (held - 1)), FINE_STEP_NUDGE, human_input = FALSE)

/// Internal verb that stops fine movement in each direction set in direction.
/client/verb/fine_offset_stop(direction as num)
	set name = ".fine-offset-stop"
	set hidden = TRUE
	set instant = TRUE
	agent_human_input()
	if (!mob)
		return FALSE
	if (direction & NORTH)
		stopmovingup()
	if (direction & SOUTH)
		stopmovingdown()
	if (direction & EAST)
		stopmovingright()
	if (direction & WEST)
		stopmovingleft()
	if (!mob.held_movement_direction())
		mob.movement_fine = FALSE
	return TRUE
