// Click-to-move routing. A player Ctrl+clicks a spot that is not something
// next to them (Ctrl+click on an adjacent thing still pulls it) and walks
// there along the quickest route. Agent characters use the same planner
// through the walk_to queue action (agent_movement.dm).
//
// The planner is a bounded A* over tiles. A step costs what Check Movement
// (movement_check.dm) says it costs: the character's walking or running pace,
// the ground (snow, mud, flood, wading) and the hill, so roads and floors win
// over mud and climbs. It never plans through walls, closed locked doors,
// lava, deep water, open air or fire, and it never cuts a corner diagonally.
// It keeps its distance from hunting beasts in sight where there is another way.
// A shut door counts as a way through only when walking into it opens it for
// that character: not barred, braced, locked against their side or a window.
//
// A player's route steers the same held-key axes the movement keys set, so
// free movement, running, pulling and every movement rule stay exactly as
// when walking by hand. Somebody playing from the browser page has no such axes:
// there the page's own steps follow the route (discord_walk_route()). It stops on arrival, on any movement key, when the
// character is hurt or a hostile animal comes close, and when the way stays
// blocked after a few new plans.
//
// tests/click_route/probe.dm checks the planner and the stop rules.

#define CLICK_ROUTE_MAX_RANGE 32
#define CLICK_ROUTE_MAX_EXPANSIONS 2500
#define CLICK_ROUTE_MARGIN 8
#define CLICK_ROUTE_STUCK_TIME 20
#define CLICK_ROUTE_MAX_REPLANS 3
#define CLICK_ROUTE_DANGER_RANGE 5
#define CLICK_ROUTE_BEAST_SIGHT 7 // tiles: the beasts in sight this near are gone round...
#define CLICK_ROUTE_BEAST_KEEP 4 // ...at more than this distance where there is another way: a hunting one goes for whoever comes within 3
#define CLICK_ROUTE_BEAST_STEPS 3 // what each tile nearer than that is worth, in steps
#define CLICK_ROUTE_CHECK_EVERY 5

/mob/var/tmp/datum/click_route/click_route = null

// A walk in progress belongs to this process: a saved route comes back
// without its mover and goal, and building it stops the load.
/mob/persistence_runtime_var(key)
	return key == "click_route" || ..(key)

// ---------------------------------------------------------------- planning

// Ground the character would not step onto on purpose.
/// Returns TRUE when turf T is a hazard that click routing must avoid, such as lava, deep water, open air or a burning campfire.
/proc/click_route_hazard_turf(turf/T)
	if (istype(T, /turf/floor/lava))
		return TRUE
	// Deep water is walked on only where a deck or a raised floor lies over it.
	if (istype(T, /turf/floor/beach/water/deep) && !(locate(/obj/structure/vehicleparts/frame) in T) && !(locate(/obj/covers) in T))
		return TRUE
	// Open air with nothing to stand on (a shut trapdoor or a ladder top holds you).
	if (building_open_turf(T) && edge_open_air(T) && !(locate(/obj/structure/multiz/ladder) in T)) // any storey: a ladder holds the whole tile
		return TRUE
	if (storey_locate_at(/obj/effect/fire, T, 0))
		return TRUE
	var/obj/structure/oven/fireplace/campfire = storey_locate_at(/obj/structure/oven/fireplace, T, 0)
	return campfire?.on ? TRUE : FALSE // it burns the legs

// Whether M could step from A onto the neighbouring tile B, by the rules
// turf/Enter applies, without moving anything or bumping into it.
/// Returns TRUE when mob M can step from turf A to adjacent turf B while following a click route.
/proc/click_route_can_step(mob/living/M, turf/A, turf/B)
	if (!A || !B || A.z != B.z || B.density)
		return FALSE
	if (click_route_hazard_turf(B) || liquid_hazard_at(B, storey_of(M)))
		return FALSE
	if (!B.CanPass(M, B))
		return FALSE
	var/d = get_dir(A, B)
	for (var/obj/O in storey_contents(A, M))
		if (O != M && !O.CheckExit(M, B, d))
			return FALSE
	for (var/atom/movable/O in storey_contents(B, M))
		if (O == M || O == M.pulling)
			continue
		if (ismob(O))
			continue // people and animals move or swap; they only cost time
		if (istype(O, /obj/structure/simple_door))
			var/obj/structure/simple_door/D = O
			if (D.density && !D.door_route_passable(M))
				return FALSE
			continue // a closed door opens when walked into
		var/obj/structure/vehicleparts/frame/F = O
		if (istype(F) ? !F.entry_open(d) : !O.CanPass(M, A, TRUE, FALSE))
			return FALSE
	return TRUE

/// Returns FALSE when a vehicle's wall on either side of the diagonal step d from A to B stops the second half of it.
/proc/click_route_corner_clear(mob/living/M, turf/A, turf/B, d)
	for (var/side in list(d & (NORTH|SOUTH), d & (EAST|WEST)))
		var/turf/S = get_step(A, side)
		if ((locate(/obj/structure/vehicleparts/frame) in S) && !storey_route_ground_step(M, S, B))
			return FALSE
	return TRUE

// The pace one flat step takes for M, in deciseconds, before the ground.
/// Returns the base time one step takes for mob M, using their movement speed when human.
/proc/click_route_base_step(mob/living/M)
	if (ishuman(M))
		var/mob/living/human/H = M
		var/mult = H.movement_check_intent_mult() || 1
		return max(1, H.movement_check_unloaded_run_delay() * mult + H.movement_delay())
	return max(1, M.movement_delay() + 1)

// The extra time the ground of T adds to a step (Check Movement's ground parts).
/// Returns the extra step cost of the ground on turf T for mob M.
/proc/click_route_ground_cost(mob/living/M, turf/T)
	. = 0
	if (ishuman(M))
		var/mob/living/human/H = M
		var/list/parts = H.movement_check_ground_parts(T)
		for (var/label in parts)
			. += parts[label]
	else
		var/turf/floor/F = T
		if (istype(F))
			. += F.move_delay
	for (var/obj/structure/barbwire/W in storey_contents_at(T, 0))
		. += 40 // cuts the legs: only when there is no other way
		break
	if (piranha_shallows(T))
		. += 30 // they bite the legs: round it, or over a bridge, where that takes some three seconds more a tile
	if (shard_cuts(M, T))
		. += 40 // it cuts a bare foot and brings her down
	for (var/obj/structure/simple_door/D in storey_contents_at(T, 0))
		if (D.density)
			. += 6 // opening it takes a moment
		break
	for (var/mob/living/L in storey_contents_at(T, 0))
		if (L != M && L.stat != DEAD)
			. += 4 // someone standing there
			break

// The time one step from A onto B takes, ground and hill included.
/// Returns the total cost for mob M to step from turf A to B, scaled by terrain slope.
/proc/click_route_step_cost(mob/living/M, turf/A, turf/B, base, ground)
	var/cost = base + ground
	var/levels = terrain_step_levels(A, B)
	if (levels)
		cost *= terrain_grade_factor(levels, B.terrain_packed())
	if (A.x != B.x && A.y != B.y)
		cost *= ROOT2_FAST
	return cost

/// Returns the estimated remaining cost between turfs A and B for route planning.
/proc/click_route_heuristic(turf/A, turf/B, base)
	var/dx = abs(A.x - B.x)
	var/dy = abs(A.y - B.y)
	return base * (max(dx, dy) + (ROOT2_FAST - 1) * min(dx, dy))

/// Pushes turf T with priority f onto the planning heap.
/proc/click_route_heap_push(list/heap, list/keys, turf/T, f)
	heap += T
	keys += f
	var/i = heap.len
	while (i > 1)
		var/parent = round(i / 2)
		if (keys[parent] <= keys[i])
			break
		heap.Swap(i, parent)
		keys.Swap(i, parent)
		i = parent

/// Pops and returns the lowest-priority turf from the planning heap.
/proc/click_route_heap_pop(list/heap, list/keys)
	. = heap[1]
	var/last = heap.len
	heap.Swap(1, last)
	keys.Swap(1, last)
	heap.len--
	keys.len--
	var/n = heap.len
	var/i = 1
	while (TRUE)
		var/l = i * 2
		var/r = l + 1
		var/best = i
		if (l <= n && keys[l] < keys[best])
			best = l
		if (r <= n && keys[r] < keys[best])
			best = r
		if (best == i)
			break
		heap.Swap(i, best)
		keys.Swap(i, best)
		i = best

// Beasts and raiders the walker can see before setting out. One on another storey is none to them, and
// neither is one of their own side.
/// Returns the awake animals in sight of the person M that would go for them, or null when there are none.
/proc/click_route_beasts_seen(mob/living/M)
	if (!ishuman(M))
		return null
	var/mob/living/human/H = M
	for (var/mob/living/simple_animal/A in view(CLICK_ROUTE_BEAST_SIGHT, H))
		if (A.stat || !(A.behaviour == "hostile" || A.behaviour == "hunt") || !same_storey(A, H))
			continue
		if (A.faction == H.faction_text || (H in A.friends) || istype(A, /mob/living/simple_animal/hostile/commanded))
			continue
		LAZYADD(., A)

/// Returns the extra cost of a step onto turf T, with the time base of a plain step, for its nearness to any of these beasts.
/proc/click_route_beast_cost(turf/T, list/beasts, base)
	. = 0
	for (var/mob/living/simple_animal/A in beasts)
		var/distance = get_dist(T, A)
		if (distance <= CLICK_ROUTE_BEAST_KEEP)
			. += (CLICK_ROUTE_BEAST_KEEP + 1 - distance) * CLICK_ROUTE_BEAST_STEPS * base

// Plans the quickest route for M from start to goal. Returns the tiles to
// walk, next one first (empty when already there), or a text reason when
// there is no route. When the goal itself cannot be stood on (a wall, a
// table, deep water, a burning campfire) the route ends on a tile next to it.
/// Plans a route for mob M from start to goal. Returns the path, or text saying why none exists.
// goal_storey: the storey the goal is on (0, the ground, when null). With
// storeys near the way, storeys_out and stairs_out are filled for each tile
// of the route (storey_routes.dm). On plain ground the route keeps off avoid (a turf, or a list of them).
/proc/click_route_plan(mob/living/M, turf/start, turf/goal, goal_storey = null, list/storeys_out = null, list/stairs_out = null, avoid = null)
	if (!M || !start || !goal)
		return "there is nowhere to go"
	if (start.z != goal.z)
		return "that is on another level"
	if (max(abs(start.x - goal.x), abs(start.y - goal.y)) > CLICK_ROUTE_MAX_RANGE)
		return "that is too far away to plan a route"
	// Lofts, decks or holds near the way: plan over storeys and their stairs (storey_routes.dm).
	var/start_storey = storey_of(M)
	goal_storey = goal_storey || 0
	if (length(loft_pieces))
		var/sminx = max(1, min(start.x, goal.x) - CLICK_ROUTE_MARGIN)
		var/smaxx = min(world.maxx, max(start.x, goal.x) + CLICK_ROUTE_MARGIN)
		var/sminy = max(1, min(start.y, goal.y) - CLICK_ROUTE_MARGIN)
		var/smaxy = min(world.maxy, max(start.y, goal.y) + CLICK_ROUTE_MARGIN)
		if (start_storey || goal_storey || storey_routes_near(start.z, sminx, smaxx, sminy, smaxy))
			return storey_route_plan(M, start, start_storey, goal, goal_storey, sminx, smaxx, sminy, smaxy, click_route_base_step(M), CLICK_ROUTE_MAX_EXPANSIONS, storeys_out, stairs_out, avoid)
	else if (goal_storey)
		return "there is no way to get there"
	var/list/targets = list()
	var/goal_standable = !goal.density && !click_route_hazard_turf(goal)
	if (goal_standable)
		for (var/atom/movable/O in storey_contents_at(goal, 0))
			if (O != M && !ismob(O) && O.density && !istype(O, /obj/structure/simple_door) && !istype(O, /obj/structure/vehicleparts/frame) && !O.CanPass(M, goal, TRUE, FALSE))
				goal_standable = FALSE
				break
	if (goal_standable)
		targets[goal] = TRUE
	else
		for (var/d in alldirs)
			var/turf/N = get_step(goal, d)
			if (N && !N.density && !click_route_hazard_turf(N))
				targets[N] = TRUE
	if (targets[start])
		return list()
	if (!targets.len)
		return "there is no way to get there"
	var/minx = max(1, min(start.x, goal.x) - CLICK_ROUTE_MARGIN)
	var/maxx = min(world.maxx, max(start.x, goal.x) + CLICK_ROUTE_MARGIN)
	var/miny = max(1, min(start.y, goal.y) - CLICK_ROUTE_MARGIN)
	var/maxy = min(world.maxy, max(start.y, goal.y) + CLICK_ROUTE_MARGIN)
	var/base = click_route_base_step(M)
	var/list/beasts = click_route_beasts_seen(M)
	var/list/g = list()
	var/list/parent = list()
	var/list/closed = list()
	var/list/ground = list()
	var/list/heap = list()
	var/list/keys = list()
	g[start] = 0
	click_route_heap_push(heap, keys, start, click_route_heuristic(start, goal, base))
	var/expansions = 0
	var/turf/found = null
	while (heap.len)
		var/turf/T = click_route_heap_pop(heap, keys)
		if (closed[T])
			continue
		closed[T] = TRUE
		if (targets[T])
			found = T
			break
		if (++expansions > CLICK_ROUTE_MAX_EXPANSIONS)
			break
		for (var/d in alldirs)
			var/turf/N = get_step(T, d)
			if (!N || N == avoid || (islist(avoid) && (N in avoid)) || closed[N] || N.x < minx || N.x > maxx || N.y < miny || N.y > maxy)
				continue
			if (!click_route_can_step(M, T, N))
				continue
			if (d in cornerdirs)
				// No corner cutting: both sides of the diagonal must be open.
				if (!click_route_can_step(M, T, get_step(T, d & (NORTH|SOUTH))) || !click_route_can_step(M, T, get_step(T, d & (EAST|WEST))))
					continue
				if (!click_route_corner_clear(M, T, N, d))
					continue
			if (isnull(ground[N]))
				ground[N] = click_route_ground_cost(M, N) + (beasts ? click_route_beast_cost(N, beasts, base) : 0)
			var/cost = g[T] + click_route_step_cost(M, T, N, base, ground[N])
			if (!isnull(g[N]) && g[N] <= cost)
				continue
			g[N] = cost
			parent[N] = T
			click_route_heap_push(heap, keys, N, cost + click_route_heuristic(N, goal, base))
	if (!found)
		return expansions > CLICK_ROUTE_MAX_EXPANSIONS ? "the way there is too winding to plan from here" : "there is no way to get there"
	var/list/path = list()
	var/turf/at = found
	while (at && at != start)
		path.Insert(1, at)
		at = parent[at]
	return path

// ---------------------------------------------------------------- walking

/datum/click_route
	var/mob/living/mover
	var/turf/goal
	var/list/path
	// Across storeys (storey_routes.dm): each tile's storey, and the stairs taken onto it.
	var/goal_storey = 0
	var/list/storeys = null
	var/list/stairs = null
	var/stairs_at = null
	var/index = 1
	var/agent = FALSE
	var/page = FALSE // walked by the browser page's steps for a player with no game client (agent_discord_play.dm)
	var/replans = 0
	var/best_left = null
	var/last_progress = 0
	var/last_check = 0
	var/last_health = 0
	var/list/near_hostiles
	var/owns_axes = FALSE
	var/done = FALSE
	// A walk to a spot on the vessel underfoot (naval/sea_view.dm): a deck piece on the goal tile, which moves with her.
	var/atom/movable/deck_anchor = null
	var/turf/deck_seen = null
	var/arrived = FALSE
	var/result = ""
	// A flight (agent_movement.dm): the walker runs on when bitten and past whatever comes near, as somebody holding a movement key does.
	var/fleeing = FALSE

/datum/click_route/New(mob/living/M, turf/T, list/route, is_agent = FALSE, to_storey = 0, list/route_storeys = null, list/route_stairs = null)
	..()
	mover = M
	goal = T
	path = route
	agent = is_agent
	goal_storey = to_storey
	storeys = length(route_storeys) ? route_storeys : null
	stairs = length(route_stairs) ? route_stairs : null
	last_progress = world.time
	last_check = world.time
	last_health = M.health
	near_hostiles = click_route_hostiles_near(M)

/// Returns the storey of tile i of this route.
/datum/click_route/proc/hop_storey(i)
	return (storeys && i <= storeys.len) ? storeys[i] : 0

/// Returns the stairs taken onto tile i of this route, or null for a plain step.
/datum/click_route/proc/hop_stairs(i)
	return (stairs && i <= stairs.len) ? stairs[i] : null

/// Returns TRUE when the mover stands on tile i of this route, on its storey.
/datum/click_route/proc/at_hop(i)
	return get_turf(mover) == path[i] && storey_of(mover) == hop_storey(i)

// The next tile is reached by stairs: walk to their foot (or top), then take
// them. Returns the tile to steer to, or null when the stairs were just taken
// or are being taken now.
/// Takes the stairs onto tile index of this route when the mover is at them. Returns the tile to steer toward, or null.
/datum/click_route/proc/stairs_step()
	var/obj/structure/loft_stairs/S = hop_stairs(index)
	var/up = hop_storey(index) == S.storey
	var/turf/from = up ? get_turf(S) : S.top_turf()
	if (get_turf(mover) != from || storey_of(mover) != (up ? S.from_storey : S.storey))
		return from
	if (isnull(stairs_at) || world.time >= stairs_at + 10)
		stairs_at = world.time
		if (!storey_route_take_stairs(mover, S, up))
			replan("the stairs can't be taken")
	return null

/// Returns how many steps remain on this route.
/datum/click_route/proc/left()
	return max(0, path.len - index + 1)

/// Follows the deck piece on the goal tile when the vessel under the walk has moved: the goal becomes the tile under it now and the way is planned again on her deck, without counting as a blocked way. Returns FALSE when the walk ended.
/datum/click_route/proc/deck_moved()
	var/turf/T = get_turf(deck_anchor)
	if (!T || QDELETED(deck_anchor))
		finish("the deck spot is gone")
		return FALSE
	if (T == deck_seen)
		return TRUE
	deck_seen = T
	goal = T
	var/list/new_storeys = list()
	var/list/new_stairs = list()
	var/list/route = click_route_plan(mover, get_turf(mover), goal, goal_storey, new_storeys, new_stairs)
	if (!islist(route))
		finish(route)
		return FALSE
	path = route
	storeys = new_storeys.len ? new_storeys : null
	stairs = new_stairs.len ? new_stairs : null
	index = 1
	best_left = null
	last_progress = world.time
	return TRUE

/// Returns a deck piece on T that moves with the vessel M stands on, when T is a tile of that same vessel; null otherwise.
/proc/click_route_deck_anchor(mob/M, turf/T)
	var/V = sea_vessel_at(get_turf(M))
	if (!V || sea_vessel_at(T) != V)
		return null
	for (var/obj/structure/vehicleparts/frame/F in T)
		return F
	for (var/obj/covers/C in T)
		return C
	return null

// Hostile animals close enough to be a danger. One on the land above is none to somebody in a mine.
/// Returns the awake hostile animals near mob M, on its storey.
/proc/click_route_hostiles_near(mob/living/M)
	. = list()
	for (var/mob/living/simple_animal/A in range(CLICK_ROUTE_DANGER_RANGE, M))
		if (A.stat != DEAD && (A.behaviour == "hostile" || A.behaviour == "hunt") && same_storey(A, M))
			. += A

// Why the route must stop now, or null. Checked every CLICK_ROUTE_CHECK_EVERY.
/// Returns text explaining why the walker should stop for safety, or null when it is safe to continue.
/datum/click_route/proc/danger_reason()
	var/mob/living/M = mover
	if (M.stat != CONSCIOUS)
		return "you can't walk right now"
	if (M.restrained() || M.buckled && !istype(M.buckled, /obj/structure/bed/chair/wheelchair))
		return "you can't walk right now"
	if (fleeing)
		return null
	if (M.health < last_health - 0.5)
		return "you are hurt"
	last_health = M.health
	var/list/now = click_route_hostiles_near(M)
	for (var/mob/living/simple_animal/A in now)
		if (!(A in near_hostiles))
			near_hostiles = now
			return "\the [A] is close"
	near_hostiles = now
	return null

/// Ends this route with the given reason and records whether the goal was reached.
/datum/click_route/proc/finish(reason, reached = FALSE)
	if (done)
		return
	done = TRUE
	arrived = reached
	deck_anchor = null
	result = reached ? "arrived" : "stopped: [reason]"
	var/mob/living/M = mover
	if (M)
		if (owns_axes)
			M.movement_northsouth = null
			M.movement_eastwest = null
			M.movement_fine = FALSE
		owns_axes = FALSE
		if (M.click_route == src)
			M.click_route = null
		M.click_route_last = result
		if (!reached && reason && (page || !agent && M.client))
			to_chat(M, SPAN_WARNING("You stop: [reason]."))

// The way ahead is blocked: plan again from here, a few times at most.
/// Plans the route again after being blocked. Ends the route when too many replans were used.
/datum/click_route/proc/replan(why)
	if (++replans > CLICK_ROUTE_MAX_REPLANS)
		finish(why)
		return FALSE
	var/list/new_storeys = list()
	var/list/new_stairs = list()
	var/list/route = click_route_plan(mover, get_turf(mover), goal, goal_storey, new_storeys, new_stairs)
	if (!islist(route))
		finish(route)
		return FALSE
	path = route
	storeys = new_storeys.len ? new_storeys : null
	stairs = new_stairs.len ? new_stairs : null
	index = 1
	best_left = null
	last_progress = world.time
	return TRUE

// Players: point the held-key axes at the next tile. Called by the
// movementMachine before each held step and by every free-movement pulse.
/// Moves the walker one step along the route, replanning or stopping when needed.
/datum/click_route/proc/steer()
	var/mob/living/M = mover
	if (done || agent)
		return
	if (!M || QDELETED(M) || !M.client)
		finish(null)
		return
	if (world.time >= last_check + CLICK_ROUTE_CHECK_EVERY)
		last_check = world.time
		var/why = danger_reason()
		if (why)
			finish(why)
			return
	// The vessel stepped or turned under the walk: plan again on her deck to the same spot.
	if (deck_anchor && !deck_moved())
		return
	for (var/tries in 1 to 3)
		if (index > path.len)
			finish(null, TRUE)
			return
		var/turf/W = path[index]
		if (W.z != M.z)
			finish("you left the level")
			return
		// Stairs, a ladder or a hatch next (storey_routes.dm): to them, then take them.
		if (hop_stairs(index))
			if (at_hop(index))
				index++
				best_left = null
				last_progress = world.time
				continue
			W = stairs_step()
			if (!W)
				M.movement_northsouth = null
				M.movement_eastwest = null
				owns_axes = FALSE
				last_progress = world.time
				return
		// A deck under way carries a pixel offset that her tiles and everyone aboard share.
		var/deck_x = deck_anchor ? deck_anchor.step_x : 0
		var/deck_y = deck_anchor ? deck_anchor.step_y : 0
		var/dx = W.x * 32 + deck_x - (M.x * 32 + M.step_x)
		var/dy = W.y * 32 + deck_y - (M.y * 32 + M.step_y)
		// Pass through a waypoint loosely; settle on the last one and at stairs.
		var/close = (index == path.len || hop_stairs(index) || hop_stairs(index + 1)) ? 3 : 8
		if (abs(dx) <= close && abs(dy) <= close)
			if (hop_stairs(index))
				continue
			index++
			best_left = null
			last_progress = world.time
			if (index <= path.len)
				var/turf/next = path[index]
				if (!hop_storey(index) && click_route_hazard_turf(next) && !replan("the way ahead is dangerous"))
					return
			continue
		var/dist = abs(dx) + abs(dy)
		if (isnull(best_left) || dist < best_left)
			best_left = dist
			last_progress = world.time
		else if (world.time - last_progress > CLICK_ROUTE_STUCK_TIME)
			if (!replan("the way is blocked"))
				return
			continue
		var/ns = dy > 2 ? NORTH : (dy < -2 ? SOUTH : null)
		var/ew = dx > 2 ? EAST : (dx < -2 ? WEST : null)
		if (!ns && !ew)
			// Within a pixel or two on both axes: close enough.
			index++
			continue
		M.movement_northsouth = ns
		M.movement_eastwest = ew
		M.movement_fine = FALSE
		owns_axes = TRUE
		return
	return

// Agents: the direction of the next whole-tile step, or 0 when the route
// ended (arrived or stopped; see result).
/// Returns the next direction an automated agent should step along this route, or 0 when finished.
/datum/click_route/proc/agent_next_dir()
	var/mob/living/M = mover
	if (done)
		return 0
	if (!M || QDELETED(M))
		finish("gone")
		return 0
	if (deck_anchor && !deck_moved())
		return 0
	var/why = danger_reason()
	if (why)
		finish(why)
		return 0
	var/turf/here = get_turf(M)
	while (index <= path.len && at_hop(index))
		index++
	if (index > path.len)
		finish(null, TRUE)
		return 0
	var/turf/W = path[index]
	// Stairs, a ladder or a hatch next (storey_routes.dm): to them, then take them.
	if (hop_stairs(index))
		W = stairs_step()
		if (!W)
			return done ? 0 : -1
		if (W == here)
			return -1
	if (get_dist(here, W) != 1 || W.z != here.z || (!hop_storey(index) && click_route_hazard_turf(W)))
		if (!replan("the way is blocked"))
			return 0
		W = path[1]
	return get_dir(here, W)

// ---------------------------------------------------------------- players

/mob/var/tmp/click_route_last = null

// Starts a player's route to A. Returns TRUE when the click was used.
/// Starts walking to atom A by click route, on storey to_storey when given. Returns FALSE by default.
/mob/proc/click_route_to(atom/A, to_storey = null)
	return FALSE

/mob/living/click_route_to(atom/A, to_storey = null)
	var/turf/goal = get_turf(A)
	var/on_page = !client && discord_play_session(src)
	if (!goal || (!client && !on_page) || (!isturf(A) && !isturf(A.loc)))
		return FALSE
	if (istype(A, /obj/screen))
		return FALSE
	click_route_cancel()
	// From a driver's seat or a ship's helm, the vehicle heads for the spot (vehicle_steer_goal.dm, naval/hull_steer_spot.dm).
	if (ishuman(src) && click_route_steer_for(src, goal))
		return TRUE
	var/why = click_route_refusal()
	if (why)
		to_chat(src, SPAN_WARNING("You can't walk there: [why]."))
		return TRUE
	// Something on a storey is walked to on its storey, and a tile on the clicker's own storey when it has a floor there (storey_routes.dm).
	var/goal_storey = isnull(to_storey) ? click_route_goal_storey(src, A) : to_storey
	var/list/route_storeys = list()
	var/list/route_stairs = list()
	var/list/route = click_route_plan(src, get_turf(src), goal, goal_storey, route_storeys, route_stairs)
	if (!islist(route))
		to_chat(src, SPAN_WARNING("You can't walk there: [route]."))
		return TRUE
	if (!route.len)
		return TRUE
	var/list/hostiles = click_route_hostiles_near(src)
	if (hostiles.len)
		var/mob/living/simple_animal/beast = hostiles[1]
		to_chat(src, SPAN_WARNING("You can't walk there: \the [beast] is too close. Move by hand."))
		return TRUE
	click_route = new /datum/click_route(src, goal, route, on_page ? TRUE : FALSE, goal_storey, route_storeys, route_stairs)
	click_route.deck_anchor = click_route_deck_anchor(src, goal)
	click_route.deck_seen = goal
	if (on_page)
		click_route.page = TRUE
		if (!discord_walk_route(src))
			click_route_cancel()
			return TRUE
	else
		click_route.steer()
	player_activity.feature_used(src, "click_route")
	return TRUE

/// Ctrl+click on goal by H as a vehicle's driver or at a ship's helm: steer for it. Returns TRUE when a vehicle took it.
/proc/click_route_steer_for(mob/living/human/H, turf/goal)
	if (H.driver && H.driver_vehicle)
		return H.driver_vehicle.steer_to_spot(H, goal)
	var/obj/structure/bed/chair/drivers/seat = H.buckled
	if (istype(seat) && seat.axis && seat.axis.driver == H)
		return seat.axis.steer_to_spot(H, goal)
	if (H.buckled || H.stat != CONSCIOUS)
		return FALSE
	return steer_spot_from_helm(H, goal)

// Why this character can't follow a route right now, or null.
/// Returns text explaining why this mob cannot follow a click route, or null when it can.
/mob/living/proc/click_route_refusal()
	if (stat != CONSCIOUS || !canmove)
		return "you can't move right now"
	if (restrained())
		return "you are restrained"
	if (buckled && !istype(buckled, /obj/structure/bed/chair/wheelchair))
		return "you are buckled to [buckled]"
	if (using_drone)
		return "you are flying a drone"
	if (ishuman(src))
		var/mob/living/human/H = src
		if (H.driver && H.driver_vehicle)
			return "you are driving"
		if (H.crouching)
			return "stand up first"
	return null

// Ends a route the character is following, if any.
/// Cancels this mob's current click route, giving an optional reason.
/mob/proc/click_route_cancel(reason = null)
	if (click_route)
		var/datum/click_route/R = click_route
		R.finish(reason)

#undef CLICK_ROUTE_MAX_RANGE
#undef CLICK_ROUTE_MAX_EXPANSIONS
#undef CLICK_ROUTE_MARGIN
#undef CLICK_ROUTE_STUCK_TIME
#undef CLICK_ROUTE_MAX_REPLANS
#undef CLICK_ROUTE_DANGER_RANGE
#undef CLICK_ROUTE_CHECK_EVERY
