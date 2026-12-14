// ============================================================
// Checks and part book for spacecraft plans (docs/spacecraft-plans.md)
// ------------------------------------------------------------
// Design checks (craft/design_checks.dm) of kind "spacecraft_plan" judge a
// /datum/spacecraft_plan the way her helm (spacecraft.dm) and building her
// to plan (spacecraft_plan.dm) will: an error stops her being built or
// flying, a warning is something her crew will miss, a note is advice. Cells
// are the plan's "deck,col,row".
// ============================================================

/datum/design_check/spacecraft_plan
	kind = "spacecraft_plan"
	abstract_type = /datum/design_check/spacecraft_plan

/datum/design_check/spacecraft_plan/check(datum/spacecraft_plan/D, datum/design_report/R)
	if (istype(D))
		plan_check(D, R)

/// Hook for a spacecraft plan design check on plan D, adding findings to report R. Does nothing by default.
/datum/design_check/spacecraft_plan/proc/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	return

// One bridge module, where her orbital helm stands.
/datum/design_check/spacecraft_plan/bridge
	order = 10

/datum/design_check/spacecraft_plan/bridge/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	var/list/at = D.piece_cells("H")
	if (!at.len)
		R.error("She has no bridge module: her orbital helm stands there, and without it she cannot fly or be built. Place one.", null, "H")
	else if (at.len > 1)
		R.error("She has [at.len] bridge modules; a ship has one helm. Make the others quarters.", at.Copy(2), "H")

// The size her helm flies: modules a deck, modules in all, decks.
/datum/design_check/spacecraft_plan/size
	order = 20

/datum/design_check/spacecraft_plan/size/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	for (var/deck = 1, deck <= SPACECRAFT_MAX_DECKS, deck++)
		var/list/on_deck = D.deck_cells(deck)
		if (on_deck.len > SPACECRAFT_MAX_MODULES)
			R.error("Deck [deck] has [on_deck.len] modules; a ship has at most [SPACECRAFT_MAX_MODULES] on one deck. Any more and she is a station.", on_deck.Copy(SPACECRAFT_MAX_MODULES + 1))
	var/count = D.module_count()
	if (count > SPACECRAFT_MAX_TOTAL_MODULES)
		R.error("She has [count] modules; a ship has at most [SPACECRAFT_MAX_TOTAL_MODULES] on all her decks. Any more and she is a station.")

// Every module must join the bridge: beside another on its deck, or through
// a node shaft to the deck over or under it.
/datum/design_check/spacecraft_plan/joined
	order = 30

/datum/design_check/spacecraft_plan/joined/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	if (D.piece_cells("H").len != 1)
		return
	var/list/joined = D.joined()
	var/list/loose = list()
	for (var/at in D.cells)
		if (!(at in joined))
			loose += at
	if (loose.len)
		R.error("[loose.len] module\s [loose.len == 1 ? "is" : "are"] not joined to the bridge: a module docks beside another, north, south, east or west, and a deck joins the next through a node over a node.", loose)

// Decks off the bridge's deck are storeys of her (orbit_decks.dm): each
// module stands right over or under one on the deck toward the bridge's,
// within the decks a ship may have, and airlocks open only from the bridge's.
/datum/design_check/spacecraft_plan/decks
	order = 35

/datum/design_check/spacecraft_plan/decks/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	var/main = D.bridge_deck()
	if (!main)
		return
	var/list/too_far = list()
	var/list/hanging = list()
	var/list/airlocks = list()
	for (var/at in D.cells)
		var/list/W = spacecraft_plan_where(at)
		var/storey = W[1] - main
		if (!storey)
			continue
		if (storey > ORBIT_DECKS_UP || storey < -ORBIT_DECKS_DOWN)
			too_far += at
			continue
		if (D.cells[at] == "A")
			airlocks += at
		var/toward = W[1] + (storey > 0 ? -1 : 1)
		if (!D.cells[spacecraft_plan_key(toward, W[2], W[3])])
			hanging += at
	if (too_far.len)
		R.error("A ship has at most [ORBIT_DECKS_UP] decks above her bridge's deck and [ORBIT_DECKS_DOWN] below it.", too_far)
	if (airlocks.len)
		R.error("Airlocks belong on the bridge's deck, where they open to space.", airlocks, "A")
	if (hanging.len)
		R.error("[hanging.len] module\s [hanging.len == 1 ? "has" : "have"] nothing under or over [hanging.len == 1 ? "it" : "them"]: a module on another deck stands right over or under a module of the deck toward the bridge's.", hanging)

// A way out.
/datum/design_check/spacecraft_plan/airlock
	order = 40

/datum/design_check/spacecraft_plan/airlock/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	if (!D.piece_cells("A").len)
		R.warning("She has no airlock: her crew cannot step out on EVA or board her from outside. Add one at the end of an arm.", null, "A")

/datum/design_check/spacecraft_plan/living
	order = 60

/datum/design_check/spacecraft_plan/living/plan_check(datum/spacecraft_plan/D, datum/design_report/R)
	if (!D.piece_cells("Q").len && D.piece_cells("H").len)
		R.note("Her only bunks are the two in the bridge module. Add quarters for a bigger crew.", null, "Q")
	if (!D.piece_cells("G").len)
		R.note("With no greenhouse module her crew live on what they carry.", null, "G")
	var/list/open = D.open_shafts()
	if (open.len)
		R.note("[open.len] node module\s [open.len == 1 ? "has" : "have"] no node over or under it: keep its deck hatch shut, or build a deck there later with a node module kit.", open, "N")

// ---- What each part is ----

/datum/design_part_book/spacecraft_plan
	kind = "spacecraft_plan"

/datum/design_part_book/spacecraft_plan/entries()
	return list(
		"H" = list("what" = "The bridge: a quarters module with two bunks where her orbital helm stands.", "use" = "Steer her from the helm: thrusters near a station, courses across the orbit chart. Her tank of rocket propellant is in the helm.", "how" = "Every plan has exactly one. Unfold a habitat module kit (60 steel, Sealed Habitats) and set an orbital helm (30 electronics, Orbital Flight) on its floor; the helm builds the rest of her to plan."),
		"Q" = list("what" = "A quarters module with two bunks.", "use" = "Where her crew sleep.", "how" = "A habitat module kit (60 steel, Sealed Habitats)."),
		"G" = list("what" = "A greenhouse module with two hydroponics trays.", "use" = "Grows food aboard on long voyages.", "how" = "A greenhouse module kit (60 steel, Sealed Habitats)."),
		"W" = list("what" = "A workshop module with a workbench.", "use" = "Room to craft and repair aboard.", "how" = "A workshop module kit (60 steel, Sealed Habitats)."),
		"S" = list("what" = "A storage module with two crates.", "use" = "Carries cargo, ore and spares, and keeps the module kits her helm builds with.", "how" = "A storage module kit (60 steel, Sealed Habitats)."),
		"N" = list("what" = "A node module with a deck hatch in its floor.", "use" = "A node over or under another node joins two decks: climb between them, and with both hatches open the decks share air.", "how" = "A node module kit (70 steel, Orbital Flight). Place nodes in the same slot on decks next to each other."),
		"A" = list("what" = "An airlock with an inner and an outer hatch.", "use" = "Her way out on EVA and in from outside. Pump it down before opening the outer hatch.", "how" = "An airlock module kit (50 steel, Sealed Habitats), on the bridge's deck. Its outer hatch faces away from the one module it docks to."),
		"x" = list("what" = "The eraser.", "use" = "Clears a slot to open space.", "how" = "Click a slot. Undo brings it back."),
	)
