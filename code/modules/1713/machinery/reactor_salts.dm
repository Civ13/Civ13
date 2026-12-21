// Molten-salt reactor salts (the thorium reactor's fuel chain on persistent
// worlds; reactor_molten_salt.dm).
//
// The reactor runs on FLiBe, a salt of lithium and beryllium fluorides, with
// its uranium and thorium dissolved in it as fluorides:
// - lithium from spodumene, beryllium from beryl, thorium from monazite sand
//   and fluorine from fluorite (feedstock_ores.dm), purified with an
//   extraction kit;
// - mixed in a beaker, lithium, beryllium and fluorine make FLiBe, and
//   thorium and fluorine make thorium fluoride;
// - poured into the fuel fabrication bench's salt pots (reactor_fuel.dm), the
//   salts are canned with enriched uranium into fuel salt canisters, or on
//   their own into thorium salt canisters.
// These are simplified game conversions: real FLiBe needs lithium-7, and the
// fluorides are made with hydrogen fluoride, not elemental fluorine.

/datum/reagent/flibe
	name = "FLiBe salt"
	id = "flibe"
	description = "A white salt of lithium and beryllium fluorides. Molten, it carries a molten-salt reactor's fuel and heat."
	taste_description = "bitter salt"
	reagent_state = SOLID
	color = "#E8ECEF"

/datum/reagent/flibe/affect_ingest(var/mob/living/human/M, var/alien, var/removed)
	M.adjustToxLoss(2 * removed) // beryllium is poisonous

/datum/reagent/thorium_fluoride
	name = "Thorium Fluoride"
	id = "thorium_fluoride"
	description = "A dense white powder of thorium tetrafluoride, weakly radioactive. Dissolved in FLiBe, its thorium breeds fuel in a molten-salt reactor."
	taste_description = "chalk"
	reagent_state = SOLID
	color = "#F2F0E6"
	radioactive = TRUE

/datum/chemical_reaction/flibe
	name = "FLiBe salt"
	id = "flibe"
	result = "flibe"
	required_reagents = list("lithium" = 2, "beryllium" = 1, "fluorine" = 4)
	result_amount = 3

/datum/chemical_reaction/thorium_fluoride
	name = "Thorium Fluoride"
	id = "thorium_fluoride"
	result = "thorium_fluoride"
	required_reagents = list("thorium" = 1, "fluorine" = 4)
	result_amount = 1
