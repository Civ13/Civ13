// Filled charges. Every device here is an empty casing that a player fills from
// a container holding an explosive filler (explosives_chemistry.dm). The blast
// is the filler's blast_strength times the units packed in, capped per casing.
// An incendiary filler bursts into fire instead of a blast. Reactions are never
// research-gated; only the casings are, through their crafting recipes.

/// Returns the id of the strongest explosive filler in R with at least min_strength, or the incendiary one when allow_fire is set.
/proc/strongest_filler(datum/reagents/R, min_strength = 0, allow_fire = FALSE)
	if (!R)
		return null
	var/best_id = null
	var/best = -1
	for (var/datum/reagent/RG in R.reagent_list)
		if (RG.volume <= 0)
			continue
		if (RG.blast_strength > 0 && RG.blast_strength >= min_strength && RG.blast_strength > best)
			best = RG.blast_strength
			best_id = RG.id
		else if (allow_fire && RG.incendiary && best < 0)
			best_id = RG.id
	return best_id

/// Returns the blast_strength of reagent id, or 0.
/proc/filler_strength(id)
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? R.blast_strength : 0

/// Returns TRUE when reagent id is an incendiary filler.
/proc/filler_is_incendiary(id)
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? R.incendiary : FALSE

/// Blows up turf T with power units of explosive, the same scale as a reagent explosion.
/proc/charge_blast(turf/T, power)
	if (!T || power <= 0)
		return
	var/datum/effect/effect/system/reagents_explosion/e = new()
	e.set_up(max(1, round(power)), T, FALSE, FALSE)
	e.start()

/// Sets the turfs within radius of T on fire. Returns how many caught.
/proc/charge_fire(turf/T, radius)
	if (!T)
		return 0
	var/burned = 0
	for (var/turf/F in range(radius, T))
		if (greek_fire_ignite(F))
			burned++
	return burned

/obj/item/weapon/grenade/charge
	name = "charge casing"
	desc = "An empty casing for an explosive filler."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "bomb"
	w_class = ITEM_SIZE_SMALL
	throw_range = 5
	det_time = 50
	explosion_sound = 'sound/weapons/Explosives/Dynamite.ogg'
	/// Units of filler the casing holds.
	var/capacity = 10
	/// Weakest filler the casing takes.
	var/min_strength = 0
	/// Highest blast power the casing can give, whatever goes in.
	var/blast_cap = 12
	/// Takes incendiary fillers as well as explosives.
	var/takes_fire = FALSE
	/// Is set against a wall, door or gate rather than thrown.
	var/plantable = FALSE
	/// Turns the blast into the planted target.
	var/shaped = FALSE
	/// Clears obstacles along this many tiles in its facing.
	var/line_length = 0
	var/filler_id = null
	var/filler_units = 0
	/// Has its wick. Some casings come with one.
	var/wicked = FALSE
	var/needs_wick = TRUE
	/// Icon state while the wick burns.
	var/lit_state = null
	var/tmp/atom/planted_on = null

/obj/item/weapon/grenade/charge/persistence_runtime_var(key)
	return key == "planted_on" || ..()

/obj/item/weapon/grenade/charge/examine(mob/user)
	. = ..()
	if (!filler_id)
		to_chat(user, "It is empty. It holds [capacity] units of filler.")
		return
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[filler_id] : null
	to_chat(user, "It is packed with [round(filler_units)] of [capacity] units of [R ? lowertext(R.name) : filler_id].")
	if (needs_wick && !wicked)
		to_chat(user, "It has no wick yet. Add a length of rope.")
	if (anchored)
		to_chat(user, "It is set in place.")

/obj/item/weapon/grenade/charge/attack_self(mob/user)
	// Lit with a flame, never by hand.
	return

/obj/item/weapon/grenade/charge/attackby(obj/item/W, mob/user)
	if (active)
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		fill_from(W, user)
		return TRUE
	if (needs_wick && !wicked && istype(W, /obj/item/stack/material/rope))
		var/obj/item/stack/material/rope/R = W
		if (!R.use(1))
			return TRUE
		wicked = TRUE
		to_chat(user, SPAN_NOTICE("You set a wick in \the [src]."))
		return TRUE
	if (isflamesource(W))
		light(user)
		return TRUE
	return ..()

/// Packs filler from container RC into the casing. Returns the units added.
/obj/item/weapon/grenade/charge/proc/fill_from(obj/item/weapon/reagent_containers/RC, mob/user)
	var/id = filler_id
	if (!id)
		id = strongest_filler(RC.reagents, min_strength, takes_fire)
	if (!id)
		to_chat(user, SPAN_WARNING("Nothing in \the [RC] will go off in \the [src]."))
		return 0
	var/amount = min(RC.reagents.get_reagent_amount(id), capacity - filler_units)
	if (amount <= 0)
		to_chat(user, SPAN_WARNING(filler_units >= capacity ? "\The [src] is full." : "\The [src] already holds another filler."))
		return 0
	RC.reagents.remove_reagent(id, amount)
	filler_id = id
	filler_units += amount
	to_chat(user, SPAN_NOTICE("You pack [round(amount)] units into \the [src]."))
	return amount

/// Lights the wick, logging who did it.
/obj/item/weapon/grenade/charge/proc/light(mob/user)
	if (!filler_id || filler_units <= 0)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return FALSE
	if (needs_wick && !wicked)
		to_chat(user, SPAN_WARNING("\The [src] has no wick."))
		return FALSE
	if (user)
		user.visible_message(SPAN_DANGER("[user] lights \the [src]!"), SPAN_DANGER("You light \the [src]! [det_time/10] seconds!"))
	activate(user)
	icon_state = lit_state ? lit_state : initial(icon_state)
	if (user && !plantable && ishuman(user))
		var/mob/living/human/H = user
		if (!H.in_throw_mode)
			H.throw_mode_on()
	return TRUE

/obj/item/weapon/grenade/charge/afterattack(atom/target, mob/user, proximity)
	if (!plantable || !proximity || anchored || target == src)
		return ..()
	if (!istype(target, /turf/wall) && !istype(target, /obj/structure) && !istype(target, /obj/covers))
		return ..()
	if (!filler_id)
		to_chat(user, SPAN_WARNING("Fill \the [src] first."))
		return TRUE
	var/turf/here = get_turf(user)
	if (!here)
		return TRUE
	to_chat(user, SPAN_NOTICE("You set \the [src] against \the [target]..."))
	if (!do_after(user, 30, target) || !in_range(user, target))
		return TRUE
	user.drop_from_inventory(src)
	forceMove(here)
	dir = get_dir(here, get_turf(target))
	anchored = TRUE
	planted_on = target
	user.visible_message(SPAN_WARNING("[user] sets \the [src] against \the [target]."))
	log_game("[key_name(user)] set [name] ([filler_id] x[filler_units]) against [target] at ([x],[y],[z])")
	return TRUE

/obj/item/weapon/grenade/charge/attack_hand(mob/user)
	if (anchored && !active)
		anchored = FALSE
		planted_on = null
		to_chat(user, SPAN_NOTICE("You pull \the [src] free."))
	else if (anchored)
		return
	return ..()

/// Returns the blast power this charge gives.
/obj/item/weapon/grenade/charge/proc/blast_power()
	return min(blast_cap, filler_units * filler_strength(filler_id))

/obj/item/weapon/grenade/charge/prime()
	set waitfor = 0
	var/turf/T = get_turf(src)
	if (!T || !filler_id)
		qdel(src)
		return
	if (ismob(loc))
		var/mob/M = loc
		M.drop_from_inventory(src)
	if (filler_is_incendiary(filler_id))
		visible_message(SPAN_DANGER("\The [src] bursts into flame!"))
		charge_fire(T, filler_units >= capacity ? 2 : 1)
		qdel(src)
		return
	var/power = blast_power()
	if (shaped && planted_on && !QDELETED(planted_on) && get_dist(T, planted_on) <= 1)
		planted_on.ex_act(1.0)
		power = min(power, 6)
	if (line_length > 0)
		var/turf/step = T
		for (var/i in 1 to line_length)
			step = get_step(step, dir)
			if (!step)
				break
			for (var/obj/O in step)
				if (O.anchored)
					O.ex_act(2.0)
	if (explosion_sound)
		playsound(T, explosion_sound, 100, TRUE)
	charge_blast(T, power)
	qdel(src)

/obj/item/weapon/grenade/charge/thunderclap
	name = "thunderclap bomb"
	desc = "A fired clay pot to be packed with powder and given a wick. Light it and throw it."
	icon_state = "bomb"
	lit_state = "bomb_active"
	capacity = 10
	blast_cap = 12
	takes_fire = TRUE

/obj/item/weapon/grenade/charge/grenado
	name = "grenado"
	desc = "A hollow iron ball to be packed with powder and given a wick. Light it and throw it."
	icon_state = "grenade_old"
	lit_state = "grenade_old_active"
	capacity = 15
	blast_cap = 20
	num_fragments = 20

/obj/item/weapon/grenade/charge/grenado/prime()
	var/turf/T = get_turf(src)
	if (T && filler_id && !filler_is_incendiary(filler_id) && !ismob(loc))
		fragment_burst(T, fragment_type, num_fragments, fragment_damage, damage_step, spread_range, name, TRUE, storey_of(src))
	..()

/obj/item/weapon/grenade/charge/petard
	name = "petard"
	desc = "A heavy iron bell to be packed with powder and set against a gate or door."
	icon_state = "russian_charge"
	lit_state = "russian_charge_placed"
	w_class = ITEM_SIZE_LARGE
	capacity = 30
	blast_cap = 30
	plantable = TRUE
	shaped = TRUE
	throw_range = 1

/obj/item/weapon/grenade/charge/satchel
	name = "satchel charge"
	desc = "A canvas satchel to be packed with explosive and set against a wall or bunker."
	icon_state = "russian_charge"
	lit_state = "russian_charge_placed"
	w_class = ITEM_SIZE_NORMAL
	capacity = 40
	min_strength = 2
	blast_cap = 48
	plantable = TRUE
	throw_range = 3

/obj/item/weapon/grenade/charge/bangalore
	name = "bangalore torpedo"
	desc = "A long pipe to be packed with explosive and pushed under wire. It clears a lane four tiles long."
	icon_state = "damaged_pipe"
	lit_state = "boobytrap_armed"
	w_class = ITEM_SIZE_LARGE
	capacity = 30
	min_strength = 2
	blast_cap = 24
	plantable = TRUE
	line_length = 4
	throw_range = 1

/obj/item/weapon/grenade/charge/shaped
	name = "shaped charge"
	desc = "A cone-lined charge to be packed with high explosive. Set against a wall, it punches through it."
	icon_state = "mon50"
	lit_state = "mon50_armed"
	w_class = ITEM_SIZE_NORMAL
	capacity = 20
	min_strength = 3
	blast_cap = 40
	plantable = TRUE
	shaped = TRUE
	throw_range = 1

// ---- C4 -------------------------------------------------------------------

/obj/item/weapon/c4_wrapper
	name = "empty C4 wrapper"
	desc = "A plastic sleeve with a timer pocket. Pack it with plastic explosive to make a C4 charge."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "plastic-explosive0"
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/c4_wrapper/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!W.reagents.has_reagent("plastic_explosive", C4_FILL_UNITS))
			to_chat(user, SPAN_WARNING("You need [C4_FILL_UNITS] units of plastic explosive to fill \the [src]."))
			return TRUE
		W.reagents.remove_reagent("plastic_explosive", C4_FILL_UNITS)
		var/obj/item/weapon/plastique/c4/C = new(get_turf(src))
		to_chat(user, SPAN_NOTICE("You pack \the [src] into a C4 charge."))
		log_game("[key_name(user)] made [C] at ([x],[y],[z])")
		var/held = (loc == user)
		qdel(src)
		if (held)
			user.put_in_hands(C)
		return TRUE
	return ..()
