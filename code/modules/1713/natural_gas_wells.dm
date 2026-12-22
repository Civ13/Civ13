// Natural gas wells (phase 2d of the underground storeys plan,
// docs/rock-storeys.md "Tapping gas").
//
// The gas pockets in the rock (storey_rock_gas.dm) can be tapped from the land
// above with an oil derrick or rotary rig (oil_drilling.dm):
// - a bore over no oil within the rig's reach aims for the shallowest gas
//   pocket under it instead, and striking it leaves a gas wellhead;
// - a pocket deeper than the rig reaches leaves cuttings that smell of gas;
// - a pocket already tapped by a gas wellhead nearby gives no second strike.
//
// A gas wellhead is gas works (gas_works.dm): it fills its own store with
// natural gas (the methane reagent) from the pocket's reserve, and gasbags,
// gas hoses and factory pipes take it away like any other stored gas. The
// reserve is finite and saved on the wellhead; pressure, and so the flow,
// falls as it empties. A cable-tool derrick's open bore blows out when it
// strikes: gas roars from the hole for a minute and catches fire if a flame
// is near. A rotary rig's casing holds it.
//
// Natural gas burns in gas lamps like town gas (gas_lighting.dm), and a helium
// separator set beside a flowing gas wellhead freezes helium out of it.

#define GAS_WELL_FLOW 3          // units a full-pressure wellhead gives each pipe step
#define GAS_WELL_SPACING 8       // tiles round a gas wellhead whose pocket it drains
#define GAS_WELL_DEEPEST 33      // storeys down a bore can smell gas from
#define GAS_BLOWOUT_TIME 600

/// How many storeys down the shallowest gas pocket under T lies, within reach, or 0.
/proc/rock_gas_depth_at(turf/T, reach)
	if (!T)
		return 0
	for (var/depth = -ROCK_STOREY_TOP to min(reach, GAS_WELL_DEEPEST))
		if (rock_gas_cell(T, -depth))
			return depth
	return 0

/// The gas wellhead within GAS_WELL_SPACING of T that already drains its pocket, or null.
/proc/gas_wellhead_near(turf/T)
	if (!T)
		return null
	for (var/obj/structure/gas_works/gas_wellhead/W in gas_works)
		if (W.z == T.z && get_dist(W, T) <= GAS_WELL_SPACING)
			return W
	return null

/// The units of gas a pocket struck depth storeys down under T holds, from the land's seed.
/proc/gas_pocket_reserve(turf/T, depth)
	var/h = offshore_field_hash(land_oil_seed() + 1931, round(T.x / GAS_WELL_SPACING, 1), round(T.y / GAS_WELL_SPACING, 1), depth)
	return 20000 + (h % 20001) + depth * 1000

/obj/structure/gas_works/gas_wellhead
	name = "gas wellhead"
	desc = "A capped gas bore with a valve and a pipe flange. Natural gas from a pocket deep in the rock fills it under its own pressure. Fill a gasbag at it, run a gas hose to a holder, or pipe it away."
	icon = 'icons/obj/oil_wellhead.dmi'
	icon_state = "wellhead"
	base_state = "wellhead"
	shows_work = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/reserve = 0      // units of gas left in the pocket
	var/reserve_max = 0  // units it held when struck
	var/tmp/blowing = FALSE

/obj/structure/gas_works/gas_wellhead/update_icon()
	icon_state = blowing ? "wellhead_gusher" : "wellhead"

/// Units this wellhead gives a step at its pocket's pressure now.
/obj/structure/gas_works/gas_wellhead/proc/flow()
	if (reserve <= 0 || reserve_max <= 0)
		return 0
	return max(1, round(GAS_WELL_FLOW * reserve / reserve_max, 1))

/obj/structure/gas_works/gas_wellhead/work()
	var/amount = min(flow(), reserve, reagents.get_free_space())
	if (amount <= 0)
		return FALSE
	make("methane", amount)
	reserve -= amount
	return TRUE

/obj/structure/gas_works/gas_wellhead/examine(mob/user, distance)
	..(user, distance)
	if (reserve <= 0)
		to_chat(user, SPAN_WARNING("No gas comes any more: the pocket under it is spent."))
		return
	var/share = reserve_max ? reserve / reserve_max : 0
	if (share > 0.6)
		to_chat(user, SPAN_NOTICE("The gas comes up hard, at full pressure."))
	else if (share > 0.25)
		to_chat(user, SPAN_NOTICE("The gas comes up steadily, but the pressure has fallen."))
	else
		to_chat(user, SPAN_WARNING("The gas only seeps up now: the pocket is nearly spent."))
	if (blowing)
		to_chat(user, SPAN_DANGER("Gas roars out of the open bore!"))

/// Gas roars from the open bore for a while; a flame nearby sets it alight.
/obj/structure/gas_works/gas_wellhead/proc/blow_out()
	if (blowing)
		return
	blowing = TRUE
	update_icon()
	visible_message(SPAN_DANGER("Gas roars out of the open bore with a deafening hiss!"))
	reserve = max(0, reserve - 2000)
	if (gas_blowout_flame_near(src))
		gas_blowout_fire(get_turf(src))
	addtimer(CALLBACK(src, PROC_REF(blow_out_end)), GAS_BLOWOUT_TIME)

/// Ends a blowout once the pressure settles.
/obj/structure/gas_works/gas_wellhead/proc/blow_out_end()
	blowing = FALSE
	update_icon()
	visible_message(SPAN_NOTICE("The roar from \the [src] dies down as the pressure settles."))

/obj/structure/gas_works/gas_wellhead/get_saved_vars()
	var/list/saved = ..()
	saved -= "blowing"
	return saved

/// TRUE when an open flame, fire or lit torch is within two tiles of A.
/proc/gas_blowout_flame_near(atom/A)
	for (var/obj/effect/fire/F in range(2, A))
		return TRUE
	for (var/obj/item/flashlight/torch/L in range(2, A))
		if (L.on)
			return TRUE
	for (var/mob/living/M in range(2, A))
		for (var/obj/item/I in list(M.l_hand, M.r_hand))
			if (I && is_hot(I))
				return TRUE
	return FALSE

/// The blowout catches: fire round the bore burns everyone standing in it.
/proc/gas_blowout_fire(turf/T)
	if (!T)
		return
	playsound(T, 'sound/effects/Explosion2.ogg', 100, FALSE, 12)
	for (var/turf/N in range(1, T))
		if (N.density)
			continue
		for (var/mob/living/L in N) // any storey: fire_reaches() checks the storey
			if (!fire_reaches(L))
				continue
			L.adjustBurnLoss(N == T ? 35 : 20)
			L.fire_stacks += rand(5, 8)
			L.IgniteMob()
		if (!(storey_locate_at(/obj/effect/fire, N, 0)))
			new /obj/effect/fire(N)

/// Called when a bore found no oil within reach: strikes gas if a pocket lies within the bore, or reports a sign. TRUE when the bore struck gas.
/obj/structure/oil_derrick/proc/strike_gas()
	var/turf/T = loc
	var/depth = rock_gas_depth_at(T, bore_depth || reach)
	if (!depth)
		if (rock_gas_depth_at(T, GAS_WELL_DEEPEST))
			visible_message(SPAN_NOTICE("The cuttings from the bottom of the bore smell faintly of gas. A pocket may lie deeper than this rig can bore."))
		return FALSE
	var/obj/structure/gas_works/gas_wellhead/old = gas_wellhead_near(T)
	if (old)
		visible_message(SPAN_WARNING("\The [src]'s bit breaks into a gas pocket, but only a weak breath comes up: the gas wellhead [get_dist(src, old)] tiles away already draws on it."))
		return TRUE
	var/obj/structure/gas_works/gas_wellhead/W = new(T)
	W.reserve = gas_pocket_reserve(T, depth)
	W.reserve_max = W.reserve
	visible_message(SPAN_NOTICE("\The [src] strikes gas [depth] storeys down! A gas wellhead now caps the bore. Take the derrick down."))
	if (gusher_risk())
		W.blow_out()
	return TRUE

#undef GAS_WELL_FLOW
#undef GAS_WELL_SPACING
#undef GAS_WELL_DEEPEST
#undef GAS_BLOWOUT_TIME
