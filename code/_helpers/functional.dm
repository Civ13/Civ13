/// Returns TRUE when every predicate in the list returns true for the arguments in input.
/proc/all_predicates_true(var/list/input, var/list/predicates)
	functional_sanity(input, predicates)

	for (var/i = TRUE to predicates.len)
		if (!call(predicates[i])(arglist(input)))
			return FALSE
	return TRUE

/// Returns TRUE when any predicate returns true for input, or when there are no predicates.
/proc/any_predicate_true(var/list/input, var/list/predicates)
	functional_sanity(input, predicates)

	if (!predicates.len)
		return TRUE

	for (var/i = TRUE to predicates.len)
		if (call(predicates[i])(arglist(input)))
			return TRUE
	return FALSE

/// Crashes unless input and predicates are both lists.
/proc/functional_sanity(var/list/input, var/list/predicates)
	if (!istype(input))
		CRASH("Expected list input. Was [input ? "[input.type]" : "null"]")
	if (!istype(predicates))
		CRASH("Expected predicate list. Was [predicates ? "[predicates.type]" : "null"]")
