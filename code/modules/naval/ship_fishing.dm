// ============================================================
// Fishing from ships: longlines and salt fish (docs/fishing-grounds.md)
// ------------------------------------------------------------
// Life-at-sea phase 2. Poles, rods, nets, a trawl and fishing cages already
// draw from the fishing grounds; this adds set gear a crew leaves to soak and
// the salt that keeps the catch.
//
// - A longline is a long rope of baited hooks. Used on open deep water beside
//   a deck, pier or the shore, it is paid out and buoyed: an orange buoy marks
//   it. It fishes as it soaks, fully after LONGLINE_SOAK, and anyone beside
//   the buoy can haul it back: each of its LONGLINE_HOOKS hooks may come up
//   with a fish from the ground it lies in. A line set without bait catches
//   little. Nothing ticks: the soak is worked out when the line is hauled.
// - Salt fish. Raw fish takes a unit of table salt like raw meat does, and
//   keeps twice as long.
// ============================================================

#define LONGLINE_HOOKS 10
#define LONGLINE_SOAK 12000
#define LONGLINE_CHANCE 10
#define LONGLINE_SET_TIME 30
#define LONGLINE_HAUL_TIME 50
// The open sea is wide: as for a line cast in it (FISH_DEEP_SEA_SHARE).
#define LONGLINE_SEA_SHARE 0.6

/obj/item/weapon/longline
	name = "longline"
	desc = "A long rope set with short lines and hooks, coiled in a tub. Bait it with raw meat or fish, then use it on open deep water from a deck, a pier or the shore: it is paid out under a buoy to soak, and hauled back with whatever took the hooks."
	icon = 'icons/obj/materials.dmi'
	icon_state = "rope_4"
	w_class = ITEM_SIZE_NORMAL
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	attack_verb = list("whipped")
	var/baited = FALSE

/obj/item/weapon/longline/examine(mob/user, distance = -1)
	..()
	to_chat(user, baited ? SPAN_NOTICE("Its hooks are baited.") : SPAN_NOTICE("Its hooks are bare. Raw meat or fish baits them."))

/obj/item/weapon/longline/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers/food/snacks/meat) && !istype(W, /obj/item/weapon/reagent_containers/food/snacks/rawfish))
		return ..()
	if (baited)
		to_chat(user, SPAN_WARNING("\The [src] is already baited."))
		return
	var/bait_name = W.name
	user.drop_from_inventory(W)
	qdel(W)
	baited = TRUE
	to_chat(user, SPAN_NOTICE("You cut up \the [bait_name] and bait every hook of \the [src]."))

// The buoy over a set line.
/obj/structure/buoy/longline
	name = "longline buoy"
	desc = "An orange buoy on a line that runs down to a string of hooks soaking below. Stand beside it and haul the line in to see what took them."
	icon_state = "buoy_o0"
	base_icon_state = "buoy_o"
	anchored = TRUE
	not_movable = TRUE
	var/baited = FALSE
	var/set_at = 0
	var/tmp/hauling = FALSE

/obj/structure/buoy/longline/persistence_runtime_var(key)
	return key == "set_at" || key == "hauling" || ..()

// The time the server was down does not soak the line: a restored line soaks
// again from now.
/obj/structure/buoy/longline/after_load()
	..()
	set_at = world.time
	update_icon()

// 0 to 1: how far the line has soaked.
/// Returns how soaked the longline is, from 0 to 1.
/obj/structure/buoy/longline/proc/soak()
	return clamp((world.time - set_at) / LONGLINE_SOAK, 0, 1)

/obj/structure/buoy/longline/examine(mob/user, distance = -1)
	..()
	var/s = soak()
	if (s >= 1)
		to_chat(user, SPAN_NOTICE("The line has soaked long enough. Haul it in."))
	else
		to_chat(user, SPAN_NOTICE("The line has soaked [round(s * 100)]% of the time it needs[baited ? "" : ", and its hooks are bare"]."))

/obj/structure/buoy/longline/attack_hand(mob/user)
	if (!ishuman(user))
		return ..()
	longline_haul(src, user)

// Why H cannot set a longline on water T, or null.
/// Returns the reason H cannot set a longline at T, or null when allowed.
/proc/longline_refusal(mob/living/human/H, turf/T)
	if (!fish_water_kind(T) || !fish_water_deep(T))
		return "a longline needs open deep water"
	if (!fish_cast_water_open(T))
		return "that water is covered"
	if (storey_locate_at(/obj/structure/buoy/longline, T, 0))
		return "a line is already set there"
	if (!within_reach(H, T))
		return "stand beside the water"
	if (!H.fishing_footing())
		return "you need a deck, a pier or the shore under you"
	if (H.stat || H.lying || H.restrained())
		return "you are in no state to set a line"
	return null

// H pays out longline W on water T (turf/floor/beach/water attackby hook).
/// Has H set longline W at turf T after a delay. Returns TRUE when set.
/proc/longline_set(obj/item/weapon/longline/W, mob/living/human/H, turf/T)
	var/why = longline_refusal(H, T)
	if (why)
		to_chat(H, SPAN_WARNING("You cannot set the line: [why]."))
		return FALSE
	H.visible_message(SPAN_NOTICE("[H] pays out a longline over the side and buoys it."), SPAN_NOTICE("You start paying out the line."))
	if (!hull_wait(H, LONGLINE_SET_TIME, T) || QDELETED(W) || W.loc != H || longline_refusal(H, T))
		return FALSE
	var/obj/structure/buoy/longline/B = new(T)
	B.baited = W.baited
	B.set_at = world.time
	B.update_icon()
	H.drop_from_inventory(W)
	qdel(W)
	to_chat(H, SPAN_NOTICE("The line is set. Give it about [round(LONGLINE_SOAK / 600)] minutes to soak, then haul it in at the buoy.[B.baited ? "" : " Its hooks are bare and will take little."]"))
	return TRUE

// One hook's chance to come up with a fish, in percent.
/// Returns the percent chance a longline hooks something at T, from bait, ground and soak time.
/proc/longline_hook_chance(turf/T, datum/fishing_ground/G, baited, soak)
	. = fish_tool_chance(list(0, LONGLINE_CHANCE), baited, G) * soak
	if (G.kind == FISH_WATER_SALT)
		. *= LONGLINE_SEA_SHARE
	. = min(95, . * fish_condition_factor_at(T, G.kind))

// Fish come up off the hooks of line B, landing at H's feet. Returns the number.
/// Works out what longline buoy B catches for H and returns the number caught.
/proc/longline_catch(obj/structure/buoy/longline/B, mob/living/human/H)
	var/turf/T = get_turf(B)
	var/datum/fishing_ground/G = fishing_ground_at(T)
	if (!G)
		return 0
	var/chance = longline_hook_chance(T, G, B.baited, B.soak())
	var/shoal = fish_shoal_at(T)
	. = 0
	for (var/hook = 1 to LONGLINE_HOOKS)
		if (!prob(round(chance)))
			continue
		if (!fish_land_one(H, T, G, G.kind, B.baited, FALSE, shoal))
			break
		.++

// H hauls in the line under buoy B. TRUE when it came in.
/// Has H haul in longline buoy B after a delay. Returns TRUE when hauled.
/proc/longline_haul(obj/structure/buoy/longline/B, mob/living/human/H)
	if (B.hauling || !within_reach(H, B) || H.stat || H.lying || H.restrained())
		return FALSE
	B.hauling = TRUE
	H.visible_message(SPAN_NOTICE("[H] hauls in the longline hand over hand."), SPAN_NOTICE("You start hauling in the line."))
	var/done = hull_wait(H, LONGLINE_HAUL_TIME, B)
	if (QDELETED(B))
		return FALSE
	B.hauling = FALSE
	if (!done || !within_reach(H, B))
		return FALSE
	var/turf/fishing_site = get_turf(B)
	var/landed = longline_catch(B, H)
	var/obj/item/weapon/longline/L = new(get_turf(H))
	H.put_in_hands(L)
	qdel(B)
	if (landed)
		to_chat(H, SPAN_NOTICE("The line comes in with [landed] fish on its hooks."))
		H.adaptStat("dexterity", 1)
	else
		var/datum/fishing_ground/G = fishing_ground_at(fishing_site, FALSE)
		to_chat(H, (G && G.available() < 1) ? "The hooks come up bare. These waters are fished out for now." : "The hooks come up bare.")
	return TRUE

#undef LONGLINE_HOOKS
#undef LONGLINE_SOAK
#undef LONGLINE_CHANCE
#undef LONGLINE_SET_TIME
#undef LONGLINE_HAUL_TIME
#undef LONGLINE_SEA_SHARE
