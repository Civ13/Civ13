// ============================================================
// Research Tree - the field research kit
// ------------------------------------------------------------
// Any research bench folds into a carried case (Val 2026-12-27: inspecting a
// structure needs it near the bench, and a built bench can't go to it).
// Folded, it keeps its books, writing tool, subject, queue and supplies, and
// clicking a structure or device of its subject with it makes the same 15
// second inspection as "Inspect Nearby Structure", into the book inside. Used
// in hand, it is a research bench again.
//
// The case holds the books themselves and plain saved fields, never the bench
// structure: only items cross between regions with a character
// (region_travel_generic_type_ok()).
// ============================================================

/// Deciseconds to set the bench up or fold it.
#define FIELD_KIT_SETUP_TIME 20

/obj/structure/research_bench/verb/fold_up_verb()
	set name = "Fold Up"
	set category = null
	set src in oview(1)
	fold_up(usr)

/obj/structure/research_bench/MouseDrop(atom/over_object, src_location, over_location, src_control, over_control, params)
	if (over_object == usr && ishuman(usr))
		fold_up(usr)
		return
	return ..()

/// Returns why H cannot fold this bench now, or null when they can.
/obj/structure/research_bench/proc/fold_problem(mob/living/human/H)
	if (!istype(H) || H.stat != CONSCIOUS || H.incapacitated() || !H.can_use_hands() || !isturf(loc) || !H.Adjacent(src))
		return "You can't reach \the [src]."
	if (istype(src, /obj/structure/research_bench/adminbench))
		return "\The [src] doesn't fold."
	if (writing)
		return "Someone is writing at \the [src]."
	// Under faction research a bench belongs to its faction, as for a wrench or hammer.
	if (!book_mode() && faction && faction != "none" && H.civilization != faction)
		return "\The [src] belongs to the [faction]."
	return null

/// Folds the bench into its case and hands it to H. Returns the case, or null.
/obj/structure/research_bench/proc/fold_up(mob/living/human/H)
	var/problem = fold_problem(H)
	if (!problem && !do_after(H, FIELD_KIT_SETUP_TIME, src))
		return null
	if (QDELETED(src))
		return null
	problem = problem || fold_problem(H)
	if (problem)
		if (ismob(H))
			to_chat(H, SPAN_WARNING(problem))
		return null
	var/obj/item/weapon/field_research_kit/F = new(get_turf(src))
	F.pack_from(src)
	H.visible_message("[H] folds up \the [src].", "You fold \the [src] into \a [F][F.packed_book() ? " with its books inside" : ""].")
	H.put_in_hands(F)
	qdel(src)
	return F

// ------------------------------------------------------------
// The folded case
// ------------------------------------------------------------

/obj/item/weapon/field_research_kit
	name = "field research kit"
	desc = "A research bench folded into a wooden case with a handle. Its books and writing tool are carried inside."
	icon = 'icons/obj/field_research_kit.dmi' // tests/sprites/create_field_research_kit.py
	icon_state = "kit"
	item_state = "briefcase"
	w_class = ITEM_SIZE_LARGE
	force = WEAPON_FORCE_WEAK
	throwforce = WEAPON_FORCE_WEAK
	flammable = TRUE
	attack_verb = list("battered", "whacked")
	// The bench's own saved state; see /obj/structure/research_bench.
	var/assigned_node = null
	var/research_queue = ""
	var/research_supplies = ""
	var/tier = 0
	var/era_floor = 0
	var/faction = null
	var/rushed = FALSE

/// Takes over everything bench B holds and remembers.
/obj/item/weapon/field_research_kit/proc/pack_from(obj/structure/research_bench/B)
	// In order: the first book is the one research is written into.
	for (var/atom/movable/A in B.contents.Copy())
		A.forceMove(src)
	assigned_node = B.assigned_node
	research_queue = B.research_queue
	research_supplies = B.research_supplies
	tier = B.tier
	era_floor = B.era_floor
	faction = B.faction
	rushed = B.rushed

/// Gives everything inside to bench B, just set up. The caller deletes the case.
/obj/item/weapon/field_research_kit/proc/unpack_into(obj/structure/research_bench/B)
	for (var/atom/movable/A in contents.Copy())
		A.forceMove(B)
	B.assigned_node = get_research_node(assigned_node) ? assigned_node : null
	B.research_queue = research_queue
	B.research_supplies = research_supplies
	B.tier = tier
	B.era_floor = era_floor
	B.faction = faction
	B.rushed = rushed
	B.after_load() // brings carried tiers back within this land's bounds

/// Returns the highest era tier this bench has worked at, which it keeps when carried to a younger land.
/obj/item/weapon/field_research_kit/proc/era_reached()
	return max(era_floor, min(MAX_BENCH_TIER, map ? map.ordinal_age : 0))

/// Returns the book research is written into, or null.
/obj/item/weapon/field_research_kit/proc/packed_book()
	return locate(/obj/item/weapon/book) in contents

/obj/item/weapon/field_research_kit/examine(mob/user)
	..()
	var/obj/item/weapon/book/B = packed_book()
	var/datum/research_node/N = get_research_node(assigned_node)
	to_chat(user, B ? "[B] is inside[N ? ", set to <b>[N.name]</b>" : ""]." : "There is no book inside.")
	to_chat(user, "Use it in hand to set the bench up. With a book and subject in it, use it on a structure or device of that subject to inspect it on the spot.")

/obj/item/weapon/field_research_kit/attack_self(mob/user)
	set_up_bench(user)
	return TRUE

/// Returns TRUE when a bench can stand on turf T, on user's storey.
/obj/item/weapon/field_research_kit/proc/bench_room(turf/T, mob/living/human/user)
	if (!T || T.density || T.z != user.z)
		return FALSE
	if (user.loft_floor && !loft_at(T, user.loft_floor.storey))
		return FALSE
	for (var/obj/O in storey_contents(T, user))
		if (O.density || istype(O, /obj/structure/research_bench))
			return FALSE
	return TRUE

/// Sets the bench up in front of user. Returns the bench, or null.
/obj/item/weapon/field_research_kit/proc/set_up_bench(mob/living/human/user)
	if (!istype(user) || user.incapacitated() || !isturf(user.loc) || !map)
		return null
	var/turf/T = get_step(user, user.dir)
	if (!bench_room(T, user))
		to_chat(user, SPAN_WARNING("There's no room in front of you to set up \the [src]."))
		return null
	if (!do_after(user, FIELD_KIT_SETUP_TIME, T))
		return null
	if (QDELETED(src) || !user.item_is_in_hands(src) || !bench_room(T, user))
		return null
	// A bench standing under faction research counts toward its faction's cap.
	var/owner = map.book_research_enabled() ? null : (faction || map.bench_owner_faction(user))
	if (owner && map.count_faction_benches(owner) >= map.get_bench_cap(owner))
		to_chat(user, SPAN_WARNING("The [owner] already have as many research benches as they can support ([map.get_bench_cap(owner)])."))
		return null
	faction = owner
	user.remove_from_mob(src)
	var/obj/structure/research_bench/B = new(T)
	B.storey_fitting_from_builder(user)
	unpack_into(B)
	user.visible_message("[user] sets up \a [B].", "You set up \the [B].")
	qdel(src)
	return B

// Clicking a structure or device of the subject inspects it. Anything else,
// and a kind already inspected, takes the click as it always does.
/obj/item/weapon/field_research_kit/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (ishuman(user) && isobj(A) && user.a_intent != I_HARM && inspection_node() && research_inspectable(user, A, assigned_node))
		inspect_with(user, A)
		return TRUE
	. = ..()
	if (!. && ishuman(user) && istype(A, /obj/structure) && user.a_intent != I_HARM)
		to_chat(user, SPAN_NOTICE(inspection_refusal(A)))

/// Returns the subject this case can take inspection notes on, or null.
/obj/item/weapon/field_research_kit/proc/inspection_node()
	var/obj/item/weapon/book/B = packed_book()
	if (!map?.book_research_enabled() || !B || !get_research_node(assigned_node) || B.has_research_chapter(assigned_node))
		return null
	return assigned_node

/// Returns the line telling a player why target can't be inspected with this case.
/obj/item/weapon/field_research_kit/proc/inspection_refusal(obj/target)
	var/node_id = inspection_node()
	if (!node_id)
		return "Set up \the [src], put a book on the bench and choose an unfinished subject before inspecting things with it."
	var/datum/research_node/N = get_research_node(node_id)
	if (research_node_makes(node_id, target))
		return "You have already inspected this kind of thing for <b>[N.name]</b>."
	return "\The [target] has nothing to do with <b>[N.name]</b>."

/// Has H inspect target with the folded bench in hand. Returns TRUE when it earned discovery points.
/obj/item/weapon/field_research_kit/proc/inspect_with(mob/living/human/H, obj/target)
	var/node_id = inspection_node()
	var/obj/item/weapon/book/B = packed_book()
	if (!node_id || !research_inspectable(H, target, node_id) || !research_inspection_wait(H, target, target))
		return FALSE
	if (QDELETED(src) || !H.item_is_in_hands(src) || !within_reach(H, target))
		return FALSE
	if (packed_book() != B || inspection_node() != node_id)
		return FALSE
	return research_inspection_record(H, target, B, node_id) > 0

#undef FIELD_KIT_SETUP_TIME
