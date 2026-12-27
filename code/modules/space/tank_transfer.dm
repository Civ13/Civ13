// ============================================================
// Bulk tanks and transfer hoses
// ------------------------------------------------------------
// A bulk tank holds one gas or liquid. The first thing put in it sets what it
// is for, and it keeps that label until someone relabels it empty. Bolted
// down it is a buffer on a fluid pipe network (1713/factory_pipes.dm).
//
// A transfer hose joins two things that hold bulk fluids and moves them in
// the background, a little a second. What can take a hose answers four
// questions (hose_kind, hose_level, hose_room, hose_move) and nothing else:
// bulk tanks, holding tanks, a lander's propellant tank, a landed lander's
// and a sealed rover's oxygen reserves, and a habitat module's air.
//
// Oxygen is counted as the habitat ledger counts it (habitat_ledger.dm): one
// unit fills one tile to 1 kPa.
//
// A running hose is runtime only. After a restart it is a hose on the ground.
// ============================================================

#define BULK_TANK_VOLUME 600
#define BULK_TANK_ROVER_VOLUME 200
#define BULK_TANK_CONDITION 100
#define BULK_TANK_ICE_WATER 20
#define BULK_TANK_ICE_POWER 10
#define BULK_TANK_DRINK_UNITS 15
#define TRANSFER_HOSE_REACH 10
#define TRANSFER_HOSE_RATE 10 // units a second
#define TRANSFER_HOSE_SLACK 2 // how far what it fills may move from the pump
#define TRANSFER_MODULE_OXYGEN_KPA 21
#define HOSE_LINE_LENGTH 64 // pixels of hose in its picture, which is 64 by 80
#define HOSE_LINE_X -16 // from its corner to where its middle is on the tile's
#define HOSE_LINE_Y -24

// ---------------------------------------------------------------- what takes a hose

/// Returns the id of the fluid a hose would draw from this, or null when it holds none.
/obj/proc/hose_kind()
	return null

/// Returns how much of fluid id a hose can draw from this.
/obj/proc/hose_level(id)
	return 0

/// Returns how much of fluid id this has room for.
/obj/proc/hose_room(id)
	return 0

/// Adds amount of fluid id to this, or takes it out when amount is negative.
/obj/proc/hose_move(id, amount)
	return

/// Returns TRUE when a hose can be coupled to this at all.
/obj/proc/hose_fits()
	return FALSE

/// Returns the name of the fluid with this id for players to read.
/proc/bulk_fluid_name(id)
	if (!id)
		return "nothing"
	if (id == "oxygen")
		return "oxygen"
	var/datum/reagent/R = chemical_reagents_list ? chemical_reagents_list[id] : null
	return R ? lowertext(R.name) : id

/// Returns the ids of the fluids a bulk tank can hold.
/proc/bulk_fluids()
	var/static/list/fluids
	if (!fluids)
		fluids = list("oxygen", "water", "methalox", "rocket_propellant", "hydrogen", "methane", "carbon_dioxide")
	return fluids

/// Returns TRUE when fluid id is a gas that cannot be poured from a container.
/proc/bulk_fluid_gas(id)
	var/static/list/gases
	if (!gases)
		gases = list("oxygen", "hydrogen", "methane", "carbon_dioxide")
	return id in gases

// ---------------------------------------------------------------- the tank

/obj/structure/bulk_tank
	name = "bulk tank"
	desc = "A pressure tank for one gas or liquid. Pipes and transfer hoses fill and empty it. A wrench bolts it down or frees it."
	icon = 'icons/obj/lander_gear.dmi' // tests/sprites/create_lander_gear.py
	icon_state = "tank"
	pixel_x = -16
	tilt_icon = 'icons/obj/lander_gear_tilt.dmi'
	tilt_state = "*"
	tilt_foot = 40
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	flags = NOREACT
	/// The id of the one fluid it is labelled for, or null.
	var/holds = null
	var/condition = BULK_TANK_CONDITION
	var/capacity = BULK_TANK_VOLUME

/obj/structure/bulk_tank/New()
	..()
	create_reagents(capacity)
	update_icon()
	fluid_mark_dirty()

/obj/structure/bulk_tank/Destroy()
	notify_kettle()
	fluid_mark_dirty()
	return ..()

/// Clears cached tank lists on any Kettle lander this corner tank belongs to.
/obj/structure/bulk_tank/proc/notify_kettle()
	for (var/obj/structure/landed_lander/kettle/K in landed_landers)
		if (!QDELETED(K) && K.z == z && abs(K.x - x) <= K.hull_radius && abs(K.y - y) <= K.hull_radius)
			K.invalidate_parts()

// Its picture is 64 by 80 pixels, and it stands on the middle of its tile.
/obj/structure/bulk_tank/deck_picture_middle()
	return list(16, 24, 24)

/obj/structure/bulk_tank/after_load()
	..()
	not_disassemblable = level() > 0
	update_icon()

/obj/structure/bulk_tank/anchor_changed()
	notify_kettle()
	fluid_mark_dirty()

/obj/structure/bulk_tank/tilt_look()
	return icon_state

/obj/structure/bulk_tank/update_icon()
	switch (holds)
		if ("oxygen", "water", "methalox")
			icon_state = "tank_[holds]"
		if (null)
			icon_state = "tank"
		else
			icon_state = "tank_other"

/// Returns how much the tank holds.
/obj/structure/bulk_tank/proc/level()
	return holds && reagents ? reagents.get_reagent_amount(holds) : 0

/// Labels the tank for fluid id. Returns FALSE when it still holds something else.
/obj/structure/bulk_tank/proc/label(id)
	if (holds == id)
		return TRUE
	if (level() > 0 || (id && !(id in bulk_fluids())))
		return FALSE
	reagents.clear_reagents()
	holds = id
	update_icon()
	fluid_mark_dirty()
	return TRUE

/// Puts up to amount of fluid id in the tank, labelling an unlabelled one. Returns how much went in.
/obj/structure/bulk_tank/proc/fill(id, amount)
	amount = min(amount, hose_room(id))
	if (amount <= 0 || !label(id))
		return 0
	reagents.add_reagent(id, amount)
	not_disassemblable = level() > 0
	return amount

/// Takes up to amount out of the tank. Returns how much came out.
/obj/structure/bulk_tank/proc/draw(amount)
	amount = min(amount, level())
	if (amount <= 0)
		return 0
	reagents.remove_reagent(holds, amount)
	not_disassemblable = level() > 0
	return amount

/obj/structure/bulk_tank/hose_fits()
	return TRUE

/obj/structure/bulk_tank/hose_kind()
	return holds

/obj/structure/bulk_tank/hose_level(id)
	return id == holds ? level() : 0

/obj/structure/bulk_tank/hose_room(id)
	if (condition <= 0 || !(id in bulk_fluids()) || (holds && holds != id))
		return 0
	return max(0, capacity - level())

/obj/structure/bulk_tank/hose_move(id, amount)
	if (amount > 0)
		fill(id, amount)
	else
		draw(-amount)

/obj/structure/bulk_tank/fluid_supply_tier()
	return anchored ? FLUID_TIER_BUFFER : 0

/obj/structure/bulk_tank/fluid_demand_tier()
	return anchored ? FLUID_TIER_BUFFER : 0

/obj/structure/bulk_tank/fluid_supply_holder()
	return reagents

/obj/structure/bulk_tank/fluid_demand(id)
	return hose_room(id)

/obj/structure/bulk_tank/fluid_receive(id, amount, data)
	return fill(id, amount)

/obj/structure/bulk_tank/examine(mob/user, distance)
	..(user, distance)
	if (holds)
		to_chat(user, SPAN_NOTICE("The gauge reads [round(level())] of [capacity] units of [bulk_fluid_name(holds)]."))
	else
		to_chat(user, SPAN_NOTICE("It is empty and unlabelled. It takes [capacity] units."))
	if (condition <= 0)
		to_chat(user, SPAN_WARNING("It is punctured. Seal it with a hull patch kit before you fill it."))
	else if (condition < BULK_TANK_CONDITION)
		to_chat(user, SPAN_WARNING("Its shell is dented."))

/obj/structure/bulk_tank/verb/label_tank()
	set name = "Label tank"
	set category = null
	set src in oview(1)
	var/mob/living/human/H = usr
	if (!istype(H) || H.incapacitated() || loft_reach_refused(H, src))
		return
	if (level() > 0)
		to_chat(H, SPAN_WARNING("Empty \the [src] before you relabel it."))
		return
	var/list/options = list()
	for (var/id in bulk_fluids())
		options[capitalize(bulk_fluid_name(id))] = id
	options["No label"] = null
	var/choice = WWinput(H, "What is \the [src] for?", "Label tank", "Cancel", options + "Cancel")
	if (!choice || choice == "Cancel" || QDELETED(src) || H.incapacitated() || !within_reach(H, src))
		return
	if (label(options[choice]))
		to_chat(H, SPAN_NOTICE(holds ? "You label \the [src] for [bulk_fluid_name(holds)]." : "You wipe the label off \the [src]."))

/// Returns a nearby powered Kettle lander able to warm water ice for this tank, or null.
/obj/structure/bulk_tank/proc/powered_kettle()
	for (var/obj/structure/landed_lander/kettle/K in landed_landers)
		if (!QDELETED(K) && K.z == z && abs(K.x - x) <= K.hull_radius && abs(K.y - y) <= K.hull_radius && K.power_seconds > 0 && K.system_on("heater"))
			return K
	return null

/obj/structure/bulk_tank/attack_hand(mob/user as mob)
	var/mob/living/human/H = user
	if (istype(H) && H.a_intent == I_GRAB && holds == "water" && Adjacent(H) && !H.incapacitated())
		if (H.check_mouth_coverage())
			to_chat(H, SPAN_WARNING("Take off your helmet before drinking."))
			return
		if (level() <= 0 || !reagents)
			to_chat(H, SPAN_WARNING("\The [src] is empty."))
			return
		H.visible_message(SPAN_NOTICE("[H] starts drinking from \the [src]."), SPAN_NOTICE("You start drinking from \the [src]..."))
		if (!do_after(H, 20, src) || QDELETED(src) || QDELETED(H) || !Adjacent(H) || holds != "water" || level() <= 0 || H.check_mouth_coverage())
			return
		var/amount = min(BULK_TANK_DRINK_UNITS, level())
		reagents.trans_to_mob(H, amount, CHEM_INGEST)
		not_disassemblable = level() > 0
		playsound(H.loc, "drink", rand(10, 50), TRUE)
		to_chat(H, SPAN_NOTICE("You drink from \the [src]."))
		return
	return ..()

/obj/structure/bulk_tank/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/transfer_hose))
		return // the hose couples itself (afterattack)
	if (istype(W, /obj/item/pressure_tank))
		refill_suit_tank(W, user)
		return
	if (istype(W, /obj/item/stack/ore/ice))
		if (holds && holds != "water")
			to_chat(user, SPAN_WARNING("\The [src] is labelled for [bulk_fluid_name(holds)]."))
			return
		if (condition <= 0)
			to_chat(user, SPAN_WARNING("\The [src] is punctured."))
			return
		var/obj/structure/landed_lander/kettle/K = powered_kettle()
		if (!K)
			to_chat(user, SPAN_WARNING("\The [src] needs a heated Kettle core to melt water ice."))
			return
		var/obj/item/stack/ore/ice/I = W
		K.cabin()
		var/room_pieces = round(hose_room("water") / BULK_TANK_ICE_WATER)
		var/power_pieces = round(K.power_seconds / BULK_TANK_ICE_POWER)
		var/pieces = min(I.amount, room_pieces, power_pieces)
		if (pieces <= 0)
			to_chat(user, SPAN_WARNING(room_pieces <= 0 ? "\The [src] is full." : "The Kettle battery is too low to melt ice."))
			return
		to_chat(user, SPAN_NOTICE("You feed water ice into \the [src] to melt..."))
		if (!do_after(user, 20, src) || QDELETED(src) || QDELETED(K) || QDELETED(I) || QDELETED(user) || !Adjacent(user) || user.get_active_hand() != I)
			return
		K.cabin()
		pieces = min(I.amount, round(hose_room("water") / BULK_TANK_ICE_WATER), round(K.power_seconds / BULK_TANK_ICE_POWER))
		if (pieces <= 0 || !I.use(pieces))
			return
		K.power_seconds = max(0, K.power_seconds - pieces * BULK_TANK_ICE_POWER)
		var/melted = fill("water", pieces * BULK_TANK_ICE_WATER)
		to_chat(user, SPAN_NOTICE("The Kettle melts [pieces] ice into [round(melted)] units of water."))
		return
	if (istype(W, /obj/item/habitat_sealant))
		if (condition >= BULK_TANK_CONDITION)
			to_chat(user, SPAN_NOTICE("\The [src] is sound."))
			return
		to_chat(user, SPAN_NOTICE("You start patching \the [src]..."))
		if (!do_after(user, 50, src) || QDELETED(src) || QDELETED(user) || !Adjacent(user) || QDELETED(W) || user.get_active_hand() != W || condition >= BULK_TANK_CONDITION)
			return
		condition = BULK_TANK_CONDITION
		qdel(W)
		to_chat(user, SPAN_NOTICE("You seal the shell of \the [src]."))
		return
	if (istype(W, /obj/item/weapon/reagent_containers) && W.reagents)
		container_used(W, user)
		return
	if (istype(W) && W.force > 0 && user.a_intent == I_HARM)
		user.do_attack_animation(src)
		user.visible_message(SPAN_DANGER("[user] hits \the [src] with \the [W]!"))
		take_hit(W.force)
		return
	return ..()

/// Pours a container into the tank, or fills an empty one from it.
/obj/structure/bulk_tank/proc/container_used(obj/item/weapon/reagent_containers/W, mob/user)
	if (W.reagents.total_volume > 0)
		if (!W.is_open_container())
			to_chat(user, SPAN_WARNING("Open \the [W] first."))
			return
		var/id = W.reagents.get_master_reagent_id()
		if (!(id in bulk_fluids()) || W.reagents.get_reagent_amount(id) < W.reagents.total_volume)
			to_chat(user, SPAN_WARNING("\The [src] takes only one clean fluid, such as water or methalox."))
			return
		if (holds && holds != id)
			to_chat(user, SPAN_WARNING("\The [src] is labelled for [bulk_fluid_name(holds)]."))
			return
		var/moved = fill(id, W.reagents.total_volume)
		if (moved <= 0)
			to_chat(user, SPAN_WARNING(condition <= 0 ? "\The [src] is punctured." : "\The [src] is full."))
			return
		W.reagents.remove_reagent(id, moved)
		to_chat(user, SPAN_NOTICE("You pour [round(moved, 0.1)] units of [bulk_fluid_name(id)] into \the [src]."))
		return
	if (level() <= 0)
		to_chat(user, SPAN_WARNING("\The [src] is empty."))
		return
	if (bulk_fluid_gas(holds))
		to_chat(user, SPAN_WARNING("The [bulk_fluid_name(holds)] is under pressure. Move it with a transfer hose or a pipe."))
		return
	if (!W.is_open_container())
		to_chat(user, SPAN_WARNING("Open \the [W] first."))
		return
	var/id = holds
	var/got = draw(W.reagents.get_free_space())
	W.reagents.add_reagent(id, got)
	to_chat(user, SPAN_NOTICE("You fill \the [W] with [round(got, 0.1)] units of [bulk_fluid_name(id)]."))

/// Fills suit air tank A from an oxygen tank.
/obj/structure/bulk_tank/proc/refill_suit_tank(obj/item/pressure_tank/A, mob/user)
	if (holds != "oxygen" || level() <= 0)
		to_chat(user, SPAN_WARNING("\The [src] holds no oxygen."))
		return
	if (A.refill_need() <= 0)
		to_chat(user, SPAN_NOTICE("\The [A] is already full."))
		return
	draw(A.refill(level()))
	to_chat(user, SPAN_NOTICE("You refill \the [A] from \the [src]."))

/// Damages the shell. A shell worn through is punctured and spills everything it holds.
/obj/structure/bulk_tank/proc/take_hit(amount)
	if (amount <= 0 || condition <= 0)
		return
	condition = max(0, condition - amount)
	var/spilled = condition <= 0 ? draw(level()) : 0
	if (condition <= 0)
		visible_message(SPAN_DANGER(spilled > 0 ? "\The [src] bursts open and its [bulk_fluid_name(holds)] escapes!" : "\The [src] is punctured!"))

/obj/structure/bulk_tank/bullet_act(obj/item/projectile/P, def_zone)
	take_hit(P.damage)
	return ..()

/obj/structure/bulk_tank/ex_act(severity)
	switch (severity)
		if (1)
			qdel(src)
		if (2)
			take_hit(BULK_TANK_CONDITION)
		if (3)
			take_hit(BULK_TANK_CONDITION / 4)

/obj/structure/bulk_tank/oxygen
	name = "oxygen tank"
	holds = "oxygen"
	icon_state = "tank_oxygen"

/obj/structure/bulk_tank/oxygen/full/New()
	..()
	fill("oxygen", capacity)

/obj/structure/bulk_tank/water
	name = "water tank"
	holds = "water"
	icon_state = "tank_water"

/obj/structure/bulk_tank/methalox
	name = "methalox tank"
	holds = "methalox"
	icon_state = "tank_methalox"

// The small tanks on a rover's bed. They ride with the frame they stand on.
/obj/structure/bulk_tank/rover
	name = "rover haul tank"
	desc = "A small pressure tank strapped to a rover's bed, for hauling one gas or liquid. Transfer hoses fill and empty it."
	icon_state = "tank_small"
	layer = 4.6 // over the back of the cabin it stands behind (vehicle_body_art.dm)
	capacity = BULK_TANK_ROVER_VOLUME

/obj/structure/bulk_tank/rover/update_icon()
	icon_state = holds == "oxygen" || holds == "water" || holds == "methalox" ? "tank_small_[holds]" : (holds ? "tank_small_other" : "tank_small")

// Pipes stay on the ground.
/obj/structure/bulk_tank/rover/fluid_supply_tier()
	return 0

/obj/structure/bulk_tank/rover/fluid_demand_tier()
	return 0

/obj/structure/bulk_tank/rover/oxygen
	name = "rover oxygen tank"
	desc = "A small oxygen tank strapped to a rover's bed. It keeps the cabin supplied."
	holds = "oxygen"
	icon_state = "tank_small_oxygen"

/obj/structure/bulk_tank/rover/oxygen/New()
	..()
	fill("oxygen", capacity)

/obj/structure/bulk_tank/rover/water
	name = "rover water tank"
	desc = "A small water tank strapped to a rover's bed."
	holds = "water"
	icon_state = "tank_small_water"

// ---------------------------------------------------------------- other things that take a hose

/obj/structure/fluid_tank/hose_fits()
	return TRUE

/obj/structure/fluid_tank/hose_kind()
	return reagents && reagents.total_volume ? reagents.get_master_reagent_id() : null

/obj/structure/fluid_tank/hose_level(id)
	return reagents ? reagents.get_reagent_amount(id) : 0

// A hose never mixes fluids, though pipes may.
/obj/structure/fluid_tank/hose_room(id)
	if (!reagents || (reagents.total_volume && hose_kind() != id))
		return 0
	return fluid_demand(id)

/obj/structure/fluid_tank/hose_move(id, amount)
	if (amount > 0)
		fluid_receive(id, amount)
	else
		reagents.remove_reagent(id, -amount)

/obj/structure/crewed_lander/hose_fits()
	return TRUE

/obj/structure/crewed_lander/hose_kind()
	return propellant > 0 ? fuel_kind : null

/obj/structure/crewed_lander/hose_level(id)
	return id == fuel_kind ? propellant : 0

/obj/structure/crewed_lander/hose_room(id)
	if (!(id in fuels) || (propellant > 0 && fuel_kind && fuel_kind != id))
		return 0
	return max(0, propellant_needed + ascent_propellant - propellant)

/obj/structure/crewed_lander/hose_move(id, amount)
	propellant = max(0, propellant + amount)
	if (amount > 0)
		fuel_kind = id

/obj/structure/landed_lander/hose_fits()
	return TRUE

/obj/structure/landed_lander/hose_kind()
	return "oxygen"

/obj/structure/landed_lander/hose_level(id)
	return id == "oxygen" ? oxygen_reserve : 0

/obj/structure/landed_lander/hose_room(id)
	return id == "oxygen" ? max(0, reserve_cap() - oxygen_reserve) : 0

/obj/structure/landed_lander/hose_move(id, amount)
	cabin() // the time so far ran on the old reserve
	oxygen_reserve = max(0, oxygen_reserve + amount)

/obj/structure/rover_cabin_panel/hose_fits()
	return !!rover()

/obj/structure/rover_cabin_panel/hose_kind()
	return "oxygen"

/obj/structure/rover_cabin_panel/hose_level(id)
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	return R && id == "oxygen" ? R.oxygen_reserve : 0

/obj/structure/rover_cabin_panel/hose_room(id)
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	return R && id == "oxygen" ? max(0, R.reserve_cap() - R.oxygen_reserve) : 0

/obj/structure/rover_cabin_panel/hose_move(id, amount)
	var/obj/structure/vehicleparts/axis/car/rover_sealed/R = rover()
	if (!R)
		return
	R.cabin() // the time so far ran on the old reserve
	R.oxygen_reserve = max(0, R.oxygen_reserve + amount)

// A module's air only takes oxygen: it is never drawn out by hose.
/obj/structure/habitat_core/hose_fits()
	return TRUE

/obj/structure/habitat_core/hose_room(id)
	if (id != "oxygen")
		return 0
	var/datum/habitat_ledger/L = air()
	return max(0, TRANSFER_MODULE_OXYGEN_KPA * L.volume - L.oxygen)

/obj/structure/habitat_core/hose_move(id, amount)
	if (id != "oxygen" || amount <= 0)
		return
	var/datum/habitat_ledger/L = air()
	L.add_gas(amount)
	store_air()

// ---------------------------------------------------------------- the hose

/obj/item/transfer_hose
	name = "transfer hose"
	desc = "An insulated hose with a pump and a coupling at each end. Use it on the tank to draw from, then on what to fill. It reaches ten tiles. Pick it up to stop it."
	icon = 'icons/obj/lander_gear.dmi'
	icon_state = "hose"
	pixel_x = -16
	item_state = "electronic"
	w_class = ITEM_SIZE_LARGE
	/// What it draws from and what it fills. Runtime only, let go of when they are gone (SET_WEAK).
	var/tmp/obj/source = null
	var/tmp/obj/target = null
	var/tmp/running = FALSE
	var/tmp/kind = null
	var/tmp/pump_timer = null
	var/tmp/pump_gen = 0
	var/tmp/turf/last_draw_a = null
	var/tmp/turf/last_draw_b = null
	var/tmp/obj/effect/hose_line/line = null // owned: the hose along the ground while it runs

/// The hose lying between a pump and what it draws from. It lies on the ground and turns with it.
/obj/effect/hose_line
	name = "transfer hose"
	icon = 'icons/obj/lander_gear.dmi'
	icon_state = "hose_line"
	layer = TURF_LAYER + 0.4
	anchored = TRUE
	density = FALSE
	mouse_opacity = 0
	should_save = FALSE

// What it lies on may drive off with it. The far end moves in the same step, so the line is drawn anew once that is done.
/obj/item/transfer_hose/forceMove(atom/destination, special_event, list/throw_hop_token = null)
	. = ..()
	if (. && line && isturf(loc))
		line.glide_size = glide_size
		line.forceMove(loc)
		addtimer(CALLBACK(src, PROC_REF(draw_line)), 1, TIMER_UNIQUE)

/obj/item/transfer_hose/Destroy()
	if (pump_timer)
		deltimer(pump_timer)
		pump_timer = null
	last_draw_a = null
	last_draw_b = null
	QDEL_NULL(line)
	SET_WEAK(source, null)
	SET_WEAK(target, null)
	running = FALSE
	return ..()

// The link is not saved, so a hose saved while it ran is loose again.
/obj/item/transfer_hose/after_load()
	..()
	anchored = FALSE
	overlays.Cut()

/obj/item/transfer_hose/examine(mob/user)
	..()
	if (running)
		to_chat(user, SPAN_NOTICE("It is moving [bulk_fluid_name(kind)] from \the [source] to \the [target]."))
	else if (source)
		to_chat(user, SPAN_NOTICE("One end is coupled to \the [source]."))

/obj/item/transfer_hose/attack_self(mob/user)
	if (source)
		SET_WEAK(source, null)
		to_chat(user, SPAN_NOTICE("You uncouple the hose."))

/obj/item/transfer_hose/attack_hand(mob/user)
	if (running)
		if (!within_reach(user, src))
			return
		stop(null)
		to_chat(user, SPAN_NOTICE("You shut the pump off and uncouple the hose."))
	return ..()

/obj/item/transfer_hose/afterattack(atom/A, mob/user, proximity)
	if (!proximity || !isobj(A) || A == src || running || loc != user)
		return
	var/obj/O = hose_end(A)
	if (!O)
		return
	if (QDELETED(source) || source == O)
		SET_WEAK(source, null)
	if (!source)
		var/id = O.hose_kind()
		if (!id || O.hose_level(id) <= 0)
			to_chat(user, SPAN_WARNING("\The [O] has nothing to draw. Couple the hose to a full tank first."))
			return
		SET_WEAK(source, O)
		to_chat(user, SPAN_NOTICE("You couple the hose to \the [O] ([bulk_fluid_name(id)]). Now use it on what you want to fill."))
		return
	var/reason = refusal(source, O)
	if (reason)
		to_chat(user, SPAN_WARNING(reason))
		return
	if (!user.drop_from_inventory(src, get_turf(user)))
		return
	if (start(O))
		user.visible_message(SPAN_NOTICE("[user] couples a hose from \the [source] to \the [target]."), SPAN_NOTICE("The pump starts moving [bulk_fluid_name(kind)] to \the [target]."))
	else
		SET_WEAK(source, null)

/// Returns the thing a hose used on A couples to, or null.
/obj/item/transfer_hose/proc/hose_end(obj/A)
	if (A.hose_fits())
		return A
	return null

/// Returns why the hose cannot run from one thing to another, or null.
/obj/item/transfer_hose/proc/refusal(obj/from, obj/dest)
	if (QDELETED(from) || QDELETED(dest) || from == dest)
		return "The hose needs a tank at each end."
	if (from.z != dest.z || get_dist(from, dest) > TRANSFER_HOSE_REACH || storey_of(from) != storey_of(dest))
		return "The hose does not reach from \the [from] to \the [dest]."
	var/id = from.hose_kind()
	if (!id || from.hose_level(id) <= 0)
		return "\The [from] is empty."
	if (dest.hose_room(id) <= 0)
		return "\The [dest] has no room for [bulk_fluid_name(id)]."
	return null

/// Starts the pump toward dest, with the hose lying beside it. Returns TRUE when it runs.
/obj/item/transfer_hose/proc/start(obj/dest)
	if (refusal(source, dest))
		return FALSE
	if (pump_timer)
		deltimer(pump_timer)
		pump_timer = null
	SET_WEAK(target, dest)
	kind = source.hose_kind()
	running = TRUE
	anchored = TRUE
	pump_gen++
	last_draw_a = null
	last_draw_b = null
	draw_line()
	pump_timer = addtimer(CALLBACK(src, PROC_REF(pump), pump_gen), 10, TIMER_STOPPABLE)
	return TRUE

/// Moves one second's worth and goes on until the source is empty, the target full or an end out of reach.
/obj/item/transfer_hose/proc/pump(gen = null)
	if (!isnull(gen) && gen != pump_gen)
		return
	if (pump_timer)
		deltimer(pump_timer)
		pump_timer = null
	if (!running)
		return
	if (QDELETED(source) || QDELETED(target) || !isturf(loc))
		stop("The hose comes loose.")
		return
	if (source.z != target.z || z != target.z || storey_of(source) != storey_of(target) || get_dist(source, target) > TRANSFER_HOSE_REACH || get_dist(src, target) > TRANSFER_HOSE_SLACK)
		stop("The hose pulls loose from \the [target].")
		return
	var/amount = min(TRANSFER_HOSE_RATE, source.hose_kind() == kind ? source.hose_level(kind) : 0, target.hose_room(kind))
	if (amount > 0)
		source.hose_move(kind, -amount)
		target.hose_move(kind, amount)
	if (source.hose_level(kind) <= 0.01)
		stop("The pump shuts off: \the [source] is empty.")
		return
	if (target.hose_room(kind) <= 0.01)
		stop("The pump shuts off: \the [target] is full.")
		return
	var/turf/cur_a = get_turf(src)
	var/turf/cur_b = get_turf(source)
	if (QDELETED(line) || cur_a != last_draw_a || cur_b != last_draw_b)
		draw_line()
	pump_timer = addtimer(CALLBACK(src, PROC_REF(pump), pump_gen), 10, TIMER_STOPPABLE)

/// Stops the pump and frees the hose, with a line for those nearby when told is set.
/obj/item/transfer_hose/proc/stop(told)
	pump_gen++
	if (pump_timer)
		deltimer(pump_timer)
		pump_timer = null
	running = FALSE
	anchored = FALSE
	SET_WEAK(source, null)
	SET_WEAK(target, null)
	kind = null
	last_draw_a = null
	last_draw_b = null
	QDEL_NULL(line)
	if (told)
		visible_message(SPAN_NOTICE(told))

/// Draws the hose along the floor it lies on to its source, while it runs.
/obj/item/transfer_hose/proc/draw_line()
	var/turf/A = get_turf(src)
	var/turf/B = get_turf(source)
	if (!running || !isturf(loc) || !B)
		last_draw_a = null
		last_draw_b = null
		QDEL_NULL(line)
		return
	last_draw_a = A
	last_draw_b = B
	var/dx = (B.x - A.x) * 32
	var/dy = (B.y - A.y) * 32
	var/length = sqrt(dx * dx + dy * dy)
	if (length < 1)
		QDEL_NULL(line)
		return
	if (QDELETED(line))
		line = new(A)
	else if (line.loc != A)
		line.forceMove(A)
	var/storey = storey_of(src)
	line.storey_fitting = storey
	line.invisibility = invisibility
	line.layer = storey ? layer - 0.05 : initial(line.layer) // over that storey's floor, under what lies on it
	var/matrix/M = matrix()
	M.Scale(length / HOSE_LINE_LENGTH, 1)
	M.Turn(-arctan(dx, dy))
	line.transform = M
	// Its picture is turned about its own middle, which goes half way.
	line.pixel_x = dx / 2 + HOSE_LINE_X
	line.pixel_y = dy / 2 + HOSE_LINE_Y

#undef HOSE_LINE_LENGTH
#undef HOSE_LINE_X
#undef HOSE_LINE_Y
#undef TRANSFER_HOSE_REACH
#undef TRANSFER_HOSE_RATE
#undef TRANSFER_HOSE_SLACK
#undef TRANSFER_MODULE_OXYGEN_KPA
#undef BULK_TANK_VOLUME
#undef BULK_TANK_ROVER_VOLUME
#undef BULK_TANK_CONDITION
#undef BULK_TANK_ICE_WATER
#undef BULK_TANK_ICE_POWER
#undef BULK_TANK_DRINK_UNITS
