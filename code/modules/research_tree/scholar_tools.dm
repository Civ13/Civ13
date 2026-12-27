// Scholar profession: era writing tools (book research).
//
// A researcher must hold a writing tool for the bench to progress, and
// writing or copying a chapter needs a pencil or pen. Better tools work
// faster: the rate multiplies research progress and divides writing time.
//
//   writing slate and chalk  1.0   research only (it can't write into books)
//   pencil                   1.0
//   crayon                   0.5
//   quill / pen              1.25
//   expensive pen            1.5

/obj/item/weapon/writing_slate
	name = "writing slate"
	desc = "A slab of slate in a wooden frame, with a stick of chalk. Scholars work out their sums on it at a research bench. It can't write into books."
	icon = 'icons/obj/scholar_tools.dmi'
	icon_state = "writing_slate"
	item_state = "paper"
	w_class = ITEM_SIZE_SMALL
	force = 3
	throwforce = 3

// How quickly I lets its holder research (0 if it isn't a writing tool).
/// Returns the research writing speed rate of item I, such as a pen or slate, or 0 when unusable.
/proc/scholar_tool_rate(obj/item/I)
	if (istype(I, /obj/item/weapon/writing_slate))
		return 1
	if (!istype(I, /obj/item/weapon/pen))
		return 0
	if (istype(I, /obj/item/weapon/pen/crayon))
		return 0.5
	if (istype(I, /obj/item/weapon/pen/fancy))
		return 1.5
	if (istype(I, /obj/item/weapon/pen/pencil))
		return 1
	return 1.25

// How quickly P writes chapters into books (0 if it can't).
/// Returns the writing rate of pen P, or 0 when P is not a pen.
/proc/scholar_pen_rate(obj/item/P)
	return istype(P, /obj/item/weapon/pen) ? scholar_tool_rate(P) : 0

// The best research tool in either hand.
/// Returns the best research tool rate among the held items.
/mob/living/human/proc/research_tool_rate()
	return max(scholar_tool_rate(l_hand), scholar_tool_rate(r_hand))

// The best pen or pencil in either hand, or null.
/// Returns the best writing pen held in either hand, or null.
/mob/living/human/proc/held_writing_pen()
	var/obj/item/weapon/pen/best = null
	for (var/obj/item/weapon/pen/P in list(l_hand, r_hand))
		if (!best || scholar_pen_rate(P) > scholar_pen_rate(best))
			best = P
	return best

// Writing or copying time for a chapter of era tier, with pen P, by writer
// (a writing desk beside them speeds it up too).
/// Returns the time to write a book of tier with pen P, shortened by the writer's desk.
/proc/scholar_write_time(tier, obj/item/P, mob/living/human/writer = null)
	var/rate = scholar_pen_rate(P)
	if (rate <= 0)
		rate = 1
	if (istype(writer))
		rate *= writer.scholar_desk_rate()
	return round(BOOK_WRITE_TIME(tier) / rate)

// ------------------------------------------------------------
// Workplaces: the writing desk and the library
// ------------------------------------------------------------

// Studying, writing and copying beside a fastened writing desk go faster.
#define SCHOLAR_DESK_RATE 1.25
// Bookcases this close to a research bench make a library.
#define LIBRARY_REACH 3
// Each relevant chapter shelved nearby speeds research, up to the cap.
#define LIBRARY_CHAPTER_BONUS 0.1
#define LIBRARY_MAX_BONUS 0.5

/obj/structure/writing_desk
	name = "writing desk"
	desc = "A sturdy desk for reading and writing. Studying, writing and copying chapters go faster beside it."
	icon = 'icons/obj/structures.dmi'
	icon_state = "good_desk"
	anchored = TRUE
	density = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/writing_desk/attackby(obj/item/W, mob/living/human/user)
	if (is_tool(W, TOOL_WRENCH))
		toggle_anchor(user)
		return
	if (is_tool(W, TOOL_HAMMER))
		playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
		to_chat(user, SPAN_NOTICE("You begin dismantling \the [src]."))
		if (do_after(user, 25, src) && !QDELETED(src))
			to_chat(user, SPAN_NOTICE("You dismantle \the [src]."))
			new /obj/item/stack/material/woodplank(get_turf(src))
			qdel(src)
		return
	return ..()

/// Returns TRUE when an anchored writing desk is next to this human.
/mob/living/human/proc/at_writing_desk()
	for (var/obj/structure/writing_desk/D in range(1, src))
		if (D.anchored)
			return TRUE
	return FALSE

/// Returns the speed multiplier for scholarly work, higher at a writing desk.
/mob/living/human/proc/scholar_desk_rate()
	return at_writing_desk() ? SCHOLAR_DESK_RATE : 1

// Studying a chapter of era tier, at a desk or not. With node_id, a field of
// study or the Autistic trait can change it too (study_fields.dm).
/// Returns the Monk tradition study/transcription speed multiplier.
/mob/living/human/proc/monk_study_speed_mult()
	return religious_clergy == "Monks" ? 1.3 : 1

/// Returns the time this human needs to study a book of tier, adjusted by traits, desk and node.
/mob/living/human/proc/scholar_study_time(tier, node_id = null)
	var/mult = trait_study_time_mult()
	if (node_id)
		mult *= study_field_study_mult(node_discipline(node_id)) * autistic_study_mult(node_id) * knowledge_study_mult(node_id)
	return round(BOOK_STUDY_TIME(tier) * mult / (scholar_desk_rate() * recluse_rate() * offering_learning_m(TRUE) * monk_study_speed_mult())) // faith_offering.dm: Offering rank and an heir's blessing

// Research speed from a library: distinct chapters on the node's groundwork or
// in its discipline, in books on bookcases near the bench.
/// Returns chapters in nearby bookcases that relate to node_id by prerequisite or discipline.
/obj/structure/research_bench/proc/library_chapters(node_id)
	var/list/relevant = list()
	var/datum/research_node/N = get_research_node(node_id)
	if (!N)
		return relevant
	var/discipline = node_discipline(node_id)
	for (var/obj/structure/bookcase/C in range(LIBRARY_REACH, src))
		for (var/obj/item/weapon/book/B in C.contents)
			for (var/chapter in B.research_chapter_list())
				if (chapter != node_id && ((N.prereqs && (chapter in N.prereqs)) || node_discipline(chapter) == discipline))
					relevant |= chapter
	return relevant

/// Returns the research rate multiplier the nearby library gives for node_id.
/obj/structure/research_bench/proc/library_rate(node_id)
	var/list/relevant = library_chapters(node_id)
	return 1 + min(LIBRARY_MAX_BONUS, relevant.len * LIBRARY_CHAPTER_BONUS)

// ------------------------------------------------------------
// Consumables and light
// ------------------------------------------------------------

// Supplies fed to the bench, per discipline (saved as text: "discipline=points;...").
/obj/structure/research_bench/var/research_supplies = ""

/// Parses the bench's stored supplies into a map of discipline to points, capped at the supply limit.
/obj/structure/research_bench/proc/supply_map()
	var/list/out = list()
	for (var/entry in splittext(research_supplies, ";"))
		var/list/parts = splittext(entry, "=")
		if (parts.len != 2 || !(parts[1] in scholar_disciplines))
			continue
		var/points = text2num(parts[2])
		if (isnum(points) && points > 0)
			out[parts[1]] = min(SCHOLAR_SUPPLY_CAP, round(points))
	return out

/// Stores the supplies map back into the bench's supply text.
/obj/structure/research_bench/proc/set_supply_map(list/supplies)
	var/list/parts = list()
	for (var/discipline in supplies)
		if (supplies[discipline] > 0)
			parts += "[discipline]=[supplies[discipline]]"
	research_supplies = jointext(parts, ";")

/// Returns the supply points the bench holds for discipline.
/obj/structure/research_bench/proc/supply_points(discipline)
	var/list/supplies = supply_map()
	return supplies[discipline] || 0

// Supply points one unit of I is worth to research in discipline (0 if none).
/// Returns the supply value of item I for practising discipline, or 0 when it is not useful.
/proc/scholar_supply_value(obj/item/I, discipline)
	switch (discipline)
		if ("mathematics")
			if (istype(I, /obj/item/weapon/paper) && blank_writing_sheet(I))
				return 5
		if ("engineering")
			if (istype(I, /obj/item/stack/material))
				return 2
		if ("natural_science")
			if (istype(I, /obj/item/stack/ore))
				return 3
			if (istype(I, /obj/item/stack/material/glass))
				return 2
		if ("medicine")
			if (istype(I, /obj/item/stack/medical))
				return 3
			if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/grown))
				return 2
		if ("agriculture")
			if (istype(I, /obj/item/stack/farming/seeds))
				return 2
			if (istype(I, /obj/item/weapon/reagent_containers/food/snacks/grown))
				return 2
		if ("military")
			if (istype(I, /obj/item/ammo_casing))
				return 3
			if (istype(I, /obj/item/stack/ammopart))
				return 2
	return 0

// What feeds research in each discipline, for examine and the bench screen.
/// Returns text naming the supplies used when practising discipline.
/proc/scholar_supply_text(discipline)
	switch (discipline)
		if ("mathematics")
			return "blank paper, papyrus or parchment, loose or in a bundle"
		if ("engineering")
			return "wood, stone or metal"
		if ("natural_science")
			return "ore or glass"
		if ("medicine")
			return "bandages, medicine or herbs"
		if ("agriculture")
			return "seeds or produce"
		if ("military")
			return "ammunition or ammunition parts"
	return "nothing"

/// Deposits W into the bench's shared stock, preferring the selected discipline if it uses W.
/obj/structure/research_bench/proc/feed_research_supply(obj/item/W, mob/living/human/user)
	if (!istype(W) || QDELETED(W))
		return FALSE
	if (istype(W, /obj/item/weapon/paper_bundle))
		return feed_research_bundle(W, user, "mathematics")
	var/list/supplies = supply_map()
	var/discipline = assigned_node ? node_discipline(assigned_node) : null
	var/value = scholar_supply_value(W, discipline)
	if (value <= 0)
		// Idle benches accept useful items. For a material used by several subjects,
		// pick the first compatible shelf with space; never credit one item twice.
		for (var/candidate in scholar_disciplines)
			var/candidate_value = scholar_supply_value(W, candidate)
			if (candidate_value <= 0)
				continue
			var/fits = (supplies[candidate] || 0) + candidate_value <= SCHOLAR_SUPPLY_CAP
			if (value <= 0 || fits)
				discipline = candidate
				value = candidate_value
			if (fits)
				break
	if (value <= 0)
		return FALSE
	var/have = supplies[discipline] || 0
	var/space = floor((SCHOLAR_SUPPLY_CAP - have) / value)
	if (space < 1)
		to_chat(user, SPAN_WARNING("The bench has no room for another unit of [scholar_disciplines[discipline]] supplies."))
		return TRUE
	var/units = 1
	if (istype(W, /obj/item/stack))
		var/obj/item/stack/S = W
		units = min(space, S.amount)
		if (units < 1 || !S.use(units))
			return TRUE
	else
		if (W.loc == user)
			user.remove_from_mob(W)
		qdel(W)
	supplies[discipline] = have + units * value
	set_supply_map(supplies)
	to_chat(user, SPAN_NOTICE("You set out supplies for [scholar_disciplines[discipline]] research ([supplies[discipline]]/[SCHOLAR_SUPPLY_CAP])."))
	book_refresh_ui()
	return TRUE

// Blank sheets from a bundle, one at a time until the bench is full.
/// Feeds the blank sheets of bundle B from user into the bench's supplies for discipline. Returns TRUE when handled.
/obj/structure/research_bench/proc/feed_research_bundle(obj/item/weapon/paper_bundle/B, mob/living/human/user, discipline)
	var/list/sheets = bundle_blank_sheets(B)
	if (!sheets.len || scholar_supply_value(sheets[1], discipline) <= 0)
		return FALSE
	var/list/supplies = supply_map()
	var/have = supplies[discipline] || 0
	var/used = 0
	for (var/obj/item/weapon/paper/P in sheets)
		var/value = scholar_supply_value(P, discipline)
		if (value <= 0)
			continue
		if (have + value > SCHOLAR_SUPPLY_CAP)
			break
		if (!bundle_release_sheet(B, P))
			continue
		qdel(P)
		have += value
		used++
	if (!used)
		to_chat(user, SPAN_WARNING("The bench has no room for another blank sheet."))
		return TRUE
	supplies[discipline] = have
	set_supply_map(supplies)
	to_chat(user, SPAN_NOTICE("You set out [used] blank sheet\s for [scholar_disciplines[discipline]] research ([have]/[SCHOLAR_SUPPLY_CAP])."))
	book_refresh_ui()
	return TRUE

// Uses one supply point per interval of work for node_id's discipline; the
// rate this tick runs at (part supplied, part not when the points run out).
/// Uses supplies for node_id's discipline over intervals and returns the resulting rate multiplier.
/obj/structure/research_bench/proc/use_research_supply(node_id, intervals = 1)
	if (map?.book_research_enabled())
		return 1
	var/discipline = node_discipline(node_id)
	var/list/supplies = supply_map()
	var/have = supplies[discipline] || 0
	if (have < 1)
		return SCHOLAR_UNSUPPLIED_RATE
	var/needed = max(1, round(intervals))
	var/used = min(have, needed)
	supplies[discipline] -= used
	set_supply_map(supplies)
	return (used + (needed - used) * SCHOLAR_UNSUPPLIED_RATE) / needed

/// Returns TRUE when the bench is lit well enough to read and write research.
/obj/structure/research_bench/proc/research_lit()
	var/turf/T = get_turf(src)
	return T && T.storey_lumcount(src) >= SCHOLAR_MIN_LIGHT

// ------------------------------------------------------------
// Instruments
// ------------------------------------------------------------

// From the Imperial Age (SCHOLAR_INSTRUMENT_TIER) a node needs its
// discipline's instrument at the bench: on the bench's tile or next to it, or
// in a researcher's hands. Most are made by other professions.

/obj/item/weapon/abacus
	name = "abacus"
	desc = "A wooden frame of beads on rods for reckoning sums. Advanced Basic Mathematics research needs one at the bench."
	icon = 'icons/obj/scholar_tools.dmi'
	icon_state = "abacus"
	item_state = "paper"
	w_class = ITEM_SIZE_NORMAL
	force = 4
	throwforce = 4

/obj/item/weapon/drafting_set
	name = "drafting set"
	desc = "A set square, dividers and a drawing board for technical drawings. Advanced Engineering research needs one at the bench."
	icon = 'icons/obj/scholar_tools.dmi'
	icon_state = "drafting_set"
	item_state = "paper"
	w_class = ITEM_SIZE_SMALL
	force = 3
	throwforce = 3

// Item types that serve as each discipline's instrument.
/// Returns the list of instrument types that count for discipline.
/proc/scholar_instrument_types(discipline)
	switch (discipline)
		if ("mathematics")
			return list(/obj/item/weapon/abacus)
		if ("engineering")
			return list(/obj/item/weapon/drafting_set)
		if ("natural_science")
			return list(/obj/item/weapon/reagent_containers/glass/beaker, /obj/item/glass_jar)
		if ("medicine")
			return list(/obj/item/weapon/surgery/scalpel)
		if ("agriculture")
			return list(/obj/item/weapon/plough)
		if ("military")
			return list(/obj/item/weapon/cartography_map)
	return list()

/// Returns text naming the instrument needed for discipline.
/proc/scholar_instrument_text(discipline)
	switch (discipline)
		if ("mathematics")
			return "an abacus"
		if ("engineering")
			return "a drafting set"
		if ("natural_science")
			return "glassware (a beaker or glass jar)"
		if ("medicine")
			return "a scalpel"
		if ("agriculture")
			return "a plough"
		if ("military")
			return "a map"
	return "nothing"

/// Returns TRUE when research node node_id needs an instrument to study.
/proc/node_needs_instrument(node_id)
	var/datum/research_node/N = get_research_node(node_id)
	return N && N.era_tier >= SCHOLAR_INSTRUMENT_TIER

/// Returns TRUE when item I is an instrument for discipline.
/proc/is_scholar_instrument(obj/item/I, discipline)
	for (var/path in scholar_instrument_types(discipline))
		if (istype(I, path))
			return TRUE
	return FALSE

// Whether node_id's instrument is at the bench (or held by researcher).
/// Returns TRUE when node_id needs no instrument, or a suitable instrument is near the bench or in researcher's hands.
/obj/structure/research_bench/proc/has_research_instrument(node_id, mob/living/human/researcher = null)
	if (!node_needs_instrument(node_id))
		return TRUE
	var/discipline = node_discipline(node_id)
	for (var/obj/item/I in range(1, src))
		if (is_scholar_instrument(I, discipline))
			return TRUE
	if (istype(researcher) && (is_scholar_instrument(researcher.l_hand, discipline) || is_scholar_instrument(researcher.r_hand, discipline)))
		return TRUE
	return FALSE

// ------------------------------------------------------------
// Tutoring
// ------------------------------------------------------------

// Someone next to student who knows node_id and can teach it right now.
/// Returns an adjacent conscious human who knows node_id and can tutor this one, or null.
/mob/living/human/proc/find_tutor(node_id)
	for (var/mob/living/human/T in range(1, src))
		if (storey_out_of_reach(src, T))
			continue
		if (T == src || T.stat != CONSCIOUS || T.incapacitated() || !T.research_presence())
			continue
		if (T.knows_recipe_node(node_id))
			return T
	return null

// Menacing tutors put students on edge, so their help counts for less.
/// Returns the tutoring rate of this human.
/mob/living/human/proc/tutor_rate()
	return find_trait("Menacing") ? 1.25 : SCHOLAR_TUTOR_RATE

/// Returns TRUE when this human can still tutor student in node_id.
/mob/living/human/proc/still_tutoring(mob/living/human/student, node_id)
	return student && !QDELETED(src) && stat == CONSCIOUS && !incapacitated() && within_reach(src, student) && knows_recipe_node(node_id)

// ------------------------------------------------------------
// Apprentices
// ------------------------------------------------------------

// The master's identity, saved on the apprentice's body. It names a character,
// not an account, and ends when either of them dies.
/mob/living/human/var/scholar_master = null
// A life in this region, shared only with the local transfer agent on escrow.
// The existing account:name record remains the label and supports older saves.
/mob/living/human/var/scholar_life_id = null
/mob/living/human/var/scholar_master_life_id = null

/mob/living/human/proc/ensure_scholar_life_id()
	if(!scholar_life_id)
		scholar_life_id = md5("scholar|[world.realtime]|[rand(1, 1000000000)]|\ref[src]")
	return scholar_life_id

// Resolve legacy links only while their current name has a unique claimant.
// Once bound to a life, a name or an owner slot can never reassign the link.
/mob/living/human/proc/local_scholar_master()
	if(!istext(scholar_master)) return null
	var/split = findtext(scholar_master, ":")
	if(!split) return null
	var/account = copytext(scholar_master, 1, split)
	var/character_name = copytext(scholar_master, split + 1)
	var/mob/living/human/found
	for(var/mob/living/human/M in human_mob_list)
		if(M == src || QDELETED(M)) continue
		if(scholar_master_life_id)
			if(M.scholar_life_id != scholar_master_life_id) continue
		else
			// A sleeping player's live ckey may be empty. Their saved slot
			// retains the account used when the original link was made.
			if(account != (M.ckey || "npc") && account != owner_key_account(M.persistence_owner_ckey)) continue
			if(M.real_name != character_name)
				if(M.answers_to_name(character_name)) return null
				continue
		if(found || M.stat == DEAD) return null
		found = M
	return found

/// Returns the identity text used to recognise this scholar across saves.
/mob/living/human/proc/scholar_identity(character_name = real_name)
	return "[ckey ? ckey : "npc"]:[character_name]"

// Apprentices store their master's account and name. Update the existing
// record while we still know which character held that name, before it can
// be taken by someone else. A fresh body's revival snapshot carries it too.
/mob/living/human/proc/rename_scholar_links(old_name)
	var/old_identity = scholar_identity(old_name)
	var/new_identity = scholar_identity()
	for (var/mob/living/human/apprentice in human_mob_list)
		if (apprentice.scholar_master_life_id ? apprentice.scholar_master_life_id == scholar_life_id : apprentice.scholar_master == old_identity)
			apprentice.scholar_master = new_identity
		if (apprentice.revival_scholar_master_life_id ? apprentice.revival_scholar_master_life_id == scholar_life_id : apprentice.revival_scholar_master == old_identity)
			apprentice.revival_scholar_master = new_identity

/// Returns TRUE when this human is the apprentice of master.
/mob/living/human/proc/is_apprentice_of(mob/living/human/master)
	if(!istype(master) || master == src || !istext(scholar_master)) return FALSE
	if(scholar_master_life_id) return scholar_master_life_id == master.scholar_life_id
	return scholar_master == master.scholar_identity()

/// Returns how many living apprentices this human has.
/mob/living/human/proc/scholar_apprentice_count()
	var/count = 0
	for (var/mob/living/human/H in human_mob_list)
		if (H.stat != DEAD && H.is_apprentice_of(src))
			count++
	return count

// Whether this character's master stands close by.
/// Returns TRUE when this human's master is within apprenticeship reach.
/mob/living/human/proc/master_nearby()
	if (!istext(scholar_master))
		return FALSE
	for (var/mob/living/human/M in range(SCHOLAR_APPRENTICE_REACH, src))
		if (M.stat != DEAD && is_apprentice_of(M))
			return TRUE
	return FALSE

// Binds apprentice to master once both agree. Returns a problem or null.
/// Returns text explaining why apprentice cannot be taken on, or null when they can.
/mob/living/human/proc/scholar_apprentice_problem(mob/living/human/apprentice)
	if (!istype(apprentice) || QDELETED(apprentice) || QDELETED(src) || apprentice == src || apprentice.stat != CONSCIOUS || stat != CONSCIOUS)
		return "They can't become your apprentice now."
	var/turf/teacher_turf = get_turf(src)
	var/turf/apprentice_turf = get_turf(apprentice)
	if (!teacher_turf || !apprentice_turf || teacher_turf.z != apprentice_turf.z || !in_range(src, apprentice))
		return "Stand next to them first."
	if (apprentice.is_apprentice_of(src))
		return "[apprentice] is already your apprentice."
	if (is_apprentice_of(apprentice))
		return "[apprentice] is your own master."
	if (scholar_apprentice_count() >= SCHOLAR_MAX_APPRENTICES)
		return "You already have [SCHOLAR_MAX_APPRENTICES] apprentices."
	return null

/// Checks the world and occupants recorded when an apprenticeship offer started.
/mob/living/human/proc/scholar_offer_current(mob/living/human/apprentice, obj/map_metadata/offer_map, client/teacher_client, had_teacher_client, apprentice_client)
	if (!offer_map || map != offer_map || !map.book_research_enabled() || QDELETED(src) || QDELETED(apprentice))
		return FALSE
	if (client != teacher_client || (had_teacher_client && (!teacher_client || teacher_client.mob != src)))
		return FALSE
	return apprentice_client && control_session(apprentice) == apprentice_client

/// Verb: take a nearby player as an apprentice in scholarship.
/mob/living/human/verb/take_apprentice()
	set name = "Take an apprentice"
	set category = "IC"
	if (!map || !map.book_research_enabled())
		to_chat(src, SPAN_WARNING("Scholars don't take apprentices here."))
		return
	var/obj/map_metadata/offer_map = map
	var/client/teacher_client = client
	var/had_teacher_client = !!teacher_client
	var/list/controllers = list()
	var/list/options = list()
	var/list/agent_choices = list()
	for (var/mob/living/human/H in range(1, src))
		if (storey_out_of_reach(src, H))
			continue
		if (H == src || H.stat != CONSCIOUS || !control_session(H))
			continue
		controllers[H] = control_session(H)
		if (teacher_client)
			// Numbered labels keep same-named characters distinct in the classic picker too.
			var/direction = get_dir(src, H)
			var/position = direction ? "[dir2text(direction)] of you" : "on your tile"
			options += list(picker_option("[options.len + 1]. [H] ([position])", null, null, null, null, H))
		else
			agent_choices["[H]"] = H
	if (!controllers.len)
		to_chat(src, SPAN_WARNING("Stand next to the person you want to teach."))
		return
	var/message = "Who will you take as your apprentice?"
	var/mob/living/human/apprentice
	if (teacher_client)
		apprentice = pick_option(src, message, "Take an apprentice", options)
	else
		var/choice = player_input(src, message, "Take an apprentice", null, "anything", agent_choices, TRUE)
		if (!(choice in agent_choices))
			return
		apprentice = agent_choices[choice]
	if (!apprentice)
		return
	var/apprentice_client = controllers[apprentice]
	if (!scholar_offer_current(apprentice, offer_map, teacher_client, had_teacher_client, apprentice_client))
		return
	var/problem = scholar_apprentice_problem(apprentice)
	if (problem)
		to_chat(src, SPAN_WARNING(problem))
		return
	var/previous_master = apprentice.scholar_master
	var/previous_master_life = apprentice.scholar_master_life_id
	var/answer = player_input(apprentice, "[src] offers to take you as their apprentice. You will learn faster while researching beside them. Accept?", "Apprenticeship", "No", "anything", list("Yes", "No"), TRUE)
	if (!scholar_offer_current(apprentice, offer_map, teacher_client, had_teacher_client, apprentice_client))
		return
	problem = scholar_apprentice_problem(apprentice)
	if (answer != "Yes" || problem)
		to_chat(src, SPAN_WARNING(problem ? problem : "[apprentice] declines."))
		return
	if (apprentice.scholar_master != previous_master || apprentice.scholar_master_life_id != previous_master_life)
		to_chat(src, SPAN_WARNING("[apprentice]'s apprenticeship changed while you were waiting."))
		return
	apprentice.scholar_master = scholar_identity()
	apprentice.scholar_master_life_id = ensure_scholar_life_id()
	to_chat(src, SPAN_NOTICE("[apprentice] is now your apprentice."))
	to_chat(apprentice, SPAN_NOTICE("You are now [src]'s apprentice. Research beside them to learn faster."))

/// Verb: stop being someone's apprentice.
/mob/living/human/verb/leave_apprenticeship()
	set name = "Leave apprenticeship"
	set category = "IC"
	if (!istext(scholar_master))
		to_chat(src, SPAN_WARNING("You aren't anyone's apprentice."))
		return
	scholar_master = null
	scholar_master_life_id = null
	to_chat(src, SPAN_NOTICE("You are no longer an apprentice."))

// Research at a bench: the researcher's apprentices nearby learn by watching,
// and a researcher working beside their own master learns faster.
/// Gives nearby apprentices of researcher a scholarship gain and returns the research multiplier for a master being nearby.
/obj/structure/research_bench/proc/apprentice_research_gain(mob/living/human/researcher, node_id)
	for (var/mob/living/human/A in range(SCHOLAR_APPRENTICE_REACH, src))
		if (storey_out_of_reach(src, A))
			continue
		if (A != researcher && A.stat == CONSCIOUS && A.research_presence() && A.is_apprentice_of(researcher))
			A.gain_scholarship(node_id, SCHOLAR_RESEARCH_GAIN / 2)
	return researcher.master_nearby() ? SCHOLAR_APPRENTICE_GAIN_MULT : 1

// ------------------------------------------------------------
// Titles
// ------------------------------------------------------------

// "Scholar of Engineering" from the character's highest discipline, or null.
/// Returns this human's scholar title from their best discipline, or null when too low.
/mob/living/human/proc/scholar_title()
	var/best = null
	var/best_level = 0
	for (var/discipline in scholar_disciplines)
		var/level = scholar_level(discipline)
		if (level > best_level)
			best = discipline
			best_level = level
	if (!best || best_level < SCHOLAR_TITLE_APPRENTICE)
		return null
	var/rank = "Apprentice"
	if (best_level >= SCHOLAR_TITLE_MASTER)
		rank = "Master"
	else if (best_level >= SCHOLAR_TITLE_SCHOLAR)
		rank = "Scholar"
	return "[rank] of [scholar_disciplines[best]]"

/mob/living/human/examine(mob/user)
	. = ..()
	if (!map || !map.book_research_enabled() || stat == DEAD)
		return
	var/title = scholar_title()
	if (title)
		to_chat(user, SPAN_NOTICE("[src] is known as [copytext(title, 1, 2) == "A" ? "an" : "a"] [title]."))
