// Poisons and where they come from (poisons plan, PR 1).
//
// Era-appropriate poisons that players gather or make:
// - Wild poison plants (hemlock, aconite, nightshade, foxglove, death cap,
//   strychnos vine) grow among the wild herb patches. Steeping a picked plant
//   in water, like a tea herb, draws out its poison. Strychnos bark gives
//   curare in water and strychnine in spirits.
// - Castor beans, from a dry-country shrub, give ricin. Preparing it needs
//   Apothecary as well as Herbalism.
// - Snake venom from a dead venomous snake, frog poison wiped from a living
//   or dead poison frog, both into an open vessel.
// - White arsenic from roasting galena (lead ore) over a fire.
// - Sugar of lead from lead and vinegar warmed at a reaction bench.
// - Rat poison from the laboratory at Modern Medicine.
//
// Preparing a poison is for Discord-verified accounts only (the verified soft
// whitelist). Anyone may pick the plants and anyone may be treated.
// Every lethal dose takes minutes, not seconds, and paralysis from curare is
// capped and followed by a spell of resistance, so no dose is an unavoidable
// instant kill.

#define POISON_STEEP_UNITS 5 // poison drawn from one picked plant
#define POISON_SOAK_SPIRITS 10 // spirits a container needs to soak strychnos bark
#define VENOM_MILK_UNITS 5
#define FROG_WIPE_UNITS 2
#define FROG_WIPE_COOLDOWN (10 MINUTES)
#define GALENA_ARSENIC_UNITS 1
#define CURARE_MAX_WEAKEN 60 // life ticks of collapse from one dose, at most
#define CURARE_RESIST (2 MINUTES) // after a collapse ends, curare cannot fell the same person again
#define RICIN_ONSET 150 // life ticks (about two and a half minutes) before ricin starts to harm

/// TRUE when user may prepare a poison; warns them otherwise.
/proc/poison_prep_allowed(mob/user)
	if (!user)
		return FALSE
	if (account_verified(user.ckey))
		return TRUE
	to_chat(user, SPAN_WARNING("Only Discord-verified accounts can prepare poisons. Use the Verify Discord verb to link your account."))
	return FALSE

/// Logs a poison being prepared, for admins.
/proc/poison_prep_log(mob/user, what, atom/where)
	if (!user)
		return
	var/line = "prepared [what][where ? " at [where] ([where.x],[where.y],[where.z])" : ""]"
	user.append_attack_log("\[[time_stamp()]\] <font color='orange'>[line]</font>")
	log_game("POISON: [key_name(user)] [line]")

/////////////////////////////// Poison reagents ///////////////////////////////

// Hemlock: creeping weakness from the legs up, then breathing fails.
/datum/reagent/toxin/hemlock
	name = "Hemlock"
	id = "hemlock"
	description = "The juice of poison hemlock. It numbs and weakens from the legs up until breathing fails."
	taste_description = "mousy bitterness"
	taste_mult = 1
	color = "#A8B878"
	strength = 8
	metabolism = REM * 0.15

/datum/reagent/toxin/hemlock/affect_blood(mob/living/human/M, alien, removed)
	..()
	if (volume >= 6)
		M.adjustOxyLoss(10 * removed)
	if (prob(4))
		to_chat(M, SPAN_WARNING(pick("Your legs feel heavy and numb.", "Your feet tingle and will not answer you.", "Each breath takes more effort.")))

// Aconite (wolfsbane): numbness, then a slow, stumbling heart.
/datum/reagent/toxin/aconite
	name = "Aconite"
	id = "aconite"
	description = "Wolfsbane root juice. It numbs the mouth and skin and slows and unsettles the heart."
	taste_description = "a burning numbness"
	taste_mult = 0.8
	color = "#5C4A7A"
	strength = 14
	metabolism = REM * 0.15

/datum/reagent/toxin/aconite/affect_blood(mob/living/human/M, alien, removed)
	..()
	if (volume >= 2)
		M.add_chemical_effect(CE_PULSE, -1)
	if (volume >= 8 && prob(3))
		to_chat(M, SPAN_DANGER("Your heart stumbles and you sag."))
		M.Weaken(2)
	else if (prob(4))
		to_chat(M, SPAN_WARNING(pick("Your lips and tongue are tingling and numb.", "Your fingers prickle as if full of needles.", "Your heartbeat feels slow and uneven.")))

// Nightshade: delirium, blurred sight and fever. Deadly only in large doses.
/datum/reagent/toxin/nightshade
	name = "Nightshade"
	id = "nightshade"
	description = "The juice of deadly nightshade berries. It brings delirium, blurred sight, a racing heart and fever."
	taste_description = "faint sweetness"
	taste_mult = 0.4
	color = "#3A2440"
	strength = 4
	metabolism = REM * 0.2

/datum/reagent/toxin/nightshade/affect_blood(mob/living/human/M, alien, removed)
	..()
	M.add_chemical_effect(CE_PULSE, 1)
	M.eye_blurry = max(M.eye_blurry, 5)
	if (volume >= 3)
		M.hallucination = max(M.hallucination, 30)
		if (prob(5))
			M.confused = max(M.confused, 5)
	if (M.bodytemperature < 312)
		M.bodytemperature = min(312, M.bodytemperature + 0.5)
	if (prob(4))
		to_chat(M, SPAN_WARNING(pick("Your mouth is bone dry.", "The light hurts your eyes.", "Your skin is hot and flushed.")))

// Foxglove: nausea and a slow heart.
/datum/reagent/toxin/foxglove
	name = "Foxglove"
	id = "foxglove"
	description = "Foxglove leaf juice. It brings nausea and slows the heart; it was later refined into heart medicine."
	taste_description = "harsh bitterness"
	taste_mult = 1.2
	color = "#B06AA0"
	strength = 6
	metabolism = REM * 0.15

/datum/reagent/toxin/foxglove/affect_blood(mob/living/human/M, alien, removed)
	..()
	M.add_chemical_effect(CE_PULSE, -1)
	if (volume >= 3)
		M.adjustOxyLoss(4 * removed)
		if (prob(3))
			M.vomit()
	if (prob(4))
		to_chat(M, SPAN_WARNING(pick("Your stomach churns.", "Halos of yellow light ring everything you look at.", "Your heart thuds slowly.")))

// Curare: harmless swallowed. In the blood it fells the victim for a while,
// and breathing weakens while they lie paralysed.
/datum/reagent/toxin/curare
	name = "Curare"
	id = "curare"
	description = "A dark paste boiled from strychnos vine bark. In a wound it paralyses for a while; swallowed it does nothing."
	taste_description = "bitterness"
	taste_mult = 1
	color = "#3A2A1A"
	strength = 0
	metabolism = REM * 0.25

/datum/reagent/toxin/curare/affect_ingest(mob/living/human/M, alien, removed)
	return

/datum/reagent/toxin/curare/affect_blood(mob/living/human/M, alien, removed)
	if (!ishuman(M))
		return
	if (M.weakened > 0 && M.curare_weaken_until > world.time)
		M.adjustOxyLoss(6 * removed)
		return
	if (volume < 1 || world.time < M.curare_resist_until)
		return
	var/ticks = clamp(round(volume * 6), 6, CURARE_MAX_WEAKEN)
	M.Weaken(ticks)
	M.curare_weaken_until = world.time + ticks * 10
	M.curare_resist_until = M.curare_weaken_until + CURARE_RESIST
	to_chat(M, SPAN_DANGER("Your limbs go slack and you fall. You can barely draw breath."))
	M.visible_message(SPAN_WARNING("[M] goes limp and collapses."), null)

/mob/living/human
	var/tmp/curare_weaken_until = 0
	var/tmp/curare_resist_until = 0

// Snake venom: harmless swallowed. In the blood it swells, hurts and poisons.
/datum/reagent/toxin/snake_venom
	name = "Snake venom"
	id = "snake_venom"
	description = "Venom milked from a snake. In a wound it brings swelling, pain and poisoning; swallowed it does little."
	taste_description = "salt"
	taste_mult = 0.6
	color = "#E8E0A0"
	strength = 8
	metabolism = REM * 0.15

/datum/reagent/toxin/snake_venom/affect_ingest(mob/living/human/M, alien, removed)
	return

/datum/reagent/toxin/snake_venom/affect_blood(mob/living/human/M, alien, removed)
	..()
	M.adjustHalLoss(10 * removed)
	if (volume >= 5)
		M.adjustBruteLoss(2 * removed)
	if (prob(4))
		to_chat(M, SPAN_WARNING(pick("The flesh around the wound is swollen and burning.", "A deep ache spreads from the wound.", "You feel faint and sweaty.")))

// Sugar of lead: sweet, slow, and it builds up.
/datum/reagent/toxin/lead_acetate
	name = "Sugar of lead"
	id = "lead_acetate"
	description = "Lead dissolved in vinegar: a sweet salt once used to sweeten sour wine. It poisons slowly and builds up."
	taste_description = "sweetness"
	taste_mult = 0.5
	reagent_state = SOLID
	color = "#F0F0F0"
	strength = 6
	metabolism = REM * 0.05

/datum/reagent/toxin/lead_acetate/affect_blood(mob/living/human/M, alien, removed)
	..()
	if (prob(1))
		to_chat(M, SPAN_WARNING(pick("A dull cramp grips your belly.", "You taste metal.", "Your head aches.")))

// Strychnine: convulsions.
/datum/reagent/toxin/strychnine
	name = "Strychnine"
	id = "strychnine"
	description = "A fiercely bitter alkaloid from strychnos seeds and bark. It brings violent convulsions."
	taste_description = "intense bitterness"
	taste_mult = 2
	reagent_state = SOLID
	color = "#F8F8F0"
	strength = 6
	metabolism = REM * 0.15

/datum/reagent/toxin/strychnine/affect_blood(mob/living/human/M, alien, removed)
	..()
	if (poison_sedated(M)) // poison_treatment.dm: a sedative holds the spasms back
		M.adjustToxLoss(-strength * removed / 2)
		return
	if (volume >= 2 && prob(6))
		to_chat(M, SPAN_DANGER("Your whole body jerks into a rigid spasm!"))
		M.visible_message(SPAN_WARNING("[M] convulses, back arched and jaw clenched."), null)
		M.Weaken(3)
		M.make_jittery(50)
		M.adjustOxyLoss(2)
	else if (prob(4))
		to_chat(M, SPAN_WARNING(pick("Every muscle feels wound tight.", "The smallest noise makes you flinch.", "Your jaw aches and stiffens.")))

// Rat poison: almost tasteless, and the blood slowly stops clotting.
/datum/reagent/toxin/rat_poison
	name = "Rat poison"
	id = "rat_poison"
	description = "An almost tasteless powder that stops blood clotting, made to kill rats over several days."
	taste_description = "nothing much"
	taste_mult = 0.1
	reagent_state = SOLID
	color = "#5A8A5A"
	strength = 2
	metabolism = REM * 0.05

/datum/reagent/toxin/rat_poison/affect_blood(mob/living/human/M, alien, removed)
	..()
	if (prob(3))
		M.adjustBruteLoss(1)
		to_chat(M, SPAN_WARNING(pick("A dark bruise has come up where nothing struck you.", "Your gums are bleeding.")))

// Ricin: nothing at first, then fever, vomiting and failing organs. There is no
// antidote; charcoal soon after swallowing it and supportive care are all.
/datum/reagent/toxin/ricin
	name = "Ricin"
	id = "ricin"
	description = "A slow, deadly poison from castor beans. Nothing is felt for a while, then fever, vomiting and failing organs."
	taste_description = "nothing much"
	taste_mult = 0.2
	reagent_state = SOLID
	color = "#EEE8DC"
	strength = 0
	metabolism = REM * 0.1
	var/tmp/onset_ticks = 0

/datum/reagent/toxin/ricin/affect_blood(mob/living/human/M, alien, removed)
	onset_ticks++
	if (onset_ticks < RICIN_ONSET)
		return
	M.adjustToxLoss(24 * removed * M.poison_tolerance(id, removed, name))
	if (M.bodytemperature < 312)
		M.bodytemperature = min(312, M.bodytemperature + 0.4)
	if (prob(3))
		M.vomit()
	else if (prob(4))
		to_chat(M, SPAN_WARNING(pick("You are burning with fever.", "Your whole body aches and you feel terribly weak.", "Your stomach heaves.")))

/////////////////////////////// Reactions ///////////////////////////////

/datum/chemical_reaction/lead_acetate
	name = "Sugar of lead (lead, vinegar)"
	id = "lead_acetate"
	result = "lead_acetate"
	required_reagents = list("lead" = 1, "vinegar" = 2)
	result_amount = 2
	required_node = "apothecary"

/datum/chemical_reaction/lead_acetate/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder, TRUE)

/datum/chemical_reaction/rat_poison
	name = "Rat poison (benzene, sugar, lye)"
	id = "rat_poison"
	result = "rat_poison"
	required_reagents = list("benzene" = 1, "sugar" = 1, "sodium_hydroxide" = 1)
	result_amount = 2
	required_node = "modern_medicine"

/datum/chemical_reaction/rat_poison/can_happen(datum/reagents/holder)
	return ..() && controlled_reaction_site(holder, TRUE)

/////////////////////////////// Poison plants ///////////////////////////////

/obj/structure/wild/flowers/wild_herb/poison
	icon = 'icons/farming/poison_plants.dmi'
	seed_weight = 1

/obj/structure/wild/flowers/wild_herb/poison/hemlock
	name = "hemlock"
	desc = "A tall plant with purple-blotched hollow stems, lacy leaves and flat white flower heads. It smells of mice."
	icon_state = "hemlock"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/hemlock
	use_hint = "Hemlock is deadly poisonous."

/obj/structure/wild/flowers/wild_herb/poison/aconite
	name = "wolfsbane"
	desc = "Tall spikes of hooded violet flowers over dark, deeply cut leaves. Every part of it is poisonous, the root most of all."
	icon_state = "aconite"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/aconite
	use_hint = "Wolfsbane is deadly poisonous."

/obj/structure/wild/flowers/wild_herb/poison/nightshade
	name = "deadly nightshade"
	desc = "A bushy plant with dull purple bells and glossy black berries."
	icon_state = "nightshade"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/nightshade
	use_hint = "Nightshade berries are poisonous."

/obj/structure/wild/flowers/wild_herb/poison/foxglove
	name = "foxglove"
	desc = "A tall spike of spotted pink bell flowers over a rosette of soft leaves."
	icon_state = "foxglove"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/foxglove
	use_hint = "Foxglove is poisonous."

/obj/structure/wild/flowers/wild_herb/poison/death_cap
	name = "death cap"
	desc = "A cluster of pale greenish mushrooms with white gills, a skirt on the stem and a cup at the base."
	icon_state = "death_cap"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/death_cap
	use_hint = "Death caps are deadly poisonous, and the poisoning shows only hours later."

/obj/structure/wild/flowers/wild_herb/poison/strychnos
	name = "strychnos vine"
	desc = "A woody jungle vine with glossy leaves and hard orange fruits."
	icon_state = "strychnos"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/strychnos
	use_hint = "Strychnos bark is poisonous."

/obj/structure/wild/flowers/wild_herb/poison/castor
	name = "castor oil plant"
	desc = "A tall shrub with large, glossy, star-shaped leaves on reddish stems, and clusters of spiny red seed pods."
	icon_state = "castor"
	sprig_type = /obj/item/stack/medical/wild_herb/poison/castor
	use_hint = "Castor beans are deadly poisonous."

/obj/item/stack/medical/wild_herb/poison
	icon = 'icons/farming/poison_plants.dmi'
	steep_amount = POISON_STEEP_UNITS
	steep_message = "You keep your hands well away from your mouth."

/obj/item/stack/medical/wild_herb/poison/steep(obj/vessel, mob/user)
	if (!ishuman(user) || !crafting_node_allowed_or_warn(user, "herbalism"))
		return FALSE
	if (!poison_prep_allowed(user))
		return FALSE
	. = ..()
	if (.)
		vessel.note_food_toxin("[steep_reagent] steeped by hand")
		poison_prep_log(user, "[steep_amount] units of [steep_reagent] from [singular_name]", vessel)

/obj/item/stack/medical/wild_herb/poison/hemlock
	name = "hemlock"
	singular_name = "hemlock stem"
	desc = "A cut stem of poison hemlock. Steeped in water it gives a deadly juice."
	icon_state = "hemlock_sprig"
	steep_reagent = "hemlock"

/obj/item/stack/medical/wild_herb/poison/aconite
	name = "wolfsbane root"
	singular_name = "wolfsbane root"
	desc = "The dark root of wolfsbane. Steeped in water it gives a deadly juice."
	icon_state = "aconite_sprig"
	steep_reagent = "aconite"

/obj/item/stack/medical/wild_herb/poison/nightshade
	name = "nightshade berries"
	singular_name = "nightshade twig"
	desc = "A twig of glossy black nightshade berries. Steeped in water they give a poisonous juice."
	icon_state = "nightshade_sprig"
	steep_reagent = "nightshade"

/obj/item/stack/medical/wild_herb/poison/foxglove
	name = "foxglove"
	singular_name = "foxglove spike"
	desc = "A cut spike of foxglove flowers and leaves. Steeped in water it gives a poisonous juice."
	icon_state = "foxglove_sprig"
	steep_reagent = "foxglove"

/obj/item/stack/medical/wild_herb/poison/death_cap
	name = "death caps"
	singular_name = "death cap"
	desc = "A pale, deadly mushroom. Steeped in water it gives a poison that strikes hours later."
	icon_state = "death_cap_sprig"
	steep_reagent = "amatoxin"

/obj/item/stack/medical/wild_herb/poison/strychnos
	name = "strychnos bark"
	singular_name = "strip of strychnos bark"
	desc = "Reddish vine bark. Boiled down in water it gives curare; soaked in spirits it gives strychnine."
	icon_state = "strychnos_sprig"
	steep_reagent = "curare"

/obj/item/stack/medical/wild_herb/poison/castor
	name = "castor beans"
	singular_name = "castor bean"
	desc = "Glossy, mottled beans from the castor oil plant. Deadly poisonous to eat; prepared like the other poison plants, with Apothecary, they give ricin. Ground in a dry mortar they give castor oil, a lubricant for machines and engines."
	icon_state = "castor_sprig"
	steep_reagent = "ricin"

/obj/item/stack/medical/wild_herb/poison/castor/steep(obj/vessel, mob/user)
	if (!ishuman(user) || !crafting_node_allowed_or_warn(user, "apothecary"))
		return FALSE
	return ..()

// Strychnos bark soaked in spirits (ethanol) gives strychnine instead of curare.
/obj/item/stack/medical/wild_herb/poison/strychnos/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (isobj(A) && A.reagents && A.is_open_container() && !A.reagents.has_reagent("water") && A.reagents.has_reagent("ethanol"))
		steep_strychnine(A, user)
		return TRUE
	return ..()

/obj/item/stack/medical/wild_herb/poison/strychnos/proc/steep_strychnine(obj/vessel, mob/user)
	if (!ishuman(user) || !crafting_node_allowed_or_warn(user, "apothecary") || !poison_prep_allowed(user))
		return FALSE
	if (QDELETED(src) || amount < 1 || !(vessel.loc == user || (isturf(vessel.loc) && user.Adjacent(vessel))))
		return FALSE
	if (!vessel.reagents.has_reagent("ethanol", POISON_SOAK_SPIRITS))
		to_chat(user, SPAN_WARNING("Soak \the [singular_name] in an open container holding at least [POISON_SOAK_SPIRITS] units of spirits."))
		return FALSE
	vessel.reagents.remove_reagent("ethanol", POISON_STEEP_UNITS)
	vessel.reagents.add_reagent("strychnine", POISON_STEEP_UNITS)
	vessel.note_food_toxin("strychnine soaked out by hand")
	use(1)
	to_chat(user, SPAN_NOTICE("You soak \a [singular_name] in \the [vessel]. The spirits turn a bitter yellow."))
	poison_prep_log(user, "[POISON_STEEP_UNITS] units of strychnine from strychnos bark", vessel)
	return TRUE

/////////////////////////////// Venom and frog poison ///////////////////////////////

/// TRUE when this snake carries venom that can be milked.
/mob/living/simple_animal/hostile/poison/snake/proc/venomous()
	return TRUE

/mob/living/simple_animal/hostile/poison/snake/constrictor/venomous()
	return FALSE

/mob/living/simple_animal/hostile/poison/snake/var/venom_milked = FALSE

/mob/living/simple_animal/hostile/poison/snake/attackby(obj/item/O, mob/user)
	if (snake_hook_click(O, user)) // venom_keeping.dm: a snake hook lifts a live snake
		return TRUE
	if (istype(O, /obj/item/weapon/reagent_containers) && O.is_open_container() && user.a_intent == I_HELP && venomous())
		milk_venom(O, user)
		return TRUE
	return ..()

/// Draws the venom of a dead venomous snake into the open vessel V for user.
/mob/living/simple_animal/hostile/poison/snake/proc/milk_venom(obj/item/weapon/reagent_containers/V, mob/user)
	if (stat != DEAD)
		to_chat(user, SPAN_WARNING("Not while it is alive and biting. Kill it first."))
		return FALSE
	if (venom_milked)
		to_chat(user, SPAN_WARNING("The venom glands of \the [src] are already spent."))
		return FALSE
	if (!poison_prep_allowed(user))
		return FALSE
	if (V.reagents.get_free_space() < VENOM_MILK_UNITS)
		to_chat(user, SPAN_WARNING("\The [V] is too full."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] presses the fangs of \the [src] against the rim of \the [V]."), SPAN_NOTICE("You press the fangs of \the [src] against the rim of \the [V] and squeeze the venom glands."))
	if (!do_after(user, 40, src) || venom_milked || QDELETED(V) || V.reagents.get_free_space() < VENOM_MILK_UNITS)
		return FALSE
	venom_milked = TRUE
	V.reagents.add_reagent("snake_venom", VENOM_MILK_UNITS)
	V.note_food_toxin("snake venom")
	to_chat(user, SPAN_NOTICE("A few drops of pale venom run into \the [V]."))
	poison_prep_log(user, "[VENOM_MILK_UNITS] units of snake venom", V)
	return TRUE

/mob/living/simple_animal/frog/poisonous
	var/tmp/next_wipe = 0

/mob/living/simple_animal/frog/poisonous/attackby(obj/item/O, mob/user)
	if (istype(O, /obj/item/weapon/reagent_containers) && O.is_open_container() && user.a_intent == I_HELP)
		wipe_poison(O, user)
		return TRUE
	return ..()

/// Wipes the poison from this frog's skin into the open vessel V for user.
/mob/living/simple_animal/frog/poisonous/proc/wipe_poison(obj/item/weapon/reagent_containers/V, mob/user)
	if (world.time < next_wipe)
		to_chat(user, SPAN_WARNING("The skin of \the [src] is dry. Its poison has not come back yet."))
		return FALSE
	if (!poison_prep_allowed(user))
		return FALSE
	if (V.reagents.get_free_space() < FROG_WIPE_UNITS)
		to_chat(user, SPAN_WARNING("\The [V] is too full."))
		return FALSE
	if (!do_after(user, 30, src) || world.time < next_wipe || QDELETED(V) || V.reagents.get_free_space() < FROG_WIPE_UNITS)
		return FALSE
	next_wipe = world.time + FROG_WIPE_COOLDOWN
	V.reagents.add_reagent("batrachotoxin", FROG_WIPE_UNITS)
	V.note_food_toxin("poison frog skin")
	to_chat(user, SPAN_NOTICE("You wipe the slick skin of \the [src] over the rim of \the [V]."))
	poison_prep_log(user, "[FROG_WIPE_UNITS] units of frog poison", V)
	return TRUE

/////////////////////////////// White arsenic ///////////////////////////////

// Galena used on a lit fire, furnace or brazier with an open vessel in the
// other hand: the white arsenic in the ore sublimes and is caught as soot.
/obj/item/stack/ore/lead/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (istype(A, /obj/structure) && isflamesource(A) && ishuman(user))
		roast_galena(A, user)
		return TRUE
	return ..()

/// Roasts one lump of galena over fire for H, catching white arsenic in the open vessel in their other hand.
/obj/item/stack/ore/lead/proc/roast_galena(obj/structure/fire, mob/living/human/H)
	if (!crafting_node_allowed_or_warn(H, "apothecary"))
		return FALSE
	var/obj/item/weapon/reagent_containers/V = H.get_inactive_hand()
	if (!istype(V) || !V.is_open_container() || !V.reagents)
		to_chat(H, SPAN_WARNING("Hold an open vessel in your other hand to catch the white soot that rises from the ore."))
		return FALSE
	if (!poison_prep_allowed(H))
		return FALSE
	if (V.reagents.get_free_space() < GALENA_ARSENIC_UNITS)
		to_chat(H, SPAN_WARNING("\The [V] is too full."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] roasts a lump of galena over \the [fire], holding \the [V] in the smoke."), SPAN_NOTICE("You roast a lump of galena over \the [fire]. The smoke smells of garlic."))
	if (!do_after(H, 60, fire) || QDELETED(src) || amount < 1 || V.loc != H || !isflamesource(fire))
		return FALSE
	if (V.reagents.get_free_space() < GALENA_ARSENIC_UNITS)
		return FALSE
	use(1)
	V.reagents.add_reagent("arsenic", GALENA_ARSENIC_UNITS)
	V.note_food_toxin("white arsenic")
	to_chat(H, SPAN_NOTICE("A white soot settles in \the [V]."))
	pollution_emit(fire, 1, 1)
	poison_prep_log(H, "[GALENA_ARSENIC_UNITS] units of white arsenic", V)
	return TRUE

#undef POISON_STEEP_UNITS
#undef POISON_SOAK_SPIRITS
#undef VENOM_MILK_UNITS
#undef FROG_WIPE_UNITS
#undef FROG_WIPE_COOLDOWN
#undef GALENA_ARSENIC_UNITS
#undef CURARE_MAX_WEAKEN
#undef CURARE_RESIST
#undef RICIN_ONSET
