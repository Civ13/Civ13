// Cave life in natural caverns (phase 2d of the underground storeys plan,
// docs/rock-storeys.md "Cave life").
//
// A cavern opened in the rock (storey_rock_caverns.dm) is laid with what the
// land's seed puts on its floor, beside the bats and bears of
// storey_cave_fauna.dm:
// - guano heaps under bat roosts: a shovel digs out bat guano, a rich
//   fertilizer, with crusts of saltpeter (nitre) from the old heap's base;
// - clumps of cave mushrooms, picked by hand;
// - blind cave fish in the underground pools, caught with a rod or net.
// Each gives a little and comes back slowly, worked out when someone next
// uses it (like the pools seeping back), so nothing ticks while no one is
// there. What it gives lands on the cavern floor at the user's feet.

#define CAVE_GUANO_CHANCE 0.03    // share of cavern floor tiles under a bat roost
#define CAVE_MUSHROOM_CHANCE 0.04 // share of cavern floor tiles with mushrooms
#define CAVE_LIFE_REGROW (60 MINUTES) // time for one unit to come back
#define CAVE_GUANO_MAX 3          // shovelfuls a heap holds
#define CAVE_MUSHROOM_MAX 2       // pickings a clump holds
#define CAVE_FISH_MAX 3           // fish a pool holds

/// Lays the cave life of the cavern floor tile of storey at T, from the land's seed. Called by rock_cavern_lay on a dry floor tile.
/proc/cave_life_lay(turf/T, storey)
	if (!T)
		return null
	if (rock_cavern_jitter("caveguano", T.x, T.y, storey) < CAVE_GUANO_CHANCE)
		var/obj/structure/cave_guano/G = new(T)
		G.storey_fitting_put(storey)
		return G
	if (rock_cavern_jitter("cavemushroom", T.x, T.y, storey) < CAVE_MUSHROOM_CHANCE)
		var/obj/structure/cave_mushrooms/M = new(T)
		M.storey_fitting_put(storey)
		return M
	return null

/// How many units a cave growth holding at most cap has at now, having had left at since (0 = never used): one back per CAVE_LIFE_REGROW.
/proc/cave_life_regrown(left, since, cap, now = world.time)
	if (!since)
		return cap
	return clamp(left + round(max(0, now - since) / CAVE_LIFE_REGROW), 0, cap)

//////// Guano ////////

/obj/item/stack/dung/guano
	name = "bat guano"
	desc = "Dry droppings dug from under a bat roost. A rich fertilizer for your plants."
	singular_name = "bat guano"
	color = "#d8ccb0"
	fertilizer_value = 40

/obj/structure/cave_guano
	name = "guano heap"
	desc = "A pale heap of bat droppings built up under a roost, crusted with white nitre at its base. Dig it out with a shovel."
	icon = 'icons/effects/pooeffect.dmi'
	icon_state = "dry_dung"
	color = "#d8ccb0"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/tmp/left = CAVE_GUANO_MAX
	var/tmp/dug_at = 0

/obj/structure/cave_guano/examine(mob/user)
	. = ..()
	if (cave_life_regrown(left, dug_at, CAVE_GUANO_MAX) <= 0)
		to_chat(user, SPAN_NOTICE("It has been dug down to the rock. The bats will build it up again in time."))

/obj/structure/cave_guano/attackby(obj/item/W, mob/user)
	if (!is_tool(W, TOOL_SHOVEL) || !ishuman(user))
		return ..()
	left = cave_life_regrown(left, dug_at, CAVE_GUANO_MAX)
	if (left <= 0)
		to_chat(user, SPAN_WARNING("It is dug down to the rock. Come back once the bats have built it up again."))
		return TRUE
	if (!do_after(user, 50, src))
		return TRUE
	left = cave_life_regrown(left, dug_at, CAVE_GUANO_MAX)
	if (left <= 0)
		return TRUE
	left--
	dug_at = world.time
	rock_storey_drop(get_turf(user), storey_fitting, /obj/item/stack/dung/guano, rand(3, 5))
	rock_storey_drop(get_turf(user), storey_fitting, /obj/item/stack/ore/saltpeter, rand(1, 2))
	to_chat(user, SPAN_NOTICE("You dig out bat guano and crusts of saltpeter from the base of the heap."))
	return TRUE

//////// Mushrooms ////////

/obj/structure/cave_mushrooms
	name = "cave mushrooms"
	desc = "A clump of pale mushrooms growing in the damp dark of the cavern. Pick them by hand."
	icon = 'icons/obj/food/food.dmi'
	icon_state = "mushrooms"
	color = "#e8e0d0"
	anchored = TRUE
	density = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/tmp/left = CAVE_MUSHROOM_MAX
	var/tmp/picked_at = 0

/obj/structure/cave_mushrooms/update_icon()
	alpha = cave_life_regrown(left, picked_at, CAVE_MUSHROOM_MAX) > 0 ? 255 : 90

/obj/structure/cave_mushrooms/attack_hand(mob/user)
	if (!ishuman(user))
		return ..()
	left = cave_life_regrown(left, picked_at, CAVE_MUSHROOM_MAX)
	if (left <= 0)
		to_chat(user, SPAN_WARNING("Only stubs are left. They will grow back in time."))
		return
	left--
	picked_at = world.time
	rock_storey_drop(get_turf(user), storey_fitting, /obj/item/weapon/reagent_containers/food/snacks/grown/mushroom, 1)
	to_chat(user, SPAN_NOTICE("You pick a bunch of cave mushrooms."))
	update_icon()

//////// Blind fish ////////

/obj/item/weapon/reagent_containers/food/snacks/rawfish/cave
	name = "raw blind cave fish"
	desc = "A small pale fish with no eyes, from an underground pool. Should probably cook it first."
	color = "#f0dcdc"

/obj/structure/sink/puddle/nomosquitoes/cave/var/tmp/fish_left = CAVE_FISH_MAX
/obj/structure/sink/puddle/nomosquitoes/cave/var/tmp/fished_at = 0
/obj/structure/sink/puddle/nomosquitoes/cave/var/tmp/fishing = FALSE

/// How many blind fish the pool holds now.
/obj/structure/sink/puddle/nomosquitoes/cave/proc/cave_fish_left()
	return cave_life_regrown(fish_left, fished_at, CAVE_FISH_MAX)

/// Takes a fish out of the pool. Returns FALSE when there is none.
/obj/structure/sink/puddle/nomosquitoes/cave/proc/cave_fish_take()
	fish_left = cave_fish_left()
	if (fish_left <= 0)
		return FALSE
	fish_left--
	fished_at = world.time
	return TRUE

/// Fishes this pool with gear G for user, in the fishing window where user can have one. Returns TRUE when handled.
/obj/structure/sink/puddle/nomosquitoes/cave/proc/cave_fish(obj/item/weapon/fishing/G, mob/living/user)
	if (istype(G, /obj/item/weapon/fishing/trawl))
		to_chat(user, SPAN_WARNING("A trawl is for the open sea."))
		return TRUE
	if (istype(G, /obj/item/weapon/fishing/net) || !angling_open(user, G, loc, src))
		cave_fish_wait(user)
	return TRUE

/// Has user wait for a bite: a blind cave fish now and then. Returns the number of fish landed.
/obj/structure/sink/puddle/nomosquitoes/cave/proc/cave_fish_wait(mob/living/user)
	. = 0
	if (fishing)
		to_chat(user, SPAN_WARNING("Someone is already fishing this pool."))
		return
	fishing = TRUE
	user.visible_message(SPAN_NOTICE("[user] starts fishing the underground pool."), SPAN_NOTICE("You start fishing the dark water."))
	var/done = do_after(user, 100, src)
	fishing = FALSE
	if (!done || QDELETED(src))
		return
	if (!cave_fish_left())
		to_chat(user, SPAN_NOTICE("Nothing bites. The pool seems fished out for now."))
		return
	if (!prob(CAVE_POOL_CHANCE) || !cave_fish_take())
		to_chat(user, SPAN_NOTICE("Nothing bites this time."))
		return
	rock_storey_drop(get_turf(user), storey_fitting, /obj/item/weapon/reagent_containers/food/snacks/rawfish/cave, 1)
	to_chat(user, SPAN_NOTICE("You pull a pale, eyeless fish from the dark water."))
	return 1

#undef CAVE_GUANO_CHANCE
#undef CAVE_MUSHROOM_CHANCE
#undef CAVE_LIFE_REGROW
#undef CAVE_GUANO_MAX
#undef CAVE_MUSHROOM_MAX
#undef CAVE_FISH_MAX
