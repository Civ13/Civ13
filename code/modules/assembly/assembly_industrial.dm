// Civ13 Bulk Industrial Assembly Mechanics: 1:1 Assembly Line Bay and Prefab Sub-Assembly Kits
// (docs/assembly-core-civ13.md).
//
// Zero duplicate stat tables:
//   - /obj/structure/assembly_line_bay builds ANY C13ASM/2 blueprint in stages from bulk stock
//     and instantiates the finished product through the exact same civ13_assembly_instantiate()
//     compiler used by hand-built modular construction (100% 1:1 parity).
//   - /obj/item/prefab_subassembly_kit stamps modular sub-assemblies (powerpack, body kit,
//     precast wall-with-conduit panel, turret ring) that bolt into a live assembly in one fast
//     action while producing ordinary individual modular parts and bus conduits that can be
//     repaired, swapped, or salvaged individually.

// ---------------------------------------------------------------------------
// Automated multi-bay Assembly Line (/obj/structure/assembly_line_bay)

/obj/structure/assembly_line_bay
	name = "assembly line bay"
	desc = "An industrial assembly bay that builds modular blueprints in stages from bulk material stock."
	icon = 'icons/obj/assembly_benches.dmi'
	icon_state = ""
	anchored = TRUE
	density = TRUE
	powered = TRUE
	var/datum/assembly_blueprint/active_blueprint = null
	var/datum/piece_plan/active_plan = null
	var/pieces_done = 0
	var/list/paid = null
	var/list/stock = null
	var/built_count = 0
	var/output_dir = NORTH
	var/list/queued_kits = null
	var/kits_installed = 0

/obj/structure/assembly_line_bay/New()
	..()
	paid = list()
	stock = list()
	queued_kits = list()

/obj/structure/assembly_line_bay/Destroy(force = FALSE)
	clear_job()
	if (islist(stock) && stock.len && isturf(loc))
		piece_refund(stock, loc)
	stock = null
	paid = null
	return ..()

/// Clears the currently loaded blueprint and piece plan, refunding spent materials into stock.
/obj/structure/assembly_line_bay/proc/clear_job()
	eject_kits()
	if (active_plan && !QDELETED(active_plan) && (pieces_done > 0 || (islist(paid) && paid.len)))
		var/list/spent = active_plan.spent(pieces_done, paid)
		if (islist(spent))
			for (var/mat in spent)
				load_material(mat, spent[mat])
	if (active_blueprint && !QDELETED(active_blueprint))
		qdel(active_blueprint)
	active_blueprint = null
	if (active_plan && !QDELETED(active_plan))
		qdel(active_plan)
	active_plan = null
	pieces_done = 0
	paid = list()

/// Loads a copy of blueprint BP into the assembly bay and compiles its staged piece plan.
/obj/structure/assembly_line_bay/proc/load_blueprint(datum/assembly_blueprint/BP)
	if (!istype(BP) || QDELETED(BP))
		return FALSE
	var/datum/assembly_blueprint/cloned = assembly_codec_decode(BP.encode())
	if (!cloned)
		return FALSE
	clear_job()
	active_blueprint = cloned
	active_plan = cloned.to_piece_plan(assembly_cost_catalog())
	pieces_done = 0
	paid = list()
	return TRUE

/// Loads a canonical C13ASM/2 blueprint code into the assembly bay.
/obj/structure/assembly_line_bay/proc/load_blueprint_code(raw_code, list/errors = null)
	var/datum/assembly_blueprint/BP = assembly_codec_decode(raw_code, errors)
	if (!BP)
		return FALSE
	clear_job()
	active_blueprint = BP
	active_plan = BP.to_piece_plan(assembly_cost_catalog())
	pieces_done = 0
	paid = list()
	return TRUE

/// Loads a named preset from assembly_presets() into the assembly bay.
/obj/structure/assembly_line_bay/proc/load_preset(preset_id)
	var/datum/assembly_blueprint/BP = assembly_preset(preset_id)
	if (!BP)
		return FALSE
	clear_job()
	active_blueprint = BP
	active_plan = BP.to_piece_plan(assembly_cost_catalog())
	pieces_done = 0
	paid = list()
	return TRUE

/// Adds amount of material_key to the bay's bulk stock. Returns new stock total.
/obj/structure/assembly_line_bay/proc/load_material(material_key, amount)
	if (!istext(material_key) || !length(material_key) || !isnum(amount) || amount <= 0)
		return 0
	LAZYINITLIST(stock)
	stock[material_key] = (isnum(stock[material_key]) ? stock[material_key] : 0) + round(amount)
	return stock[material_key]

/// Returns the bay's current stock quantity for material_key.
/obj/structure/assembly_line_bay/proc/stock_amount(material_key)
	return (islist(stock) && isnum(stock[material_key])) ? stock[material_key] : 0

/// Returns the total remaining material cost across unfinished pieces of the loaded plan.
/obj/structure/assembly_line_bay/proc/required_remaining()
	var/list/need = list()
	if (!active_plan)
		return need
	var/list/total = active_plan.total_cost()
	var/list/spent = active_plan.spent(pieces_done, paid)
	for (var/key in total)
		var/rem = total[key] - (isnum(spent[key]) ? spent[key] : 0)
		if (rem > 0)
			need[key] = rem
	return _assembly_sorted_assoc(need)

/// Loads held Civ13 material stacks directly into the bay's bulk hopper.
/obj/structure/assembly_line_bay/attackby(obj/item/I, mob/user)
	if (istype(I, /obj/item/prefab_subassembly_kit))
		queue_kit(I, user)
		return TRUE
	if (istype(I, /obj/item/stack))
		var/obj/item/stack/S = I
		var/mat = piece_material(S)
		if (mat)
			var/amt = S.amount
			if (amt > 0 && S.use(amt))
				load_material(mat, amt)
				to_chat(user, SPAN_NOTICE("You load [amt] [mat] into \the [src]."))
				return TRUE
	return ..()

/// Puts a prefab kit in the bay to be bolted into the next product. Returns TRUE when it is taken.
/obj/structure/assembly_line_bay/proc/queue_kit(obj/item/prefab_subassembly_kit/K, mob/user = null)
	if (!istype(K) || QDELETED(K) || !islist(queued_kits))
		return FALSE
	if (K.installed)
		if (user)
			to_chat(user, SPAN_WARNING("That kit is already fitted."))
		return FALSE
	if (!active_blueprint)
		if (user)
			to_chat(user, SPAN_WARNING("Choose a blueprint for \the [src] first."))
		return FALSE
	if (queued_kits.len >= 4)
		if (user)
			to_chat(user, SPAN_WARNING("\The [src] already has four kits waiting."))
		return FALSE
	if (user && !user.drop_from_inventory(K, src))
		return FALSE
	K.forceMove(src)
	queued_kits += K
	if (user)
		to_chat(user, SPAN_NOTICE("You set \the [K] in \the [src]. It will be bolted in when the product is built."))
	return TRUE

/// Puts every waiting kit back on the floor.
/obj/structure/assembly_line_bay/proc/eject_kits()
	if (!islist(queued_kits))
		return
	var/turf/T = get_turf(src)
	for (var/obj/item/prefab_subassembly_kit/K in queued_kits)
		if (!K || QDELETED(K))
			continue
		if (T)
			K.forceMove(T)
	queued_kits = list()

/// Describes the loaded job, what the next piece needs and the stock in the hopper.
/obj/structure/assembly_line_bay/examine(mob/user)
	..(user)
	if (!active_blueprint || !active_plan)
		to_chat(user, "No blueprint is loaded. Use the bay to choose one.")
	else
		to_chat(user, "It is set to build [active_blueprint.name]: [pieces_done] of [active_plan.total_pieces()] pieces done.")
		var/list/need = active_plan.still_needed(pieces_done, paid)
		var/list/needs = list()
		for (var/mat in need)
			needs += "[need[mat]] [mat]"
		if (needs.len)
			to_chat(user, "The next piece needs [jointext(needs, ", ")].")
	var/list/held = list()
	for (var/mat in stock)
		held += "[stock[mat]] [mat]"
	to_chat(user, held.len ? "The hopper holds [jointext(held, ", ")]." : "The hopper is empty. Hit it with a stack of material to load it.")
	if (islist(queued_kits) && queued_kits.len)
		to_chat(user, "[queued_kits.len] prefab kit[queued_kits.len == 1 ? " waits" : "s wait"] to be bolted into the product.")

/// Lets a player choose a blueprint, run the line, or take the stock back out.
/obj/structure/assembly_line_bay/attack_hand(mob/living/human/H)
	if (!istype(H) || !Adjacent(H))
		return
	var/list/rows = list(
		picker_option("Choose a blueprint", "Load one of the factory blueprints into the bay.", null, null, null, "choose"),
		picker_option("Load a blueprint code", "Paste a C13ASM/2 blueprint code into the bay.", null, null, null, "code"),
		picker_option("Build the next piece", "Pay for and finish one piece from the hopper.", null, null, !active_plan, "next"),
		picker_option("Build it all", "Run every remaining piece and turn out the finished product.", null, null, !active_plan, "all"),
		picker_option("Take the stock back", "Unload the hopper onto the floor.", null, null, !islist(stock) || !stock.len, "unload"),
		picker_option("Clear the blueprint", "Drop the loaded blueprint and any work done on it.", null, null, !active_blueprint, "clear"),
	)
#ifdef CORE_HAS_MFD_V2
	rows += picker_option("Open display", "Open the assembly line display panel.", null, null, null, "display")
#endif
	var/choice = pick_option(H, "What should the assembly line bay do?", "Assembly line bay", rows)
	if (!choice || QDELETED(src) || QDELETED(H) || !Adjacent(H) || H.incapacitated())
		return
	switch (choice)
		if ("choose")
			var/list/prows = list()
			for (var/pid in assembly_presets())
				prows += picker_option(capitalize(replacetext(pid, "_", " ")), null, null, null, null, pid)
			var/pid_pick = pick_option(H, "Which blueprint should it build?", "Assembly line bay", prows)
			if (!pid_pick || QDELETED(src) || QDELETED(H) || !Adjacent(H) || H.incapacitated())
				return
			if (load_preset(pid_pick))
				to_chat(H, SPAN_NOTICE("\The [src] is set to build [active_blueprint.name]."))
		if ("code")
			var/typed = player_input(H, "Paste a C13ASM/2 blueprint code.", "Assembly line bay", "", "text", null, TRUE)
			if (!typed || QDELETED(src) || QDELETED(H) || !Adjacent(H) || H.incapacitated())
				return
			if (load_blueprint_code(typed))
				to_chat(H, SPAN_NOTICE("\The [src] is set to build [active_blueprint.name]."))
			else
				to_chat(H, SPAN_WARNING("That blueprint code could not be read."))
		if ("next")
			if (advance_piece(H))
				to_chat(H, SPAN_NOTICE("\The [src] finishes a piece."))
		if ("all")
			var/datum/assembly/civ13/built = run_cycle(get_step(src, output_dir), list("spawn_world" = TRUE))
			if (built)
				to_chat(H, SPAN_NOTICE("\The [src] turns out [built.name]."))
			else
				to_chat(H, SPAN_WARNING("\The [src] stops for lack of stock. Examine it to see what it needs."))
		if ("unload")
			if (islist(stock) && stock.len)
				piece_refund(stock, get_turf(src))
				stock = list()
				to_chat(H, SPAN_NOTICE("You unload the hopper."))
		if ("clear")
			clear_job()
			to_chat(H, SPAN_NOTICE("You clear the blueprint."))
#ifdef CORE_HAS_MFD_V2
		if ("display")
			vehicle_mfd_open(H, src, 0, "ASSEMBLY_LINE")
#endif

/// Pays for and completes one piece from bulk stock. Returns TRUE when a piece finishes.
/obj/structure/assembly_line_bay/proc/advance_piece(mob/user = null)
	if (!powered || !active_plan || active_plan.is_complete(pieces_done))
		return FALSE
	var/list/need = active_plan.still_needed(pieces_done, paid)
	for (var/mat in need)
		if (stock_amount(mat) < need[mat])
			if (user)
				to_chat(user, SPAN_WARNING("\The [src] needs [need[mat]] [mat] in stock for the next piece."))
			return FALSE
	for (var/mat in need)
		var/take = need[mat]
		stock[mat] -= take
		if (stock[mat] <= 0)
			stock -= mat
		active_plan.apply_payment(pieces_done, paid, mat, take)
	pieces_done++
	paid = list()
	return TRUE

/// Runs the bay through all remaining pieces using bulk stock and outputs a genuine 1:1
/// /datum/assembly/civ13 via civ13_assembly_instantiate(). Returns the assembly, or null.
/obj/structure/assembly_line_bay/proc/run_cycle(turf/drop_turf = null, list/ctx = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum/assembly/civ13
#endif
	if (!powered || !active_blueprint || !active_plan)
		return null
	var/total = active_plan.total_pieces()
	while (pieces_done < total)
		if (!advance_piece())
			return null
	var/list/build_ctx = islist(ctx) ? ctx.Copy() : list()
	build_ctx["origin_tag"] = "assembly_line"
	var/turf/target_turf = isturf(drop_turf) ? drop_turf : (isturf(loc) ? loc : null)
	var/datum/assembly/civ13/built = civ13_assembly_instantiate(active_blueprint, target_turf, output_dir, build_ctx)
	if (!built)
		return null
	for (var/obj/item/prefab_subassembly_kit/K in queued_kits.Copy())
		if (!K || QDELETED(K))
			queued_kits -= K
			continue
		if (K.install_into(built, 0, 0, 0))
			queued_kits -= K
			kits_installed++
			qdel(K)
	eject_kits()
	built_count++
	pieces_done = 0
	paid = list()
	return built

/// Pure-scalar status summary of the assembly line bay.
/obj/structure/assembly_line_bay/proc/status_summary()
	return list(
		"powered" = powered ? TRUE : FALSE,
		"blueprint" = active_blueprint ? active_blueprint.name : null,
		"preset_id" = active_blueprint ? active_blueprint.preset_id : null,
		"pieces_done" = pieces_done,
		"total_pieces" = active_plan ? active_plan.total_pieces() : 0,
		"built_count" = built_count,
		"stock" = islist(stock) ? _assembly_sorted_assoc(stock) : list(),
		"remaining" = required_remaining(),
	)

#ifdef CORE_HAS_MFD_V2
/obj/structure/assembly_line_bay/mfd_usable(mob/user)
	return user && !QDELETED(user) && user.stat == CONSCIOUS && isturf(loc) && isturf(user.loc) && z == user.z && get_dist(src, user) <= 2

/obj/structure/assembly_line_bay/mfd_pages(mob/user)
	return list("ASSEMBLY_LINE")

/obj/structure/assembly_line_bay/mfd_reading(page, mob/user, datum/mfd/view)
	var/list/data = status_summary()
	data["queued_kits"] = islist(queued_kits) ? queued_kits.len : 0
	return data

/obj/structure/assembly_line_bay/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (page != "ASSEMBLY_LINE" || !mfd_usable(user))
		return "Nothing answers."
	switch (order)
		if ("load_preset")
			if (!load_preset(value))
				return "Unknown blueprint preset."
			return "Blueprint loaded."
		if ("load_code")
			if (!load_blueprint_code(value))
				return "That blueprint code could not be read."
			return "Blueprint loaded."
		if ("advance")
			if (!advance_piece(user))
				return "Cannot finish the next piece."
			return "Piece finished."
		if ("run_cycle")
			var/datum/assembly/civ13/built = run_cycle(get_step(src, output_dir), list("spawn_world" = TRUE))
			if (!built)
				return "Not enough stock to finish."
			return "Built [built.name]."
		if ("refund")
			if (islist(stock) && stock.len)
				piece_refund(stock, get_turf(src))
				stock = list()
			return "Hopper unloaded."
		if ("clear")
			clear_job()
			return "Blueprint cleared."
	return "Nothing answers."
#endif

// ---------------------------------------------------------------------------
// Stamped Prefab Sub-Assembly Kits (/obj/item/prefab_subassembly_kit)

/obj/item/prefab_subassembly_kit
	name = "prefab sub-assembly kit"
	desc = "A factory-stamped modular sub-assembly kit ready to bolt into an assembly."
	icon = 'icons/obj/assembly_benches.dmi'
	icon_state = ""
	w_class = ITEM_SIZE_LARGE
	var/kit_kind = "powerpack" // "powerpack", "body_kit", "precast_wall_panel", "turret_ring"
	var/skin = null
	var/material = "steel"
	// Relative cell patches: list of assoc dicts ("dx", "dy", "ds", "edges", "roof", "slots")
	var/list/cell_patches = null
	var/list/bus_nodes = null
	var/list/bus_edges = null
	var/list/bom_materials = null
	var/installed = FALSE

/obj/item/prefab_subassembly_kit/Destroy(force = FALSE)
	cell_patches = null
	bus_nodes = null
	bus_edges = null
	bom_materials = null
	return ..()

// Craftable kit variants: each one is the same kit as prefab_subassembly_kit_create() makes for its kind.
/obj/item/prefab_subassembly_kit/examine(mob/user)
	..(user)
	to_chat(user, "It is a stamped [replacetext(kit_kind, "_", " ")] of [material]. Set it in an assembly line bay after choosing a blueprint, and it is bolted in when the bay builds.")

/obj/item/prefab_subassembly_kit/attack_self(mob/user)
	to_chat(user, SPAN_NOTICE("Set \the [src] in an assembly line bay to have it bolted into the next product."))
/obj/item/prefab_subassembly_kit/powerpack
	kit_kind = "powerpack"

/obj/item/prefab_subassembly_kit/powerpack/New()
	..()
	configure_kind(kit_kind)

/obj/item/prefab_subassembly_kit/body_kit
	kit_kind = "body_kit"

/obj/item/prefab_subassembly_kit/body_kit/New()
	..()
	configure_kind(kit_kind)

/obj/item/prefab_subassembly_kit/precast_wall_panel
	kit_kind = "precast_wall_panel"

/obj/item/prefab_subassembly_kit/precast_wall_panel/New()
	..()
	configure_kind(kit_kind)

/obj/item/prefab_subassembly_kit/turret_ring
	kit_kind = "turret_ring"

/obj/item/prefab_subassembly_kit/turret_ring/New()
	..()
	configure_kind(kit_kind)

/// Factory constructing a canonical stamped Prefab Sub-Assembly Kit by kit_kind.
/proc/prefab_subassembly_kit_create(kit_kind = "powerpack", loc = null, skin = null, material = null)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /obj/item/prefab_subassembly_kit
#endif
	var/obj/item/prefab_subassembly_kit/K = new(loc)
	K.configure_kind(kit_kind, skin, material)
	return K

/// Populates this kit's modular patches, buses, and BOM from a canonical kit_kind.
/obj/item/prefab_subassembly_kit/proc/configure_kind(kind, kit_skin = null, kit_material = null)
	kit_kind = kind
	skin = kit_skin
	material = (istext(kit_material) && length(kit_material)) ? kit_material : "steel"
	cell_patches = list()
	bus_nodes = list()
	bus_edges = list()
	bom_materials = list()

	switch (kind)
		if ("powerpack")
			name = "prefab powerpack kit"
			desc = "A drop-in modular engine, gearbox, and radiator powerpack."
			cell_patches += list(list(
				"dx" = 0, "dy" = 0, "ds" = 0,
				"slots" = list(
					list("slot" = "engine", "part" = "engine_diesel", "material" = material, "skin" = skin, "mass" = 160, "capabilities" = list("horsepower" = 160)),
					list("slot" = "drivetrain", "part" = "gearbox_heavy", "material" = material, "skin" = skin, "mass" = 65, "capabilities" = list("gears" = 5)),
					list("slot" = "cooling", "part" = "radiator", "material" = "iron", "skin" = skin, "mass" = 20, "capabilities" = list("cooling" = 50)),
				),
			))
			bus_nodes += list(
				list("bus" = ASSEMBLY_BUS_TORQUE, "id" = "kit_engine", "supply" = 160, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_TORQUE, "id" = "kit_gearbox", "supply" = 0, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_FLUID, "id" = "kit_radiator", "supply" = 50, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_FLUID, "id" = "kit_engine_cool", "supply" = 0, "demand" = 40, "dx" = 0, "dy" = 0, "ds" = 0),
			)
			bus_edges += list(
				list("bus" = ASSEMBLY_BUS_TORQUE, "from" = "kit_engine", "to" = "kit_gearbox", "directed" = TRUE, "capacity" = 160),
				list("bus" = ASSEMBLY_BUS_FLUID, "from" = "kit_radiator", "to" = "kit_engine_cool", "directed" = FALSE, "capacity" = 50),
			)
			bom_materials = list("iron" = 8, "steel" = 12)
		if ("body_kit")
			name = "prefab skinned body kit"
			desc = "A stamped set of modular perimeter panels and roof plating."
			var/sk = skin ? skin : "factory_trim"
			cell_patches += list(list(
				"dx" = 0, "dy" = 0, "ds" = 0,
				"edges" = list(
					"N" = list("part" = "body_panel", "material" = material, "skin" = sk, "armour" = 12, "max_hp" = 90, "mass" = 12),
					"S" = list("part" = "body_panel", "material" = material, "skin" = sk, "armour" = 12, "max_hp" = 90, "mass" = 12),
					"E" = list("part" = "body_panel", "material" = material, "skin" = sk, "armour" = 12, "max_hp" = 90, "mass" = 12),
					"W" = list("part" = "body_panel", "material" = material, "skin" = sk, "armour" = 12, "max_hp" = 90, "mass" = 12),
				),
				"roof" = list("part" = "sheet_roof", "material" = material, "skin" = sk, "load_tier" = 1, "mass" = 14),
			))
			bom_materials = list("steel" = 5)
		if ("precast_wall_panel")
			name = "precast wall-with-conduit panel"
			desc = "A precast structural wall panel with factory-laid power and load conduits."
			var/sk = skin ? skin : "precast_concrete"
			cell_patches += list(list(
				"dx" = 0, "dy" = 0, "ds" = 0,
				"edges" = list(
					"N" = list("part" = "precast_panel", "material" = material, "skin" = sk, "armour" = 20, "max_hp" = 150, "mass" = 30),
				),
			))
			bus_nodes += list(
				list("bus" = ASSEMBLY_BUS_POWER, "id" = "panel_pwr_in", "supply" = 0, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_POWER, "id" = "panel_pwr_out", "supply" = 0, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_LOAD, "id" = "panel_load_base", "supply" = 120, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_LOAD, "id" = "panel_load_top", "supply" = 0, "demand" = 40, "dx" = 0, "dy" = 0, "ds" = 0),
			)
			bus_edges += list(
				list("bus" = ASSEMBLY_BUS_POWER, "from" = "panel_pwr_in", "to" = "panel_pwr_out", "directed" = FALSE, "capacity" = 40),
				list("bus" = ASSEMBLY_BUS_LOAD, "from" = "panel_load_base", "to" = "panel_load_top", "directed" = TRUE, "capacity" = 120),
			)
			bom_materials = list("cable" = 1, "steel" = 3)
		if ("turret_ring")
			name = "prefab turret ring kit"
			desc = "A pre-balanced armoured turret ring with weapon mount and control linkage."
			cell_patches += list(list(
				"dx" = 0, "dy" = 0, "ds" = 0,
				"slots" = list(
					list("slot" = "turret", "part" = "turret_ring_75mm", "material" = material, "skin" = skin, "mass" = 240, "capabilities" = list("firepower" = 75, "turret" = 1)),
				),
			))
			bus_nodes += list(
				list("bus" = ASSEMBLY_BUS_SIGNAL, "id" = "kit_turret_ctrl", "supply" = 0, "demand" = 0, "dx" = 0, "dy" = 0, "ds" = 0),
				list("bus" = ASSEMBLY_BUS_LOAD, "id" = "kit_turret_load", "supply" = 0, "demand" = 240, "dx" = 0, "dy" = 0, "ds" = 0),
			)
			bom_materials = list("iron" = 3, "steel" = 6)

/// TRUE when this kit can be bolted into assembly A at local anchor (lx, ly, storey).
/obj/item/prefab_subassembly_kit/proc/can_install_into(datum/assembly/A, lx = 0, ly = 0, storey = 0)
	if (installed || !istype(A) || QDELETED(A) || !islist(cell_patches) || !cell_patches.len)
		return FALSE
	for (var/list/patch in cell_patches)
		var/tx = lx + (isnum(patch["dx"]) ? patch["dx"] : 0)
		var/ty = ly + (isnum(patch["dy"]) ? patch["dy"] : 0)
		var/ts = storey + (isnum(patch["ds"]) ? patch["ds"] : 0)
		if (!A.get_cell(tx, ty, ts))
			return FALSE
	return TRUE

/// Bolts this prefab kit into assembly A at (lx, ly, storey) in one fast atomic action.
/// Creates ordinary modular cell edges, roof, slot parts, and bus links identical to hand work.
/obj/item/prefab_subassembly_kit/proc/install_into(datum/assembly/A, lx = 0, ly = 0, storey = 0, mob/user = null)
	if (!can_install_into(A, lx, ly, storey))
		return FALSE
	var/anchor_key = assembly_cell_key(lx, ly, storey)
	for (var/list/patch in cell_patches)
		var/tx = lx + (isnum(patch["dx"]) ? patch["dx"] : 0)
		var/ty = ly + (isnum(patch["dy"]) ? patch["dy"] : 0)
		var/ts = storey + (isnum(patch["ds"]) ? patch["ds"] : 0)
		var/datum/assembly_cell/C = A.get_cell(tx, ty, ts)
		if (!C)
			continue
		if (islist(patch["edges"]))
			for (var/side in assembly_edge_sides())
				if (islist(patch["edges"][side]))
					C.set_edge(side, patch["edges"][side])
		if (islist(patch["roof"]))
			C.set_roof(patch["roof"])
		if (islist(patch["undercarriage"]))
			C.set_undercarriage(patch["undercarriage"])
		if (islist(patch["slots"]))
			var/list/needed_caps = list()
			for (var/list/se in patch["slots"])
				needed_caps[se["slot"]] = (needed_caps[se["slot"]] || 0) + 1
			var/datum/component/slot_host/sh = C.ensure_slot_host()
			for (var/st in needed_caps)
				var/cur_used = sh.count_in(st)
				var/req_cap = cur_used + needed_caps[st]
				if (sh.slot_capacity(st) < req_cap)
					sh.set_slot_capacity(st, req_cap)
			for (var/list/se in patch["slots"])
				var/datum/part = A.instantiate_slot_part(C, se)
				if (part && sh.install_part(part, se["slot"]))
					LAZYADD(C.owned_parts, part)
				else if (part)
					qdel(part)

	if (A.bus_graph && islist(bus_nodes))
		for (var/list/bn in bus_nodes)
			var/ck = assembly_cell_key(
				lx + (isnum(bn["dx"]) ? bn["dx"] : 0),
				ly + (isnum(bn["dy"]) ? bn["dy"] : 0),
				storey + (isnum(bn["ds"]) ? bn["ds"] : 0),
			)
			A.bus_graph.add_node(bn["bus"], bn["id"], bn["supply"] || 0, bn["demand"] || 0, ck)
	if (A.bus_graph && islist(bus_edges))
		for (var/list/be in bus_edges)
			A.bus_graph.add_edge(be["bus"], be["from"], be["to"], be["directed"] ? TRUE : FALSE, be["capacity"] || 0, be["loss"] || 0, list(anchor_key))

	installed = TRUE
	A.mark_dirty("prefab_kit_installed", kit_kind)
	if (user)
		to_chat(user, SPAN_NOTICE("You bolt \the [src] into [A.name]."))
	return TRUE

/// Salvages one ordinary installed modular part from assembly A at (lx, ly, storey) by slot_type
/// and part_id, demonstrating zero monolithic lock-in after prefab kit installation.
/proc/assembly_salvage_slot_part(datum/assembly/A, lx, ly, storey, slot_type, part_id)
#ifdef SPACEMAN_DMM
	set SpacemanDMM_return_type = /datum
#endif
	if (!istype(A) || QDELETED(A))
		return null
	var/datum/assembly_cell/C = A.get_cell(lx, ly, storey)
	if (!C || !C.slot_host || QDELETED(C.slot_host))
		return null
	for (var/datum/P in C.slot_host.parts_in(slot_type))
		if (P && P.assembly_part_id() == part_id)
			if (C.slot_host.remove_part(P))
				return P
	return null
