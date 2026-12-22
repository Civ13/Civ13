// The working parts of buried sites (buried_sites.dm): things to turn, pull or
// crank, the gates and lamps they work, standing water, bad air, and traps
// beyond the tomb's.
//
// - A plan names its working things in works: working one opens the gates and
//   lights the lamps it is joined to, and dries or airs the cells of the letters
//   it lists. What has been worked is kept on the steps like any opened cell.
// - Water is the flooded passage of the rock storeys (storey_rock_floods.dm): it
//   is waded, it chokes where it reaches the ceiling, and a cellar pump or a
//   bucket takes it out as well as the site's own sluice does.
// - Bad air is the mines' damp (mine_damp.dm), so a safety lamp, a canary or a
//   mine fan answers it here as in any gallery.
//
// Like every piece of a site these are never saved and go when it closes.

//////// Water and air ////////

/// Fills the wet cells of P and the cells of bad air, unless they were drained or aired before.
/obj/structure/loft_stairs/buried/proc/lay_water_and_air(datum/buried_plan/P, turf/X)
	for (var/y in 0 to P.rows.len - 1)
		for (var/x in 0 to P.width() - 1)
			var/letter = P.letter(x, y)
			if (done && done[letter])
				continue
			var/share = P.water ? P.water[letter] : null
			if (share)
				var/obj/structure/cave_floodwater/buried/W = new(buried_cell_turf(P, X, x, y, flip))
				W.desc = P.water_desc
				W.fill(water_passage(letter), storey, share)
				pieces += W
			var/air = P.bad_air ? P.bad_air[letter] : null
			if (air)
				pieces += new /obj/effect/mine_damp/buried(buried_cell_turf(P, X, x, y, flip), air, storey)

/// Returns the id of the water over the cells of letter.
/obj/structure/loft_stairs/buried/proc/water_passage(letter)
	return "buried [x],[y],[z] [letter]"

/// Dries and airs the cells of letter.
/obj/structure/loft_stairs/buried/proc/clear_letter(letter)
	if (!done)
		done = list()
	done[letter] = TRUE
	var/list/wet = rock_flood_tiles(water_passage(letter))
	for (var/obj/structure/cave_floodwater/W in wet.Copy())
		pieces -= W
		qdel(W)
	var/datum/buried_plan/P = buried_plan(plan_id)
	for (var/obj/effect/mine_damp/buried/D in pieces.Copy())
		var/cell_x = P.entry_x + (D.x - x) * (flip ? -1 : 1)
		if (P.letter(cell_x, P.entry_y - (D.y - y)) == letter)
			pieces -= D
			qdel(D)
	laid = pieces.len

/// Notes which waters have been pumped or bailed dry, so that a restart does not bring them back.
/obj/structure/loft_stairs/buried/proc/note_dry_water()
	var/datum/buried_plan/P = buried_plan(plan_id)
	if (!P || !P.water)
		return
	for (var/letter in P.water)
		if (!(done && done[letter]) && !length(rock_flood_tiles(water_passage(letter))))
			clear_letter(letter)

/obj/structure/cave_floodwater/buried
	name = "dark water"
	should_save = FALSE

/// Joins this tile to passage id on storey, filled to share.
/obj/structure/cave_floodwater/buried/proc/fill(id, on_storey, share)
	passage = id
	volume = round(initial(volume) * share, 1)
	storey_fitting_put(on_storey)
	// Wading water lies under what stands in it; water to the ceiling covers it.
	if (share < 1)
		layer -= 0.01
	flood_register()
	update_icon()

// Air sealed in for good does not clear by itself.
/obj/effect/mine_damp/buried/New()
	..()
	expires = INFINITY

//////// Things to work ////////

/obj/structure/buried_piece/works/attack_hand(mob/living/human/user)
	if (!istype(user) || !Adjacent(user) || busy || !in_site || in_site.closing)
		return
	if (in_site.cell_done(cell_x, cell_y))
		to_chat(user, SPAN_NOTICE("It has turned as far as it will go."))
		return
	var/datum/buried_plan/P = buried_plan(in_site.plan_id)
	var/list/work = P.works[piece]
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] puts their weight against \the [src]."), SPAN_NOTICE("You put your weight against \the [src]..."))
	playsound(get_turf(src), 'sound/effects/lever.ogg', 60, TRUE)
	var/ok = do_after(user, work[1] SECONDS, src)
	busy = FALSE
	if (!ok || QDELETED(src) || !in_site || in_site.closing || in_site.cell_done(cell_x, cell_y))
		return
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	log_game("[key_name(user)] worked [name] in the buried site at [in_site.x],[in_site.y],[in_site.z].")
	visible_message(SPAN_NOTICE(work[2]))
	in_site.work_done(work)

/obj/structure/buried_piece/works/was_done()
	if (after_state)
		icon_state = after_state

/// Does what working a thing does: the letters of work are dried and aired, and the pieces of its keys opened or lit.
/obj/structure/loft_stairs/buried/proc/work_done(list/work)
	for (var/i in 3 to work.len)
		var/target = work[i]
		if (length(target) == 1)
			clear_letter(target)
			continue
		for (var/obj/structure/buried_piece/B in pieces.Copy())
			if (B.piece == target && !cell_done(B.cell_x, B.cell_y))
				cell_mark(B.cell_x, B.cell_y)
				B.was_done()

// Stands in a doorway and lets light through, but no one until it is worked open.
/obj/structure/buried_piece/gate/was_done()
	density = FALSE
	if (after_state)
		icon_state = after_state
	name = "open [initial(name) == name ? "gate" : name]"
	desc = "It stands open."

/obj/structure/buried_piece/gate/attack_hand(mob/user)
	if (density)
		to_chat(user, SPAN_NOTICE("It won't move by hand, so something nearby must work it."))

// Lit by a site's own current, not by a flame.
/obj/structure/buried_piece/brazier/lamp
	reach = 4
	glow = "#FFE9B0"

/obj/structure/buried_piece/brazier/lamp/was_done()
	light_up()

/obj/structure/buried_piece/brazier/lamp/attackby(obj/item/W, mob/user)
	attack_hand(user)
	return TRUE

/obj/structure/buried_piece/brazier/lamp/attack_hand(mob/user)
	if (!light_range)
		to_chat(user, SPAN_NOTICE("The bulb is whole, but there is no current."))

//////// Shut ways ////////

// A doorway walled up later than the wall it stands in. It shows to anyone who looks.
/obj/structure/rock_face/buried/blocked/walled_up
	clear_time = 300

/obj/structure/rock_face/buried/blocked/walled_up/wall_look(datum/buried_plan/P)
	var/list/look = P.wall_look_at(cell_x, cell_y)
	icon = 'icons/turf/walls.dmi'
	icon_state = "[look[1]][wall_joins(P)]"
	color = null
	name = look[2]
	desc = "The stones here are smaller than the rest and the mortar is paler. Someone walled up a doorway. It can be broken through by hand, or faster with a pickaxe or a crowbar."
	overlays += image('icons/turf/walls.dmi', "cracks3")

// Heavy planks set across a doorway.
/obj/structure/rock_face/buried/blocked/planks
	clear_time = 200

/obj/structure/rock_face/buried/blocked/planks/wall_look(datum/buried_plan/P)
	icon = 'icons/turf/walls.dmi'
	icon_state = "oldwood[wall_joins(P)]"
	color = null
	name = "planked doorway"
	desc = "Split oak planks as thick as a hand, pegged across the way and packed with clay. They can be prised out by hand, or faster with a crowbar, a shovel or a pickaxe."

// A steel door rusted into its frame.
/obj/structure/rock_face/buried/blocked/steel_door
	clear_time = 400

/obj/structure/rock_face/buried/blocked/steel_door/wall_look(datum/buried_plan/P)
	icon = 'icons/obj/civil_defence.dmi'
	icon_state = "blast_door"
	color = null
	name = "rusted steel door"
	desc = "A thick steel door, rusted into its frame. The wheel still turns a little. It can be worked open by hand, or faster with a crowbar."

//////// More traps ////////

// A roof timber rotted through. A prop under it holds it up.
/obj/structure/buried_piece/trap/slab/beam
	safe_state = "debris3"
	safe_name = "roof timber"
	safe_desc = "It has come down as far as it is going to."
	fall_seen = "A rotten roof timber gives way over %WHO%!"
	fall_felt = "A roof timber gives way and earth and stone come down on you!"
	wedge_text = "A piece of wood would prop it."
	wedged_text = "You set a prop under the timber."
	touch_text = "It creaks when you touch it. A piece of wood would prop it."

// A grenade on a wire. It is seen by anyone who looks down, and cut with any blade or cutters.
/obj/structure/buried_piece/trap/wire
	var/set_to_blow = TRUE

/obj/structure/buried_piece/trap/wire/was_done()
	set_to_blow = FALSE
	icon_state = after_state
	name = "cut wire"
	desc = "A length of wire, tied to nothing."

/obj/structure/buried_piece/trap/wire/stepped_on(mob/living/human/H)
	if (!set_to_blow)
		return
	if (H.m_intent == "walk" && !H.lying)
		to_chat(H, SPAN_WARNING("You see a wire at ankle height and step over it."))
		return
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	var/turf/T = get_turf(src)
	playsound(T, 'sound/effects/Explosion1.ogg', 80, TRUE)
	H.visible_message(SPAN_DANGER("[H] trips a wire and a grenade goes off!"), SPAN_DANGER("Your foot catches a wire and a grenade goes off!"))
	for (var/mob/living/L in range(2, T))
		if (storey_of(L) != in_site.storey)
			continue
		var/dist = get_dist(L, T)
		L.apply_damage(round(40 / (dist + 1)), BRUTE, pick("l_leg", "r_leg", "groin"), L.run_armor_check("groin", "bomb"), used_weapon = "a grenade")
		L.Weaken(3 - dist)

/obj/structure/buried_piece/trap/wire/attackby(obj/item/W, mob/user)
	if (!set_to_blow || !ishuman(user))
		return TRUE
	if (!is_tool(W, TOOL_WIRECUTTER) && !W.sharp && !W.edge)
		to_chat(user, SPAN_NOTICE("Wirecutters or any blade would cut it."))
		return TRUE
	if (!do_after(user, 30, src) || QDELETED(src) || !set_to_blow)
		return TRUE
	in_site.cell_mark(cell_x, cell_y)
	was_done()
	to_chat(user, SPAN_NOTICE("You hold the wire still and cut it."))
	return TRUE

/obj/structure/buried_piece/trap/wire/attack_hand(mob/user)
	if (set_to_blow)
		to_chat(user, SPAN_WARNING("The wire is tied to the pin of a grenade. Wirecutters or any blade would cut it."))

//////// Old books ////////

// An old book is written in the language of the people who left it, so it takes
// someone who reads that language, or a translation copied out by hand
// (research_tree/book_language.dm).
/// Makes an old book called title at T, with a chapter of learning written in tongue where research is kept in books.
/proc/buried_book(turf/T, title, tongue, text)
	var/obj/item/weapon/book/B = new(T)
	B.name = title
	B.title = title
	B.desc = text
	if (map && map.book_research_enabled())
		var/id = buried_book_subject()
		if (id)
			B.add_research_chapter(id, FALSE, null, tongue)
	return B

/// Returns the id of a subject an old book of this land may teach: nothing past the land's age, and nothing that starts a new one.
/proc/buried_book_subject()
	var/list/ids = list()
	var/list/new_ages = era_capstone_tiers()
	for (var/id in research_nodes)
		var/datum/research_node/N = research_nodes[id]
		if (N.era_tier > map.ordinal_age || research_node_dormant(N) || (id in new_ages))
			continue
		ids += id
	return ids.len ? pick(ids) : null

// A drain shaft in the floor of a cistern, out of sight under the water.
/obj/structure/buried_piece/trap/pit/drain
	deep = 10

/obj/structure/buried_piece/trap/pit/drain/was_done()
	covered = FALSE
	name = "drain shaft"
	desc = "A shaft in the floor for letting the water out. Walk, don't run, to climb down and out of it unhurt."
