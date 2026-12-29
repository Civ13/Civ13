GLOBAL_LIST_EMPTY(global_listen_count)
GLOBAL_LIST_EMPTY(event_sources_count)
GLOBAL_LIST_EMPTY(event_listen_count)

/// Removes any event registrations that still refer to source when it is deleted.
/proc/cleanup_events(var/source)
	if(!source || isnum(source))
		return
	if(GLOB.global_listen_count && GLOB.global_listen_count[source])
		cleanup_global_listener(source, GLOB.global_listen_count[source])
	if(GLOB.event_sources_count && GLOB.event_sources_count[source])
		cleanup_source_listeners(source, GLOB.event_sources_count[source])
	if(GLOB.event_listen_count && GLOB.event_listen_count[source])
		cleanup_event_listener(source, GLOB.event_listen_count[source])

/decl/observ/register(var/datum/event_source, var/datum/listener, var/proc_call)
	. = ..()
	if(.)
		// Worlds that skip global setup (native test fixtures) start these as null.
		LAZYINITLIST(GLOB.event_sources_count)
		LAZYINITLIST(GLOB.event_listen_count)
		GLOB.event_sources_count[event_source] += 1
		GLOB.event_listen_count[listener] += 1

/decl/observ/unregister(var/datum/event_source, var/datum/listener, var/proc_call)
	if(!event_source || !listener || isnum(event_source) || isnum(listener))
		return FALSE
	var/list/listeners = event_sources[event_source]
	if(!listeners)
		return FALSE
	var/list/callbacks = listeners[listener]
	var/removed_count = proc_call ? 1 : length(callbacks)
	. = ..()
	if(. && GLOB.event_sources_count && GLOB.event_listen_count)
		GLOB.event_sources_count[event_source] -= removed_count
		GLOB.event_listen_count[listener] -= removed_count

		if(GLOB.event_sources_count[event_source] <= 0)
			GLOB.event_sources_count -= event_source
		if(GLOB.event_listen_count[listener] <= 0)
			GLOB.event_listen_count -= listener

/decl/observ/register_global(var/datum/listener, var/proc_call)
	. = ..()
	if(.)
		GLOB.global_listen_count[listener] += 1

/decl/observ/unregister_global(var/datum/listener, var/proc_call)
	if(!listener || isnum(listener))
		return FALSE
	var/list/callbacks = global_listeners[listener]
	var/removed_count = proc_call ? 1 : length(callbacks)
	. = ..()
	if(.)
		GLOB.global_listen_count[listener] -= removed_count
		if(GLOB.global_listen_count[listener] <= 0)
			GLOB.global_listen_count -= listener

/// Unregisters a deleted listener from all global events and logs it.
/proc/cleanup_global_listener(listener, listen_count)
	GLOB.global_listen_count -= listener
	for(var/entry in GLOB.all_observable_events)
		var/decl/observ/event = entry
		if(event.unregister_global(listener))
			log_debug("[event] - [listener] was deleted while still registered to global events.")
			if(!(--listen_count))
				return

/// Unregisters listeners of a deleted event_source and logs it.
/proc/cleanup_source_listeners(event_source, source_listener_count)
	GLOB.event_sources_count -= event_source
	for(var/entry in GLOB.all_observable_events)
		var/decl/observ/event = entry
		var/list/proc_owners = event.event_sources[event_source]
		if(proc_owners)
			for(var/proc_owner in proc_owners.Copy())
				if(event.unregister(event_source, proc_owner))
					log_debug("[event] - [event_source] was deleted while still being listened to by [proc_owner].")
					if(!(--source_listener_count))
						return

/// Unregisters a deleted listener from every event source it was listening to and logs it.
/proc/cleanup_event_listener(listener, listener_count)
	GLOB.event_listen_count -= listener
	for(var/entry in GLOB.all_observable_events)
		var/decl/observ/event = entry
		var/list/lsources = event.listener_sources[listener]
		if(!lsources)
			continue
		for(var/event_source in lsources.Copy())
			if(event.unregister(event_source, listener))
				log_debug("[event] - [listener] was deleted while still listening to [event_source].")
				if(!(--listener_count))
					return
