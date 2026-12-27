// Watching through someone else's eyes: a helmet camera on an overwatch laptop
// or a television, a security camera, a drone, a spirit's borrowed eyes or a
// dived submarine's periscope.
//
// The storey a person sees goes with the thing they watch, not with where they
// sit: from a laptop on the ground, a teammate upstairs is shown on their own
// storey, and from an upstairs desk a teammate in the street is not covered by
// the floors over them. While a client's eye is on such a thing, the person's
// sight level (update_sight, life.dm), the blanks over other storeys and the
// blanks behind loft walls (loft_storeys.dm) are worked out for it.
//
// tests/storey_sight_filter/probe.dm checks the storey and level found.

// What this human watched through at the last vision update (a movable or periscope surface turf).
/mob/living/human/var/tmp/atom/storey_remote_watched = null

// The surface tile this human watches through a dived submarine's periscope.
/mob/living/human/var/tmp/turf/periscope_view = null

/mob/living/human/persistence_runtime_var(key)
	return key == "storey_remote_watched" || key == "periscope_view" || ..()

/// Returns the person, camera or drone away from this mob that its client looks through, or null.
/mob/proc/storey_remote_eye()
	return null

/mob/living/human/storey_remote_eye()
	if (!client)
		return null
	// Through a dived submarine's periscope: the surface over her (submarine.dm).
	if (periscope_view && client.eye == periscope_view)
		return periscope_view
	return storey_remote_eye_of(src, client.eye)

/// Returns eye when it is a person, camera or drone that viewer watches from elsewhere, else null.
/proc/storey_remote_eye_of(mob/viewer, atom/eye)
	if (!istype(eye, /atom/movable) || eye == viewer || viewer.loc == eye || QDELETED(eye) || !get_turf(eye))
		return null
	if (ismob(eye) || istype(eye, /obj/item/tv_camera) || istype(eye, /obj/structure/security_camera) || istype(eye, /obj/structure/drone))
		return eye
	return null

/// Returns the storey seen through eye: the one a spirit watches, or the one a person, camera or drone is on.
/proc/storey_eye_storey(atom/eye)
	if (isghost(eye))
		var/mob/observer/ghost/G = eye
		return G.ghost_watched_storey()
	return storey_of(eye)

/// Returns TRUE when eye is down in a cellar or the rock.
/proc/storey_eye_earth_bound(atom/eye)
	if (isghost(eye))
		return storey_eye_storey(eye) < 0
	if (ismob(eye))
		var/mob/M = eye
		return M.loft_floor && !QDELETED(M.loft_floor) && M.loft_floor.earth_bound
	var/storey = storey_of(eye)
	if (!storey)
		return FALSE
	var/obj/structure/loft/L = loft_at(get_turf(eye), storey)
	return (L && !QDELETED(L) && L.earth_bound) || rock_storey(storey)

/// Returns the highest invisibility seen through eye because of the storey it is on, or 0 on the ground.
/proc/storey_eye_see_level(atom/eye)
	if (ismob(eye))
		var/mob/M = eye
		if (isghost(M))
			return storey_hide_level(storey_eye_storey(M))
		if (M.loft_floor && !QDELETED(M.loft_floor))
			return loft_see_invisible(M)
		if (M.aloft_in && length(sea_dived_hulls))
			return sea_dived_see_level(M)
	return storey_hide_level(storey_of(eye))

/// Brings this human's storey sight in line with what they watch through. Called from handle_vision() once the eye is settled.
/mob/living/human/proc/storey_remote_sight_update()
	var/atom/eye = storey_remote_eye()
	if (eye == storey_remote_watched)
		if (eye)
			loft_wall_sight_update()
			loft_under_sight_update()
		return
	SET_WEAK(storey_remote_watched, eye)
	// The level this update started with was for the last eye.
	if (species)
		species.handle_vision(src)
	loft_wall_sight_update()
	loft_under_sight_update()
