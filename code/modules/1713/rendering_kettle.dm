// Rendering kettle: a big kettle over its own firebox for rendering animal fat
// in bulk. Press raw fat into it or pour in lard, feed the firebox with logs,
// light it, and it boils the lard down into fat oil (rendered tallow, 2 lard
// to 1 oil, the same yield as a pot on a campfire) a batch at a time. Draw the
// oil off into barrels with any open vessel. A full kettle of lard fills one
// wood barrel with oil. Small batches still render in a pot on any campfire
// (oven.dm), so the field route needs no kettle.

#define RENDER_KETTLE_LARD_PER_TICK 10 // lard rendered each two-second tick: a full kettle in under two minutes
#define RENDER_KETTLE_FUEL_PER_TICK 0.02 // logs burned each tick: one log renders a full kettle
#define RENDER_KETTLE_MAX_FUEL 10 // logs the firebox holds

/obj/structure/reagent_dispensers/rendering_kettle
	name = "rendering kettle"
	desc = "A big kettle over its own firebox, for rendering animal fat in bulk. Press raw fat in or pour in lard, add logs and light it: the lard boils down into fat oil that keeps. Draw the oil off into barrels."
	icon = 'icons/obj/kitchen.dmi'
	icon_state = "oil_pot0"
	anchored = TRUE
	max_capacity = 500
	amount_per_transfer_from_this = 50
	possible_transfer_amounts = list(10,25,50,100)
	light_color = "#E38F46"
	var/fuel = 0 // logs in the firebox
	var/tmp/on = FALSE

/obj/structure/reagent_dispensers/rendering_kettle/New()
	..()
	update_icon()

/obj/structure/reagent_dispensers/rendering_kettle/Destroy()
	processing_objects -= src
	return ..()

/obj/structure/reagent_dispensers/rendering_kettle/after_load()
	..()
	on = FALSE
	set_light(0)
	update_icon()

/obj/structure/reagent_dispensers/rendering_kettle/is_open_flame()
	return on

/obj/structure/reagent_dispensers/rendering_kettle/update_icon()
	if (on)
		icon_state = "oil_pot2"
	else if (reagents && reagents.total_volume > 0)
		icon_state = "oil_pot1"
	else
		icon_state = "oil_pot0"

/obj/structure/reagent_dispensers/rendering_kettle/examine(mob/user)
	..()
	var/lard = reagents ? reagents.get_reagent_amount("lard") : 0
	var/oil = reagents ? reagents.get_reagent_amount("fat_oil") : 0
	to_chat(user, "<span class='notice'>It holds [round(lard)] units of lard to render and [round(oil)] units of rendered fat oil.</span>")
	if (on)
		to_chat(user, "<span class='notice'>The fire under it is lit and the fat is rendering.</span>")
	to_chat(user, "<span class='notice'>Its firebox holds about [round(fuel, 0.1)] log\s, enough to render about [round(fuel / RENDER_KETTLE_FUEL_PER_TICK * RENDER_KETTLE_LARD_PER_TICK)] units of lard.</span>")

/obj/structure/reagent_dispensers/rendering_kettle/attackby(obj/item/W, mob/user)
	mfd_context_work_used(user, src) // context_work.dm: the context display shows the kettle's job
	if (istype(W, /obj/item/weapon/reagent_containers/food/snacks/animalfat))
		add_raw_fat(W, user)
		return TRUE
	var/log_fuel = solid_fuel_value(W, hearth_fuel_rates)
	if (log_fuel)
		if (fuel + log_fuel > RENDER_KETTLE_MAX_FUEL)
			to_chat(user, "<span class='warning'>The firebox is full.</span>")
			return TRUE
		var/mob/living/holder = user
		if (!istype(holder) || !holder.transfer_held_item_to(W, src))
			to_chat(user, SPAN_WARNING("You could not feed the fuel into the firebox."))
			return TRUE
		fuel += log_fuel
		to_chat(user, "<span class='notice'>You feed \the [W] into the firebox under \the [src].</span>")
		qdel(W)
		return TRUE
	if (isflamesource(W))
		light_fire(user)
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers) && W.is_open_container() && W.reagents)
		return transfer_with(W, user)
	return ..()

/obj/structure/reagent_dispensers/rendering_kettle/attack_hand(mob/user)
	mfd_context_work_used(user, src) // context_work.dm: the context display shows the kettle's job
	if (on)
		put_out()
		visible_message("<span class='notice'>[user] rakes out the fire under \the [src].</span>")
		return
	light_fire(user)

/// Presses raw fat piece F into the kettle as lard for user.
/obj/structure/reagent_dispensers/rendering_kettle/proc/add_raw_fat(obj/item/weapon/reagent_containers/food/snacks/animalfat/F, mob/user)
	if (F.rotten)
		to_chat(user, "<span class='warning'>\The [F] has gone rotten; it would spoil the whole kettle.</span>")
		return
	var/lard = F.reagents ? F.reagents.get_reagent_amount("lard") : 0
	if (lard <= 0)
		to_chat(user, "<span class='warning'>There is no fat left in \the [F].</span>")
		return
	if (reagents.get_free_space() < lard)
		to_chat(user, "<span class='warning'>\The [src] is too full for \the [F].</span>")
		return
	var/mob/living/holder = user
	if (!istype(holder) || !holder.transfer_held_item_to(F, src))
		to_chat(user, SPAN_WARNING("You could not put the fat in the kettle."))
		return
	reagents.add_reagent("lard", lard)
	to_chat(user, "<span class='notice'>You cut up \the [F] and drop it into \the [src].</span>")
	qdel(F)
	update_icon()

// An open vessel with lard in it pours the lard in; any other open vessel draws
// off rendered fat oil. Returns FALSE when there was nothing to do, so the
// barrel's own fill and dispense handling can take the click.
/// Moves lard from vessel V into the kettle, or fat oil from the kettle into V, for user.
/obj/structure/reagent_dispensers/rendering_kettle/proc/transfer_with(obj/item/weapon/reagent_containers/V, mob/user)
	var/lard = V.reagents.get_reagent_amount("lard")
	if (lard > 0)
		var/free = reagents.get_free_space()
		if (free <= 0)
			to_chat(user, "<span class='warning'>\The [src] is full.</span>")
			return TRUE
		var/moved = min(lard, free)
		V.reagents.remove_reagent("lard", moved)
		reagents.add_reagent("lard", moved)
		to_chat(user, "<span class='notice'>You pour [round(moved)] units of lard into \the [src].</span>")
		update_icon()
		return TRUE
	var/oil = reagents.get_reagent_amount("fat_oil")
	if (oil > 0)
		var/room = V.reagents.get_free_space()
		if (room <= 0)
			to_chat(user, "<span class='warning'>\The [V] is full.</span>")
			return TRUE
		var/drawn = min(oil, room)
		reagents.remove_reagent("fat_oil", drawn)
		V.reagents.add_reagent("fat_oil", drawn)
		to_chat(user, "<span class='notice'>You draw [round(drawn)] units of fat oil off into \the [V].</span>")
		update_icon()
		return TRUE
	return FALSE

/// Lights the firebox for user when there are logs in it and lard to render.
/obj/structure/reagent_dispensers/rendering_kettle/proc/light_fire(mob/user)
	if (on)
		return
	if (fuel < RENDER_KETTLE_FUEL_PER_TICK - 0.0001)
		to_chat(user, "<span class='warning'>There are no logs in the firebox under \the [src].</span>")
		return
	if (reagents.get_reagent_amount("lard") <= 0)
		to_chat(user, "<span class='warning'>There is no lard in \the [src] to render.</span>")
		return
	on = TRUE
	set_light(2)
	processing_objects |= src
	update_icon()
	visible_message("<span class='notice'>[user] lights the fire under \the [src]. The fat begins to melt and spit.</span>")

/// Puts the fire out and stops rendering.
/obj/structure/reagent_dispensers/rendering_kettle/proc/put_out()
	on = FALSE
	set_light(0)
	processing_objects -= src
	update_icon()

/obj/structure/reagent_dispensers/rendering_kettle/process()
	if (!on)
		return PROCESS_KILL
	var/lard = reagents.get_reagent_amount("lard")
	if (lard <= 0)
		put_out()
		visible_message("<span class='notice'>The last of the fat in \the [src] has rendered, and the fire dies down.</span>")
		return PROCESS_KILL
	if (fuel < RENDER_KETTLE_FUEL_PER_TICK - 0.0001)
		fuel = 0
		put_out()
		visible_message("<span class='warning'>The fire under \the [src] burns out.</span>")
		return PROCESS_KILL
	fuel = max(0, fuel - RENDER_KETTLE_FUEL_PER_TICK)
	var/rendered = min(lard, RENDER_KETTLE_LARD_PER_TICK)
	reagents.remove_reagent("lard", rendered)
	reagents.add_reagent("fat_oil", rendered / 2)

// The WORK page of the context display (code/modules/mfd/context_work.dm).
// The rendering kettle: lard boiling down to fat oil while the fire burns.
// Its click lights or rakes out the fire, so OPEN does nothing here.
/obj/structure/reagent_dispensers/rendering_kettle/mfd_job(mob/user)
	var/lard = reagents ? reagents.get_reagent_amount("lard") : 0
	var/oil = reagents ? reagents.get_reagent_amount("fat_oil") : 0
	var/blocked = ""
	if (lard <= 0)
		blocked = oil > 0 ? "All rendered: draw the oil off." : "Nothing in it to render."
	else if (!on)
		blocked = fuel > 0 ? "The fire is not lit." : "The firebox is empty."
	var/total = oil + lard / 2
	return list(
		"job" = "Rendering fat: [round(lard)] lard, [round(oil)] fat oil",
		"progress" = total > 0 ? clamp(oil / total, 0, 1) : -1,
		"left" = on && lard > 0 ? round(lard / RENDER_KETTLE_LARD_PER_TICK * 2) : -1, // a batch each two-second tick
		"blocked" = blocked,
		"menu" = FALSE)

#undef RENDER_KETTLE_LARD_PER_TICK
#undef RENDER_KETTLE_FUEL_PER_TICK
#undef RENDER_KETTLE_MAX_FUEL
