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

/// TRUE when user may set off a large charge or a remote initiator. On persistent
/// worlds that needs a Discord-verified account; warns the user otherwise.
/proc/explosive_use_allowed(mob/user, atom/what)
	if (!user || !user.client || !map || !map.persistence)
		return TRUE
	if (account_verified(user.ckey))
		return TRUE
	to_chat(user, SPAN_WARNING("Only Discord-verified accounts can use [what ? "\the [what]" : "large charges"] here. Use the Verify Discord verb to link your account."))
	return FALSE

/// Returns the blast_strength of reagent id, or 0.
/proc/filler_strength(id)
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? R.blast_strength : 0

/// Returns TRUE when reagent id only goes off from a blasting cap.
/proc/filler_needs_cap(id)
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? R.needs_cap : FALSE

/// Sets off shock-sensitive fillers of SHOCK_BURST_UNITS or more in R. Returns TRUE if one went off.
/proc/shock_burst(datum/reagents/R)
	if (!R)
		return FALSE
	for (var/datum/reagent/RG in R.reagent_list)
		if (RG.shock_sensitive && RG.volume >= SHOCK_BURST_UNITS)
			filler_flash(R, RG.id)
			return TRUE
	return FALSE

// A thrown container of nitroglycerin or cap compound goes off when it lands.
/obj/item/weapon/reagent_containers/throw_impact(atom/hit_atom, speed)
	..()
	if (!QDELETED(src) && reagents)
		shock_burst(reagents)

/// Returns TRUE when reagent id is an incendiary filler.
/proc/filler_is_incendiary(id)
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? R.incendiary : FALSE

/// Blows up turf T with power units of explosive, on the same scale as a reagent explosion
/// (effect_system.dm) but without its "solution" chat line, and always with something to see:
/// a blast too small for explosion() to draw still gets its fireball, and every blast leaves smoke.
/proc/charge_blast(turf/T, power)
	if (!T || power <= 0)
		return
	var/amount = max(1, round(power))
	if (amount <= 2)
		var/datum/effect/effect/system/spark_spread/s = PoolOrNew(/datum/effect/effect/system/spark_spread)
		s.set_up(2, TRUE, T)
		s.start()
		for (var/mob/M in viewers(1, T))
			if (prob(50 * amount))
				to_chat(M, SPAN_WARNING("The explosion knocks you down."))
				M.Weaken(rand(1, 5))
		return
	var/devst = -1
	var/heavy = -1
	var/light = -1
	if (round(amount / 12) > 0)
		devst += amount / 12
	if (round(amount / 6) > 0)
		heavy += amount / 6
	if (round(amount / 3) > 0)
		light += amount / 3
	heavy = round(min(heavy, BOMBCAP_HEAVY_RADIUS))
	explosion(T, round(min(devst, BOMBCAP_DVSTN_RADIUS)), heavy, round(min(light, BOMBCAP_LIGHT_RADIUS)), -1)
	if (heavy <= 0) // explosion() draws its fireball only for a heavy range
		var/datum/effect/system/explosion/shown = new()
		shown.set_up(T)
		shown.start()
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(charge_smoke), T), 5)

/// A couple of puffs of smoke where a charge went off.
/proc/charge_smoke(turf/T)
	if (!T)
		return
	var/datum/effect/effect/system/smoke_spread/smoke = new()
	smoke.set_up(CHARGE_SMOKE_PUFFS, 0, T, null)
	smoke.start()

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
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "thunderclap"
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
	/// Carried sprite state while the wick burns, for casings with their own carried art.
	var/lit_item_state = null
	/// Has a blasting cap. High explosives only go off from one.
	var/capped = FALSE
	/// Has a clockwork time fuse.
	var/time_fused = FALSE
	/// Wetted powder will not light until this world.time.
	var/tmp/damp_until = 0
	var/tmp/atom/planted_on = null

/// Switches the casing to its burning-wick sprites, on the ground and in the hand.
/obj/item/weapon/grenade/charge/proc/show_lit()
	icon_state = lit_state ? lit_state : initial(icon_state)
	if (lit_item_state)
		item_state = lit_item_state
		update_held_icon()

// A charge saved with its wick burning comes back unlit (grenade.dm), so it must not look lit in the hand.
/obj/item/weapon/grenade/charge/after_load()
	..()
	if (lit_item_state && item_state == lit_item_state)
		item_state = initial(item_state)
		update_held_icon()

/obj/item/weapon/grenade/charge/persistence_runtime_var(key)
	return key == "planted_on" || key == "damp_until" || ..()

// A charge packed with a shock-sensitive filler goes off when it lands.
/obj/item/weapon/grenade/charge/throw_impact(atom/hit_atom, speed)
	..()
	if (QDELETED(src) || active || !filler_id || filler_units < SHOCK_BURST_UNITS)
		return
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[filler_id] : null
	if (R && R.shock_sensitive)
		active = TRUE
		visible_message(SPAN_DANGER("\The [src] goes off as it lands!"))
		prime()

/obj/item/weapon/grenade/charge/examine(mob/user)
	. = ..()
	if (!filler_id)
		to_chat(user, "It is empty. It holds [capacity] units of filler.")
		return
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[filler_id] : null
	to_chat(user, "It is packed with [round(filler_units)] of [capacity] units of [R ? lowertext(R.name) : filler_id].")
	if (needs_wick && !wicked && !time_fused)
		to_chat(user, "It has no wick yet. Add a length of rope.")
	if (capped)
		to_chat(user, "A blasting cap is pressed into it.")
	else if (filler_needs_cap(filler_id))
		to_chat(user, "This filler only goes off from a blasting cap.")
	if (time_fused)
		to_chat(user, "A time fuse is fitted. Use it in hand to set it.")
	if (world.time < damp_until)
		to_chat(user, "It is damp.")
	if (anchored)
		to_chat(user, "It is set in place.")

/obj/item/weapon/grenade/charge/attack_self(mob/user)
	// Lit with a flame. Only a time fuse is set by hand.
	if (!time_fused || active)
		return
	if (!filler_id || filler_units <= 0)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return
	if (!explosive_use_allowed(user, src))
		return
	var/seconds = WWinput(user, "Set the time fuse in seconds.", "Time fuse", 30, "num")
	if (QDELETED(src) || !isnum(seconds) || !user || user.get_active_hand() != src || active || !time_fused || !filler_id || filler_units <= 0)
		return
	det_time = Clamp(round(seconds), 5, 300) * 10
	to_chat(user, SPAN_DANGER("You set the time fuse for [det_time/10] seconds."))
	activate(user)
	show_lit()

/obj/item/weapon/grenade/charge/attackby(obj/item/W, mob/user)
	if (active)
		return TRUE
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("\The [W] is closed."))
			return TRUE
		if (W.reagents.has_reagent("water") && !strongest_filler(W.reagents, 0, takes_fire))
			W.reagents.remove_reagent("water", min(5, W.reagents.get_reagent_amount("water")))
			damp_until = world.time + CHARGE_DAMP_TIME
			to_chat(user, SPAN_NOTICE("You soak \the [src]. It needs a few minutes to dry before it lights."))
			return TRUE
		fill_from(W, user)
		return TRUE
	if (istype(W, /obj/item/weapon/blasting_cap))
		var/obj/item/weapon/blasting_cap/C = W
		if (capped)
			to_chat(user, SPAN_WARNING("\The [src] already has a blasting cap."))
		else if (!C.filled)
			to_chat(user, SPAN_WARNING("Fill \the [C] with cap compound first."))
		else
			capped = TRUE
			qdel(C)
			to_chat(user, SPAN_NOTICE("You press the blasting cap into \the [src]."))
		return TRUE
	if (istype(W, /obj/item/weapon/time_fuse))
		if (time_fused)
			to_chat(user, SPAN_WARNING("\The [src] already has a time fuse."))
		else
			time_fused = TRUE
			qdel(W)
			to_chat(user, SPAN_NOTICE("You fit the time fuse to \the [src]."))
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
	if (is_large() && !explosive_use_allowed(user, src))
		return FALSE
	if (!filler_id || filler_units <= 0)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return FALSE
	if (needs_wick && !wicked)
		to_chat(user, SPAN_WARNING("\The [src] has no wick."))
		return FALSE
	if (world.time < damp_until)
		to_chat(user, SPAN_WARNING("\The [src] is too damp to light."))
		return FALSE
	if (user)
		user.visible_message(SPAN_DANGER("[user] lights \the [src]!"), SPAN_DANGER("You light \the [src]! [det_time/10] seconds!"))
	activate(user)
	show_lit()
	if (user && !plantable && ishuman(user))
		var/mob/living/human/H = user
		if (!H.in_throw_mode)
			H.throw_mode_on()
	return TRUE

// Setting a charge against a wall is not a blow: it skips the wall's own
// attackby, which would report the wall as hit with the charge. Structures
// keep the usual order, so a charge can still go on a table or in a store.
/obj/item/weapon/grenade/charge/resolve_attackby(atom/A, mob/user, icon_x, icon_y)
	if (plantable && !anchored && user && (istype(A, /turf/wall) || istype(A, /obj/covers)) && user.Adjacent(A))
		afterattack(A, user, TRUE)
		return TRUE
	return ..()

/obj/item/weapon/grenade/charge/afterattack(atom/target, mob/user, proximity)
	if (!plantable || !proximity || anchored || target == src)
		return ..()
	if (!istype(target, /turf/wall) && !istype(target, /obj/structure) && !istype(target, /obj/covers))
		return ..()
	if (!filler_id)
		to_chat(user, SPAN_WARNING("Fill \the [src] first."))
		return TRUE
	if (!explosive_use_allowed(user, src))
		return TRUE
	var/turf/here = get_turf(user)
	if (!here)
		return TRUE
	to_chat(user, SPAN_NOTICE("You set \the [src] against \the [target]..."))
	if (!do_after(user, 30, target) || QDELETED(src) || QDELETED(target) || !user || anchored || src.loc != user || !in_range(user, target))
		return TRUE
	here = get_turf(user)
	if (!here)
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

/// TRUE when the casing is bigger than a hand grenade.
/obj/item/weapon/grenade/charge/proc/is_large()
	return capacity > CHARGE_GRENADE_UNITS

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
	if (filler_needs_cap(filler_id) && !capped)
		visible_message(SPAN_WARNING("\The [src] fizzles. The filler needs a blasting cap to go off."))
		active = FALSE
		icon_state = initial(icon_state)
		item_state = initial(item_state)
		update_held_icon()
		wicked = FALSE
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
			for (var/obj/O in storey_contents(step, src))
				if (O.anchored)
					O.ex_act(2.0)
	if (explosion_sound)
		playsound(T, explosion_sound, 100, TRUE)
	charge_blast(T, power)
	// The blast is queued, so the spent casing stays in sight until the fireball covers it.
	filler_id = null
	filler_units = 0
	anchored = TRUE
	mouse_opacity = FALSE
	// Under the fireball, which draws on the object layer.
	layer = OBJ_LAYER - 0.01
	QDEL_IN(src, CHARGE_CASING_LINGER)

/// Fires the charge from a blasting machine or radio detonator. Returns TRUE if it went off.
/obj/item/weapon/grenade/charge/proc/remote_fire(mob/user)
	if (!capped || !filler_id || active)
		return FALSE
	active = TRUE
	if (user)
		SET_LAZY(firer, user)
	prime(user)
	return TRUE

// Only a blast right on it sets off a packed charge, as with grenades
// (grenade.dm): weaker shocks from farther off used to chain whole stockpiles.
/obj/item/weapon/grenade/charge/ex_act(severity)
	if (!filler_id || filler_units <= 0 || active || QDELETED(src))
		return ..()
	if (severity > 1)
		return ..()
	active = TRUE
	addtimer(CALLBACK(src, PROC_REF(prime)), rand(1, 4))

/obj/item/weapon/grenade/charge/thunderclap
	name = "thunderclap bomb"
	desc = "A fired clay pot to be packed with powder and given a wick. Light it and throw it."
	icon_state = "thunderclap"
	lit_state = "thunderclap_lit"
	// Carried art: tests/sprites/create_chemistry_held.py.
	item_state = "thunderclap"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
	lit_item_state = "thunderclap_lit"
	capacity = 10
	blast_cap = 12
	takes_fire = TRUE

/obj/item/weapon/grenade/charge/grenado
	name = "grenado"
	desc = "A hollow iron ball to be packed with powder and given a wick. Light it and throw it."
	icon_state = "grenado"
	lit_state = "grenado_lit"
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
	icon_state = "petard"
	lit_state = "petard_placed"
	w_class = ITEM_SIZE_LARGE
	capacity = 30
	blast_cap = 30
	plantable = TRUE
	shaped = TRUE
	throw_range = 1

/obj/item/weapon/grenade/charge/satchel
	name = "satchel charge"
	desc = "A canvas satchel to be packed with explosive and set against a wall or bunker."
	icon_state = "satchel"
	lit_state = "satchel_lit"
	w_class = ITEM_SIZE_NORMAL
	capacity = 40
	min_strength = 2
	blast_cap = 48
	plantable = TRUE
	throw_range = 3

/obj/item/weapon/grenade/charge/bangalore
	name = "bangalore torpedo"
	desc = "A long pipe to be packed with explosive and pushed under wire. It clears a lane four tiles long."
	icon_state = "bangalore"
	lit_state = "bangalore_lit"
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
	icon_state = "shaped_charge"
	lit_state = "shaped_charge_lit"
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
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "c4_wrapper"
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/c4_wrapper/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("\The [W] is closed."))
			return TRUE
		if (!explosive_use_allowed(user, src))
			return TRUE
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

// ---- initiators -----------------------------------------------------------

/obj/item/weapon/blasting_cap
	name = "blasting cap"
	desc = "A small copper tube for cap compound. Pressed into a charge, it sets off high explosives that a wick alone cannot."
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "blasting_cap"
	// Carried art: tests/sprites/create_chemistry_held.py.
	item_state = "blasting_cap"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
	w_class = ITEM_SIZE_TINY
	var/filled = FALSE

/obj/item/weapon/blasting_cap/after_load()
	..()
	if (filled)
		icon_state = "blasting_cap_filled"
		item_state = "blasting_cap_filled"

/obj/item/weapon/blasting_cap/examine(mob/user)
	. = ..()
	to_chat(user, filled ? "It is filled with cap compound." : "It is empty.")

/obj/item/weapon/blasting_cap/attackby(obj/item/W, mob/user)
	if (!filled && istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("\The [W] is closed."))
			return TRUE
		if (!W.reagents.has_reagent("fulminate", BLASTING_CAP_UNITS))
			to_chat(user, SPAN_WARNING("You need [BLASTING_CAP_UNITS] units of cap compound."))
			return TRUE
		W.reagents.remove_reagent("fulminate", BLASTING_CAP_UNITS)
		filled = TRUE
		icon_state = "blasting_cap_filled"
		item_state = "blasting_cap_filled"
		update_held_icon()
		to_chat(user, SPAN_NOTICE("You fill \the [src] with cap compound."))
		return TRUE
	return ..()

/obj/item/weapon/blasting_cap/ex_act(severity)
	if (filled)
		qdel(src)
		return
	return ..()

/obj/item/weapon/time_fuse
	name = "time fuse"
	desc = "A clockwork timer that fires a charge after a set delay."
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "time_fuse"
	w_class = ITEM_SIZE_SMALL

/obj/item/weapon/blasting_machine
	name = "blasting machine"
	desc = "A plunger box with a wire reel. Touch it to capped charges to wire them, then press the plunger in hand to fire every wired charge in reach."
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "blasting_machine"
	// Carried art: tests/sprites/create_chemistry_held.py.
	item_state = "blasting_machine"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
	w_class = ITEM_SIZE_NORMAL
	/// Tiles the wire reaches.
	var/reach = 10
	/// Carried state while the plunger is down, if it has one.
	var/pressed_item_state = "blasting_machine_active"
	var/list/wired = null

/obj/item/weapon/blasting_machine/persistence_runtime_var(key)
	return key == "wired" || ..()

/obj/item/weapon/blasting_machine/examine(mob/user)
	. = ..()
	to_chat(user, "[LAZYLEN(wired)] charge(s) are wired to it. It reaches [reach] tiles.")

/obj/item/weapon/blasting_machine/afterattack(atom/target, mob/user, proximity)
	if (!proximity || !istype(target, /obj/item/weapon/grenade/charge))
		return ..()
	var/obj/item/weapon/grenade/charge/C = target
	if (!C.capped)
		to_chat(user, SPAN_WARNING("\The [C] needs a blasting cap first."))
		return TRUE
	LAZYINITLIST(wired)
	if (C in wired)
		wired -= C
		to_chat(user, SPAN_NOTICE("You unhook \the [C]."))
		return TRUE
	if (!explosive_use_allowed(user, src))
		return TRUE
	if (wired.len >= MAX_WIRED_CHARGES)
		to_chat(user, SPAN_WARNING("\The [src] takes at most [MAX_WIRED_CHARGES] charges."))
		return TRUE
	wired += C
	to_chat(user, SPAN_NOTICE("You wire \the [C] to \the [src]."))
	return TRUE

/obj/item/weapon/blasting_machine/attack_self(mob/user)
	if (!LAZYLEN(wired))
		to_chat(user, SPAN_WARNING("Nothing is wired to \the [src]."))
		return
	if (!explosive_use_allowed(user, src))
		return
	var/turf/here = get_turf(src)
	var/fired = 0
	for (var/obj/item/weapon/grenade/charge/C in wired.Copy())
		if (QDELETED(C))
			wired -= C
			continue
		var/turf/T = get_turf(C)
		if (!T || !here || T.z != here.z || get_dist(here, T) > reach)
			continue
		wired -= C
		if (C.remote_fire(user))
			fired++
	icon_state = "[initial(icon_state)]_active"
	if (pressed_item_state)
		item_state = pressed_item_state
		update_held_icon()
	addtimer(CALLBACK(src, PROC_REF(reset_icon)), 1 SECOND)
	user.visible_message(SPAN_DANGER("[user] presses down \the [src]!"))
	log_game("[key_name(user)] fired [fired] wired charge(s) with [src] at ([x],[y],[z])")
	if (fired)
		message_admins("[key_name(user)] fired [fired] wired charge(s) with [src] at ([x],[y],[z] - <A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[x];Y=[y];Z=[z]'>JMP</a>)", key_name(user))
	if (!fired)
		to_chat(user, SPAN_WARNING("Nothing goes off. The wired charges are out of reach."))

/// Puts the plunger back up.
/obj/item/weapon/blasting_machine/proc/reset_icon()
	icon_state = initial(icon_state)
	item_state = initial(item_state)
	update_held_icon()

/obj/item/weapon/blasting_machine/radio
	name = "radio detonator"
	desc = "A handheld transmitter. Touch it to capped charges to pair them, then press the button to fire every paired charge in range."
	icon_state = "radio_detonator"
	item_state = "radio_detonator"
	pressed_item_state = "radio_detonator_active"
	reach = 30

// ---- storage --------------------------------------------------------------

// A lined, banked chest that keeps its contents through all but a direct hit.
/obj/structure/closet/crate/powder_magazine
	name = "powder magazine"
	desc = "A heavy iron-lined chest for powder and charges. Only a direct blast gets through to what is inside."
	icon = 'icons/obj/explosives_chemistry.dmi'
	icon_state = "powder_magazine"
	icon_opened = "powder_magazine_open"
	icon_closed = "powder_magazine"
	storagecap = 15

/obj/structure/closet/crate/powder_magazine/ex_act(severity)
	if (severity <= 1)
		return ..()
	return

// ---- plastic explosive ----------------------------------------------------

// Plastic explosive and C4 show in the hand. Carried art:
// tests/sprites/create_chemistry_held.py.
/obj/item/weapon/plastique
	item_state = "plastic_explosive"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)

// ---- rope -----------------------------------------------------------------

// A coil of rope, the wick of every charge above, shows in the hand. Set here
// because material_sheets.dm is byte-pinned by the tanning Atlas contract.
// Carried art: tests/sprites/create_chemistry_held.py.
/obj/item/stack/material/rope
	item_state = "rope"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_chemistry.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_chemistry.dmi',
		)
