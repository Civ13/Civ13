// Era medicine: artificial organs (docs/artificial-organs.md).
// Each device is crafted, then fitted with the ordinary transplant surgery:
// open the body, take out the failed organ and place the device in the empty
// place. A pacemaker and a cochlear implant go in beside the natural organs,
// so nothing has to come out for them.
// - Glass eyes (Surgical Theory): fill empty sockets; they look like eyes but
//   give no sight.
// - Pacemaker (Modern Medicine): a damaged heart pumps one step better and
//   never runs slow.
// - Cochlear implant (Emergency Medicine): restores hearing lost for good to
//   blasts; it does not change the Deaf trait.
// - Retinal implant (Emergency Medicine): blurry sight for someone who lost
//   their eyes.
// - Artificial heart (Emergency Medicine): pumps at a steady 90%, whatever
//   drugs say.
// - Artificial kidneys (Emergency Medicine): replace failed kidneys.
// Devices are never rejected, never spoil and are not cleared away when left
// on the ground, but they do not heal on their own either.
// Art: tests/sprites/create_artificial_organs.py (icons/obj/artificial_organs.dmi).

#define ARTIFICIAL_HEART_EFFICIENCY 0.9
#define RETINAL_IMPLANT_BLUR 3

/obj/item/organ
	/// TRUE for a man-made device: no rejection, spoiling, clean-up or natural healing.
	var/artificial = FALSE

// A device is crafted on the ground or in a hand; only one placed inside a
// body at creation belongs to it.
/// Clears the body data New() copies from a mob that only holds the device.
/obj/item/organ/proc/artificial_organ_init(internal)
	if (internal)
		return
	owner = null
	dna = null
	blood_DNA = null
	species = all_species["Human"]

/// Returns TRUE when this organ can go into target without anything coming out first.
/obj/item/organ/proc/implant_fits_beside(mob/living/human/target)
	return FALSE

/// Returns the working pacemaker in this mob, or null.
/mob/living/human/proc/working_pacemaker()
	var/obj/item/organ/pacemaker/P = internal_organs_by_name["pacemaker"]
	return (istype(P) && P.is_usable()) ? P : null

// Called from handle_blood(): a damaged heart pumps less, unless a pacemaker
// keeps its rhythm, which takes it one step back towards healthy.
/// Returns the share of blood a heart in its present state still moves.
/obj/item/organ/heart/proc/damage_pump_factor()
	var/paced = owner && owner.working_pacemaker()
	if (is_broken())
		return paced ? 0.8 : 0.7
	if (is_bruised())
		return paced ? 1 : 0.8
	return 1

// Called at the end of handle_pulse(): a pacemaker never lets the heart run slow.
/// Returns the pulse after any pacemaker has acted on it.
/obj/item/organ/heart/proc/paced_pulse(current)
	if (current == PULSE_SLOW && owner && owner.working_pacemaker())
		return PULSE_NORM
	return current

// ---- glass eyes ----

/obj/item/organ/eyes/glass
	name = "glass eyes"
	desc = "A pair of painted glass eyes, made to fill empty eye sockets. They look real but give no sight."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "glass_eyes"
	artificial = TRUE
	flammable = FALSE
	eye_colour = list(60, 40, 20)

/obj/item/organ/eyes/glass/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

// Glass sees nothing.
/obj/item/organ/eyes/glass/is_broken()
	return TRUE

/obj/item/organ/eyes/glass/update_colour()
	return

// ---- retinal implant ----

/obj/item/organ/eyes/retinal_implant
	name = "retinal implant"
	desc = "An electrode chip with a receiver, fitted in place of lost eyes to give back blurry sight."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "retinal_implant"
	artificial = TRUE
	flammable = FALSE
	eye_colour = list(20, 20, 30)

/obj/item/organ/eyes/retinal_implant/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

/obj/item/organ/eyes/retinal_implant/update_colour()
	return

/obj/item/organ/eyes/retinal_implant/process()
	..()
	if (owner && is_usable())
		owner.eye_blurry = max(owner.eye_blurry, RETINAL_IMPLANT_BLUR)

// ---- pacemaker ----

/obj/item/organ/pacemaker
	name = "pacemaker"
	desc = "A small sealed pulse generator with a lead, placed in the chest beside a damaged heart. It keeps the heart beating steadily and helps it pump."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "pacemaker"
	organ_tag = "pacemaker"
	parent_organ = "chest"
	w_class = ITEM_SIZE_TINY
	relative_size = 5
	min_bruised_damage = 10
	min_broken_damage = 20
	artificial = TRUE
	flammable = FALSE

/obj/item/organ/pacemaker/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

// It paces a natural heart; an artificial heart keeps its own rhythm.
/obj/item/organ/pacemaker/implant_fits_beside(mob/living/human/target)
	var/obj/item/organ/heart/H = target.internal_organs_by_name["heart"]
	return istype(H) && !H.artificial

// ---- cochlear implant ----

/obj/item/organ/cochlear_implant
	name = "cochlear implant"
	desc = "A receiver coil with an electrode lead, placed in the head to give back hearing lost to blasts and loud noise."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "cochlear_implant"
	organ_tag = "cochlear_implant"
	parent_organ = "head"
	w_class = ITEM_SIZE_TINY
	relative_size = 5
	min_bruised_damage = 10
	min_broken_damage = 20
	artificial = TRUE
	flammable = FALSE

/obj/item/organ/cochlear_implant/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

/obj/item/organ/cochlear_implant/implant_fits_beside(mob/living/human/target)
	return TRUE

// Lasting deafness from damage lifts; the ears then recover as usual.
// The Deaf trait is part of who the character is and stays.
/obj/item/organ/cochlear_implant/process()
	..()
	if (!owner || !is_usable())
		return
	owner.sdisabilities &= ~DEAF
	if (owner.ear_damage >= 25)
		owner.ear_damage = 24

// ---- artificial heart ----

/obj/item/organ/heart/artificial
	name = "artificial heart"
	desc = "A sealed metal pump with a blue and a red blood port and a driveline, made to replace a failed heart. It beats at one steady rate."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "artificial_heart"
	dead_icon = "artificial_heart_off"
	efficiency = ARTIFICIAL_HEART_EFFICIENCY
	max_damage = 60
	artificial = TRUE
	flammable = FALSE

/obj/item/organ/heart/artificial/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

// A fixed-rate pump: drugs and fright do not speed or slow it, though
// blood loss still leaves the pulse thready and nothing restarts it once stopped.
/obj/item/organ/heart/artificial/handle_pulse()
	..()
	if (pulse == PULSE_SLOW || pulse == PULSE_FAST || pulse == PULSE_2FAST)
		pulse = PULSE_NORM

// ---- artificial kidneys ----

/obj/item/organ/kidneys/artificial
	name = "artificial kidneys"
	desc = "A pair of implantable filter units with tube ports, made to replace failed kidneys."
	icon = 'icons/obj/artificial_organs.dmi'
	icon_state = "artificial_kidneys"
	min_broken_damage = 80
	artificial = TRUE
	flammable = FALSE

/obj/item/organ/kidneys/artificial/New(loc, internal)
	..(loc, internal)
	artificial_organ_init(internal)

#undef ARTIFICIAL_HEART_EFFICIENCY
#undef RETINAL_IMPLANT_BLUR
