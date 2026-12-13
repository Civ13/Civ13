// Era paints for walls and floors (home_finishes.dm): what a coat is made of
// decides how long it lasts.
//
// - Limewash (quicklime slaked in water, the plain paint reagent): no research,
//   lasts two weeks of real time.
// - Distemper: limewash bound with milk (casein). Stone Masonry. Two weeks.
// - Oil paint: limewash ground into linseed oil. Fine Arts. Six weeks.
// - Emulsion paint: limewash with rubber latex and water. Industrial Plastics.
//   Three months.
// Each mixes in any open container, and a pigment tints it like limewash.

#define ERA_PAINT_WEEK (7 * 24 * 36000)

/datum/reagent/paint/distemper
	name = "Distemper"
	id = "distemper"
	description = "Limewash bound with milk. It holds to a wall a little better than lime alone."
	color = "#f2ecdf"

/datum/reagent/paint/oil
	name = "Oil Paint"
	id = "oil_paint"
	description = "White ground into linseed oil. It dries hard and lasts for weeks."
	color = "#f4efe4"

/datum/reagent/paint/emulsion
	name = "Emulsion Paint"
	id = "emulsion_paint"
	description = "Paint bound with rubber latex. It goes on easily and lasts for months."
	color = "#f6f4ee"

/datum/chemical_reaction/distemper
	name = "Distemper"
	id = "distemper"
	result = "distemper"
	required_reagents = list("paint" = 2, "milk" = 1)
	result_amount = 3

/datum/chemical_reaction/oil_paint
	name = "Oil Paint"
	id = "oil_paint"
	result = "oil_paint"
	required_reagents = list("paint" = 2, "linseed_oil" = 1)
	result_amount = 3

/datum/chemical_reaction/emulsion_paint
	name = "Emulsion Paint"
	id = "emulsion_paint"
	result = "emulsion_paint"
	required_reagents = list("paint" = 2, "latex" = 1, "water" = 1)
	result_amount = 4

/// Returns the finish kind a paint reagent id leaves on a wall: null for limewash.
/proc/era_paint_kind(reagent_id)
	switch (reagent_id)
		if ("distemper")
			return "distemper"
		if ("oil_paint")
			return "oil"
		if ("emulsion_paint")
			return "emulsion"
	return null

/// Returns the research node a paint reagent id needs, or null when anyone can use it.
/proc/era_paint_node(reagent_id)
	switch (reagent_id)
		if ("distemper")
			return "stone_masonry"
		if ("oil_paint")
			return "fine_arts"
		if ("emulsion_paint")
			return "industrial_plastics"
	return null

/// Whether user knows how to put the paint reagent_id on a wall.
/proc/era_paint_known(mob/user, reagent_id)
	var/node = era_paint_node(reagent_id)
	return !node || research_node_known(user, node)

/// Returns how long a coat of finish kind lasts, in deciseconds of real time.
/proc/era_paint_life(kind)
	switch (kind)
		if ("oil")
			return 6 * ERA_PAINT_WEEK
		if ("emulsion")
			return 13 * ERA_PAINT_WEEK
	return 2 * ERA_PAINT_WEEK

/// Returns the examine word for a coat of finish kind, or null for limewash and stain.
/proc/era_paint_finish_name(kind, stained_floor = FALSE)
	if (stained_floor)
		return null
	switch (kind)
		if ("distemper")
			return "distempered"
		if ("oil")
			return "oil-painted"
		if ("emulsion")
			return "painted"
	return null

#undef ERA_PAINT_WEEK
