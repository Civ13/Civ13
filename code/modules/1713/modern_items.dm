///Mostly electrically powered stuff

/obj/structure/lamp
	needs_world_init = TRUE
	name = "small lamp post"
	desc = "A small lamp post, good for outdoor illumination."
	icon = 'icons/obj/lighting.dmi'
	icon_state = "lamppost_small"
	var/base_icon = "lamppost_small"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/on = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	crushable = FALSE
	powerneeded = 2
	var/light_amt = 6 //light range
	layer = 3.95
	var/brightness_color = null
	var/lamp_inside = TRUE
	/// TRUE when the fitted bulb is an LED bulb or tube, so it comes back out as one.
	var/lamp_led = FALSE
	var/lamp_broken = FALSE
	var/ltype = "lbulb"
/obj/structure/lamp/New()
	..()
	do_light()

/obj/structure/lamp/initialize()
	..()
	hang_on_wall()

/obj/structure/lamp/after_load()
	..()
	hang_on_wall()

/// Puts a bulb or tube on the face of a solid wall under whatever stands in front of that wall. A lamp that shares its tile with something else stays over it.
/obj/structure/lamp/proc/hang_on_wall()
	if (storey_fitting || !tilt_wall_light(src))
		return
	layer = initial(layer)
	var/turf/wall/W = loc
	if (dir != SOUTH || !istype(W) || W.layer >= WALL_LIGHT_LAYER)
		return
	for (var/obj/O in W) // any storey: only ground-floor things count below
		if (O.layer >= WALL_LIGHT_LAYER && O.layer < layer && !storey_of(O))
			return
	layer = WALL_LIGHT_LAYER

/obj/structure/lamp/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (istype(mover, /obj/structure/drone))
		var/obj/structure/drone/D = mover
		if (D.flying)
			return TRUE
	if (istype(mover, /obj/item/projectile))
		if (prob(80))
			return TRUE
		else
			return FALSE
	else
		return ..()
/obj/structure/lamp/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W,/obj/item/lightbulb) && !lamp_inside)
		var/obj/item/lightbulb/L = W
		if (!L.broken && L.ltype == ltype)
			to_chat(user, "You put the lightbulb in.")
			lamp_led = L.led
			qdel(W)
			lamp_inside = TRUE
			lamp_broken = FALSE
			icon_state = base_icon
			update_icon()
			return
	if (is_tool(W, TOOL_WRENCH) && !not_movable)
		if (powersource)
			to_chat(user, "<span class='notice'>Remove the cables first.</span>")
			return
		if (istype(src, /obj/structure/engine))
			var/obj/structure/engine/EN = src
			if (!isemptylist(EN.connections))
				to_chat(user, "<span class='notice'>Remove the cables first.</span>")
				return
		toggle_anchor(user)
		return
	if (!anchored)
		to_chat(user, "<span class='notice'>Fix the lamp in place with a wrench first.</span>")
		return
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, "There's already a cable connected here! Split it further from \the [src].")
			return
		var/obj/item/stack/cable_coil/CC = W
		SET_LAZY(powersource, CC.place_turf(get_turf(src), user, turn(get_dir(user,src),180)))
		if (!powersource)
			return
		powersource.connections += src
		var/opdir1 = 0
		var/opdir2 = 0
		if (powersource.tiledir == "horizontal")
			opdir1 = 4
			opdir2 = 8
		else if  (powersource.tiledir == "vertical")
			opdir1 = 1
			opdir2 = 2
		powersource.update_icon()

		if (opdir1 != 0 && opdir2 != 0)
			for(var/obj/structure/cable/NCOO in storey_contents(get_turf(get_step(powersource,opdir1)), src))
				if ((NCOO.tiledir == powersource.tiledir) && NCOO != powersource && powersource.same_wiring_domain(NCOO))
					if (!(powersource in NCOO.connections) && !list_cmp(powersource.connections, NCOO.connections))
						NCOO.connections += powersource
					if (!(NCOO in powersource.connections) && !list_cmp(powersource.connections, NCOO.connections))
						powersource.connections += NCOO
					to_chat(user, "You connect the two cables.")

			for(var/obj/structure/cable/NCOC in storey_contents(get_turf(get_step(powersource,opdir2)), src))
				if ((NCOC.tiledir == powersource.tiledir) && NCOC != powersource && powersource.same_wiring_domain(NCOC))
					if (!(powersource in NCOC.connections) && !list_cmp(powersource.connections, NCOC.connections))
						NCOC.connections += powersource
					if (!(NCOC in powersource.connections) && !list_cmp(powersource.connections, NCOC.connections))
						powersource.connections += NCOC
		to_chat(user, "You connect the cable to \the [src].")
	else
		..()


/obj/structure/lamp/update_icon()
	if (lamp_inside && !lamp_broken && on)
		icon_state = "[base_icon]_on"
	else if (lamp_inside && !lamp_broken && !on)
		icon_state = base_icon
	else if (!lamp_inside)
		icon_state = "[base_icon]_empty"
	else if (lamp_inside && lamp_broken)
		icon_state = "[base_icon]_broken"
// A whole lamp shines or not by the power it gets (do_light), whatever a save says.
/obj/structure/lamp/persistence_map_rebuilt_var(key)
	return (lamp_inside && !lamp_broken && (key in list("on", "light_range", "light_color", "icon_state"))) || ..()

/// Lights the lamp if it has a working bulb and power.
/obj/structure/lamp/proc/do_light()
	if (!lamp_broken && lamp_inside)
		if ((check_power() || !powerneeded) && !station_tech_out(src)) // station_wizard/wizard_spells.dm
			if (brightness_color)
				set_light(light_amt, 1, brightness_color)
			else
				set_light(light_amt)
			update_icon()
			powered = TRUE
			on = TRUE
		else
			set_light(0)
			update_icon()
			powered = FALSE
			on = FALSE
	else
		if (powersource && (grid_power_request_until || powersource.power_consumers[src]))
			powersource.update_power(0, 1, src)
		set_light(0)
		update_icon()
		powered = FALSE
		on = FALSE

	spawn(10)
		do_light()

/// Returns TRUE when the lamp can draw cable power, turning it on.
/obj/structure/lamp/proc/check_power()
	if (!powersource || !powerneeded)
		return FALSE
	else
		if (draw_cable_power())
			if (!on)
				on = TRUE
			return TRUE
		else
			if (on)
				powersource.update_power(-powerneeded,1,src)
				on = FALSE
			return FALSE


/obj/structure/lamp/bullet_act(var/obj/item/projectile/Proj)
	if (lamp_inside && !lamp_broken)
		visible_message("\The [src] shatters!")
		playsound(src, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
//		new/obj/item/weapon/material/shard(loc)
		on = FALSE
		lamp_broken = TRUE
		icon_state = "[base_icon]_broken"
		update_icon()
//	if (powersource)
//		var/obj/structure/cable/CB = powersource
//		CB.connections -= src
//		powersource = null
//	qdel(src)
	..()

/obj/item/lightbulb
	name = "lightbulb"
	icon = 'icons/obj/lighting.dmi'
	icon_state = "lbulb"
	anchored = FALSE
	density = FALSE
	opacity = FALSE
	var/broken = FALSE
	var/ltype = "lbulb"
	/// TRUE for an LED bulb or tube: it fits the same socket and draws a quarter of the power in an electric light fixture (electric_lights.dm).
	var/led = FALSE
	flags = CONDUCT

/obj/item/lightbulb/broken
	name = "broken lightbulb"
	icon_state = "lbulb_broken"
	broken = TRUE

/obj/item/lightbulb/tube
	name = "light tube"
	icon_state = "ltube"
	ltype = "ltube"

/obj/item/lightbulb/tube/broken
	name = "broken light tube"
	icon_state = "ltube_broken"
	broken = TRUE

/obj/structure/lamp/attack_hand(mob/living/human/user as mob)
	if (lamp_inside)
		if (lamp_broken)
			to_chat(user, "You remove the broken lightbulb.")
			lamp_inside = FALSE
			lamp_broken = FALSE
			var/obj/item/lightbulb/broken/LP = new/obj/item/lightbulb/broken
			LP.ltype = ltype
			LP.icon_state = "[ltype]_broken"
			LP.update_icon()
			user.put_in_active_hand(LP)

		else
			to_chat(user, "You remove the lightbulb.")
			lamp_inside = FALSE
			var/bulb_path = /obj/item/lightbulb
			if (lamp_led)
				bulb_path = ltype == "ltube" ? /obj/item/lightbulb/tube/led : /obj/item/lightbulb/led
			lamp_led = FALSE
			var/obj/item/lightbulb/LP = new bulb_path
			if (!LP.led)
				LP.ltype = ltype
				LP.icon_state = "[ltype]"
				LP.update_icon()
			user.put_in_active_hand(LP)
		icon_state = "[base_icon]_empty"
		update_icon()
	else
		..()

/obj/structure/lamp/lamppost_small
	name = "small lamp post"
	desc = "A small lamp post, good for outdoor illumination."
	icon_state = "lamppost_small"
	powerneeded = 2
	light_amt = 6
/obj/structure/lamp/lamppost_small/alwayson
	powerneeded = 0
	on = TRUE
/obj/structure/lamp/streetlight
	name = "street light"
	desc = "A street light, good for illuminating the streets."
	icon = 'icons/obj/lighting_32x64.dmi'
	base_icon = "streetlight"
	icon_state = "streetlight"
	powerneeded = 3
	light_amt = 7
/obj/structure/lamp/streetlight/alwayson
	powerneeded = 0
	on = TRUE


/obj/structure/lamp/lamp_small
	name = "small lightbulb"
	desc = "A small lightbulb."
	icon_state = "bulb"
	base_icon = "bulb"
	powerneeded = 1
	light_amt = 3
	not_movable = FALSE
	not_disassemblable = FALSE

/obj/structure/lamp/lamp_small/broken
	lamp_broken= TRUE
	icon_state = "bulb_broken"

/obj/structure/lamp/lamp_small/alwayson
	powerneeded = 0
	on = TRUE
/obj/structure/lamp/lamp_small/alwayson/white
	brightness_color = "#ffffff"
/obj/structure/lamp/lamp_small/alwayson/red
	brightness_color = "#da0205"
/obj/structure/lamp/lamp_small/alwayson/space
	icon_state = "spacelights"
	base_icon = "spacelights"
	brightness_color = "bee9e4"
/obj/structure/lamp/lamp_small/tank
	powerneeded = 1
	LAZY_VAR(/obj/structure/engine, connection)
	on = FALSE

/obj/structure/lamp/lamp_small/tank/check_power()
	if (!connection || !powerneeded)
		return FALSE
	else
		if (connection.on)
			if (!on)
				on = TRUE
			return TRUE
		else
			if (on)
				on = FALSE
			return FALSE

/obj/structure/lamp/lamp_small/tank/red
	icon_state = ""
	base_icon = ""
	brightness_color = "#da0205"

/obj/structure/lamp/lamp_small/tank/floodlight
	brightness_color = "#fff898"
	icon_state = ""
	base_icon = ""
	light_amt = 8

/obj/structure/lamp/lamp_small/tank/red/police
	name = "police lights"
	pixel_x=32
	update_icon()
		..()
		switch(dir)
			if(NORTH)
				pixel_x=-16
				pixel_y=0
			if(SOUTH)
				pixel_x=16
				pixel_y=0
			if(WEST)
				pixel_y=-16
				pixel_x=0
			if(EAST)
				pixel_y=16
				pixel_x=0
/obj/structure/lamp/lamp_small/tank/blue
	brightness_color = "#0202da"
/obj/structure/lamp/lamp_small/tank/blue/police
	name = "police lights"
	pixel_x=-32
	update_icon()
		..()
		switch(dir)
			if(NORTH)
				pixel_x=16
				pixel_y=0
			if(SOUTH)
				pixel_x=-16
				pixel_y=0
			if(WEST)
				pixel_y=16
				pixel_x=0
			if(EAST)
				pixel_y=-16
				pixel_x=0
/obj/structure/lamp/lamp_big
	name = "light tube"
	desc = "A light tube."
	icon_state = "tube"
	base_icon = "tube"
	powerneeded = 1.3
	light_amt = 4
	not_movable = FALSE
	not_disassemblable = FALSE
	ltype = "ltube"

/obj/structure/lamp/lamp_big/broken
	lamp_broken= TRUE
	icon_state = "tube_broken"

/obj/structure/lamp/lamp_big/alwayson
	powerneeded = 0
	on = TRUE
/obj/structure/lamp/lamp_big/alwayson/white
	brightness_color = "#ffffff"

// Digital Age (2026): an LED panel lights farther than a tube on a third of
// the power and takes ordinary replacement tubes.
/obj/structure/lamp/lamp_big/led
	name = "LED panel"
	desc = "A low-power LED light panel."
	powerneeded = 0.4
	light_amt = 5
	brightness_color = "#f4f8ff"

/obj/structure/refinery
	name = "petroleum refinery"
	desc = "A refinery that processes crude petroleum into gasoline, diesel, or kerosene."
	icon = 'icons/obj/obj32x64.dmi'
	icon_state = "refinery"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/list/obj/item/weapon/reagent_containers/glass/barrel/barrel = list()
	var/volume = 0
	var/volume_et = 0
	var/volume_di = 0
	var/maxvolume = 300
	var/active = FALSE
	var/product = "gasoline"
	var/tmp/refine_scheduled = FALSE // a refine() call is waiting to run
	powerneeded = 1

/obj/structure/refinery/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel))
		if (isemptylist(barrel))
			barrel += W
			H.drop_from_inventory(W)
			W.forceMove(src) // held inside, so it is saved with the refinery
			visible_message("[H] puts \the [W] in \the [src].","You put \the [W] in \the [src].")
			return
		else
			if (volume >= maxvolume)
				to_chat(H, SPAN_NOTICE("The refinery is full."))
				return
			var/obj/item/weapon/reagent_containers/glass/barrel/C = W
			if (C.reagents.has_reagent("petroleum",1))
				var/barrelamt = C.reagents.get_reagent_amount("petroleum")
				if (barrelamt < (maxvolume-volume))
					C.reagents.remove_reagent("petroleum",barrelamt)
					volume += barrelamt
					H.visible_message("[H] pours \the [W] into \the [src].", "You pour [barrelamt] units of petroleum from \the [W] into \the [src].")
					if (volume > maxvolume)
						volume = maxvolume
					return
				else
					C.reagents.remove_reagent("petroleum",(maxvolume-volume))
					volume += (maxvolume-volume)
					H.visible_message("[H] pours \the [W] into \the [src].", "You pour [maxvolume-volume] units of petroleum from \the [W] into \the [src].")
					if (volume > maxvolume)
						volume = maxvolume
					return
			else
				to_chat(H, SPAN_NOTICE("This [W] has no crude petroleum in it!"))
				return
	else if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(H,W)
		return

	else
		..()

/obj/structure/refinery/verb/empty()
	set category = null
	set name = "Remove Barrel"
	set src in range(1)
	remove_output_barrel(usr)

/// Removes the output barrel from the refinery for user. Returns FALSE if running or none is there.
/obj/structure/refinery/proc/remove_output_barrel(mob/user)
	var/obj/item/weapon/reagent_containers/glass/barrel/B = factory_output_barrel()
	if (active)
		to_chat(user, SPAN_NOTICE("You need to shut the refinery down first!"))
		return FALSE
	if (!B)
		to_chat(user, SPAN_NOTICE("There is no barrel to remove from \the [src]."))
		return FALSE
	if (!do_after(user, 35, src))
		return FALSE
	if (QDELETED(src) || QDELETED(user) || QDELETED(B) || active || !Adjacent(user) || B != factory_output_barrel())
		return FALSE
	var/turf/T = get_turf(src)
	if (!T || !B.forceMove(T) || B.loc != T)
		return FALSE
	barrel -= B
	user.visible_message("[user] removes \the [B] from \the [src].", "You remove \the [B] from \the [src].")
	return TRUE

/obj/structure/refinery/verb/set_product()
	set category = null
	set name = "Set Output"
	set src in range(1)

	var/mob/user = usr
	if (active)
		to_chat(user, SPAN_NOTICE("You need to shut the refinery down first!"))
		return
	var/list/options = list("Gasoline", "Diesel", "Kerosene")
	var/prod = WWinput(user, "What to produce?", "Refinery", "Cancel", options + list("Cancel"))
	if (!(prod in options) || QDELETED(src) || QDELETED(user) || !Adjacent(user))
		return
	// Another operator may have started the refinery while the prompt was open.
	if (active)
		to_chat(user, SPAN_NOTICE("You need to shut the refinery down first!"))
		return
	product = lowertext(prod)
	to_chat(user, "This refinery will now produce <b>[prod]</b>.")

/obj/structure/refinery/attack_hand(var/mob/living/human/H)
	if (active)
		active = FALSE
		powered = FALSE
		powersource.update_power(-powerneeded,1,src)
		to_chat(H, "You power off the refinery.")
		return
	if (isemptylist(barrel))
		to_chat(H, SPAN_NOTICE("There is no barrel to collect the refined products."))
		return
	if (volume <= 0 && volume_di <= 0 && volume_et <= 0)
		to_chat(H, SPAN_NOTICE("The refinery is empty! Put some precursors in first."))
		return

	if (!active && powersource && !powersource.powered)
		to_chat(H, SPAN_NOTICE("There is not enough power to start the refinery."))
		return
	else if (!active && draw_cable_power())
		active = TRUE
		powered = TRUE
		power_on()
		to_chat(H, "You power the refinery.")
		return
	else
		to_chat(H, SPAN_NOTICE("There is not enough power to start the refinery."))
		return

/// Starts the refinery cycle if it is active, scheduling the next refining step.
/obj/structure/refinery/proc/power_on()
	if (active)
		update_icon()
		refine_scheduled = TRUE
		spawn(600) // 1 minute
			refine_scheduled = FALSE
			refine()
	else
		update_icon()
		return


// Credit the barrel first and debit only the crude used for its accepted output.
// A partly full barrel must not cause the refinery to discard the rest of a batch.
/// Refines a batch of petroleum into output, based on the refinery product. Returns the amount made.
/obj/structure/refinery/proc/refine_petroleum_batch(datum/reagents/output)
	if (!output || volume <= 0)
		return 0
	var/reagent_id = product
	var/rate = 0.7
	if (product == "gasoline" || product == "kerosene")
		rate = 0.8
	else
		reagent_id = "diesel" // Keep the legacy fallback for unknown settings.
	var/amount = min(10, volume) * rate
	amount = min(amount, output.get_free_space())
	if (amount < MINIMUM_CHEMICAL_VOLUME)
		return 0
	var/list/accepted = list()
	if (!output.add_reagent(reagent_id, amount, accepted_amount = accepted))
		return 0
	var/produced = accepted["amount"]
	volume = max(0, volume - produced / rate)
	return produced

/// Runs a refining step, stopping the refinery when the output barrel is full.
/obj/structure/refinery/proc/refine()
	if (powered && active && volume > 0 && !isemptylist(barrel))
		var/obj/item/weapon/reagent_containers/glass/barrel/B = factory_output_barrel()
		if (!B || !B.reagents || B.reagents.get_free_space() < MINIMUM_CHEMICAL_VOLUME)
			if (B)
				visible_message("The refinery stops working. The [B] is full.")
			active = FALSE
			powered = FALSE
			if (powersource)
				powersource.update_power(-powerneeded, 1, src)
			update_icon()
			return
		update_icon()
		if (!refine_petroleum_batch(B.reagents))
			// A rejected or sub-minimum batch has no retry scheduled; release power
			// so a later feed or barrel insertion can start the refinery again.
			active = FALSE
			powered = FALSE
			if (powersource)
				powersource.update_power(-powerneeded, 1, src)
			update_icon()
			return
		refine_scheduled = TRUE
		spawn(600) // 1 minute
			refine_scheduled = FALSE
			refine()
		return
	else
		update_icon()
		return
/obj/structure/refinery/update_icon()
	if (active)
		icon_state = "refinery1"
	else
		icon_state = "refinery"
//////////////////////////////////////BIOFUELS////////////////////////////////////

/obj/structure/refinery/biofuel
	name = "biofuel refinery"
	desc = "A biofuel refinery, used to produce ethanol and biodiesel."
	maxvolume = 300
	product = "biodiesel"

// Pours feed from a barrel into the shared feed store. Ethanol and oil share
// maxvolume, so the donor only loses what fits; impure ethanol stores less
// than it pours, scaled by its purity.
/// Pours reagent_id from container C into the refinery for H. Returns the amount taken.
/obj/structure/refinery/biofuel/proc/pour_feed(mob/living/human/H, obj/item/weapon/reagent_containers/C, reagent_id, label)
	var/free = maxvolume - volume_et - volume_di
	if (free <= 0)
		to_chat(H, SPAN_NOTICE("The refinery is full."))
		return 0
	var/barrelamt = C.reagents.get_reagent_amount(reagent_id)
	var/yield = 1
	if (reagent_id == "ethanol")
		var/strength = 0
		var/maxetvol = 0
		for (var/datum/reagent/ethanol/E in C.reagents.reagent_list)
			maxetvol += E.volume
			strength += E.volume*E.strength
		if (maxetvol <= 0)
			to_chat(H, SPAN_NOTICE("This [C] has no biofuel percursors in it!"))
			return 0
		yield = 1-((strength/maxetvol)/100)
		if (yield <= 0)
			to_chat(H, SPAN_NOTICE("This [C] has no biofuel percursors in it!"))
			return 0
	var/poured = min(barrelamt, free/yield)
	if (poured <= 0)
		return 0
	C.reagents.remove_reagent(reagent_id, poured)
	if (reagent_id == "ethanol")
		volume_et = min(volume_et + poured*yield, maxvolume - volume_di)
	else
		volume_di = min(volume_di + poured, maxvolume - volume_et)
	H.visible_message("[H] pours \the [C] into \the [src].", "You pour [round(poured, 0.1)] units of [label] from \the [C] into \the [src].")
	return poured

/obj/structure/refinery/biofuel/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/reagent_containers/glass/barrel))
		if (isemptylist(barrel))
			barrel += W
			H.drop_from_inventory(W)
			W.forceMove(src) // held inside, so it is saved with the refinery
			H.visible_message("[H] puts \the [W] in \the [src].", "You put \the [W] in \the [src].")
			return
		else
			if (volume_et+volume_di >= maxvolume)
				to_chat(H, SPAN_NOTICE("The refinery is full."))
				return
			var/obj/item/weapon/reagent_containers/glass/barrel/C = W
			if (C.reagents.has_reagent("olive_oil",1))
				pour_feed(H, C, "olive_oil", "olive oil")
				return
			else if (C.reagents.has_reagent("ethanol",1))
				pour_feed(H, C, "ethanol", "unpurified ethanol")
				return
			else if (C.reagents.has_reagent("fat_oil",1))
				pour_feed(H, C, "fat_oil", "fat oil")
				return
			else
				to_chat(H, SPAN_NOTICE("This [W] has no biofuel percursors in it!"))
				return
	else if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(H,W)
	else
		..()


/obj/structure/refinery/biofuel/set_product()
	set category = null
	set name = "Set Output"
	set src in range(1)

	if (active)
		to_chat(usr, "You need to shut the refinery down first!")
		return
	else
		var/prod = WWinput(usr, "What to produce?", "Refinery", "Cancel", list("Ethanol","Biodiesel","Cancel"))
		if (prod == "Cancel")
			return
		else if (prod == "Ethanol")
			product = "ethanol"
			to_chat(usr, "This refinery will now produce <b>Ethanol</b>.")
			return
		else if (prod == "Biodiesel")
			product = "biodiesel"
			to_chat(usr, "This refinery will now produce <b>Biodiesel</b>.")
			return


/obj/structure/refinery/biofuel/refine()
	if (powered && active && (volume_di > 0 || volume_et > 0) && !isemptylist(barrel))
		if (!barrel[1])
			active = FALSE
			update_icon()
			return
		if (barrel[1].reagents.total_volume >= barrel[1].reagents.maximum_volume)
			visible_message("The refinery stops working. The [barrel[1]] is full.")
			active = FALSE
			powered = FALSE
			if (powersource)
				powersource.update_power(-powerneeded, 1, src)
			update_icon()
			return
		update_icon()
		var/amt = 10
		var/output_room = max(0, barrel[1].reagents.get_free_space())
		if (volume_et < 0)
			volume_et = 0
		if (volume_di < 0)
			volume_di = 0
		if (product == "ethanol")
			if (volume_et < 10)
				amt = volume_et
			amt = min(amt, output_room)
			if (amt >= MINIMUM_CHEMICAL_VOLUME)
				volume_et -= amt
				barrel[1].reagents.add_reagent("pethanol",amt)
		else if (product == "biodiesel")
			if (volume_di < 10)
				amt = volume_di
			amt = min(amt, output_room / 0.7)
			if (0.7*amt >= MINIMUM_CHEMICAL_VOLUME)
				volume_di -= amt
				barrel[1].reagents.add_reagent("biodiesel",0.7*amt)
		else // default to diesel
			if (volume_di < 10)
				amt = volume_di
			amt = min(amt, output_room / 0.7)
			if (0.7*amt >= MINIMUM_CHEMICAL_VOLUME)
				volume_di -= amt
				barrel[1].reagents.add_reagent("biodiesel",0.7*amt)
		refine_scheduled = TRUE
		spawn(600) // 1 minute
			refine_scheduled = FALSE
			refine()
		return
	else
		update_icon()
		return

////////////////////////bakelizer (plastic maker)///////////////////

/obj/structure/bakelizer
	name = "bakelizer"
	desc = "A machine used to transform petroleum into plastics."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "bakelizer"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/list/obj/item/weapon/reagent_containers/glass/barrel/barrel = list()
	var/volume = 0
	var/active = FALSE
	var/plastic = 0
	var/tmp/refine_epoch = 0
	powerneeded = 10

/obj/structure/bakelizer/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	if (istype(W, /obj/item/weapon/reagent_containers))
		var/obj/item/weapon/reagent_containers/C = W
		if (!C.reagents || persistence_admission_blocked())
			return
		var/barrelamt = bakelizer_load_petroleum(C)
		if (barrelamt)
			H.visible_message("[H] pours \the [W] into \the [src].", "You pour [barrelamt] units of petroleum from \the [W] into \the [src].")
			return
		else if (bakelizer_load_alcohol(C, H)) // synthetic_rubber.dm: alcohol for Buna rubber
			return
		else if (bakelizer_fill(C, H)) // resin_laminate.dm: draw off liquid resins
			return
		else
			to_chat(H, SPAN_NOTICE("This [W] has no crude petroleum in it!"))
			return
	else if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(H,W)
	else
		..()


/// Loads petroleum from container C into the bakelizer. Returns the amount taken.
/obj/structure/bakelizer/proc/bakelizer_load_petroleum(obj/item/weapon/reagent_containers/C)
	if (QDELETED(C) || !C.reagents || !isturf(loc) || persistence_admission_blocked())
		return 0
	var/amount = C.reagents.get_reagent_amount("petroleum")
	if (amount < 1)
		return 0
	if (!C.reagents.remove_reagent("petroleum", amount, TRUE))
		return 0
	volume += amount
	bakelizer_desc()
	return amount

/obj/structure/bakelizer/attack_hand(var/mob/living/human/H)
	if (!istype(H) || H.incapacitated() || H.restrained() || !H.Adjacent(src) || persistence_admission_blocked())
		return
	if (active)
		stop_refining()
		to_chat(H, SPAN_NOTICE("You power off the [src]."))
		return
	if (!bakelizer_setting_allowed(setting, H))
		if (map && map.persistence && setting == "polymer_pellets")
			to_chat(H, SPAN_WARNING("Learn Industrial Plastics before making thermoplastic pellets."))
		else if (map && map.persistence && setting == "synthetic_rubber")
			to_chat(H, SPAN_WARNING("Learn Combustion before making synthetic rubber."))
		else
			to_chat(H, SPAN_WARNING("You don't have the research or era for this setting."))
		return
	if (setting == "synthetic_rubber" && map && map.persistence)
		early_rubber = !crafting_node_allowed(H, "industrial_plastics")
	if (!bakelizer_batch_ready())
		to_chat(H, SPAN_NOTICE(bakelizer_feed_hint()))
		return
	if (!isturf(loc) || !draw_cable_power())
		to_chat(H, SPAN_WARNING("There is not enough cable power to start the [src]."))
		return
	active = TRUE
	powered = TRUE
	update_icon()
	queue_refine(++refine_epoch)
	to_chat(H, SPAN_NOTICE("You start the [src]. The first batch takes one minute."))

/// Stops the bakelizer and releases its power draw.
/obj/structure/bakelizer/proc/stop_refining()
	refine_epoch++
	active = FALSE
	powered = FALSE
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	update_icon()
	bakelizer_desc()

/// Refines one batch for the bakelizer's current setting. Returns TRUE if it made something.
/obj/structure/bakelizer/proc/bakelizer_refine_batch()
	if (!bakelizer_batch_ready() || !(setting in bakelizer_settings()) || !bakelizer_epoch_allows(setting) || persistence_admission_blocked())
		return FALSE
	// Buna rubber can be made from alcohol instead (synthetic_rubber.dm).
	if (!bakelizer_use_alcohol())
		volume -= bakelizer_petroleum_cost()
	bakelizer_make()
	bakelizer_desc()
	return TRUE

/// Schedules the next refine step for epoch in a minute.
/obj/structure/bakelizer/proc/queue_refine(epoch)
	addtimer(CALLBACK(src, PROC_REF(refine), epoch), 1 MINUTE)

/// Runs a refine step for epoch, stopping the bakelizer if it can no longer refine.
/obj/structure/bakelizer/proc/refine(epoch)
	// An old timer may not refine after a stop, restart or restored state.
	if (QDELETED(src) || !active || epoch != refine_epoch)
		return
	if (persistence_admission_blocked())
		queue_refine(epoch)
		return
	if (!isturf(loc) || !bakelizer_batch_ready() || !draw_cable_power() || !bakelizer_refine_batch())
		stop_refining()
		return
	powered = TRUE
	if (!bakelizer_batch_ready())
		stop_refining()
		return
	queue_refine(epoch)

/obj/structure/bakelizer/persistence_runtime_var(key)
	if (key == "refine_epoch" || key == "active" || key == "powered")
		return TRUE
	return ..()

/obj/structure/bakelizer/after_load()
	. = ..()
	stop_refining()

/obj/structure/bakelizer/Destroy()
	stop_refining()
	return ..()

/obj/structure/bakelizer/verb/empty()
	set category = null
	set name = "Remove Plastic"
	set src in range(1)

	if (!ishuman(usr) || usr.incapacitated() || usr.restrained() || !usr.Adjacent(src) || persistence_admission_blocked())
		return
	var/ejected = bakelizer_eject_pellets(usr) // resin_laminate.dm
	ejected = bakelizer_eject_nylon(usr) || ejected
	ejected = bakelizer_eject_rubber(usr) || ejected // synthetic_rubber.dm
	ejected = bakelizer_eject_photopolymer(usr) || ejected // resin_printer.dm
	if (ejected && !plastic)
		return
	if (!plastic)
		to_chat(usr, "Theres no finished plastic in the [src].")
		bakelizer_desc()
		return
	else if (plastic <= 0)
		plastic = 0
		bakelizer_desc()
		return
	else if (plastic > 0)
		var/turf/site = get_turf(src)
		var/obj/item/stack/material/plastic/plastic_type = /obj/item/stack/material/plastic
		var/stack_limit = initial(plastic_type.max_amount)
		while (plastic > 0)
			var/amount = min(plastic, stack_limit)
			if (!spawn_stack(plastic_type, site, amount))
				break
			plastic -= amount
		bakelizer_desc()
		return
/obj/structure/bakelizer/update_icon()
	if (active)
		icon_state = "bakelizer_on"
	else
		icon_state = "bakelizer"

/obj/structure/shopping_cart
	name = "shopping cart"
	desc = "A metal shopping cart."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "shopping_cart"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	anchored = FALSE
	density = TRUE
	opacity = FALSE
	var/obj/item/weapon/storage/internal/storage // carried
	var/max_storage = 6
/obj/structure/shopping_cart/update_icon()
	overlays.Cut()
	for (var/obj/item/I in storage)
		var/image/IM = image(I.icon, I.icon_state, layer=src.layer-0.1)
		var/matrix/M = matrix()
		M.Scale(0.7)
		IM.transform = M
		overlays += IM
	..()

/obj/structure/shopping_cart/New()
	..()
	storage = new/obj/item/weapon/storage/internal(src)
	storage.storage_slots = max_storage
	storage.max_w_class = 5
	storage.max_storage_space = max_storage*5
	update_icon()
/obj/structure/shopping_cart/Destroy()
	qdel(storage)
	storage = null
	..()

/obj/structure/shopping_cart/attack_hand(mob/user as mob)
	if (istype(user, /mob/living/human) && within_reach(user, src))
		storage.open(user)
		update_icon()
	else
		return
/obj/structure/shopping_cart/MouseDrop(obj/over_object as obj)
	if (storage.handle_mousedrop(usr, over_object))
		..(over_object)
		update_icon()

/obj/structure/shopping_cart/attackby(obj/item/W as obj, mob/user as mob)
	..()
	storage.attackby(W, user)
	update_icon()
///////////////////////////////////////////////////////////////////////////////Katana Wall Stand////////////////////////

/obj/structure/katana_stand
	name = "katana display"
	desc = "A display for a katana mounted to a wall."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "katana_stand"
	item_state = "katana_stand"
	flammable = FALSE
	not_movable = TRUE
	not_disassemblable = TRUE
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	var/obj/item/weapon/storage/internal/storage // carried
	var/max_storage = 3

/obj/structure/katana_stand/update_icon()
	if (storage.contents.len > 0)
		icon_state = "katana_stand1"
	else
		icon_state = "katana_stand"
	return

/obj/structure/katana_stand/New()
	..()
	storage = new/obj/item/weapon/storage/internal(src)
	storage.storage_slots = 1
	storage.max_w_class = 3
	storage.max_storage_space = max_storage*3
	storage.can_hold = list(/obj/item/clothing/accessory/storage/sheath/katana, /obj/item/clothing/accessory/storage/sheath/katana/full, /obj/item/weapon/material/sword/katana)
	update_icon()

/obj/structure/katana_stand/Destroy()
	qdel(storage)
	storage = null
	..()

/obj/structure/katana_stand/attack_hand(mob/user as mob)
	if (istype(user, /mob/living/human) && within_reach(user, src))
		storage.open(user)
		update_icon()
	else
		return

/obj/structure/katana_stand/MouseDrop(obj/over_object as obj)
	if (storage.handle_mousedrop(usr, over_object))
		..(over_object)
		update_icon()

/obj/structure/katana_stand/attackby(obj/item/W as obj, mob/user as mob)
	..()
	storage.attackby(W, user)
	update_icon()

/obj/structure/katana_stand/full

/obj/structure/katana_stand/full/New()
	..()
	new /obj/item/weapon/material/sword/katana(src.storage)
	update_icon()

/obj/structure/floodlight //Works in the basic way, will need more coding for powersupply, being destroyable, etc.
	name = "floodlight"
	desc = "A floodlight, good for outdoor illumination in dark conditions."
	icon ='icons/obj/lighting.dmi'
	icon_state = "floodlight"
	var/floodlighton = 0
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	anchored = TRUE
	density = TRUE
	opacity = FALSE
	powerneeded = 0

/obj/structure/floodlight/on/on_runtime_spawn()
	..()
	floodlighton = 1
	set_light(8)
	icon_state = "floodlight_on"

/obj/structure/floodlight/Destroy()
	set_light (0)
	..()

/obj/structure/floodlight/attack_hand(var/mob/living/human/H)
	if (!floodlighton)
		floodlighton = 1
		set_light (8)
		icon_state ="floodlight_on"
		playsound (loc, 'sound/effects/Custom_flashlight.ogg', 75, TRUE)
	else
		floodlighton = 0
		set_light (0)
		icon_state ="floodlight"
		playsound (loc, 'sound/effects/Custom_flashlight.ogg', 75, TRUE)


/obj/structure/metal_detector
	name = "walkthrough metal detector"
	desc = "Detects metallic objects when people pass through it."
	icon ='icons/obj/modern_structures.dmi'
	icon_state = "metal_detector1"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = TRUE
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	layer = 2.99 //below doors
	powerneeded = 0
	var/on = TRUE

	on_runtime_spawn()
		..()
		update_power_look()

	after_load()
		..()
		update_power_look()

	// Off shows the unlit sprite; on shows the green ready light.
	proc/update_power_look()
		if (on)
			icon_state = "metal_detector1"
			set_light(2, 0.5, "#62cc53")
		else
			icon_state = "metal_detector"
			set_light(0)

	proc/toggle()
		on = !on
		update_power_look()

	proc/checkmob(mob/living/human/H)
		if (!on)
			return FALSE
		if (!H)
			return FALSE
		for(var/obj/item/I in H)
			if(I.flags & CONDUCT)
				return TRUE
			for(var/obj/item/I1	in I)
				if(I1.flags & CONDUCT)
					return TRUE
				for(var/obj/item/I2	in I1)
					if(I2.flags & CONDUCT)
						return TRUE
					for(var/obj/item/I3	in I2)
						if(I3.flags & CONDUCT)
							return TRUE
		return FALSE

	Crossed(AM as mob)
		if (isobserver(AM)) return
		if (istype(AM, /obj/item/projectile)) return
		if (ishuman(AM))
			trigger(AM)

	Bumped(AM as mob)
		if (isobserver(AM)) return
		if (istype(AM, /obj/item/projectile)) return
		if (ishuman(AM))
			trigger(AM)

	proc/trigger(mob/living/human/H)
		if (!H)
			return
		if (checkmob(H))
			bleep()

	proc/bleep()
		icon_state = "metal_detector2"
		playsound(loc, 'sound/machines/metal_detector.ogg', 100, 0)
		set_light(2, 0.5,"#ce3535")
		spawn(30)
			update_power_look() // stays dark if it was switched off meanwhile

	attack_hand(mob/M)
		if (!ishuman(M))
			return
		if(!on)
			on = TRUE
			M.visible_message("[M] turns the metal detector on.", "You turn the metal detector on.")
			update_power_look()
		else
			M.visible_message("<span class='warning'>[M] is trying to turn the metal detector off!</span>", "You start turning the metal detector off...")
			if(do_after(M, 50, src))
				M.visible_message("<span class='warning'>[M] turns the metal detector off.</span>", "You turn the metal detector off.")
				on = FALSE
				update_power_look()

/obj/structure/drill
	name = "industrial drill"
	desc = "A heavy industrial deep drill used to collect minerals that are hidden far underground. Requires 150 cable power and uncovered dirt, on the surface or underground. Produces 2 minerals every two minutes. Clear the output tile before it reaches 12 stacks."
	icon = 'icons/obj/machines/mining_drill.dmi'
	icon_state = "mining_drill"
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	density = TRUE
	var/ore_types = list(
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/iron,
		/obj/item/stack/ore/gold,
		/obj/item/stack/ore/glass,
		/obj/item/stack/ore/silver,
		/obj/item/stack/ore/copper,
		/obj/item/stack/ore/tin,
		/obj/item/stack/ore/tin,
		/obj/item/stack/ore/tin,
		/obj/item/stack/ore/zinc,
		/obj/item/stack/ore/zinc,
		/obj/item/stack/ore/saltpeter,
		/obj/item/stack/ore/saltpeter,
		/obj/item/stack/ore/saltpeter,
		/obj/item/stack/ore/coal,
		/obj/item/stack/ore/coal,
		/obj/item/stack/ore/coal,
		/obj/item/stack/ore/coal,
		/obj/item/stack/ore/coal,
		/obj/item/stack/ore/sulphur,
		/obj/item/stack/ore/sulphur,
		/obj/item/stack/ore/sulphur,
		/obj/item/stack/ore/lead,
		/obj/item/stack/ore/lead,
		/obj/item/stack/ore/lead,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
		/obj/item/stack/material/stone,
	)
	var/active = FALSE
	var/next_spawn = -1
	var/tmp/process_pending = FALSE
	var/tmp/production_due = 0
	var/output_stack_limit = 12
	powerneeded = 150

/// Draws cable power for the drill and returns whether it is powered.
/obj/structure/drill/proc/check_power()
	powered = draw_cable_power()
	return powered

/// Stops the drill and releases its power draw.
/obj/structure/drill/proc/stop_drilling()
	active = FALSE
	next_spawn = -1
	production_due = 0
	if (powersource)
		powersource.update_power(-powerneeded, 1, src)
	powered = FALSE
	update_icon()

/obj/structure/drill/update_icon()
	..()
	icon_state = active ? "mining_drill_active" : (powered ? "mining_drill_powered" : "mining_drill")

/obj/structure/drill/attackby(var/obj/item/W as obj, var/mob/living/human/H as mob)
	..()
	if (!anchored)
		stop_drilling()
		to_chat(H, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return
	if (istype(W, /obj/item/stack/cable_coil))
		connect_cable(H,W)

/obj/structure/drill/attack_hand(var/mob/living/human/H)
	if (active)
		stop_drilling()
		to_chat(H, "You power off \the [src].")
		return
	if (!anchored)
		to_chat(H, SPAN_NOTICE("Fix \the [src] in place with a wrench first."))
		return
	active = TRUE
	next_spawn = 60
	production_due = world.time + 1200
	if (!process_pending)
		process_machine()
	if (active)
		to_chat(H, "You power up \the [src].")

// Validate the whole batch before changing stacks. No retained output queue.
/// Deposits quantity of ore_type on the drill's turf, with a bonus unit from a diamond bit. Returns the result.
/obj/structure/drill/proc/produce_minerals(var/ore_type, var/quantity)
	if (diamond_bit) // a diamond bit (gem_science.dm) brings up one more
		quantity++
	var/turf/T = get_turf(src)
	return T && T.deposit_small_resource(ore_type, quantity, output_stack_limit)

// Any z-level: the surface and cave floors on every map both qualify.
/// Returns TRUE when the drill is anchored on uncovered dirt.
/obj/structure/drill/proc/valid_drill_site()
	return anchored && istype(loc, /turf/floor/dirt) && !(locate(/obj/covers) in loc)

/// Runs the drill's processing step, stopping it if the site is invalid or power is lost.
/obj/structure/drill/proc/process_machine()
	if (!active || process_pending)
		return
	if (!valid_drill_site())
		stop_drilling()
		visible_message(SPAN_WARNING("\The [src] requires anchored, uncovered dirt."))
		return
	if (!check_power())
		stop_drilling()
		var/supply = powersource ? powersource.powerflow : 0
		var/other_demand = powersource ? max(0, powersource.currentflow - powersource.power_consumers[src]) : 0
		visible_message(SPAN_WARNING("\The [src] stops drilling: insufficient cable power ([max(0, supply - other_demand)] free of [supply] supply, [powerneeded] needed)."))
		return
	if (next_spawn <= 0 && world.time >= production_due)
		if (!produce_minerals(drill_ore(), 2))
			stop_drilling()
			visible_message(SPAN_WARNING("\The [src] stops drilling: clear its output tile, then restart it."))
			return
		next_spawn = 60
		production_due = world.time + 1200
	playsound(loc, 'sound/machines/drill.ogg', 100, FALSE)
	update_icon()
	// One pending callback survives stop/start. Toggling cannot spawn more loops.
	process_pending = TRUE
	spawn (2 SECONDS)
		process_pending = FALSE
		if (active)
			next_spawn--
			process_machine()

/obj/structure/drill/before_save()
	stop_drilling()
	return ..()

/obj/structure/drill/after_load()
	. = ..()
	process_pending = FALSE
	stop_drilling()

/obj/structure/drill/get_saved_vars()
	var/list/saved = ..()
	saved -= list("process_pending", "production_due")
	return saved

/obj/structure/drill/Destroy()
	stop_drilling()
	return ..()

// Output joins only a pile it would stack with: stone found here never tops up
// stone from another land (stone_origin.dm).
/// Returns TRUE when new ore_type output made here may be added to pile S.
/proc/deposit_pile_matches(obj/item/stack/S, ore_type)
	if (S.type != ore_type)
		return FALSE
	var/obj/item/stack/material/stone/stone = S
	return !istype(stone) || stone.origin == stone_origin_here()

/turf/proc/deposit_small_resource(var/ore_type, var/quantity, var/output_stack_limit = 12)
	if (!ispath(ore_type, /obj/item/stack) || quantity < 1 || quantity > 5)
		return FALSE
	var/turf/T = src
	if (!T)
		return FALSE
	var/stack_count = 0
	var/free_amount = 0
	for (var/obj/item/stack/S in storey_contents_at(T, 0))
		stack_count++
		if (deposit_pile_matches(S, ore_type))
			free_amount += max(0, S.max_amount - S.amount)
	if (stack_count >= output_stack_limit && free_amount < quantity)
		return FALSE
	var/remaining = quantity
	for (var/obj/item/stack/S in storey_contents_at(T, 0))
		if (!deposit_pile_matches(S, ore_type))
			continue
		var/transfer = min(remaining, max(0, S.max_amount - S.amount))
		S.amount += transfer
		remaining -= transfer
		S.update_icon()
		if (!remaining)
			break
	if (remaining)
		var/obj/item/stack/output = new ore_type(T, remaining, FALSE)
		output.update_icon()
	return TRUE

