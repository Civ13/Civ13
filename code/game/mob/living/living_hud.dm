/// Hook for creating the HUD. Does nothing by default.
/mob/proc/create_HUD()
	return

/// Removes and deletes this mob's own HUD elements.
/mob/living/proc/destroy_HUD()
	var/mob/living/H = src
	// Other owners keep their renderer, vehicle, spell and transient screens.
	for (var/p in H.HUDneed)
		H.remove_HUD_element(H.HUDneed[p])
	for (var/HUDelement in H.HUDinventory)
		H.remove_HUD_element(HUDelement)
	for (var/HUDelement in H.HUDfrippery)
		H.remove_HUD_element(HUDelement)
	for (var/p in H.HUDtech)
		H.remove_HUD_element(H.HUDtech[p])
	H.HUDtech.Cut()
	H.HUDneed.Cut()
	H.HUDinventory.Cut()
	H.HUDfrippery.Cut()

/// Removes HUDelement from the client's screen and deletes it.
/mob/living/proc/remove_HUD_element(obj/screen/HUDelement)
	if (!HUDelement)
		return
	if (client)
		client.screen -= HUDelement
	HUDprocess -= HUDelement
	qdel(HUDelement)

/// Shows this mob's HUD elements on its client's screen.
/mob/living/proc/show_HUD()
	if (client)
		// Reattach owned members without withdrawing another owner's screens.
		for (var/p in HUDneed)
			client.screen |= HUDneed[p]
		for (var/obj/screen/HUDinv in HUDinventory)
			client.screen |= HUDinv
		for (var/obj/screen/frippery/HUDfri in HUDfrippery)
			client.screen |= HUDfri
		for (var/p in HUDtech)
			client.screen |= HUDtech[p]
		if(src.hud_used)
			for(var/thing in hud_used.plane_masters)
				var/obj/screen/plane_master/PM = hud_used.plane_masters[thing]
				// The constructor and sight updates own backdrop policy. In
				// particular, the root scene leases the raw game plane's filters.
				if(PM.wanted())
					src.client.screen |= PM
			if(hud_used.void_backdrop)
				client.screen |= hud_used.void_backdrop
			client.screen |= hud_used.vehicle_hud
			client.screen |= hud_used.wizard_hud
//For HUD checking needs

/// Sets the colour and alpha of this mob's HUD elements to _color and _alpha.
/mob/living/proc/recolor_HUD(var/_color, var/_alpha)
	for (var/i=1,i<=HUDneed.len,i++)
		var/p = HUDneed[i]
		var/obj/screen/HUDelm = HUDneed[p]
		HUDelm.color = _color
		HUDelm.alpha = _alpha
	for (var/obj/screen/HUDinv in HUDinventory)
		HUDinv.color = _color
		HUDinv.alpha = _alpha
	return

/// Hook for the main HUD check. Does nothing by default.
/mob/living/proc/check_HUD()//Main HUD check process
	return

/// Hook for checking the HUD datum. Does nothing by default.
/mob/living/proc/check_HUDdatum()//correct a datum?
	return
/// Hook for checking the inventory HUD. Does nothing by default.
/mob/living/proc/check_HUDinventory()//correct a HUDinventory?
	return
/// Hook for checking the HUD needs. Does nothing by default.
/mob/living/proc/check_HUDneed()
	return
/// Hook for checking the HUD decoration. Does nothing by default.
/mob/living/proc/check_HUDfrippery()
	return
/// Hook for checking the HUD process list. Does nothing by default.
/mob/living/proc/check_HUDprocess()
	return
/// Hook for checking the HUD technical elements. Does nothing by default.
/mob/living/proc/check_HUDtech()
	return
/// Hook for checking the HUD style. Does nothing by default.
/mob/living/proc/check_HUD_style()
	return


/// Hook for creating the inventory HUD. Does nothing by default.
/mob/living/proc/create_HUDinventory()//correct a HUDinventory?
	return
/// Hook for creating the HUD need elements. Does nothing by default.
/mob/living/proc/create_HUDneed()
	return
/// Hook for creating the HUD decoration. Does nothing by default.
/mob/living/proc/create_HUDfrippery()
	return
///mob/living/proc/create_HUDprocess()
//	return
/// Hook for creating the HUD technical elements. Does nothing by default.
/mob/living/proc/create_HUDtech()
	return

