//ported from goonstation 2020 release. WIP

/proc/cirrAstar(var/turf/start, var/turf/goal, var/min_dist=1, var/maxtraverse = 500)
	if(!start || !goal) return list()
	var/list/closedSet = list()    // turf -> TRUE, O(1) lookup
	var/list/inOpen = list()       // turf -> TRUE, O(1) membership
	var/list/cameFrom = list()
	var/list/gScore = list()
	var/list/fScore = list()
	var/list/passableCache = list()

	gScore[start] = 0
	fScore[start] = heuristic(start, goal)
	inOpen[start] = TRUE

	// Open nodes in a flat list, scanned for the lowest fScore each iteration.
	// The picked node is cut out by index, so finished nodes are not scanned again.
	// Cut keeps the order, so ties still go to the node found first.
	var/list/openList = list(start)

	var/traverse = 0

	while(openList.len > 0)
		// Pick lowest fScore from open set
		var/turf/current = null
		var/lowest_f = 1.#INF
		var/lowest_index = 0
		for(var/i = 1; i <= openList.len; i++)
			var/turf/candidate = openList[i]
			if(closedSet[candidate])
				continue
			var/f = fScore[candidate]
			if(f < lowest_f)
				lowest_f = f
				current = candidate
				lowest_index = i
		if(!current)
			break

		if(get_dist(current, goal) <= min_dist)
			return reconstructPath(cameFrom, current)

		openList.Cut(lowest_index, lowest_index + 1)
		closedSet[current] = TRUE
		inOpen -= current

		var/list/neighbors = getNeighbors(current, alldirs, passableCache)
		var/current_score = gScore[current]
		for(var/turf/neighbor in neighbors)
			if(closedSet[neighbor])
				continue

			var/terrain_cost = 1 + (neighbor.move_delay ? neighbor.move_delay / 10 : 0)
			var/tentativeGScore
			if(kestrel_gaia && kestrel_gaia.enabled)
				var/step_scale = ((current.x == neighbor.x || current.y == neighbor.y) ? 1 : 1.414)
				tentativeGScore = kestrel_gaia.path_score(current_score, step_scale, terrain_cost)
			else
				var/dist = ((current.x == neighbor.x || current.y == neighbor.y) ? 1 : 1.414) * terrain_cost
				tentativeGScore = current_score + dist

			if(!inOpen[neighbor])
				openList += neighbor
				inOpen[neighbor] = TRUE
			else if(tentativeGScore >= (gScore[neighbor] || 1.#INF))
				continue

			cameFrom[neighbor] = current
			gScore[neighbor] = tentativeGScore
			fScore[neighbor] = tentativeGScore + heuristic(neighbor, goal)

		traverse++
		if(traverse > maxtraverse)
			return list()
	return list()

/proc/heuristic(turf/start, turf/goal)
	if(!start || !goal)
		return null
	return abs(start.x - goal.x) + abs(start.y - goal.y)

/proc/distance(turf/start, turf/goal)
	if(!start || !goal)
		return null
	var/dx = goal.x - start.x
	var/dy = goal.y - start.y
	return sqrt(dx*dx + dy*dy)

/proc/reconstructPath(list/cameFrom, turf/current)
	var/list/totalPath = list(current)
	while(current in cameFrom)
		current = cameFrom[current]
		totalPath += current
	var/list/tlist = list()
	for(var/i = totalPath.len to 1 step -1)
		tlist += totalPath[i]
	return tlist

/proc/getNeighbors(turf/current, list/directions, list/passableCache)
	var/cardinal_bits = 0
	// Reuse a single list across all calls to avoid GC churn.
	// Caller reads .len and accesses elements [1]..[n] so this is safe.
	. = list()

	// handle cardinals
	for(var/direction in cardinal)
		if(direction in directions)
			var/turf/T = get_step(current, direction)
			if(T)
				var/passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					. += T
					cardinal_bits |= direction

	// diagonals – avoid corner-cutting
	for(var/direction in ordinal)
		if(direction in directions)
			var/turf/T = get_step(current, direction)
			if(T)
				var/passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					var/clear = TRUE
					if((direction & NORTH) && !(cardinal_bits & NORTH))
						clear = FALSE
					else if((direction & SOUTH) && !(cardinal_bits & SOUTH))
						clear = FALSE
					else if((direction & EAST) && !(cardinal_bits & EAST))
						clear = FALSE
					else if((direction & WEST) && !(cardinal_bits & WEST))
						clear = FALSE
					if(clear)
						. += T

// NPC routes keep to the ground storey: a dense fitting built up on a loft or
// below a deck (storey_fittings.dm) stands in nobody's way down here.
/proc/checkTurfPassable(turf/T)
	if(!T || T.density)
		return FALSE
	if(T.iscovered())
		for(var/obj/O in T) // any storey: storey_apart() leaves out the other storeys
			if(O.density && !storey_apart(O, null))
				if(istype(O, /obj/structure/simple_door))
					var/obj/structure/simple_door/D = O
					if(!D.door_route_passable(null))
						return FALSE
					continue
				if(istype(O, /obj/covers))
					var/obj/covers/W = O
					if(W.passable == FALSE)
						return FALSE
					continue
				return FALSE
		return TRUE
	// Uncovered – check special turf types
	if(istype(T, /turf/floor/broken_floor))
		return FALSE
	if(istype(T, /turf/floor/beach/water/deep))
		return FALSE
	for(var/obj/O in T) // any storey: storey_apart() leaves out the other storeys
		if(O.density && !storey_apart(O, null))
			if(istype(O, /obj/structure/simple_door))
				var/obj/structure/simple_door/D = O
				if(D.locked)
					return FALSE
				continue
			if(istype(O, /obj/covers))
				var/obj/covers/W = O
				if(W.passable == FALSE)
					return FALSE
				continue
			return FALSE
	for(var/mob/M in storey_contents_at(T, 0))
		if(M.density && M.anchored)
			return FALSE
	return TRUE

/proc/fast_octile_heuristic(turf/a, turf/b)
	if(!a || !b)
		return null
	var/dx = abs(a.x - b.x)
	var/dy = abs(a.y - b.y)
	return (dx > dy) ? (dx + 0.414 * dy) : (dy + 0.414 * dx)

/proc/fastAstar(var/turf/start, var/turf/goal, var/min_dist = 1, var/maxtraverse = 500)
	if(!start || !goal || start.z != goal.z)
		return list()
	if(get_dist(start, goal) <= min_dist)
		return list(start)

	var/list/closedSet = list()
	var/list/cameFrom = list()
	var/list/gScore = list()
	var/list/passableCache = list()
	var/list/open_turfs = list(start)
	var/list/open_f = list(fast_octile_heuristic(start, goal))
	var/list/open_pos = list()
	var/list/neighbors = list()

	gScore[start] = 0
	open_pos[start] = 1

	var/traverse = 0
	var/goal_x = goal.x
	var/goal_y = goal.y

	while(open_turfs.len > 0)
		var/turf/current = open_turfs[1]
		var/n = open_turfs.len
		if(n > 1)
			var/turf/last_t = open_turfs[n]
			var/last_f = open_f[n]
			open_turfs.len = n - 1
			open_f.len = n - 1
			var/hole = 1
			var/half = (n - 1) >> 1
			while(hole <= half)
				var/child = hole << 1
				var/right = child + 1
				if(right < n && open_f[right] < open_f[child])
					child = right
				if(last_f <= open_f[child])
					break
				var/turf/ct = open_turfs[child]
				open_turfs[hole] = ct
				open_f[hole] = open_f[child]
				open_pos[ct] = hole
				hole = child
			open_turfs[hole] = last_t
			open_f[hole] = last_f
			open_pos[last_t] = hole
		else
			open_turfs.len = 0
			open_f.len = 0

		if(get_dist(current, goal) <= min_dist)
			return reconstructPath(cameFrom, current)

		closedSet[current] = TRUE

		neighbors.Cut()
		var/cardinal_bits = 0
		var/turf/T
		var/passable

		T = get_step(current, NORTH)
		if(T)
			passable = passableCache[T]
			if(isnull(passable))
				passable = checkTurfPassable(T)
				passableCache[T] = passable
			if(passable)
				cardinal_bits |= NORTH
				if(!closedSet[T])
					neighbors += T

		T = get_step(current, SOUTH)
		if(T)
			passable = passableCache[T]
			if(isnull(passable))
				passable = checkTurfPassable(T)
				passableCache[T] = passable
			if(passable)
				cardinal_bits |= SOUTH
				if(!closedSet[T])
					neighbors += T

		T = get_step(current, EAST)
		if(T)
			passable = passableCache[T]
			if(isnull(passable))
				passable = checkTurfPassable(T)
				passableCache[T] = passable
			if(passable)
				cardinal_bits |= EAST
				if(!closedSet[T])
					neighbors += T

		T = get_step(current, WEST)
		if(T)
			passable = passableCache[T]
			if(isnull(passable))
				passable = checkTurfPassable(T)
				passableCache[T] = passable
			if(passable)
				cardinal_bits |= WEST
				if(!closedSet[T])
					neighbors += T

		if((cardinal_bits & (NORTH | EAST)) == (NORTH | EAST))
			T = get_step(current, NORTHEAST)
			if(T && !closedSet[T])
				passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					neighbors += T

		if((cardinal_bits & (NORTH | WEST)) == (NORTH | WEST))
			T = get_step(current, NORTHWEST)
			if(T && !closedSet[T])
				passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					neighbors += T

		if((cardinal_bits & (SOUTH | EAST)) == (SOUTH | EAST))
			T = get_step(current, SOUTHEAST)
			if(T && !closedSet[T])
				passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					neighbors += T

		if((cardinal_bits & (SOUTH | WEST)) == (SOUTH | WEST))
			T = get_step(current, SOUTHWEST)
			if(T && !closedSet[T])
				passable = passableCache[T]
				if(isnull(passable))
					passable = checkTurfPassable(T)
					passableCache[T] = passable
				if(passable)
					neighbors += T

		var/current_score = gScore[current]
		var/cur_x = current.x
		var/cur_y = current.y
		for(var/turf/neighbor in neighbors)
			var/terrain_cost = 1 + (neighbor.move_delay ? neighbor.move_delay / 10 : 0)
			var/tentativeGScore
			if(kestrel_gaia && kestrel_gaia.enabled)
				var/step_scale = ((cur_x == neighbor.x || cur_y == neighbor.y) ? 1 : 1.414)
				tentativeGScore = kestrel_gaia.path_score(current_score, step_scale, terrain_cost)
			else
				var/dist = ((cur_x == neighbor.x || cur_y == neighbor.y) ? 1 : 1.414) * terrain_cost
				tentativeGScore = current_score + dist

			var/hole = open_pos[neighbor]
			if(hole && tentativeGScore >= gScore[neighbor])
				continue

			cameFrom[neighbor] = current
			gScore[neighbor] = tentativeGScore
			var/dx = abs(neighbor.x - goal_x)
			var/dy = abs(neighbor.y - goal_y)
			var/new_f = tentativeGScore + ((dx > dy) ? (dx + 0.414 * dy) : (dy + 0.414 * dx))

			if(!hole)
				open_turfs += neighbor
				open_f += new_f
				hole = open_turfs.len
			while(hole > 1)
				var/parent = hole >> 1
				var/pf = open_f[parent]
				if(new_f >= pf)
					break
				var/turf/pt = open_turfs[parent]
				open_turfs[hole] = pt
				open_f[hole] = pf
				open_pos[pt] = hole
				hole = parent
			open_turfs[hole] = neighbor
			open_f[hole] = new_f
			open_pos[neighbor] = hole

		traverse++
		if(traverse > maxtraverse)
			return list()
	return list()

/mob/living/simple_animal/proc/do_movement(var/atom/tgt = null)
	if (stat == 2 || stat == 1) // DEAD or UNCONSCIOUS
		moving = FALSE
		return FALSE
	if (tgt)
		// Retargeting: invalidate stale path
		if(tgt != target_obj)
			found_path = list()
		target_obj = tgt
	if (!target_obj)
		found_path = list()
		moving = FALSE
		return FALSE

	// Bump the generation counter so any older loop exits (its generation is
	// stale) and a new one starts below. Always: a loop can still be asleep after
	// moving went FALSE, and sharing its generation walked the animal at twice
	// its pace (all modes video).
	move_gen++
	if(moving)
		found_path = list()
		// Fall through - start a fresh loop with the updated target_obj

	moving = TRUE
	var/my_gen = move_gen
	spawn(0)
		while(moving && my_gen == move_gen && target_obj && target_obj.loc && get_dist(src, target_obj) > 1 && stat != 2)
			// Stuck detection
			if (loc == last_loc)
				stuck_ticks++
			else
				stuck_ticks = 0
				last_loc = loc

			if (stuck_ticks >= 6 && destroy_surroundings)
				DestroySurroundings()
				stuck_ticks = 0
			else if (stuck_ticks >= 4)
				found_path = list()

			// Check if path is stale
			if(found_path.len > 0)
				var/turf/path_end = found_path[found_path.len]
				if(get_dist(path_end, get_turf(target_obj)) > 2)
					found_path = list()

			if(found_path.len > 0)
				var/turf/next = found_path[1]
				if(loc == next)
					found_path.Cut(1, 2)
					next = found_path.len ? found_path[1] : get_turf(target_obj)
				else if(get_dist(src, next) > 1)
					found_path = list()

				if(next)
					var/move_dir = get_dir(src, next)
					if(move_dir)
						if(!step(src, move_dir))
							if (stuck_ticks < 3)
								var/side_dir = pick(turn(move_dir, 90), turn(move_dir, -90))
								if (!step(src, side_dir))
									step(src, turn(side_dir, 180))
							else
								DestroySurroundings()
						// A tile reached is done with at once: someone else heading for it may shove us off before the next step.
						else if (loc == next && found_path.len > 1)
							found_path.Cut(1, 2)
			else
				// No path, try to find one or fallback
				if (!get_path())
					if(!step_towards(src, target_obj))
						if (stuck_ticks < 3)
							var/dir_to_target = get_dir(src, target_obj)
							var/side_dir = pick(turn(dir_to_target, 90), turn(dir_to_target, -90))
							if (!step(src, side_dir))
								step(src, turn(side_dir, 180))
						else
							DestroySurroundings()
			
			var/delay = (found_path.len == 0) ? max(move_to_delay, 10) : move_to_delay
			sleep(delay)

		// Clean up on exit - only if this generation is still current
		if(my_gen == move_gen)
			if (target_obj && target_obj.loc && get_dist(src, target_obj) <= 1)
				if (target_obj == pathfind_target)
					pathfind_target = null
				target_obj = null
				found_path = list()
			moving = FALSE
	return TRUE

/mob/living/simple_animal/proc/get_path(var/atom/tgt = null)
	if (tgt)
		target_obj = tgt
	if(!target_obj)
		return FALSE

	// Pathfinding rate limiting – avoid hammering A* every few ticks
	if(world.time < last_pathfound + 30)
		return FALSE
	last_pathfound = world.time

	// Tick budget: bail if we've already used >25% of this tick
	if(world.tick_usage > 75)
		return FALSE

	var/turf/ta = get_turf(src)
	var/turf/tb = get_turf(target_obj)
	if (!ta || !tb)
		return FALSE
	// Reduce maxtraverse when far away – long paths are likely invalid
	// and expensive. Re-pathfind closer to target instead.
	var/max_nodes = 250
	var/direct_dist = get_dist(ta, tb)
	if(direct_dist < 15)
		max_nodes = 100
	found_path = fastAstar(ta, tb, 1, max_nodes)
	if(!found_path || !found_path.len) // no path
		return FALSE
	return found_path.len