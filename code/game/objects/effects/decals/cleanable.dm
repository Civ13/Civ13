/obj/effect/decal/cleanable
	var/list/random_icon_states = list()
	var/decay_timer = 0
	var/tmp/decay_deadline = null
/obj/effect/decal/cleanable/clean_blood(var/ignore = FALSE)
	if (!ignore)
		qdel(src)
		return
	..()

/obj/effect/decal/cleanable/New()
	if (random_icon_states && length(random_icon_states) > 0)
		icon_state = pick(random_icon_states)
	..()
	cleanables += src
	cleanable_cell_file()
	if (!restoring)
		storey_made_settle() // storey_world_queries.dm: made up on a storey, it stays there
		cleanable_pile_note()
	schedule_environment_decay()

/obj/effect/decal/cleanable/Destroy()
	unregister_decay()
	cleanable_cell_unfile()
	cleanables -= src
	..()

/// Schedules this decal's decay when it has a decay timer.
/obj/effect/decal/cleanable/proc/do_decay()
	if (decay_timer > 0)
		schedule_decay(decay_timer)

// Legacy custom saves export tmp vars unless explicitly excluded.
// A decal up on a storey keeps its storey in a save.
/obj/effect/decal/cleanable/get_saved_vars()
	. = ..()
	if (storey_fitting)
		. |= "storey_fitting"

/obj/effect/decal/cleanable/persistence_runtime_var(key)
	if (key == "decay_deadline" || key == "decay_index")
		return TRUE
	if (key == "cleanable_cell")
		return TRUE
	return ..()

/obj/effect/decal/cleanable/after_load()
	..()
	if (storey_fitting)
		storey_fitting_loaded()
	unregister_decay()
	cleanable_cell_file()
	cleanable_pile_note()
	schedule_environment_decay()

/obj/effect/decal/cleanable/Del()
	unregister_decay()
	cleanable_cell_unfile()
	cleanables -= src
	return ..()

/// Schedules decay, and a quick one when on open water.
/obj/effect/decal/cleanable/proc/schedule_environment_decay()
	do_decay()
	if (istype(loc, /turf/floor/beach/water))
		for (var/obj/covers/C in loc)
			return
		schedule_decay(10)

/// Schedules this decal to decay after delay, keeping the earliest deadline.
/obj/effect/decal/cleanable/proc/schedule_decay(delay)
	if (gcDestroyed || delay < 0)
		return
	var/deadline = world.time + delay
	if (isnull(decay_deadline) || deadline < decay_deadline)
		decay_deadline = deadline
		timed_cleanable_queue().schedule(src, decay_deadline)

/// Removes this decal from the list of decaying decals.
/obj/effect/decal/cleanable/proc/unregister_decay()
	if (timed_cleanables)
		timed_cleanables.cancel(src)
	decay_deadline = null

/obj/effect/decal/cleanable/graffiti
	name = "graffiti"
	desc = "A graffiti made with paint."
	icon = 'icons/obj/decals.dmi'
	icon_state = "graffiti1"

	New()
		..()
		icon_state = "graffiti[rand(1,3)]"

/obj/effect/decal/cleanable/graffiti_grove
	name = "Grove Street graffiti"
	desc = "A graffiti made with a spraycan."
	icon = 'icons/obj/decals.dmi'
	icon_state = "graffiti_grove"

/obj/effect/decal/cleanable/graffiti_ballas
	name = "Rollin Heights Ballas graffiti"
	desc = "A graffiti made with a spraycan."
	icon = 'icons/obj/decals.dmi'
	icon_state = "graffiti_ballas"
