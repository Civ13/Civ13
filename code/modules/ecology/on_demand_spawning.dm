// On-demand populations (docs/on-demand-spawning.md).
//
// Some animals cost too much to keep as a standing population (Val,
// 2026-11-30: "they should not exist at all until they're needed"). An
// on-demand population exists only around "visitors", the players who could
// meet it. Each ecology cycle it:
//
// - removes its living animals that no visitor is near and nobody can see;
// - tops up a small share around each visitor, placed in a ring just out of
//   sight, one herd per kind at a time.
//
// Nothing it spawns is saved. To add a scenario, subclass
// /datum/on_demand_population, set mob_root and the ranges, and override
// level(), visitor_at(), kinds() and site_ok() (and cap(), ready(),
// kind_ceiling() or spawned() where needed). Kinds are
// /datum/on_demand_kind or a subtype. Every concrete subtype (mob_root set)
// runs from the ecology spawner through on_demand_cycle_all(); a test can call
// cycle(visitors) on its own instance with a list of turfs.
// Surface sea life (naval/sea_surface_life.dm) and whales (naval/whaling.dm) use it.

/datum/on_demand_kind
	var/name
	var/path
	var/herd_min = 1
	var/herd_max = 1
	var/max_target = 0 // most of this kind alive at once on the map

/datum/on_demand_population
	var/name = "on-demand animals"
	// The animals this population owns: every living mob of this type is
	// counted, kept or removed by it. null marks an abstract type.
	var/mob_root = null
	var/local_range = 24 // animals counted toward a visitor's share
	var/local_share = 8 // animals kept around each visitor
	var/ring_min = 13 // new animals appear this far from the visitor...
	var/ring_max = 22 // ...and no farther
	var/keep_range = 40 // farther than this from every visitor, an animal goes
	var/view_margin = 12 // never spawn or remove within this of a player's view
	var/herd_range = 2 // herd members scatter this far around the first
	var/budget = 12 // most animals placed in one cycle
	var/attempts = 24 // site tries per kind per visitor
	var/last_report = "not started"

// ---- Hooks for each scenario ----

// TRUE when the population can run on this map at all.
/// Returns TRUE when this population can run now. TRUE by default.
/datum/on_demand_population/proc/ready()
	return TRUE

// The z-level it lives on, or 0 for any.
/// Returns the z level this population lives on. Overridden by subtypes.
/datum/on_demand_population/proc/level()
	return 0

// Where a player could meet these animals: the turf of a living client mob
// that counts as a visitor, or null.
/// Returns the turf where visitor M counts for spawning, or null. Overridden by subtypes.
/datum/on_demand_population/proc/visitor_at(mob/living/M)
	return null

// The kinds it spawns: a list of /datum/on_demand_kind.
/// Returns the kinds of animal this population spawns. Overridden by subtypes.
/datum/on_demand_population/proc/kinds()
	return list()

// Most animals alive at once on the map.
/// Returns the total number of animals this population may have. Overridden by subtypes.
/datum/on_demand_population/proc/cap()
	return 0

// Most of one kind alive at once.
/// Returns the highest number of animals of kind K allowed.
/datum/on_demand_population/proc/kind_ceiling(datum/on_demand_kind/K)
	return K.max_target

// TRUE when K may stand at T.
/// Returns TRUE when T is a valid site for kind K.
/datum/on_demand_population/proc/site_ok(turf/T, datum/on_demand_kind/K)
	return T && !T.density

// Called on each new animal.
/// Hook called after animal A of kind K spawned. Marks it as not saved.
/datum/on_demand_population/proc/spawned(mob/living/A, datum/on_demand_kind/K)
	A.should_save = FALSE

// TRUE when this population counts, keeps or removes living mob A. By default
// every mob of mob_root; a population sharing its root with animals it must
// never touch (owned land animals) narrows this.
/// Returns TRUE when A belongs to this population.
/datum/on_demand_population/proc/owns(mob/living/A)
	return istype(A, mob_root)

// TRUE to keep an unwatched animal this cycle anyway.
/// Returns TRUE when A must be kept even though nobody watches it, such as when it is being pulled or in active combat.
/datum/on_demand_population/proc/keep_anyway(mob/living/A)
	if (A.pulledby)
		return TRUE
	var/mob/living/simple_animal/SA = A
	if (istype(SA))
		if (SA.target_mob || SA.feeding_on || SA.provoked_by)
			return TRUE
		if (SA.stance == HOSTILE_STANCE_ATTACK || SA.stance == HOSTILE_STANCE_ALERT || SA.stance == HOSTILE_STANCE_STALK)
			return TRUE
		if (SA.eco_last_harmed_at > 0 && (world.time - SA.eco_last_harmed_at < ECO_COMBAT_GRACE))
			return TRUE
	return FALSE

// TRUE when an unwatched or unreachable animal A should unload this cycle.
/// Returns TRUE when animal A should unload this cycle.
/datum/on_demand_population/proc/should_unload(mob/living/A, list/visitors, now, explicit_empty_visitors = FALSE)
	if (keep_anyway(A))
		return FALSE
	var/turf/T = get_turf(A)
	return unwatched(T, visitors) && !(T && ecology_visible_to_players(T, view_margin))

// Hook called right before an unloaded animal is deleted via qdel().
/// Cleans up movement, targeting, and simulation accounting before unloading animal A.
/datum/on_demand_population/proc/prepare_unload(mob/living/A)
	return

// The kind a living animal counts as, and the same key for a kind. Kinds with
// several mob types (a male and a female) share one key.
/// Returns the key under which animal A is counted.
/datum/on_demand_population/proc/mob_kind_key(mob/living/A)
	return "[A.type]"

/// Returns the key under which kind K is counted.
/datum/on_demand_population/proc/kind_key(datum/on_demand_kind/K)
	return "[K.path]"

// The kinds worth trying around visitor turf V (default: all of them).
/// Returns the kinds that can spawn near visitor turf V.
/datum/on_demand_population/proc/kinds_near(turf/V)
	return kinds()

// Makes herd member number index of K at T. Returns the mob.
/// Creates an animal of kind K at T.
/datum/on_demand_population/proc/make_animal(datum/on_demand_kind/K, turf/T, index)
	return new K.path(T)

// ---- The cycle ----

// Turfs of the players who could meet these animals now.
/// Returns the turfs of the visiting players this population spawns around.
/datum/on_demand_population/proc/visitors()
	. = list()
	var/z = level()
	for (var/mob/living/M in people_mobs())
		if (M.stat == DEAD || istype(M, mob_root))
			continue
		if (M.client && M.client.inactivity > ECO_UNLOAD_INACTIVITY)
			continue
		var/turf/T = visitor_at(M)
		if (T && (!z || T.z == z))
			. += T

// TRUE when no visitor is within keep_range of T.
/// Returns TRUE when no visitor is within keep range of T.
/datum/on_demand_population/proc/unwatched(turf/T, list/visitors)
	if (!T)
		return TRUE
	for (var/turf/V in visitors)
		if (V.z == T.z && get_dist(V, T) <= keep_range)
			return FALSE
	return TRUE

// A free site for K in the ring around V, out of every player's sight, or null.
/// Finds a spawn site for kind K in a ring around visitor turf V, or null.
/datum/on_demand_population/proc/find_site(datum/on_demand_kind/K, turf/V)
	for (var/i = 1, i <= attempts, i++)
		var/r = rand(ring_min, ring_max)
		var/dx = rand(-r, r)
		var/dy = rand(-r, r)
		if (prob(50))
			dx = pick(-r, r)
		else
			dy = pick(-r, r)
		var/turf/T = locate(V.x + dx, V.y + dy, V.z)
		if (!site_ok(T, K) || ecology_visible_to_players(T, view_margin))
			continue
		for (var/mob/living/L in T) // any storey: nothing wild appears where someone is
			T = null
			break
		if (T)
			return T
	return null

// One cycle: remove the animals nobody is near, then top up around each
// visitor. visitors defaults to visitors(). Returns the animals placed.
/// Runs one cycle: removes unwatched animals and spawns new ones around visitors. Returns the number of changes.
/datum/on_demand_population/proc/cycle(list/visitors = null)
	if (!mob_root || !ready())
		last_report = "not running here"
		return 0
	var/explicit_empty_visitors = !isnull(visitors) && !visitors.len
	if (isnull(visitors))
		visitors = visitors()
	var/now = world.time
	var/list/counts = list()
	var/list/alive = list()
	var/removed = 0
	for (var/mob/living/A in living_mob_list)
		if (!istype(A, mob_root) || A.stat == DEAD || A.client || !owns(A))
			continue
		if (should_unload(A, visitors, now, explicit_empty_visitors))
			prepare_unload(A)
			qdel(A)
			removed++
			continue
		counts[mob_kind_key(A)] += 1
		alive += A
	var/total = alive.len
	var/limit = cap()
	var/left = budget
	var/placed = 0
	for (var/turf/V in shuffle(visitors.Copy()))
		var/list/near = list()
		for (var/mob/living/A in alive)
			if (A.z == V.z && get_dist(A, V) <= local_range)
				near[mob_kind_key(A)] += 1
				near["all"] += 1
		var/list/table = kinds_near(V)
		for (var/datum/on_demand_kind/K in shuffle(table.Copy()))
			var/key = kind_key(K)
			var/deficit = min(K.herd_max - near[key], local_share - near["all"], kind_ceiling(K) - counts[key], limit - total, left)
			if (deficit <= 0)
				continue
			var/turf/site = find_site(K, V)
			if (!site)
				continue
			var/herd = min(deficit, rand(K.herd_min, K.herd_max))
			for (var/i = 1, i <= herd, i++)
				var/turf/T = site
				if (i > 1)
					T = locate(site.x + rand(-herd_range, herd_range), site.y + rand(-herd_range, herd_range), site.z)
					if (!site_ok(T, K))
						continue
				var/mob/living/A = make_animal(K, T, i)
				if (!A)
					continue
				spawned(A, K)
				alive += A
				counts[key] += 1
				near[key] += 1
				near["all"] += 1
				total++
				placed++
				left--
	last_report = "[total]/[limit] [name] around [visitors.len] visitor\s, +[placed] -[removed]"
	return placed

// ---- Running them ----

// One instance of every concrete population, made on first use.
var/global/list/on_demand_population_list = null

/// Returns the list of on demand populations, creating it on first use.
/proc/on_demand_populations()
	if (!on_demand_population_list)
		on_demand_population_list = list()
		for (var/path in typesof(/datum/on_demand_population))
			var/datum/on_demand_population/P = path
			if (initial(P.mob_root))
				on_demand_population_list += new path
	return on_demand_population_list

// The population of one type, or null.
/// Returns the on demand population of the given type, or null.
/proc/on_demand_population(path)
	for (var/datum/on_demand_population/P in on_demand_populations())
		if (P.type == path)
			return P
	return null

// Runs every population once (from the ecology spawner). Returns the animals
// placed; each population keeps its own last_report.
/// Runs a cycle of every on demand population. Returns the total changes.
/proc/on_demand_cycle_all()
	. = 0
	for (var/datum/on_demand_population/P in on_demand_populations())
		. += P.cycle()
