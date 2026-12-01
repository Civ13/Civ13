// Modern dentistry (docs/dentistry.md, "Modern dentistry"): local anaesthetic,
// root canals, crowns, orthodontic braces and fluoride toothpaste. Builds on
// the head's dental state in dentistry.dm, which calls the hooks below.
//
// Everything saved is a plain number on the head organ:
// - crowned_teeth: filled teeth capped with a crown (a share of filled_teeth)
// - fluoride_minutes: minutes of fluoride guard left from pasted brushing
// - braces_on / braces_minutes: braces fitted and the minutes they still need
// - straight_teeth: braces worn their full course
// Numbness is never saved: it is read from the anaesthetic in the blood.

#define DENTAL_FLUORIDE_GUARD 720 // played minutes one pasted brushing protects
#define DENTAL_BRACES_COURSE 240 // played minutes braces must stay on
#define DENTAL_NUMB_UNITS 1 // anaesthetic in the blood that numbs the mouth
#define DENTAL_MODERN_REFUSED -1 // SURGERY_FAILURE: refused with a message
#define DENTAL_CHEW_FULL_MODERN 16 // natural teeth braces need, and a full smile

/obj/item/organ/external/head
	var/crowned_teeth = 0
	var/fluoride_minutes = 0
	var/braces_on = FALSE
	var/braces_minutes = 0
	var/straight_teeth = FALSE

/// Resets the head's modern dental work such as crowns and braces.
/obj/item/organ/external/head/proc/reset_modern_dental_state()
	crowned_teeth = 0
	fluoride_minutes = 0
	braces_on = FALSE
	braces_minutes = 0
	straight_teeth = FALSE

/// Keeps the modern dental counts within valid limits.
/obj/item/organ/external/head/proc/clamp_modern_dental_state()
	crowned_teeth = Clamp(crowned_teeth, 0, filled_teeth)
	fluoride_minutes = max(0, fluoride_minutes)
	braces_minutes = max(0, braces_minutes)
	if (!braces_on)
		braces_minutes = 0

// Fluoride hardens the enamel: while it lasts a sound tooth rots half as often.
/// Returns the chance of tooth decay, halved while fluoride is active.
/obj/item/organ/external/head/proc/dental_rot_chance(base)
	return fluoride_minutes > 0 ? base / 2 : base

// Brackets and wire trap food, so plaque builds half again as fast.
/// Returns the plaque multiplier, higher while braces are on.
/obj/item/organ/external/head/proc/dental_plaque_factor()
	return braces_on ? 1.5 : 1

// Procaine (Novocaine) or, before it, cocaine in the blood numbs the mouth.
/// Returns TRUE when the human has enough numbing reagent in their system to feel no dental pain.
/mob/living/human/proc/dental_numb()
	if (!reagents)
		return FALSE
	return reagents.get_reagent_amount("procaine") >= DENTAL_NUMB_UNITS || reagents.get_reagent_amount("cocaine") >= DENTAL_NUMB_UNITS

// Once a minute from handle_teeth: fluoride wears off, braces do their work.
/// Periodic update of fluoride and braces timers on head H, straightening teeth once the braces have done their work.
/mob/living/human/proc/handle_modern_teeth(obj/item/organ/external/head/H)
	if (H.fluoride_minutes > 0)
		H.fluoride_minutes--
	if (!H.braces_on || H.braces_minutes <= 0)
		return
	H.braces_minutes--
	if (H.braces_minutes <= 0)
		H.straight_teeth = TRUE
		to_chat(src, SPAN_NOTICE("Your teeth have settled straight under the braces. A dentist can take them off now."))
	else if (prob(2))
		to_chat(src, SPAN_NOTICE("Your braces ache dully as they pull your teeth into line."))

/// Returns examine text for braces, a straight smile and crowned teeth on head O for gender T.
/mob/living/human/proc/modern_dental_examine_text(datum/gender/T, obj/item/organ/external/head/O)
	. = ""
	if (O.braces_on)
		. += "[T.He] [T.has] metal braces on [T.his] teeth.\n"
	else if (O.straight_teeth && O.get_teeth() >= DENTAL_CHEW_FULL_MODERN)
		. += "[T.He] [T.has] an even, straight smile.\n"
	if (O.crowned_teeth)
		. += "[O.crowned_teeth == 1 ? "A crowned tooth shows" : "Crowned teeth show"] in [T.his] smile.\n"


////////////////////////////////////////////////////////////////////////
// Procaine: the local anaesthetic
////////////////////////////////////////////////////////////////////////

/datum/reagent/procaine
	name = "Procaine"
	id = "procaine"
	description = "A local anaesthetic. Injected before dental work, it numbs the mouth."
	taste_description = "numbness"
	reagent_state = LIQUID
	color = "#e8f1f4"
	metabolism = REM * 0.2
	overdose = 30

/datum/reagent/procaine/affect_blood(var/mob/living/human/M, var/alien, var/removed)
	M.add_chemical_effect(CE_PAINKILLER, 20)

/datum/reagent/procaine/overdose(var/mob/living/human/M, var/alien)
	..()
	M.make_dizzy(4)
	if (prob(5))
		M.make_jittery(5)

// A heated laboratory recipe for a reaction bench or a reaction vessel.
/datum/chemical_reaction/procaine
	name = "Procaine (local anaesthetic)"
	id = "procaine"
	result = "procaine"
	required_reagents = list("benzene" = 1, "nitric_acid" = 1, "diethylamine" = 1)
	result_amount = 3

/datum/chemical_reaction/procaine/can_happen(datum/reagents/holder)
	if (!..())
		return FALSE
	return controlled_reaction_site(holder, TRUE)

/obj/item/weapon/reagent_containers/glass/bottle/procaine
	name = "procaine bottle"
	desc = "A small bottle of local anaesthetic for dental work."

/obj/item/weapon/reagent_containers/glass/bottle/procaine/New()
	..()
	reagents.add_reagent("procaine", 30)

////////////////////////////////////////////////////////////////////////
// Tools and parts
////////////////////////////////////////////////////////////////////////

/obj/item/weapon/surgery/endodontic_files
	name = "root canal files"
	desc = "A set of fine steel files for clearing the infected pulp out of a tooth's root, so the tooth can be saved instead of drawn."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "endo_files"
	attack_verb = list("poked")

/obj/item/dental_crown
	name = "gold crown"
	desc = "A cap of gold shaped like the top of a tooth. A dentist sets it over a cleaned-out tooth in place of a filling."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "crown_gold"
	w_class = ITEM_SIZE_TINY
	var/node_id = "anesthetic_surgery"

/obj/item/dental_crown/porcelain
	name = "porcelain crown"
	desc = "A glossy porcelain cap shaped like the top of a tooth, matched to the teeth around it."
	icon_state = "crown_porcelain"
	node_id = "modern_medicine"

/obj/item/weapon/clay/porcelain_crown
	name = "unfired porcelain crown"
	desc = "Fine clay shaped into the cap of a tooth. Fire it in a kiln."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "crown_porcelain_unfired"
	result = /obj/item/dental_crown/porcelain

/obj/item/dental_braces
	name = "braces"
	desc = "Steel brackets on a curved archwire. Worn for a few hours of life they pull crooked teeth into line."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "braces"
	w_class = ITEM_SIZE_TINY

/obj/item/weapon/toothpaste
	name = "fluoride toothpaste"
	desc = "A tube of fluoride toothpaste. Squeeze some onto a toothbrush: brushing with it guards the teeth against decay for half a day."
	icon = 'icons/obj/dentistry.dmi'
	icon_state = "toothpaste"
	w_class = ITEM_SIZE_TINY
	var/uses = 10

/obj/item/weapon/toothpaste/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Enough left for [uses] brushing[uses == 1 ? "" : "s"]."))

/obj/item/weapon/tooth_cleaner/toothbrush
	var/pasted = FALSE

/obj/item/weapon/tooth_cleaner/toothbrush/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/toothpaste))
		return ..()
	var/obj/item/weapon/toothpaste/P = W
	if (pasted)
		to_chat(user, SPAN_NOTICE("\The [src] already has toothpaste on it."))
		return TRUE
	if (P.uses <= 0)
		to_chat(user, SPAN_WARNING("\The [P] is empty."))
		return TRUE
	P.uses--
	pasted = TRUE
	to_chat(user, SPAN_NOTICE("You squeeze a line of toothpaste onto \the [src]."))
	if (P.uses <= 0)
		to_chat(user, SPAN_NOTICE("\The [P] is squeezed flat. You throw it away."))
		user.drop_from_inventory(P)
		qdel(P)
	return TRUE

/obj/item/weapon/tooth_cleaner/toothbrush/examine(mob/user)
	..()
	if (pasted)
		to_chat(user, SPAN_NOTICE("It has toothpaste on it."))

/obj/item/weapon/tooth_cleaner/toothbrush/after_cleaning(mob/living/human/user, obj/item/organ/external/head/H)
	if (!pasted)
		return
	pasted = FALSE
	H.fluoride_minutes = DENTAL_FLUORIDE_GUARD
	to_chat(user, SPAN_NOTICE("The fluoride leaves your teeth feeling smooth and hard."))

////////////////////////////////////////////////////////////////////////
// Surgery steps on the mouth
////////////////////////////////////////////////////////////////////////

// Root canal: clears the infected pulp of an abscessed tooth and leaves it
// cleaned out, ready for a filling or crown, instead of drawing it.
/datum/surgery_step/dental/root_canal
	allowed_tools = alist(
		1 = list("/obj/item/weapon/surgery/endodontic_files", 100),
	)
	min_duration = 80
	max_duration = 110

/datum/surgery_step/dental/root_canal/can_use(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	if (!..())
		return FALSE
	var/obj/item/organ/external/head/H = target.dental_head()
	if (H.decayed_teeth - H.prepared_teeth <= 0)
		return FALSE
	if (!H.abscess)
		to_chat(user, SPAN_WARNING("None of the bad teeth is abscessed. Scrape the cavity and fill it instead."))
		return DENTAL_MODERN_REFUSED
	if (!known_or_warn(user, "modern_medicine"))
		return DENTAL_MODERN_REFUSED
	return TRUE

/datum/surgery_step/dental/root_canal/begin_step(mob/user, mob/living/human/target, target_zone, obj/item/tool)
	user.visible_message("[user] opens up one of [target]'s abscessed teeth and starts working \the [tool] down into its roots.", \
		"You open the abscessed tooth and start filing out the infected pulp.")
	target.dental_pain("Fire runs down the root of your tooth into your jaw!", 80)
	..()

/datum/surgery_step/dental/root_canal/end_step(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	var/obj/item/organ/external/head/H = target.dental_head()
	if (!H || !H.abscess || H.decayed_teeth - H.prepared_teeth <= 0)
		return
	H.abscess = FALSE
	H.caries_minutes = 0
	H.prepared_teeth++
	user.visible_message(SPAN_NOTICE("[user] clears the infection out of [target]'s tooth. It is ready for a filling or a crown."), \
		SPAN_NOTICE("The roots are clean. Fill or crown the tooth to finish."))
	if (!target.dental_numb())
		target.adjust_mood(-2, "a root canal without anaesthetic")

/datum/surgery_step/dental/root_canal/fail_step(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	user.visible_message(SPAN_WARNING("[user]'s file snags deep in the root of [target]'s tooth!"), \
		SPAN_WARNING("The file snags in the root!"))
	target.dental_pain("A white-hot stab goes through your tooth!", 70, TRUE)
	var/obj/item/organ/external/head/H = target.dental_head()
	if (H)
		H.take_damage(3, 0)

// Crowning a cleaned-out tooth: a gold or porcelain cap in place of a filling.
/datum/surgery_step/dental/fit_crown
	allowed_tools = alist(
		1 = list("/obj/item/dental_crown", 100),
	)
	min_duration = 50
	max_duration = 70
	can_infect = FALSE

/datum/surgery_step/dental/fit_crown/can_use(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	if (!..())
		return FALSE
	var/obj/item/organ/external/head/H = target.dental_head()
	var/obj/item/dental_crown/C = tool
	if (!istype(C))
		return FALSE
	if (H.prepared_teeth <= 0)
		to_chat(user, SPAN_WARNING("Clean out a bad tooth first (a dental pick, a drill or a root canal), then set the crown over it."))
		return DENTAL_MODERN_REFUSED
	if (!known_or_warn(user, C.node_id))
		return DENTAL_MODERN_REFUSED
	return TRUE

/datum/surgery_step/dental/fit_crown/begin_step(mob/user, mob/living/human/target, target_zone, obj/item/tool)
	user.visible_message("[user] starts cementing \the [tool] over one of [target]'s teeth.", \
		"You start cementing \the [tool] over the cleaned-out tooth.")
	..()

/datum/surgery_step/dental/fit_crown/end_step(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	var/obj/item/organ/external/head/H = target.dental_head()
	var/obj/item/dental_crown/C = tool
	if (!H || H.prepared_teeth <= 0 || !istype(C))
		return
	H.prepared_teeth--
	H.decayed_teeth--
	H.filled_teeth++
	H.crowned_teeth++
	H.clamp_dental_state()
	user.drop_from_inventory(C)
	qdel(C)
	user.visible_message(SPAN_NOTICE("[user] sets a crown over [target]'s tooth."), \
		SPAN_NOTICE("The crown seats firmly. The tooth is sound again."))

// Fitting braces: they need a mouthful of natural teeth to pull on.
/datum/surgery_step/dental/fit_braces
	allowed_tools = alist(
		1 = list("/obj/item/dental_braces", 100),
	)
	min_duration = 60
	max_duration = 80
	can_infect = FALSE

/datum/surgery_step/dental/fit_braces/can_use(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	if (!..())
		return FALSE
	var/obj/item/organ/external/head/H = target.dental_head()
	if (H.braces_on)
		to_chat(user, SPAN_WARNING("[target == user ? "You already have" : "[target] already has"] braces on."))
		return DENTAL_MODERN_REFUSED
	if (H.get_teeth() < DENTAL_CHEW_FULL_MODERN)
		to_chat(user, SPAN_WARNING("Braces need at least [DENTAL_CHEW_FULL_MODERN] natural teeth to hold on to."))
		return DENTAL_MODERN_REFUSED
	if (!known_or_warn(user, "modern_medicine"))
		return DENTAL_MODERN_REFUSED
	return TRUE

/datum/surgery_step/dental/fit_braces/begin_step(mob/user, mob/living/human/target, target_zone, obj/item/tool)
	user.visible_message("[user] starts bonding brackets onto [target]'s teeth.", \
		"You start bonding the brackets and threading the archwire.")
	..()

/datum/surgery_step/dental/fit_braces/end_step(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	var/obj/item/organ/external/head/H = target.dental_head()
	if (!H || H.braces_on || !istype(tool, /obj/item/dental_braces))
		return
	H.braces_on = TRUE
	H.braces_minutes = H.straight_teeth ? 0 : DENTAL_BRACES_COURSE
	user.drop_from_inventory(tool)
	qdel(tool)
	user.visible_message(SPAN_NOTICE("[user] finishes fitting braces on [target]'s teeth."), \
		SPAN_NOTICE("The braces are on. They need about [DENTAL_BRACES_COURSE / 60] hours of life to straighten the teeth."))

// Taking braces off with wirecutters or a hemostat, finished or not.
/datum/surgery_step/dental/remove_braces
	priority = 2 // before drawing a tooth with the same tools
	allowed_tools = alist(
		1 = list("/obj/item/weapon/wirecutters", 100),
		2 = list("/obj/item/weapon/surgery/hemostat", 90),
	)
	min_duration = 30
	max_duration = 40
	can_infect = FALSE

/datum/surgery_step/dental/remove_braces/can_use(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	if (!..())
		return FALSE
	var/obj/item/organ/external/head/H = target.dental_head()
	return H.braces_on

/datum/surgery_step/dental/remove_braces/begin_step(mob/user, mob/living/human/target, target_zone, obj/item/tool)
	user.visible_message("[user] starts snipping the archwire on [target]'s braces.", \
		"You start snipping the archwire and lifting off the brackets.")
	..()

/datum/surgery_step/dental/remove_braces/end_step(mob/living/user, mob/living/human/target, target_zone, obj/item/tool)
	var/obj/item/organ/external/head/H = target.dental_head()
	if (!H || !H.braces_on)
		return
	var/finished = H.braces_minutes <= 0
	H.braces_on = FALSE
	H.braces_minutes = 0
	new /obj/item/dental_braces(get_turf(target))
	if (finished)
		H.straight_teeth = TRUE
		user.visible_message(SPAN_NOTICE("[user] takes the braces off [target]'s teeth, leaving them even and straight."), \
			SPAN_NOTICE("The braces come off. The teeth underneath are straight."))
	else
		user.visible_message(SPAN_NOTICE("[user] takes the braces off [target]'s teeth before they have finished their work."), \
			SPAN_NOTICE("The braces come off early. The teeth have not settled yet."))

#undef DENTAL_FLUORIDE_GUARD
#undef DENTAL_BRACES_COURSE
#undef DENTAL_NUMB_UNITS
#undef DENTAL_MODERN_REFUSED
#undef DENTAL_CHEW_FULL_MODERN
