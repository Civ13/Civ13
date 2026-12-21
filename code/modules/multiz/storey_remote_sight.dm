// Watching through someone else's eyes: a helmet camera on an overwatch laptop
// or a television, a security camera, a drone.
//
// The storey a person sees goes with the thing they watch, not with where they
// sit: from a laptop on the ground, a teammate upstairs is shown on their own
// storey, and from an upstairs desk a teammate in the street is not covered by
// the floors over them. While a client's eye is on such a thing, the person's
// sight level (update_sight, life.dm), the blanks over other storeys and the
// blanks behind loft walls (loft_storeys.dm) are worked out for it.
//
// tests/storey_sight_filter/probe.dm checks the storey and level found.

// What this human watched through at the last vision update.
/mob/living/human/var/tmp/atom/movable/storey_remote_watched = null

/mob/living/human/persistence_runtime_var(key)
	return key == "storey_remote_watched" || ..()

/// Returns the person, camera or drone away from this mob that its client looks through, or null.
/mob/proc/storey_remote_eye()
	return null

/mob/living/human/storey_remote_eye()
	return client ? storey_remote_eye_of(src, client.eye) : null

/// Returns eye when it is a person, camera or drone that viewer watches from elsewhere, else null.
/proc/storey_remote_eye_of(mob/viewer, atom/movable/eye)
	if (!istype(eye) || eye == viewer || viewer.loc == eye || QDELETED(eye) || !get_turf(eye))
		return null
	if (ismob(eye) || istype(eye, /obj/item/tv_camera) || istype(eye, /obj/structure/security_camera) || istype(eye, /obj/structure/drone))
		return eye
	return null

/// Returns TRUE when eye is down in a cellar or the rock.
/proc/storey_eye_earth_bound(atom/movable/eye)
	if (ismob(eye))
		var/mob/M = eye
		return M.loft_floor && !QDELETED(M.loft_floor) && M.loft_floor.earth_bound
	var/storey = storey_of(eye)
	var/obj/structure/loft/L = storey ? loft_at(get_turf(eye), storey) : null
	return L && L.earth_bound

/// Returns the highest invisibility seen through eye because of the storey it is on, or 0 on the ground.
/proc/storey_eye_see_level(atom/movable/eye)
	if (ismob(eye))
		var/mob/M = eye
		if (M.loft_floor && !QDELETED(M.loft_floor))
			return loft_see_invisible(M)
		if (M.aloft_in && length(sea_dived_hulls))
			return sea_dived_see_level(M)
	return storey_hide_level(storey_of(eye))

/// Brings this human's storey sight in line with what they watch through. Called from handle_vision() once the eye is settled.
/mob/living/human/proc/storey_remote_sight_update()
	var/atom/movable/eye = storey_remote_eye()
	if (eye == storey_remote_watched)
		if (eye)
			loft_wall_sight_update()
			loft_under_sight_update()
		return
	SET_WEAK(storey_remote_watched, eye)
	// The level this update started with was for the last eye.
	species.handle_vision(src)
	loft_wall_sight_update()
	loft_under_sight_update()
