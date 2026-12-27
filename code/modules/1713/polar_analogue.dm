// Era 8 standalone Cryogenic Polar Analogue Chamber (0.5x rate when Antarctica
// is unlinked; 0.15x needing 3 imported polar logs when linked) and Era 9
// standalone meteoritic iridium fall check.

/obj/structure/polar_analogue_chamber
	name = "cryogenic polar analogue chamber"
	desc = "A refrigerated test chamber that simulates polar conditions for high-altitude and cold-climate research."
	icon = 'icons/obj/structures.dmi'
	icon_state = "freezer"
	density = TRUE
	anchored = TRUE
	flammable = FALSE
	powered = FALSE
	var/coolant_ok = FALSE
	var/oxygen_ok = FALSE
	var/polar_logs_loaded = 0
	var/required_watts = 400

/obj/structure/polar_analogue_chamber/proc/is_antarctica_linked()
	if (!transfer_bridge || !islist(transfer_bridge.peers))
		return FALSE
	for (var/peer in transfer_bridge.peers)
		if (findtext(lowertext("[peer]"), "antarctica"))
			return TRUE
	return FALSE

/obj/structure/polar_analogue_chamber/proc/check_power()
	if (draw_cable_power())
		powered = TRUE
	return powered

/obj/structure/polar_analogue_chamber/proc/research_rate_multiplier()
	if (!check_power() || !coolant_ok || !oxygen_ok)
		return 0
	if (is_antarctica_linked())
		return polar_logs_loaded >= 3 ? 0.15 : 0
	return 0.5

/obj/structure/polar_analogue_chamber/examine(mob/user)
	..()
	to_chat(user, SPAN_NOTICE("Power: [powered ? "on" : "off"]. Coolant: [coolant_ok ? "loaded" : "missing"]. Oxygen: [oxygen_ok ? "loaded" : "missing"]. Polar logs: [polar_logs_loaded]."))

/obj/structure/polar_analogue_chamber/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/paper))
		if (findtext(lowertext(W.name), "polar") || findtext(lowertext(W.name), "antarctic"))
			polar_logs_loaded++
			to_chat(user, SPAN_NOTICE("You load \the [W] into \the [src] ([polar_logs_loaded] logs loaded)."))
			qdel(W)
			return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!oxygen_ok && W.reagents.get_reagent_amount("oxygen") >= 10)
			W.reagents.remove_reagent("oxygen", 10)
			oxygen_ok = TRUE
			to_chat(user, SPAN_NOTICE("You charge \the [src]'s oxygen reserve."))
			return TRUE
		if (!coolant_ok && (W.reagents.get_reagent_amount("water") >= 20 || W.reagents.get_reagent_amount("ice") >= 10 || W.reagents.get_reagent_amount("cryoxadone") >= 5))
			if (W.reagents.get_reagent_amount("cryoxadone") >= 5)
				W.reagents.remove_reagent("cryoxadone", 5)
			else if (W.reagents.get_reagent_amount("ice") >= 10)
				W.reagents.remove_reagent("ice", 10)
			else
				W.reagents.remove_reagent("water", 20)
			coolant_ok = TRUE
			to_chat(user, SPAN_NOTICE("You charge \the [src]'s coolant loop."))
			return TRUE
	return ..()

/proc/polar_analogue_working(obj/O)
	if (!istype(O, /obj/structure/polar_analogue_chamber))
		return FALSE
	var/obj/structure/polar_analogue_chamber/C = O
	return C.research_rate_multiplier() > 0

/proc/npc_era9_meteor_iridium_allowed()
	if (!map || map.ordinal_age < 9)
		return FALSE
	if (transfer_bridge && islist(transfer_bridge.peers))
		for (var/peer in transfer_bridge.peers)
			if (findtext(lowertext("[peer]"), "antarctica"))
				return FALSE
	return TRUE
