// Era medicine phase 2 (docs/era-medicine.md): a reliable first line of care.
// - The doctor's handbook ends with a first-aid line for each injury it
//   found, read from the treatment matrix (treatment_first_aid_lines()).
// - Classical wound cleaning (Field Surgery): on help intent, an open
//   container of wine or spirits used on a part with open wounds rinses
//   them clean, as washing with soap does (rinse_wounds()). Without that
//   knowledge the click drinks or washes as before.
// - Bone setting (Field Surgery): working a second splint on a splinted
//   break sets the bone once, halving what is left of its mending. An open
//   fracture needs Surgical Theory and a clean wound (open_fractures.dm).

#define WOUND_RINSE_ALCOHOL 5
#define WOUND_RINSE_TIME 30
#define BONE_SET_TIME 60

// The bone in this limb has been set since it last broke.
/obj/item/organ/external/var/bone_set = FALSE

// Remedy names for one ailment that the reader can supply, care before
// renewables, leaving out found-only stock.
/// Returns the names of the remedies in A that user can supply.
/proc/treatment_supplied_names(mob/user, list/A)
	. = list()
	for (var/list/pair in A["remedies"])
		if (pair.len < 1)
			continue
		var/list/R = treatment_matrix_remedy(pair[1])
		if (R && R["kind"] != "found" && medicine_can_supply(user, R["node"]))
			. |= R["name"]

// One line per injury id found: the matrix's first aid and what the reader
// can give for it.
/// Returns the first aid lines for the ailments in ids that user can supply.
/proc/treatment_first_aid_lines(mob/user, list/ids)
	. = list()
	for (var/id in ids)
		var/list/A = treatment_matrix_ailment(id)
		if (!A || !A["first_aid"])
			continue
		var/line = "[A["name"]]: [A["first_aid"]]"
		var/list/names = treatment_supplied_names(user, A)
		if (names.len)
			line += " You can give: [jointext(names, ", ")]."
		. += line

// ---- Classical wound cleaning ----------------------------------------------

// An alcohol in this container with enough to rinse a wound, by id.
/// Returns the id of the alcohol in the container if there is enough to rinse a wound, otherwise null.
/obj/item/weapon/reagent_containers/proc/wound_rinse_alcohol()
	if (!reagents)
		return null
	for (var/datum/reagent/ethanol/E in reagents.reagent_list)
		if (E.volume >= WOUND_RINSE_ALCOHOL)
			return E.id
	return null

// A part's open wounds that are not yet clean.
/// Returns TRUE when the limb has an external wound that has not been disinfected.
/obj/item/organ/external/proc/has_unclean_open_wound()
	for (var/datum/wound/W in wounds)
		if (!W.internal && !W.disinfected)
			return TRUE
	return FALSE

// TRUE when this click should rinse a wound with spirits: help intent, a
// wounded part other than the mouth, alcohol in an open container, and a
// washer whose society knows Field Surgery.
/// Returns TRUE when user clicking M with this container should rinse a wound with alcohol.
/obj/item/weapon/reagent_containers/proc/rinses_wound_on_click(mob/living/M, mob/living/user)
	if (!ishuman(user) || !ishuman(M) || user.a_intent != I_HELP || !is_open_container())
		return FALSE
	if (!container_washes_zone(user.targeted_organ) || !wound_rinse_alcohol())
		return FALSE
	var/mob/living/human/H = M
	var/obj/item/organ/external/E = H.get_organ(user.targeted_organ)
	if (!E || E.is_stump() || !E.has_unclean_open_wound())
		return FALSE
	return medicine_can_supply(user, "field_surgery")

/// Has user rinse the wounds on M's targeted limb with this container. Returns TRUE when handled.
/obj/item/weapon/reagent_containers/proc/rinse_wound_with(mob/living/human/M, mob/living/human/user)
	var/obj/item/organ/external/E = M.get_organ(user.targeted_organ)
	if (!E)
		return TRUE
	var/part = wash_zone_name(user.targeted_organ)
	if (M == user)
		user.visible_message(SPAN_NOTICE("[user] starts rinsing the wounds on their [part] with \the [src]."), SPAN_NOTICE("You start rinsing the wounds on your [part] with \the [src]."))
	else
		user.visible_message(SPAN_NOTICE("[user] starts rinsing the wounds on [M]'s [part] with \the [src]."), SPAN_NOTICE("You start rinsing the wounds on [M]'s [part] with \the [src]."))
	if (!do_after(user, WOUND_RINSE_TIME, M, check_for_repeats = FALSE))
		return TRUE
	if (M != user && !user.Adjacent(M))
		return TRUE
	var/id = wound_rinse_alcohol()
	if (QDELETED(E) || M.get_organ(E.limb_name) != E || !id || !reagents.remove_reagent(id, WOUND_RINSE_ALCOHOL))
		return TRUE
	M.rinse_wounds(E, TRUE)
	update_icon()
	playsound(M.loc, 'sound/effects/slosh.ogg', 25, TRUE)
	to_chat(user, SPAN_NOTICE("You rinse the wounds on [M == user ? "your" : "[M]'s"] [part] clean."))
	if (M != user)
		to_chat(M, SPAN_WARNING("The spirits sting as [user] rinses your [part]."))
	else
		to_chat(M, SPAN_WARNING("The spirits sting."))
	return TRUE

// ---- Bone setting -----------------------------------------------------------

// Called when a splint is used on a part that is already splinted. Returns
// TRUE when this click was a bone setting (or an attempt at one).
/// Tries to set a broken bone in affecting on H using the splint, by user. Returns TRUE when handled.
/obj/item/stack/medical/splint/proc/try_set_bone(mob/living/human/H, obj/item/organ/external/affecting, mob/user)
	if (!(affecting.status & ORGAN_BROKEN) || affecting.bone_set || !medicine_can_supply(user, "field_surgery"))
		return FALSE
	if (H == user)
		to_chat(user, SPAN_WARNING("You can't set a bone in your own [affecting.name]; someone else has to."))
		return TRUE
	var/refusal = affecting.open_fracture_refusal(user) // open_fractures.dm
	if (refusal)
		to_chat(user, SPAN_WARNING(refusal))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts setting the bone in [H]'s [affecting.name]."), SPAN_NOTICE("You start setting the bone in [H]'s [affecting.name]."))
	if (!kneel_wait(user, H, BONE_SET_TIME))
		return TRUE
	if (QDELETED(H) || QDELETED(affecting) || H.get_organ(affecting.limb_name) != affecting || !user.Adjacent(H))
		return TRUE
	if (!(affecting.status & ORGAN_BROKEN) || !(affecting.status & ORGAN_SPLINTED) || affecting.bone_set)
		return TRUE
	if (affecting.open_fracture_refusal(user))
		return TRUE
	affecting.bone_set = TRUE
	affecting.fracture_heal_ticks += round((FRACTURE_HEAL_TICKS - affecting.fracture_heal_ticks) / 2)
	user.visible_message(SPAN_NOTICE("[user] sets the bone in [H]'s [affecting.name] and ties the splint back on."), SPAN_NOTICE("You set the bone in [H]'s [affecting.name]. It will mend faster now."))
	if (!(H.species && (H.species.flags & NO_PAIN)))
		H.emote("painscream")
	return TRUE

#undef WOUND_RINSE_ALCOHOL
#undef WOUND_RINSE_TIME
#undef BONE_SET_TIME
