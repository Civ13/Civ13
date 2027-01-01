// ============================================================
// Elevated bridge wheelhouse controls (PR #10906 backlog item 4)
// ------------------------------------------------------------
// A built hull's primary /obj/structure/hull_tiller anchors her pivot on her
// main deck (storey 0), while late-era ships carry an enclosed wheelhouse or
// flying bridge on an upper deck (/obj/structure/loft/upper_deck, storey 1/2
// or higher).
//
// - /obj/structure/bridge_helm ("bridge wheelhouse helm") and
//   /obj/structure/bridge_helm/telegraph ("engine-order telegraph") install
//   on upper decks (or main-deck wheelhouses) as storey fittings and link
//   dynamically to the commissioned /datum/craft beneath them.
// - Full helm menu, MFD pages (HELM, HULL, WATCH, CHART, DIVE), and
//   Ctrl+click steer-to-spot work directly from the elevated storey.
// - While a conscious crewmember mans an operational upper-deck bridge helm,
//   topside holds the conn and prevents accidental lower-deck tiller inputs;
//   if topside is unmanned, unbolted or shorted by flooding, emergency
//   steering reverts immediately to the main-deck tiller.
// ============================================================

/obj/structure/bridge_helm
	name = "bridge wheelhouse helm"
	desc = "A geared wheelhouse pedestal and binnacle linked to the steering gear and engine room below. Lets an officer conn the ship from an upper bridge deck."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "ship_wheel"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/broken = FALSE
	var/telegraph_only = FALSE

/obj/structure/bridge_helm/telegraph
	name = "engine-order telegraph"
	desc = "A brass bridge telegraph stand wired to the engine room below. Rings ahead, astern, stop and thruster docking orders from an upper bridge."
	icon = 'icons/obj/vehicles/vehicleparts_boats.dmi'
	icon_state = "voicepipe"
	telegraph_only = TRUE

/// Returns the commissioned /datum/craft owning the hull tile under this bridge station, or null.
/obj/structure/bridge_helm/proc/linked_craft()
	if (!anchored || broken || !isturf(loc))
		return null
	var/datum/craft/C = craft_at(get_turf(src))
	if (!C || !C.body || !C.body.placed())
		return null
	return C

/// Returns the primary main-deck /obj/structure/hull_tiller of this station's craft, or null.
/obj/structure/bridge_helm/proc/linked_tiller()
	var/datum/craft/C = linked_craft()
	if (!C)
		return null
	if (C.ledger)
		var/obj/structure/hull_tiller/T = C.ledger.helm()
		if (T && T.craft == C)
			return T
	var/datum/craft_body/built/B = C.body
	if (istype(B) && B.placed())
		for (var/obj/structure/hull_tiller/T in locate(B.px, B.py, B.z)) // any storey: primary pivot tiller lookup
			if (T.craft == C)
				return T
	return null

/// Returns null when the bridge station is operational, or a refusal message if unbolted, broken, shorted or off-hull.
/obj/structure/bridge_helm/proc/operational_refusal()
	if (!anchored)
		return "Bolt \the [src] to the bridge deck with a wrench first."
	if (broken)
		return "\The [src] is smashed and disconnected from the steering gear."
	if (!hull_breaker_closed())
		return "The bridge circuit breaker on \the [src] has tripped; pump the bridge dry and reset it."
	if (!linked_tiller())
		return "\The [src] is not linked to a commissioned hull."
	return null

/// Returns TRUE when this station is bolted, undamaged, dry/unshorted, and linked to craft C.
/obj/structure/bridge_helm/proc/ready_for_craft(datum/craft/C = null)
	if (!anchored || broken || breaker_tripped || hull_fitting_wet(src))
		return FALSE
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T || !T.craft)
		return FALSE
	return !C || T.craft == C

/obj/structure/bridge_helm/examine(mob/user, distance)
	..(user, distance)
	var/breaker = hull_breaker_text()
	if (breaker)
		to_chat(user, SPAN_WARNING(breaker))
		return
	if (!anchored)
		to_chat(user, SPAN_WARNING("It is unbolted; wrench it fast to link it to the hull below."))
		return
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (T && T.craft)
		to_chat(user, SPAN_NOTICE("Linked to the [T.craft.name] on deck storey [storey_of_own(src)]. [T.status_text()]"))
	else
		to_chat(user, SPAN_WARNING("No commissioned hull lies beneath this deck."))

/obj/structure/bridge_helm/attackby(obj/item/I, mob/user)
	if (is_tool(I, TOOL_WRENCH))
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		anchored = !anchored
		if (!anchored)
			vehicle_mfd_close_all(null, src)
		to_chat(user, SPAN_NOTICE("You [anchored ? "bolt \the [src] to the bridge deck and couple its linkage" : "unbolt \the [src] from the bridge deck"]."))
		return TRUE
	return ..()

/obj/structure/bridge_helm/attack_hand(mob/user)
	var/mob/living/human/H = user
	if (!istype(H) || H.lying || H.incapacitated() || !within_reach(H, src))
		return
	if (breaker_tripped)
		var/reset_err = hull_breaker_reset(H)
		if (reset_err)
			to_chat(H, SPAN_WARNING(reset_err))
		return
	var/why = operational_refusal()
	if (why)
		to_chat(H, SPAN_WARNING(why))
		return
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T || !T.craft)
		return
	if (telegraph_only)
		telegraph_menu(H, T)
		return
	T.open_helm_menu(H, src)

/// Focused engine-order telegraph menu for ringing speed, astern, thruster crabbing and displays from an upper bridge.
/obj/structure/bridge_helm/proc/telegraph_menu(mob/living/human/H, obj/structure/hull_tiller/T)
	var/datum/craft/C = T.craft
	if (!C)
		return
	C.fit_drives()
	var/list/options = list("Helm displays")
	var/best = C.max_speed()
	if (best >= VESSEL_SPEED_FULL)
		options += "Full ahead"
	if (best >= VESSEL_SPEED_HALF)
		options += "Half ahead"
	options += list("Slow ahead", "Dead slow ahead")
	if (C.can_go_astern())
		if (C.max_astern_speed() >= VESSEL_SPEED_HALF)
			options += "Half astern"
		options += "Slow astern"
	options += "All stop"
	if (C.has_active_azimuth_thruster())
		options += list("Crab port", "Crab starboard")
		if (C.crab_dir)
			options += "Stop crabbing"
	options += "Cancel"
	var/choice = WWinput(H, T.status_text(), name, "Cancel", options)
	if (!choice || choice == "Cancel" || QDELETED(src) || !within_reach(H, src) || !ready_for_craft(C))
		return
	if (choice == "Helm displays")
		var/err = vehicle_mfd_open(H, src)
		if (err)
			to_chat(H, SPAN_WARNING(err))
		return
	T.helm_choice(H, choice, src)

/// Ctrl+click on water turf target_turf from an elevated bridge helm to plot a passage or steer for that spot.
/obj/structure/bridge_helm/proc/steer_for_spot(mob/living/human/H, turf/target_turf)
	if (telegraph_only || !ready_for_craft())
		return FALSE
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T)
		return FALSE
	return T.steer_for_spot(H, target_turf, src)

// ---- Multi-function display delegation (hull_mfd.dm) -----------------------

/obj/structure/bridge_helm/mfd_kind()
	return "hull"

/obj/structure/bridge_helm/mfd_pages(mob/user)
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T || !ready_for_craft(T.craft))
		return null
	if (telegraph_only)
		return list("HELM", "HULL", "WATCH")
	return T.mfd_pages(user)

/obj/structure/bridge_helm/mfd_usable(mob/user)
	var/mob/living/human/H = user
	return istype(H) && H.z == z && within_reach(H, src) && ready_for_craft()

/obj/structure/bridge_helm/mfd_title(mob/user)
	var/obj/structure/hull_tiller/T = linked_tiller()
	return (T && T.craft) ? "[T.craft.name] (Bridge)" : "[name]"

/obj/structure/bridge_helm/mfd_reading(page, mob/user, datum/mfd/view)
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T || !ready_for_craft(T.craft))
		return list()
	return T.mfd_reading(page, user, view)

/obj/structure/bridge_helm/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (!hull_breaker_closed())
		return "The bridge circuit breaker has tripped."
	var/obj/structure/hull_tiller/T = linked_tiller()
	if (!T || !ready_for_craft(T.craft))
		return "The bridge helm is not linked to a commissioned hull."
	return T.mfd_order(page, order, value, user, view, src)

// ---- Watchkeeping, topside conn priority & steer-spot lookup ---------------

/// Returns an operational elevated bridge helm (storey >= 1) on craft C currently manned by a conscious human, or null.
/proc/craft_manned_upper_bridge(datum/craft/C, mob/living/human/exclude = null)
	if (!C || !C.body || !C.body.placed())
		return null
	var/list/aboard = C.body.aboard()
	for (var/obj/structure/bridge_helm/BH in aboard)
		if (BH.telegraph_only || storey_of_own(BH) < 1 || !BH.ready_for_craft(C))
			continue
		for (var/mob/living/human/H in aboard)
			if (H == exclude || QDELETED(H) || H.stat != CONSCIOUS || H.lying || H.incapacitated())
				continue
			if (H.z == BH.z && within_reach(H, BH))
				return BH
	return null

/// Returns TRUE when H stands at an operational bridge helm or telegraph belonging to craft C.
/proc/human_at_bridge_helm(mob/living/human/H, datum/craft/C)
	if (!istype(H) || !C || !C.body || !C.body.placed())
		return FALSE
	for (var/obj/structure/bridge_helm/BH in range(1, H))
		if (BH.ready_for_craft(C) && within_reach(H, BH))
			return TRUE
	return FALSE

/// Returns an operational full bridge helm within H's storey-aware reach, or null.
/proc/steer_spot_bridge_near(mob/living/human/H)
	for (var/obj/structure/bridge_helm/BH in range(1, H))
		if (!BH.telegraph_only && BH.ready_for_craft() && within_reach(H, BH))
			return BH
	return null
