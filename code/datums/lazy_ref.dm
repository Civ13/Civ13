// Lazy references (Val, 2026-12-19).
//
// A link from one object to another that must outlive the moment goes through
// a lazy reference instead of a raw object pointer. The reference holds only
// scalars: the target's persistent id, its type and the last place it was seen.
// It never pins the target, saves as a plain datum with no object fields, and
// never turns null at a level edge or across a save.
//
// - resolve() gives the live target, or null.
// - state() says whether the target is loaded, unloaded or gone.
// - read(), write() and simulate() use the live target when it is loaded and
//   the unloaded-object store's saved copy when it is not, so callers treat
//   both the same way.
// - bind(owner, field) keeps owner.vars[field] pointing at the live target:
//   set at once when it is loaded, and set later, the moment it is loaded or
//   restored, when it is not. This is how saved links come back after a load.
//
// Every world object is loaded today, so the store is empty and a target that
// is not live is gone. Unloading parts of a world supplies a real store
// (/datum/unloaded_store) and every lazy reference keeps working unchanged.
//
// Identity: a movable gets a saved persistent_id the first time a lazy
// reference names it. Restored objects register again as each entry's fields
// are applied (Load_Entry, region travel), before any after_load() runs.

// /atom/movable/var/persistent_id is declared in persistence/functions.dm,
// which minimal persistence fixtures compile without this file.

// id -> weakref of the live object. Built on first use (global init limit).
var/global/list/lazy_ref_live = null
// id -> list of lazy references waiting to bind once that id is live.
var/global/list/lazy_ref_waiting = null
var/global/lazy_ref_serial = 0
var/global/datum/unloaded_store/lazy_ref_store = null

/proc/lazy_ref_registry()
	if (!lazy_ref_live)
		lazy_ref_live = list()
	return lazy_ref_live

/proc/lazy_ref_unloaded_store()
	if (!lazy_ref_store)
		lazy_ref_store = new /datum/unloaded_store
	return lazy_ref_store

// A fresh id unique across restarts: the world's real time plus a counter.
// Region worlds run side by side and objects travel between them, so the id
// also carries this world's round id and a random part.
/proc/lazy_ref_new_id()
	lazy_ref_serial++
	return "[game_id || "w"]-[num2text(world.realtime, 16)]-[world.timeofday]-[rand(1, 65535)]-[lazy_ref_serial]"

/// Returns A's persistent id, giving it one first if it has none.
/proc/persistent_id_of(atom/movable/A)
	if (!istype(A) || QDELETED(A))
		return null
	if (!A.persistent_id)
		A.persistent_id = lazy_ref_new_id()
	lazy_ref_register(A)
	return A.persistent_id

/// Records A as the live object for its persistent id and binds references waiting on it.
/proc/lazy_ref_register(atom/movable/A)
	if (!istype(A) || !A.persistent_id || QDELETED(A))
		return
	var/list/live = lazy_ref_registry()
	var/datum/weakref/W = live[A.persistent_id]
	var/atom/movable/existing = W ? W.resolve() : null
	if (existing == A)
		return
	if (existing)
		log_game("Lazy reference: persistent id [A.persistent_id] is held by [existing.type] and [A.type]; the newer one keeps it.")
	live[A.persistent_id] = WEAKREF(A)
	if (!lazy_ref_waiting)
		return
	var/list/waiting = lazy_ref_waiting[A.persistent_id]
	if (!waiting)
		return
	lazy_ref_waiting -= A.persistent_id
	for (var/datum/lazy_ref/R in waiting)
		R.rebind()

/// Called by importers once a restored entry's fields are applied.
/proc/lazy_ref_note_restored(datum/D)
	// A reference bound while it was still an empty shell (imported past the defer depth) gets
	// its target id only now, so the owner it was bound to is bound again.
	if (istype(D, /datum/lazy_ref))
		var/datum/lazy_ref/shell = D
		if (shell.bound_owner)
			shell.rebind()
	if (istype(D, /atom/movable))
		var/atom/movable/A = D
		if (A.persistent_id)
			lazy_ref_register(A)
	if (istype(D))
		lazy_fields_restore(D)

/// Drops waiting links whose targets are neither live nor in the store. Runs when a world load ends.
/// guess: first look for targets saved without an id where their links last saw them (not after a failed load).
/proc/lazy_ref_settle_waiting(guess = TRUE)
	lazy_fields_adopt_waiting()
	if (lazy_ref_waiting)
		var/datum/unloaded_store/S = lazy_ref_unloaded_store()
		if (guess)
			// An object that two ids would claim is given to neither.
			var/list/claims = list()
			for (var/id in lazy_ref_waiting.Copy())
				if (lazy_ref_live_object(id) || S.has(id))
					continue
				var/atom/movable/candidate = lazy_ref_last_place_candidate(id)
				if (candidate)
					claims[candidate] = claims[candidate] ? "" : id
			for (var/atom/movable/candidate in claims)
				var/id = claims[candidate]
				if (id)
					candidate.persistent_id = id
					lazy_ref_register(candidate)
		for (var/id in lazy_ref_waiting.Copy())
			if (!lazy_ref_live_object(id) && !S.has(id))
				lazy_ref_waiting -= id
	if (!lazy_ref_settle_calls)
		return
	var/list/calls = lazy_ref_settle_calls
	lazy_ref_settle_calls = null
	for (var/datum/D in calls)
		if (!QDELETED(D))
			call(D, calls[D])()

/// A target saved before it had a persistent id (its level was written before a link named it) is
/// found again where the link last saw it: the one thing of its type on that tile or held there.
/// It takes the id, which binds the links waiting for it. Returns the object, or null.
/proc/lazy_ref_find_at_last_place(id)
	var/atom/movable/match = lazy_ref_last_place_candidate(id)
	if (!match)
		return null
	match.persistent_id = id
	lazy_ref_register(match)
	return match

/// The one object without an id of the waiting links' target type on the tile they last saw it
/// (or held one deep there), or null when there is none or more than one.
/proc/lazy_ref_last_place_candidate(id)
	var/list/waiting = lazy_ref_waiting ? lazy_ref_waiting[id] : null
	var/datum/lazy_ref/R = length(waiting) ? waiting[1] : null
	if (!R || !R.target_type || !R.last_z)
		return null
	var/turf/T = locate(R.last_x, R.last_y, R.last_z)
	if (!T)
		return null
	var/list/found = list()
	// Only the storey it was last seen on: a twin on another floor of the tile is not it.
	for (var/atom/movable/A in T) // any storey: the storey is checked below
		if (storey_of(A) != R.last_storey)
			continue
		if (A.type == R.target_type && !A.persistent_id)
			found += A
		for (var/atom/movable/held in A)
			if (held.type == R.target_type && !held.persistent_id)
				found += held
	if (found.len != 1)
		return null
	return found[1]

// datum -> proc name, run once when the current world load ends.
var/global/list/lazy_ref_settle_calls = null

/// Runs D's proc_name once every level of the current load is in place, or now when no load is running.
/proc/lazy_ref_after_world_load(datum/D, proc_name)
	if (!persistence_load_holds_life())
		call(D, proc_name)()
		return
	if (!lazy_ref_settle_calls)
		lazy_ref_settle_calls = list()
	lazy_ref_settle_calls[D] = proc_name

/// Returns the live object with persistent id `id`, or null.
/proc/lazy_ref_live_object(id)
	if (!id || !lazy_ref_live)
		return null
	var/datum/weakref/W = lazy_ref_live[id]
	if (!W)
		return null
	var/atom/movable/A = W.resolve()
	if (!A || QDELETED(A) || A.persistent_id != id)
		lazy_ref_live -= id
		return null
	return A

/// Returns a new lazy reference to A, or null when A is not a movable.
/proc/lazy_ref(atom/movable/A)
	if (!istype(A) || QDELETED(A))
		return null
	return new /datum/lazy_ref(A)

/datum/lazy_ref
	var/target_id = null
	var/target_type = null
	// Last place the target was seen: its tile, storey and, when held, the
	// persistent id of whatever held it.
	var/last_x = 0
	var/last_y = 0
	var/last_z = 0
	var/last_storey = 0
	var/last_holder_id = null
	// A bound owner and field (bind()); process-local, set again after a load.
	var/tmp/datum/weakref/bound_owner = null
	var/tmp/bound_field = null

/datum/lazy_ref/New(atom/movable/A)
	..()
	if (istype(A))
		target_id = persistent_id_of(A)
		target_type = A.type
		note_place(A)

/// Records where target A is now.
/datum/lazy_ref/proc/note_place(atom/movable/A)
	var/turf/T = get_turf(A)
	if (T)
		last_x = T.x
		last_y = T.y
		last_z = T.z
		last_storey = storey_of(A)
	if (istype(A.loc, /atom/movable))
		var/atom/movable/holder = A.loc
		// Only a holder that already has an id is named: giving every
		// container an id would add a saved field to each of them.
		last_holder_id = holder.persistent_id
	else
		last_holder_id = null

/// Returns the live target, or null when it is unloaded or gone.
/datum/lazy_ref/proc/resolve()
	var/atom/movable/A = lazy_ref_live_object(target_id)
	if (A)
		note_place(A)
	return A

/// Returns LAZY_REF_LOADED, LAZY_REF_UNLOADED or LAZY_REF_GONE.
/datum/lazy_ref/proc/state()
	if (!target_id)
		return LAZY_REF_GONE
	if (lazy_ref_live_object(target_id))
		return LAZY_REF_LOADED
	var/datum/unloaded_store/S = lazy_ref_unloaded_store()
	return S.has(target_id) ? LAZY_REF_UNLOADED : LAZY_REF_GONE

/// TRUE when the target exists, loaded or not.
/datum/lazy_ref/proc/exists()
	return state() != LAZY_REF_GONE

/// Returns the target's field, from the live object or its saved copy.
/datum/lazy_ref/proc/read(field)
	var/atom/movable/A = resolve()
	if (A)
		return (field in A.vars) ? A.vars[field] : null
	var/datum/unloaded_store/S = lazy_ref_unloaded_store()
	return S.read(target_id, field)

/// Sets the target's field on the live object or its saved copy. Returns TRUE when it was set.
/datum/lazy_ref/proc/write(field, value)
	var/atom/movable/A = resolve()
	if (A)
		if (!(field in A.vars))
			return FALSE
		A.vars[field] = value
		return TRUE
	var/datum/unloaded_store/S = lazy_ref_unloaded_store()
	return S.write(target_id, field, value)

/// Calls proc_name on the target with args, loaded or not. Returns its result.
/datum/lazy_ref/proc/simulate(proc_name, list/arguments = null)
	var/atom/movable/A = resolve()
	if (A)
		if (!hascall(A, proc_name))
			return null
		return call(A, proc_name)(arglist(arguments || list()))
	var/datum/unloaded_store/S = lazy_ref_unloaded_store()
	return S.simulate(target_id, proc_name, arguments)

/// Stops keeping the bound field up to date, and stops waiting for the target.
/datum/lazy_ref/proc/unbind()
	bound_owner = null
	bound_field = null
	var/atom/movable/watched = lazy_ref_live_object(target_id)
	if (watched)
		GLOB.destroyed_event && GLOB.destroyed_event.unregister(watched, src, /datum/lazy_ref/proc/on_target_destroyed)
	if (lazy_ref_waiting && target_id)
		var/list/waiting = lazy_ref_waiting[target_id]
		if (waiting)
			waiting -= src
			if (!waiting.len)
				lazy_ref_waiting -= target_id

/// Keeps the owner's variable named by field set to the live target, now or once it is loaded.
/datum/lazy_ref/proc/bind(datum/owner, field)
	if (!owner || !(field in owner.vars))
		return
	bound_owner = WEAKREF(owner)
	bound_field = field
	rebind()

/// Applies the binding: the live target now, or null and a wait for it.
/datum/lazy_ref/proc/rebind()
	var/datum/owner = bound_owner ? bound_owner.resolve() : null
	if (!owner || !bound_field)
		return
	var/atom/movable/A = resolve()
	owner.vars[bound_field] = A
	if (A)
		watch_target(A)
		return
	if (!target_id)
		return
	if (state() == LAZY_REF_GONE && !persistence_load_holds_life())
		return
	if (!lazy_ref_waiting)
		lazy_ref_waiting = list()
	var/list/waiting = lazy_ref_waiting[target_id]
	if (!waiting)
		waiting = list()
		lazy_ref_waiting[target_id] = waiting
	waiting |= src

/// TRUE when this reference names A.
/datum/lazy_ref/proc/names(atom/movable/A)
	return istype(A) && target_id && A.persistent_id == target_id

// The unloaded-object store. The base store holds nothing: every world object
// is loaded today. A store for unloaded areas overrides these procs.
/datum/unloaded_store

/// TRUE when the store keeps an unloaded object with this id.
/datum/unloaded_store/proc/has(id)
	return FALSE

/// Returns a field of the unloaded object's saved copy.
/datum/unloaded_store/proc/read(id, field)
	return null

/// Sets a field on the unloaded object's saved copy. Returns TRUE when it was set.
/datum/unloaded_store/proc/write(id, field, value)
	return FALSE

/// Runs proc_name on a temporary copy built from the saved one, writes the copy back and returns the result.
/datum/unloaded_store/proc/simulate(id, proc_name, list/arguments)
	return null
