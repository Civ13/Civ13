// Personal recipe knowledge is configuration, never durable map state. It only
// applies on Persistence (recipe_knowledge_enabled needs persistence), and is
// on there since the research relaunch (Val, 2026-11-10).
/obj/map_metadata/var/recipe_books = TRUE

/// Returns TRUE when this map has persistence and recipe books both enabled.
/obj/map_metadata/proc/recipe_knowledge_enabled()
	return persistence && recipe_books

/mob/living/human
	var/list/known_recipe_nodes = null
	var/recipe_knowledge_initialized = FALSE

/// Returns TRUE when node_id names a real research node.
/proc/valid_recipe_node_id(node_id)
	return istext(node_id) && length(node_id) && !!get_research_node(node_id)

/// Returns a list of the valid node ids in value.
/proc/clean_recipe_node_ids(value)
	var/list/result = list()
	if (islist(value))
		for (var/node_id in value)
			if (valid_recipe_node_id(node_id))
				result |= node_id
	return result

/// Returns TRUE when this synthetic agent-owned mob needs no personal recipe books.
/mob/living/human/proc/recipe_knowledge_exempt()
	// Agent-controlled Nomads remain subject to faction/era research, but do
	// not need a player's personal book collection. NPC traders are structures.
	// An agent's own lasting character lives as a player does, so it learns as one.
	var/datum/agent_character/C = agent_character_for(src)
	return C?.owner_agent && !C.handover_ckey && !C.lasting() ? TRUE : FALSE

// The chapters H can write down: personal knowledge only, and only subjects
// that are studied and written into books, never the book-only ones.
/// Returns the valid ids of the chapters this mob knows that belong in a book.
/mob/living/human/proc/known_research_ids()
	var/list/result = list()
	if (recipe_knowledge_exempt())
		return result
	for (var/node_id in clean_recipe_node_ids(known_recipe_nodes))
		var/datum/research_node/N = get_research_node(node_id)
		if (N && N.mode != RESEARCH_MODE_BOOK)
			result += node_id
	return result

/// Returns TRUE when this living mob knows the recipe node node_id.
/mob/living/human/proc/knows_recipe_node(node_id)
	return valid_recipe_node_id(node_id) && stat != DEAD && (recipe_knowledge_exempt() || (islist(known_recipe_nodes) && ((node_id in known_recipe_nodes) || (node_id == "lighter_than_air_flight" && ("powered_flight" in known_recipe_nodes)))))

/// Returns TRUE when this mob can currently learn recipe node node_id.
/mob/living/human/proc/can_learn_recipe_node(node_id)
	if (stat != CONSCIOUS || !valid_recipe_node_id(node_id) || !map || !map.recipe_knowledge_enabled())
		return FALSE
	// Book research: a written chapter is the source; the reader only needs
	// the node's groundwork, not any faction's or the world's research.
	if (map.book_research_enabled())
		return knows_research_prereqs(node_id)
	return map.is_node_done(civilization, node_id)

// Studying a chapter teaches only the reader and does not advance the map's
// era directly; imported books still wait on era_loss.dm.
/// Teaches this mob recipe node node_id. Returns FALSE when they cannot learn it.
/mob/living/human/proc/learn_recipe_node(node_id)
	if (!can_learn_recipe_node(node_id))
		return FALSE
	known_recipe_nodes = clean_recipe_node_ids(known_recipe_nodes)
	var/is_new = !(node_id in known_recipe_nodes)
	known_recipe_nodes |= node_id
	recipe_knowledge_initialized = TRUE
	refresh_recipe_knowledge_menus()
	if (is_new)
		player_activity.node_learned(src, node_id)
		accolade_check_knowledge()
	return TRUE

/// Sets up empty recipe knowledge for a brand new body.
/mob/living/human/proc/initialize_recipe_knowledge()
	// Called only for a genuine new body, never during saved construction.
	known_recipe_nodes = list()
	recipe_knowledge_initialized = map && map.recipe_knowledge_enabled()

/// Clears this mob's recipe knowledge.
/mob/living/human/proc/forget_recipe_knowledge()
	known_recipe_nodes = list()
	// A corpse or subsequently revived body must not receive a migration grant.
	recipe_knowledge_initialized = TRUE

/// Migrates an older character to the recipe knowledge system once. Returns FALSE if not needed.
/mob/living/human/proc/migrate_recipe_knowledge()
	if (!map || !map.recipe_knowledge_enabled() || recipe_knowledge_initialized)
		return FALSE
	known_recipe_nodes = list()
	if (stat != DEAD && !map.book_research_enabled())
		for (var/node_id in research_nodes)
			if (valid_recipe_node_id(node_id) && map.is_node_done(civilization, node_id))
				known_recipe_nodes += node_id
	recipe_knowledge_initialized = TRUE
	return TRUE

/mob/living/human/finish_character_knowledge_restoration()
	migrate_recipe_knowledge()

/mob/living/human/persistence_import_fields(list/saved_fields)
	. = ..()
	// Missing marker means legacy, not a newly spawned body. Invalid present
	// markers fail closed rather than reopening the one-time migration grant.
	if ("recipe_knowledge_initialized" in saved_fields)
		recipe_knowledge_initialized = recipe_knowledge_initialized == FALSE ? FALSE : TRUE
	else
		recipe_knowledge_initialized = FALSE
	known_recipe_nodes = clean_recipe_node_ids(known_recipe_nodes)
	if (stat == DEAD)
		forget_recipe_knowledge()

/// Operator hook that turns recipe books on for the map and migrates living humans. Returns TRUE on success.
/obj/map_metadata/proc/activate_recipe_books()
	// Explicit operator integration point. Not called by this feature; a map
	// choosing live activation must snapshot existing bodies before any yield.
	if (!persistence || persistence_save_in_progress || persistence_active_operation)
		return FALSE
	recipe_books = TRUE
	for (var/mob/living/human/H in human_mob_list)
		H.migrate_recipe_knowledge()
	return TRUE

/obj/item/weapon/book/node_book
	name = "recipe manual"
	desc = "A reusable manual for a group of crafting recipes."
	icon = 'icons/obj/library.dmi'
	icon_state = "book2"
	unique = TRUE
	flammable = TRUE
	var/node_id = null
	var/cover_label

/obj/item/weapon/book/node_book/set_cover_label(label)
	..()
	cover_label = label

// Older saves kept the cover only in name. A stock subtype can also have its own initial name.
/obj/item/weapon/book/node_book/proc/saved_cover_label()
	if (cover_label || !name || name == initial(name) || !istext(node_id))
		return cover_label
	var/datum/research_node/N = get_research_node(node_id)
	if (N && name != "[N.name] manual")
		return name

/// Updates the manual's name from its node id. Returns FALSE when the node id is invalid.
/obj/item/weapon/book/node_book/proc/refresh_node_title()
	if (!valid_recipe_node_id(node_id))
		name = "unreadable recipe manual"
		return FALSE
	var/datum/research_node/N = get_research_node(node_id)
	name = cover_label || "[N.name] manual"
	return TRUE

/obj/item/weapon/book/node_book/after_load()
	. = ..()
	if (!valid_recipe_node_id(node_id))
		node_id = null
	else
		cover_label = saved_cover_label()
	refresh_node_title()

/// Creates a book at location holding the recipe node node_id. Returns null if the id is invalid.
/proc/create_node_book(atom/location, node_id)
	if (!location || !valid_recipe_node_id(node_id))
		return null
	var/obj/item/weapon/book/node_book/B = new(location)
	B.node_id = node_id
	B.refresh_node_title()
	return B

// Manuals and compendiums take written notes like any book, but keep their
// subject: their own title stays, and research chapters go in ordinary books.
/obj/item/weapon/book/node_book/can_hold_notes()
	return TRUE

// Offers "Read the notes" next to studying once someone has written in it.
// Returns TRUE when the reader chose to read (or backed out of the choice).
/// Offers user the choice of reading the book's notes or studying it. Returns TRUE when the notes were handled.
/obj/item/weapon/book/proc/offer_notes_reading(mob/user, study_label)
	if (!dat || !user)
		return FALSE
	var/list/choices = list("Read the notes", study_label)
	var/pick = player_input(user, "What will you do with [src]?", "Book", null, "anything", choices, TRUE)
	if (pick == study_label)
		return FALSE
	if (pick == "Read the notes")
		user.examinate(src)
	return TRUE

/obj/item/weapon/book/node_book/attack_self(mob/user)
	if (offer_notes_reading(user, "Study the recipes"))
		return
	var/mob/living/human/H = user
	if (!istype(H) || !H.can_learn_recipe_node(node_id))
		to_chat(user, SPAN_WARNING("You cannot study this manual beyond your faction or era's research."))
		return
	if (H.knows_recipe_node(node_id))
		to_chat(H, SPAN_NOTICE("You already know the recipes in this manual."))
		return
	if (H.too_dark_to_read())
		return
	var/reading_node = node_id
	H.begin_study_message(reading_node, 600, "[src]")
	if (!H.timed_study(reading_node, 600, src) || QDELETED(src) || node_id != reading_node || !H.Adjacent(src) || H.incapacitated())
		return
	if (H.learn_recipe_node(reading_node))
		to_chat(H, SPAN_NOTICE("You have learned the recipes in [src]. The manual can be used again."))

/// Creates one manual for node_id near a bench or member of faction when the node is first finished.
/obj/map_metadata/proc/produce_first_node_book(faction, node_id)
	if (!recipe_knowledge_enabled() || book_research_enabled())
		return
	// Exactly one copy per transition to DONE, not one per member or callback.
	for (var/obj/structure/research_bench/B in research_benches)
		if (B.faction == faction && get_turf(B) && !istype(B, /obj/structure/research_bench/adminbench))
			create_node_book(get_turf(B), node_id)
			return
	for (var/mob/living/human/H in human_mob_list)
		if (H.civilization == faction && H.stat != DEAD && get_turf(H))
			create_node_book(get_turf(H), node_id)
			return
