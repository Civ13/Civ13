// ============================================================
// The display of the personal submersible (docs/vehicle-mfd.md)
// ------------------------------------------------------------
// DIVE, for whoever sits inside it: surface, submerged or docked, the water
// under it against what its hull is rated for, hull, battery, lamps, the
// oxygen flask and the cabin air, the crew, and the last sonar ping. The
// pilot gets the keys to dive, surface, dock and launch; anyone aboard works
// the lamps and the sonar. Every key works through the same procs as the
// Submersible verbs, under the same rules. Nothing here is saved.
// ============================================================

/obj/structure/submersible/mfd_kind()
	return "submersible"

/obj/structure/submersible/mfd_pages(mob/user)
	return list("DIVE")

/obj/structure/submersible/mfd_usable(mob/user)
	return user && user.loc == src

/obj/structure/submersible/mfd_reading(page, mob/user, datum/vehicle_mfd/view)
	if (page != "DIVE")
		return list()
	var/list/R = dive_gauges()
	R["controls"] = mfd_dive_controls(user)
	return R

// The keys user has, worded as the page shows them.
/// Returns the DIVE keys user has in the submersible now.
/obj/structure/submersible/proc/mfd_dive_controls(mob/user)
	. = list()
	if (!crew_verb_ok(user) || busy)
		return
	if (user == pilot)
		if (docked)
			. += "Launch"
		else if (submerged())
			if (storey_fitting < 0) // down the water storeys (submersible_storeys.dm)
				. += "Deeper"
				. += "Rise"
			. += "Surface"
			if (bay_near())
				. += "Dock"
		else
			. += "Dive"
	. += lamps ? "Lamps off" : "Lamps on"
	if (submerged())
		. += "Sonar ping"

/obj/structure/submersible/mfd_order(page, order, value, mob/user, datum/vehicle_mfd/view)
	if (!crew_verb_ok(user))
		return "You cannot work the controls like this."
	if (order != "control")
		return "The display makes nothing of that."
	if (page != "DIVE")
		return null
	if (!istext(value) || !(value in mfd_dive_controls(user)))
		return "That control is not to hand where you sit."
	switch (value)
		if ("Dive")
			spawn(0)
				dive(user)
		if ("Surface")
			spawn(0)
				surface(user)
		if ("Deeper")
			return sea_storey_sub_deeper(user)
		if ("Rise")
			return sea_storey_sub_rise(user)
		if ("Dock")
			var/obj/bay = bay_near()
			if (!bay || !dock_into(bay))
				return "There is no free docking bay close enough."
		if ("Launch")
			if (!undock())
				return "There is no clear water outside the bay to launch into."
		if ("Lamps on", "Lamps off")
			set_lamps(value == "Lamps on")
		if ("Sonar ping")
			if (!ping(user))
				return "The sonar does not answer."
	return null

/obj/structure/submersible/verb/sub_displays()
	set name = "Displays"
	set category = "Submersible"
	set src = usr.loc
	if (!crew_verb_ok(usr))
		return
	var/why = vehicle_mfd_open(usr, src)
	if (why)
		to_chat(usr, SPAN_WARNING(why))
