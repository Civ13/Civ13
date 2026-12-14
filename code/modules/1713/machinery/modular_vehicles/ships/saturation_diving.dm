// Saturation diving (Saturation Diving research).
//
// A saturation chamber fitted in a habitat module on the seabed presses a
// diver down to the module's depth. Their body then holds all the gas it can,
// so they work the water outside at that depth, deep or abyss, in any sealed
// suit, with no stops on the way back to the base: the suit counts as built
// for the depth they live at. Down there they should breathe heliox (oxygen
// and helium): air or nitrox still bring narcosis or oxygen fits, and heliox
// makes the voice squeak.
//
// A saturated diver must stay down: under the water or in a base on the
// seabed. Coming up any other way tears the body apart with the bends. The way
// home is a long decompression in the chamber.
//
// Heliox is blended at the gas blending panel (dive_gas_mixes.dm). Breathed by
// a scuba diver who is not saturated it works like helitrox, with more helium
// and no nitrogen.

#define SATURATION_PRESS_TIME (60 SECONDS)
#define SATURATION_DECOMPRESS_DEEP (120 SECONDS)
#define SATURATION_DECOMPRESS_ABYSS (240 SECONDS)
#define SATURATION_PRESS_HELIUM 30
#define SATURATION_CHAMBER_VOLUME 480
#define SATURATION_BLOWUP_BENDS 200

/mob/living/human
	// The sea zone this diver lives saturated at (SEA_ZONE_*), or 0.
	var/tmp/saturation_zone = 0

/mob/living/human/persistence_runtime_var(key)
	return key == "saturation_zone" || ..()

/// Returns TRUE when this saturated diver is somewhere that keeps them at depth: in the sea or in a base on the seabed.
/mob/living/human/proc/saturation_held()
	if (sea_storey_under(src))
		return TRUE
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	if (C && C.submerged())
		return TRUE
	return FALSE

/// One life tick of a saturated diver: anywhere that is not at depth decompresses them at once.
/mob/living/human/proc/saturation_tick()
	if (!saturation_zone || stat == DEAD || saturation_held())
		return
	saturation_zone = 0
	bends = min(300, bends + SATURATION_BLOWUP_BENDS)
	to_chat(src, SPAN_DANGER("Agony rips through every joint as the pressure leaves you all at once! You came up out of saturation!"))
	Weaken(5)

// A squeak in the voice breathing heliox or living saturated.
/mob/living/human/speech_gas_verb(verb)
	var/obj/item/pressure_tank/A = back
	if (saturation_zone || (istype(A) && A.gas_mix == DIVE_MIX_HELIOX && dive_breathing_mix()))
		return pick("squeaks", "chirps")
	return ..()

// ---- The saturation chamber ----

/obj/structure/saturation_chamber
	name = "saturation chamber"
	desc = "A steel pressure cylinder with a round door, bunks and a gas manifold. Fitted in a base on the seabed and fed with heliox gases, it presses divers down to the base's depth so they can work the deep or the abyss outside, and brings them home again slowly. Empty helium and oxygen into it from gas cylinders or gasbags, then use it with an empty hand."
	icon = 'icons/obj/gas_works.dmi'
	icon_state = "saturation_chamber"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/saturation_chamber/New()
	..()
	create_reagents(SATURATION_CHAMBER_VOLUME)

/obj/structure/saturation_chamber/examine(mob/user, distance)
	..(user, distance)
	var/zone = depth_zone()
	to_chat(user, SPAN_NOTICE(zone ? "It works at [sea_zone_name(zone)]." : "It is not in a base on the seabed."))
	to_chat(user, SPAN_NOTICE("It holds [round(reagents.get_reagent_amount("helium"))] units of helium and [round(reagents.get_reagent_amount("oxygen"))] units of oxygen."))

/// Returns the sea zone of the base module this chamber stands in, or 0.
/obj/structure/saturation_chamber/proc/depth_zone()
	var/obj/structure/habitat_core/C = habitat_core_of(src)
	return C && C.submerged() ? C.sea_zone : 0

/// Returns how long a decompression from zone takes.
/proc/saturation_decompress_time(zone)
	return zone >= SEA_ZONE_ABYSS ? SATURATION_DECOMPRESS_ABYSS : SATURATION_DECOMPRESS_DEEP

/obj/structure/saturation_chamber/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers/gas_vessel))
		var/obj/item/weapon/reagent_containers/gas_vessel/V = W
		var/id = gas_held(V.reagents)
		if (id != "oxygen" && id != "helium")
			to_chat(user, SPAN_WARNING(id ? "The chamber only takes helium and oxygen." : "\The [V] is empty."))
			return TRUE
		var/moved = gas_move(V.reagents, reagents, id, V.reagents.get_reagent_amount(id))
		to_chat(user, SPAN_NOTICE(moved ? "You let [round(moved)] units of [gas_name(id)] into \the [src]." : "\The [src] is full."))
		return TRUE
	return ..()

/obj/structure/saturation_chamber/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H))
		return ..()
	if (H.saturation_zone)
		decompress(H)
	else
		press_down(H)
	return TRUE

/// Presses diver H down to the chamber's depth. Returns TRUE once saturated.
/obj/structure/saturation_chamber/proc/press_down(mob/living/human/H)
	var/zone = depth_zone()
	if (!zone)
		to_chat(H, SPAN_WARNING("\The [src] only works in a base on the seabed."))
		return FALSE
	if (zone < SEA_ZONE_DEEP)
		to_chat(H, SPAN_WARNING("This base is shallow enough to dive from without saturation."))
		return FALSE
	if (reagents.get_reagent_amount("helium") < SATURATION_PRESS_HELIUM)
		to_chat(H, SPAN_WARNING("\The [src] needs at least [SATURATION_PRESS_HELIUM] units of helium."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] climbs into \the [src] and seals the door."), SPAN_NOTICE("You climb in. The gas hisses in and your ears pop again and again..."))
	var/ok = do_after(H, SATURATION_PRESS_TIME, src)
	if (!ok || QDELETED(src) || reagents.get_reagent_amount("helium") < SATURATION_PRESS_HELIUM)
		return FALSE
	reagents.remove_reagent("helium", SATURATION_PRESS_HELIUM)
	H.saturation_zone = zone
	H.nitrogen_load = 0
	H.helium_load = 0
	to_chat(H, SPAN_NOTICE("You are saturated at [sea_zone_name(zone)]. Any sealed suit holds out there now, but breathe heliox, and come back here to go home."))
	return TRUE

/// Brings diver H slowly back to the surface pressure. Returns TRUE once done.
/obj/structure/saturation_chamber/proc/decompress(mob/living/human/H)
	var/seconds = saturation_decompress_time(H.saturation_zone) / 10
	H.visible_message(SPAN_NOTICE("[H] climbs into \the [src] to decompress."), SPAN_NOTICE("You settle on a bunk. Getting home takes about [round(seconds / 60)] minutes: stay with the chamber."))
	var/ok = do_after(H, saturation_decompress_time(H.saturation_zone), src)
	if (!ok)
		to_chat(H, SPAN_WARNING("You stop the decompression. You are still saturated."))
		return FALSE
	H.saturation_zone = 0
	to_chat(H, SPAN_NOTICE("The chamber reaches surface pressure. You are out of saturation."))
	return TRUE

#undef SATURATION_PRESS_TIME
#undef SATURATION_DECOMPRESS_DEEP
#undef SATURATION_DECOMPRESS_ABYSS
#undef SATURATION_PRESS_HELIUM
#undef SATURATION_CHAMBER_VOLUME
#undef SATURATION_BLOWUP_BENDS
