// Paid player construction, using the same body/engine/seat layouts as map cars.
/obj/structure/car_workshop
	name = "automobile workshop"
	desc = "An electric metalworking and assembly press. Feed steel, glass, cloth, cable and four unattached wheels. It builds a car in the clear square northeast of the press. Finished cars need fuel."
	icon = 'icons/obj/vehicle_presses.dmi' // tests/sprites/create_vehicle_presses.py
	icon_state = "car_workshop" // every press also has a working loop, "[icon_state]_on"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	// stock["woolcloth"] tracks the wool portion of stock["cloth"] for refunds.
	// Missing in old saves means all stored cloth is ordinary cloth.
	// Wood and aluminium are airframe materials (aircraft_hangar.dm); missing
	// in old saves means none stored.
	var/list/stock = list("steel" = 0, "glass" = 0, "cloth" = 0, "cable" = 0, "wheels" = 0, "wood" = 0, "aluminium" = 0)
	var/tmp/busy = FALSE
	var/tmp/assembly_time = 100

// One unplaced press per type answers placement checks for the crafting menu.
var/global/list/car_workshop_prototypes = list()

// Null when user may build result_type where they stand, otherwise why not.
/proc/car_workshop_build_refusal(mob/user, result_type)
	if (!ispath(result_type, /obj/structure/car_workshop))
		return null
	return car_workshop_prototype(result_type).build_refusal(user, get_turf(user))

/// The unplaced press of result_type that answers questions about it.
/proc/car_workshop_prototype(result_type)
	RETURN_TYPE(/obj/structure/car_workshop)
	var/obj/structure/car_workshop/P = car_workshop_prototypes[result_type]
	if (QDELETED(P))
		P = new result_type(null)
		P.should_save = FALSE
		car_workshop_prototypes[result_type] = P
	return P

/obj/structure/car_workshop/persistence_runtime_var(key)
	return (key in list("busy", "assembly_time", "powerneeded", "powersource_ref", "project_frames")) || ..(key)

/obj/structure/car_workshop/after_load()
	..()
	busy = FALSE
	powerneeded = 0
	SET_LAZY(powersource, null)
	// A press saved before it had its own art comes back with it.
	icon = initial(icon)
	icon_state = initial(icon_state)
	update_project_frames()

/// Returns the list of vehicle models this workshop can assemble, mapped to their types.
/obj/structure/car_workshop/proc/models()
	. = list("ASNO Piccolino" = /obj/effects/premadevehicles/asno/piccolino, "ASNO Quattroporte" = /obj/effects/premadevehicles/asno/quattroporte, "Ubermacht Erstenklasse" = /obj/effects/premadevehicles/ubermacht/erstenklasse, "SMC Falcon" = /obj/effects/premadevehicles/smc/falcon, "SMC Falcon Unmarked" = /obj/effects/premadevehicles/smc/falcon/unmarked, "SMC Wyoming" = /obj/effects/premadevehicles/smc/wyoming, "Yamasaki Shinobu" = /obj/effects/premadevehicles/yamasaki/shinobu, "Yamasaki Police Shinobu" = /obj/effects/premadevehicles/yamasaki/shinobu/police, "Yamasaki Kazoku" = /obj/effects/premadevehicles/yamasaki/kazoku)
	// Trucks, carriers and tanks, built piece by piece only (craft/vehicle_works.dm).
	. += works_models()

// Research the press needs before it will take inputs or assemble.
/// Returns the research node ids a user needs to use this workshop.
/obj/structure/car_workshop/proc/required_nodes()
	return list("automobiles", "electricity")

// Display names of the required research H's faction has not finished.
/// Returns the names of required research that H has not yet learned.
/obj/structure/car_workshop/proc/missing_research(mob/living/human/H)
	. = list()
	for (var/node_id in required_nodes())
		if (!H || !map || !research_node_known(H, node_id))
			var/datum/research_node/N = get_research_node(node_id)
			. += N ? N.name : node_id

/// Returns TRUE when H has all the research needed to use the workshop.
/obj/structure/car_workshop/proc/allowed(mob/living/human/H)
	return H && map && !length(missing_research(H))

/// Returns the footprint size of model, or 0 if the workshop cannot build it.
/obj/structure/car_workshop/proc/model_size(model)
	if (!(model in models()))
		return 0
	var/list/spec = works_spec(model)
	if (spec)
		return spec["size"]
	return (model in list("ASNO Piccolino", "ASNO Quattroporte", "Yamasaki Kazoku")) ? 3 : 4

/// Returns the materials needed to assemble model as a list, or null if it is unknown.
/obj/structure/car_workshop/proc/costs(model)
	var/size = model_size(model)
	if (!size)
		return null
	var/list/spec = works_spec(model)
	if (spec)
		var/list/works_cost = spec["cost"]
		// A project in another hull pays for it (vehicle_hulls.dm).
		return works_hull_cost(works_cost.Copy(), spec["gun"], project == model ? project_hull : null)
	return list("steel" = size == 3 ? 40 : 60, "glass" = size == 3 ? 6 : 8, "cloth" = size == 3 ? 4 : 6, "cable" = 10, "wheels" = 4)

/// Returns text telling H which research is required.
/obj/structure/car_workshop/proc/requirement_text(mob/living/human/H)
	var/list/missing = missing_research(H)
	return "[english_list(missing.len ? missing : required_nodes())] research [missing.len == 1 ? "is" : "are"] required."

/// Returns the menu text showing the stored materials and typical costs.
/obj/structure/car_workshop/proc/menu_text()
	return "Stored: [stock["steel"]] steel, [stock["glass"]] glass, [stock["cloth"]] cloth, [stock["cable"]] cable, [stock["wheels"]] wheels. Small cars cost 40/6/4/10/4; large cars cost 60/8/6/10/4. Keep the northeast 4x4 bay empty. Trucks, carriers and tanks are built piece by piece, or from a vehicle sheet used on the press. Use a car vehicle sheet on the press to build its design; the bay it needs depends on the sheet."

/// Returns the message shown when model has been assembled.
/obj/structure/car_workshop/proc/assembled_message(model)
	return "Your [model] is assembled. Add the correct fuel before driving."

/// Returns TRUE when the stored materials cover the cost of model.
/obj/structure/car_workshop/proc/has_inputs(model)
	var/list/required = costs(model)
	if (!required)
		return FALSE
	for (var/key in required)
		if ((stock[key] || 0) < required[key])
			return FALSE
	return TRUE

// Assembly bay terrain: dry, open floor. Shared by assembly and placement.
/// Returns TRUE when T is a dry, open floor turf usable as part of the assembly bay.
/obj/structure/car_workshop/proc/bay_floor(turf/T)
	return istype(T, /turf/floor) && !istype(T, /turf/floor/beach/water) && !T.density

/// Returns TRUE when what the workshop builds is launched into deep water beside it.
/obj/structure/car_workshop/proc/builds_afloat()
	return FALSE

/// Returns the footprint size of the largest model the workshop can build.
/obj/structure/car_workshop/proc/largest_model_size()
	. = 0
	for (var/model in models())
		var/list/spec = works_spec(model)
		if (spec && spec["oversize"])
			continue
		. = max(., model_size(model))

// Why a press placed on origin by H could never assemble anything, or null.
// Reuses the research, bay terrain and cable checks the press runs when used.
// Loose items in the bay are not counted: assembly asks for them to be moved.
/// Returns a message explaining why the workshop cannot be built at origin for H, or an empty result if it can.
/obj/structure/car_workshop/proc/build_refusal(mob/living/human/H, turf/origin)
	if (!isturf(origin))
		return "The [name] must be built on the ground."
	var/list/missing = list()
	var/list/research = missing_research(H)
	if (research.len)
		missing += "[english_list(research)] research"
	var/size = largest_model_size()
	var/blocked = 0
	for (var/dx = 1, dx <= size, dx++)
		for (var/dy = 1, dy <= size, dy++)
			var/turf/T = locate(origin.x + dx, origin.y + dy, origin.z)
			if (!bay_floor(T))
				blocked++
				continue
			for (var/obj/O in storey_contents(T, src))
				if (O.simulated && O.density && O.anchored)
					blocked++
					break
	if (blocked)
		missing += "a dry, open [size]x[size] floor bay to the northeast of this spot ([blocked] [blocked == 1 ? "tile is" : "tiles are"] walls, water, off the map or fixed structures)"
	if (!(locate(/obj/structure/cable) in range(1, origin)))
		missing += "a laid power cable on or next to this spot (assembly draws 20 power)"
	if (!missing.len)
		return null
	return "The [name] could not work here. Missing: [jointext(missing, "; ")]."

// Loose objects and occupants must also be moved out of the assembly bay
// (bay_clear(), craft/vehicle_sheet_works.dm). Every lit turf holds a lighting
// overlay, and ghosts or landmarks may share the square; none of those are
// physical, so they don't count.
/// Returns TRUE when the bay is clear for the footprint of model.
/obj/structure/car_workshop/proc/clear_footprint(model)
	return bay_clear(model_size(model))

// The stock a fed stack goes to, or null. Subtypes take more kinds.
/// Returns the stock key for the material item I, or null if the workshop does not accept it.
/obj/structure/car_workshop/proc/stock_key(obj/item/I)
	if (istype(I, /obj/item/stack/material/steel)) return "steel"
	if (istype(I, /obj/item/stack/material/wood)) return "wood"
	if (istype(I, /obj/item/stack/material/aluminium)) return "aluminium"
	if (istype(I, /obj/item/stack/material/glass)) return "glass"
	if (is_cloth_sheet(I)) return "cloth"
	if (istype(I, /obj/item/stack/cable_coil)) return "cable"
	return null

// The most of a material the press holds: 200, or enough for its dearest
// model (a carrier's 400 steel), or for a vehicle sheet
// (craft/vehicle_sheet_works.dm, sheet_stock_cap()).
/// Returns the most of material key the workshop can store.
/obj/structure/car_workshop/proc/stock_cap(key)
	. = max(200, sheet_stock_cap(key))
	for (var/model in models())
		var/list/C = costs(model)
		if (C && C[key])
			. = max(., C[key])

/obj/structure/car_workshop/attackby(obj/item/I, mob/living/human/H)
	if (busy || QDELETED(I) || !allowed(H) || !Adjacent(H))
		return
	// A vehicle sheet is built from the stock (craft/vehicle_sheet_works.dm).
	if (sheet_offered(I))
		offer_sheet(H, I)
		return
	// A project in the bay takes the materials for its next piece.
	if ((project || sheet_project) && istype(I, /obj/item/stack))
		project_add(H, I)
		return
	var/key = stock_key(I)
	if (key)
		take_stock(I, key)
		return
	return ..()

/// Puts up to most of the stack S into the stock as key, as far as there is room. Returns the amount taken.
/obj/structure/car_workshop/proc/take_stock(obj/item/stack/S, key, most = INFINITY)
	var/wool_payment = key == "cloth" && istype(S, /obj/item/stack/material/woolcloth)
	var/payment = min(S.amount, stock_cap(key) - (stock[key] || 0), most)
	if (payment <= 0 || !S.use(payment))
		return 0
	stock[key] = (stock[key] || 0) + payment
	if (wool_payment) stock["woolcloth"] = (stock["woolcloth"] || 0) + payment
	return payment

// Wheels are structures: drag an unused wheel onto the workshop.
/obj/structure/car_workshop/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (busy || QDELETED(O) || !allowed(H) || !Adjacent(H) || !O.Adjacent(H))
		return
	if (istype(O, /obj/structure/cable) && O.Adjacent(src) && isturf(O.loc))
		power_point_forget_owner()
		if (powersource)
			powersource.update_power(0, 1, src)
			powersource.connections -= src
		SET_LAZY(powersource, O)
		powersource.connections |= src
		to_chat(H, SPAN_NOTICE("You connect \the [src] to the power cable."))
		return
	if ((project || sheet_project) && istype(O, /obj/structure/vehicleparts/movement))
		project_add(H, O)
		return
	if (O.type == /obj/structure/vehicleparts/movement && stock["wheels"] < 4)
		var/obj/structure/vehicleparts/movement/W = O
		if (!W.axis && !W.connected && !W.broken && !W.anchored)
			stock["wheels"]++
			qdel(W)

/obj/structure/car_workshop/attack_hand(mob/living/human/H)
	if (busy || !istype(H) || !Adjacent(H))
		return
	if (!allowed(H))
		to_chat(H, SPAN_WARNING(requirement_text(H)))
		return
	var/datum/vehicle_bay_use/use = new(src, H)
	var/list/options = models().Copy()
	for (var/model in options.Copy())
		if (!one_go(model) || length(model_missing_research(H, model)))
			options -= model
	var/list/extras = extra_options()
	options += extras
	var/list/projects = project_options(H)
	var/list/active_project = project_paid
	options += projects
	// Breaking a vehicle in the bay down for parts (craft/vehicle_breakdown.dm).
	var/list/breakdowns = breakdown_options()
	options += breakdowns
	options["Unload inputs"] = "unload"
	options["Service vehicle keys"] = "keys"
	var/list/rows = list()
	for (var/label in options)
		var/title = label
		var/preview = null
		if (label in breakdowns)
			preview = breakdowns[label]
			var/turf/T = get_turf(preview)
			if (T)
				title = "[label] (bay tile [T.x], [T.y])"
		else if (label == "Service vehicle keys")
			preview = /obj/item/vehicle_key
		rows += list(picker_option(title, "", preview, null, null, label))
	var/text = menu_text()
	if (piece_projects)
		text += " [project_status()]"
		if (!project && !sheet_project)
			text += " Or build one piece by piece in the bay: the materials are brought a piece at a time, by anyone, to the press or to the vehicle."
	var/choice = pick_option(H, text, name, rows)
	if (!(choice in options) || !use.current() || busy)
		return
	if (choice in extras)
		var/list/current_extras = extra_options()
		if (current_extras[choice] == extras[choice])
			extra_action(H, extras[choice], use)
		return
	if (choice in projects)
		var/list/current_projects = project_options(H)
		if (active_project == project_paid && current_projects[choice] == projects[choice])
			project_action(H, projects[choice])
		return
	if (choice in breakdowns)
		breakdown_action(H, breakdowns[choice])
		return
	if (choice == "Unload inputs")
		unload()
		return
	if (choice == "Service vehicle keys")
		choose_vehicle_key_service(H, use)
		return
	assemble_for(H, choice)

/// Selects an exact vehicle and its key service before asking for payment.
/obj/structure/car_workshop/proc/choose_vehicle_key_service(mob/living/human/H, datum/vehicle_bay_use/use)
	var/list/rows = list()
	for (var/obj/structure/vehicleparts/axis/A in range(5, src))
		if (key_service_vehicle(A))
			var/turf/T = get_turf(A)
			var/list/selection = list(A, T, A.keyed_vehicle_id, A.key_generation)
			rows += list(picker_option("[rows.len + 1]. [A.reg_number] ([A.keyed_vehicle_id])", "", /obj/item/vehicle_key, list("Bay tile [T.x], [T.y]"), null, selection))
	if (!rows.len)
		to_chat(H, SPAN_WARNING("Park a stopped, unoccupied vehicle in the northeast service bay first."))
		return
	var/list/selection = pick_option(H, "Select a stopped unoccupied vehicle in the northeast service bay.", "[name]: Vehicle keys", rows)
	if (!selection || !key_menu_current(use, selection))
		return
	rows = list(
		picker_option("Copy", "Needs a matching key.", /obj/item/vehicle_key),
		picker_option("Rekey", "Makes old keys useless.", /obj/item/vehicle_key))
	var/action = pick_option(H, "Which key service do you want?", "[name]: Vehicle keys", rows)
	if ((action in list("Copy", "Rekey")) && key_menu_current(use, selection))
		service_vehicle_key(H, selection[1], action == "Rekey", use)

/// Keeps a key selection tied to the same stopped vehicle, tile and key generation.
/obj/structure/car_workshop/proc/key_menu_current(datum/vehicle_bay_use/use, list/selection)
	var/obj/structure/vehicleparts/axis/A = selection[1]
	return use.current() && !busy && !QDELETED(A) && get_turf(A) == selection[2] && A.keyed_vehicle_id == selection[3] && A.key_generation == selection[4] && key_service_vehicle(A)

// Subtypes add menu entries (label = action) handled by extra_action().
/// Returns extra menu options for subtypes. Empty by default.
/obj/structure/car_workshop/proc/extra_options()
	return list()

/// Hook for handling an extra menu action chosen by H. Does nothing by default.
/obj/structure/car_workshop/proc/extra_action(mob/living/human/H, action, datum/vehicle_bay_use/use)
	return

/// Runs the assembly delay for H with the workshop shown as running. Returns TRUE if H finished.
/obj/structure/car_workshop/proc/wait_for_assembly(mob/living/human/H)
	icon_state = "[initial(icon_state)]_on"
	. = do_after(H, trade_time(H, assembly_time, "mechanic"), src)
	icon_state = initial(icon_state)

/// Assembles the chosen model for H if they are allowed and inputs and space are available. Returns null on failure.
/obj/structure/car_workshop/proc/assemble_for(mob/living/human/H, choice)
	if (busy || !Adjacent(H) || !allowed(H))
		return null
	var/list/unknown = model_missing_research(H, choice)
	if (unknown.len)
		to_chat(H, SPAN_WARNING("[english_list(unknown)] research is required to build a [choice]."))
		return null
	if (!one_go(choice) || !has_inputs(choice) || !clear_footprint(choice))
		to_chat(H, SPAN_WARNING("Assembly needs all inputs and an empty, dry floor bay."))
		return null
	busy = TRUE
	powerneeded = 20
	if (!draw_cable_power())
		finish_work()
		to_chat(H, SPAN_WARNING("Connect an active cable supply with 20 available power."))
		return
	var/completed = wait_for_assembly(H)
	if (QDELETED(src))
		return null
	var/obj/structure/vehicleparts/axis/result
	if (completed && Adjacent(H) && allowed(H) && draw_cable_power())
		result = complete_assembly(choice)
		if (result)
			to_chat(H, SPAN_NOTICE(assembled_message(choice)))
	finish_work()
	return result

// A press only draws power while it works, so nothing links it to a cable
// ahead of time: a power point serves machines with a standing demand, and a
// save does not keep the link. Before each draw the press joins a laid cable
// on or next to its tile (a live one first), or else the nearest power point
// in reach. A cable dragged onto the press is kept while it still reaches.
/// Finds the nearest powered cable and connects the workshop to it.
/obj/structure/car_workshop/proc/find_cable()
	if (!isturf(loc))
		return
	var/obj/structure/cable/linked = powersource
	if (linked && !QDELETED(linked) && (src in linked.connections) && cable_reach(linked))
		return
	var/obj/structure/cable/best = null
	for (var/obj/structure/cable/C in range(1, src))
		if (QDELETED(C) || !isturf(C.loc))
			continue
		if (!best || (C.powerflow > 0 && best.powerflow <= 0))
			best = C
	if (!best)
		power_point_moved()
		return
	power_point_forget_owner()
	if (powersource)
		power_point_unlink_source()
	SET_LAZY(powersource, best)
	best.connections |= src

// The cable a press picked (or kept from an earlier pick) can be a dead stub
// beside a live line, and powerflow is stale until a traversal runs, so a
// failed draw tries every other laid cable on or next to the press before it
// gives up. Players otherwise had to drag the live cable onto the press.
/obj/structure/car_workshop/draw_cable_power()
	if (powerneeded <= 0)
		return ..()
	find_cable()
	if (..())
		return TRUE
	if (!isturf(loc))
		return FALSE
	var/obj/structure/cable/tried = powersource
	for (var/obj/structure/cable/C in range(1, src))
		if (C == tried || QDELETED(C) || !isturf(C.loc))
			continue
		power_point_forget_owner()
		if (powersource)
			power_point_unlink_source()
		SET_LAZY(powersource, C)
		C.connections |= src
		if (..())
			return TRUE
	return FALSE

/// Ends assembly work, releasing the power draw and busy state.
/obj/structure/car_workshop/proc/finish_work()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	powerneeded = 0
	busy = FALSE

/obj/structure/car_workshop/Destroy()
	finish_work()
	clear_project_frames()
	return ..()

/// Drops all stored materials as stacks onto the workshop turf.
/obj/structure/car_workshop/proc/unload()
	// Separate the paid textile kinds before creating refundable stacks.
	stock["woolcloth"] = min(stock["woolcloth"] || 0, stock["cloth"])
	stock["cloth"] -= stock["woolcloth"]
	var/list/paths = list("steel" = /obj/item/stack/material/steel, "glass" = /obj/item/stack/material/glass, "cloth" = /obj/item/stack/material/cloth, "woolcloth" = /obj/item/stack/material/woolcloth, "cable" = /obj/item/stack/cable_coil, "wood" = /obj/item/stack/material/wood, "aluminium" = /obj/item/stack/material/aluminium)
	for (var/key in paths)
		var/path = paths[key]
		while (stock[key] > 0)
			var/obj/item/stack/S = new path(get_turf(src), 1, FALSE)
			S.amount = min(stock[key], S.max_amount)
			stock[key] -= S.amount
			S.update_icon()
	while (stock["wheels"] > 0)
		new /obj/structure/vehicleparts/movement(get_turf(src))
		stock["wheels"]--

/// Spends the stored materials and builds the finished model. Returns null on failure.
/obj/structure/car_workshop/proc/complete_assembly(model)
	if (!has_inputs(model) || !clear_footprint(model))
		return null
	var/list/choices = models()
	var/path = choices[model]
	var/obj/effects/premadevehicles/B = new path(null, TRUE)
	var/obj/structure/vehicleparts/axis/A = assemble_layout(B, model_size(model))
	qdel(B)
	if (!A)
		return null
	var/list/works = works_spec(model)
	if (works)
		works_fit(A, works + list("name" = model))
	A.core_origin_tag = works ? "works" : "workshop"
	A.vehicle_finalize_assembled(null, vehicle_project_hull(costs(model)))
	if (!vehicle_key_service.issue_constructed(A, get_turf(src)))
		A.destroy_assembled_vehicle()
		return null
	var/list/required = costs(model)
	for (var/key in required)
		stock[key] -= required[key]
	// Spend ordinary cloth first, retaining wool provenance for excess stock.
	stock["woolcloth"] = min(stock["woolcloth"] || 0, stock["cloth"])
	return A

/// Builds the parts of a premade vehicle B in the bay and returns its axis.
/obj/structure/car_workshop/proc/assemble_layout(obj/effects/premadevehicles/B, size)
	var/list/parts = list()
	var/obj/structure/vehicleparts/axis/A = new B.axis()
	A.dir = SOUTH
	A.color = B.custom_color
	A.new_number()
	var/obj/structure/bed/chair/drivers/D
	// The body stands against the east edge of the bay.
	var/width = workshop_layout_width(B)
	for (var/coords in B.tocreate)
		var/list/C = splittext(coords, ",")
		var/turf/T = locate(x + size - width + text2num(C[1]), y + text2num(C[2]), z)
		for (var/partpath in B.tocreate[coords])
			// Map templates include free fuel/accessories. Manufacture only vehicle parts.
			partpath = workshop_layout_part(partpath)
			if (!partpath)
				continue
			var/obj/O = new partpath(T)
			parts += O
			O.dir = SOUTH
			O.anchored = TRUE
			if (istype(O, /obj/structure/vehicleparts/frame))
				var/obj/structure/vehicleparts/frame/F = O
				SET_LAZY_ON(F, axis, A)
				A.components += F
			if (istype(O, /obj/structure/engine/internal))
				SET_LAZY_ON(A, engine, O)
				SET_LAZY_ON(A.engine, key_axis, A)
				A.engine.engineclass = istype(A, /obj/structure/vehicleparts/axis/car) ? "carengine" : "engine"
				A.engine.icon = 'icons/obj/vehicles/vehicleparts.dmi'
			// A traction engine's steam engine keeps its own look (traction_engine.dm).
			else if (istype(O, /obj/structure/engine) && A.runs_on_steam())
				SET_LAZY_ON(A, engine, O)
				SET_LAZY_ON(A.engine, key_axis, A)
			if (istype(O, /obj/structure/bed/chair/drivers))
				D = O
	if (!D || !A.engine)
		for (var/obj/O in parts)
			qdel(O)
		qdel(A)
		return null
	A.check_corners()
	A.loc = get_turf(A.corners[2]) // on the ground as a map's car has it: inside the frame it would not steer freely
	SET_LAZY_ON(D, axis, A)
	SET_LAZY_ON(A, wheel, D.wheel)
	SET_LAZY_ON(A.wheel, control, locate(/obj/structure/vehicleparts/frame) in D.loc)
	for (var/obj/item/weapon/reagent_containers/glass/barrel/fueltank/F in parts)
		SET_LAZY_ON(A.engine, fueltank, F)
		F.icon_state = "fueltank_incar"
	for (var/obj/structure/vehicleparts/movement/W in parts)
		var/obj/structure/vehicleparts/frame/F = locate() in W.loc
		W.MouseDrop(F)
	for (var/obj/structure/lamp/lamp_small/tank/L in parts)
		SET_LAZY_ON(L, connection, A.engine)
	for (var/obj/structure/vehicleparts/license_plate/P in parts)
		SET_LAZY_ON(P, axis, A)
		P.reg_number = A.reg_number
		P.name = A.reg_number
	// The turning matrix is square, including empty space alongside the body.
	for (var/dx = 1, dx <= size, dx++)
		for (var/dy = 1, dy <= size, dy++)
			var/turf/T = locate(x + dx, y + dy, z)
			if (!(locate(/obj/structure/vehicleparts/frame) in T))
				var/obj/effect/pseudovehicle/P = new(T)
				SET_LAZY_ON(P, link, A)
				P.dir = SOUTH
				A.components += P
	A.vehicle_finalize_assembled(parts)
	return A

// Stack recipe guard: the bay or cable may change during the wait, so it is checked again.
/datum/craft_guard/car_workshop
	order = 50
	after_wait = TRUE

/datum/craft_guard/car_workshop/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	var/message = car_workshop_build_refusal(H, R.result_type)
	return message ? SPAN_WARNING(message) : null
