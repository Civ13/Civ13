// Era medicine phase 6e (docs/era-medicine.md): supply manifests. Val chose
// these on 2026-11-30 for coordinated medical supply between regions,
// carried by players. A doctor holding the doctor's handbook, with a blank
// sheet of paper in the other hand, uses the handbook on a bag, box or open
// crate and writes a manifest of the medical stock inside: dressings and
// splints by count, and each container's chemicals with their doses. The
// sheet travels like any paper, so whoever receives the shipment can check
// it. Nothing is stored anywhere else and no NPC buys or sells anything.

#define MANIFEST_MAX_LINES 40
#define MANIFEST_DEPTH 2

// One manifest line for an item, or null when it carries no medical stock.
/// Returns the manifest line for item I, or null if it is not medical supply.
/proc/manifest_line(obj/item/I)
	if (istype(I, /obj/item/stack/medical))
		var/obj/item/stack/medical/S = I
		return "[S.name]: [S.amount]"
	if (istype(I, /obj/item/weapon/reagent_containers) && I.reagents && I.reagents.total_volume > 0)
		var/list/doses = list()
		for (var/datum/reagent/R in I.reagents.reagent_list)
			if (R.volume > 0)
				doses += "[R.name] [round(R.volume, 0.1)] units"
		if (doses.len)
			return "[I.name]: [jointext(doses, ", ")]"
	return null

// Manifest lines for everything inside `holder`, looking into nested bags
// and boxes up to MANIFEST_DEPTH deep.
/// Returns manifest lines for the medical supplies in holder.
/proc/manifest_lines(atom/holder, depth = 1, list/out = null)
	if (!out)
		out = list()
	for (var/obj/item/I in holder)
		if (out.len >= MANIFEST_MAX_LINES)
			break
		var/line = manifest_line(I)
		if (line)
			out += line
		if (depth < MANIFEST_DEPTH && istype(I, /obj/item/weapon/storage))
			manifest_lines(I, depth + 1, out)
	return out

/// Returns the supply manifest text for container as packed by user.
/proc/supply_manifest_text(mob/living/user, atom/container)
	var/list/lines = manifest_lines(container)
	var/packer = istype(user) ? (user.real_name || user.name) : "unknown"
	var/body = lines.len ? jointext(lines, "<br>") : "No medical supplies."
	if (lines.len >= MANIFEST_MAX_LINES)
		body += "<br>(more not listed)"
	return "<b>Medical supply manifest</b>: [container.name]<br>[body]<br><i>Packed by [packer].</i>"

// Hooked from storage and closet attackby. TRUE when the click wrote (or
// tried to write) a manifest, so the handbook is not put inside.
/// Writes a supply manifest on the blank paper in user's other hand when W is clicked on container. Returns TRUE if it did.
/proc/medical_manifest_click(obj/item/W, mob/living/user, atom/container)
	if (!istype(W, /obj/item/weapon/doctor_handbook) || !istype(user) || user.a_intent == I_HARM)
		return FALSE
	var/obj/item/weapon/paper/P = user.get_inactive_hand()
	if (!istype(P) || P.type != /obj/item/weapon/paper || length(P.info))
		return FALSE
	if (istype(container, /obj/structure/closet))
		var/obj/structure/closet/C = container
		if (!C.opened)
			to_chat(user, SPAN_WARNING("Open \the [C] first to list what is inside."))
			return TRUE
	P.info = supply_manifest_text(user, container)
	P.name = "supply manifest ([container.name])"
	P.updateinfolinks()
	P.update_icon()
	to_chat(user, SPAN_NOTICE("You list the medical supplies in \the [container] on \the [P]."))
	return TRUE

#undef MANIFEST_MAX_LINES
#undef MANIFEST_DEPTH
