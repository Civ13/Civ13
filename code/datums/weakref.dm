/// Returns a weak reference to input, or null if it is deleted or not a datum.
/proc/WEAKREF(datum/input)
	if(istype(input) && !QDELETED(input))
		if(istype(input, /datum/weakref))
			return input

		if(!input.weak_reference)
			input.weak_reference = new /datum/weakref(input)
		return input.weak_reference

/// Returns a weak reference to this datum, creating it if needed. For admin proc calls.
/datum/proc/create_weakref()		//Forced creation for admin proccalls
	return WEAKREF(src)

/datum/weakref
	var/reference

/datum/weakref/New(datum/thing)
	reference = REF(thing)

/datum/weakref/Destroy(force)
	if(!force)
		return QDEL_HINT_LETMELIVE //Let BYOND autoGC thiswhen nothing is using it anymore.
	// The handle does not own its target. Forced disposal only detaches it.
	var/datum/target = resolve()
	target?.weak_reference = null
	reference = null
	return ..()

/// Returns the datum this weak reference points to, or null if it no longer exists.
/datum/weakref/proc/resolve()
	var/datum/D = locate(reference)
	return (!QDELETED(D) && D.weak_reference == src) ? D : null

