// Crafting from nearby containers. The Crafting window, hand recipes'
// second materials and tools (config/craft_needs.json), wood handles and the
// component benches' "Load from storage" all reach into the same containers a
// player could open where they stand:
// - bags, boxes and toolboxes the character carries or wears,
// - storage structures (baskets, chests, racks, the parts cabinet) and open
//   crates or closets within reach, and bags lying on a tile within reach,
// - for a bench, the same storage around the bench itself.
// The storage window's own rules decide access (locks, open lids), and a
// container nobody has searched only offers the things this character has
// already seen in it (storage_search.dm). Hidden compartments never count, and
// neither do the bags of someone lying beside you. Only one level is searched:
// a box inside a chest stays closed.
// - aboard a vehicle, every crate, locker and cargo hold on it, even shut ones,
//   unless a lock keeps them shut; the walk to fetch from one out of reach adds
//   to the time the craft takes (craft_storage_fetch_time()).

#define CRAFT_STORAGE_ITEM_LIMIT 96 // things looked at per scan, around cluttered workshops

// Filling the Crafting window asks what is within reach once or more for every
// row, and nothing can move while it does. The first answer is kept from
// craft_reach_begin() to craft_reach_end(), and never past the current tick.
var/global/datum/craft_reach/craft_reach_kept = null

/datum/craft_reach
	should_save = FALSE
	var/mob/living/human/viewer // holder: whose reach this is. It is dropped before the tick ends (craft_reach_end()).
	var/taken_at
	var/list/holders
	var/list/items
	var/list/candidates
	var/list/tools
	var/handle_known = FALSE
	var/obj/item/weapon/material/handle/handle // carried: by the viewer or near them, for as long as this is kept

/// Starts keeping what H can reach, until craft_reach_end() or the end of this tick.
/proc/craft_reach_begin(mob/living/human/H)
	craft_reach_kept = new
	craft_reach_kept.viewer = H
	craft_reach_kept.taken_at = world.time

/// Forgets what craft_reach_begin() kept. Called before anything is spent or moved.
/proc/craft_reach_end()
	craft_reach_kept = null

/// Returns what is being kept for H right now, or null.
/proc/craft_reach_for(mob/living/human/H)
	if (craft_reach_kept && craft_reach_kept.viewer == H && craft_reach_kept.taken_at == world.time)
		return craft_reach_kept
	return null

/// Returns the turfs within reach of center (its own tile and open neighbours it can reach).
/proc/craft_storage_reach_turfs(atom/movable/center)
	. = list()
	var/turf/here = get_turf(center)
	if (!here)
		return
	. += here
	if (!isturf(center.loc))
		return
	for (var/turf/T in range(1, here))
		if (T != here && !T.density && T.Adjacent(center))
			. += T

/// Returns the containers whose contents H may craft from, and those around the bench near when given.
/proc/craft_storage_holders(mob/living/human/H, atom/movable/near = null)
	. = list()
	if (QDELETED(H) || H.stat || H.restrained())
		return
	var/datum/craft_reach/kept = near ? null : craft_reach_for(H)
	if (kept)
		if (kept.holders)
			return kept.holders
		kept.holders = .
	for (var/obj/item/weapon/storage/S in storage_window_carried_holders(H))
		if (storage_window_access(H, S))
			. |= S
	var/list/sites = craft_storage_reach_turfs(H)
	if (near && !QDELETED(near) && isturf(near.loc) && near.Adjacent(H))
		sites |= craft_storage_reach_turfs(near)
	for (var/turf/T in sites)
		for (var/atom/movable/A in T) // any storey: the storey is checked below
			// Only these hold anything. Tall buildings have many floors and walls on a tile, so they go first.
			if (A == H || A == near || istype(A, /obj/structure/loft) || (!istype(A, /obj/structure) && !istype(A, /obj/item/weapon/storage)))
				continue
			// A chest on the loft above or in the cellar below the same tile is out of reach (loft_storeys.dm).
			if (storey_out_of_reach(A, H))
				continue
			var/obj/item/weapon/storage/S = null
			if (istype(A, /obj/structure))
				S = storage_window_structure_holder(A)
			else if (istype(A, /obj/item/weapon/storage) && !A.anchored)
				S = A
			if (S && storage_window_access(H, S))
				. |= S
	// Aboard a vehicle, every store on it is within a short walk (vehicle_store.dm).
	. |= craft_storage_aboard_holders(H)

/// Returns TRUE when holder S is carried or worn by H.
/proc/craft_storage_carried(mob/living/human/H, atom/S)
	var/atom/holder = S ? S.loc : null
	for (var/depth in 1 to 3)
		if (holder == H)
			return TRUE
		if (!holder || isturf(holder))
			return FALSE
		holder = holder.loc
	return FALSE

/// Returns TRUE when H knows item I is in holder S and may craft with it from there.
/proc/craft_storage_item_usable(mob/living/human/H, obj/item/I, atom/S)
	if (QDELETED(I) || I.anchored || I.loc != S || I.hidden_from_wards() || I.extraction_surface_source || I.magic_repo_id)
		return FALSE
	if (!isnull(I.health) && I.health <= 0 && !istype(I, /obj/item/stack))
		return FALSE
	// A parts cabinet's drawers are labelled: what it holds is known at a glance.
	if (istype(S?.loc, /obj/structure/storage_container/parts_cabinet))
		return TRUE
	return craft_storage_carried(H, S) || storage_item_seen(I, H)

/// Returns the items in nearby containers that H may craft with (bench near widens the reach).
/proc/craft_storage_items(mob/living/human/H, atom/movable/near = null, limit = CRAFT_STORAGE_ITEM_LIMIT)
	. = list()
	var/datum/craft_reach/kept = (near || limit != CRAFT_STORAGE_ITEM_LIMIT) ? null : craft_reach_for(H)
	if (kept)
		if (kept.items)
			return kept.items
		kept.items = .
	var/visited = 0
	for (var/atom/S in craft_storage_holders(H, near))
		for (var/obj/item/I in S.contents)
			if (++visited > limit)
				return
			if (craft_storage_item_usable(H, I, S))
				. += I

/// Returns the container holding I when H may craft with I from there, or null.
/proc/craft_storage_holder_of(mob/living/human/H, obj/item/I, atom/movable/near = null)
	if (QDELETED(H) || QDELETED(I))
		return null
	var/atom/S = I.loc
	if (!istype(S, /obj/item/weapon/storage) && !istype(S, /obj/structure/closet))
		return null
	if (!(S in craft_storage_holders(H, near)) || !craft_storage_item_usable(H, I, S))
		return null
	return S

/// Redraws container S (and any open storage strip) after crafting took something from it.
/proc/craft_storage_refresh(atom/S)
	if (istype(S, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/ST = S
		ST.update_icon()
		for (var/mob/M in range(1, get_turf(ST)))
			if (M.s_active == ST && M.client)
				ST.show_to(M)
	var/obj/structure/owner = istype(S, /obj/structure) ? S : (istype(S?.loc, /obj/structure) ? S.loc : null)
	if (owner)
		owner.update_icon() // a closet, or the structure around an internal storage

/// Takes I out of its container onto where. Returns TRUE when it arrived.
/proc/craft_storage_take_out(obj/item/I, atom/where)
	if (QDELETED(I) || !where)
		return FALSE
	var/atom/S = I.loc
	if (istype(S, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/ST = S
		if (!ST.remove_from_storage(I, where))
			return FALSE
	else if (istype(S, /obj/structure/closet))
		I.forceMove(where)
	else
		return FALSE
	craft_storage_refresh(S)
	return !QDELETED(I) && I.loc == where

/// Takes I out of its container into one of H's free hands. Returns TRUE when held.
/proc/craft_storage_take_to_hand(mob/living/human/H, obj/item/I)
	if (QDELETED(H) || QDELETED(I) || (H.get_active_hand() && H.get_inactive_hand()))
		return FALSE
	var/atom/S = I.loc
	var/original_layer = I.layer
	var/original_plane = I.plane
	if (!craft_storage_take_out(I, H))
		return FALSE
	I.pickup(H)
	if (H.put_in_active_hand(I) || H.put_in_inactive_hand(I))
		return TRUE
	// The item never entered a hand. Return it directly to its original holder.
	if (!QDELETED(I) && I.loc == H && !QDELETED(S) && I.forceMove(S) && !QDELETED(I) && I.loc == S)
		I.layer = original_layer
		I.plane = original_plane
		if (istype(S, /obj/item/weapon/storage))
			I.on_enter_storage(S)
		craft_storage_refresh(S)
	if (!QDELETED(I) && I.loc == H)
		I.forceMove(get_turf(H))
	return FALSE

/// Puts I, held by H, straight back into container S. Returns TRUE when it went back.
/proc/craft_storage_put_back(mob/living/human/H, obj/item/I, atom/S)
	if (QDELETED(H) || QDELETED(I) || QDELETED(S) || I.loc != H)
		return FALSE
	if (!H.transfer_held_item_to(I, S))
		return FALSE
	if (istype(S, /obj/item/weapon/storage))
		I.on_enter_storage(S)
	craft_storage_refresh(S)
	return TRUE

/// Spends item I found for a craft: off the body, out of its container, then deleted.
/proc/craft_storage_spend(mob/living/human/H, obj/item/I)
	if (QDELETED(I))
		return
	var/atom/S = I.loc
	if (S == H)
		H.drop_from_inventory(I)
	else if (istype(S, /obj/item/weapon/storage) || istype(S, /obj/structure/closet))
		craft_storage_take_out(I, get_turf(H))
	qdel(I)

/// Uses amount from stack ST wherever it lies, redrawing its container. Returns TRUE when paid.
/proc/craft_storage_use_stack(obj/item/stack/ST, amount)
	if (QDELETED(ST))
		return FALSE
	var/atom/S = ST.loc
	. = ST.use(amount)
	if (. && (istype(S, /obj/item/weapon/storage) || istype(S, /obj/structure/closet)))
		craft_storage_refresh(S)

#undef CRAFT_STORAGE_ITEM_LIMIT
