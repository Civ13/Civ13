// ============================================================
// Plumbing between storeys
// ------------------------------------------------------------
// Water pipes (aqueducts.dm) and factory pipes (factory_pipes.dm) built up on
// a storey are fittings of that storey (storey_fittings.dm). Like cables
// (cable_risers.dm), they join only the pipes, taps, tanks and machines of
// their own storey, so the pipes of two floors over the same tiles stay apart.
// A floor sleeve pair (building_services.dm) on one tile joins the pipes of
// two storeys:
//   - factory pipes on both storeys of the tile join one network, both ways,
//     since a pump drives them;
//   - aqueduct water falls through the pair, and rises through it only where
//     it stands as high as the storey above (aqueduct_route_level), so it
//     never climbs above the level it came in at;
//   - sewage only falls (sewers.dm).
// To get water to the top of a house, pump it up a factory pipe to a tap or a
// piped shower, or fill a stone cistern set up on a high storey: a pump can
// fill it, and it feeds the water pipes beside it from its own height, down
// through the sleeves to the floors below (aqueduct_header_cisterns).
// ============================================================

// Moving a pipe onto or off a storey changes what it joins.
/obj/structure/fluid_pipe/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous == storey_fitting)
		return
	fluid_mark_dirty()
	var/turf/T = get_turf(src)
	if (!T)
		return
	for (var/obj/structure/fluid_pipe/P in range(1, T))
		P.update_icon()

/obj/structure/aqueduct/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous == storey_fitting)
		return
	aqueduct_revision++
	aqueduct_update_around(get_turf(src))

// A tap, shower, tank or machine moved onto a storey joins that storey's pipes.
/obj/structure/water_tap/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous != storey_fitting)
		fluid_mark_dirty()
		fluid_refresh_inlets_around(get_turf(src))
		fluid_inlet_refresh()

/obj/structure/fluid_tank/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous != storey_fitting)
		fluid_mark_dirty()

// ---- the stone cistern on a pipe network ------------------------------------
// A pump can fill a stone cistern with water through a factory pipe. Up on a
// storey it is then a header cistern for the water pipes beside it.

/obj/structure/reagent_dispensers/cistern/storey_fitting_put(storey)
	var/previous = storey_fitting
	. = ..()
	if (previous != storey_fitting)
		fluid_mark_dirty()
		aqueduct_revision++
		aqueduct_update_around(get_turf(src))

/obj/structure/reagent_dispensers/cistern/fluid_demand_tier()
	return anchored ? FLUID_TIER_SINK : 0

/obj/structure/reagent_dispensers/cistern/fluid_demand(id)
	if (!anchored || id != "water" || !reagents)
		return 0
	return reagents.get_free_space()

/obj/structure/reagent_dispensers/cistern/fluid_receive(id, amount, data)
	if (fluid_demand(id) <= 0)
		return 0
	return fluid_add_to(reagents, id, amount, data)
