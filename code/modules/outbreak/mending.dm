// Clothes that stop teeth. Every piece of clothing guards the parts of the body
// it covers a little, by what it is made of; layers add up. A hit that gets
// through can tear a hole there, and a hole guards nothing. A sewing kit closes
// holes and sews on patches of cloth or leather, and a newspaper or magazine
// tied round an arm stops a bite as well as a leather jacket does.

/obj/item/clothing
	/// Zone -> what became of it there: -1 is a hole, above 0 what the patch on it adds to the guard. "pad " and the zone -> TRUE for paper tied round it. Null until something happened to it.
	var/list/mending = null

/// What paper tied round a limb adds.
#define PAD_GUARD 25
/// The most that clothes can stop, in percent, of scratches and cuts, and of bites.
#define GUARD_MOST 85
#define GUARD_MOST_BITE 60

/// Returns how likely this alone stops nails at a part of the body it covers, in percent, as it was made.
/obj/item/clothing/proc/outbreak_cloth_guard()
	return 5

/obj/item/clothing/head/outbreak_cloth_guard()
	return 5

/obj/item/clothing/head/helmet/outbreak_cloth_guard()
	return 45

/obj/item/clothing/shoes/outbreak_cloth_guard()
	return findtext(name, "boot") ? 40 : 25

/obj/item/clothing/gloves/outbreak_cloth_guard()
	return 8

/obj/item/clothing/gloves/thick/outbreak_cloth_guard()
	return 25

/obj/item/clothing/suit/outbreak_cloth_guard()
	return (findtext(name, "leather") || findtext(name, "bomber")) ? 28 : 15

/// Returns how likely this stops nails at zone now.
/obj/item/clothing/proc/outbreak_guard(zone)
	var/patch = mending ? mending[zone] : 0
	. = patch < 0 ? 0 : outbreak_cloth_guard() + patch
	if (mending && mending["pad [zone]"])
		. += PAD_GUARD

/// Returns what this person wears that covers part, the outermost first.
/mob/living/human/proc/outbreak_layers(obj/item/organ/external/part)
	. = list()
	for (var/obj/item/clothing/C in list(wear_suit, head, gloves, shoes, w_uniform))
		if (C.body_parts_covered & part.body_part)
			. += C

/// Returns how likely the clothes on part stop nails, or teeth when bite is TRUE, in percent.
/mob/living/human/proc/outbreak_clothes_guard(obj/item/organ/external/part, bite = FALSE)
	. = 0
	for (var/obj/item/clothing/C as anything in outbreak_layers(part))
		. += C.outbreak_guard(part.limb_name)
	return bite ? min(GUARD_MOST_BITE, round(. / 2)) : min(GUARD_MOST, .)

/// Returns TRUE when their clothes or their skin hold against a "bite", "cut" or "scratch" at part. The clothes may tear either way.
/mob/living/human/proc/outbreak_clothes_stop(obj/item/organ/external/part, kind, mob/living/by)
	if (prob(outbreak_clothes_guard(part, kind == "bite")))
		to_chat(src, SPAN_WARNING("[by] gets hold of your [parse_zone(part.limb_name)], but only of the cloth."))
		if (prob(25))
			outbreak_tear(part)
		return TRUE
	if (prob(kind == "scratch" ? 20 : 50))
		outbreak_tear(part)
	if (survivor?.has("Tough hide") && prob(33))
		to_chat(src, SPAN_WARNING("It hurts, but it does not break the skin."))
		return TRUE
	return FALSE

/// Tears what they wear outermost on part: paper comes off, a patch rips, cloth gets a hole.
/mob/living/human/proc/outbreak_tear(obj/item/organ/external/part)
	var/zone = part.limb_name
	for (var/obj/item/clothing/C as anything in outbreak_layers(part))
		if (C.mending && C.mending["pad [zone]"])
			C.mending -= "pad [zone]"
			to_chat(src, SPAN_WARNING("The paper round your [parse_zone(zone)] is torn off."))
			return
		if (C.mending && C.mending[zone] < 0)
			continue // Nothing left to tear in this layer.
		if (istype(C, /obj/item/clothing/head/helmet) || istype(C, /obj/item/clothing/suit/armor))
			return
		LAZYINITLIST(C.mending)
		if (C.mending[zone] > 0)
			C.mending -= zone
			to_chat(src, SPAN_WARNING("The patch on the [parse_zone(zone)] of [C] is torn off."))
		else
			C.mending[zone] = -1
			to_chat(src, SPAN_WARNING("[C] has a hole at the [parse_zone(zone)]."))
		return

/// Returns the state of this clothing at zone in words.
/obj/item/clothing/proc/outbreak_state(zone)
	var/patch = mending ? mending[zone] : 0
	. = patch < 0 ? "a hole" : (patch > 10 ? "a leather patch" : (patch > 0 ? "a patch" : "whole"))
	if (mending && mending["pad [zone]"])
		. += ", with paper tied round it"

/// Returns what an examiner sees of holes and patches, or null.
/obj/item/clothing/proc/outbreak_mending_text()
	if (!length(mending))
		return null
	var/list/words = list()
	for (var/zone in outbreak_zones())
		if (mending[zone] || mending["pad [zone]"])
			words += "[parse_zone(zone)]: [outbreak_state(zone)]"
	return words.len ? "[capitalize(jointext(words, "; "))]." : null

/// Returns the zones of a body clothes are kept in order by.
/proc/outbreak_zones()
	var/static/list/zones = list("head", "chest", "groin", "l_arm", "r_arm", "l_hand", "r_hand", "l_leg", "r_leg", "l_foot", "r_foot")
	return zones

/// Returns the zones this covers on H.
/obj/item/clothing/proc/outbreak_covers(mob/living/human/H)
	. = list()
	for (var/zone in outbreak_zones())
		var/obj/item/organ/external/part = H.get_organ(zone)
		if (part && (body_parts_covered & part.body_part))
			. += zone

/// Returns the rows of the survivor sheet that say what the clothes stop.
/mob/living/human/proc/outbreak_clothes_rows()
	. = list()
	for (var/zone in outbreak_zones())
		var/obj/item/organ/external/part = get_organ(zone)
		if (!part)
			continue
		var/list/holes = list()
		for (var/obj/item/clothing/C as anything in outbreak_layers(part))
			if (C.mending && C.mending[zone] < 0)
				holes += C.name
		var/list/row = list("part" = capitalize(parse_zone(zone)), "nails" = outbreak_clothes_guard(part), "teeth" = outbreak_clothes_guard(part, TRUE))
		if (holes.len)
			row["holes"] = jointext(holes, ", ")
		. += list(row)

// ---------------------------------------------------------------- mending them

/obj/item/outbreak_sewing_kit
	name = "sewing kit"
	desc = "Needles, thread and a small pair of scissors in a tin. Use it on clothes to close holes, sew on patches or take them apart."
	icon = 'icons/obj/worn_tools.dmi'
	icon_state = "needle_case"
	w_class = ITEM_SIZE_TINY
	slot_flags = SLOT_POCKET
	flags = NOBLUDGEON
	/// Seams left in the thread.
	var/thread = 20

/obj/item/outbreak_sewing_kit/examine(mob/user)
	..()
	to_chat(user, thread ? "There is thread for about [thread] seam\s." : "The thread is used up. Cloth can be unpicked for more.")

/// Returns the first stack of path that H carries, bags included, or null.
/mob/living/human/proc/outbreak_carries(path)
	var/list/look = contents.Copy()
	for (var/i = 1, i <= look.len && i <= 300, i++)
		var/obj/item/I = look[i]
		if (istype(I, path))
			return I
		if (istype(I, /obj/item/weapon/storage) || istype(I, /obj/item/clothing))
			look += I.contents
	return null

/// What clothes can be taken apart into: type -> list(material, sheets, research node a good tailor learns from it).
/proc/outbreak_seams()
	var/static/list/seams = list(
		/obj/item/clothing/accessory/armor/coldwar = list(/obj/item/stack/material/kevlar, 8, "modern_armor"),
		/obj/item/clothing/head/helmet/kevlarhelmet = list(/obj/item/stack/material/kevlar, 4, "modern_armor"),
		/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown = list(/obj/item/stack/material/leather, 4, "ready_made"),
		/obj/item/clothing/suit/storage = list(/obj/item/stack/material/cloth, 4, "ready_made"),
		/obj/item/clothing/under = list(/obj/item/stack/material/cloth, 3, "tailoring"),
		/obj/item/clothing/gloves/thick = list(/obj/item/stack/material/leather, 1, "haberdashery"),
		/obj/item/clothing/shoes = list(/obj/item/stack/material/leather, 1, null),
		/obj/item/clothing/head/cap = list(/obj/item/stack/material/cloth, 1, "haberdashery"),
		/obj/item/clothing/head/cowboyhat = list(/obj/item/stack/material/leather, 1, "haberdashery"))
	return seams

/// Returns what C can be taken apart into, or null.
/proc/outbreak_seams_of(obj/item/clothing/C)
	return outbreak_seams_for(C.type)

/// Returns what clothing of a type can be taken apart into, or null.
/proc/outbreak_seams_for(type)
	for (var/path in outbreak_seams())
		if (ispath(type, path))
			return outbreak_seams()[path]
	return null

/// Lets H pick what to do with C.
/obj/item/outbreak_sewing_kit/proc/work_on(obj/item/clothing/C, mob/living/human/H)
	var/list/zones = C.outbreak_covers(H)
	var/list/seams = outbreak_seams_of(C)
	var/list/options = list()
	for (var/zone in zones)
		options += list(picker_option(capitalize(parse_zone(zone)), "It is [C.outbreak_state(zone)] there.", C, list("stops [min(GUARD_MOST, C.outbreak_guard(zone))]%"), null, zone))
	if (seams)
		var/obj/item/stack/material/cloth = seams[1]
		var/why = H.outbreak_wears(C) ? "Take it off first." : null
		options += list(picker_option("Take it apart", "Unpick the seams for the [initial(cloth.name)] in it.[seams[3] && !H.outbreak_knows(seams[3]) ? " A good tailor also learns how it was made." : ""]", seams[1], null, why, "apart"))
	if (!options.len)
		to_chat(H, SPAN_WARNING("There is nothing on [C] to sew."))
		return
	var/zone = options.len == 1 ? options[1]["value"] : pick_option(H, "What do you want to work on?", "Sewing", options)
	if (!zone || !ready(C, H))
		return
	if (zone == "apart")
		take_apart(C, H)
		return
	var/level = H.outbreak_level("tailoring")
	var/hole = C.mending && C.mending[zone] < 0
	options = list(
		picker_option("Sew on cloth", hole ? "Closes the hole." : "A second layer.", /obj/item/stack/material/cloth, list("+[3 + round(level * 0.7)]%"), H.outbreak_carries(/obj/item/stack/material/cloth) ? null : "You have no cloth.", "cloth"),
		picker_option("Sew on leather", "[hole ? "Closes the hole. " : ""]Teeth do not get through it easily.", /obj/item/stack/material/leather, list("+[11 + level]%"), H.outbreak_carries(/obj/item/stack/material/leather) ? null : "You have no leather.", "leather"))
	if (hole)
		options += list(picker_option("Draw it together", "Needs only thread, and leaves the cloth as it was.", /obj/item/outbreak_sewing_kit, null, null, "thread"))
	var/how = pick_option(H, "The [parse_zone(zone)] of [C] is [C.outbreak_state(zone)].", "Sewing", options)
	if (how && ready(C, H))
		sew(C, H, zone, how)

/// Returns TRUE while H can go on sewing C, and says why not otherwise.
/obj/item/outbreak_sewing_kit/proc/ready(obj/item/clothing/C, mob/living/human/H)
	if (QDELETED(src) || QDELETED(C) || QDELETED(H) || H.stat || H.restrained() || H.get_active_hand() != src || (C.loc != H && !H.Adjacent(C)))
		return FALSE
	if (H.survivor.panic >= 40)
		to_chat(H, SPAN_WARNING("Your hands are shaking too much."))
		return FALSE
	if (H.too_dark_to_read())
		return FALSE
	if (thread <= 0)
		to_chat(H, SPAN_WARNING("There is no thread left."))
		return FALSE
	return TRUE

/// Sews C at zone with "cloth", "leather" or only "thread". Returns TRUE when it is done.
/obj/item/outbreak_sewing_kit/proc/sew(obj/item/clothing/C, mob/living/human/H, zone, how)
	var/level = H.outbreak_level("tailoring")
	var/path = how == "cloth" ? /obj/item/stack/material/cloth : (how == "leather" ? /obj/item/stack/material/leather : null)
	if (path && !H.outbreak_carries(path))
		return FALSE
	to_chat(H, SPAN_NOTICE("You start sewing the [parse_zone(zone)] of [C]."))
	if (!do_after(H, (how == "leather" ? 160 : 110) * (1 - 0.06 * level), C.loc == H ? H : C) || !ready(C, H))
		return FALSE
	if (path)
		var/obj/item/stack/material/patch = H.outbreak_carries(path)
		if (!patch || !patch.use(1))
			return FALSE
	thread--
	LAZYINITLIST(C.mending)
	switch (how)
		if ("cloth")
			C.mending[zone] = 3 + round(level * 0.7)
		if ("leather")
			C.mending[zone] = 11 + level
		else
			C.mending -= zone
	H.outbreak_practise("tailoring", how == "leather" ? 3 : 2)
	to_chat(H, SPAN_NOTICE("You bite off the thread. [C] stops [min(GUARD_MOST, C.outbreak_guard(zone))]% of what comes at the [parse_zone(zone)]."))
	return TRUE

/// Unpicks C for its material. A good tailor learns how such a thing is made.
/obj/item/outbreak_sewing_kit/proc/take_apart(obj/item/clothing/C, mob/living/human/H)
	var/list/seams = outbreak_seams_of(C)
	if (!seams || H.outbreak_wears(C))
		return FALSE
	var/level = H.outbreak_level("tailoring")
	to_chat(H, SPAN_NOTICE("You start unpicking [C]."))
	if (!do_after(H, 60 * seams[2] * (1 - 0.06 * level), C.loc == H ? H : C) || !ready(C, H) || H.outbreak_wears(C))
		return FALSE
	var/turf/T = get_turf(H)
	var/path = seams[1]
	var/obj/item/stack/material/got = new path(T, max(1, round(seams[2] * (0.5 + 0.05 * level))), FALSE)
	got.update_icon()
	if (storey_of(H))
		storey_put_new(got, storey_of(H))
	thread = min(initial(thread), thread + 2)
	H.outbreak_practise("tailoring", 1 + seams[2] / 2)
	if (seams[3] && !H.outbreak_knows(seams[3]))
		if (level >= 4)
			H.outbreak_teach(seams[3])
			to_chat(H, SPAN_NOTICE("Taking it apart showed you how such a thing is made. You can make your own now, given the bench and the materials."))
		else
			to_chat(H, SPAN_NOTICE("You would need to know more about tailoring to see how it was put together."))
	C.outbreak_empty(T, storey_of(H)) // torn_clothes.dm
	H.drop_from_inventory(C)
	qdel(C)
	return TRUE

/// Returns TRUE when H wears C and does not only hold it.
/mob/living/human/proc/outbreak_wears(obj/item/clothing/C)
	return C.loc == src && C != l_hand && C != r_hand && C != l_store && C != r_store

/// Ties paper round a limb over C.
/proc/outbreak_pad(obj/item/paper, obj/item/clothing/C, mob/living/human/H)
	var/obj/item/tie = H.outbreak_carries(/obj/item/taperoll) || H.outbreak_carries(/obj/item/stack/material/rags) || H.outbreak_carries(/obj/item/stack/material/cloth) || H.outbreak_carries(/obj/item/stack/material/rope)
	if (!tie)
		to_chat(H, SPAN_WARNING("You need tape, a rag, a strip of cloth or some rope to tie it on with."))
		return
	var/list/options = list()
	for (var/zone in C.outbreak_covers(H) & list("l_arm", "r_arm", "l_leg", "r_leg"))
		options += list(picker_option(capitalize(parse_zone(zone)), "It is [C.outbreak_state(zone)] there.", C, null, C.mending?["pad [zone]"] ? "It has paper round it." : null, zone))
	if (!options.len)
		to_chat(H, SPAN_WARNING("[C] has no sleeves or legs to tie it to."))
		return
	var/zone = pick_option(H, "Where do you want to tie [paper]?", "Padding", options)
	if (!zone || !do_after(H, 50, C.loc == H ? H : C) || QDELETED(C) || QDELETED(tie) || H.get_active_hand() != paper || C.mending?["pad [zone]"])
		return
	if (istype(tie, /obj/item/stack))
		var/obj/item/stack/S = tie
		if (!S.use(1))
			return
	LAZYINITLIST(C.mending)
	C.mending["pad [zone]"] = TRUE
	H.drop_from_inventory(paper)
	qdel(paper)
	H.outbreak_practise("tailoring", 1)
	to_chat(H, SPAN_NOTICE("You wrap it round the [parse_zone(zone)] and tie it tight. It is stiff, but teeth will have a hard time of it."))

#undef PAD_GUARD
#undef GUARD_MOST
#undef GUARD_MOST_BITE
