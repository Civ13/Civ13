// Fingerprint register: drawers of fingerprint cards filed by name.
//
// A card pressed from a person's fingers (forensics.dm) carries that person's
// name and is filed here like a document. A card lifted at a scene with
// fingerprint powder carries no name; show it to the register and the drawers
// are searched by hand. Every clear ridge on the lifted print has to agree
// with a filed card for it to count as a fit, so a smudged print can fit
// several people or none. The search prints a signed report.

#define PRINT_SEARCH_TIME 40 // deciseconds to go through the drawers
#define PRINT_SEARCH_MIN 8 // clear characters a lifted print needs before it can be searched

// How many characters of a lifted print are clear (not smudged to "*").
/// Returns how many characters of a lifted print are clear.
/proc/print_clear_chars(lifted)
	. = 0
	for (var/i in 1 to length(lifted))
		if (copytext(lifted, i, i + 1) != "*")
			.++

// TRUE when every clear character of a lifted print agrees with a full print.
/// Returns TRUE when a partial lifted print matches the full print.
/proc/print_fits(lifted, full)
	if (!istext(lifted) || !istext(full) || length(lifted) != length(full))
		return FALSE
	for (var/i in 1 to length(lifted))
		var/c = copytext(lifted, i, i + 1)
		if (c != "*" && c != copytext(full, i, i + 1))
			return FALSE
	return TRUE

/obj/structure/filingcabinet/fingerprints
	name = "fingerprint register"
	desc = "Wooden drawers of fingerprint cards filed by name. File a card taken from a person here; show it a card lifted at a scene to search the drawers for whoever left it."
	icon_state = "tallcabinet"
	color = "#A07449"

/obj/structure/filingcabinet/fingerprints/is_fileable_document(obj/item/I)
	var/obj/item/weapon/forensics/sample/print/P = I
	return istype(P) && P.subject && P.evidence && P.evidence.len

/obj/structure/filingcabinet/fingerprints/attackby(obj/item/P as obj, mob/user as mob)
	var/obj/item/weapon/forensics/sample/print/card = P
	if (istype(card) && !card.subject)
		if (!card.evidence || !card.evidence.len)
			to_chat(user, SPAN_WARNING("\The [card] is blank."))
			return
		search(card, user)
		return
	if (istype(card) && !is_fileable_document(card))
		to_chat(user, SPAN_WARNING("Only a card taken from a person can be filed."))
		return
	return ..()

/// Compares fingerprint card against the filed cards for user and prints a report.
/obj/structure/filingcabinet/fingerprints/proc/search(obj/item/weapon/forensics/sample/print/card, mob/user)
	var/filed = 0
	for (var/obj/item/weapon/forensics/sample/print/F in src)
		filed++
	if (!filed)
		to_chat(user, SPAN_WARNING("\The [src] has no cards filed yet."))
		return
	user.visible_message("[user] goes through the drawers of \the [src].", SPAN_NOTICE("You go through the drawers, comparing \the [card] against [filed] filed card\s."))
	if (!do_after(user, PRINT_SEARCH_TIME, src) || QDELETED(card) || QDELETED(src))
		return
	var/list/current_cards = list()
	for (var/obj/item/weapon/forensics/sample/print/F in src)
		if (!QDELETED(F) && is_fileable_document(F))
			current_cards += F
	if (!length(current_cards))
		to_chat(user, SPAN_WARNING("No filed cards remain to compare."))
		return
	var/obj/item/weapon/paper/report = new(get_turf(src))
	report.name = "register search: [card.name]"
	report.info = "<b>Fingerprint register search</b><br>Card searched: [card.name]<br>Cards on file: [length(current_cards)]<br><br>"
	var/n = 0
	for (var/key in card.evidence)
		var/lifted = card.evidence[key]
		n++
		report.info += "<b>Print [n]:</b> "
		if (print_clear_chars(lifted) < PRINT_SEARCH_MIN)
			report.info += "too smudged to search.<br>"
			continue
		var/list/fits = list()
		for (var/obj/item/weapon/forensics/sample/print/F in current_cards)
			for (var/fkey in F.evidence)
				if (print_fits(lifted, F.evidence[fkey]))
					fits |= F.subject
		if (!fits.len)
			report.info += "fits no card on file.<br>"
		else if (fits.len == 1)
			report.info += "fits the card filed for <b>[fits[1]]</b>.<br>"
		else
			report.info += "fits the cards filed for [english_list(fits)]; too few clear ridges to tell them apart.<br>"
	report.info += "<br>Searched by [user.name]."
	// The court record takes the facts as the register gave them (faction_court_cases.dm).
	report.court_evidence = justice_evidence_record("fingerprint register search", "[strip_html_properly(replacetext(copytext(report.info, 1, findtext(report.info, "<br>Searched by")), "<br>", " "))] Searched by [user.name] at [src].")
	report.update_icon()
	to_chat(user, report.info)

#undef PRINT_SEARCH_TIME
#undef PRINT_SEARCH_MIN
