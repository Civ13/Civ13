// The Green Revolution (gap audit item 8): farm chemistry for the late book
// research lines Soil Science and Crop Breeding.
//
// - Pesticide (benzene, chlorine and ethanol, after DDT): a sprayed crop is
//   protected from the pests the game has, the mice of the mouse nests
//   (code/modules/ecology/mouse_nests.dm), which no longer eat its ripe crop.
//   The protection lasts the crop's life; the next sowing needs spraying again.
// - Herbicide (benzene, chlorine and acetic acid, after 2,4-D): kills the wild
//   growth on a tile - tall grass, flowers, small bushes and bushes, and wild
//   (unsown) crops - and never a sown crop.
// - Synthetic fertilizer (ammonia and nitric acid: ammonium nitrate): spread
//   from a sack it feeds the soil of a 3x3 plot by more than compost does.
// - Pesticide and herbicide jugs treat one tile; the knapsack sprayer holds a
//   jug's worth and sprays a tile and the tiles around it.
// - Crop duster hopper: a store hung under a wing (aircraft_arming.dm). Filled
//   with pesticide or fertilizer, "Spray crops" on the control column treats a
//   swath of crop tiles behind a plane in low flight for a while.
//
// Soil Science gates the fertilizer sack and the herbicide jug; Crop Breeding
// gates the pesticide jug, the sprayer and the hopper.

#define PESTICIDE_DOSE 2 // units per crop tile protected
#define HERBICIDE_DOSE 2 // units per tile cleared
#define SACK_DOSE 10 // units of synthetic fertilizer per 3x3 plot
#define SYNTHETIC_FERTILIZER_VALUE 100 // soil nutrition per tile (compost: 60)
#define CROP_DUST_DOSE 2 // units a hopper spends on each tile
#define CROP_DUST_SYNTHETIC_VALUE 50 // soil nutrition per tile from the air
#define CROP_DUST_SUPERPHOSPHATE_VALUE 40
#define CROP_DUST_PASSES 15 // tiles flown while spraying
#define CROP_DUST_STEP 10 // deciseconds between passes
#define CROP_DUST_SWATH 3
#define CROP_HOPPER_UNITS 120

// ---- reagents ----------------------------------------------------------------

/datum/reagent/toxin/pesticide
	name = "Pesticide"
	id = "pesticide"
	description = "A chlorinated insecticide and rodent poison. Spray it on crops from a jug, a knapsack sprayer or a crop duster."
	taste_description = "bitter chemicals"
	color = "#C8C878"
	strength = 2

/datum/reagent/toxin/herbicide
	name = "Herbicide"
	id = "herbicide"
	description = "A weed killer. Sprayed on a tile it kills the wild grass, bushes and unsown plants there."
	taste_description = "bitter chemicals"
	color = "#6E8C3C"
	strength = 2

/datum/reagent/toxin/fertilizer/synthetic
	name = "Synthetic Fertilizer"
	id = "synthetic_fertilizer"
	description = "Ammonium nitrate: a strong field fertilizer. Spread it from a fertilizer sack or a crop duster."
	reagent_state = SOLID
	color = "#F0F0E8"

/datum/chemical_reaction/pesticide
	name = "Pesticide"
	id = "pesticide"
	result = "pesticide"
	required_reagents = list("benzene" = 1, "chlorine" = 2, "ethanol" = 1)
	result_amount = 2

/datum/chemical_reaction/herbicide
	name = "Herbicide"
	id = "herbicide"
	result = "herbicide"
	required_reagents = list("benzene" = 1, "chlorine" = 1, "ethanoic_acid" = 1)
	result_amount = 2

/datum/chemical_reaction/synthetic_fertilizer
	name = "Synthetic Fertilizer"
	id = "synthetic_fertilizer"
	result = "synthetic_fertilizer"
	required_reagents = list("ammonia" = 1, "nitric_acid" = 1)
	result_amount = 2

// ---- what the chemicals do -------------------------------------------------

/obj/structure/farming/plant
	var/pest_proof = FALSE // sprayed with pesticide: mice leave its crop alone

// A living sown crop takes the spray once. TRUE when it was protected now.
/// Protects the plant with pesticide. Returns TRUE when it was newly treated.
/obj/structure/farming/plant/proc/pesticide_treat()
	if (vstatic || wild || pest_proof || stage > readyStageMax)
		return FALSE
	pest_proof = TRUE
	return TRUE

// Wild growth herbicide kills. Sown crops and medicinal cinchona are spared.
/// Returns TRUE when atom A is a weed or wild plant that herbicide should destroy.
/proc/herbicide_target(atom/movable/A)
	if (istype(A, /obj/structure/farming/plant))
		var/obj/structure/farming/plant/P = A
		return P.wild && !P.vstatic
	if (istype(A, /obj/structure/wild/junglebush/cinchona))
		return FALSE
	return istype(A, /obj/structure/wild/tallgrass) || istype(A, /obj/structure/wild/flowers) || istype(A, /obj/structure/wild/smallbush) || istype(A, /obj/structure/wild/bush) || istype(A, /obj/structure/wild/burnedbush) || istype(A, /obj/structure/wild/junglebush)

// Kills the wild growth on T and returns how many plants died.
/// Destroys herbicide-vulnerable plants on turf T. Returns the number destroyed.
/proc/herbicide_turf(turf/T)
	. = 0
	if (!T)
		return
	for (var/atom/movable/A in storey_contents_at(T, 0))
		if (herbicide_target(A))
			qdel(A)
			.++

// Treats T from the holder R: pesticide on its crops, herbicide on its weeds.
// Returns the units used.
/// Applies pesticide and other farm chemicals from reagents R to turf T. Returns the total dose consumed.
/proc/farm_chemical_treat_turf(turf/T, datum/reagents/R)
	. = 0
	if (!T || !R)
		return
	if (R.has_reagent("pesticide", PESTICIDE_DOSE))
		var/hit = FALSE
		for (var/obj/structure/farming/plant/P in storey_contents_at(T, 0))
			if (P.pesticide_treat())
				hit = TRUE
		if (hit)
			R.remove_reagent("pesticide", PESTICIDE_DOSE)
			. += PESTICIDE_DOSE
	if (R.has_reagent("herbicide", HERBICIDE_DOSE) && herbicide_turf(T))
		R.remove_reagent("herbicide", HERBICIDE_DOSE)
		. += HERBICIDE_DOSE
	. += crop_bordeaux_treat_turf(T, R) // blight cure (crop_genetics.dm)
	. += glyphosate_treat_turf(T, R) // broad-spectrum herbicide (gene_lab.dm)

// Feeds the soil of the 3x3 plot around centre. Returns the tiles fed.
/// Raises soil nutrition on dirt turfs within one tile of centre by value. Returns the number of turfs fed.
/proc/fertilize_plot(turf/centre, value)
	. = 0
	if (!centre)
		return
	for (var/turf/floor/dirt/D in range(1, centre))
		if (D.soil_nutrition >= D.max_soil_nutrition)
			continue
		D.soil_nutrition = min(D.max_soil_nutrition, D.soil_nutrition + value)
		.++

// ---- jugs and the knapsack sprayer -------------------------------------------

/obj/item/weapon/reagent_containers/glass/farm_chemical
	name = "farm chemical can"
	icon = 'icons/obj/farm_machines.dmi'
	icon_state = "pesticide_jug"
	item_state = "beaker"
	volume = 60
	w_class = ITEM_SIZE_NORMAL
	var/spray_reach = 0 // tiles around the target it treats
	var/spray_time = 10

/// Returns TRUE when the container holds a usable farm treatment.
/obj/item/weapon/reagent_containers/glass/farm_chemical/proc/holds_treatment()
	return reagents && (reagents.has_reagent("pesticide", PESTICIDE_DOSE) || reagents.has_reagent("herbicide", HERBICIDE_DOSE) || crop_holds_fungicide(reagents) || holds_glyphosate(reagents))

// Treats the tiles within spray_reach of centre. Returns the units used.
/// Sprays the treatment on all turfs around centre. Returns the number of things treated.
/obj/item/weapon/reagent_containers/glass/farm_chemical/proc/treat_area(turf/centre)
	. = 0
	if (!centre)
		return
	for (var/turf/T in range(spray_reach, centre))
		. += farm_chemical_treat_turf(T, reagents)

/// Sprays turf T for user. Returns TRUE when the action was handled.
/obj/item/weapon/reagent_containers/glass/farm_chemical/proc/try_treat(turf/T, mob/user)
	if (!T || !user || user.a_intent == I_HARM || !holds_treatment())
		return FALSE
	if (!is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [src] before spraying."))
		return TRUE
	if (!do_after(user, spray_time, T) || QDELETED(src))
		return TRUE
	if (!is_open_container())
		to_chat(user, SPAN_WARNING("You stop spraying: \the [src] is closed."))
		return TRUE
	var/used = treat_area(T)
	if (used)
		user.visible_message(SPAN_NOTICE("[user] sprays [T] with \the [src]."), SPAN_NOTICE("You spray [T] with \the [src]. [reagents.total_volume] units left."))
	else
		to_chat(user, SPAN_NOTICE("Nothing there needs spraying: sown crops take pesticide once, and herbicide kills only wild growth."))
	return TRUE

/obj/item/weapon/reagent_containers/glass/farm_chemical/attack_turf(turf/attacked, mob/user, icon_x, icon_y)
	if (try_treat(attacked, user))
		return TRUE
	return ..()

/obj/item/weapon/reagent_containers/glass/farm_chemical/attack_obj(obj/attacked, mob/user, icon_x, icon_y)
	if ((istype(attacked, /obj/structure/farming/plant) || istype(attacked, /obj/structure/wild)) && try_treat(get_turf(attacked), user))
		return TRUE
	return ..()

/obj/item/weapon/reagent_containers/glass/farm_chemical/pesticide
	name = "pesticide jug"
	desc = "A metal can for pesticide. Fill it from the chemistry bench and use it on a sown crop to keep mice off its harvest."
	icon_state = "pesticide_jug"

/obj/item/weapon/reagent_containers/glass/farm_chemical/herbicide
	name = "herbicide jug"
	desc = "A metal can for herbicide. Fill it from the chemistry bench and use it on a tile to kill the wild grass, bushes and unsown plants there."
	icon_state = "herbicide_jug"

/obj/item/weapon/reagent_containers/glass/farm_chemical/sprayer
	name = "knapsack pesticide sprayer"
	desc = "A steel tank with a hand pump and a lance. It holds a jug's worth of pesticide or herbicide and sprays a crop tile and the tiles around it."
	icon_state = "pesticide_sprayer"
	w_class = ITEM_SIZE_LARGE
	spray_reach = 1
	spray_time = 30

// ---- the synthetic fertilizer sack -------------------------------------------

/obj/item/weapon/reagent_containers/glass/fertilizer_sack
	name = "fertilizer sack"
	desc = "A paper sack for synthetic fertilizer. Fill it from the chemistry bench and use it on dirt to feed the plot around it, more than compost does."
	icon = 'icons/obj/farm_machines.dmi'
	icon_state = "fertilizer_sack"
	item_state = "beaker"
	volume = 50
	w_class = ITEM_SIZE_NORMAL

// Spreads one dose over the plot around T. Returns the tiles fed.
/// Spreads one dose of synthetic fertilizer on turf T. Returns the amount applied.
/obj/item/weapon/reagent_containers/glass/fertilizer_sack/proc/spread(turf/T)
	if (!reagents || !reagents.has_reagent("synthetic_fertilizer", SACK_DOSE))
		return 0
	. = fertilize_plot(T, SYNTHETIC_FERTILIZER_VALUE)
	if (.)
		reagents.remove_reagent("synthetic_fertilizer", SACK_DOSE)

/// Lets user spread fertilizer from the sack on turf T. Returns TRUE when the action was handled.
/obj/item/weapon/reagent_containers/glass/fertilizer_sack/proc/try_spread(turf/T, mob/user)
	if (!istype(T, /turf/floor/dirt) || !user || user.a_intent == I_HARM)
		return FALSE
	if (!is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [src] before spreading fertilizer."))
		return TRUE
	if (!reagents.has_reagent("synthetic_fertilizer", SACK_DOSE))
		to_chat(user, SPAN_WARNING("\The [src] needs [SACK_DOSE] units of synthetic fertilizer."))
		return TRUE
	var/coeff = 1
	if (ishuman(user))
		var/mob/living/human/H = user
		coeff = H.getStatCoeff("farming")
	if (!do_after(user, 60 / max(coeff, 0.1), T) || QDELETED(src))
		return TRUE
	if (!is_open_container())
		to_chat(user, SPAN_WARNING("You stop spreading fertilizer: \the [src] is closed."))
		return TRUE
	if (spread(T))
		to_chat(user, SPAN_NOTICE("You spread fertilizer over the plot around [T]."))
		if (ishuman(user))
			var/mob/living/human/H = user
			H.adaptStat("farming", 1)
	else
		to_chat(user, SPAN_NOTICE("The soil here is already as rich as it gets."))
	return TRUE

/obj/item/weapon/reagent_containers/glass/fertilizer_sack/attack_turf(turf/attacked, mob/user, icon_x, icon_y)
	if (try_spread(attacked, user))
		return TRUE
	return ..()

/obj/item/weapon/reagent_containers/glass/fertilizer_sack/attack_obj(obj/attacked, mob/user, icon_x, icon_y)
	if (istype(attacked, /obj/structure/farming/plant) && try_spread(get_turf(attacked), user))
		return TRUE
	return ..()

// ---- the crop duster hopper ------------------------------------------------

/obj/item/crop_duster_hopper
	name = "crop duster hopper"
	desc = "A steel spray hopper to hang under a wing. Fill it with pesticide or fertilizer; in low flight the pilot sprays the crops behind the plane from the control column."
	icon = 'icons/obj/farm_machines.dmi'
	icon_state = "crop_duster_hopper"
	w_class = ITEM_SIZE_HUGE
	weight = 15
	flags = NOBLUDGEON
	var/tmp/spraying = FALSE

/obj/item/crop_duster_hopper/New()
	..()
	create_reagents(CROP_HOPPER_UNITS)

/// Returns the reagent ids a crop duster can spray.
/proc/crop_duster_reagents()
	return list("pesticide", "synthetic_fertilizer", "superphosphate")

/// Returns TRUE when the hopper holds enough of a dusting chemical.
/obj/item/crop_duster_hopper/proc/loaded()
	if (!reagents)
		return FALSE
	for (var/id in crop_duster_reagents())
		if (reagents.has_reagent(id, CROP_DUST_DOSE))
			return TRUE
	return FALSE

/obj/item/crop_duster_hopper/examine(mob/user)
	..()
	to_chat(user, "It holds [reagents ? reagents.total_volume : 0] of [CROP_HOPPER_UNITS] units. It takes pesticide, synthetic fertilizer and superphosphate.")

/obj/item/crop_duster_hopper/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		var/moved = 0
		for (var/id in crop_duster_reagents())
			var/amount = min(W.reagents.get_reagent_amount(id), reagents.get_free_space())
			if (amount <= 0)
				continue
			W.reagents.remove_reagent(id, amount)
			reagents.add_reagent(id, amount)
			moved += amount
		if (!moved)
			to_chat(user, SPAN_WARNING("\The [src] takes only pesticide, synthetic fertilizer or superphosphate, and must have room."))
			return TRUE
		to_chat(user, SPAN_NOTICE("You pour [moved] units into \the [src]. It holds [reagents.total_volume]."))
		return TRUE
	return ..()

// Treats one tile from H: pesticide on its crops, fertilizer on ploughed soil.
// Returns TRUE when it used any of its load.
/// Dusts turf T with the hopper's contents. Returns TRUE when something was treated.
/obj/item/crop_duster_hopper/proc/dust_tile(turf/T)
	. = FALSE
	if (!T || !reagents)
		return
	if (reagents.has_reagent("pesticide", CROP_DUST_DOSE))
		var/hit = FALSE
		for (var/obj/structure/farming/plant/P in storey_contents_at(T, 0))
			if (P.pesticide_treat())
				hit = TRUE
		if (hit)
			reagents.remove_reagent("pesticide", CROP_DUST_DOSE)
			. = TRUE
	if (!istype(T, /turf/floor/dirt/ploughed))
		return
	var/turf/floor/dirt/D = T
	if (D.soil_nutrition >= D.max_soil_nutrition)
		return
	for (var/id in list("synthetic_fertilizer", "superphosphate"))
		if (reagents.has_reagent(id, CROP_DUST_DOSE))
			var/value = id == "synthetic_fertilizer" ? CROP_DUST_SYNTHETIC_VALUE : CROP_DUST_SUPERPHOSPHATE_VALUE
			D.soil_nutrition = min(D.max_soil_nutrition, D.soil_nutrition + value)
			reagents.remove_reagent(id, CROP_DUST_DOSE)
			return TRUE

/// Returns the list of crop duster hoppers mounted on the aircraft.
/obj/structure/vehicleparts/axis/aircraft/proc/crop_hoppers()
	. = list()
	for (var/obj/structure/vehicleparts/frame/car/aircraft/F in frames())
		if (F.is_hardpoint())
			for (var/obj/item/crop_duster_hopper/H in F)
				. += H

// The ground tile just behind the middle of the plane, or null.
/// Returns the ground turf behind the aircraft that crop dusting covers, or null.
/obj/structure/vehicleparts/axis/aircraft/proc/crop_dust_ground()
	var/ground = ground_z()
	var/turf/centre = footprint_centre()
	var/turf/T = (ground && centre) ? locate(centre.x, centre.y, ground) : null
	if (!T)
		return null
	var/turf/behind = get_step(T, turn(dir, 180))
	return behind ? behind : T

// Why the hoppers cannot spray now, or null when they can.
/// Returns the reason the aircraft cannot dust crops now, or null when it can.
/obj/structure/vehicleparts/axis/aircraft/proc/crop_dust_refusal(list/hoppers)
	if (!length(hoppers))
		return "There is no crop duster hopper under her."
	var/any = FALSE
	for (var/obj/item/crop_duster_hopper/H in hoppers)
		if (H.spraying)
			return "The hoppers are already spraying."
		if (H.loaded())
			any = TRUE
	if (!any)
		return "The hoppers are empty: fill them with pesticide or fertilizer."
	if (!airborne())
		return "Spray crops from the air, not the ground."
	if (flight_state != AIRCRAFT_LOW)
		return "Too high to spray: descend to low flight first."
	if (!crop_dust_ground())
		return "There is no ground below to spray."
	return null

// Starts spraying. Null when the hoppers opened, else why not.
/// Starts crop dusting by user. Returns a refusal text, or null when spraying began.
/obj/structure/vehicleparts/axis/aircraft/proc/spray_crops(mob/living/user)
	var/list/hoppers = crop_hoppers()
	var/refusal = crop_dust_refusal(hoppers)
	if (refusal)
		return refusal
	for (var/obj/item/crop_duster_hopper/H in hoppers)
		H.spraying = TRUE
	visible_message(SPAN_NOTICE("A fine mist trails from under \the [src]."))
	if (user)
		to_chat(user, SPAN_NOTICE("Hoppers open. Fly low over the fields; they spray for [CROP_DUST_PASSES * CROP_DUST_STEP / 10] seconds."))
	crop_dust_step(hoppers, list(), 1)
	return null

// One pass: the swath across the heading behind the plane. Returns the tiles treated.
/// Dusts one swath of fields under the aircraft. Returns the number of tiles treated.
/obj/structure/vehicleparts/axis/aircraft/proc/crop_dust_pass(list/hoppers, list/done)
	. = 0
	var/turf/T = crop_dust_ground()
	if (!T)
		return
	for (var/turf/S in farm_swath(T, dir, CROP_DUST_SWATH))
		if (S in done)
			continue
		done += S
		for (var/obj/item/crop_duster_hopper/H in hoppers)
			if (H.dust_tile(S))
				.++
				break

// One pass now and, while she flies low with a load left, the next one on a
// timer; at most CROP_DUST_PASSES passes in all.
/// Runs one step of crop dusting, repeating while the aircraft is low and hoppers have contents.
/obj/structure/vehicleparts/axis/aircraft/proc/crop_dust_step(list/hoppers, list/done, pass)
	if (QDELETED(src))
		return
	var/go_on = airborne() && flight_state == AIRCRAFT_LOW
	if (go_on)
		crop_dust_pass(hoppers, done)
		go_on = FALSE
		for (var/obj/item/crop_duster_hopper/H in hoppers)
			if (!QDELETED(H) && H.loaded())
				go_on = TRUE
	if (go_on && pass < CROP_DUST_PASSES)
		addtimer(CALLBACK(src, PROC_REF(crop_dust_step), hoppers, done, pass + 1), CROP_DUST_STEP)
		return
	for (var/obj/item/crop_duster_hopper/H in hoppers)
		if (!QDELETED(H))
			H.spraying = FALSE
	pilot_message(SPAN_NOTICE("The hoppers close."))

/obj/item/vehicleparts/wheel/modular/aircraft/verb/spray_crops_verb()
	set name = "Spray crops"
	set category = null
	set src in usr
	var/obj/structure/vehicleparts/axis/aircraft/A = flown_aircraft(usr)
	if (!A)
		return
	var/refusal = A.spray_crops(usr)
	if (refusal)
		to_chat(usr, SPAN_WARNING(refusal))

#undef PESTICIDE_DOSE
#undef HERBICIDE_DOSE
#undef SACK_DOSE
#undef SYNTHETIC_FERTILIZER_VALUE
#undef CROP_DUST_DOSE
#undef CROP_DUST_SYNTHETIC_VALUE
#undef CROP_DUST_SUPERPHOSPHATE_VALUE
#undef CROP_DUST_PASSES
#undef CROP_DUST_STEP
#undef CROP_DUST_SWATH
#undef CROP_HOPPER_UNITS
