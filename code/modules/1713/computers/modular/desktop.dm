// 2013 machines (phase 4): the desktop computer and the laptop, both running
// Unga OS 94's desktop shell, plus the laptop battery and fibre data cable.
//
// A laptop needs no wrench: it sits where it is unfolded. Alt-click folds it
// into a carried item (its parts and files go with it) and using the folded
// laptop opens it on your tile. Off cable power it runs from its battery,
// one unit of charge for each thing you do on it; on cable power the battery
// fills again. Nothing ticks.

/obj/structure/modular_computer/desktop
	name = "desktop computer"
	desc = "A tower and flat screen. Open the case with a screwdriver to fit parts; drag a power cable to it."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "desktop_off"
	base_icon = "desktop"
	os_id = "unga_94"
	chassis_age = 8
	powerneeded = 2

/obj/structure/modular_computer/desktop/update_icon()
	icon_state = enabled && has_power() ? "desktop_on" : "desktop_off"

/obj/structure/modular_computer/laptop
	name = "laptop"
	desc = "A folding computer with a battery. Alt-click to fold it up and carry it; a power cable charges it."
	icon_state = "laptop_close"
	base_icon = "laptop"
	os_id = "unga_94"
	chassis_age = 8
	density = FALSE
	portable = TRUE
	powerneeded = 1

/obj/structure/modular_computer/laptop/slot_capacity(slot)
	switch (slot)
		if (COMPUTER_SLOT_CPU, COMPUTER_SLOT_DRIVE, COMPUTER_SLOT_NET, COMPUTER_SLOT_POWER)
			return 1
	return 0

/obj/structure/modular_computer/laptop/update_icon()
	icon_state = enabled && has_power() ? "laptop" : "laptop_close"

/// Returns the laptop's battery module, or null.
/obj/structure/modular_computer/laptop/proc/battery()
	return locate(/obj/item/computer_module/battery) in contents

/obj/structure/modular_computer/laptop/has_power()
	if (draw_cable_power())
		return TRUE
	var/obj/item/computer_module/battery/B = battery()
	return B && B.charge > 0

/obj/structure/modular_computer/laptop/spend_power()
	var/obj/item/computer_module/battery/B = battery()
	if (draw_cable_power())
		if (B)
			B.charge = B.max_charge
		return TRUE
	if (!B || B.charge <= 0)
		return FALSE
	B.charge--
	return TRUE

/obj/structure/modular_computer/laptop/AltClick(mob/living/human/user)
	if (!istype(user) || user.stat != CONSCIOUS || !user.Adjacent(src) || !user.can_use_hands())
		return
	fold(user)

/// Folds the laptop into a portable item for user. Returns the item, or null.
/obj/structure/modular_computer/laptop/proc/fold(mob/living/human/user)
	if (!isturf(loc))
		return null
	if (enabled)
		power_down()
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
		SET_LAZY(powersource, null)
	case_open = FALSE
	var/obj/item/folded_laptop/F = new(loc)
	forceMove(F)
	F.name = "folded [name]"
	computer_lan_changed()
	if (user)
		user.put_in_hands(F)
		to_chat(user, "You fold \the [src] shut.")
	return F

/obj/item/folded_laptop
	name = "folded laptop"
	desc = "A laptop, shut. Use it to open it out on the floor or a table where you stand."
	icon = 'icons/obj/computers.dmi'
	icon_state = "laptop_close"
	w_class = ITEM_SIZE_NORMAL
	flammable = FALSE

/// Returns the laptop stored inside this folded item, or null.
/obj/item/folded_laptop/proc/laptop()
	return locate(/obj/structure/modular_computer/laptop) in contents

/obj/item/folded_laptop/attack_self(mob/living/human/user)
	unfold(user)

// Opens the laptop on the holder's tile. Returns it, or null.
/// Unfolds the laptop onto the floor for user. Returns the laptop, or null if there is no room.
/obj/item/folded_laptop/proc/unfold(mob/living/human/user)
	var/turf/T = get_turf(user ? user : src)
	var/obj/structure/modular_computer/laptop/L = laptop()
	if (!T || !L)
		return null
	if (storey_locate(/obj/structure/modular_computer, T, src))
		if (user)
			to_chat(user, "<span class='notice'>There is already a computer here.</span>")
		return null
	L.forceMove(T)
	L.update_icon()
	computer_lan_changed()
	if (user)
		user.drop_from_inventory(src)
		to_chat(user, "You open \the [L].")
	qdel(src)
	return L

// --- Battery ----------------------------------------------------------------

/obj/item/computer_module/battery
	name = "laptop battery"
	desc = "A slim rechargeable pack that runs a laptop away from cable power."
	icon = 'icons/obj/modern_computers.dmi'
	icon_state = "laptop_battery"
	slot = COMPUTER_SLOT_POWER
	module_age = 8
	tier = 2
	var/charge = COMPUTER_BATTERY_MAX
	var/max_charge = COMPUTER_BATTERY_MAX

/obj/item/computer_module/battery/detail_text()
	return "[round(100 * charge / max_charge)]% charge"

// --- Fibre data cable -------------------------------------------------------

/obj/item/stack/data_lan_cable/fibre
	name = "fibre data cable coil"
	singular_name = "fibre data cable segment"
	desc = "Glass fibre data cable in a light jacket: a long reel for long runs on dry ground. It carries no power."
	color = "#f0a040"
	max_amount = 100
	segment_type = /obj/structure/data_lan_cable/fibre

/obj/structure/data_lan_cable/fibre
	name = "fibre data cable"
	desc = "A glass fibre data segment. Terminals and computers plug into the cable beneath them. A wrench changes the ports; wirecutters recover the cable."
	color = "#f0a040"
	coil_type = /obj/item/stack/data_lan_cable/fibre
