// ============================================================
// Air ducts, vent grilles, warm-air furnaces and air handlers (HVAC)
// ------------------------------------------------------------
// Val 2026-12-13: "We need HVAC ventilation, including the kind that can be
// crawled through."
//
// Ducts
// - An air duct is laid from a duct section (/obj/item/hvac_duct_section):
//   use it on your own tile or a tile beside you, a wall included, and it is
//   laid there on the storey you stand on. Ducts join the ducts beside them on
//   their own storey. A riser joins the duct on the same tile one storey up,
//   so a run climbs from a crawlspace or the ground floor up through a house.
// - A crawlway duct is wide enough for a person. Ordinary ducts carry only air.
//   A wrench takes a duct up again and gives its section back.
//
// Vent grilles
// - A vent grille stands over a duct on its own storey, or over a duct in the
//   crawlspace or cellar just below it (a floor register). It is where the
//   air comes out, and where people get into and out of a crawlway.
// - A grille is screwed in place when built. A screwdriver loosens or fastens
//   it. Someone in the duct can kick a fastened grille loose, loudly.
//
// Air units (stand one on a duct tile, on the duct's storey)
// - Warm-air furnace (Steam Power): burns wood, coal or other solid fuel and
//   sends warm air to the nearest HVAC_FURNACE_VENTS grilles on its duct
//   network. No fan: it warms rooms but does not clear smoke.
// - Air handler (Automation): an electric fan unit on the cable grid. Click it
//   to switch it on or off, Alt-click to change its mode: ventilate, heat,
//   cool or auto (heat or cool towards HVAC_TARGET). It serves the nearest
//   HVAC_HANDLER_VENTS grilles. While it runs, its fan thins fire smoke and
//   sweeps damp out of the air within HVAC_CLEAR_REACH tiles of every grille
//   it serves.
// Each grille a unit serves warms or cools the room it opens into, like the
// heat pump (ground_heat.dm): building_room_survey counts the grilles per
// storey (building_room_hvac_survey) and get_temp applies them
// (hvac_room_temperature). One grille serves about HVAC_VENT_TILES tiles of a
// well-insulated room.
//
// Crawling
// - Drag yourself onto a loose grille over a crawlway (or use Crawl Into Duct)
//   to squeeze in. You leave whatever floor you stood on and travel inside the
//   duct: the movement keys crawl along crawlway ducts on that storey, and the
//   up and down buttons climb crawlway risers. People nearby hear the duct
//   rattle as you go, but nobody sees you.
// - Crawl toward a side with no duct at a tile with a grille, or use Climb Out
//   of Duct, to come out through that grille onto its floor.
// - Bulky packs and big bodies don't fit, and nothing is pulled along.
// - A duct taken up or broken while someone is in it lets them out onto its
//   tile.
// Sprites by Fable (icons/obj/hvac.dmi, tests/sprites/create_hvac.py).
// ============================================================

#define HVAC_LAY_TIME 30
#define HVAC_WALL_LAY_TIME 100
#define HVAC_CRAWL_IN_TIME 30
#define HVAC_CRAWL_STEP 6
#define HVAC_CLIMB_STEP 20
#define HVAC_KICK_TIME 60
#define HVAC_SCREW_TIME 20
#define HVAC_VENT_TILES 25
#define HVAC_TARGET 21
#define HVAC_FURNACE_VENTS 6
#define HVAC_HANDLER_VENTS 8
#define HVAC_NETWORK_LIMIT 400
#define HVAC_CLEAR_REACH 3
#define HVAC_SERVE_KEEP 100
#define HVAC_SURVEY_GAP 300
#define HVAC_FURNACE_FUEL_MAX 3600
#define HVAC_FURNACE_BURN 2 // fuel units (seconds of burn) per process tick

// Bumped whenever a duct, grille or unit is laid, taken up or moved, so units
// trace their networks again.
var/global/hvac_generation = 0

/mob/living/human/var/tmp/hvac_next_crawl = 0
/mob/living/human/var/tmp/hvac_next_bump = 0

/// Marks every duct network as changed.
/proc/hvac_changed()
	hvac_generation++

/// Returns the air duct on T on storey, or null.
/proc/hvac_duct_at(turf/T, storey = 0)
	if (!T)
		return null
	for (var/obj/structure/hvac_duct/D in T) // any storey: the storey is checked below
		if (!QDELETED(D) && D.storey_fitting == storey)
			return D
	return null

/// Returns the vent grille on T on storey, or null.
/proc/hvac_vent_at(turf/T, storey = 0)
	if (!T)
		return null
	for (var/obj/structure/hvac_vent/V in T) // any storey: the storey is checked below
		if (!QDELETED(V) && V.storey_fitting == storey)
			return V
	return null

//////// Duct sections ////////

/obj/item/hvac_duct_section
	name = "air duct section"
	desc = "A length of sheet-metal air duct with flanged ends. Use it on your own tile or a tile beside you, a wall included, to lay it there on the storey you stand on."
	icon = 'icons/obj/hvac.dmi'
	icon_state = "duct_item"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE
	var/duct_type = /obj/structure/hvac_duct

/obj/item/hvac_duct_section/riser
	name = "air duct riser"
	desc = "A sheet-metal duct elbow that turns a run up through the ceiling. Lay it where the run should climb, then lay a duct on the same tile one storey up."
	icon_state = "duct_riser_item"
	duct_type = /obj/structure/hvac_duct/riser

/obj/item/hvac_duct_section/crawlway
	name = "crawlway duct section"
	desc = "A wide, square length of sheet-metal duct, big enough for a person to crawl along. Use it on your own tile or a tile beside you, a wall included, to lay it there on the storey you stand on."
	icon_state = "crawlway_item"
	w_class = ITEM_SIZE_LARGE
	duct_type = /obj/structure/hvac_duct/crawlway

/obj/item/hvac_duct_section/crawlway/riser
	name = "crawlway riser"
	desc = "A wide duct shaft with rungs riveted inside, to climb a crawlway up one storey. Lay it where the crawlway should climb, then lay a crawlway duct on the same tile one storey up."
	icon_state = "crawlway_riser_item"
	duct_type = /obj/structure/hvac_duct/crawlway/riser

/// Returns why user can't lay this section on T, or null.
/obj/item/hvac_duct_section/proc/lay_refusal(turf/T, mob/living/user)
	if (!T || !ishuman(user) || get_dist(user, T) > 1 || T.z != user.z)
		return "Lay it on your own tile or a tile beside you."
	if (istype(T, /turf/floor/beach/water) || istype(T, /turf/floor/lava) || istype(T, /turf/sky))
		return "There's nothing to fix a duct to there."
	var/storey = storey_of(user)
	if (storey && !loft_at(T, storey))
		return "There's no floor or wall on that tile up here to carry a duct."
	if (hvac_duct_at(T, storey))
		return "A duct already runs there."
	return null

/obj/item/hvac_duct_section/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	var/turf/T = isturf(A) ? A : (isobj(A) && isturf(A.loc) ? A.loc : null)
	if (!T || get_dist(user, T) > 1 || user.a_intent == I_HARM)
		return ..()
	lay(T, user)
	return TRUE

/obj/item/hvac_duct_section/attack_self(mob/user)
	lay(get_turf(user), user)

/// user lays this section on T. Returns the duct, or null.
/obj/item/hvac_duct_section/proc/lay(turf/T, mob/living/user)
	var/why = lay_refusal(T, user)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return null
	var/storey = storey_of(user)
	var/in_wall = hvac_turf_is_wall(T, storey)
	if (in_wall)
		user.visible_message(SPAN_NOTICE("[user] starts cutting a duct through \the [T]."), SPAN_NOTICE("You start cutting through the wall to run the duct through it..."))
		playsound(T, 'sound/effects/clang.ogg', 40, TRUE)
	else
		to_chat(user, SPAN_NOTICE("You start fitting \the [src]..."))
	if (!do_after(user, in_wall ? HVAC_WALL_LAY_TIME : HVAC_LAY_TIME, T) || QDELETED(src) || lay_refusal(T, user))
		return null
	var/obj/structure/hvac_duct/D = new duct_type(T)
	if (storey)
		D.storey_fitting_put(storey)
	D.duct_settle()
	to_chat(user, SPAN_NOTICE("You fit \the [D] [in_wall ? "through the wall" : "in place"]."))
	qdel(src)
	return D

/// TRUE when T on storey is a wall a duct would have to run through.
/proc/hvac_turf_is_wall(turf/T, storey = 0)
	if (!T)
		return FALSE
	if (storey)
		var/obj/structure/loft/L = loft_at(T, storey)
		return L && L.blocks
	if (T.density)
		return TRUE
	for (var/obj/structure/S in T) // any storey: the storey is checked below
		if (S.density && !S.storey_fitting && S.anchored && S.opacity)
			return TRUE
	return FALSE

//////// Ducts ////////

/obj/structure/hvac_duct
	name = "air duct"
	desc = "A sheet-metal air duct. It carries air between the air units and vent grilles it joins."
	icon = 'icons/obj/hvac.dmi'
	icon_state = "duct_center"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.45
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/base_state = "duct"
	// Wide enough to crawl along.
	var/crawlway = FALSE
	// Joins the duct on its tile one storey up.
	var/riser = FALSE
	var/section_type = /obj/item/hvac_duct_section

/obj/structure/hvac_duct/riser
	name = "air duct riser"
	desc = "A sheet-metal duct elbow that carries the run up to the duct on this tile one storey up."
	riser = TRUE
	section_type = /obj/item/hvac_duct_section/riser

/obj/structure/hvac_duct/crawlway
	name = "crawlway duct"
	desc = "A wide, square sheet-metal duct, big enough for a person to crawl along. It carries air too."
	base_state = "crawlway"
	icon_state = "crawlway_center"
	crawlway = TRUE
	section_type = /obj/item/hvac_duct_section/crawlway

/obj/structure/hvac_duct/crawlway/riser
	name = "crawlway riser"
	desc = "A wide duct shaft with rungs riveted inside. It climbs to the crawlway on this tile one storey up."
	riser = TRUE
	section_type = /obj/item/hvac_duct_section/crawlway/riser

/obj/structure/hvac_duct/after_load()
	. = ..()
	duct_settle()

/obj/structure/hvac_duct/Destroy()
	var/turf/T = get_turf(src)
	var/storey = storey_fitting
	for (var/mob/living/human/H in contents)
		hvac_put_out(H, T, storey, src)
	for (var/atom/movable/AM in contents)
		AM.forceMove(T)
	hvac_changed()
	. = ..()
	if (T)
		hvac_refresh_around(T, storey)

/// Draws this duct and its neighbours again and marks the networks changed.
/obj/structure/hvac_duct/proc/duct_settle()
	hvac_changed()
	hvac_refresh_around(get_turf(src), storey_fitting)

/// Redraws the ducts on T and beside it on storey, and those over and under it.
/proc/hvac_refresh_around(turf/T, storey)
	if (!T)
		return
	var/obj/structure/hvac_duct/D = hvac_duct_at(T, storey)
	if (D)
		D.update_icon()
	for (var/dir in cardinal)
		var/obj/structure/hvac_duct/N = hvac_duct_at(get_step(T, dir), storey)
		if (N)
			N.update_icon()
	for (var/s in list(storey - 1, storey + 1))
		var/obj/structure/hvac_duct/V = hvac_duct_at(T, s)
		if (V)
			V.update_icon()

/obj/structure/hvac_duct/update_icon()
	overlays.Cut()
	icon_state = hvac_turf_is_wall(get_turf(src), storey_fitting) ? "[base_state]_wall" : "[base_state]_center"
	for (var/dir in cardinal)
		if (linked_duct(dir))
			overlays += image(icon, "[base_state]_arm", dir = dir)
	if (riser || riser_below())
		overlays += image(icon, "[base_state]_riser")

/// Returns the duct this one joins toward dir on its storey, or null.
/obj/structure/hvac_duct/proc/linked_duct(dir)
	return hvac_duct_at(get_step(src, dir), storey_fitting)

/// Returns the duct this riser joins one storey up, or null.
/obj/structure/hvac_duct/proc/riser_above()
	return riser ? hvac_duct_at(get_turf(src), storey_fitting + 1) : null

/// Returns the riser under this duct that joins it, or null.
/obj/structure/hvac_duct/proc/riser_below()
	var/obj/structure/hvac_duct/D = hvac_duct_at(get_turf(src), storey_fitting - 1)
	return D && D.riser ? D : null

/// Returns every duct this one joins: beside it on its storey, and up or down a riser.
/obj/structure/hvac_duct/proc/linked_ducts()
	. = list()
	for (var/dir in cardinal)
		var/obj/structure/hvac_duct/N = linked_duct(dir)
		if (N)
			. += N
	var/obj/structure/hvac_duct/up = riser_above()
	if (up)
		. += up
	var/obj/structure/hvac_duct/down = riser_below()
	if (down)
		. += down

/// Returns the vent grille this duct feeds: over it on its storey, or a floor register one storey up.
/obj/structure/hvac_duct/proc/duct_vent()
	var/turf/T = get_turf(src)
	return hvac_vent_at(T, storey_fitting) || hvac_vent_at(T, storey_fitting + 1)

/obj/structure/hvac_duct/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		if (storey_out_of_reach(user, src))
			to_chat(user, SPAN_WARNING("You can't reach \the [src] from there."))
			return TRUE
		to_chat(user, SPAN_NOTICE("You start unbolting \the [src]..."))
		if (!do_after(user, HVAC_LAY_TIME, src) || QDELETED(src))
			return TRUE
		var/obj/item/I = new section_type(get_turf(user))
		if (user.loft_floor)
			I.loft_item_put_up(user.loft_floor.storey)
		to_chat(user, SPAN_NOTICE("You take up \the [src]."))
		qdel(src)
		return TRUE
	return ..()

/obj/structure/hvac_duct/examine(mob/user)
	..()
	var/joins = length(linked_ducts())
	to_chat(user, "It joins [joins ? "[joins] other duct[joins == 1 ? "" : "s"]" : "nothing yet"].[riser ? " It climbs to the duct on this tile one storey up." : ""]")
	if (crawlway)
		to_chat(user, SPAN_NOTICE("It is wide enough to crawl along. Get in through a loose vent grille over it."))
	if (user.loc == src)
		to_chat(user, SPAN_NOTICE("You are inside it. Crawl with the movement keys, climb risers with the up and down buttons, and come out at a vent grille."))

// Crawling

/obj/structure/hvac_duct/relaymove(mob/living/human/user, direction)
	if (!ishuman(user) || user.loc != src || user.stat || user.restrained() || !user.canmove)
		return FALSE
	if (world.time < user.hvac_next_crawl)
		return FALSE
	if (!(direction in cardinal))
		return FALSE
	user.set_dir(direction)
	var/obj/structure/hvac_duct/N = linked_duct(direction)
	if (N && N.crawlway)
		hvac_crawl_to(user, N, HVAC_CRAWL_STEP)
		return TRUE
	var/obj/structure/hvac_vent/V = duct_vent()
	if (V)
		V.climb_out(user)
		return TRUE
	if (world.time >= user.hvac_next_bump)
		user.hvac_next_bump = world.time + 20
		to_chat(user, SPAN_WARNING(N ? "The duct that way is too narrow to crawl into." : "The duct doesn't go that way."))
	return FALSE

/obj/structure/hvac_duct/updown_offer(mob/living/human/user, direction)
	if (!user || user.loc != src)
		return null
	var/obj/structure/hvac_duct/D = direction == UP ? riser_above() : riser_below()
	if (D && D.crawlway && crawlway)
		return direction == UP ? "Climb up the crawlway" : "Climb down the crawlway"
	return null

/obj/structure/hvac_duct/updown_press(mob/living/human/user, direction)
	if (!user || user.loc != src || user.stat || user.restrained())
		return FALSE
	var/obj/structure/hvac_duct/D = direction == UP ? riser_above() : riser_below()
	if (!D || !D.crawlway || !crawlway)
		to_chat(user, SPAN_WARNING("The crawlway doesn't climb [direction == UP ? "up" : "down"] here."))
		return FALSE
	if (world.time < user.hvac_next_crawl)
		return FALSE
	to_chat(user, SPAN_NOTICE("You climb [direction == UP ? "up" : "down"] the rungs inside the shaft."))
	hvac_crawl_to(user, D, HVAC_CLIMB_STEP)
	return TRUE

/obj/structure/hvac_duct/verb/climb_out_of_duct()
	set name = "Climb Out of Duct"
	set category = "IC"
	set src = usr.loc
	var/mob/living/human/H = usr
	if (!istype(H) || H.loc != src || H.stat)
		return
	var/obj/structure/hvac_vent/V = duct_vent()
	if (!V)
		to_chat(H, SPAN_WARNING("There's no grille here to climb out through. Crawl to one."))
		return
	V.climb_out(H)

/// Moves H, crawling in a duct, into duct D, taking delay.
/proc/hvac_crawl_to(mob/living/human/H, obj/structure/hvac_duct/D, delay)
	H.hvac_next_crawl = world.time + delay + max(0, H.movement_delay())
	H.forceMove(D)
	H.set_updown_control(D)
	hvac_crawl_noise(H, D)

/// Now and then the duct rattles round someone crawling through it.
/proc/hvac_crawl_noise(mob/living/human/H, obj/structure/hvac_duct/D)
	if (!prob(H.m_intent == "stealth" ? 10 : 30))
		return
	var/turf/T = get_turf(D)
	playsound(T, 'sound/effects/clang.ogg', H.m_intent == "stealth" ? 8 : 15, TRUE, -3)
	for (var/mob/living/M in hearers(4, T))
		if (M != H && M.client && !M.stat && storey_of(M) == D.storey_fitting)
			to_chat(M, SPAN_NOTICE("<i>Something scrapes and rattles inside the ducts nearby.</i>"))

/// Puts H, crawling in a duct, out onto T on storey (onto its floor when it has one). from: the duct left.
/proc/hvac_put_out(mob/living/human/H, turf/T, storey, obj/structure/hvac_duct/from = null)
	if (!H || !T)
		return
	// A duct in a wall lets them out beside it.
	if (hvac_turf_is_wall(T, storey))
		for (var/dir in cardinal)
			var/turf/N = get_step(T, dir)
			if (N && !hvac_turf_is_wall(N, storey) && (!storey || loft_walkable(N, H, storey)))
				T = N
				break
	H.forceMove(T)
	H.set_updown_control(null)
	if (!storey)
		return
	var/obj/structure/loft/L = loft_walkable(T, H, storey)
	if (L)
		hvac_board_storey(H, L)

/// Puts H, just out of a duct, on loft floor L on its own tile.
/proc/hvac_board_storey(mob/living/human/H, obj/structure/loft/L)
	H.loft_floor = L
	H.loft_moved_at = world.time
	if (isnull(H.loft_old_layer))
		H.loft_old_layer = creature_depth_true_layer(H)
	H.creature_depth_set_layer(LOFT_WALKER_LAYER)
	H.invisibility = L.hide_level
	H.loft_draw_together()
	H.loft_cues_show()
	H.loft_refresh_sight()
	L.storey_stepped(H)

/// The invisibility someone crawling in duct D sees on the duct's storey, or 0 on the ground floor.
/proc/hvac_duct_see_level(obj/structure/hvac_duct/D)
	return D.storey_fitting ? storey_hide_level(D.storey_fitting) : 0

//////// Vent grilles ////////

/obj/structure/hvac_vent
	name = "vent grille"
	desc = "A slatted iron grille over the mouth of an air duct."
	icon = 'icons/obj/hvac.dmi'
	icon_state = "vent_fastened"
	anchored = TRUE
	density = FALSE
	layer = 2.5
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	// Screwed in place: nobody climbs through until it is loosened or kicked out.
	var/fastened = TRUE
	var/tmp/obj/structure/hvac_unit/served_by = null
	var/tmp/served_until = 0
	var/tmp/blowing = FALSE

/obj/structure/hvac_vent/persistence_runtime_var(key)
	return key == "served_by" || key == "served_until" || key == "blowing" || ..()

/obj/structure/hvac_vent/New()
	..()
	hvac_changed()
	update_icon()

/obj/structure/hvac_vent/after_load()
	. = ..()
	update_icon()

/obj/structure/hvac_vent/Destroy()
	served_by = null
	hvac_changed()
	return ..()

/obj/structure/hvac_vent/update_icon()
	overlays.Cut()
	icon_state = fastened ? "vent_fastened" : "vent"
	if (blowing)
		overlays += image(icon, "vent_air")

/// Shows or stops the air coming out of the grille.
/obj/structure/hvac_vent/proc/set_blowing(on)
	on = !!on
	if (blowing == on)
		return
	blowing = on
	update_icon()

/// Returns the duct this grille opens onto: on its storey, or one storey down (a floor register).
/obj/structure/hvac_vent/proc/vent_duct()
	var/turf/T = get_turf(src)
	return hvac_duct_at(T, storey_fitting) || hvac_duct_at(T, storey_fitting - 1)

/// Returns the running air unit sending air out of this grille, or null.
/obj/structure/hvac_vent/proc/supplier()
	if (!served_by || QDELETED(served_by) || world.time >= served_until || !served_by.running)
		return null
	return served_by

/obj/structure/hvac_vent/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_SCREWDRIVER) && user.a_intent != I_HARM)
		if (!within_reach(user, src))
			to_chat(user, SPAN_WARNING("You can't reach \the [src] from there."))
			return TRUE
		to_chat(user, SPAN_NOTICE("You start [fastened ? "loosening" : "fastening"] the screws of \the [src]..."))
		if (!do_after(user, HVAC_SCREW_TIME, src) || QDELETED(src))
			return TRUE
		fastened = !fastened
		update_icon()
		to_chat(user, SPAN_NOTICE("You [fastened ? "screw \the [src] in place" : "loosen \the [src]: it lifts out now"]."))
		return TRUE
	return ..()

/obj/structure/hvac_vent/MouseDrop_T(atom/movable/O, mob/living/human/user)
	if (O == user && ishuman(user))
		crawl_in(user)
		return
	return ..()

/obj/structure/hvac_vent/verb/crawl_into_duct()
	set name = "Crawl Into Duct"
	set category = "IC"
	set src in oview(1)
	crawl_in(usr)

/// Returns why H can't crawl in through this grille, or null.
/obj/structure/hvac_vent/proc/crawl_refusal(mob/living/human/H)
	if (!istype(H) || H.stat || H.restrained() || H.buckled || !H.canmove)
		return "You can't do that now."
	if (!within_reach(H, src))
		return "Get beside \the [src] first."
	var/obj/structure/hvac_duct/D = vent_duct()
	if (!D)
		return "There's no duct behind \the [src]."
	if (!D.crawlway)
		return "The duct behind \the [src] is far too narrow to crawl into."
	if (fastened)
		return "\The [src] is screwed in place. Loosen it with a screwdriver first."
	if (H.mob_size > MOB_MEDIUM || (H.species && H.species.mob_size > MOB_MEDIUM))
		return "You're far too big to fit in there."
	if (H.back && H.back.w_class >= ITEM_SIZE_HUGE)
		return "\The [H.back] on your back won't fit through. Take it off first."
	return null

/// H squeezes into the duct behind this grille. Returns TRUE when they got in.
/obj/structure/hvac_vent/proc/crawl_in(mob/living/human/H)
	var/why = crawl_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] lifts \the [src] aside and starts squeezing into the duct."), SPAN_NOTICE("You lift \the [src] aside and start squeezing into the duct..."))
	if (!do_after(H, HVAC_CRAWL_IN_TIME, src) || QDELETED(src))
		return FALSE
	why = crawl_refusal(H)
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] disappears into the duct."), SPAN_NOTICE("You are in the duct. Crawl along it with the movement keys; come out through any loose grille."))
	return hvac_enter_duct(H, vent_duct())

/// Puts H inside duct D, off whatever floor they stood on. Returns TRUE.
/proc/hvac_enter_duct(mob/living/human/H, obj/structure/hvac_duct/D)
	if (!H || !D)
		return FALSE
	H.loft_let_go()
	if (H.loft_floor)
		H.loft_leave(null, "moved")
	H.forceMove(D)
	H.set_updown_control(D)
	H.hvac_next_crawl = world.time + HVAC_CRAWL_STEP
	return TRUE

/// H, in the duct behind this grille, climbs out through it. Returns TRUE when they came out.
/obj/structure/hvac_vent/proc/climb_out(mob/living/human/H)
	var/obj/structure/hvac_duct/D = vent_duct()
	if (!istype(H) || !D || H.loc != D || H.stat || H.restrained())
		return FALSE
	if (world.time < H.hvac_next_crawl)
		return FALSE
	var/turf/T = get_turf(src)
	if (fastened)
		H.visible_message(SPAN_WARNING("Something bangs against \the [src] from inside the duct!"), SPAN_WARNING("\The [src] is screwed shut. You start kicking it loose..."))
		playsound(T, 'sound/effects/bang.ogg', 60, TRUE)
		H.hvac_next_crawl = world.time + HVAC_KICK_TIME
		if (!do_after(H, HVAC_KICK_TIME, src, needhand = FALSE) || QDELETED(src) || H.loc != D)
			return FALSE
		fastened = FALSE
		update_icon()
		playsound(T, 'sound/effects/clang.ogg', 70, TRUE)
		visible_message(SPAN_DANGER("\The [src] bursts loose from its screws!"))
	if (storey_fitting && !loft_walkable(T, H, storey_fitting))
		to_chat(H, SPAN_WARNING("Something on the floor blocks \the [src]."))
		return FALSE
	if (!storey_fitting)
		for (var/atom/movable/AM in T) // any storey: the storey is checked below
			var/obj/O = isobj(AM) ? AM : null
			if (AM.density && !(O && O.storey_fitting) && AM != H && !istype(AM, /obj/structure/hvac_unit))
				to_chat(H, SPAN_WARNING("\The [AM] blocks \the [src]."))
				return FALSE
	hvac_put_out(H, T, storey_fitting, D)
	H.visible_message(SPAN_NOTICE("[H] climbs out of \the [src]."), SPAN_NOTICE("You climb out through \the [src]."))
	return TRUE

/obj/structure/hvac_vent/examine(mob/user)
	..()
	var/obj/structure/hvac_duct/D = vent_duct()
	if (!D)
		to_chat(user, "There's no duct behind it: lay one on this tile, on its floor or in the crawlspace below.")
	else if (D.crawlway)
		to_chat(user, "The duct behind it is wide enough to crawl into.")
	to_chat(user, fastened ? "It is screwed in place." : "Its screws are out: it lifts away.")
	var/obj/structure/hvac_unit/U = supplier()
	if (U)
		to_chat(user, SPAN_NOTICE("Air flows out of it from \a [U]: [U.hvac_mode_text()]."))

//////// Air units ////////

var/global/list/hvac_units = null

/obj/structure/hvac_unit
	name = "air unit"
	icon = 'icons/obj/hvac.dmi'
	anchored = TRUE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/base_state = ""
	// How many grilles it serves, nearest first along its ducts.
	var/vent_limit = HVAC_FURNACE_VENTS
	var/tmp/running = FALSE
	var/tmp/list/served = null
	var/tmp/served_generation = -1
	var/tmp/next_survey = 0

/obj/structure/hvac_unit/persistence_runtime_var(key)
	return key == "running" || key == "served" || key == "served_generation" || key == "next_survey" || ..()

/obj/structure/hvac_unit/New()
	..()
	LAZYADD(hvac_units, src)
	processing_objects |= src
	update_icon()

/obj/structure/hvac_unit/after_load()
	. = ..()
	LAZYINITLIST(hvac_units)
	hvac_units |= src
	processing_objects |= src
	update_icon()

/obj/structure/hvac_unit/Destroy()
	processing_objects -= src
	if (hvac_units)
		hvac_units -= src
	stop_serving()
	return ..()

/obj/structure/hvac_unit/update_icon()
	icon_state = running ? "[base_state]_on" : base_state

/// TRUE when the unit works this tick (and pays for it).
/obj/structure/hvac_unit/proc/unit_works()
	return FALSE

/// What the unit does to the air it sends: "heat", "cool", "auto" or "fan"; null while it stands idle.
/obj/structure/hvac_unit/proc/hvac_mode()
	return null

/// A few words on what the unit's air does, for examine.
/obj/structure/hvac_unit/proc/hvac_mode_text()
	switch (hvac_mode())
		if ("heat")
			return "warm air"
		if ("cool")
			return "cool air"
		if ("auto")
			return "air held at [HVAC_TARGET] C"
	return "fresh air"

/// TRUE when the unit's fan pushes air hard enough to clear smoke and damp.
/obj/structure/hvac_unit/proc/moves_air()
	return FALSE

/// Returns the duct the unit stands on, on its own storey, or null.
/obj/structure/hvac_unit/proc/unit_duct()
	return anchored ? hvac_duct_at(get_turf(src), storey_fitting) : null

/obj/structure/hvac_unit/process()
	var/was = running
	running = unit_works()
	if (running != was)
		update_icon()
		hvac_vents_changed(served)
	if (!running)
		stop_serving()
		return
	if (served_generation != hvac_generation || world.time >= next_survey)
		survey()
	for (var/obj/structure/hvac_vent/V in served)
		V.served_by = src
		V.served_until = world.time + HVAC_SERVE_KEEP
		V.set_blowing(TRUE)
	if (moves_air())
		clear_air()

/// Traces the unit's ducts and claims the nearest grilles it can serve.
/obj/structure/hvac_unit/proc/survey()
	var/list/old = served
	served = list()
	served_generation = hvac_generation
	next_survey = world.time + HVAC_SURVEY_GAP
	var/obj/structure/hvac_duct/start = unit_duct()
	if (start)
		for (var/obj/structure/hvac_duct/D in hvac_network(start))
			var/obj/structure/hvac_vent/V = D.duct_vent()
			if (!V || (V in served))
				continue
			var/obj/structure/hvac_unit/other = V.supplier()
			if (other && other != src)
				continue
			served += V
			if (served.len >= vent_limit)
				break
	var/list/dropped = old ? (old - served) : null
	for (var/obj/structure/hvac_vent/V in dropped)
		if (V.served_by == src)
			V.served_by = null
			V.set_blowing(FALSE)
	hvac_vents_changed(dropped)
	hvac_vents_changed(served - (old || list()))

/// Lets go of every grille the unit served.
/obj/structure/hvac_unit/proc/stop_serving()
	if (!served)
		return
	for (var/obj/structure/hvac_vent/V in served)
		if (V.served_by == src)
			V.served_by = null
			V.set_blowing(FALSE)
	hvac_vents_changed(served)
	served = null
	served_generation = -1

/// Thins fire smoke and sweeps damp away round the grilles the unit serves.
/obj/structure/hvac_unit/proc/clear_air()
	for (var/obj/structure/hvac_vent/V in served)
		var/turf/T = get_turf(V)
		if (!T)
			continue
		if (!V.storey_fitting)
			for (var/obj/effect/fire_smoke/S in range(HVAC_CLEAR_REACH, T))
				S.set_thickness(S.thickness - 1)
		if (LAZYLEN(mine_damps))
			for (var/obj/effect/mine_damp/D in range(HVAC_CLEAR_REACH, T))
				if (D.storey == V.storey_fitting)
					qdel(D)

/obj/structure/hvac_unit/attackby(obj/item/W, mob/living/user)
	if (is_tool(W, TOOL_WRENCH) && user.a_intent != I_HARM)
		if (timed_toggle_anchor(user))
			hvac_changed()
			if (!anchored)
				power_point_unlink_source()
		return TRUE
	return ..()

/obj/structure/hvac_unit/examine(mob/user)
	..()
	if (!unit_duct())
		to_chat(user, SPAN_WARNING(anchored ? "It stands on no air duct: build it over a duct on its own floor." : "It needs bolting down over an air duct with a wrench."))
	else if (running)
		to_chat(user, SPAN_NOTICE("It sends [hvac_mode_text()] out of [length(served)] of the vent grilles on its ducts (at most [vent_limit])."))

/// Makes the rooms round grilles in vents count their air again.
/proc/hvac_vents_changed(list/vents)
	for (var/obj/structure/hvac_vent/V in vents)
		ground_heat_room_changed(get_turf(V))

/// Returns the ducts joined to start, nearest first.
/proc/hvac_network(obj/structure/hvac_duct/start)
	var/list/found = list()
	if (!start)
		return found
	var/list/seen = list()
	seen[start] = TRUE
	found += start
	var/i = 1
	while (i <= found.len && found.len < HVAC_NETWORK_LIMIT)
		var/obj/structure/hvac_duct/D = found[i]
		i++
		for (var/obj/structure/hvac_duct/N in D.linked_ducts())
			if (!seen[N])
				seen[N] = TRUE
				found += N
	return found

// Warm-air furnace

/obj/structure/hvac_unit/furnace
	name = "warm-air furnace"
	desc = "A squat iron firebox in a sheet-metal jacket. Warm air rises off the fire into the duct it stands on and out of the vent grilles along it. Feed it wood, coal or other solid fuel and light it."
	icon_state = "furnace"
	base_state = "furnace"
	vent_limit = HVAC_FURNACE_VENTS
	var/fuel = 0
	var/lit = FALSE

/obj/structure/hvac_unit/furnace/unit_works()
	if (!lit)
		return FALSE
	if (fuel <= 0)
		lit = FALSE
		visible_message(SPAN_NOTICE("The fire in \the [src] burns out."))
		return FALSE
	fuel = max(0, fuel - HVAC_FURNACE_BURN)
	return anchored && !!unit_duct()

/obj/structure/hvac_unit/furnace/hvac_mode()
	return running ? "heat" : null

/obj/structure/hvac_unit/furnace/is_open_flame()
	return lit

/obj/structure/hvac_unit/furnace/attackby(obj/item/W, mob/living/user)
	if (isflamesource(W))
		if (lit)
			to_chat(user, SPAN_NOTICE("\The [src] is already burning."))
		else if (fuel <= 0)
			to_chat(user, SPAN_WARNING("There's no fuel in \the [src]."))
		else
			lit = TRUE
			user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You light \the [src]."))
			process()
		return TRUE
	var/energy = heat_source_solid_fuel_energy(W)
	if (energy && !is_tool(W, TOOL_WRENCH))
		if (fuel >= HVAC_FURNACE_FUEL_MAX)
			to_chat(user, SPAN_WARNING("\The [src] is full."))
			return TRUE
		fuel = min(HVAC_FURNACE_FUEL_MAX, fuel + energy)
		user.visible_message(SPAN_NOTICE("[user] feeds \the [W] into \the [src]."), SPAN_NOTICE("You feed \the [W] into \the [src]."))
		user.drop_from_inventory(W)
		qdel(W)
		return TRUE
	return ..()

/obj/structure/hvac_unit/furnace/attack_hand(mob/living/user)
	if (!lit || !within_reach(user, src))
		return ..()
	lit = FALSE
	user.visible_message(SPAN_NOTICE("[user] damps down \the [src]."), SPAN_NOTICE("You close the draught and damp \the [src] down."))
	process()

/obj/structure/hvac_unit/furnace/examine(mob/user)
	..()
	to_chat(user, "[lit ? "It is burning" : "It is cold"], with fuel for about [round(fuel / 60)] minute\s.")

// Air handler

/obj/structure/hvac_unit/air_handler
	name = "air handler"
	desc = "A sheet-metal cabinet holding an electric fan, a heating coil and a cooling coil. Stood on a duct, it blows air through the duct to its vent grilles. Click it to switch it on or off, Alt-click to change its mode. It runs on electricity: drag an adjacent laid cable onto it, or set it near a wall outlet."
	icon_state = "air_handler"
	base_state = "air_handler"
	vent_limit = HVAC_HANDLER_VENTS
	powerneeded = 8
	var/on = FALSE
	var/mode = "auto"

/obj/structure/hvac_unit/air_handler/Destroy()
	power_point_unlink_source()
	return ..()

/obj/structure/hvac_unit/air_handler/unit_works()
	if (!on || !anchored || !unit_duct())
		if (powersource)
			powersource.update_power(-powerneeded, 1, src)
		return FALSE
	return isturf(loc) && draw_cable_power()

/obj/structure/hvac_unit/air_handler/hvac_mode()
	return running ? mode : null

/obj/structure/hvac_unit/air_handler/moves_air()
	return running

/obj/structure/hvac_unit/air_handler/MouseDrop_T(atom/movable/O, mob/living/human/H)
	if (istype(O, /obj/structure/cable))
		civ_attach_cable(O, H)
		return
	return ..()

/obj/structure/hvac_unit/air_handler/attack_hand(mob/living/user)
	if (!within_reach(user, src) || !ishuman(user) || user.stat)
		return ..()
	on = !on
	to_chat(user, "You switch \the [src] [on ? "on" : "off"].")
	process()

/obj/structure/hvac_unit/air_handler/AltClick(mob/living/user)
	if (!within_reach(user, src) || !ishuman(user) || user.stat)
		return ..()
	var/list/modes = list("fan", "heat", "cool", "auto")
	var/i = modes.Find(mode)
	mode = modes[(i % modes.len) + 1]
	to_chat(user, SPAN_NOTICE("You turn \the [src]'s dial to [hvac_mode_word(mode)]."))
	hvac_vents_changed(served)

/// The dial word for an air handler mode.
/proc/hvac_mode_word(mode)
	switch (mode)
		if ("fan")
			return "ventilate"
		if ("heat")
			return "heat"
		if ("cool")
			return "cool"
	return "auto ([HVAC_TARGET] C)"

/obj/structure/hvac_unit/air_handler/examine(mob/user)
	..()
	to_chat(user, "It is switched [on ? "on" : "off"], set to [hvac_mode_word(mode)].[on && !running ? " It has no power or no duct." : ""]")

//////// Rooms ////////

/datum/building_room
	/// What the room's served vent grilles do to it, "storey" = list(heating draw, cooling draw); null when none serve it.
	var/list/hvac_draws = null

/// Counts the grilles in R that air units serve, storey by storey, and how far they warm or cool it.
/proc/building_room_hvac_survey(datum/building_room/R)
	if (!R)
		return
	R.hvac_draws = null
	if (!length(R.turfs) || !LAZYLEN(hvac_units))
		return
	var/list/heat = list()
	var/list/cool = list()
	for (var/turf/T in R.turfs)
		for (var/obj/structure/hvac_vent/V in T) // any storey: counted per storey below
			var/obj/structure/hvac_unit/U = V.supplier()
			var/mode = U ? U.hvac_mode() : null
			if (!mode || mode == "fan")
				continue
			var/key = "[V.storey_fitting]"
			if (mode == "heat" || mode == "auto")
				heat[key] = (heat[key] || 0) + 1
			if (mode == "cool" || mode == "auto")
				cool[key] = (cool[key] || 0) + 1
	if (!heat.len && !cool.len)
		return
	var/insulation = max(0.25, R.effective_insulation())
	R.hvac_draws = list()
	for (var/key in (heat | cool))
		var/level = text2num(key)
		var/size = 0
		if (!level)
			size = R.turfs.len
		else
			for (var/turf/T in R.turfs)
				if (loft_at(T, level))
					size++
		size = max(1, size)
		var/h = heat[key] || 0
		var/c = cool[key] || 0
		R.hvac_draws[key] = list(h ? min(1, h * HVAC_VENT_TILES * insulation / size) : 0, c ? min(1, c * HVAC_VENT_TILES * insulation / size) : 0)

/// Returns temp moved by the vent grilles serving room R on storey.
/proc/hvac_room_temperature(datum/building_room/R, temp, storey = 0)
	if (!R || !R.hvac_draws)
		return temp
	var/list/draws = R.hvac_draws["[storey]"]
	if (!draws)
		return temp
	if (draws[1] && temp < HVAC_TARGET)
		temp += (HVAC_TARGET - temp) * draws[1]
	else if (draws[2] && temp > HVAC_TARGET)
		temp -= (temp - HVAC_TARGET) * draws[2]
	return round(temp, 1)

/// A few words on R's vent grilles, for Judge This Room, or "".
/proc/building_room_hvac_text(datum/building_room/R)
	if (!R || !R.hvac_draws)
		return ""
	var/list/draws = R.hvac_draws["0"]
	if (!draws)
		return ""
	if (max(draws[1], draws[2]) >= 1)
		return " Its vent grilles keep it at a steady temperature."
	return " Its vent grilles warm or cool it a little; it could use more of them."

#undef HVAC_LAY_TIME
#undef HVAC_WALL_LAY_TIME
#undef HVAC_CRAWL_IN_TIME
#undef HVAC_CRAWL_STEP
#undef HVAC_CLIMB_STEP
#undef HVAC_KICK_TIME
#undef HVAC_SCREW_TIME
#undef HVAC_VENT_TILES
#undef HVAC_TARGET
#undef HVAC_FURNACE_VENTS
#undef HVAC_HANDLER_VENTS
#undef HVAC_NETWORK_LIMIT
#undef HVAC_CLEAR_REACH
#undef HVAC_SERVE_KEEP
#undef HVAC_SURVEY_GAP
#undef HVAC_FURNACE_FUEL_MAX
#undef HVAC_FURNACE_BURN
