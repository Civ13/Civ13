// Physical Secure Container variants (Alpha, Beta, Epsilon, Gamma, Kappa)
// tied to the account-backed secure pouch in pouch.dm.

/// Returns the catalog of physical secure containers and their pouch slot counts.
/proc/extraction_secure_container_specs()
	var/static/list/specs = list(
		"alpha" = list("name" = "Alpha Secure Container", "grid" = "2x2", "slots" = 4, "path" = /obj/item/weapon/extraction_secure_container/alpha),
		"beta" = list("name" = "Beta Secure Container", "grid" = "2x3", "slots" = 6, "path" = /obj/item/weapon/extraction_secure_container/beta),
		"epsilon" = list("name" = "Epsilon Secure Container", "grid" = "2x4", "slots" = 8, "path" = /obj/item/weapon/extraction_secure_container/epsilon),
		"gamma" = list("name" = "Gamma Secure Container", "grid" = "3x3", "slots" = 9, "path" = /obj/item/weapon/extraction_secure_container/gamma),
		"kappa" = list("name" = "Kappa Secure Container", "grid" = "3x4", "slots" = 12, "path" = /obj/item/weapon/extraction_secure_container/kappa))
	return specs

/// Returns the effective secure pouch capacity for profile P, respecting equipped secure container tier.
/proc/extraction_effective_pouch_slots(list/P)
	var/base_slots = extraction_pouch_size(P)
	if (!islist(P))
		return base_slots
	var/tier = P["secure_container"]
	var/list/spec = istext(tier) ? extraction_secure_container_specs()[tier] : null
	if (islist(spec))
		return max(base_slots, spec["slots"])
	return base_slots

/obj/item/weapon/extraction_secure_container
	name = "secure container"
	desc = "Armored case bound to your account secure pouch. Activate in your safehouse to equip."
	icon = 'icons/obj/frontier/items.dmi'
	icon_state = "alpha"
	item_state = "alpha"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_frontier.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_frontier.dmi',
		)
	w_class = ITEM_SIZE_NORMAL
	var/container_tier = "alpha"

/obj/item/weapon/extraction_secure_container/alpha
	name = "Alpha Secure Container"
	desc = "Compact 2x2 armored secure container (4 protected pouch slots)."
	container_tier = "alpha"

/obj/item/weapon/extraction_secure_container/beta
	name = "Beta Secure Container"
	desc = "Mid-size 2x3 armored secure container (6 protected pouch slots)."
	icon_state = "beta"
	item_state = "beta"
	container_tier = "beta"

/obj/item/weapon/extraction_secure_container/epsilon
	name = "Epsilon Secure Container"
	desc = "Extended 2x4 armored secure container (8 protected pouch slots)."
	icon_state = "epsilon"
	item_state = "epsilon"
	container_tier = "epsilon"

/obj/item/weapon/extraction_secure_container/gamma
	name = "Gamma Secure Container"
	desc = "Large 3x3 armored secure container (9 protected pouch slots)."
	icon_state = "gamma"
	item_state = "gamma"
	container_tier = "gamma"

/obj/item/weapon/extraction_secure_container/kappa
	name = "Kappa Secure Container"
	desc = "Master 3x4 armored secure container (12 protected pouch slots)."
	icon_state = "kappa"
	item_state = "kappa"
	container_tier = "kappa"

/obj/item/weapon/extraction_secure_container/attack_self(mob/living/human/user)
	var/obj/map_metadata/extraction_survival/M = map
	if (!istype(user) || !istype(M) || !M.supply_access(user))
		to_chat(user, "Equip secure containers inside your safehouse.")
		return TRUE
	var/datum/extraction_session/S = user.extraction_session
	var/list/spec = extraction_secure_container_specs()[container_tier]
	if (!islist(spec))
		return TRUE
	var/list/candidate = S.copy_profile()
	candidate["secure_container"] = container_tier
	if (!S.commit(candidate))
		to_chat(user, "Could not bind [name] to your account.")
		return TRUE
	user.unEquip(src, TRUE)
	qdel(src)
	to_chat(user, "Equipped [spec["name"]] ([spec["grid"]], [spec["slots"]] secure slots).")
	return TRUE
