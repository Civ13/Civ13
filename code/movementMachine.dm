#define SECONDS *10
var/movementMachine/movementMachine = null

/movementMachine
	var/interval = 0.01 SECONDS // 100 FPS
	var/ticks = 0
	var/last_run = -1

	var/list/last_twenty_tick_usage_times = list()

	var/last_tick_usage = 0
	var/last_cpu = 0

	var/average_tick_usage = 0
	var/average_cpu = 0

/movementMachine/New()
	..()
	if (movementMachine && movementMachine != src)
		del(src)
		return FALSE
	return TRUE

/// Starts the movement machine loop.
/movementMachine/proc/start()
	spawn (0)
		process()

/// Main loop that moves clients holding movement keys and tracks tick usage.
/movementMachine/proc/process()

	while (TRUE)

		var/initial_tick_usage = world.tick_usage

		for (var/client in movementMachine_clients)

			// this try-catch block is here now because apparently client can be something that isn't a client, causing the game to crash
			try

				// istype, not comparing its type with a literal /client: that is built as type 0, which only matched
				// while /client was the first type in the build (before the shared core came first).
				if (istype(client, /client) && !client:movement_busy && !isDeleted(client))

					var/mob/M = client:mob

					if (!isDeleted(M))
						if (held_movement_ready(M))
							// hack to let other clients Move() earlier
							begin_held_movement(M)
					else
						mob_list -= M
				else
					movementMachine_clients -= client

			catch(var/exception/e)
				world.Error(e)

		++ticks
		last_run = world.time
		var/final_tick_usage = world.tick_usage

		// get average/last tick usage: cpu stats are based on this, since cpu doesn't update in real time it's the best we can do - Kachnov
		last_twenty_tick_usage_times += ((final_tick_usage-initial_tick_usage) * (world.tick_lag/interval))
		if (last_twenty_tick_usage_times.len >= 20)
			var/list/old = last_twenty_tick_usage_times.Copy()
			last_twenty_tick_usage_times.Cut()
			last_twenty_tick_usage_times.len = 10
			for (var/v in 11 to 20)
				last_twenty_tick_usage_times[v-10] = old[v]

		average_tick_usage = average_tick_usage()
		last_tick_usage = last_twenty_tick_usage_times[last_twenty_tick_usage_times.len]

		// I'm not confident that this is the best way to "calculate" average/last cpu, but oh well - Kachnov
		average_cpu = (average_tick_usage/100) * world.cpu
		last_cpu = (last_tick_usage/100) * world.cpu

		sleep(interval)
#undef SECONDS


/// Returns TRUE when mob M holds a direction and may take its next step now.
/movementMachine/proc/held_movement_ready(var/mob/M)
	// A click-to-move route steers the held axes (click_route.dm).
	if (M && M.click_route)
		M.click_route.steer()
	// A walk held through a turn of the view bends with the screen (free_view/controls.dm).
	if (M && M.client && M.client.free_view)
		M.client.free_view.walk_turned()
	return M && M.client && (M.movement_eastwest || M.movement_northsouth) && M.client.canmove && !M.client.moving && world.time >= M.client.move_delay && (!M.movement_fine || world.time >= M.client.fine_offset_glide_at)

/// Works out the direction of mob M's held keys, including diagonals, and starts the step.
/movementMachine/proc/begin_held_movement(var/mob/M)
	var/diag = FALSE
	var/movedir = M.movement_northsouth ? M.movement_northsouth : M.movement_eastwest
	if ((M.movement_eastwest && M.movement_northsouth))
		if (M.movement_northsouth == NORTH && M.movement_eastwest == WEST)
			movedir = NORTHWEST
			diag = TRUE
		else if (M.movement_northsouth == NORTH && M.movement_eastwest == EAST)
			movedir = NORTHEAST
			diag = TRUE
		else if (M.movement_northsouth == SOUTH && M.movement_eastwest == WEST)
			movedir = SOUTHWEST
			diag = TRUE
		else if (M.movement_northsouth == SOUTH && M.movement_eastwest == EAST)
			movedir = SOUTHEAST
			diag = TRUE
	do_movement(M, movedir, diag)
	if (ishuman(M))
		var/mob/living/human/H = M
		if (H.football && H.football.owner == H)
			H.football.update_movement()

/// Moves the client of mob M one step in movedir and then continues held movement.
/movementMachine/proc/do_movement(var/mob/M, movedir, diag)
	set waitfor = FALSE
	if (M && M.client)
		var/client/C = M.client
		var/started = world.time
		C.movement_busy = TRUE
		// A runtime in the step must not end this proc before the client is put
		// back: left busy, a held key walked one tile per press for good.
		try
			C.Move(get_step(M, movedir), movedir, diag, M.held_fine_step(), human_input = FALSE)
		catch (var/exception/E)
			world.Error(E)
		// remove this client from movementMachine_clients until it needs to be in it again. This makes the amount of loops to be done the absolute minimum
		movementMachine_clients -= C
		do_movement_continued(M, started, C)

/// The client leaves the scan while its step runs. If it changes body or the
/// body is gone before the step ends (ghosting, a respawn, an admin swap), it
/// must still come back: a client left busy moves one tile per key press for
/// the rest of its connection.
/movementMachine/proc/release_movement_client(client/C)
	if (C && !isDeleted(C))
		C.movement_busy = FALSE
		movementMachine_clients |= C

/// Waits for the step delay to pass and then continues held movement for mob M.
/movementMachine/proc/do_movement_continued(var/mob/M, started = null, client/C = null)
	set waitfor = FALSE
	var/movtoset = 0
	if (M && M.client)
		if (M.client.move_delay)
			movtoset = M.client.move_delay
			sleep(movtoset - world.time)
		else
			sleep(3)
	if (C && (!M || M.client != C))
		release_movement_client(C)
		return
	if (M && M.client)
		// A held key continues smooth movement in the tick its step ends, from
		// that step's exact deadline. Waiting for the next scan here left the
		// body standing still at each tile centre for a tick or more.
		if (!isnull(started) && movtoset && world.time > started && world.time - movtoset < world.tick_lag && ishuman(M) && held_movement_ready(M))
			var/mob/living/human/H = M
			if (H.human_subtile_enabled)
				M.client.human_subtile_chain_time = movtoset
				begin_held_movement(M)
				return
		M.client.movement_busy = FALSE
		movementMachine_clients += M.client

/// Returns the average tick usage over the last twenty loops.
/movementMachine/proc/average_tick_usage()
	if (!last_twenty_tick_usage_times.len)
		return 0
	. = 0
	for (var/n in last_twenty_tick_usage_times)
		. += n
	. /= last_twenty_tick_usage_times.len