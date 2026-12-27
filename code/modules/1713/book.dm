/obj/item/weapon/book
	name = "book"
	icon = 'icons/obj/library.dmi'
	icon_state ="book"
	throw_speed = TRUE
	throw_range = 5
	w_class = ITEM_SIZE_NORMAL		 //upped to three because books are, y'know, pretty big. (and you could hide them inside each other recursively forever)
	attack_verb = list("bashed", "whacked")
	var/dat			 // Actual page content
	var/due_date = FALSE // Game time in TRUE/10th seconds
	var/author		 // Who wrote the thing, can be changed by pen or PC. It is not automatically assigned
	var/unique = FALSE   // FALSE - Normal book, TRUE - Should not be treated as normal book, unable to be copied, unable to be modified
	var/title		 // The real name of the book.
	var/obj/item/store	//What's in the book?
	flammable = TRUE
	var/const/deffont = "Verdana"
	var/const/signfont = "Times New Roman"
	flags = FALSE

// Monk copying consumes its blank input and only copies ordinary writing.
// Research chapters and unfinished research use the bench copying workflow.
/// Returns TRUE when the book may be used as a source for copying.
/obj/item/weapon/book/proc/monk_copy_source_allowed()
	return !page_busy && !istype(src, /obj/item/weapon/book/node_book) && !istype(src, /obj/item/weapon/book/node_compendium) && !length(research_chapters) && !length(research_progress) && !length(research_bills) && !length(research_recollected)

/// Returns TRUE when the book is a blank one that can receive a copy.
/obj/item/weapon/book/proc/monk_copy_blank()
	return !unique && !page_busy && !author && !title && !dat && !length(written_pages) && !length(drawings) && !length(research_chapters) && !length(research_progress) && !length(research_bills) && !length(research_recollected) && !store && !length(contents)

// Whether players may write their own pages in this book. Ordinary books
// and recipe manuals take notes; sealed books (holy books, skill scrolls) do not.
/// Returns TRUE when notes can be held in the book.
/obj/item/weapon/book/proc/can_hold_notes()
	return !unique

/obj/item/weapon/book/attack_self(var/mob/user as mob)
	if (dat || length(drawings))
		user.examinate(src)
		return
	else
		to_chat(user, SPAN_WARNING("This book is completely blank!"))

/obj/item/weapon/book/attackby(obj/item/weapon/W as obj, mob/living/human/user as mob)
	if (istype(W, /obj/item/weapon/book))
		var/obj/item/weapon/book/B = W
		if (user.religious_clergy == "Monks")
			if (!B.monk_copy_blank())
				to_chat(user, SPAN_WARNING("Use a blank book to make a copy; [B] would be consumed."))
				return
			if (!monk_copy_source_allowed())
				to_chat(user, SPAN_WARNING("[src] is busy or contains research that cannot be copied this way."))
				return
			to_chat(user, "You start copying \the [src]...")
			if (do_after(user, 200, src))
				if (QDELETED(src) || !user.Adjacent(src) || user.religious_clergy != "Monks" || !recipe_held(user, B) || !B.monk_copy_blank() || !monk_copy_source_allowed())
					return
				to_chat(user, "You finish copying \the [src].")
				accolade_meet_mob(user, "copyist")
				if (istype(src, /obj/item/weapon/book) && !istype(src, /obj/item/weapon/book/holybook) && !istype(src, /obj/item/weapon/book/research))
					var/obj/item/weapon/book/NC = src
					var/obj/item/weapon/book/NB = new/obj/item/weapon/book(get_turf(user))
					NB.dat = NC.dat
					if (islist(NC.written_pages))
						NB.written_pages = NC.written_pages.Copy()
					NB.due_date = NC.due_date
					NB.author = NC.author
					NB.unique = NC.unique
					NB.title = NC.title
					drawing_set_list(NB, drawings_copy(NC.drawings))
					qdel(B)
				else if (istype(src, /obj/item/weapon/book/holybook))
					var/obj/item/weapon/book/holybook/NC = src
					var/obj/item/weapon/book/holybook/NB = new/obj/item/weapon/book/holybook(get_turf(user))
					NB.author = NC.author
					NB.title = NC.title
					NB.name = NC.name
					NB.desc = NC.desc
					NB.religion = NC.religion
					NB.religion_type = NC.religion_type
					qdel(B)
				else if (istype(src, /obj/item/weapon/book/research))
					var/obj/item/weapon/book/research/NC = src
					var/obj/item/weapon/book/research/NB = new/obj/item/weapon/book/research(get_turf(user))
					NB.author = NC.author
					NB.title = NC.title
					NB.name = NC.name
					NB.desc = NC.desc
					NB.completed = islist(NC.completed) ? NC.completed.Copy() : list()
					NB.k_class = NC.k_class
					NB.k_level = NC.k_level
					NB.styleb = NC.styleb
					NB.icon_state = NC.icon_state
					qdel(B)
	if (flammable && isflamesource(W) && ishuman(user))
		if (user.stat || user.restrained() || user.incapacitated())
			return
		user.visible_message(SPAN_WARNING("[user] holds \the [W] to \the [src] to set it alight."), SPAN_WARNING("You hold \the [W] to \the [src] to set it alight."))
		if (!do_after(user, 40, src))
			return
		if (QDELETED(src) || QDELETED(W) || QDELETED(user) || user.stat || user.restrained() || user.incapacitated() || !flammable || !isflamesource(W) || user.get_active_hand() != W || !within_reach(src, user))
			return
		user.visible_message(SPAN_WARNING("[user] burns \the [src] to ash."), SPAN_WARNING("You burn \the [src] to ash."))
		burn_book(user, "flame", FALSE)
		return
	if (istype(W, /obj/item/weapon/paper) && can_hold_notes() && ishuman(user))
		reinsert_page(user, W)
		return
	if (istype(W, /obj/item/weapon/pen))
		if (!can_hold_notes())
			to_chat(user, "Looks like you can't modify it.")
			return
		// Recipe manuals keep the title of their subject.
		var/list/pen_choices = unique ? list("Contents", "Author") : list("Title", "Contents", "Author")
		if (map && map.book_research_enabled() && can_hold_research())
			pen_choices += "Research chapter"
			pen_choices += "Cipher"
		pen_choices += "Cancel"
		var/choice = player_input(usr, "What would you like to change?", null, null, "anything", pen_choices, FALSE)
		switch(choice)
			if ("Research chapter")
				write_research_chapter(user, W)
			if ("Cipher")
				cipher_menu(user)
			if ("Title")
				if (unique)
					return
				var/newtitle = reject_bad_text(sanitizeSafe(player_input(usr, "Write a new title:", null, null, "text", null, FALSE)))
				if (!newtitle)
					to_chat(usr, "The title is invalid.")
					return
				else
					name = newtitle
					title = newtitle
			if ("Contents")
				var/content = sanitize(player_input(usr, "Write your book's contents:", null, null, "message", null, TRUE), MAX_BOOK_MESSAGE_LEN)
				if (!content)
					to_chat(usr, "The content is invalid.")
					return
				else
					var/t = parsepencode(content, W, user)
					add_written_page(t)
			if ("Author")
				var/newauthor = sanitize(player_input(usr, "Write the author's name:", null, null, "text", null, FALSE))
				if (!newauthor)
					to_chat(usr, "The name is invalid.")
					return
				else
					author = newauthor
			else
				return
	else
		..()

/// Burns this book to ash, firing taboo hooks and optionally dropping a charred fragment on uncontrolled fire.
/obj/item/weapon/book/proc/burn_book(mob/burner = null, cause = "fire", uncontrolled = FALSE)
	if (QDELETED(src))
		return FALSE
	var/turf/T = get_turf(src)
	var/list/chapters = era_record_node_ids()
	if (ismob(loc))
		var/mob/M = loc
		M.drop_from_inventory(src)
	if (burner)
		taboo_on_word_burned(burner, src) // taboo_hooks.dm
	if (uncontrolled && T && islist(chapters) && chapters.len && prob(35))
		var/obj/item/weapon/paper/charred_fragment/F = new(T)
		F.node_id = pick(chapters)
		F.refresh_fragment()
	if (T && cause != "brazier" && cause != "oven")
		new /obj/effect/decal/cleanable/ash(T)
	if (islist(chapters) && chapters.len)
		log_game("Book burned ([cause]): [name] ([jointext(chapters, ", ")])[burner ? " by [key_name(burner)]" : ""].")
	qdel(src)
	return TRUE

/obj/item/weapon/book/fire_act(temperature)
	if (!flammable || QDELETED(src))
		return
	if (prob(27))
		visible_message("<span class='warning'>\The [src] catches fire and burns to ash.</span>")
		if (prob(3))
			new /obj/effect/effect/smoke(loc)
		burn_book(null, "fire", TRUE)

/obj/item/weapon/book/examine(mob/user)
	..()
	if (in_range(user, src) || isghost(user))
		if (!farsight_can_read(user, src))
			return
		show_content(usr)
	else
		to_chat(user, "<span class='notice'>You have to go closer if you want to read it.</span>")
	return

/// Shows the book's contents to user, scrambled for those who cannot read it unless forceshow is set.
/obj/item/weapon/book/proc/show_content(var/mob/user, var/forceshow=0)
	var/display_snapshot
	if (!(istype(user, /mob/living/human) || isghost(user) && !forceshow))
		display_snapshot = stars(dat)
	else
		display_snapshot = dat
	// Optional sealed notes never enter dat, normal pages or copying APIs.
	if (hascall(src, "divine_journal_html"))
		display_snapshot += call(src, "divine_journal_html")(user)
	var/legacy_snapshot = "<HTML><HEAD><TITLE>[title]</TITLE></HEAD><BODY>[display_snapshot]</BODY></HTML>"
	show_drawings(user)
	// Fixed presentation hook keeps isolated base-book fixtures independent.
	if (hascall(src, "present_book_reader") && call(src, "present_book_reader")(user, legacy_snapshot, "[display_snapshot]", "[title]", "[name]"))
		return
	show_browse(user, legacy_snapshot, "window=[name]")
	onclose(user, "[name]")

/obj/item/weapon/book/verb/rename()
	set name = "Rename book"
	set category = null
	set src in usr
	playsound(src,'sound/effects/pen.ogg',40,1)

	var/n_name = sanitizeSafe(player_input(usr, "What would you like to label the book?", "Book Labelling", null, "text", null, FALSE), MAX_NAME_LEN)

	// Relabel the cover, including in carried containers, without changing the book itself.
	if ((loc == usr || loc.loc && loc.loc == usr) && usr.stat == FALSE && n_name)
		set_cover_label(n_name)
		add_fingerprint(usr)
	return


/obj/item/weapon/book/proc/set_cover_label(label)
	name = label

/// Returns the signature to use for user, from pen P if given.
/obj/item/weapon/book/proc/get_signature(var/obj/item/weapon/pen/P, mob/user as mob)
	if (P && istype(P, /obj/item/weapon/pen))
		return P.get_signature(user)
	return (user && user.real_name) ? user.real_name : "Anonymous"

/// Converts the pencode markup in t into HTML, using pen P and user.
/obj/item/weapon/book/proc/parsepencode(var/t, var/obj/item/weapon/pen/P, mob/user as mob)

	t = replacetext(t, "\[center\]", "<center>")
	t = replacetext(t, "\[/center\]", "</center>")
	t = replacetext(t, "\[br\]", "<BR>")
	t = replacetext(t, "\[b\]", "<b>")
	t = replacetext(t, "\[/b\]", "</b>")
	t = replacetext(t, "\[i\]", "<I>")
	t = replacetext(t, "\[/i\]", "</I>")
	t = replacetext(t, "\[u\]", "<U>")
	t = replacetext(t, "\[/u\]", "</U>")
	t = replacetext(t, "\[time\]", "[stationtime2text()]")
	t = replacetext(t, "\[date\]", "[stationdate2text()]")
	t = replacetext(t, "\[large\]", "<font size=\"4\">")
	t = replacetext(t, "\[/large\]", "</font>")
	t = replacetext(t, "\[sign\]", "<font face=\"[signfont]\"><i>[get_signature(P, user)]</i></font>")

	t = replacetext(t, "\[h1\]", "<H1>")
	t = replacetext(t, "\[/h1\]", "</H1>")
	t = replacetext(t, "\[h2\]", "<H2>")
	t = replacetext(t, "\[/h2\]", "</H2>")
	t = replacetext(t, "\[h3\]", "<H3>")
	t = replacetext(t, "\[/h3\]", "</H3>")

	t = replacetext(t, "\[*\]", "<li>")
	t = replacetext(t, "\[hr\]", "<HR>")
	t = replacetext(t, "\[small\]", "<font size = \"1\">")
	t = replacetext(t, "\[/small\]", "</font>")
	t = replacetext(t, "\[list\]", "<ul>")
	t = replacetext(t, "\[/list\]", "</ul>")
	t = replacetext(t, "\[table\]", "<table border=1 cellspacing=0 cellpadding=3 style='border: TRUEpx solid black;'>")
	t = replacetext(t, "\[/table\]", "</td></tr></table>")
	t = replacetext(t, "\[grid\]", "<table>")
	t = replacetext(t, "\[/grid\]", "</td></tr></table>")
	t = replacetext(t, "\[row\]", "</td><tr>")
	t = replacetext(t, "\[cell\]", "<td>")

	t = "<font face=\"[deffont]\" color=[P ? P.colour : "black"]>[t]</font>"

	return t
