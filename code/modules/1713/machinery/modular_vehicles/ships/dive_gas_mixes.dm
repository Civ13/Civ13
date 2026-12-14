// Breathing gas mixes for divers (Mixed-Gas Diving research).
//
// A scuba set or a diving air bottle holds a mix, plain air by default:
//
// - Air: scuba goes as deep as open water. Breathed in the deep it brings
//   nitrogen narcosis: the diver turns giddy, slurs and stumbles.
// - Nitrox (32% oxygen): half the nitrogen of air, so twice the time down
//   before a safety stop. Breathed in the deep the extra oxygen poisons:
//   the diver can have a fit and choke on the water.
// - Helitrox (oxygen, nitrogen and helium): scuba goes down to the deep with
//   a clear head. The deep loads the body with helium, which only a stop in
//   open water on the way up lets go (a deep stop), before the nitrogen's
//   safety stop on the shelf.
//
// Mixes are made at a gas blending panel: oxygen and helium from the gas works
// (naval/gas_works.dm) emptied into it, topped up with air by its electric
// compressor. Topping a mixed set up with plain air anywhere else turns it
// back into air (pressure_suits.dm).
//
// The nitrogen and helium loads and the bends are in scuba.dm.

#define BLEND_PANEL_FILL_TIME (4 SECONDS)
#define BLEND_PANEL_VOLUME 480
// Gas units a full tank of each mix takes from the panel.
#define BLEND_NITROX_OXYGEN 20
#define BLEND_HELITROX_HELIUM 40
#define BLEND_HELIOX_HELIUM 60
#define BLEND_HELIOX_OXYGEN 5
// Chance a second, in the deep, of a narcosis turn and of an oxygen fit on nitrox.
#define NARCOSIS_CHANCE 12
#define OXYGEN_FIT_CHANCE 3

/// Returns the name players see for dive mix id.
/proc/dive_mix_name(mix)
	switch (mix)
		if (DIVE_MIX_NITROX)
			return "nitrox"
		if (DIVE_MIX_HELITROX)
			return "helitrox"
		if (DIVE_MIX_HELIOX)
			return "heliox"
	return "air"

/// Returns the deepest sea zone a scuba diver breathing mix can go down to.
/proc/dive_mix_scuba_zone(mix)
	return mix == DIVE_MIX_HELITROX || mix == DIVE_MIX_HELIOX ? SEA_ZONE_DEEP : SEA_ZONE_OPEN

// ---- Tanks ----

/obj/item/pressure_tank
	// What this tank breathes: DIVE_MIX_* (code/__defines/_submarine_definitions.dm).
	var/gas_mix = DIVE_MIX_AIR
	// TRUE for the diving tanks a blending panel fills with a mix.
	var/blendable = FALSE

/obj/item/pressure_tank/scuba
	blendable = TRUE
	item_state = "scuba_set"

/obj/item/pressure_tank/diving
	blendable = TRUE
	item_state = "diving_bottles"

/// Sets what this tank breathes, renaming it and changing its band.
/obj/item/pressure_tank/proc/set_gas_mix(mix)
	if (!blendable)
		mix = DIVE_MIX_AIR
	gas_mix = mix
	name = mix == DIVE_MIX_AIR ? initial(name) : "[initial(name)] ([dive_mix_name(mix)])"
	icon_state = mix == DIVE_MIX_AIR ? initial(icon_state) : "[initial(icon_state)]_[mix]"

/obj/item/pressure_tank/after_load()
	. = ..()
	set_gas_mix(gas_mix)

// ---- The atmospheric diving suit ----
// A hard suit that keeps one atmosphere inside: rated for the abyss, and
// whatever its wearer breathes acts as it would at the surface.

/obj/item/clothing/suit/pressure_suit
	// TRUE for a suit that holds one atmosphere inside: no narcosis or oxygen fits.
	var/one_atmosphere = FALSE

/obj/item/clothing/suit/pressure_suit/diving/atmospheric
	name = "atmospheric diving suit"
	desc = "A jointed cast-aluminium suit that keeps one atmosphere inside however deep it goes. Sealed with its domed helmet and an air bottle it walks the seabed down to the abyss, and the air inside stays plain air. A battery runs its heater. It is very heavy and slow."
	icon_state = "atmospheric_dive_suit"
	item_state = "atmospheric_dive_suit"
	depth_rating = SEA_ZONE_ABYSS
	one_atmosphere = TRUE
	has_heater = TRUE
	heater_charge = 7200 // a full battery (SUIT_HEATER_SECONDS, pressure_suits.dm)
	slowdown = 4
	armor = list(melee = 40, arrow = 30, gun = 15, energy = 5, bomb = 40, bio = 100, rad = 40)

/obj/item/clothing/head/pressure_helmet/diving/atmospheric
	name = "atmospheric diving helmet"
	desc = "A thick aluminium dome with four small ports and twin lamps. It bolts onto an atmospheric diving suit. Use it in hand to switch the lamps."
	icon_state = "atmospheric_dive_helmet"
	item_state = "atmospheric_dive_helmet"
	brightness_on = 7
	armor = list(melee = 40, arrow = 30, gun = 15, energy = 5, bomb = 40, bio = 100, rad = 40)

// ---- What the mix does to the diver ----

/// Returns what this human breathes under the water: the mix in the scuba set or suit tank on their back, or null.
/mob/living/human/proc/dive_breathing_mix()
	if (!scuba_ready() && !pressure_suit_sealed())
		return null
	var/obj/item/pressure_tank/A = back
	return istype(A) ? A.gas_mix : null

/// One second of breathing a mix in zone: narcosis on air in the deep, an oxygen fit on nitrox there.
/mob/living/human/proc/dive_gas_step(zone)
	if (stat || zone < SEA_ZONE_DEEP)
		return
	var/mix = dive_breathing_mix()
	if (!mix || mix == DIVE_MIX_HELITROX || mix == DIVE_MIX_HELIOX)
		return
	var/obj/item/clothing/suit/pressure_suit/S = wear_suit
	if (istype(S) && S.one_atmosphere && pressure_suit_sealed())
		return
	if (mix == DIVE_MIX_NITROX && prob(OXYGEN_FIT_CHANCE))
		visible_message(SPAN_DANGER("[src] convulses violently!"), SPAN_DANGER("Bright lights flash before your eyes and your body jerks out of control! The nitrox is poisoning you this deep."))
		Weaken(3)
		adjustOxyLoss(15)
		return
	if (!prob(NARCOSIS_CHANCE))
		return
	to_chat(src, SPAN_WARNING(pick(
		"Everything down here seems very funny all of a sudden.",
		"Your thoughts drift and you forget what you came down for.",
		"You feel warm, giddy and much too sure of yourself.",
		"The dark around you hums. Was that a voice?")))
	slurring = max(slurring, 5)
	if (prob(30))
		make_dizzy(20)
		confused = max(confused, 2)

// ---- The gas blending panel ----

/obj/structure/gas_blending_panel
	name = "gas blending panel"
	desc = "Gauges, valves and an electric air compressor on a steel board. Empty oxygen and helium into it from gas cylinders or gasbags, cable it to power, set the mix with an empty hand, then use a scuba set or diving air bottle on it to fill it."
	icon = 'icons/obj/gas_works.dmi'
	icon_state = "gas_blending_panel"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	powerneeded = 2
	var/mix = DIVE_MIX_NITROX

/obj/structure/gas_blending_panel/New()
	..()
	create_reagents(BLEND_PANEL_VOLUME)

/obj/structure/gas_blending_panel/Destroy()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	return ..()

/obj/structure/gas_blending_panel/examine(mob/user, distance)
	..(user, distance)
	to_chat(user, SPAN_NOTICE("It is set to [dive_mix_name(mix)]. It holds [round(reagents.get_reagent_amount("oxygen"))] units of oxygen and [round(reagents.get_reagent_amount("helium"))] units of helium."))

/// Returns the oxygen and helium a full tank of mix m takes, as list(oxygen, helium).
/obj/structure/gas_blending_panel/proc/mix_cost(m)
	switch (m)
		if (DIVE_MIX_NITROX)
			return list(BLEND_NITROX_OXYGEN, 0)
		if (DIVE_MIX_HELITROX)
			return list(0, BLEND_HELITROX_HELIUM)
		if (DIVE_MIX_HELIOX)
			return list(BLEND_HELIOX_OXYGEN, BLEND_HELIOX_HELIUM)
	return list(0, 0)

/obj/structure/gas_blending_panel/attack_hand(mob/user)
	var/list/order = list(DIVE_MIX_AIR, DIVE_MIX_NITROX, DIVE_MIX_HELITROX, DIVE_MIX_HELIOX)
	var/at = order.Find(mix)
	mix = order[at % length(order) + 1]
	to_chat(user, SPAN_NOTICE("You turn the valves to [dive_mix_name(mix)]."))
	return TRUE

/obj/structure/gas_blending_panel/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(user, W)
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers/gas_vessel))
		var/obj/item/weapon/reagent_containers/gas_vessel/V = W
		var/id = gas_held(V.reagents)
		if (id != "oxygen" && id != "helium")
			to_chat(user, SPAN_WARNING(id ? "The panel only blends oxygen and helium." : "\The [V] is empty."))
			return TRUE
		var/moved = gas_move(V.reagents, reagents, id, V.reagents.get_reagent_amount(id))
		to_chat(user, SPAN_NOTICE(moved ? "You let [round(moved)] units of [gas_name(id)] into \the [src]." : "\The [src] is full."))
		return TRUE
	if (istype(W, /obj/item/pressure_tank))
		fill(W, user)
		return TRUE
	return ..()

/// Fills tank A with the panel's mix as user. Returns TRUE when filled.
/obj/structure/gas_blending_panel/proc/fill(obj/item/pressure_tank/A, mob/user)
	if (!A.blendable)
		to_chat(user, SPAN_WARNING("\The [A] does not fit the panel. It fills scuba sets and diving air bottles."))
		return FALSE
	var/list/cost = mix_cost(mix)
	// A tank of another mix is vented and filled fresh; one of this mix is topped up.
	var/fraction = A.gas_mix == mix ? A.missing_fraction() : 1
	if (fraction <= 0)
		to_chat(user, SPAN_NOTICE("\The [A] is already full of [dive_mix_name(mix)]."))
		return FALSE
	var/oxygen = cost[1] * fraction
	var/helium = cost[2] * fraction
	if (reagents.get_reagent_amount("oxygen") < oxygen || reagents.get_reagent_amount("helium") < helium)
		to_chat(user, SPAN_WARNING("\The [src] does not hold enough [reagents.get_reagent_amount("helium") < helium ? "helium" : "oxygen"] for [dive_mix_name(mix)]."))
		return FALSE
	if (!draw_cable_power())
		to_chat(user, SPAN_WARNING("\The [src] has no power for its compressor."))
		return FALSE
	to_chat(user, SPAN_NOTICE("You couple \the [A] to \the [src] and open the valves..."))
	var/ok = do_after(user, BLEND_PANEL_FILL_TIME, src)
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	if (!ok || QDELETED(A) || reagents.get_reagent_amount("oxygen") < oxygen || reagents.get_reagent_amount("helium") < helium)
		return FALSE
	if (oxygen)
		reagents.remove_reagent("oxygen", oxygen)
	if (helium)
		reagents.remove_reagent("helium", helium)
	if (A.gas_mix != mix)
		A.air_seconds = 0
	A.refill(A.refill_need())
	A.set_gas_mix(mix)
	to_chat(user, SPAN_NOTICE("\The [A] now holds about [round(A.air_seconds / 60)] minute\s of [dive_mix_name(mix)]."))
	return TRUE

#undef BLEND_PANEL_FILL_TIME
#undef BLEND_PANEL_VOLUME
#undef BLEND_NITROX_OXYGEN
#undef BLEND_HELITROX_HELIUM
#undef BLEND_HELIOX_HELIUM
#undef BLEND_HELIOX_OXYGEN
#undef NARCOSIS_CHANCE
#undef OXYGEN_FIT_CHANCE
