// ============================================================
// Checks and part book for underwater base plans (seabase_plan.dm)
// ------------------------------------------------------------
// Design checks (craft/design_checks.dm) of kind "seabase_plan" judge a
// /datum/seabase_plan the way founding her on the seabed will: an error stops
// her being built, a warning is something her crew will miss, a note is
// advice. Cells are the plan's "col,row". Whether the seabed under the buoy
// is deeper than her hull rating is checked again where she is founded.
// ============================================================

/datum/design_check/seabase_plan
	kind = "seabase_plan"
	abstract_type = /datum/design_check/seabase_plan

/datum/design_check/seabase_plan/check(datum/seabase_plan/D, datum/design_report/R)
	if (istype(D))
		plan_check(D, R)

/// Hook for a seabase plan design check on plan D, adding findings to report R. Does nothing by default.
/datum/design_check/seabase_plan/proc/plan_check(datum/seabase_plan/D, datum/design_report/R)
	return

// One command module: life support, the bilge pump and the supply crate.
/datum/design_check/seabase_plan/command
	order = 10

/datum/design_check/seabase_plan/command/plan_check(datum/seabase_plan/D, datum/design_report/R)
	var/list/at = D.piece_cells("C")
	if (!at.len)
		R.error("She has no command module: it holds her life support, bilge pump and supply crate. Place one.", null, "C")
	else if (at.len > 1)
		R.error("She has [at.len] command modules; a base has one. Make the others workshops.", at.Copy(2), "C")

/datum/design_check/seabase_plan/size
	order = 20

/datum/design_check/seabase_plan/size/plan_check(datum/seabase_plan/D, datum/design_report/R)
	var/count = D.module_count()
	if (count > STATION_PLAN_MAX_MODULES)
		R.error("She has [count] modules; a base is founded with [STATION_PLAN_MAX_MODULES] at most. Add more on the seabed with module kits.")
	else if (count > 4)
		R.note("A base of up to 4 modules costs the base steel; each module past that costs 60 more.")

// Every module must dock to the rest, side by side.
/datum/design_check/seabase_plan/joined
	order = 30

/datum/design_check/seabase_plan/joined/plan_check(datum/seabase_plan/D, datum/design_report/R)
	if (!D.piece_cells("C").len)
		return
	var/list/hops = D.hops()
	var/list/loose = list()
	for (var/at in D.cells)
		if (isnull(hops[at]))
			loose += at
	if (loose.len)
		R.error("[loose.len] module\s [loose.len == 1 ? "does" : "do"] not dock to the rest: each module must stand beside another, north, south, east or west.", loose)

// Divers need a way in: a moon pool, or an airlock whose outer hatch faces the sea.
/datum/design_check/seabase_plan/way_in
	order = 40

/datum/design_check/seabase_plan/way_in/plan_check(datum/seabase_plan/D, datum/design_report/R)
	var/list/pools = D.piece_cells("M")
	var/list/locks = D.piece_cells("A")
	if (!pools.len && !locks.len)
		R.error("She has no way in: divers come and go through a moon pool or an airlock. Place one.", null, "M")
		return
	var/list/bad = list()
	for (var/at in locks)
		if (!D.outer_dir(at))
			bad += at
	if (bad.len)
		R.error("An airlock must dock to exactly one module, so its outer hatch faces the open sea.", bad, "A")

// Air and water: life support and the bilge pump are in the command module.
/datum/design_check/seabase_plan/air
	order = 50

/datum/design_check/seabase_plan/air/plan_check(datum/seabase_plan/D, datum/design_report/R)
	var/list/hops = D.hops()
	var/list/far = list()
	var/list/dry = list()
	for (var/at in hops)
		if (hops[at] > 2)
			far += at
		else if (hops[at] > 1)
			dry += at
	if (far.len)
		R.warning("[far.len] module\s [far.len == 1 ? "is" : "are"] more than two hatches from the command module's life support; build more there or keep the hatches open.", far)
	if (dry.len || far.len)
		R.note("The bilge pump stands in the command module; a flooded module two or more hatches from it has none in reach. Build another bilge pump (Life Support) where it is needed.", dry + far)

/datum/design_check/seabase_plan/living
	order = 60

/datum/design_check/seabase_plan/living/plan_check(datum/seabase_plan/D, datum/design_report/R)
	if (!D.piece_cells("Q").len)
		R.warning("She has no quarters module, so there is no bunk to sleep in. Add one.", null, "Q")
	if (D.hull_rating == SEA_ZONE_SHELF)
		R.note("Her hull is built for the shelf: on deeper seabed it leaks until it floods. Raise the hull rating for deeper water.")
	if (!D.piece_cells("G").len)
		R.note("With no greenhouse module her crew live on what they bring down.", null, "G")

// ---- What each part is ----

/datum/design_part_book/seabase_plan
	kind = "seabase_plan"

/datum/design_part_book/seabase_plan/entries()
	return list(
		"C" = list("what" = "The command module: the base's first sealed module.", "use" = "Holds her heater, CO2 scrubber, electrolyser, bilge pump, workbench and supply crate.", "how" = "Every plan has exactly one; it is built with the base."),
		"Q" = list("what" = "A quarters module with two bunks.", "use" = "Where her crew sleep; a bunk can be claimed as a home bed.", "how" = "Built with the base; on the seabed a habitat module kit (60 steel, Sealed Habitats) adds another."),
		"G" = list("what" = "A greenhouse module with two hydroponics trays.", "use" = "Grows food aboard and turns CO2 back into oxygen.", "how" = "Built with the base; a greenhouse module kit (60 steel, Sealed Habitats) adds another."),
		"W" = list("what" = "A workshop module with a workbench.", "use" = "Room to craft and repair aboard.", "how" = "Built with the base; a workshop module kit (60 steel, Sealed Habitats) adds another."),
		"S" = list("what" = "A storage module with two crates.", "use" = "Keeps supplies, catch and spares aboard.", "how" = "Built with the base; a storage module kit (60 steel, Sealed Habitats) adds another."),
		"M" = list("what" = "A moon pool: a wet room open to the sea through a well in its floor.", "use" = "Divers in sealed suits drop through it to the seabed and come back up the same way. Its air holds the water down; if the air is lost it floods.", "how" = "Built with the base; a moon pool module kit (60 steel, Sealed Habitats) adds another."),
		"A" = list("what" = "An airlock with an inner and an outer hatch.", "use" = "A lock-out for divers: pump it down, open the outer hatch and it floods; shut it and pressurise to blow it dry.", "how" = "Dock it to exactly one module so its outer hatch faces the sea; an airlock module kit (50 steel, Sealed Habitats) adds another."),
		"x" = list("what" = "The eraser.", "use" = "Clears a slot to open seabed.", "how" = "Click a slot. Undo brings it back."),
	)
