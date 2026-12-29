// Titan Cockpit MFD (mfd_kind = "titan") wired into Civ13's MFD v2 framework.

/obj/structure/titan/mfd_kind()
	return "titan"

/obj/structure/titan/mfd_usable(mob/user)
	return istype(user, /mob/living/human) && user == pilot && user.stat == CONSCIOUS

/obj/structure/titan/mfd_pages(mob/user)
	return list("CHASSIS", "WEAPONS", "CORE", "AI")

/obj/structure/titan/mfd_reading(page, mob/user, datum/mfd/view)
	switch (page)
		if ("CHASSIS")
			return list(
				"title" = name,
				"chassis" = chassis_kind,
				"hull" = hull,
				"max_hull" = max_hull,
				"shield" = shield,
				"max_shield" = max_shield,
				"doomed" = doomed,
				"doomed_hull" = doomed_hull,
				"dashes" = dashes,
				"max_dashes" = max_dashes,
				"dome_active" = dome_active(),
				"smoke_charges" = smoke_charges,
				"rodeo_alert" = !!rodeo_rider)
		if ("WEAPONS")
			return list(
				"primary" = primary_weapon,
				"ordnance" = ordnance_weapon,
				"tactical" = tactical_weapon)
		if ("CORE")
			return list(
				"core_name" = core_name,
				"core_meter" = core_meter,
				"core_ready" = core_meter >= 100,
				"doomed" = doomed)
		if ("AI")
			return list(
				"ai_mode" = ai_mode,
				"rodeo_alert" = !!rodeo_rider)
	return list()

/obj/structure/titan/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (!mfd_usable(user))
		return "Cockpit link lost."
	switch (order)
		if ("dash")
			return thruster_dash(dir) ? mfd_done(view, "Thruster dash fired.") : "No dash charge ready."
		if ("smoke")
			return deploy_electric_smoke() ? mfd_done(view, "Electric smoke deployed.") : "No smoke charges left."
		if ("core")
			return activate_core() ? mfd_done(view, "[core_name] activated.") : "Core meter at [core_meter]%."
		if ("eject")
			eject_pilot(FALSE)
			return null
		if ("nuclear_eject")
			eject_pilot(TRUE)
			return null
		if ("disembark")
			disembark_pilot(FALSE)
			return null
		if ("ai_follow")
			ai_mode = "follow"
			return mfd_done(view, "Auto-Titan set to Follow mode.")
		if ("ai_guard")
			ai_mode = "guard"
			return mfd_done(view, "Auto-Titan set to Guard mode.")
	return "Unknown cockpit order."

// Composable MFD page provider for Titan cockpits.
/datum/mfd_page_provider/titan_cockpit
	provider_id = "titan_cockpit"
	priority = 70
	pages = list("CHASSIS", "WEAPONS", "CORE", "AI")

/datum/mfd_page_provider/titan_cockpit/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/titan) && source.mfd_usable(user)

/datum/mfd_page_provider/titan_cockpit/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/titan) ? source.mfd_reading(page, user, view) : list()

/datum/mfd_page_provider/titan_cockpit/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/titan) ? source.mfd_order(page, order, value, user, view) : "Cockpit offline."
