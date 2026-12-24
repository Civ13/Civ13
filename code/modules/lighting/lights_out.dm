// What goes dark together with a light.
//
// A light that is switched off is worked out and taken off the tiles by two processes in turn, a quarter of a second later in a
// big room. The lamp's own glow or beam would be gone before that, or shine on after it.

#define LIGHTS_OUT_LATEST 10 // deciseconds after which it goes dark in any case

var/global/list/lights_out_due = null // lazy: callback = the light source it waits for

/// Puts this atom's light out, and calls then when it is dark round it.
/atom/proc/light_out(datum/callback/then)
	var/datum/light_source/L = light
	set_light(0)
	if (!L)
		then.Invoke()
		return
	LAZYSET(lights_out_due, then, L)
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(lights_out_call), then), LIGHTS_OUT_LATEST)

/// Calls then if it is still due.
/proc/lights_out_call(datum/callback/then)
	if (!lights_out_due || !lights_out_due[then])
		return
	LAZYREMOVE(lights_out_due, then)
	then.Invoke()

/// Calls what waits for the lights that are off the tiles now. Runs when no tile is waiting for its light any more.
/proc/lights_out_settled()
	for (var/datum/callback/then as anything in lights_out_due)
		var/datum/light_source/L = lights_out_due[then]
		if (!L.needs_update)
			lights_out_call(then)

#undef LIGHTS_OUT_LATEST
