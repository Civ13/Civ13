// ============================================================
// Design sketches (docs/design-sketches.md)
// ------------------------------------------------------------
// The "Sketch a design" verb opens a player's own notes of designs: any kind
// of plan a design sheet can hold, drawn in the same windows, with the same
// checks, export and import, but with no sheet, pen or research needed. A
// sketch is only a drawing: to build it, peg it out or file it, copy it onto
// a real design sheet held in hand.
//
// Each sketch is an /obj/item/ship_draught/sketch kept out of the world, so
// every designer takes it as it takes a sheet. The notes belong to the
// account (not the character) and are saved as design codes in
// data/player_saves/<k>/<ckey>/sketches.sav, a few seconds after a change; in
// a shard group in the shared account folder (account_files.dm), so they
// follow the player to every region.
// ============================================================

#define DESIGN_SKETCH_MAX 12       // sketches one player keeps
#define DESIGN_SKETCH_SAVE_WAIT 50 // deciseconds between looks for changes

/obj/item/ship_draught/sketch
	name = "sketch"
	desc = "A design kept in your notes."
	var/owner_ckey = ""

/obj/item/ship_draught/sketch/sketch_for(mob/H)
	return H && length(owner_ckey) && H.ckey == owner_ckey && !QDELETED(src)

/obj/item/ship_draught/sketch/sketch_refused(mob/H)
	to_chat(H, SPAN_WARNING("A sketch is only a drawing in your notes. Copy it onto a design sheet in your hand to use it on the ground."))
	return TRUE

/// Every player's notes this round: ckey = /datum/design_sketchbook.
/proc/design_sketchbooks()
	var/static/list/books
	if(!books)
		books = list()
	return books

/// Returns the sketchbook of the player with the given ckey, creating it if needed.
/proc/design_sketchbook_for(ckey)
	if (!length(ckey))
		return null
	var/list/books = design_sketchbooks()
	var/datum/design_sketchbook/B = books[ckey]
	if (!B)
		B = new(ckey)
		books[ckey] = B
	return B

/datum/design_sketchbook
	var/ckey = ""
	var/list/sketches = list()   // /obj/item/ship_draught/sketch, oldest first
	var/list/saved_codes = list() // the codes as last written to disk
	var/watching = FALSE
	var/dropped = FALSE // replaced by a fresh read (design_sketchbook_arrived); never saves again

/datum/design_sketchbook/New(owner)
	..()
	ckey = owner
	load()

/// Returns the save file location of this sketchbook, copying an older save across if needed.
/datum/design_sketchbook/proc/file_path()
	var/relative = "data/player_saves/[copytext(ckey, 1, 2)]/[ckey]/sketches.sav"
	var/shared = account_shared_path("sketches", ckey, "sav")
	if (!shared)
		return relative
	if (!fexists(shared))
		for (var/source in account_region_copies(relative))
			if (fexists(source))
				fcopy(source, shared)
				break
	return shared

/// The owner is back, maybe from another region: keep any change made here,
/// then drop the notes so they are read again from the shared file.
/proc/design_sketchbook_arrived(ckey)
	var/list/books = design_sketchbooks()
	var/datum/design_sketchbook/B = books[ckey]
	if (!B)
		return
	B.save()
	B.dropped = TRUE
	books -= ckey
	for (var/obj/item/ship_draught/sketch/S in B.sketches)
		qdel(S)
	B.sketches = list()

/// Loads the saved design codes into the sketchbook, up to the sketch limit.
/datum/design_sketchbook/proc/load()
	var/savefile/F = new(file_path())
	var/list/codes = null
	F["codes"] >> codes
	if (!islist(codes))
		codes = list()
	for (var/code in codes)
		if (sketches.len >= DESIGN_SKETCH_MAX)
			break
		if (istext(code) && length(code) && draught_kinds[design_code_kind(code)])
			add(code)
	saved_codes = codes_now()

/// Returns the design codes of all the sketches currently in the book.
/datum/design_sketchbook/proc/codes_now()
	. = list()
	for (var/obj/item/ship_draught/sketch/S in sketches)
		if (!QDELETED(S) && length(S.draught_code))
			. += S.draught_code

/// Writes the notes when they have changed since they were last written.
/datum/design_sketchbook/proc/save()
	if (dropped)
		return FALSE
	var/list/codes = codes_now()
	if (codes.len == saved_codes.len && !length(codes - saved_codes) && !length(saved_codes - codes))
		var/same = TRUE
		for (var/i = 1, i <= codes.len, i++)
			if (codes[i] != saved_codes[i])
				same = FALSE
				break
		if (same)
			return FALSE
	var/savefile/F = new(file_path())
	F["codes"] << codes
	saved_codes = codes
	return TRUE

/// Looks for changes every few seconds while the owner is online; a sketch
/// is saved from its designer window, which does not tell the notes.
/datum/design_sketchbook/proc/watch()
	if (watching)
		return
	watching = TRUE
	addtimer(CALLBACK(src, PROC_REF(look)), DESIGN_SKETCH_SAVE_WAIT)

/// Saves the sketchbook and reschedules itself while the player is still connected.
/datum/design_sketchbook/proc/look()
	save()
	if (directory[ckey] && !dropped)
		addtimer(CALLBACK(src, PROC_REF(look)), DESIGN_SKETCH_SAVE_WAIT)
	else
		watching = FALSE

/// A new sketch holding code ("" for a blank one), or null when the notes are full.
/datum/design_sketchbook/proc/add(code)
	if (sketches.len >= DESIGN_SKETCH_MAX)
		return null
	var/obj/item/ship_draught/sketch/S = new(null)
	S.owner_ckey = ckey
	if (length(code))
		var/list/K = draught_kinds[design_code_kind(code)]
		var/datum/D = K && length(code) <= K["max"] ? call(K["read"])(code) : null
		if (!D)
			qdel(S)
			return null
		call(S, K["take"])(D)
		qdel(D)
	sketches += S
	return S

/// Drops blank sketches nobody is drawing on, and any that were deleted.
/datum/design_sketchbook/proc/prune()
	for (var/obj/item/ship_draught/sketch/S in sketches.Copy())
		if (QDELETED(S))
			sketches -= S
		else if (!length(S.draught_code))
			sketches -= S
			qdel(S)

/// Removes sketch S from the book, deletes it and saves.
/datum/design_sketchbook/proc/remove(obj/item/ship_draught/sketch/S)
	sketches -= S
	qdel(S)
	save()

/// The design sheet (not a sketch) in either of H's hands, or null.
/proc/design_sketch_held_sheet(mob/living/human/H)
	for (var/obj/item/ship_draught/S in list(H.get_active_hand(), H.get_inactive_hand()))
		if (!istype(S, /obj/item/ship_draught/sketch))
			return S
	return null

/// Copies the plan on one sheet onto another, as an import would draw it.
/proc/design_sketch_copy(obj/item/ship_draught/from, obj/item/ship_draught/to_sheet)
	var/list/K = draught_kinds[design_code_kind(from.draught_code)]
	var/datum/D = K ? call(K["read"])(from.draught_code) : null
	if (!D)
		return FALSE
	call(to_sheet, K["take"])(D)
	qdel(D)
	return TRUE

/// Opens the sketchbook menu to draw a ship, vehicle, building or other plan in your notes.
/mob/living/human/verb/sketch_a_design()
	set name = "Sketch a design"
	set category = "IC"
	set desc = "Draw a ship, vehicle, building or any other plan in your notes, with no sheet or pen."
	design_sketch_menu(src)

/// Shows H the list of their sketches and lets them open, copy or tear out one.
/proc/design_sketch_menu(mob/living/human/H)
	if (!istype(H) || !H.client || H.stat == DEAD || !length(H.ckey))
		return
	if (H.incapacitated())
		to_chat(H, SPAN_WARNING("You are in no state to draw."))
		return
	var/datum/design_sketchbook/B = design_sketchbook_for(H.ckey)
	B.prune()
	B.watch()
	var/list/by_label = list()
	var/n = 0
	for (var/obj/item/ship_draught/sketch/S in B.sketches)
		by_label["[++n]. [S.name]"] = S
	var/list/options = list()
	if (B.sketches.len < DESIGN_SKETCH_MAX)
		options += list("New sketch", DRAUGHT_IMPORT_LABEL)
	var/obj/item/ship_draught/held = design_sketch_held_sheet(H)
	var/copy_in = held && length(held.draught_code) && B.sketches.len < DESIGN_SKETCH_MAX ? "Copy the sheet in my hand into my notes" : null
	if (copy_in)
		options += copy_in
	options += by_label
	options += "Cancel"
	var/text = B.sketches.len ? "Your notes hold [B.sketches.len] of [DESIGN_SKETCH_MAX] sketches[B.sketches.len >= DESIGN_SKETCH_MAX ? " and are full: tear one out to make room" : ""]. Pick one to open, copy or tear out." : "Your notes are empty. Start a new sketch, or import a design code."
	var/choice = WWinput(H, text, "Sketches", "Cancel", options)
	if (QDELETED(H) || !H.client || H.incapacitated())
		return
	if (choice == "New sketch")
		var/obj/item/ship_draught/sketch/S = B.add("")
		if (S)
			S.attack_self(H)
	else if (choice == DRAUGHT_IMPORT_LABEL)
		var/obj/item/ship_draught/sketch/S = B.add("")
		if (S && !S.draught_import(H))
			B.prune()
		else if (S)
			B.save()
			var/list/K = S.draught_kind_row()
			if (K)
				call(S, K["open"])(H)
	else if (copy_in && choice == copy_in)
		if (QDELETED(held) || !held.in_hand(H) || !length(held.draught_code))
			return
		var/obj/item/ship_draught/sketch/S = B.add(held.draught_code)
		if (S)
			B.save()
			to_chat(H, SPAN_NOTICE("You copy the [held.name] into your notes."))
	else if (by_label[choice])
		design_sketch_entry_menu(H, B, by_label[choice])

/// Shows H the options for sketch S: open it, copy it onto the held design sheet or tear it out.
/proc/design_sketch_entry_menu(mob/living/human/H, datum/design_sketchbook/B, obj/item/ship_draught/sketch/S)
	var/list/options = list("Open it")
	var/obj/item/ship_draught/held = design_sketch_held_sheet(H)
	if (held)
		options += "Copy it onto the design sheet in my hand"
	options += list("Tear it out of my notes", "Cancel")
	var/choice = WWinput(H, "Your sketch: [S.name].", "Sketches", "Cancel", options)
	if (QDELETED(H) || QDELETED(S) || !S.sketch_for(H) || H.incapacitated())
		return
	if (choice == "Open it")
		S.attack_self(H)
	else if (choice == "Copy it onto the design sheet in my hand")
		if (QDELETED(held) || !held.in_hand(H))
			return
		if (length(held.draught_code) && WWinput(H, "Something is already drawn on the [held.name]. Draw over it?", "Sketches", "No", list("Draw over it", "No")) != "Draw over it")
			return
		if (QDELETED(held) || !held.in_hand(H) || QDELETED(S))
			return
		if (design_sketch_copy(S, held))
			design_code_log(H, "sketch", held.name, S.draught_code)
			to_chat(H, SPAN_NOTICE("You copy your sketch onto the sheet: it is now the [held.name]."))
	else if (choice == "Tear it out of my notes")
		if (WWinput(H, "Tear [S.name] out of your notes? Export its design code first if you want to keep it.", "Sketches", "Keep it", list("Tear it out", "Keep it")) == "Tear it out" && !QDELETED(S))
			B.remove(S)
			to_chat(H, SPAN_NOTICE("You tear the sketch out of your notes."))

#undef DESIGN_SKETCH_MAX
#undef DESIGN_SKETCH_SAVE_WAIT
