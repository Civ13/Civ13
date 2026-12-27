// ============================================================
// Composable MFD page providers (core/core/modules/mfd/mfd.dm v2)
// ------------------------------------------------------------
// Thin /datum/mfd_page_provider adapters that let vehicles, hulls, wheels,
// airships, trains, stations, buildings, and virtual blueprints compose MFD
// pages cleanly on Civ13's MFD v2 frame without duplicating page/order logic.
// Nothing here creates global lists or spawns timers.
// ============================================================

/// Shared helper for hull tiller and frame ship wheel CHART channel orders.
/proc/sea_mfd_provider_channel_order(datum/source, mob/living/human/H, value, list/available_channels, current_channel = null, refusal = "That order is not to hand at the helm.")
	if (!istype(H) || !islist(available_channels))
		return refusal
	var/target = sea_mfd_channel_match(available_channels, value)
	if (!target || (current_channel && current_channel == target))
		return refusal
	return target

// ---- HELM / CHART (shared between /obj/structure/hull_tiller and /obj/structure/vehicleparts/shipwheel)

/datum/mfd_page_provider/helm_chart
	provider_id = "helm_chart"
	priority = 10
	pages = list("HELM", "CHART")

/datum/mfd_page_provider/helm_chart/provider_usable(datum/source, mob/user)
	return ..() && source && !QDELETED(source) && source.mfd_usable(user)

/datum/mfd_page_provider/helm_chart/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	if (istype(source, /obj/structure/hull_tiller))
		var/obj/structure/hull_tiller/T = source
		return page == "HELM" ? T.mfd_helm(user) : (page == "CHART" ? T.mfd_chart() : list())
	if (istype(source, /obj/structure/vehicleparts/shipwheel))
		var/obj/structure/vehicleparts/shipwheel/W = source
		return page == "HELM" ? W.mfd_helm() : (page == "CHART" ? W.mfd_chart() : list())
	return list()

/datum/mfd_page_provider/helm_chart/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return source && !QDELETED(source) ? source.mfd_order(page, order, value, user, view) : "Nothing answers."

// ---- Vehicle crew pages (DRIVE / HULL / GUN / CREW / STORES)

/datum/mfd_page_provider/vehicle_pages
	provider_id = "vehicle_pages"
	priority = 20
	pages = list("DRIVE", "HULL", "GUN", "CREW", "STORES")

/datum/mfd_page_provider/vehicle_pages/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/vehicleparts/axis) && source.mfd_usable(user)

/datum/mfd_page_provider/vehicle_pages/provider_pages(datum/source, mob/user)
	return istype(source, /obj/structure/vehicleparts/axis) ? source.mfd_pages(user) : list()

/datum/mfd_page_provider/vehicle_pages/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/vehicleparts/axis) ? source.mfd_reading(page, user, view) : list()

/datum/mfd_page_provider/vehicle_pages/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/vehicleparts/axis) ? source.mfd_order(page, order, value, user, view) : "Nothing answers."

// ---- Airship gas cells (GAS)

/datum/mfd_page_provider/airship_gas
	provider_id = "airship_gas"
	priority = 30
	pages = list("GAS")

/datum/mfd_page_provider/airship_gas/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/airship_helm) && source.mfd_usable(user)

/datum/mfd_page_provider/airship_gas/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/airship_helm) && page == "GAS" ? source.mfd_reading("GAS", user, view) : list()

// ---- Diving board (DIVE)

/datum/mfd_page_provider/dive_board
	provider_id = "dive_board"
	priority = 40
	pages = list("DIVE")

/datum/mfd_page_provider/dive_board/provider_usable(datum/source, mob/user)
	return ..() && source && !QDELETED(source) && source.mfd_usable(user)

/datum/mfd_page_provider/dive_board/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return source && !QDELETED(source) && page == "DIVE" ? source.mfd_reading("DIVE", user, view) : list()

/datum/mfd_page_provider/dive_board/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return source && !QDELETED(source) ? source.mfd_order("DIVE", order, value, user, view) : "Nothing answers."

// ---- Sonar station (SONAR)

/datum/mfd_page_provider/sonar_station
	provider_id = "sonar_station"
	priority = 50
	pages = list("SONAR")

/datum/mfd_page_provider/sonar_station/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/hull_sonar_station) && source.mfd_usable(user)

/datum/mfd_page_provider/sonar_station/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/hull_sonar_station) && page == "SONAR" ? source.mfd_reading("SONAR", user, view) : list()

/datum/mfd_page_provider/sonar_station/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/hull_sonar_station) ? source.mfd_order("SONAR", order, value, user, view) : "Nothing answers."

// ---- Reactor desk (REACTOR)

/datum/mfd_page_provider/reactor_desk
	provider_id = "reactor_desk"
	priority = 60
	pages = list("REACTOR")

/datum/mfd_page_provider/reactor_desk/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/reactor_desk) && source.mfd_usable(user)

/datum/mfd_page_provider/reactor_desk/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/reactor_desk) && page == "REACTOR" ? source.mfd_reading("REACTOR", user, view) : list()

/datum/mfd_page_provider/reactor_desk/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/reactor_desk) ? source.mfd_order("REACTOR", order, value, user, view) : "Nothing answers."

// ---- Train cab (DRIVE / LINE / STOP / TRAIN)

/datum/mfd_page_provider/train_cab
	provider_id = "train_cab"
	priority = 15
	pages = list("DRIVE", "LINE", "STOP", "TRAIN")

/datum/mfd_page_provider/train_cab/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /obj/structure/trains/locomotive) && source.mfd_usable(user)

/datum/mfd_page_provider/train_cab/provider_pages(datum/source, mob/user)
	return istype(source, /obj/structure/trains/locomotive) ? source.mfd_pages(user) : list()

/datum/mfd_page_provider/train_cab/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/trains/locomotive) ? source.mfd_reading(page, user, view) : list()

/datum/mfd_page_provider/train_cab/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /obj/structure/trains/locomotive) ? source.mfd_order(page, order, value, user, view) : "Nothing answers."

// ---- Building plan (PLAN / SUPPORT / SERVICES / WATER / EXITS / SHEET)

/datum/mfd_page_provider/building_plan
	provider_id = "building_plan"
	priority = 25
	pages = list("PLAN", "SUPPORT", "SERVICES", "WATER", "EXITS", "SHEET")

/datum/mfd_page_provider/building_plan/provider_usable(datum/source, mob/user)
	return ..() && istype(source, /datum/storey_plan_survey) && source.mfd_usable(user)

/datum/mfd_page_provider/building_plan/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	return istype(source, /datum/storey_plan_survey) ? source.mfd_reading(page, user, view) : list()

/datum/mfd_page_provider/building_plan/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return istype(source, /datum/storey_plan_survey) ? source.mfd_order(page, order, value, user, view) : "Nothing answers."

// ---- Virtual blueprint preview (read-only preview for any design sheet / draught datum)

/datum/mfd_page_provider/virtual_blueprint
	provider_id = "virtual_blueprint"
	priority = 90
	var/datum/plan = null
	var/tmp/list/cached_preview = null

/datum/mfd_page_provider/virtual_blueprint/New(datum/target_plan = null)
	..()
	plan = target_plan
	var/list/preview = preview_data()
	pages = islist(preview) && istext(preview["page"]) ? list(preview["page"]) : list()

/datum/mfd_page_provider/virtual_blueprint/Destroy()
	plan = null
	cached_preview = null
	return ..()

/// Returns the cached virtual preview descriptor from draught_display(plan), or null.
/datum/mfd_page_provider/virtual_blueprint/proc/preview_data()
	if (!plan || QDELETED(plan))
		return null
	if (!cached_preview)
		cached_preview = draught_display(plan)
	return cached_preview

/datum/mfd_page_provider/virtual_blueprint/provider_usable(datum/source, mob/user)
	return ..() && !!preview_data()

/datum/mfd_page_provider/virtual_blueprint/provider_reading(datum/source, page, mob/user, datum/mfd/view)
	var/list/P = preview_data()
	return islist(P) && P["page"] == page && islist(P["d"]) ? P["d"] : list()

/datum/mfd_page_provider/virtual_blueprint/provider_order(datum/source, page, order, value, mob/user, datum/mfd/view)
	return "This is a preview of the drawing."

/// Pure /datum source wrapper for read-only virtual blueprint MFD previews.
/datum/mfd_blueprint_preview
	var/datum/plan = null
	var/tmp/mob/living/human/owner = null
	var/datum/mfd_page_provider/virtual_blueprint/provider = null

/datum/mfd_blueprint_preview/New(mob/living/human/H, datum/target_plan)
	..()
	SET_WEAK(owner, H)
	plan = target_plan
	provider = new /datum/mfd_page_provider/virtual_blueprint(target_plan)

/datum/mfd_blueprint_preview/Destroy()
	SET_WEAK(owner, null)
	QDEL_NULL(provider)
	plan = null
	return ..()

/datum/mfd_blueprint_preview/mfd_closed(mob/user, datum/mfd/view)
	if (!mfd_source_still_open(src, view))
		qdel(src)

/datum/mfd_blueprint_preview/mfd_providers(mob/user)
	return user == owner && provider ? list(provider) : null

/datum/mfd_blueprint_preview/mfd_kind()
	var/list/P = provider ? provider.preview_data() : null
	return islist(P) && istext(P["kind"]) ? P["kind"] : ""

/datum/mfd_blueprint_preview/mfd_title(mob/user)
	var/list/P = provider ? provider.preview_data() : null
	return islist(P) && istext(P["title"]) ? P["title"] : "Blueprint Preview"

/datum/mfd_blueprint_preview/mfd_usable(mob/user)
	return user == owner && !QDELETED(owner) && owner.stat != DEAD && provider && provider.provider_usable(src, user)
