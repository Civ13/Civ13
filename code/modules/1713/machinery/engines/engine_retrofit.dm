// Engine retrofits: swapping the fuel and valve parts of a combustion engine
// turns it into a sister type on the same block, without building a new one.
//
// Use the engine maker on an engine that is off, broken down by nothing,
// dry, unplugged from its fuel tank and from whatever it drives. A retrofit
// keeps the block (its size) and its worn bearings, gears and shaft; it pays:
//  - steel in hand: the difference in the engine maker's steel per 1000 cc,
//    at least RETROFIT_MIN_STEEL per 1000 cc for new fittings;
//  - one new valve spring per started 10,000 cc, which replaces the old ones.
// Sister types: the four-stroke gasoline family (plain, ethanol-gasoline,
// high efficiency) and the compression family (diesel, biodiesel, Hesselman).
// Later types wait for their era (engine_age_allowed), as at the engine maker.

#define RETROFIT_MIN_STEEL 5
#define RETROFIT_TIME 150

/// Steel per 1000 cc the engine maker charges for engine type path, or 0.
/proc/engine_steel_per_litre(path)
	switch (path)
		if (/obj/structure/engine/internal/gasoline)
			return 50
		if (/obj/structure/engine/internal/gasoline/efficient)
			return 100
		if (/obj/structure/engine/internal/gasoline/ethanol)
			return 60
		if (/obj/structure/engine/internal/diesel)
			return 40
		if (/obj/structure/engine/internal/diesel/biodiesel)
			return 45
		if (/obj/structure/engine/internal/hesselman)
			return 43
	return 0

/// The engine maker's name for engine type path, after its size.
/proc/engine_retrofit_name(path)
	switch (path)
		if (/obj/structure/engine/internal/gasoline, /obj/structure/engine/internal/gasoline/efficient)
			return "4-S gasoline engine"
		if (/obj/structure/engine/internal/gasoline/ethanol)
			return "4-S ethanol-gasoline engine"
		if (/obj/structure/engine/internal/diesel)
			return "diesel engine"
		if (/obj/structure/engine/internal/diesel/biodiesel)
			return "biodiesel engine"
		if (/obj/structure/engine/internal/hesselman)
			return "hesselman engine"
	return "engine"

/// The sister types engine type path can be retrofitted to (exact types only).
/proc/engine_retrofit_family(path)
	var/list/gasoline = list(/obj/structure/engine/internal/gasoline, /obj/structure/engine/internal/gasoline/ethanol, /obj/structure/engine/internal/gasoline/efficient)
	var/list/compression = list(/obj/structure/engine/internal/diesel, /obj/structure/engine/internal/diesel/biodiesel, /obj/structure/engine/internal/hesselman)
	if (path in gasoline)
		return gasoline - path
	if (path in compression)
		return compression - path
	return list()

/// Steel a retrofit of an engine of size cc from type from_path to to_path costs.
/proc/engine_retrofit_steel(from_path, to_path, cc)
	var/per_litre = max(RETROFIT_MIN_STEEL, engine_steel_per_litre(to_path) - engine_steel_per_litre(from_path))
	return max(1, -round(-(per_litre * cc / 1000)))

/// Machine parts a retrofit of an engine of size cc takes: its valve springs.
/proc/engine_retrofit_parts(cc)
	return list(/obj/item/machine_part/spring = max(1, -round(-max(cc, 1) / 10000)))

/// Why E cannot be retrofitted now, or null.
/proc/engine_retrofit_refusal(obj/structure/engine/internal/E)
	if (!istype(E) || QDELETED(E))
		return "There is no engine to work on."
	if (!length(engine_retrofit_family(E.type)))
		return "\The [E] has no sister type to convert to."
	if (E.on)
		return "Turn \the [E] off first."
	if (E.broken)
		return "Repair \the [E] first."
	if (E.waterlogged)
		return "Service \the [E] dry first."
	if (E.fueltank)
		return "Disconnect its fuel tank first."
	if (!isemptylist(E.connections) || E.powersource)
		return "Disconnect what it drives first."
	return null

/// Steel held in H's hands, as one stack's amount.
/proc/engine_retrofit_held_steel(mob/living/human/H)
	for (var/obj/item/stack/material/steel/S in list(H.l_hand, H.r_hand))
		return S.amount
	return 0

/// Hook from /obj/structure/engine/internal/attackby: H uses the engine maker on E.
/proc/engine_retrofit(obj/structure/engine/internal/E, mob/living/human/H)
	if (!istype(H))
		return
	var/why = engine_retrofit_refusal(E)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/steel = engine_retrofit_held_steel(H)
	var/list/parts = engine_retrofit_parts(E.enginesize)
	var/list/rows = list()
	for (var/path in engine_retrofit_family(E.type))
		if (!standalone_engine_build_allowed(H, path))
			continue
		var/obj/structure/engine/internal/T = path
		var/cost = engine_retrofit_steel(E.type, path, E.enginesize)
		var/list/facts = enginemaker_facts(path)
		var/refusal = steel < cost ? "Needs [cost] steel in hand; you hold [steel]." : null
		rows += list(picker_option(initial(T.name), null, path, list("Runs on: [facts[3]]", "Steel: [cost]", "Also needs: [machine_parts_text(parts)]", "Keeps its block, bearings, gears and shaft"), refusal, "[path]"))
	if (!rows.len)
		to_chat(H, SPAN_WARNING(map && map.persistence ? "No eligible conversion is known to you or available yet." : "No sister type of \the [E] can be built in this era."))
		return
	var/choice = pick_option(H, "Convert \the [E] by swapping its fuel and valve parts. It keeps its size and its bearings, gears and shaft.", "Retrofit engine", rows)
	var/target = choice ? text2path(choice) : null
	if (!target || !(target in engine_retrofit_family(E.type)) || !standalone_engine_build_allowed(H, target))
		return
	var/cost = engine_retrofit_steel(E.type, target, E.enginesize)
	var/missing = machine_parts_refusal(H, parts, "The retrofit")
	if (missing)
		to_chat(H, SPAN_WARNING(missing))
		return
	if (engine_retrofit_held_steel(H) < cost)
		to_chat(H, SPAN_WARNING("You need [cost] steel in hand."))
		return
	to_chat(H, SPAN_NOTICE("You start stripping the fuel and valve gear from \the [E]..."))
	if (!do_after(H, trade_time(H, RETROFIT_TIME, "mechanic"), E))
		return
	why = engine_retrofit_refusal(E) || machine_parts_refusal(H, parts, "The retrofit")
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	if (!standalone_engine_build_allowed(H, target))
		return
	if (!enginemaker_pay_steel(H, cost))
		to_chat(H, SPAN_WARNING("You no longer have [cost] steel in hand."))
		return
	take_machine_parts(H, parts)
	var/obj/structure/engine/internal/N = engine_retrofit_build(E, target)
	machine_set_slot_wear(N, "spring", 0) // the new valve springs
	to_chat(H, SPAN_NOTICE("You finish converting it into \a [N]."))

/// Replaces E with a fresh engine of type target on the same block: its size,
/// place and worn parts carry over. Returns the new engine.
/proc/engine_retrofit_build(obj/structure/engine/internal/E, target)
	var/storey = storey_of_own(E)
	var/obj/structure/engine/internal/N = new target(get_turf(E))
	if (storey_of_own(N) != storey)
		N.storey_fitting_put(storey)
	var/obj/structure/engine/internal/T = target
	N.enginesize = E.enginesize
	N.weight = 20 * (N.enginesize / 1000)
	N.name = "[N.enginesize]cc [engine_retrofit_name(target)]"
	N.maxpower = initial(T.maxpower) * (N.enginesize / 1000)
	N.fuelefficiency = initial(T.fuelefficiency) * (N.enginesize / 1000)
	N.dir = E.dir
	N.anchored = E.anchored
	N.pixel_x = E.pixel_x
	N.pixel_y = E.pixel_y
	machine_copy_parts(E, N)
	qdel(E)
	return N

#undef RETROFIT_MIN_STEEL
#undef RETROFIT_TIME
