//Compute how to fire.....
//Return TRUE if a target was found, FALSE otherwise.
/// Starts aiming the gun at A for user instead of firing. Returns TRUE when aiming began.
/obj/item/weapon/gun/proc/PreFire(var/atom/A, var/mob/living/user, var/params)
	if (!user.aiming)
		user.aiming = new(user)
	user.face_atom(A)
	if (ismob(A) && user.aiming)
		user.aiming.aim_at(A, src)
		return TRUE
	return FALSE