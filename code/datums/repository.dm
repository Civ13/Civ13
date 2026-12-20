// Repositories and cache backends (Val, 2026-12-20).
//
// A repository is the one place to find every object of a kind by its id, in
// place of a scan of the world or of a global list. It keeps its entries in a
// cache backend, and code asks the repository, never the backend:
//
// - get(id) gives the object this world holds now, or null.
// - fetch(id) does the same, then asks load(id) for an object the cache does
//   not hold. The base load() finds nothing; a repository whose objects can
//   live in a save, an unloaded area or another region overrides it.
// - add(), remove(), has(), count(), ids(), all() and where() keep and list
//   the entries; on_add() and on_remove() let a kind react.
//
// A backend only stores values under keys. The memory backend keeps values in
// a list, with an optional time to live and size cap; the weak backend keeps
// weak references, so a cached object is never kept alive by the cache and
// drops out once it is deleted. Further backends (save files, the region's
// transfer agent) plug in by overriding the same procs.
//
// Repositories are made on first use (repository()), so they add nothing to
// the world's global initialiser. The atom repository wraps the lazy reference
// registry (code/datums/lazy_ref.dm): ids are persistent ids, so an id stays
// the same across saves and region travel.

// kind -> repository. Built on first use (global init limit).
var/global/list/repository_registry = null

/// Returns the repository for kind, making it with repository_type the first time.
/proc/repository(kind, repository_type = /datum/repository)
	if (!kind)
		return null
	if (!repository_registry)
		repository_registry = list()
	var/datum/repository/R = repository_registry[kind]
	if (!R)
		R = new repository_type(kind)
		repository_registry[kind] = R
	return R

/// Returns the repository of world objects keyed by persistent id.
/proc/atom_repository()
	return repository("atoms", /datum/repository/atoms)

// ---------------------------------------------------------------------------
// Cache backends

/datum/cache_backend

/// Returns the value kept under key, or null.
/datum/cache_backend/proc/get(key)
	return null

/// Keeps value under key.
/datum/cache_backend/proc/set_value(key, value)
	return

/// Forgets key. Returns TRUE when it was kept.
/datum/cache_backend/proc/remove(key)
	return FALSE

/// TRUE when key is kept and still valid.
/datum/cache_backend/proc/has(key)
	return !isnull(get(key))

/// Returns a new list of the keys kept now.
/datum/cache_backend/proc/keys()
	return list()

/// Returns how many keys are kept now.
/datum/cache_backend/proc/count()
	var/list/K = keys()
	return K.len

/// Forgets every key.
/datum/cache_backend/proc/clear()
	return

/// Drops entries that are no longer valid. Returns how many were dropped.
/datum/cache_backend/proc/sweep()
	return 0

// Values in a list. ttl (deciseconds of world.time, 0 = forever) expires an
// entry that long after it was last set; max_entries (0 = no cap) drops the
// least recently used entry when a new key would pass the cap.
/datum/cache_backend/memory
	var/list/values = null
	var/list/expires = null
	var/ttl = 0
	var/max_entries = 0

/datum/cache_backend/memory/New(ttl = 0, max_entries = 0)
	..()
	src.ttl = max(0, ttl)
	src.max_entries = max(0, max_entries)

/datum/cache_backend/memory/proc/expired(key)
	return ttl && expires && expires[key] && world.time >= expires[key]

/datum/cache_backend/memory/get(key)
	if (!values || !(key in values))
		return null
	if (expired(key))
		remove(key)
		return null
	var/value = values[key]
	if (max_entries)
		// An assoc list keeps insertion order: moving the key to the end
		// makes the front of the list the least recently used entry.
		values -= key
		values[key] = value
	return value

/datum/cache_backend/memory/set_value(key, value)
	if (isnull(key))
		return
	if (!values)
		values = list()
	if (key in values)
		values -= key
	else if (max_entries && values.len >= max_entries)
		sweep()
		while (values.len >= max_entries)
			remove(values[1])
	values[key] = value
	if (ttl)
		if (!expires)
			expires = list()
		expires[key] = world.time + ttl

/datum/cache_backend/memory/remove(key)
	if (!values || !(key in values))
		return FALSE
	values -= key
	if (expires)
		expires -= key
	return TRUE

/datum/cache_backend/memory/has(key)
	if (!values || !(key in values))
		return FALSE
	if (expired(key))
		remove(key)
		return FALSE
	return TRUE

/datum/cache_backend/memory/keys()
	sweep()
	return values ? values.Copy() : list()

/datum/cache_backend/memory/count()
	sweep()
	return values ? values.len : 0

/datum/cache_backend/memory/clear()
	values = null
	expires = null

/datum/cache_backend/memory/sweep()
	if (!ttl || !expires)
		return 0
	. = 0
	for (var/key in expires.Copy())
		if (world.time >= expires[key])
			remove(key)
			.++

// Weak references to datums: the cache never keeps an object alive, and a
// deleted object reads as missing and is dropped.
/datum/cache_backend/weak
	var/list/refs = null

/datum/cache_backend/weak/get(key)
	if (!refs)
		return null
	var/datum/weakref/W = refs[key]
	if (!W)
		return null
	var/datum/D = W.resolve()
	if (!D)
		refs -= key
	return D

/datum/cache_backend/weak/set_value(key, datum/value)
	if (isnull(key))
		return
	if (!istype(value) || QDELETED(value))
		remove(key)
		return
	if (!refs)
		refs = list()
	refs[key] = WEAKREF(value)

/datum/cache_backend/weak/remove(key)
	if (!refs || !(key in refs))
		return FALSE
	refs -= key
	return TRUE

/datum/cache_backend/weak/keys()
	sweep()
	return refs ? refs.Copy() : list()

/datum/cache_backend/weak/count()
	sweep()
	return refs ? refs.len : 0

/datum/cache_backend/weak/clear()
	refs = null

/datum/cache_backend/weak/sweep()
	if (!refs)
		return 0
	. = 0
	for (var/key in refs.Copy())
		var/datum/weakref/W = refs[key]
		if (!W || !W.resolve())
			refs -= key
			.++

// ---------------------------------------------------------------------------
// Repositories

/datum/repository
	var/kind = null
	var/datum/cache_backend/backend = null
	// The field that holds an entry's id, read by id_of().
	var/id_field = "id"

/datum/repository/New(kind)
	..()
	src.kind = kind
	backend = make_backend()

/// Returns the backend this repository keeps its entries in. Weak by default.
/datum/repository/proc/make_backend()
	return new /datum/cache_backend/weak

/// Returns D's id in this repository, or null when it has none.
/datum/repository/proc/id_of(datum/D)
	if (!istype(D) || !(id_field in D.vars))
		return null
	return D.vars[id_field]

/// Returns the object this world holds under id, or null.
/datum/repository/proc/get(id)
	if (isnull(id))
		return null
	return backend.get(id)

/// Returns the object under id, loading it with load() when the cache does not hold it.
/datum/repository/proc/fetch(id)
	. = get(id)
	if (. || isnull(id))
		return
	var/datum/D = load(id)
	if (istype(D) && !QDELETED(D))
		add(D)
		return D
	return null

/// Finds an object the cache does not hold. The base repository finds nothing.
/datum/repository/proc/load(id)
	return null

/// Keeps D under its id. Returns the id, or null when D has none.
/datum/repository/proc/add(datum/D)
	var/id = id_of(D)
	if (isnull(id) || QDELETED(D))
		return null
	var/datum/existing = backend.get(id)
	if (existing == D)
		return id
	backend.set_value(id, D)
	if (existing)
		on_remove(id, existing)
	on_add(id, D)
	return id

/// Forgets an object, given by itself or by its id. Returns TRUE when it was kept.
/datum/repository/proc/remove(datum_or_id)
	var/id = istype(datum_or_id, /datum) ? id_of(datum_or_id) : datum_or_id
	if (isnull(id))
		return FALSE
	var/datum/existing = backend.get(id)
	if (istype(datum_or_id, /datum) && existing && existing != datum_or_id)
		return FALSE
	if (!backend.remove(id))
		return FALSE
	on_remove(id, existing)
	return TRUE

/// TRUE when this world holds an object under id.
/datum/repository/proc/has(id)
	return !isnull(get(id))

/// Returns how many objects are kept now.
/datum/repository/proc/count()
	return backend.count()

/// Returns a new list of the ids kept now.
/datum/repository/proc/ids()
	return backend.keys()

/// Returns a new list of the objects kept now.
/datum/repository/proc/all()
	. = list()
	for (var/id in backend.keys())
		var/datum/D = backend.get(id)
		if (D)
			. += D

/// Returns the objects whose field equals value.
/datum/repository/proc/where(field, value)
	. = list()
	for (var/datum/D in all())
		if ((field in D.vars) && D.vars[field] == value)
			. += D

/// Drops entries that are no longer valid. Returns how many were dropped.
/datum/repository/proc/sweep()
	return backend.sweep()

/// Called after D is kept under id.
/datum/repository/proc/on_add(id, datum/D)
	return

/// Called after the entry under id is forgotten. D may be null when it was already deleted.
/datum/repository/proc/on_remove(id, datum/D)
	return

// World objects by persistent id, over the lazy reference registry. add()
// gives an object a persistent id the first time, and get() also finds any
// object the registry knows, so lazy references and this repository always
// agree on which object holds an id.
/datum/repository/atoms
	id_field = "persistent_id"

/datum/repository/atoms/id_of(datum/D)
	if (!istype(D, /atom/movable))
		return null
	return persistent_id_of(D)

/datum/repository/atoms/get(id)
	. = ..()
	if (.)
		return
	var/atom/movable/A = lazy_ref_live_object(id)
	if (A)
		backend.set_value(id, A)
	return A

/// TRUE when an object with this id exists, loaded here or kept by the unloaded-object store.
/datum/repository/atoms/proc/exists(id)
	if (isnull(id))
		return FALSE
	if (get(id))
		return TRUE
	var/datum/unloaded_store/S = lazy_ref_unloaded_store()
	return S.has(id)
