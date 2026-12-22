// Map objects are made while globals initialise, before /world/New(), and read GLOB and config.
var/global/globals_made = make_globals()

/proc/make_globals()
	if (!config)
		config = new
	if (!GLOB)
		new /datum/controller/global_vars
	return TRUE
