// ============================================================
// The view from up high: a climber up a tree or a ship's mast, or standing in
// a crow's nest, sees further. The view opens a stage at a time once up and
// closes again on climbing down, through the same stages as the captain's
// view (code/modules/naval/captain_view.dm), which checks this every second
// and gives the view back to scopes, Look into Distance or an admin when they
// take it over.
//
// - up a tree: a little further;
// - at a bare masthead: further;
// - in a crow's nest (fitted to a mast, hull_masts.dm): furthest.
//
// A crow's nest that stands on her upper level is drawn over the open-air
// view of the deck below, which costs little to send. Nothing here is saved.
// ============================================================

#define CLIMB_VIEW_STAGES_TREE 2   // Stages up a tree.
#define CLIMB_VIEW_STAGES_MAST 3   // Stages at a bare masthead.
#define CLIMB_VIEW_STAGES_NEST 4   // Stages in a crow's nest.

/datum/client_preference/climb_view
	description = "Wider view up a tree or mast"
	key = "CLIMB_VIEW"
	enabled_description = "Yes"
	disabled_description = "No"

/// Returns how many stages the view of this mob should widen while it is up a tree, a mast or in a crow's nest, or 0.
/mob/proc/climb_view_stages()
	return 0

/mob/living/human/climb_view_stages()
	if (stat)
		return 0
	if (climbed_tree)
		if (climbed_tree.loc != loc)
			return 0
		var/obj/structure/vehicleparts/movement/sail/M = climbed_tree
		if (istype(M))
			return M.crows_nest ? CLIMB_VIEW_STAGES_NEST : CLIMB_VIEW_STAGES_MAST
		return CLIMB_VIEW_STAGES_TREE
	// Up through a vehicle's roof hatch (vehicle_turn_out.dm): as up a tree.
	if (in_roof_hatch())
		return CLIMB_VIEW_STAGES_TREE
	// Standing in a crow's nest on the level above her deck.
	var/turf/T = loc
	if (istype(T) && (locate(/obj/covers/repairedfloor/crows_nest) in T))
		return CLIMB_VIEW_STAGES_NEST
	return 0

#undef CLIMB_VIEW_STAGES_TREE
#undef CLIMB_VIEW_STAGES_MAST
#undef CLIMB_VIEW_STAGES_NEST
