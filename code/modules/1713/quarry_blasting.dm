// Safe bore-drilled Quarry Blasting Charges (combat rock_face/ex_act() stays
// NO-OP to prevent underground capital collapse) and conservation helpers.

#define QUARRY_BLAST_MAX_FACES 3
#define QUARRY_BLAST_DRILL_TIME 100
#define QUARRY_BLAST_COOLDOWN 300

var/global/npc_quarry_blast_next_at = 0

/obj/item/weapon/quarry_blasting_charge
	name = "quarry blasting charge"
	desc = "A bore-drilled mining charge. Safe only on deep rock faces with no surface buildings overhead."
	icon = 'icons/obj/items.dmi'
	icon_state = "dynamite"
	w_class = ITEM_SIZE_SMALL

/proc/quarry_blast_refusal(obj/structure/rock_face/F, mob/living/human/H)
	if (!istype(F) || QDELETED(F) || !istype(H))
		return "Use this charge on a solid rock face."
	if (F.bedrock)
		return "Bedrock cannot be blasted."
	var/storey = F.storey_fitting
	if (storey <= -3 && storey >= -5)
		return "Blasting is unsafe under surface buildings at this depth."
	if (world.time < npc_quarry_blast_next_at)
		return "Wait for the dust to settle before firing another quarry charge."
	return null

/obj/item/weapon/quarry_blasting_charge/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !ishuman(user) || !istype(target, /obj/structure/rock_face))
		return ..()
	var/mob/living/human/H = user
	var/obj/structure/rock_face/F = target
	var/why = quarry_blast_refusal(F, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	to_chat(H, SPAN_NOTICE("You start drilling a bore hole for \the [src]..."))
	if (!do_after(H, QUARRY_BLAST_DRILL_TIME, F) || QDELETED(src) || QDELETED(F))
		return
	why = quarry_blast_refusal(F, H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	npc_quarry_blast_next_at = world.time + QUARRY_BLAST_COOLDOWN
	var/turf/center = get_turf(F)
	var/storey = F.storey_fitting
	var/cleared = 0
	for (var/obj/structure/rock_face/RF in range(1, center))
		if (cleared >= QUARRY_BLAST_MAX_FACES)
			break
		if (QDELETED(RF) || RF.bedrock || RF.storey_fitting != storey)
			continue
		rock_storey_open(get_turf(RF), storey)
		cleared++
	playsound(center, 'sound/effects/explosion1.ogg', 90, TRUE)
	to_chat(H, SPAN_NOTICE("The quarry charge clears [cleared] rock face[cleared == 1 ? "" : "s"]."))
	qdel(src)

/// Conservation invariant: recycling never returns more than floor(0.5 * input),
/// and inputs smaller than 2 return 0 full ingots.
/proc/npc_recycle_max_yield(input_count)
	if (!isnum(input_count) || input_count < 2)
		return 0
	return round(input_count * 0.5)

/// Devulcanizing rubber requires 3 rubber scrap + 5 petroleum (or 10 ethanol) -> 1 rubber sheet.
/proc/npc_devulcanize_rubber_cost(use_ethanol = FALSE)
	return list("scrap" = 3, "fuel_kind" = use_ethanol ? "ethanol" : "petroleum", "fuel_amount" = use_ethanol ? 10 : 5, "output" = 1)
