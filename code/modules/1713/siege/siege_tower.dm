// Siege towers many storeys tall (docs/siege-engines.md).
//
// A siege tower is one tile of wheeled timber. Over its ground storey it has
// decks, one per storey (multiz/loft_storeys.dm): a ladder leans against its
// back to the first deck, and ladders inside go from deck to deck. The decks
// are storeys of the tower's own tile, so they roll with it, crew and all.
//
// Pushed against a castle wall and faced at it, the tower lowers its drop
// bridge from the deck level with the wall walk (the floor on top of the
// wall, on the same storey). With the bridge down, the crew on that deck walk
// straight across onto the wall walk, and the defenders can walk back over or
// shove the bridge off. With the bridge up, nobody steps off a deck.
//
// A wall with no wall walk (a plain wall on a map without storeys) works as
// before: the bridge drops over the wall and the men beside the tower climb
// it and leap down beyond.
//
// A tower is built three storeys tall (the ground and two decks) and raised
// one storey at a time with wood, up to its max_storeys.

#define TOWER_CROSS_TIME 20
#define TOWER_BRIDGE_TIME 30
// Defenders on the wall walk prying the bridge off take longer than lowering it.
#define TOWER_SHOVE_TIME 50
#define TOWER_RAISE_TIME 100
// Wood for each storey added to a tower.
#define TOWER_STOREY_WOOD 20
// How far up, in pixels, each storey section of the sprite stacks (tests/sprites/create_siege_engines.py TOWER_STEP).
#define TOWER_STEP_PX 14

/obj/structure/siege_engine/tower
	name = "siege tower"
	desc = "A tall wheeled timber tower clad in wet hides, with a deck on each storey and ladders between them. Push it against a wall and face it there, then lower its drop bridge from the deck level with the wall walk and cross over. Wood builds it up another storey."
	icon = 'icons/obj/siege_tower.dmi'
	icon_state = "siege_tower"
	opacity = TRUE
	layer = MOB_LAYER + 0.2
	var/bridge = FALSE
	// Storeys counting the ground storey: decks are storeys 1 to storeys - 1.
	var/storeys = 3
	var/max_storeys = 6
	// The deck the bridge hangs from; 0 when it drops over a wall with no wall walk.
	var/bridge_storey = 0
	var/tmp/busy = FALSE
	// The decks by storey, the ladders between them and the ladder up its back.
	var/tmp/list/decks = null
	var/tmp/list/ladders = null
	var/tmp/obj/structure/loft_stairs/siege_tower_back/back_ladder = null // owned

/obj/structure/siege_engine/tower/persistence_runtime_var(key)
	return key == "busy" || key == "decks" || key == "ladders" || key == "back_ladder" || ..()

/obj/structure/siege_engine/tower/on_runtime_spawn()
	..()
	tower_build_decks()

/obj/structure/siege_engine/tower/after_load()
	..()
	tower_build_decks()

/obj/structure/siege_engine/tower/Destroy()
	var/list/riders = tower_riders()
	tower_clear_decks()
	for (var/mob/living/human/H in riders)
		H.loft_leave(null, "fall")
	return ..()

/// Returns the storey of the top deck: decks are storeys 1 to storeys - 1.
/obj/structure/siege_engine/tower/proc/top_deck()
	return max(0, storeys - 1)

/// Removes the tower's decks and ladders.
/obj/structure/siege_engine/tower/proc/tower_clear_decks()
	for (var/obj/O in decks)
		qdel(O)
	for (var/obj/O in ladders)
		qdel(O)
	QDEL_NULL(back_ladder)
	decks = null
	ladders = null

/// Lays a deck on each storey of the tower and the ladders between them, on its tile.
/obj/structure/siege_engine/tower/proc/tower_build_decks()
	tower_clear_decks()
	var/turf/T = get_turf(src)
	if (!T)
		return
	storeys = clamp(round(storeys), 2, max(2, max_storeys))
	decks = list()
	ladders = list()
	for (var/s in 1 to top_deck())
		tower_add_deck(s)
	back_ladder = new(T)
	back_ladder.tower = src
	tower_place_back_ladder()
	update_icon()

/// Lays the deck of storey s and the ladder up to it from the deck under it.
/obj/structure/siege_engine/tower/proc/tower_add_deck(s)
	var/turf/T = get_turf(src)
	// Made off the map first, so it joins the storey lists on its own storey.
	var/obj/structure/loft/siege_tower_deck/D = new
	D.tower = src
	D.storey = s
	D.hide_level = storey_hide_level(s)
	D.invisibility = D.hide_level
	D.forceMove(T)
	decks += D
	if (s > 1)
		var/obj/structure/loft_stairs/upper_ladder/siege_tower/L = new(T)
		L.tower = src
		L.from_storey = s - 1
		L.storey = s
		L.storey_fitting_put(s - 1)
		ladders += L

/// Stands the back ladder on the tile behind the tower, climbing toward it.
/obj/structure/siege_engine/tower/proc/tower_place_back_ladder()
	if (!back_ladder)
		return
	var/turf/behind = get_step(src, turn(dir, 180))
	back_ladder.dir = dir
	if (behind)
		back_ladder.forceMove(behind)
	else
		back_ladder.forceMove(get_turf(src))

/// Returns the deck of storey s, or null.
/obj/structure/siege_engine/tower/proc/deck_at(s)
	for (var/obj/structure/loft/siege_tower_deck/D in decks)
		if (D.storey == s && !QDELETED(D))
			return D
	return null

/// Returns everyone standing on the tower's decks.
/obj/structure/siege_engine/tower/proc/tower_riders()
	. = list()
	var/turf/T = get_turf(src)
	if (!T || !decks)
		return
	for (var/mob/living/human/H in T) // any storey: riders are matched by the tower deck they stand on
		if (H.loft_floor && (H.loft_floor in decks))
			. += H

/obj/structure/siege_engine/tower/update_icon()
	icon_state = "siege_tower_base"
	overlays.Cut()
	var/top = top_deck()
	var/drop = bridge ? bridge_storey : 0
	// The old single bridge, dropped over a wall with no wall walk, hangs from the top deck.
	if (bridge && !drop)
		drop = top
	var/image/bridge_image = drop ? image(icon, "siege_tower_drop", dir = dir) : null
	if (bridge_image)
		bridge_image.pixel_y = TOWER_STEP_PX * drop
	for (var/k in 1 to top)
		var/image/I = image(icon, "siege_tower_storey", dir = dir)
		I.pixel_y = TOWER_STEP_PX * k
		overlays += I
		// Facing north the bridge lies behind the tower: under the storeys above it.
		if (bridge_image && dir == NORTH && k == drop)
			overlays += bridge_image
	var/image/cap = image(icon, drop == top ? "siege_tower_top_open" : "siege_tower_top", dir = dir)
	cap.pixel_y = TOWER_STEP_PX * top
	overlays += cap
	if (bridge_image && dir != NORTH)
		overlays += bridge_image

/obj/structure/siege_engine/tower/set_dir(ndir)
	. = ..()
	update_icon()

/// Lowers or raises the tower's bridge according to state, from deck at (0: over a wall with no wall walk).
/obj/structure/siege_engine/tower/proc/set_bridge(state, at = 0)
	if (bridge == state && (!state || bridge_storey == at))
		return
	bridge = state
	bridge_storey = state ? at : 0
	update_icon()

/obj/structure/siege_engine/tower/Move(atom/newloc, direct)
	var/turf/from = get_turf(src)
	if (isturf(newloc) && from && newloc != from)
		var/why = tower_roll_refusal(newloc)
		if (why)
			return FALSE
	var/list/riders = tower_riders()
	. = ..()
	if (. && get_turf(src) != from)
		set_bridge(FALSE)
		tower_carry(from, riders)

/// Returns why the tower can't roll onto T, or null: something on a storey there, or a roof over it.
/obj/structure/siege_engine/tower/proc/tower_roll_refusal(turf/T)
	if (locate(/obj/roof) in T)
		return "The tower is too tall to roll under a roof."
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey > 0 && L.storey <= top_deck() && !(L in decks))
			return "Something on a storey above blocks the tower."
	return null

/// Brings the decks, ladders, riders and what lies on the decks along from turf from.
/obj/structure/siege_engine/tower/proc/tower_carry(turf/from, list/riders)
	var/turf/T = get_turf(src)
	for (var/obj/O in decks)
		O.forceMove(T)
	for (var/obj/O in ladders)
		O.forceMove(T)
	tower_place_back_ladder()
	for (var/obj/item/I in from) // any storey: the storey is checked below
		if (I.loft_item && storey_of(I) > 0 && storey_of(I) <= top_deck())
			I.forceMove(T)
	for (var/mob/living/human/H in riders)
		if (QDELETED(H) || H.loc != from)
			continue
		H.forceMove(T)
		H.loft_moved_at = world.time

/obj/structure/siege_engine/tower/siege_rotated()
	set_bridge(FALSE)
	tower_place_back_ladder()

// The wall the bridge rests on, or null.
/// Returns the siege wall in front of the tower, if any.
/obj/structure/siege_engine/tower/proc/wall()
	return siege_wall_at(get_step(src, dir), src)

/// Returns the walk floor on top of the wall in front on storey s (not another tower's deck), or null.
/obj/structure/siege_engine/tower/proc/wall_walk_at(s)
	var/turf/W = get_step(src, dir)
	if (!W)
		return null
	var/obj/structure/loft/floor = null
	for (var/obj/structure/loft/L in W)
		if (QDELETED(L) || L.storey != s || istype(L, /obj/structure/loft/siege_tower_deck))
			continue
		if (L.blocks)
			return null
		floor = L
	return floor

/// Returns the highest storey with a wall walk on the wall in front (0: none).
/obj/structure/siege_engine/tower/proc/wall_walk_storey()
	var/turf/W = get_step(src, dir)
	if (!W)
		return 0
	. = 0
	for (var/obj/structure/loft/L in W)
		if (!QDELETED(L) && L.storey > . && !istype(L, /obj/structure/loft/siege_tower_deck) && wall_walk_at(L.storey))
			. = L.storey

// Where a man crossing lands: the first clear tile beyond the wall.
/// Returns the clear turf beyond the wall where the tower's bridge lands, or null.
/obj/structure/siege_engine/tower/proc/landing()
	var/turf/W = get_step(src, dir)
	if (!W)
		return null
	var/turf/L = get_step(W, dir)
	if (!L || L.density)
		return null
	for (var/atom/movable/AM in storey_contents_at(L, 0))
		if (AM.density && !ismob(AM))
			return null
	return L

/// Returns why user can't lower the bridge now, or null. at_out gets the deck it hangs from.
/obj/structure/siege_engine/tower/proc/bridge_refusal(mob/living/user, list/at_out)
	if (!wall())
		return "There is no wall in front of \the [src] for its bridge. Push it against one and face it there."
	if (!siege_can_fight())
		return "You can't attack yet."
	var/walk = wall_walk_storey()
	if (walk > top_deck())
		return "The wall walk is higher than the top deck of \the [src]. Build it up another storey."
	if (islist(at_out))
		at_out.Cut()
		at_out += walk
	return null

/// Lowers the bridge for user after the wait. Returns TRUE when it came down.
/obj/structure/siege_engine/tower/proc/lower_bridge(mob/living/user)
	if (busy)
		return FALSE
	var/list/at = list()
	var/why = bridge_refusal(user, at)
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	busy = TRUE
	user.visible_message(SPAN_WARNING("[user] lowers the drop bridge of \the [src]!"), SPAN_NOTICE("You lower the drop bridge."))
	var/ok = do_after(user, TOWER_BRIDGE_TIME, src)
	busy = FALSE
	if (!ok || QDELETED(src) || bridge_refusal(user, at))
		return FALSE
	set_bridge(TRUE, at[1])
	playsound(get_turf(src), 'sound/weapons/smash.ogg', 70, TRUE)
	if (at[1])
		visible_message(SPAN_DANGER("The drop bridge of \the [src] crashes down onto the wall walk!"))
	return TRUE

/obj/structure/siege_engine/tower/attack_hand(mob/living/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	var/mob/living/human/H = user
	if (busy)
		return
	if (bridge && !wall())
		set_bridge(FALSE)
	// Behind the tower: up the ladder on its back.
	if (!H.loft_floor && back_ladder && get_turf(H) == get_turf(back_ladder) && (!bridge || bridge_storey))
		H.loft_climb(back_ladder)
		return
	if (!bridge)
		lower_bridge(H)
		return
	if (bridge_storey)
		to_chat(H, SPAN_NOTICE("The bridge is down from the deck level with the wall walk. Go round the back and climb the ladder to it."))
		return
	cross(H)

// Wood builds the tower up a storey.
/obj/structure/siege_engine/tower/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/stack/material/wood) && ishuman(user))
		add_storey(W, user)
		return TRUE
	return ..()

/// Returns why the tower can't be built up a storey now, or null.
/obj/structure/siege_engine/tower/proc/storey_refusal()
	if (storeys >= max_storeys)
		return "\The [src] can't be built any higher."
	if (bridge)
		return "Raise the drop bridge first."
	if (length(tower_riders()))
		return "Everyone has to come down off \the [src] first."
	var/turf/T = get_turf(src)
	for (var/obj/structure/loft/L in T)
		if (!QDELETED(L) && L.storey == storeys && !(L in decks))
			return "Something above blocks building it higher."
	if (locate(/obj/roof) in T)
		return "There is a roof over it."
	return null

/// Builds the tower up one storey with wood stack S. Returns TRUE when it went up.
/obj/structure/siege_engine/tower/proc/add_storey(obj/item/stack/S, mob/living/user)
	var/why = storey_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return FALSE
	if (S.amount < TOWER_STOREY_WOOD)
		to_chat(user, SPAN_WARNING("You need [TOWER_STOREY_WOOD] wood to build \the [src] up another storey."))
		return FALSE
	if (busy)
		return FALSE
	busy = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts building \the [src] up another storey."), SPAN_NOTICE("You start building \the [src] up another storey..."))
	var/ok = do_after(user, TOWER_RAISE_TIME, src)
	busy = FALSE
	if (!ok || QDELETED(src) || QDELETED(S) || storey_refusal() || !S.use(TOWER_STOREY_WOOD))
		return FALSE
	tower_raise()
	user.visible_message(SPAN_NOTICE("[user] builds \the [src] up to [storeys] storeys."))
	return TRUE

/// Adds one storey to the tower: a new top deck with a ladder up to it.
/obj/structure/siege_engine/tower/proc/tower_raise()
	if (storeys >= max_storeys)
		return FALSE
	storeys++
	if (decks)
		tower_add_deck(top_deck())
	update_icon()
	return TRUE

/obj/structure/siege_engine/tower/examine(mob/user)
	. = ..()
	to_chat(user, SPAN_NOTICE("It stands [storeys] storeys tall[storeys < max_storeys ? "; [TOWER_STOREY_WOOD] wood builds it up another" : ""]."))
	if (bridge)
		to_chat(user, SPAN_NOTICE(bridge_storey ? "Its drop bridge is down onto the wall walk from deck [bridge_storey]." : "Its drop bridge is down over the wall."))

/obj/structure/siege_engine/tower/verb/work_bridge()
	set category = null
	set name = "Work Drop Bridge"
	set src in range(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.stat || H.restrained() || busy)
		return
	if (!bridge)
		lower_bridge(H)
		return
	// From the deck it hangs from, from the ground beside the tower, or shoved off from the wall walk.
	var/turf/W = get_step(src, dir)
	var/shove = bridge_storey && get_turf(H) == W && storey_of_own(H) == bridge_storey
	if (!shove && (storey_of_own(H) ? (!(H.loft_floor in decks)) : !Adjacent(H)))
		to_chat(H, SPAN_WARNING("You can't reach the bridge from here."))
		return
	busy = TRUE
	H.visible_message(SPAN_WARNING(shove ? "[H] heaves at the drop bridge of \the [src] to shove it off the wall!" : "[H] hauls up the drop bridge of \the [src]."))
	var/ok = do_after(H, shove ? TOWER_SHOVE_TIME : TOWER_BRIDGE_TIME, src)
	busy = FALSE
	if (ok && !QDELETED(src) && bridge)
		set_bridge(FALSE)
		if (shove)
			visible_message(SPAN_DANGER("The drop bridge of \the [src] is shoved off the wall!"))

// Climb the tower and cross the bridge over the wall. Returns TRUE on landing.
/// Lets user cross the tower's bridge over a wall with no wall walk. Returns TRUE when they crossed.
/obj/structure/siege_engine/tower/proc/cross(mob/living/human/user, skip_wait = FALSE)
	var/turf/L = landing()
	if (!L)
		to_chat(user, SPAN_WARNING("There's nowhere clear to land beyond the wall."))
		return FALSE
	if (!skip_wait)
		user.visible_message(SPAN_WARNING("[user] climbs \the [src]!"), SPAN_NOTICE("You climb \the [src] and run for the bridge."))
		if (!do_after(user, TOWER_CROSS_TIME, src) || QDELETED(src) || !bridge || bridge_storey || landing() != L)
			return FALSE
	user.forceMove(L)
	user.visible_message(SPAN_DANGER("[user] leaps down from the siege tower's bridge!"))
	return TRUE

// Stepping between a tower deck and the next tile on a storey: only across the
// lowered bridge, onto the wall walk and back. Called from
// storey_fitting_edge_blocks (storey_fittings.dm): 1 blocks the step, -1 lets
// it through whatever else stands on that edge (the bridge lies over the
// parapet), 0 leaves it to the other checks.
/// Returns 1, -1 or 0 for a step on storey between here and dest where a siege tower deck is.
/proc/siege_tower_edge_rule(turf/here, turf/dest, storey)
	if (!siege_tower_decks_out)
		return 0
	var/obj/structure/loft/siege_tower_deck/D = siege_tower_deck_at(here, storey)
	var/obj/structure/loft/siege_tower_deck/E = siege_tower_deck_at(dest, storey)
	if (!D && !E)
		return 0
	if (D && E)
		return 1
	var/obj/structure/siege_engine/tower/T = D ? D.tower : E.tower
	if (!T || QDELETED(T) || !T.bridge || T.bridge_storey != storey)
		return 1
	var/turf/tower_turf = get_turf(T)
	var/turf/wall_turf = get_step(T, T.dir)
	if ((here == tower_turf && dest == wall_turf) || (here == wall_turf && dest == tower_turf))
		return -1
	return 1

// How many siege tower decks there are, so storey steps skip the tower checks when none (null: none yet).
var/global/siege_tower_decks_out

/// Returns the siege tower deck on T on storey, or null.
/proc/siege_tower_deck_at(turf/T, storey)
	if (!T)
		return null
	for (var/obj/structure/loft/siege_tower_deck/D in T)
		if (D.storey == storey && !QDELETED(D))
			return D
	return null

// A deck of a siege tower: a storey of the tower's own tile.
/obj/structure/loft/siege_tower_deck
	name = "siege tower deck"
	desc = "Planks laid across the timbers of a siege tower, behind a breastwork of wet hides."
	icon = 'icons/obj/ship_storeys.dmi'
	icon_state = "upper_deck"
	should_save = FALSE
	label_text = "On the siege tower - take the ladder down"
	climb_text = "You climb up into the siege tower."
	leave_text = "You climb down the ladder."
	edge_text = "The tower's breastwork. Lower the drop bridge to cross onto the wall."
	reach_out_text = "You can't reach down there from the siege tower."
	reach_in_text = "You can't reach up into the siege tower."
	var/tmp/obj/structure/siege_engine/tower/tower = null

/obj/structure/loft/siege_tower_deck/persistence_runtime_var(key)
	return key == "tower" || ..()

// The tower's own sprite shows it from outside.
/obj/structure/loft/siege_tower_deck/loft_ghost_show()
	return

/obj/structure/loft/siege_tower_deck/New()
	..()
	siege_tower_decks_out = (siege_tower_decks_out || 0) + 1

/obj/structure/loft/siege_tower_deck/Destroy()
	tower = null
	siege_tower_decks_out = max(0, (siege_tower_decks_out || 0) - 1)
	return ..()

// The ladder inside a siege tower from one deck to the next.
/obj/structure/loft_stairs/upper_ladder/siege_tower
	name = "siege tower ladder"
	desc = "A ladder up to the next deck of the siege tower. Use the up and down buttons on it."
	should_save = FALSE
	not_disassemblable = TRUE
	var/tmp/obj/structure/siege_engine/tower/tower = null

/obj/structure/loft_stairs/upper_ladder/siege_tower/persistence_runtime_var(key)
	return key == "tower" || ..()

/obj/structure/loft_stairs/upper_ladder/siege_tower/Destroy()
	tower = null
	return ..()

// The ladder against the back of a siege tower, up to its first deck. The
// tower's sprite draws it, so it has no picture of its own: stand behind the
// tower and click it, or use the up button.
/obj/structure/loft_stairs/siege_tower_back
	name = "siege tower ladder"
	desc = "The ladder up the back of the siege tower to its first deck."
	icon = null
	icon_state = null
	mouse_opacity = 0
	walk_on_climbs = FALSE
	should_save = FALSE
	no_floor_text = "The tower has no deck."
	var/tmp/obj/structure/siege_engine/tower/tower = null

/obj/structure/loft_stairs/siege_tower_back/persistence_runtime_var(key)
	return key == "tower" || ..()

/obj/structure/loft_stairs/siege_tower_back/top_turf()
	return tower && !QDELETED(tower) ? get_turf(tower) : null

/obj/structure/loft_stairs/siege_tower_back/climb_refusal(mob/living/human/H)
	if (!tower || QDELETED(tower) || get_step(tower, turn(tower.dir, 180)) != get_turf(src))
		return "There is no ladder here."
	return null

/obj/structure/loft_stairs/siege_tower_back/Destroy()
	tower = null
	return ..()

#undef TOWER_CROSS_TIME
#undef TOWER_BRIDGE_TIME
#undef TOWER_SHOVE_TIME
#undef TOWER_RAISE_TIME
#undef TOWER_STOREY_WOOD
#undef TOWER_STEP_PX
