// Kept venomous snakes and poison frogs: renewable venom and frog poison.
//
// Snakes: catch a live venomous snake with a snake hook, then put it in a
// snake box. Feed the box raw meat or mice. Fed snakes make venom, which is
// milked into an open vessel (help intent), with some risk of a bite; gloves
// make that rarer. Two or more fed snakes of one kind sometimes breed.
// Hungry snakes die off. An empty hook takes a snake back out.
// Frogs: drag a live poison frog onto a terrarium and keep it watered by
// pouring water in. Watered frogs sweat poison that is wiped into an open
// vessel, and two or more breed. Frogs in a dry terrarium die off.
// An empty hand (help intent) lets a frog back out.
// Milking and wiping are preparing poison, so they are for Discord-verified
// accounts only, like every other poison (poison_prep_allowed()).

#define SNAKE_BOX_CAP 4
#define SNAKE_BOX_CYCLE (30 MINUTES)
#define SNAKE_BOX_FEED_CAP 12
#define SNAKE_HUNGRY_LOSS 6 // unfed cycles (3 hours) before one snake dies
#define SNAKE_BREED_CHANCE 15 // per fed cycle with two or more snakes
#define SNAKE_MILK_UNITS 5
#define SNAKE_BITE_CHANCE 20
#define SNAKE_BITE_CHANCE_GLOVED 5
#define SNAKE_HOOK_ESCAPE (2 MINUTES)
#define TERRARIUM_CAP 6
#define TERRARIUM_CYCLE (10 MINUTES)
#define TERRARIUM_WATER_CAP 60
#define TERRARIUM_POUR 20
#define TERRARIUM_DRY_LOSS 3 // dry cycles before one frog dies
#define TERRARIUM_BREED_CHANCE 8 // per watered cycle with two or more frogs
#define TERRARIUM_WIPE_UNITS 2 // poison one watered frog makes in a cycle

/// TRUE when a kept animal outdoors in winter should not breed.
/proc/venom_keeping_cold(atom/A)
	var/area/AR = get_area(A)
	return AR && AR.location == AREA_OUTSIDE && season == SEASON_WINTER

/////////////////////////////// Snake hook ///////////////////////////////

/obj/item/weapon/snake_hook
	name = "snake hook"
	desc = "A long pole with a blunt hook at the end, for lifting a venomous snake at arm's length. Hook a live snake, then lower it into a snake box."
	icon = 'icons/obj/venom_keeping.dmi'
	icon_state = "snake_hook"
	item_state = "stick"
	w_class = ITEM_SIZE_LARGE
	force = 3
	flammable = TRUE
	var/held_type = null // the snake on the hook
	var/tmp/escape_epoch = 0

/obj/item/weapon/snake_hook/persistence_runtime_var(key)
	return key == "escape_epoch" || ..()

/obj/item/weapon/snake_hook/after_load()
	..()
	if (held_type)
		schedule_escape()
	update_icon()

/obj/item/weapon/snake_hook/update_icon()
	if (!held_type)
		icon_state = "snake_hook"
	else if (ispath(held_type, /mob/living/simple_animal/hostile/poison/snake/cobra))
		icon_state = "snake_hook_cobra"
	else
		icon_state = "snake_hook_snake"

/obj/item/weapon/snake_hook/examine(mob/user)
	..()
	if (held_type)
		var/mob/M = held_type
		to_chat(user, SPAN_WARNING("\A [initial(M.name)] writhes on the hook. Put it in a snake box before it slips off."))

/obj/item/weapon/snake_hook/proc/schedule_escape()
	escape_epoch++
	addtimer(CALLBACK(src, PROC_REF(snake_escapes), escape_epoch), SNAKE_HOOK_ESCAPE)

/// The snake slips off the hook if it was not boxed in time.
/obj/item/weapon/snake_hook/proc/snake_escapes(epoch)
	if (QDELETED(src) || epoch != escape_epoch || !held_type)
		return FALSE
	var/turf/T = get_turf(src)
	if (!T)
		return FALSE
	var/mob/living/simple_animal/S = new held_type(T)
	held_type = null
	update_icon()
	T.visible_message(SPAN_WARNING("\The [S] slips off \the [src]!"))
	return TRUE

/// Lifts the live venomous snake S onto the hook for user. Returns TRUE when hooked.
/obj/item/weapon/snake_hook/proc/hook_snake(mob/living/simple_animal/hostile/poison/snake/S, mob/user)
	if (held_type)
		to_chat(user, SPAN_WARNING("There is already a snake on \the [src]."))
		return FALSE
	if (S.stat == DEAD)
		to_chat(user, SPAN_WARNING("\The [S] is dead. Milk its venom straight into a vessel instead."))
		return FALSE
	if (!S.venomous())
		to_chat(user, SPAN_WARNING("\The [S] is far too heavy for a hook, and has no venom anyway."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] slides \the [src] under \the [S]."), SPAN_NOTICE("You slide \the [src] under \the [S] and try to lift it."))
	if (!do_after(user, 30, S) || QDELETED(S) || S.stat == DEAD || held_type)
		return FALSE
	if (prob(30))
		to_chat(user, SPAN_WARNING("\The [S] slides off the hook."))
		return FALSE
	held_type = S.type
	qdel(S)
	update_icon()
	schedule_escape()
	to_chat(user, SPAN_NOTICE("You lift the snake on \the [src], well away from your body."))
	return TRUE

/// Snake attackby hook (poisons.dm): TRUE when the snake hook handled the click.
/mob/living/simple_animal/hostile/poison/snake/proc/snake_hook_click(obj/item/O, mob/user)
	if (!istype(O, /obj/item/weapon/snake_hook))
		return FALSE
	var/obj/item/weapon/snake_hook/H = O
	H.hook_snake(src, user)
	return TRUE

/////////////////////////////// Snake box ///////////////////////////////

/obj/structure/snake_box
	name = "snake box"
	desc = "A sturdy wooden box with a mesh lid for keeping venomous snakes. Lower snakes in with a snake hook, feed them raw meat or mice, and milk their venom into an open vessel."
	icon = 'icons/obj/venom_keeping.dmi'
	icon_state = "snake_box"
	anchored = FALSE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	flammable = TRUE
	var/snakes = 0
	var/snake_type = null
	var/feed = 0
	var/venom = 0
	var/hungry_cycles = 0
	var/tmp/cycle_epoch = 0

/obj/structure/snake_box/persistence_runtime_var(key)
	return key == "cycle_epoch" || ..()

/obj/structure/snake_box/New()
	..()
	schedule_cycle()
	update_icon()

/obj/structure/snake_box/after_load()
	..()
	schedule_cycle()
	update_icon()

/obj/structure/snake_box/proc/schedule_cycle()
	cycle_epoch++
	addtimer(CALLBACK(src, PROC_REF(snake_cycle), cycle_epoch), SNAKE_BOX_CYCLE)

/obj/structure/snake_box/update_icon()
	icon_state = snakes > 0 ? "snake_box_snakes" : "snake_box"

/// Name of the kind of snake kept here.
/obj/structure/snake_box/proc/kind_name()
	if (!snake_type)
		return "snake"
	var/mob/M = snake_type
	return initial(M.name)

/// One feeding cycle: fed snakes make venom and may breed, hungry ones die off.
/obj/structure/snake_box/proc/snake_cycle(epoch)
	if (QDELETED(src) || epoch != cycle_epoch)
		return FALSE
	if (snakes > 0)
		var/need = round((snakes + 1) / 2)
		if (feed >= need)
			feed -= need
			hungry_cycles = 0
			venom = min(snakes * SNAKE_MILK_UNITS, venom + snakes * SNAKE_MILK_UNITS)
			if (snakes >= 2 && snakes < SNAKE_BOX_CAP && !venom_keeping_cold(src) && prob(SNAKE_BREED_CHANCE))
				snakes++
				visible_message(SPAN_NOTICE("Young snakes have hatched in \the [src]."))
		else
			feed = 0
			hungry_cycles++
			if (hungry_cycles >= SNAKE_HUNGRY_LOSS)
				hungry_cycles = 0
				snakes--
				venom = min(venom, snakes * SNAKE_MILK_UNITS)
	if (snakes <= 0)
		snakes = 0
		snake_type = null
		venom = 0
		hungry_cycles = 0
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(snake_cycle), epoch), SNAKE_BOX_CYCLE)
	return TRUE

/obj/structure/snake_box/examine(mob/user)
	..()
	if (!snakes)
		to_chat(user, SPAN_NOTICE("It is empty. Lower a live venomous snake in with a snake hook."))
		return
	to_chat(user, SPAN_NOTICE("It holds [snakes] [kind_name()][snakes == 1 ? "" : "s"] (room for [SNAKE_BOX_CAP])."))
	if (feed <= 0)
		to_chat(user, SPAN_WARNING("The snakes are hungry. Feed them raw meat or mice."))
	if (venom >= SNAKE_MILK_UNITS)
		to_chat(user, SPAN_NOTICE("The snakes have venom to milk."))
	else
		to_chat(user, SPAN_NOTICE("The snakes have no venom to spare yet."))

/// Raw, unspoilt meat a snake will eat.
/proc/snake_feed_ok(obj/item/I)
	var/obj/item/weapon/reagent_containers/food/snacks/meat/M = I
	return istype(M) && !M.roasted && !M.rotten

/obj/structure/snake_box/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/snake_hook))
		var/obj/item/weapon/snake_hook/H = W
		if (H.held_type)
			box_snake(H, user)
		else
			take_snake(H, user)
		return TRUE
	if (snake_feed_ok(W))
		if (feed >= SNAKE_BOX_FEED_CAP)
			to_chat(user, SPAN_WARNING("There is already plenty of food in \the [src]."))
			return TRUE
		user.drop_from_inventory(W)
		qdel(W)
		feed = min(SNAKE_BOX_FEED_CAP, feed + 2)
		to_chat(user, SPAN_NOTICE("You drop the meat through the lid of \the [src]."))
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers) && W.is_open_container() && user.a_intent == I_HELP)
		milk(W, user)
		return TRUE
	return ..()

// Mice, dead or alive, dragged onto the box.
/obj/structure/snake_box/MouseDrop_T(atom/movable/O, mob/user)
	if (!istype(O, /mob/living/simple_animal/mouse) || !ishuman(user) || !user.Adjacent(src) || !user.Adjacent(O) || user.incapacitated())
		return ..()
	if (feed >= SNAKE_BOX_FEED_CAP)
		to_chat(user, SPAN_WARNING("There is already plenty of food in \the [src]."))
		return
	qdel(O)
	feed = min(SNAKE_BOX_FEED_CAP, feed + 2)
	to_chat(user, SPAN_NOTICE("You drop the mouse into \the [src]."))

/// Lowers the snake on hook H into the box. Returns TRUE when boxed.
/obj/structure/snake_box/proc/box_snake(obj/item/weapon/snake_hook/H, mob/user)
	if (snakes >= SNAKE_BOX_CAP)
		to_chat(user, SPAN_WARNING("\The [src] is full."))
		return FALSE
	if (snakes && snake_type != H.held_type)
		to_chat(user, SPAN_WARNING("Keep only one kind of snake in a box, or they fight."))
		return FALSE
	snake_type = H.held_type
	snakes++
	H.held_type = null
	H.escape_epoch++
	H.update_icon()
	update_icon()
	to_chat(user, SPAN_NOTICE("You lower the snake into \the [src] and close the lid."))
	return TRUE

/// Lifts a snake out of the box onto the empty hook H. Returns TRUE when taken.
/obj/structure/snake_box/proc/take_snake(obj/item/weapon/snake_hook/H, mob/user)
	if (!snakes)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return FALSE
	if (!do_after(user, 20, src) || !snakes || H.held_type)
		return FALSE
	H.held_type = snake_type
	snakes--
	venom = min(venom, snakes * SNAKE_MILK_UNITS)
	if (!snakes)
		snake_type = null
		venom = 0
	H.update_icon()
	H.schedule_escape()
	update_icon()
	to_chat(user, SPAN_NOTICE("You lift a snake out of \the [src] on \the [H]."))
	return TRUE

/// Milks venom into the open vessel V for user, who may be bitten. Returns TRUE when venom was drawn.
/obj/structure/snake_box/proc/milk(obj/item/weapon/reagent_containers/V, mob/user)
	if (!snakes)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return FALSE
	if (venom < SNAKE_MILK_UNITS)
		to_chat(user, SPAN_WARNING("The snakes have no venom to spare yet. Fed snakes make more."))
		return FALSE
	if (!poison_prep_allowed(user))
		return FALSE
	if (V.reagents.get_free_space() < SNAKE_MILK_UNITS)
		to_chat(user, SPAN_WARNING("\The [V] is too full."))
		return FALSE
	user.visible_message(SPAN_NOTICE("[user] reaches into \the [src] and takes a snake behind the head."), SPAN_NOTICE("You take a snake behind the head and press its fangs to the rim of \the [V]."))
	if (!do_after(user, 40, src) || venom < SNAKE_MILK_UNITS || QDELETED(V) || V.reagents.get_free_space() < SNAKE_MILK_UNITS)
		return FALSE
	var/mob/living/human/H = user
	var/bite = SNAKE_BITE_CHANCE
	if (istype(H) && H.gloves)
		bite = SNAKE_BITE_CHANCE_GLOVED
	if (prob(bite))
		to_chat(user, SPAN_DANGER("The snake twists free and sinks its fangs into your hand!"))
		user.visible_message(SPAN_WARNING("A snake bites [user]'s hand!"), null)
		if (istype(H) && H.bloodstr)
			H.bloodstr.add_reagent("snake_venom", 3)
		return FALSE
	venom -= SNAKE_MILK_UNITS
	V.reagents.add_reagent("snake_venom", SNAKE_MILK_UNITS)
	V.note_food_toxin("snake venom")
	to_chat(user, SPAN_NOTICE("A few drops of pale venom run into \the [V]."))
	poison_prep_log(user, "[SNAKE_MILK_UNITS] units of snake venom from a kept snake", V)
	return TRUE

/////////////////////////////// Terrarium ///////////////////////////////

/obj/structure/frog_terrarium
	name = "terrarium"
	desc = "A small glass tank with soil, moss and a water dish for keeping poison frogs. Drag live poison frogs onto it, keep it watered, and wipe the frogs' poison into an open vessel."
	icon = 'icons/obj/venom_keeping.dmi'
	icon_state = "terrarium"
	anchored = FALSE
	density = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE
	var/frogs = 0
	var/water = 0
	var/poison = 0
	var/dry_cycles = 0
	var/tmp/cycle_epoch = 0

/obj/structure/frog_terrarium/persistence_runtime_var(key)
	return key == "cycle_epoch" || ..()

/obj/structure/frog_terrarium/New()
	..()
	schedule_cycle()
	update_icon()

/obj/structure/frog_terrarium/after_load()
	..()
	schedule_cycle()
	update_icon()

/obj/structure/frog_terrarium/proc/schedule_cycle()
	cycle_epoch++
	addtimer(CALLBACK(src, PROC_REF(frog_cycle), cycle_epoch), TERRARIUM_CYCLE)

/obj/structure/frog_terrarium/update_icon()
	if (frogs > 0)
		icon_state = "terrarium_frogs"
	else if (water > 0)
		icon_state = "terrarium_wet"
	else
		icon_state = "terrarium"

/// One cycle: watered frogs make poison and may breed, dry ones die off.
/obj/structure/frog_terrarium/proc/frog_cycle(epoch)
	if (QDELETED(src) || epoch != cycle_epoch)
		return FALSE
	if (frogs > 0)
		if (water > 0)
			water = max(0, water - 2)
			dry_cycles = 0
			poison = min(frogs * TERRARIUM_WIPE_UNITS, poison + frogs * TERRARIUM_WIPE_UNITS)
			if (frogs >= 2 && frogs < TERRARIUM_CAP && !venom_keeping_cold(src) && prob(TERRARIUM_BREED_CHANCE))
				frogs++
				visible_message(SPAN_NOTICE("A tiny new frog clambers over the moss in \the [src]."))
		else
			dry_cycles++
			if (dry_cycles >= TERRARIUM_DRY_LOSS)
				dry_cycles = 0
				frogs--
				poison = min(poison, frogs * TERRARIUM_WIPE_UNITS)
	if (frogs <= 0)
		frogs = 0
		poison = 0
		dry_cycles = 0
	update_icon()
	addtimer(CALLBACK(src, PROC_REF(frog_cycle), epoch), TERRARIUM_CYCLE)
	return TRUE

/obj/structure/frog_terrarium/examine(mob/user)
	..()
	if (water <= 0)
		to_chat(user, SPAN_WARNING("It is dry. Pour some water in."))
	if (!frogs)
		to_chat(user, SPAN_NOTICE("It is empty. Drag a live poison frog onto it; two or more will breed."))
		return
	to_chat(user, SPAN_NOTICE("It holds [frogs] poison frog[frogs == 1 ? "" : "s"] (room for [TERRARIUM_CAP])."))
	if (poison >= TERRARIUM_WIPE_UNITS)
		to_chat(user, SPAN_NOTICE("The frogs' skins are slick with poison."))

/obj/structure/frog_terrarium/attackby(obj/item/W, mob/user)
	if (!istype(W, /obj/item/weapon/reagent_containers) || !W.reagents || !W.is_open_container())
		return ..()
	if (W.reagents.has_reagent("water") && (user.a_intent != I_HELP || !frogs || poison < TERRARIUM_WIPE_UNITS))
		pour_water(W, user)
		return TRUE
	if (user.a_intent == I_HELP)
		wipe(W, user)
		return TRUE
	return ..()

/// Pours water from container C into the terrarium for user.
/obj/structure/frog_terrarium/proc/pour_water(obj/item/weapon/reagent_containers/C, mob/user)
	if (water >= TERRARIUM_WATER_CAP)
		to_chat(user, SPAN_NOTICE("\The [src] is already well watered."))
		return FALSE
	var/amount = min(TERRARIUM_POUR, TERRARIUM_WATER_CAP - water, C.reagents.get_reagent_amount("water"))
	if (amount <= 0)
		return FALSE
	C.reagents.remove_reagent("water", amount)
	water += amount
	update_icon()
	to_chat(user, SPAN_NOTICE("You pour water into \the [src]. The moss darkens."))
	return TRUE

/// Wipes the frogs' poison into the open vessel V for user. Returns TRUE when poison was drawn.
/obj/structure/frog_terrarium/proc/wipe(obj/item/weapon/reagent_containers/V, mob/user)
	if (!frogs)
		to_chat(user, SPAN_WARNING("\The [src] has no frogs."))
		return FALSE
	if (poison < TERRARIUM_WIPE_UNITS)
		to_chat(user, SPAN_WARNING("The frogs' skins are dry. Watered frogs sweat more poison."))
		return FALSE
	if (!poison_prep_allowed(user))
		return FALSE
	if (V.reagents.get_free_space() < TERRARIUM_WIPE_UNITS)
		to_chat(user, SPAN_WARNING("\The [V] is too full."))
		return FALSE
	if (!do_after(user, 30, src) || poison < TERRARIUM_WIPE_UNITS || QDELETED(V))
		return FALSE
	var/amount = min(poison, V.reagents.get_free_space())
	amount -= amount % TERRARIUM_WIPE_UNITS
	if (amount <= 0)
		return FALSE
	poison -= amount
	V.reagents.add_reagent("batrachotoxin", amount)
	V.note_food_toxin("poison frog skin")
	to_chat(user, SPAN_NOTICE("You wipe the frogs' slick skins over the rim of \the [V]."))
	poison_prep_log(user, "[amount] units of frog poison from kept frogs", V)
	return TRUE

// Live poison frogs dragged onto the terrarium.
/obj/structure/frog_terrarium/MouseDrop_T(atom/movable/O, mob/user)
	if (!istype(O, /mob/living/simple_animal/frog/poisonous) || !ishuman(user) || !user.Adjacent(src) || !user.Adjacent(O) || user.incapacitated())
		return ..()
	var/mob/living/simple_animal/frog/poisonous/F = O
	if (F.stat == DEAD)
		to_chat(user, SPAN_WARNING("\The [F] is dead."))
		return
	if (frogs >= TERRARIUM_CAP)
		to_chat(user, SPAN_WARNING("\The [src] is full."))
		return
	if (!do_after(user, 20, F) || QDELETED(F) || F.stat == DEAD || frogs >= TERRARIUM_CAP)
		return
	qdel(F)
	frogs++
	update_icon()
	to_chat(user, SPAN_NOTICE("You scoop the frog into \the [src]."))

// An empty hand lets a frog back out.
/obj/structure/frog_terrarium/attack_hand(mob/user)
	if (!frogs || user.a_intent != I_HELP || !ishuman(user))
		return ..()
	if (!do_after(user, 20, src) || !frogs)
		return
	frogs--
	poison = min(poison, frogs * TERRARIUM_WIPE_UNITS)
	new /mob/living/simple_animal/frog/poisonous(get_turf(user))
	update_icon()
	to_chat(user, SPAN_NOTICE("You lift a frog out of \the [src] and let it go."))

#undef SNAKE_BOX_CAP
#undef SNAKE_BOX_CYCLE
#undef SNAKE_BOX_FEED_CAP
#undef SNAKE_HUNGRY_LOSS
#undef SNAKE_BREED_CHANCE
#undef SNAKE_MILK_UNITS
#undef SNAKE_BITE_CHANCE
#undef SNAKE_BITE_CHANCE_GLOVED
#undef SNAKE_HOOK_ESCAPE
#undef TERRARIUM_CAP
#undef TERRARIUM_CYCLE
#undef TERRARIUM_WATER_CAP
#undef TERRARIUM_POUR
#undef TERRARIUM_DRY_LOSS
#undef TERRARIUM_BREED_CHANCE
#undef TERRARIUM_WIPE_UNITS
