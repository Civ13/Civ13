
/obj/effect/expl_particles
	name = "explosive particles"
	icon = 'icons/effects/effects.dmi'
	icon_state = "explosion_particle"
	// Transparent: each particle walks every tick for up to 20 seconds, and an
	// opaque mover makes every nearby viewer rebuild its whole line of sight
	// per step (live TDM profile: ~87 ms per particle step, 732 s in one blast).
	// A transparent mover re-decides only its own mask.
	opacity = FALSE
	anchored = TRUE
	mouse_opacity = FALSE

/obj/effect/expl_particles/New()
	..()
	// No callproc timer - lifecycle is fully managed by datum/effect/system/expl_particles/start()
	return

/obj/effect/expl_particles/Move()
	..()
	return

/datum/effect/system/expl_particles
	var/number = 10
	var/turf/location

/// Sets up the particle system to create n particles at loca.
/datum/effect/system/expl_particles/proc/set_up(n = 10, loca)
	number = n
	if (istype(loca, /turf/)) location = loca
	else location = get_turf(loca)

// The particles are purely visual: each drifts out by pixel offset and fades,
// and never moves between turfs. They used to walk() one tile every tick for
// up to 20 seconds, so one blast ran thousands of real moves, each through the
// turf Entered/Exited, persistence and line-of-sight hooks for every viewer
// in range, long after the blast itself was over.
/// Creates the explosion particles and sends them flying in random directions.
/datum/effect/system/expl_particles/proc/start()
	for (var/i = 0, i < number, i++)
		var/obj/effect/expl_particles/expl = new /obj/effect/expl_particles(location)
		free_view_passing(expl)
		var/direct = pick(alldirs)
		var/distance = rand(2, 5) * 32
		var/dx = (direct & EAST) ? distance : ((direct & WEST) ? -distance : 0)
		var/dy = (direct & NORTH) ? distance : ((direct & SOUTH) ? -distance : 0)
		var/life = pick(10, 15, 20)
		animate(expl, pixel_x = dx, pixel_y = dy, alpha = 0, time = life, easing = QUAD_EASING | EASE_OUT)
		schedule_task_in(life, /proc/qdel, list(expl))


/obj/effect/explosion
	name = "explosive particles"
	icon = 'icons/effects/96x96.dmi'
	icon_state = "explosion"
	opacity = FALSE
	anchored = TRUE
	mouse_opacity = FALSE
	pixel_x = -32
	pixel_y = -32

/obj/effect/explosion/New()
	..()
	free_view_passing(src)
	if (processes.callproc)
		processes.callproc.queue(src, /datum/proc/qdeleted, null, 10)
	else
		spawn(10) qdel(src)
	return

/datum/effect/system/explosion
	var/turf/location

/// Sets up the explosion effect at loca.
/datum/effect/system/explosion/proc/set_up(loca)
	if (istype(loca, /turf/)) location = loca
	else location = get_turf(loca)

/// Creates the explosion effect and its particles, with smoke when create_smoke is set.
/datum/effect/system/explosion/proc/start(var/create_smoke)
	new/obj/effect/explosion( location )
	var/datum/effect/system/expl_particles/P = new/datum/effect/system/expl_particles()
	P.set_up(10,location)
	P.start()
	if(create_smoke)
		spawn(5)
			var/datum/effect/effect/system/smoke_spread/S = new/datum/effect/effect/system/smoke_spread()
			S.set_up(5,0,location,null)
			S.start()