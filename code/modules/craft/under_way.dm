// ============================================================
// Under way (docs/craft-core.md): hop sailing for any craft body
// ------------------------------------------------------------
// The telegraph, anchor, hop timer and path warning for a craft whose body
// can plan a move (craft_body.move_cells). Turf-built vessels keep their own
// copy of these rules in naval/vessel.dm; everything newer sails from here.
//
// A craft hops every VESSEL_HOP_INTERVAL along its heading by
// VESSEL_TILES_PER_STEP tiles per telegraph step, marks the water it is about
// to cover VESSEL_PATH_WARNING ahead, and stops with a reason when something
// is in the way.
//
// A body made of objects (body.glides, craft/glide.dm) covers the same water
// in the same time one tile at a step, and every step is shown to clients as
// one unbroken glide of the deck, all aboard and the cameras of her crew.
// ============================================================

/datum/craft
	var/speed = 0
	var/anchored = TRUE
	var/last_refusal = ""
	var/tmp/hop_timer = 0
	var/tmp/warn_timer = 0
	var/tmp/turning_to = 0
	var/tmp/turn_held_for_save = FALSE // The crew was told a turn waits for a save.
	var/tmp/list/path_markers = list()
	var/tmp/path_warned = 0 // People mark_path() last warned to get clear.
	var/tmp/sailing_at = 0       // The telegraph step the running timer was set for.
	var/tmp/sailing_interval = 0 // The step interval the running timer was set for.
	var/tmp/tiles_since_burn = 0 // Tiles glided since her drives last paid.
	var/tmp/burn_fuel_seconds = null
	var/tmp/burn_elapsed_ds = null
	var/tmp/last_coxswain_tick = 0
	// How many times faster than the sea she makes her way. A battle map sets
	// it on its ships (map_metadata/broadside.dm); everywhere else it is 1.
	var/tmp/pace = 1

// The turfs a move would occupy, or null with last_refusal set. Writes
// nothing. A body that cannot plan cannot sail from here.
/// Returns the cells a body would move to heading x, y, heading. Refuses by default.
/datum/craft_body/proc/move_cells(x, y, heading)
	last_refusal = "it cannot move"
	return null

/datum/craft_body/template/move_cells(x, y, heading)
	if (!placed())
		last_refusal = "she is not afloat"
		return null
	var/list/dest = list()
	if (!vessel.plan_move(x, y, heading, vessel.cells(), dest, list()))
		last_refusal = vessel.last_refusal
		return null
	return dest

// The fastest telegraph step she can make. Drives decide
// (naval/hull_drives.dm); a hull with none is poled along at slow ahead.
/// Returns the fastest speed setting this craft can use.
/datum/craft/proc/max_speed()
	return VESSEL_SPEED_SLOW

/// Removes the craft's path markers.
/datum/craft/proc/clear_path()
	for (var/obj/effect/vessel_path/M in path_markers)
		qdel(M)
	path_markers = list()

// TRUE when she covers her water a tile at a time.
/// Returns TRUE when the craft's body moves by gliding.
/datum/craft/proc/glides()
	return body && body.glides

// Tiles one move covers, and the ticks between moves. A gliding hull makes
// the same way as a hopping one: slow ahead is two tiles every half minute.
/// Returns how many tiles the craft sails per hop.
/datum/craft/proc/sail_tiles()
	return glides() ? 1 : speed * VESSEL_TILES_PER_STEP

/// Returns the base smooth-stepping delay in deciseconds per tile for the given (or current) telegraph step.
/datum/craft/proc/base_step_delay(for_speed = speed)
	switch (for_speed)
		if (VESSEL_SPEED_FULL)
			return VESSEL_BASE_DELAY_FULL
		if (VESSEL_SPEED_HALF)
			return VESSEL_BASE_DELAY_HALF
		if (VESSEL_SPEED_SLOW)
			return VESSEL_BASE_DELAY_SLOW
	return VESSEL_HOP_INTERVAL

/// Returns the time between the craft's hops at its current speed.
/datum/craft/proc/sail_interval()
	if (!glides() || speed <= 0)
		return VESSEL_HOP_INTERVAL
	var/interval = (base_step_delay() * coxswain_sync_factor()) / (1 * max(pace, 1))
	return max(world.tick_lag, round(CEILING(interval - 0.001, world.tick_lag), 0.1))

/// Starts the craft sailing, or updates its pace when it is already underway.
/datum/craft/proc/start_sailing()
	// Getting under way afresh: the time she lay stopped turns her course no more (naval/hull_course.dm).
	if (!hop_timer)
		course_last = null
	var/next_interval = sail_interval()
	if (hop_timer)
		if ((sailing_at == speed && sailing_interval == next_interval) || !glides())
			return
		// A new telegraph order or speed factor changes her pace at once.
		deltimer(hop_timer)
		hop_timer = 0
	sailing_at = speed
	sailing_interval = next_interval
	// A hull the players built creeps by pixels (vehicle_offset_hull.dm),
	// and marks the water ahead as she starts to cover it.
	if (offset_sails())
		hop_timer = addtimer(CALLBACK(src, PROC_REF(offset_tick)), offset_period(), TIMER_LOOP | TIMER_STOPPABLE)
		return
	hop_timer = addtimer(CALLBACK(src, PROC_REF(sail_tick)), next_interval, TIMER_LOOP | TIMER_STOPPABLE)
	schedule_path_warning()

/// Stops the craft sailing and lets its body come to rest.
/datum/craft/proc/stop_sailing()
	if (hop_timer)
		deltimer(hop_timer)
		hop_timer = 0
		if (body)
			body.glide_rest(sail_interval())
	sailing_at = 0
	sailing_interval = 0
	offset_square()
	if (warn_timer)
		deltimer(warn_timer)
		warn_timer = 0
	if (!turning_to)
		clear_path()

/// Sets the craft's speed within its allowed range and starts or stops sailing to match.
/datum/craft/proc/set_speed(new_speed)
	var/was = speed
	fit_drives()
	speed = clamp(new_speed, VESSEL_SPEED_STOP, max_speed())
	// Backing her is never faster than slow ahead's pace, and all stop ends it (naval/hull_astern.dm).
	if (speed <= 0)
		astern = FALSE
	else if (astern)
		speed = VESSEL_SPEED_SLOW
	if (speed > 0 && !anchored)
		start_sailing()
	else if (speed <= 0)
		stop_sailing()
		if (was > 0)
			steerage_cue() // naval/course_reckoning.dm
	show_drives()

/// Drops or raises the craft's anchor. Starts sailing again when raised with speed set.
/datum/craft/proc/set_anchor(down)
	anchored = down
	// Dropping anchor ends a plotted passage (naval/sea_passage.dm).
	if (anchored && passage)
		passage.finish(null)
	// An anchor that falls on subsea cable cuts it (space/subsea_cable.dm).
	if (anchored)
		subsea_cable_anchor_drop(src)
	if (!anchored && speed > 0)
		start_sailing()
	else if (anchored)
		stop_sailing()
	show_drives()

// Where the next hop would put the box corner, as list(x, y), or null.
/// Returns the next hop the craft would make as a list, or null when it cannot move now.
/datum/craft/proc/next_hop()
	if (!body || !body.placed() || anchored || speed <= 0 || turning_to)
		return null
	var/turf/O = body.origin()
	if (!O)
		return null
	var/heading = body.heading()
	// A hull on a free course hops ahead or to the side along it (naval/hull_course.dm).
	var/way = glides() ? course_hop_dir() : course_way_dir()
	for (var/tiles = sail_tiles(), tiles >= 1, tiles--)
		var/turf/N = locate(O.x + (way == EAST ? tiles : (way == WEST ? -tiles : 0)), O.y + (way == NORTH ? tiles : (way == SOUTH ? -tiles : 0)), O.z)
		if (N && body.can_move_to(N.x, N.y, heading))
			return list(N.x, N.y)
	last_refusal = body.last_refusal
	return null

// Marks the tiles a move would newly cover. Returns how many.
/// Marks the craft's path ahead toward x, y, heading and returns how many tiles it newly covers. A gliding hull places no markers.
/datum/craft/proc/mark_path(x, y, heading)
	clear_path()
	if (!body)
		return 0
	var/list/mine = body.cells()
	var/list/dest = body.move_cells(x, y, heading)
	if (!dest)
		last_refusal = body.last_refusal
		return 0
	var/turf/O = body.origin()
	// A hull that glides is seen coming, so its water is not marked; anyone in her way is still warned.
	var/marks = !glides()
	. = 0
	path_warned = 0
	for (var/turf/D in dest)
		if ((O && D.z != O.z) || (D in mine))
			continue
		.++
		if (marks)
			path_markers += new /obj/effect/vessel_path(D)
		for (var/mob/living/M in storey_contents_at(D, 0))
			path_warned++
			if (M.client)
				to_chat(M, SPAN_DANGER("The [name] is about to move over you. Get clear!"))

/// Schedules the warning that shows the craft's path shortly before its next hop.
/datum/craft/proc/schedule_path_warning()
	if (warn_timer)
		deltimer(warn_timer)
	var/interval = ocean_sail_interval(sail_interval())
	var/lead = max(1, min(VESSEL_PATH_WARNING, round(interval * 0.5)))
	warn_timer = addtimer(CALLBACK(src, PROC_REF(warn_tick)), max(world.tick_lag, interval - lead), TIMER_STOPPABLE)

/// Timer callback that warns the crew about obstacles on the craft's next hop.
/datum/craft/proc/warn_tick()
	warn_timer = 0
	if (persistence_save_in_progress || turning_to)
		return 0
	var/refusal_was = last_refusal
	var/list/hop = next_hop()
	last_refusal = refusal_was
	if (!hop)
		return 0
	return mark_path(hop[1], hop[2], body.heading())

// The hop timer: one hop, then the warning for the next.
/// Timer callback for one sailing step: makes a hop and schedules the path warning.
/datum/craft/proc/sail_tick()
	. = sail_hop()
	if (hop_timer)
		if (glides() && sail_interval() != sailing_interval)
			start_sailing()
		else
			schedule_path_warning()

// One hop along the heading. TRUE when she moved.
/// Makes one hop of the craft along its heading. Returns FALSE when it cannot move.
/datum/craft/proc/sail_hop()
	if (agent_sea_approach && !agent_sea_approach.may_advance())
		return FALSE
	if (sleep_sailing && !sleep_sailing.may_advance())
		return FALSE
	if (!body || !body.placed() || anchored || speed <= 0 || turning_to)
		return FALSE
	if (persistence_save_in_progress)
		return FALSE
	sail_trim()
	if (agent_sea_approach && thrust() <= 0)
		agent_sea_approach.stop_approach("The approach lost its sail or engine.")
		return FALSE
	course_update()
	var/list/hop = next_hop()
	var/hop_way = hop && glides() ? course_hop_dir() : 0
	clear_path()
	if (hop)
		body.glide_time = glides() ? sail_interval() : 0
		var/moved = body.move_to(hop[1], hop[2], body.heading())
		body.glide_time = 0
		if (moved)
			if (hop_way)
				course_hop_taken(hop_way)
			sail_paid(sail_tiles())
			ledger?.step_helm_exposure()
			strait_notice() // naval/strait_boom.dm
			sea_approach_notice() // naval/ship_edge_approach.dm
			return TRUE
	if (hop)
		last_refusal = body.last_refusal
	// At full speed she breaks through a raised boom (naval/strait_boom.dm).
	if (boom_ram())
		return FALSE
	sail_refused()
	return FALSE

// A mast lost since the last move slows her at once.
/// Fits the drives and slows the craft if they can no longer power its speed.
/datum/craft/proc/sail_trim()
	fit_drives()
	if (astern_trim())
		return
	if (speed > max_speed())
		speed = max_speed()
		crew_message(SPAN_WARNING("She loses way: [drives_text()]"))
	show_drives()

// Her drives pay once for the water a hop would have covered.
/// Counts tiles sailed and burns fuel for the drives once enough have passed.
/datum/craft/proc/sail_paid(tiles)
	tiles_since_burn += tiles
	var/target = max(1, speed * VESSEL_TILES_PER_STEP)
	if (tiles_since_burn >= target)
		var/covered = tiles_since_burn
		tiles_since_burn = 0
		burn_drives(covered)

// She cannot go on: all stop, and why.
/// Handles a refused hop: stops the craft, or departs along the sea chart at the world edge.
/datum/craft/proc/sail_refused()
	if (agent_sea_approach)
		agent_sea_approach.stop_approach("The hull cannot advance on that bearing.")
		return
	if (sleep_sailing?.sailing)
		sleep_sailing.stop("The hull cannot advance on that bearing.")
		return
	var/obj/structure/hull_tiller/chart_helm = last_refusal == "the edge of the world" ? sea_chart_boundary() : null
	if (chart_helm)
		var/tile_time = chart_helm.voyage_tile_time()
		set_speed(VESSEL_SPEED_STOP)
		chart_helm.sea_chart_depart(tile_time)
		return
	crew_message(SPAN_WARNING("<b>All stop!</b> [capitalize(last_refusal)]."))
	// The edge of these waters is where voyages to other lands begin (ship_voyage.dm).
	if (last_refusal == "the edge of the world" && istype(body, /datum/craft_body/built) && shard_group && shard_group.enabled)
		if (sea_edge_travel_on())
			crew_message(SPAN_NOTICE("To sail on over the edge, use the tiller or steering oar and choose <b>Sail over the horizon</b>."))
		else
			crew_message(SPAN_NOTICE("For an expedition, plot a course at the chart station and sail out on its bearing."))
	speed = VESSEL_SPEED_STOP
	stop_sailing()
	show_drives()

// A turn ordered at the helm: the swing is marked and she comes about
// VESSEL_PATH_WARNING later. FALSE with last_refusal set when she cannot.
/// Orders the craft to turn to heading; keep_course leaves a free course standing. Returns FALSE with last_refusal set when it cannot.
/datum/craft/proc/order_turn(heading, keep_course = FALSE)
	// A quarter turn ordered from outside the course (an agent, a sea event) squares her course first (naval/hull_course.dm).
	if (!keep_course && isnum(course))
		course_square()
	if (!body || !body.placed())
		last_refusal = "she is not afloat"
		return FALSE
	if (turning_to)
		last_refusal = "she is already coming about"
		return FALSE
	if (heading == body.heading())
		return TRUE
	var/list/box = turn_corner(heading)
	if (!box || !body.can_move_to(box[1], box[2], heading))
		last_refusal = body.last_refusal
		return FALSE
	mark_path(box[1], box[2], heading)
	turning_to = heading
	// A gliding hull is seen coming round: with nobody in the water she sweeps, she comes about at once instead of holding her course for the warning.
	addtimer(CALLBACK(src, PROC_REF(finish_turn)), (glides() && !path_warned) ? world.tick_lag : turn_time())
	return TRUE

// How long she takes to come about once the order is given: the warning for
// a hull up to ten tiles long, half a second more for every tile past that,
// at most half a minute.
/// Returns how long a turn takes, growing with the length of the craft.
/datum/craft/proc/turn_time()
	var/length = body ? body.length_tiles() : 0
	return clamp(VESSEL_PATH_WARNING + max(0, length - 10) * 5, VESSEL_PATH_WARNING, 300)

// Where a turn puts the box corner: list(x, y). Bodies turn about their own
// pivot, so the body is asked.
/// Returns the corner the body turns about for heading, or null.
/datum/craft/proc/turn_corner(heading)
	return body ? body.turn_corner(heading) : null

/// Returns the corner this body turns about for heading. Null by default.
/datum/craft_body/proc/turn_corner(heading)
	return null

/datum/craft_body/built/turn_corner(heading)
	var/list/B = box(turned_offsets(heading))
	return list(px + B[1], py + B[2])

/// Completes the ordered turn. Returns FALSE when no turn is pending.
/datum/craft/proc/finish_turn()
	var/heading = turning_to
	if (!heading)
		return FALSE
	// A turn that falls due while the world saves waits for the save to end:
	// a template body rewrites every deck when it turns.
	if (persistence_save_in_progress && body && body.placed() && !anchored)
		if (!turn_held_for_save)
			turn_held_for_save = TRUE
			crew_message(SPAN_NOTICE("She holds her turn while the world saves."))
		addtimer(CALLBACK(src, PROC_REF(finish_turn)), VESSEL_PATH_WARNING)
		return FALSE
	turn_held_for_save = FALSE
	turning_to = 0
	if (!body || !body.placed() || anchored)
		clear_path()
		return FALSE
	clear_path()
	// A turn swings her round from square on her tiles.
	offset_square()
	. = body.turn_to(heading)
	if (!.)
		last_refusal = body.last_refusal
		crew_message(SPAN_WARNING("She cannot come about: [last_refusal]."))
