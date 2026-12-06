// Visible leads (#8940): a machine attached by dragging a cable from the next
// tile shows the cable's half-span toward it, and only while the link stands.
/proc/riser_power_leads()
	var/obj/structure/cable/C = riser_cable(26, 20, 1)
	var/obj/structure/cable/C2 = riser_cable(28, 20, 1)
	var/mob/living/human/H = new(locate(26, 21, 1))
	var/obj/structure/closet/fridge/east = new(locate(27, 20, 1))
	var/obj/structure/closet/fridge/corner = new(locate(27, 21, 1))
	var/obj/structure/closet/fridge/same_tile = new(locate(26, 20, 1))
	east.anchored = TRUE
	corner.anchored = TRUE
	same_tile.anchored = TRUE
	riser_check("an unattached cable draws no lead", C.power_lead_dirs || C.overlays.len, 0)
	east.civ_attach_cable(C, H)
	var/image/lead = C.power_lead_images?.len ? C.power_lead_images[1] : null
	var/image/far = C.power_lead_images?.len > 1 ? C.power_lead_images[2] : null
	riser_check("dragging a cable onto a machine beside it draws the lead toward it", C.power_lead_dirs == (1 << EAST) && C.power_lead_images.len == 2 && lead?.icon_state == "0-[EAST]" && C.overlays.len == 2, TRUE)
	riser_check("the matching half is drawn on the machine's tile", far?.icon_state == "0-[WEST]" && far.pixel_x == 32 && !far.pixel_y, TRUE)
	corner.civ_attach_cable(C, H)
	riser_check("a machine across the corner gets a diagonal lead", C.power_lead_dirs == ((1 << EAST) | (1 << NORTHEAST)) && C.overlays.len == 4, TRUE)
	same_tile.civ_attach_cable(C, H)
	H.forceMove(locate(25, 23, 1))
	vc_render_block(24, 19, 29, 22, 1, "cable-leads")
	H.forceMove(locate(26, 21, 1))
	riser_check("a machine on the cable's own tile needs no lead", C.power_lead_dirs == ((1 << EAST) | (1 << NORTHEAST)) && C.overlays.len == 4, TRUE)
	H.forceMove(locate(27, 21, 1))
	east.civ_attach_cable(C2, H)
	riser_check("reconnecting to another cable moves the lead", C.power_lead_dirs == (1 << NORTHEAST) && C.overlays.len == 2 && C2.power_lead_dirs == (1 << WEST) && C2.overlays.len == 2, TRUE)
	qdel(corner)
	vc_render_block(24, 19, 29, 22, 1, "cable-leads-after-removal")
	riser_check("removing the machine removes its lead", !C.power_lead_dirs && !C.overlays.len, TRUE)
	east.forceMove(locate(27, 22, 1))
	riser_check("moving the machine away removes its lead", !C2.power_lead_dirs && !C2.overlays.len && east.powersource == C2, TRUE)
	riser_check("save excludes the lead drawing", C.persistence_runtime_var("overlays") && C.persistence_runtime_var("power_lead_images"), TRUE)
	east.forceMove(locate(27, 20, 1))
	C2.overlays.Cut()
	C2.power_lead_dirs = 0
	C2.power_lead_images = null
	C2.after_load()
	riser_check("load redraws the lead from the restored attachment", C2.power_lead_dirs == (1 << WEST) && C2.overlays.len == 2, TRUE)
