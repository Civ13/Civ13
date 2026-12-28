/*
	MouseDrop:

	Called on the atom you're dragging.  In a lot of circumstances we want to use the
	receiving object instead, so that's the default action.  This allows you to drag
	almost anything into a trash can.
*/
/// Returns TRUE when user can drag this atom onto over, being able to act and adjacent to both.
/atom/proc/CanMouseDrop(atom/over, var/mob/user = usr, var/incapacitation_flags)
	if(!user || !over)
		return FALSE
	if(user.incapacitated(incapacitation_flags))
		return FALSE
	if(!src.Adjacent(user) || !over.Adjacent(user))
		return FALSE // should stop you from dragging through windows
	return TRUE

/atom/MouseDrop(atom/over)
	if (!usr || !over) return
	if (wall_marking_drag(usr, src, over)) // marking walls out (wall_marks.dm)
		return
	if (!Adjacent(usr) || !over.Adjacent(usr)) return // should stop you from dragging through windows

	spawn(0)
		if (over)
			over.MouseDrop_T(src,usr)
	return

// receive a mousedrop
/// Called when dropping is dragged onto this atom by user. Does nothing by default.
/atom/proc/MouseDrop_T(atom/dropping, mob/user)
	return
