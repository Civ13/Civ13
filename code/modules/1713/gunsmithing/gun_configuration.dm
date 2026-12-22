// Bounded gun-owned configuration. No timers, world scans or ammunition conversion.
/obj/item/weapon/gun
	var/tmp/gun_work_busy = FALSE
	var/configuration_base_ergonomics = null
	var/configuration_base_weight = null
	var/tmp/list/configuration_base_actions
	var/tmp/list/configuration_base_verbs
	var/obj/item/weapon/gun_mount/optic_rail // carried

/obj/item/weapon/gun_mount
	name = "dovetail-to-Picatinny rail adapter"
	desc = "A removable dovetail clamp with a Picatinny optic rail. Requires a screwdriver; remove its optic before removing the rail."
	icon = 'icons/obj/guns/mounts.dmi'
	icon_state = "dovetail_rail"
	w_class = ITEM_SIZE_SMALL
	weight = 0.15
	var/input_mount = "dovetail"
	var/output_mount = "picatinny"
	var/tmp/mount_busy = FALSE

/obj/item/weapon/gun_mount/persistence_runtime_var(key)
	return key == "mount_busy" || ..()

/obj/item/weapon/attachment
	var/tmp/configuration_busy = FALSE

/obj/item/weapon/attachment/persistence_runtime_var(key)
	return (key in list("configuration_busy", "ongun", "zoomed", "looking", "actions", "azoom")) || ..()

/obj/item/weapon/gun/persistence_runtime_var(key)
	return (key in list("gun_work_busy", "configuration_base_actions", "configuration_base_verbs", "actions", "scope_image", "barrel_image", "bayonet_image", "under_image", "launcher_image", "mag_image")) || ..()

/// Returns the attachment slot that part P occupies, or zero when it is not an attachment.
/obj/item/weapon/gun/proc/configuration_slot(obj/item/P)
	if (istype(P, /obj/item/weapon/attachment/bayonet))
		return ATTACH_BAYONET // a bayonet saved before the bayonet slot existed still carries the muzzle bit
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		return A.attachment_type
	if (istype(P, /obj/item/weapon/gun/launcher/grenade/underslung))
		return ATTACH_UNDER
	return 0

/// Returns the list of attachments currently fitted to the gun.
/obj/item/weapon/gun/proc/configuration_parts()
	var/list/parts = list()
	for (var/obj/item/P in contents)
		if (configuration_slot(P) && P:A_attached) parts |= P
	if (optic_rail && optic_rail.loc == src)
		for (var/obj/item/weapon/attachment/scope/A in optic_rail.contents)
			if (A.A_attached) parts |= A
	return parts

/// Records the gun's base actions, verbs and ergonomics before attachments change them.
/obj/item/weapon/gun/proc/initialize_configuration()
	if (optic_rail && optic_rail.loc != src) optic_rail = null
	if (!configuration_base_actions)
		configuration_base_actions = actions ? actions.Copy() : list()
		configuration_base_verbs = verbs.Copy()
		for (var/obj/item/weapon/attachment/A in configuration_parts())
			configuration_base_actions -= A.actions
			configuration_base_verbs -= A.verbs
	if (isnull(configuration_base_ergonomics))
		// Old saves contain effective ergonomics; recover their pre-attachment value.
		var/factor = 1
		for (var/obj/item/weapon/attachment/A in configuration_parts())
			if (A.A_attached && A.ergonomics > 0) factor *= A.ergonomics
		configuration_base_ergonomics = ergonomics / factor
	if (isnull(configuration_base_weight)) configuration_base_weight = weight

/// Returns list("weight", "ergonomics") the gun would have with parts fitted and rail_weight of rail adapter. Pure.
/obj/item/weapon/gun/proc/configuration_stats_for(list/parts, rail_weight = 0)
	initialize_configuration()
	var/factor = 1
	var/added_weight = rail_weight
	for (var/obj/item/P in parts)
		added_weight += max(0, P.weight)
		if (istype(P, /obj/item/weapon/attachment))
			var/obj/item/weapon/attachment/A = P
			factor *= max(0.01, A.ergonomics)
	// Added mass costs handling; existing ergonomics still drive native firing spread.
	return list("weight" = configuration_base_weight + added_weight, "ergonomics" = configuration_base_ergonomics * factor / (1 + added_weight / max(1, configuration_base_weight)))

/// Recomputes the gun's attachments and the stats they change. user is who changed them.
/obj/item/weapon/gun/proc/recompute_configuration(mob/user)
	initialize_configuration()
	var/list/parts = configuration_parts()
	var/supported_slots = attachment_slots
	for (var/obj/item/P in attachments) supported_slots |= configuration_slot(P)
	attachments = parts
	attachment_slots = configuration_capacity(supported_slots)
	scope = null
	under = null
	silencer = null
	bayonet = null
	launcher = null
	actions = configuration_base_actions.Copy()
	verbs.Cut()
	verbs |= configuration_base_verbs
	for (var/obj/item/P in parts)
		attachment_slots &= ~configuration_slot(P)
		if (istype(P, /obj/item/weapon/attachment))
			var/obj/item/weapon/attachment/A = P
			A.A_attached = TRUE
			actions |= A.actions
			verbs |= A.verbs
			if (istype(A, /obj/item/weapon/attachment/scope) && !istype(A, /obj/item/weapon/attachment/scope/iron_sights)) scope = A
			else if (istype(A, /obj/item/weapon/attachment/under)) under = A
			else if (istype(A, /obj/item/weapon/attachment/silencer)) silencer = A
			else if (istype(A, /obj/item/weapon/attachment/bayonet)) bayonet = A
		else
			var/obj/item/weapon/gun/launcher/grenade/underslung/L = P
			L.A_attached = TRUE
			launcher = L
	var/list/stats = configuration_stats_for(parts, (optic_rail && optic_rail.loc == src) ? optic_rail.weight : 0)
	weight = stats["weight"]
	ergonomics = stats["ergonomics"]
	if (user) update_attachment_actions(user)
	update_icon()

/obj/item/weapon/gun/after_load()
	..()
	gun_work_busy = FALSE
	if (optic_rail && optic_rail.loc != src) optic_rail = null
	recompute_configuration()
	var/mob/living/holder = loc
	if (istype(holder) && (holder.l_hand == src || holder.r_hand == src))
		update_attachment_actions(holder)

/// Returns TRUE when the gun has no round or grenade loaded.
/obj/item/weapon/gun/proc/configuration_unloaded()
	if (istype(src, /obj/item/weapon/gun/projectile))
		var/obj/item/weapon/gun/projectile/G = src
		if (G.chambered || G.loaded.len || G.ammo_magazine) return FALSE
	if (istype(src, /obj/item/weapon/gun/launcher/grenade))
		var/obj/item/weapon/gun/launcher/grenade/G = src
		if (G.grenades.len) return FALSE
	if (launcher && launcher.grenades.len) return FALSE
	return TRUE

/// Returns TRUE when H is holding this gun and able to work on it.
/obj/item/weapon/gun/proc/configuration_actor(mob/living/human/H)
	return !QDELETED(src) && !QDELETED(H) && loc == H && isturf(H.loc) && (H.get_active_hand() == src || H.get_inactive_hand() == src) && !H.incapacitated()

/// Returns an anchored gun bench within reach of H, or null.
/obj/item/weapon/gun/proc/configuration_bench(mob/living/human/H)
	for (var/obj/structure/repair/gun/B in range(1, H))
		if (!QDELETED(B) && isturf(B.loc) && B.anchored && !storey_out_of_reach(H, B)) return B
	return null

/// Returns whether H has the tools needed to fit part P, a bench or a screwdriver.
/obj/item/weapon/gun/proc/configuration_tools(obj/item/P, mob/living/human/H)
	if (istype(P, /obj/item/weapon/attachment/under) || istype(P, /obj/item/weapon/gun/launcher/grenade/underslung))
		return configuration_bench(H)
	if (istype(P, /obj/item/weapon/gun_mount) || istype(P, /obj/item/weapon/attachment/scope))
		for (var/obj/item/weapon/screwdriver/S in H.contents)
			if (S.loc == H) return TRUE
		return FALSE
	return TRUE

/// Returns TRUE when H carries P: in a hand or worn, or inside storage H holds or wears.
/obj/item/weapon/gun/proc/configuration_part_carried(obj/item/P, mob/living/human/H)
	if (!P || !H || QDELETED(P)) return FALSE
	if (P.loc == H) return TRUE
	var/obj/item/weapon/storage/S = P.loc
	return istype(S) && S.loc == H

/// Returns what tool H still needs to work on part P, or null when they have it.
/obj/item/weapon/gun/proc/configuration_tool_reason(obj/item/P, mob/living/human/H)
	if (configuration_tools(P, H)) return null
	if (istype(P, /obj/item/weapon/attachment/under) || istype(P, /obj/item/weapon/gun/launcher/grenade/underslung))
		return "needs a firearm bench next to you"
	return "needs a screwdriver"

/// Returns why H cannot fit part P right now, or null when they can.
/obj/item/weapon/gun/proc/configuration_block_reason(obj/item/P, mob/living/human/H)
	if (gun_work_busy || configuration_part_busy(P)) return "someone is already working on it"
	var/reason = configuration_incompatible_reason(P)
	if (reason) return reason
	if (!configuration_actor(H)) return "hold the weapon to work on it"
	if (!configuration_unloaded()) return "unload it first"
	if (!configuration_part_carried(P, H)) return "you aren't carrying it"
	return configuration_tool_reason(P, H)

/// Takes P out of H's hands or storage so it can go into the gun. Returns TRUE on success.
/obj/item/weapon/gun/proc/configuration_take_part(obj/item/P, mob/living/human/H)
	var/obj/item/weapon/storage/S = P.loc
	if (istype(S) && S.loc == H)
		return S.remove_from_storage(P, src)
	return H.unEquip(P)

/// Gives a removed part P to H: a free hand, then a worn or held bag it fits, then the floor.
/obj/item/weapon/gun/proc/configuration_return_part(obj/item/P, mob/living/human/H)
	P.loc = H.loc
	if ((!H.l_hand || !H.r_hand) && H.put_in_hands(P))
		return "your hand"
	for (var/obj/item/weapon/storage/S in H.contents)
		if (S.loc == H && S != src && S.can_be_inserted(P, TRUE) && S.handle_item_insertion(P, TRUE))
			return "[S.name]"
	if (P.loc != H.loc) P.loc = H.loc
	return null

/// Returns every attachment slot a gun with slot bits slots has: a long gun with a muzzle also has a bayonet lug, and the reverse, so old saves that held a bayonet in the muzzle get both.
/obj/item/weapon/gun/proc/configuration_capacity(slots)
	if ((slots & (ATTACH_BARREL|ATTACH_BAYONET)) && stat != "pistol")
		slots |= ATTACH_BARREL|ATTACH_BAYONET
	return slots

/// Returns the slot bits that are free now: the capacity minus whatever is fitted.
/obj/item/weapon/gun/proc/configuration_free_slots()
	. = attachment_slots
	for (var/obj/item/P in configuration_parts())
		. |= configuration_slot(P)
	. = configuration_capacity(.)
	for (var/obj/item/P in configuration_parts())
		. &= ~configuration_slot(P)

/// Returns the player-facing name of attachment slot bit slot.
/proc/configuration_slot_name(slot)
	switch (slot)
		if (ATTACH_SCOPE) return "optic"
		if (ATTACH_BARREL) return "muzzle"
		if (ATTACH_UNDER) return "underbarrel"
		if (ATTACH_IRONSIGHTS) return "iron sights"
		if (ATTACH_BAYONET) return "bayonet"
	return "attachment"

/// Returns TRUE when part P can be fitted to this gun.
/obj/item/weapon/gun/proc/configuration_compatible(obj/item/P)
	return !configuration_incompatible_reason(P)

/// Returns why part P cannot be fitted to this gun, whoever holds it, or null when it fits.
/obj/item/weapon/gun/proc/configuration_incompatible_reason(obj/item/P)
	if (QDELETED(P)) return "that part is gone"
	if (istype(P, /obj/item/weapon/gun_mount))
		var/obj/item/weapon/gun_mount/M = P
		if (P.type != /obj/item/weapon/gun_mount) return "this weapon takes no such adapter"
		if (!((attachment_slots & ATTACH_SCOPE) || scope || optic_rail)) return "this weapon has no optic mount"
		if (optic_rail) return "a rail adapter is already fitted"
		if (scope) return "remove the optic first"
		if (!(attachment_slots & ATTACH_SCOPE)) return "the optic slot is taken"
		if (!(M.input_mount in scope_mounts)) return "needs a [M.input_mount] mount"
		if (M.output_mount in scope_mounts) return "this weapon already has a [M.output_mount] mount"
		if (P.contents.len) return "take the optic off the adapter first"
		return null
	var/slot = configuration_slot(P)
	if (!slot) return "not a weapon attachment"
	if (!(configuration_free_slots() & slot))
		for (var/obj/item/F in configuration_parts())
			if (configuration_slot(F) == slot) return "the [configuration_slot_name(slot)] slot holds [F.name]"
		return "this weapon has no [configuration_slot_name(slot)] slot"
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		if (!A.attachable || A.ergonomics <= 0) return "this part can't be fitted to anything"
		if (A.A_attached) return "it is already fitted to something"
		if (A.fits && !(stat in A.fits)) return "doesn't fit \a [stat]"
		if (istype(A, /obj/item/weapon/attachment/scope) && !istype(A, /obj/item/weapon/attachment/scope/iron_sights))
			var/obj/item/weapon/attachment/scope/S = A
			if (S.mount in scope_mounts) return null
			if (optic_rail && optic_rail.loc == src && S.mount == optic_rail.output_mount && !optic_rail.contents.len) return null
			return "needs a [S.mount] mount"
		if (istype(A, /obj/item/weapon/attachment/silencer))
			var/obj/item/weapon/attachment/silencer/S = A
			if (!istype(src, /obj/item/weapon/gun/projectile)) return "only fits firearms"
			var/obj/item/weapon/gun/projectile/G = src
			if (S.caliber == "multicaliber" || S.caliber == G.caliber) return null
			return "made for [S.caliber], not [G.caliber]"
		if (istype(A, /obj/item/weapon/attachment/under))
			var/obj/item/weapon/attachment/under/U = A
			return (U.mount in under_mounts) ? null : "needs a [U.mount] mount"
		if (istype(A, /obj/item/weapon/attachment/bayonet) && stat == "pistol") return "bayonets don't fit pistols"
		return null
	var/obj/item/weapon/gun/launcher/grenade/underslung/L = P
	if (L.A_attached) return "it is already fitted to something"
	if (L.grenades.len) return "unload the launcher first"
	return (L.mount in under_mounts) ? null : "needs a [L.mount] mount"

/// Gets, or sets when value is given, whether part P is busy being fitted or removed.
/obj/item/weapon/gun/proc/configuration_part_busy(obj/item/P, value = null)
	if (!P) return FALSE
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		if (!isnull(value)) A.configuration_busy = value
		return A.configuration_busy
	if (istype(P, /obj/item/weapon/gun_mount))
		var/obj/item/weapon/gun_mount/M = P
		if (!isnull(value)) M.mount_busy = value
		return M.mount_busy
	var/obj/item/weapon/gun/L = P
	if (!isnull(value)) L.gun_work_busy = value
	return L.gun_work_busy

/// Makes H wait for delay while working on the gun. Returns TRUE when not interrupted.
/obj/item/weapon/gun/proc/wait_for_configuration(mob/living/human/H, delay)
	return do_after(H, delay, src)

/// Fits part P to the gun for H, or directly when spawn_part is set. Returns TRUE on success.
/obj/item/weapon/gun/proc/install_configuration(obj/item/P, mob/living/human/H, spawn_part = FALSE)
	initialize_configuration()
	if (!P || gun_work_busy || !configuration_compatible(P) || configuration_part_busy(P)) return FALSE
	if (!spawn_part && (!configuration_actor(H) || !configuration_unloaded() || !configuration_part_carried(P,H) || !configuration_tools(P,H))) return FALSE
	if (!spawn_part)
		gun_work_busy = TRUE
		configuration_part_busy(P, TRUE)
		var/complete = wait_for_configuration(H, 15)
		if (!complete || QDELETED(P) || !configuration_actor(H) || !configuration_unloaded() || !configuration_part_carried(P,H) || !configuration_tools(P,H) || !configuration_compatible(P))
			gun_work_busy = FALSE
			configuration_part_busy(P, FALSE)
			return FALSE
		if (!configuration_take_part(P,H))
			gun_work_busy = FALSE
			configuration_part_busy(P, FALSE)
			return FALSE
	P.loc = src
	if (istype(P, /obj/item/weapon/gun_mount)) optic_rail = P
	else if (istype(P, /obj/item/weapon/attachment/scope) && optic_rail && !(P:mount in scope_mounts)) P.loc = optic_rail
	if (configuration_slot(P)) P:A_attached = TRUE
	attachments |= P
	configuration_part_busy(P, FALSE)
	gun_work_busy = FALSE
	recompute_configuration(H)
	if (P == under && weapon_light_shining())
		update_weapon_light()
	if (!spawn_part) to_chat(H, SPAN_NOTICE("You attach [P.name] to [name]."))
	return TRUE

/// Removes fitted part P from the gun for H. Returns TRUE on success.
/obj/item/weapon/gun/proc/remove_configuration(obj/item/P, mob/living/human/H)
	if (!configuration_slot(P) && !istype(P, /obj/item/weapon/gun_mount)) return FALSE
	if (!P || gun_work_busy || configuration_part_busy(P) || !configuration_actor(H) || !configuration_unloaded() || !configuration_tools(P,H)) return FALSE
	if (istype(P, /obj/item/weapon/attachment/scope/iron_sights)) return FALSE
	if (P == optic_rail)
		if (P.loc != src || P.contents.len) return FALSE
	else if (!(P in configuration_parts())) return FALSE
	gun_work_busy = TRUE
	configuration_part_busy(P, TRUE)
	var/old_loc = P.loc
	var/complete = wait_for_configuration(H, 15)
	if (!complete || QDELETED(P) || !configuration_actor(H) || !configuration_unloaded() || !configuration_tools(P,H) || P.loc != old_loc || (P == optic_rail ? P.contents.len : !(P in configuration_parts())))
		gun_work_busy = FALSE
		configuration_part_busy(P, FALSE)
		return FALSE
	var/removed_lit_weapon_light = P == under && weapon_light_shining()
	// Restore the bit once, before dropping the part. Recompute derives all effects.
	attachment_slots |= configuration_slot(P)
	attachments -= P
	if (istype(P, /obj/item/weapon/attachment))
		var/obj/item/weapon/attachment/A = P
		for (var/datum/action/action in A.actions)
			if (action.owner) action.Remove(action.owner)
	P.dropped(H)
	if (istype(P, /obj/item/weapon/attachment)) P:A_attached = FALSE
	else if (istype(P, /obj/item/weapon/gun/launcher/grenade/underslung)) P:A_attached = FALSE
	if (P == optic_rail) optic_rail = null
	configuration_part_busy(P, FALSE)
	gun_work_busy = FALSE
	var/destination = configuration_return_part(P, H)
	recompute_configuration(H)
	if (removed_lit_weapon_light)
		update_weapon_light()
	to_chat(H, SPAN_NOTICE("You remove [P.name] from [name][destination ? " into [destination]" : " and set it down"]."))
	return TRUE

/// Attaches this attachment to gun G for user. Returns TRUE on success.
/obj/item/weapon/attachment/proc/attached(mob/user, obj/item/weapon/gun/G, quick = FALSE)
	return G && G.install_configuration(src, user, quick && !user)
/// Removes this attachment from gun G for user. Returns TRUE on success.
/obj/item/weapon/attachment/proc/removed(mob/user, obj/item/weapon/gun/G)
	return G && G.remove_configuration(src,user)
/// Attaches this underslung launcher to gun G for user. Returns TRUE on success.
/obj/item/weapon/gun/launcher/grenade/underslung/proc/attached(mob/user, obj/item/weapon/gun/G, quick = FALSE)
	return G && G.install_configuration(src,user,quick && !user)
/// Removes this underslung launcher from gun G for user. Returns TRUE on success.
/obj/item/weapon/gun/launcher/grenade/underslung/proc/removed(mob/user, obj/item/weapon/gun/G)
	return G && G.remove_configuration(src,user)
/// Fits attachment A at spawn without needing a user. Returns TRUE on success.
/obj/item/weapon/gun/proc/spawn_add_attachment(obj/item/weapon/attachment/A)
	return install_configuration(A, null, TRUE)
/// Tries to fit part P for user, warning them what is needed on failure. Returns TRUE on success.
/obj/item/weapon/gun/proc/try_attach(obj/item/P, mob/user)
	var/reason = configuration_block_reason(P, user)
	if (!install_configuration(P,user))
		if (reason) to_chat(user, SPAN_WARNING("You can't fit [P.name]: [reason]."))
		return FALSE
	return TRUE
/// Attaches part P for user. Returns TRUE on success.
/obj/item/weapon/gun/proc/attach_A(obj/item/P, mob/user)
	return try_attach(P,user)

/obj/item/weapon/gun/verb/field_strip()
	set name = "Field Strip"
	set desc = "Open the Inspect Weapon window to fit or remove parts."
	set category = null
	weapon_inspect(usr)

/obj/structure/repair/gun
	var/tmp/firearm_service_busy = FALSE

/obj/structure/repair/gun/verb/inspect_weapon_here()
	set name = "Inspect Weapon Here"
	set desc = "Open the Inspect Weapon window for the gun in your hands, with this bench's sockets ready."
	set category = null
	set src in view(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || !in_range(src, H))
		return
	var/obj/item/weapon/gun/G = H.get_active_hand()
	if (!istype(G))
		G = H.get_inactive_hand()
	if (!istype(G))
		to_chat(H, SPAN_WARNING("Hold the weapon you want to work on."))
		return
	G.weapon_inspect(H)
/obj/structure/repair/gun/persistence_runtime_var(key)
	return key == "firearm_service_busy" || ..()

/// Returns TRUE when H may service the gun with kit K or bench B.
/obj/item/weapon/gun/proc/firearm_service_access(mob/living/human/H, obj/item/weapon/gun_cleaning_kit/K, obj/structure/repair/gun/B)
	if (!configuration_actor(H) || !configuration_unloaded() || !isnum(health) || !isnum(maxhealth) || health <= 0 || maxhealth <= 0) return FALSE
	if (B)
		return !QDELETED(B) && isturf(B.loc) && B.anchored && in_range(B,H) && maxhealth > B.damageamount
	return !QDELETED(K) && K.loc == H && H.get_active_hand() == K && !istype(src,/obj/item/weapon/gun/projectile/bow) && health/maxhealth >= 0.5 && health/maxhealth < 0.8

/// Services the gun for H with kit K or bench B, restoring its condition. Returns TRUE on success.
/obj/item/weapon/gun/proc/service_firearm(mob/living/human/H, obj/item/weapon/gun_cleaning_kit/K, obj/structure/repair/gun/B)
	if (gun_work_busy || (B && B.firearm_service_busy) || !firearm_service_access(H,K,B)) return FALSE
	gun_work_busy = TRUE
	if (B) B.firearm_service_busy = TRUE
	var/old_health = health
	var/old_maxhealth = maxhealth
	var/bench_loc = B ? B.loc : null
	var/complete = wait_for_configuration(H, B ? B.delay : 100)
	if (!complete || !firearm_service_access(H,K,B) || health != old_health || maxhealth != old_maxhealth || (B && B.loc != bench_loc))
		gun_work_busy = FALSE
		if (B) B.firearm_service_busy = FALSE
		return FALSE
	if (B)
		maxhealth -= B.damageamount
		health = min(health+B.repairamount, maxhealth)
		B.firearm_service_busy = FALSE
	else health = maxhealth*0.8
	gun_work_busy = FALSE
	if (B) to_chat(H, SPAN_NOTICE("You finish repairing [name] at [B.name]."))
	else to_chat(H, SPAN_NOTICE("You finish cleaning [name]."))
	return TRUE

/obj/structure/repair/gun/attackby(obj/item/P, mob/user)
	if (istype(P, /obj/item/weapon/gun_component))
		firearm_offer_salvage(P, user)
		return
	if (istype(P,/obj/item/weapon/gun))
		var/obj/item/weapon/gun/G = P
		if (!G.service_firearm(user,null,src))
			to_chat(user,SPAN_WARNING("Unload and hold a repairable firearm next to the bench; another operation may be in progress."))
		return
	return ..()
