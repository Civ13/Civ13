// Civ13 adapter for light beams and upright vis_contents emitters on turned screens
// (core/core/modules/free_view/beams.dm).

/// Returns the lights this thing throws across the floor as list(the picture everybody sees, a spare of the whole light that hangs nowhere), or null.
/atom/proc/view_beam()
	return null

/// Returns where that light starts on the picture of this thing seen from shown: list(pixels right, pixels up) of its tile's middle.
/atom/proc/view_beam_start(shown)
	return list(0, 0)

/// Returns TRUE when what it hangs out stands upright over its tile, instead of lying across the floor as light does.
/atom/proc/view_beam_stands()
	return FALSE

/datum/free_view/civ13/fv_atom_beam(atom/A)
	return A.view_beam()

/datum/free_view/civ13/fv_atom_beam_start(atom/A, shown)
	return A.view_beam_start(shown)

/datum/free_view/civ13/fv_atom_beam_stands(atom/A)
	return A.view_beam_stands()
