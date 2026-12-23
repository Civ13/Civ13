// Rovers built by members working while away (docs/faction-plans.md). A rover ordered on
// the faction's work board (faction_rovers.dm) is put together at the rover assembly bay by
// the bay's own rules (space/surface_rovers.dm): its stock is filled from the stockpiles,
// its wheels are made from steel by their recipe, and the builder stands by while it is
// assembled. Only ordered rovers are built; workers never choose to build one.

/// The rover to build at the bay W now as its model, or null. Sets works_code.
/datum/agent_character/disconnect/away/proc/wanted_rover(obj/structure/car_workshop/rover_bay/W)
	var/mob/living/human/H = body
	for (var/list/row in map.faction_open_plans(H.civilization)) // faction_plans.dm
		var/model = row["kind"] == "vehicle" && faction_plan_place_fits(row, W) ? faction_rover_model(row["code"]) : null
		if (!model)
			continue
		var/claimant = faction_plan_claimant(row)
		if (claimant && claimant != owner)
			continue
		var/list/unknown = W.model_missing_research(H, model)
		var/refusal
		if (unknown.len)
			refusal = "[english_list(unknown)] research is required to build it."
		else if (!W.clear_footprint(model))
			refusal = "Waiting for the rover assembly bay's square to be cleared."
		else
			// A wheel is made from a steel.
			var/list/costs = W.costs(model)
			costs["steel"] += max(0, costs["wheels"] - W.stock["wheels"])
			costs -= "wheels"
			var/lack = yard_lack(W, W.stock, costs)
			refusal = lack ? "Waiting for [lack] in the stockpiles." : null
		row["note"] = refusal
		if (!refusal)
			works_code = row["code"]
			works_row = row
			return model
	return null

/// Sets works_step for the bay W. Returns FALSE when there is nothing for this member to do.
/datum/agent_character/disconnect/away/proc/rover_bay_step(obj/structure/car_workshop/rover_bay/W)
	works_step = null
	works_want = null
	var/model = wanted_rover(W)
	if (!model)
		return FALSE
	var/filled = yard_filled(W.type, W.stock, W.costs(model))
	if (!filled)
		return !isnull(filled)
	// As its builder will draw it (assemble_for()).
	W.powerneeded = 20
	var/powered = W.draw_cable_power()
	W.finish_work()
	if (!powered)
		works_row["note"] = "The rover assembly bay's cable needs 20 power to build it."
		return FALSE
	works_step = "roll out"
	return TRUE

/// Does the step at the bay W. Returns TRUE when it was done.
/datum/agent_character/disconnect/away/proc/rover_bay_action(obj/structure/car_workshop/rover_bay/W)
	var/model = faction_rover_model(works_code)
	if (!model)
		return FALSE
	switch (works_step)
		if ("load")
			if (works_want == "wheels")
				return fit_wheel(W)
			var/list/costs = W.costs(model)
			return W.take_stock(stock, works_want, costs[works_want] - (W.stock[works_want] || 0)) > 0
		if ("roll out")
			var/obj/structure/vehicleparts/axis/A = W.assemble_for(body, model)
			if (!A)
				return FALSE
			vehicles_built++
			if (still_registered())
				take_vehicle_key(A, get_turf(W))
			return TRUE
	return FALSE
