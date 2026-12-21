// Gas in the rock storeys (phase 2d of the underground storeys plan,
// docs/rock-storeys.md "Gas in the rock").
//
// Some rock holds natural gas, laid out by the land's seed like the caverns
// (rock_gas_cell), so the same rock always holds the same pockets:
// - scattered pockets in the rock below the cellars, more of them deeper;
// - a gas cap in the two or three storeys over a live land oil field's
//   reservoir (land_oil_fields.dm).
// The sign: a rock face over a pocket hisses faintly when examined, and a
// safety lamp or canary reacts once the gas is out.
//
// Breaking a pocket's face lets its gas out as firedamp (mine_damp.dm) over the
// open gallery around it, on that storey only. Ordinary rock can release damp
// too, as on the cave levels, from the Early Modern age. A mine fan fitted on
// the storey keeps the gallery round it clear. Firedamp that meets an open flame
// goes up in a blast that burns and knocks down everyone near on that storey;
// it doesn't shake the land above.

#define ROCK_GAS_NOISE 0.8        // gas noise above this is a pocket, from depth band 2
#define ROCK_GAS_NOISE_SHALLOW 0.86 // ... in depth band 1
#define ROCK_GAS_CAP_JITTER 0.35  // share of the rock of an oil field's gas cap that holds gas
#define ROCK_GAS_SPREAD 2         // tiles of open gallery a pocket's gas spreads over
#define ROCK_GAS_BLAST_REACH 3

/// TRUE when the rock of storey at T holds a pocket of natural gas.
/proc/rock_gas_cell(turf/T, storey)
	if (!T || !rock_storey(storey))
		return FALSE
	var/depth = rock_storey_depth(storey)
	if (depth >= 1 && dug_underground_noise("rockgas[storey]", T.x, T.y) > (depth >= 2 ? ROCK_GAS_NOISE : ROCK_GAS_NOISE_SHALLOW))
		return TRUE
	// The gas cap over an oil reservoir, two or three storeys above it.
	if (land_oil_enabled())
		var/oil = land_oil_depth_at(T)
		var/over = oil + storey // storey is negative: storeys above the reservoir
		if (oil && over >= 2 && over <= 3 && rock_cavern_jitter("rockgascap", T.x, T.y, storey) < ROCK_GAS_CAP_JITTER)
			return TRUE
	return FALSE

/// Lets damp out of the rock just broken on storey at T, by user H: a pocket's gas always, otherwise as on the cave levels. Returns the kind let out, or null.
/proc/rock_gas_release(turf/T, storey, mob/living/human/H, found_coal = FALSE)
	if (!T || !storey || !map)
		return null
	var/kind = null
	var/spread = 1
	if (rock_gas_cell(T, storey))
		kind = "firedamp"
		spread = ROCK_GAS_SPREAD
	else if (map.ordinal_age >= 3)
		if (prob(found_coal ? 8 : 3))
			kind = "firedamp"
		else if (prob(2))
			kind = "blackdamp"
	if (!kind || mine_damp_fan_near(T, storey))
		return null
	for (var/turf/N in range(spread, T))
		if (!loft_at(N, storey) || rock_gas_damp_at(N, storey))
			continue
		new /obj/effect/mine_damp(N, kind, storey)
	if (H && kind == "blackdamp")
		to_chat(H, SPAN_WARNING("A breath of stale, dead air sighs out of the broken rock."))
	else if (H && spread > 1)
		to_chat(H, SPAN_WARNING("Gas hisses out of the broken rock."))
	return kind

/// Returns the damp on storey at T, or null.
/proc/rock_gas_damp_at(turf/T, storey)
	for (var/obj/effect/mine_damp/D in T) // any storey: the storey is checked below
		if (D.storey == storey)
			return D
	return null

/// Burns and knocks down everyone on storey within reach of T: firedamp going up in a rock gallery.
/proc/rock_gas_blast(turf/T, storey)
	if (!T)
		return
	playsound(T, 'sound/effects/explosionfar.ogg', 100, TRUE)
	for (var/mob/living/L in range(ROCK_GAS_BLAST_REACH, T))
		if (storey_of(L) != storey)
			continue
		var/dist = get_dist(L, T)
		L.take_overall_damage(0, round(36 / (dist + 1), 1), "a firedamp blast")
		L.Weaken(3 - min(2, dist))
		to_chat(L, SPAN_DANGER("<b>The air itself catches fire with a roar!</b>"))

#undef ROCK_GAS_NOISE
#undef ROCK_GAS_NOISE_SHALLOW
#undef ROCK_GAS_CAP_JITTER
#undef ROCK_GAS_SPREAD
#undef ROCK_GAS_BLAST_REACH
