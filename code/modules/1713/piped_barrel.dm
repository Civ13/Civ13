// Steel barrels on pipe networks (factory_pipes.dm). Wrench a steel barrel
// that stands on or beside a fluid pipe to fit it to the network; it then
// supplies what it holds, like a draining barrel station. An open barrel left
// outside keeps catching rain while connected (rain_barrel.dm), so a rain
// barrel can feed taps and tanks. Moving or picking the barrel up detaches it.
// Reuses the steel barrel sprite; no new art.

/obj/item/weapon/reagent_containers/glass/barrel/modern
	var/pipe_connected = FALSE
	// Zero is a same-turf fitting. Old saves only record pipe_connected.
	var/pipe_fitting_direction = null

// Find a pipe at the recorded fitting, or look around for a new fitting.
/// Returns the pipe next to the barrel that it can connect to, or null.
/obj/item/weapon/reagent_containers/glass/barrel/modern/proc/pipe_beside()
	if (!isturf(loc))
		return null
	var/list/turfs = list()
	if (isnull(pipe_fitting_direction))
		turfs += loc
		for (var/d in cardinal)
			var/turf/T = get_step(loc, d)
			if (T)
				turfs += T
	else
		var/turf/fitting_turf = pipe_fitting_direction ? get_step(loc, pipe_fitting_direction) : loc
		if (fitting_turf)
			turfs += fitting_turf
	for (var/turf/T in turfs)
		for (var/obj/structure/fluid_pipe/P in T) // any storey: the storey is checked below
			if (P.fluid_open() && !QDELETED(P) && storey_of(P) == storey_of(src))
				return P
	return null

/// Detaches the barrel from its pipe, telling user.
/obj/item/weapon/reagent_containers/glass/barrel/modern/proc/pipe_disconnect(mob/user)
	if (!pipe_connected)
		return
	pipe_connected = FALSE
	pipe_fitting_direction = null
	fluid_mark_dirty()
	if (user)
		to_chat(user, SPAN_NOTICE("You detach \the [src] from the pipe."))

/// Returns TRUE while a save load is running or recovery is pending, so barrel fittings must not be restored.
/proc/fluid_barrel_fitting_restore_blocked()
	return persistence_active_operation?.kind == "load" || persistence_load_recovery_required

/obj/item/weapon/reagent_containers/glass/barrel/modern/fluid_pipe_joinable(obj/structure/fluid_pipe/pipe)
	if (!pipe_connected)
		return FALSE
	var/obj/structure/fluid_pipe/fitting = pipe_beside()
	if (!fitting)
		return FALSE
	// Recover a fitting once for legacy barrels, but never choose from a partial map.
	if (isnull(pipe_fitting_direction))
		if (fluid_barrel_fitting_restore_blocked())
			fluid_barrel_fittings_pending = TRUE
			return FALSE
		pipe_fitting_direction = get_dir(loc, fitting.loc)
	return pipe == fitting

/obj/item/weapon/reagent_containers/glass/barrel/modern/fluid_supply_tier()
	return pipe_connected && pipe_beside() ? FLUID_TIER_SOURCE : 0

/obj/item/weapon/reagent_containers/glass/barrel/modern/fluid_supply_holder()
	return pipe_connected ? reagents : null

/obj/item/weapon/reagent_containers/glass/barrel/modern/attackby(obj/item/I, mob/living/user)
	if (!is_tool(I, TOOL_WRENCH))
		return ..()
	if (pipe_connected)
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		pipe_disconnect(user)
		return TRUE
	var/obj/structure/fluid_pipe/fitting = pipe_beside()
	if (!fitting)
		to_chat(user, SPAN_WARNING("\The [src] needs to stand on or next to a fastened pipe."))
		return TRUE
	pipe_fitting_direction = get_dir(loc, fitting.loc)
	pipe_connected = TRUE
	fluid_mark_dirty()
	playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
	to_chat(user, SPAN_NOTICE("You fit \the [src] to the pipe. While a pump runs, the network draws what it holds."))
	return TRUE

/obj/item/weapon/reagent_containers/glass/barrel/modern/Move()
	. = ..()
	if (. && pipe_connected)
		pipe_disconnect()

/obj/item/weapon/reagent_containers/glass/barrel/modern/forceMove(atom/destination, var/special_event, list/throw_hop_token = null)
	var/atom/old = loc
	. = ..()
	if (pipe_connected && loc != old && !craft_carrying())
		pipe_disconnect()

/obj/item/weapon/reagent_containers/glass/barrel/modern/Destroy()
	pipe_disconnect()
	return ..()

/obj/item/weapon/reagent_containers/glass/barrel/modern/after_load()
	. = ..()
	if (pipe_connected)
		fluid_mark_dirty()

/obj/item/weapon/reagent_containers/glass/barrel/modern/examine(mob/user)
	..()
	if (pipe_connected && pipe_beside())
		to_chat(user, SPAN_NOTICE("It is fitted to a pipe, and supplies its network while a pump runs. Use a wrench to detach it."))
	else if (pipe_connected)
		to_chat(user, SPAN_NOTICE("Its fitting has no open pipe. Use a wrench to detach it."))
	else
		to_chat(user, SPAN_NOTICE("Use a wrench while it stands on or next to a pipe to fit it to the network."))
