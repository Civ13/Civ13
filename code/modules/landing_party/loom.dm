// ============================================================
// The Loom: a printer that travels folded in the lander
// ------------------------------------------------------------
// Folded it is one crate a person can drag. Unfolded it takes grit (sand,
// stone, glass, dirt, or ground shovelled in from beside it) and metal (iron
// or steel), and prints building pieces one batch after another from its
// queue. Each piece rises layer by layer under its arch and drops out in front
// of it, to be carried and set down by hand (loom_pieces.dm).
//
// A battery runs it. Its solar leaf charges it by day, and a landed lander
// within a few tiles charges it from the lander's own power. The battery is
// worked out when something asks, and only a print in hand runs a timer.
//
// The type is print_loom because /obj/structure/loom is the weaver's loom.
// ============================================================

// How the entries of loom_pieces() and loom_utilities() are laid out.
#define LOOM_NAME 1
#define LOOM_PATH 2
#define LOOM_COUNT 3
#define LOOM_GRIT 4
#define LOOM_METAL 5
#define LOOM_SECONDS 6
#define LOOM_RISE 7

#define LOOM_GRIT_MAX 60
#define LOOM_METAL_MAX 30
#define LOOM_BATTERY 240 // seconds of printing
#define LOOM_SUN_GAIN 0.5 // seconds of printing a second of full sun gives
#define LOOM_LANDER_GAIN 2 // the same from a lander, which pays with as many seconds of its power
#define LOOM_LANDER_REACH 6
#define LOOM_LANDER_KEEP 1800 // seconds of power it leaves the lander's cabin
#define LOOM_LAYERS 16 // steps a piece rises in; the icon has as many
#define LOOM_WAIT 30 // between looks for feed or power while it waits
#define LOOM_CHARGE_LOOK 600 // between looks at what charges it, so that a change of the light counts from about when it came
#define LOOM_FOLD_TIME 30
#define LOOM_QUEUE_MAX 24
#define LOOM_SHOVEL_TIME 20
#define LOOM_SHOVEL_GRIT 2
#define LOOM_SINTER_TIME 20
#define LOOM_SINTER_POWER 2 // battery seconds per copper ore sintered

/// Returns what the Loom prints for building rooms: id = list(name, what comes out, how many, grit, metal, seconds).
/proc/loom_pieces()
	var/static/list/pieces = null
	if (!pieces)
		pieces = list(
			"floor" = list("Floor panels", /obj/item/stack/printed/floor, 5, 5, 0, 8),
			"wall" = list("Wall panels", /obj/item/stack/printed/wall, 2, 4, 0, 6),
			"window" = list("Window wall", /obj/item/stack/printed/window, 1, 3, 0, 8),
			"hatch" = list("Hatch", /obj/item/stack/printed/hatch, 1, 2, 4, 10),
			"roof" = list("Roof panels", /obj/item/stack/printed/roof, 5, 5, 0, 8),
			"air_unit" = list("Air unit", /obj/item/stack/printed/air_unit, 1, 2, 6, 16))
	return pieces

/// Returns outpost fixtures and sintered stock the Loom can print (reusing existing icons and rising frames).
/proc/loom_utilities()
	var/static/list/utilities = null
	if (!utilities)
		utilities = list(
			"airlock_panel" = list("Airlock cycling panel", /obj/item/printed_kit/airlock_panel, 1, 2, 3, 10, "air_unit"),
			"air_alarm" = list("Air alarm", /obj/item/printed_kit/air_alarm, 1, 1, 2, 6, "air_unit"),
			"bunk" = list("Fold-down bunk", /obj/item/printed_kit/bunk, 1, 3, 2, 8, "floor"),
			"crate" = list("Storage crate", /obj/item/printed_kit/crate, 1, 4, 1, 8, "floor"),
			"table" = list("Work table", /obj/item/printed_kit/table, 1, 3, 1, 6, "floor"),
			"hydroponics" = list("Hydroponics frame", /obj/item/printed_kit/hydroponics, 1, 4, 4, 12, "floor"),
			"colony_beacon" = list("Colony beacon", /obj/item/printed_kit/colony_beacon, 1, 6, 10, 18, "air_unit"),
			"steel_sheets" = list("Sintered steel sheets", /obj/item/stack/material/steel, 2, 0, 2, 8, "wall"),
			"glass_sheets" = list("Fused glass sheets", /obj/item/stack/material/glass, 2, 4, 0, 8, "window"))
	return utilities

/// Returns the catalog entry for piece or utility id, or null.
/proc/loom_catalog(id)
	var/list/piece = loom_pieces()[id]
	return piece ? piece : loom_utilities()[id]

/// Returns the batches that make one room of three by three tiles inside, in the order they are set down.
/proc/loom_room_batches()
	var/static/list/batches = null
	if (!batches)
		batches = list("floor", "floor", "wall", "wall", "wall", "wall", "wall", "wall", "wall", "window", "hatch", "roof", "roof", "air_unit")
	return batches

/// Returns what one unit of item I feeds the Loom, as list("grit" or "metal", how much), or null when it takes none of it.
/proc/loom_feed_of(obj/item/I)
	if (istype(I, /obj/item/stack/ore/glass) || istype(I, /obj/item/stack/material/glass) || istype(I, /obj/item/stack/material/stone) || istype(I, /obj/item/stack/material/stonebrick))
		return list("grit", 1)
	if (istype(I, /obj/item/weapon/barrier))
		return list("grit", 2)
	if (istype(I, /obj/item/stack/ore/iron) || istype(I, /obj/item/stack/material/iron) || istype(I, /obj/item/stack/material/steel))
		return list("metal", 1)
	return null

/// Puts down enough feedstock at turf T for about half of a room of three by three tiles inside, with all the metal it takes. Returns the things it made.
/proc/loom_starting_stock(turf/T)
	. = list()
	if (!istype(T))
		return
	. += new /obj/item/stack/ore/glass(T, 28, FALSE)
	. += new /obj/item/stack/ore/iron(T, 12, FALSE)

/// Returns the share of full sun (0 to 1) that reaches A now.
/proc/sun_share_at(atom/A)
	if (!storey_open_sky(A))
		return 0
	var/share = 0
	switch (time_of_day)
		if ("Early Morning") share = 0.25
		if ("Morning") share = 0.65
		if ("Midday") share = 1
		if ("Afternoon") share = 0.8
		if ("Evening") share = 0.15
	if (sun_enabled())
		if (time_of_day == "Night")
			share = 0.15
		share *= sun_strength_at(map.sun_latitude, season, time_of_day)
	return share * barren_dust_solar_factor()

/obj/structure/print_loom
	name = "Loom"
	desc = "A field printer that melts grit into building pieces, patched and labelled by hand. Folded, one person can drag it."
	icon = 'icons/obj/loom.dmi' // tests/sprites/create_loom.py
	icon_state = "folded"
	pixel_x = -16
	tilt_icon = 'icons/obj/loom_tilt.dmi'
	tilt_state = "*"
	tilt_foot = 40
	anchored = FALSE
	density = TRUE
	flammable = FALSE
	not_movable = TRUE // it is anchored by unfolding it
	not_disassemblable = TRUE
	var/unfolded = FALSE
	/// Feed in its hoppers.
	var/grit = 0
	var/metal = 0
	/// Seconds of printing left in the battery, as last worked out.
	var/charge = LOOM_BATTERY
	/// Whether it draws spare battery from a landed lander within reach.
	var/lander_draw = TRUE
	/// The ids of the batches still to print, first come first.
	var/list/queue = list()
	/// The id of the batch in hand, which is paid for, and how many of its layers are down.
	var/printing = null
	var/layers = 0
	/// What it waits for, as it last said: "grit", "metal", "power" or null.
	var/tmp/waits_for = null
	var/tmp/charged_at = null
	var/tmp/step_timer = null
	var/tmp/charge_timer = null
	var/tmp/folding = FALSE
	var/tmp/ui_tab = "build"
	/// The piece that rises under the arch.
	var/tmp/obj/effect/effect/loom_print/rising = null // owned

/obj/structure/print_loom/Destroy()
	stop_steps()
	if (charge_timer)
		deltimer(charge_timer)
		charge_timer = null
	if (rising)
		qdel(rising)
		rising = null
	return ..()

/obj/structure/print_loom/after_load()
	..()
	update_icon()
	if (unfolded)
		settle_charge()
		show_rising()
		wake()

/// Returns pure-scalar state for Sol Zero outpost JSON persistence (zero datum refs or world.time).
/obj/structure/print_loom/proc/to_outpost_list()
	if (unfolded)
		settle_charge()
	var/list/saved_queue = list()
	for (var/id in queue)
		if (istext(id) && loom_catalog(id))
			saved_queue += id
	return list(
		"x" = x,
		"y" = y,
		"z" = z,
		"dir" = dir,
		"unfolded" = unfolded ? 1 : 0,
		"grit" = grit,
		"metal" = metal,
		"charge" = charge,
		"lander_draw" = lander_draw ? 1 : 0,
		"queue" = saved_queue,
		"printing" = (istext(printing) && loom_catalog(printing)) ? printing : null,
		"layers" = clamp(round(layers), 0, LOOM_LAYERS),
		"ui_tab" = ui_tab == "util" ? "util" : "build"
	)

/// Restores saved pure-scalar Loom state produced by to_outpost_list(). Returns TRUE on valid input.
/obj/structure/print_loom/proc/from_outpost_list(list/data)
	if (!islist(data))
		return FALSE
	stop_steps()
	folding = FALSE
	waits_for = null
	var/saved_dir = isnum(data["dir"]) ? round(data["dir"]) : SOUTH
	set_dir((saved_dir in cardinal) ? saved_dir : SOUTH)
	unfolded = data["unfolded"] ? TRUE : FALSE
	anchored = unfolded
	grit = isnum(data["grit"]) ? clamp(data["grit"], 0, LOOM_GRIT_MAX) : 0
	metal = isnum(data["metal"]) ? clamp(data["metal"], 0, LOOM_METAL_MAX) : 0
	charge = isnum(data["charge"]) ? clamp(data["charge"], 0, LOOM_BATTERY) : LOOM_BATTERY
	lander_draw = isnull(data["lander_draw"]) ? TRUE : (data["lander_draw"] ? TRUE : FALSE)
	ui_tab = data["ui_tab"] == "util" ? "util" : "build"
	queue = list()
	if (islist(data["queue"]))
		for (var/id in data["queue"])
			if (istext(id) && loom_catalog(id) && queue.len < LOOM_QUEUE_MAX)
				queue += id
	var/saved_printing = data["printing"]
	printing = (unfolded && istext(saved_printing) && loom_catalog(saved_printing)) ? saved_printing : null
	layers = printing && isnum(data["layers"]) ? clamp(round(data["layers"]), 0, LOOM_LAYERS) : 0
	update_icon()
	if (unfolded)
		charged_at = world.time
		keep_charging()
		show_rising()
		wake()
	else
		charged_at = null
	return TRUE

/obj/structure/print_loom/tilt_look()
	return icon_state

/obj/structure/print_loom/update_icon()
	icon_state = unfolded ? "loom" : "folded"
	set_light(unfolded ? 2 : 0, 1, "#ffe8c0")

/obj/structure/print_loom/examine(mob/user)
	..()
	if (!unfolded)
		to_chat(user, SPAN_NOTICE("It is folded up. Drag it where you want it and use an empty hand on it to unfold it."))
		return
	settle_charge()
	to_chat(user, SPAN_NOTICE("Grit [round(grit)] of [LOOM_GRIT_MAX], metal [round(metal)] of [LOOM_METAL_MAX], battery [round(100 * charge / LOOM_BATTERY)]%."))
	to_chat(user, SPAN_NOTICE("Feed sand, stone, glass, dirt, iron or steel. Use a shovel to dig beside it, or use copper ore to sinter copper sheets."))

// ---------------------------------------------------------------- folding

/// Returns why it cannot be unfolded where it stands, or null.
/obj/structure/print_loom/proc/unfold_refusal()
	var/turf/T = loc
	if (unfolded)
		return "It is unfolded already."
	if (!istype(T, /turf/floor) || istype(T, /turf/floor/space) || istype(T, /turf/floor/lander_deck) || is_liquid_water(T) || storey_of(src))
		return "It needs firm ground to unfold on."
	for (var/atom/movable/A in storey_contents(T, src))
		if (A != src && A.density && !istype(A, /mob/living))
			return "\The [A] is in the way."
	return null

/// Unfolds it with its front to dir. Returns FALSE when it cannot.
/obj/structure/print_loom/proc/unfold(front = SOUTH)
	if (unfold_refusal())
		return FALSE
	if (pulledby)
		pulledby.stop_pulling()
	unfolded = TRUE
	anchored = TRUE
	set_dir((front in cardinal) ? front : SOUTH)
	charged_at = world.time
	keep_charging()
	update_icon()
	playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
	wake()
	return TRUE

/// Returns why it cannot be folded up, or null.
/obj/structure/print_loom/proc/fold_refusal()
	if (!unfolded)
		return "It is folded up already."
	if (printing || queue.len)
		return "It is still printing. Clear the queue first."
	return null

/// Folds it up, with its feed inside. Returns FALSE when it cannot.
/obj/structure/print_loom/proc/fold()
	if (fold_refusal())
		return FALSE
	settle_charge()
	stop_steps()
	unfolded = FALSE
	anchored = FALSE
	waits_for = null
	set_dir(SOUTH)
	update_icon()
	playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
	return TRUE

/obj/structure/print_loom/attack_hand(mob/user)
	if (!ishuman(user) || user.incapacitated() || !within_reach(user, src))
		return
	if (folding)
		to_chat(user, SPAN_NOTICE("Someone is folding it up already."))
		return
	if (unfolded)
		ui_interact(user)
		return
	if (icon_state == "unfolding")
		to_chat(user, SPAN_NOTICE("Someone is unfolding it already."))
		return
	var/why = unfold_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	user.visible_message(SPAN_NOTICE("[user] starts unfolding \the [src]."), SPAN_NOTICE("You start unfolding \the [src]..."))
	var/front = get_turf(user) == loc ? SOUTH : get_carginal_dir(src, user)
	if (user.pulling == src)
		user.stop_pulling()
	set_dir((front in cardinal) ? front : SOUTH)
	icon_state = "unfolding" // eight pictures over most of that time
	if (do_after(user, LOOM_FOLD_TIME, src) && !QDELETED(src) && unfold(front))
		return
	if (!QDELETED(src) && !unfolded)
		set_dir(SOUTH)
		update_icon()

/// Has user fold it up after a short wait.
/obj/structure/print_loom/proc/fold_by(mob/user)
	if (folding)
		to_chat(user, SPAN_NOTICE("Someone is folding it up already."))
		return
	var/why = fold_refusal()
	if (why)
		to_chat(user, SPAN_WARNING(why))
		return
	folding = TRUE
	icon_state = "folding" // eight pictures over most of that time
	user.visible_message(SPAN_NOTICE("[user] starts folding \the [src] up."), SPAN_NOTICE("You start folding \the [src] up..."))
	var/done = do_after(user, LOOM_FOLD_TIME, src)
	folding = FALSE
	if (QDELETED(src))
		return
	if (done && fold())
		return
	update_icon()

// ---------------------------------------------------------------- the battery

/// Returns the landed lander close enough to charge it that has power to spare, or null.
/obj/structure/print_loom/proc/near_lander()
	if (!lander_draw)
		return null
	for (var/obj/structure/landed_lander/L in landed_landers)
		if (!QDELETED(L) && L.z == z && get_dist(L, src) <= LOOM_LANDER_REACH && L.power_seconds > LOOM_LANDER_KEEP)
			return L
	return null

/// Brings the battery up to now: what the sun and a lander gave it since it was last asked.
/obj/structure/print_loom/proc/settle_charge()
	var/seconds = isnull(charged_at) ? 0 : (world.time - charged_at) / 10
	charged_at = world.time
	keep_charging()
	if (!unfolded || seconds <= 0 || charge >= LOOM_BATTERY)
		return
	charge = min(LOOM_BATTERY, charge + seconds * LOOM_SUN_GAIN * sun_share_at(src))
	var/obj/structure/landed_lander/L = charge < LOOM_BATTERY ? near_lander() : null
	if (L)
		L.cabin() // the time so far ran on what it had
		var/given = min(seconds * LOOM_LANDER_GAIN, LOOM_BATTERY - charge, L.power_seconds - LOOM_LANDER_KEEP)
		if (given > 0)
			L.power_seconds -= given
			charge += given

/// Has it look again in a while at what charges it, unless its battery is full.
/obj/structure/print_loom/proc/keep_charging()
	if (unfolded && charge < LOOM_BATTERY && !charge_timer && !QDELETED(src))
		charge_timer = addtimer(CALLBACK(src, PROC_REF(charge_look)), LOOM_CHARGE_LOOK, TIMER_STOPPABLE)

/// Takes in what the light and a lander gave it since the last look.
/obj/structure/print_loom/proc/charge_look()
	charge_timer = null
	settle_charge()

/// Returns what charges it now, for its window.
/obj/structure/print_loom/proc/charging_from()
	var/sun = sun_share_at(src)
	var/list/words = list()
	if (near_lander())
		words += "the lander"
	if (sun > 0)
		words += "the sun ([round(100 * sun)]%)"
	return words.len ? capitalize(jointext(words, " and ")) : "Nothing: no sun and no lander close by"

// ---------------------------------------------------------------- feeding it

/// Returns how much more of kind ("grit" or "metal") fits.
/obj/structure/print_loom/proc/feed_room(kind)
	return kind == "metal" ? LOOM_METAL_MAX - metal : LOOM_GRIT_MAX - grit

/// Adds amount of kind ("grit" or "metal") to the hoppers and gets a waiting print going.
/obj/structure/print_loom/proc/add_feed(kind, amount)
	if (kind == "metal")
		metal = min(LOOM_METAL_MAX, metal + amount)
	else
		grit = min(LOOM_GRIT_MAX, grit + amount)
	if (waits_for)
		wake()

/// Feeds as much of item I as fits. Returns how much feed that made, or 0.
/obj/structure/print_loom/proc/feed(obj/item/I)
	var/list/what = loom_feed_of(I)
	if (!what)
		return 0
	var/count = min(istype(I, /obj/item/stack) || I.loose_pile_max ? I.amount : 1, round(feed_room(what[1]) / what[2]))
	if (count < 1)
		return 0
	var/obj/item/stack/S = I
	if (istype(S))
		S.use(count)
	else
		count = I.loose_pile_use(count)
	add_feed(what[1], count * what[2])
	return count * what[2]

/// Melts one printed piece down again. Returns TRUE when it was taken.
/obj/structure/print_loom/proc/take_back(obj/item/stack/printed/P)
	if (!istype(P) || P.melt_back_refusal())
		return FALSE
	var/list/pieces = loom_pieces()
	for (var/id in pieces)
		var/list/piece = pieces[id]
		if (piece[LOOM_PATH] != P.type)
			continue
		var/some_grit = piece[LOOM_GRIT] / piece[LOOM_COUNT]
		var/some_metal = piece[LOOM_METAL] / piece[LOOM_COUNT]
		if (feed_room("grit") < some_grit || feed_room("metal") < some_metal || !P.use(1))
			return FALSE
		add_feed("grit", some_grit)
		add_feed("metal", some_metal)
		return TRUE
	return FALSE

/// Electrically sinters copper ore into copper sheets using Loom battery power (zero combustion needed).
/obj/structure/print_loom/proc/sinter_copper(obj/item/stack/ore/copper/C, mob/user)
	settle_charge()
	var/batch = min(C.amount, 4, round(charge / LOOM_SINTER_POWER))
	if (batch < 1)
		to_chat(user, SPAN_WARNING("\The [src] needs more battery charge to sinter copper ore."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts sintering copper ore in \the [src]."), SPAN_NOTICE("You start sintering [batch] copper ore in \the [src]..."))
	if (!do_after(user, LOOM_SINTER_TIME, src) || QDELETED(src) || QDELETED(C) || user.get_active_hand() != C || !unfolded)
		return
	settle_charge()
	batch = min(C.amount, 4, round(charge / LOOM_SINTER_POWER))
	if (batch < 1 || !C.use(batch))
		to_chat(user, SPAN_WARNING("\The [src] needs more battery charge to finish sintering."))
		return
	charge = max(0, charge - batch * LOOM_SINTER_POWER)
	keep_charging()
	var/turf/drop = out_turf()
	var/obj/item/stack/material/copper/existing = storey_locate(/obj/item/stack/material/copper, drop, src)
	if (existing && existing.amount + batch <= existing.max_amount)
		existing.amount += batch
		existing.update_icon()
	else
		new /obj/item/stack/material/copper(drop, batch, FALSE)
	playsound(loc, 'sound/machines/printer.ogg', 30, TRUE)
	to_chat(user, SPAN_NOTICE("\The [src] sinters [batch] copper sheet\s."))

/// Returns ground beside it that a shovel can dig, or null.
/obj/structure/print_loom/proc/dig_site()
	for (var/turf/T in range(1, src))
		if (T.density || istype(T, /turf/floor/printed) || is_liquid_water(T))
			continue
		if (T.barren_open_ground() || istype(T, /turf/floor/dirt) || istype(T, /turf/floor/beach/sand))
			return T
	return null

/// Has user shovel ground from beside it into the hopper with W until it is full or they stop.
/obj/structure/print_loom/proc/dig_with(obj/item/W, mob/user)
	if (!dig_site())
		to_chat(user, SPAN_WARNING("There is no loose ground beside \the [src] to dig."))
		return
	if (feed_room("grit") < LOOM_SHOVEL_GRIT)
		to_chat(user, SPAN_NOTICE("The grit hopper is full."))
		return
	user.visible_message(SPAN_NOTICE("[user] starts shovelling grit into \the [src]."), SPAN_NOTICE("You start shovelling grit into \the [src]..."))
	while (feed_room("grit") >= LOOM_SHOVEL_GRIT)
		if (!do_after(user, work_delay(user, LOOM_SHOVEL_TIME, WORK_SHIFT, W), src) || QDELETED(src) || QDELETED(W) || user.get_active_hand() != W || !unfolded || !dig_site())
			return
		add_feed("grit", LOOM_SHOVEL_GRIT)
		playsound(loc, 'sound/effects/shovelling.ogg', 40, TRUE)
	to_chat(user, SPAN_NOTICE("The grit hopper is full."))

/obj/structure/print_loom/attackby(obj/item/W, mob/user)
	var/shovel = is_tool(W, TOOL_SHOVEL)
	var/copper = istype(W, /obj/item/stack/ore/copper)
	var/list/what = loom_feed_of(W)
	if (!shovel && !copper && !what && !istype(W, /obj/item/stack/printed))
		return ..()
	if (!unfolded)
		to_chat(user, SPAN_WARNING("Unfold \the [src] first."))
		return TRUE
	if (shovel)
		dig_with(W, user)
	else if (copper)
		sinter_copper(W, user)
	else if (what)
		var/fed = feed(W)
		if (fed)
			playsound(loc, 'sound/effects/shovelling.ogg', 40, TRUE)
			to_chat(user, SPAN_NOTICE("You feed \the [src] [round(fed)] [what[1]]."))
		else
			to_chat(user, SPAN_NOTICE("The [what[1]] hopper is full."))
	else
		var/obj/item/stack/printed/P = W
		var/why = P.melt_back_refusal()
		if (why)
			to_chat(user, SPAN_WARNING(why))
			return TRUE
		var/piece = "[W]"
		if (take_back(W))
			to_chat(user, SPAN_NOTICE("\The [src] melts the [piece] down again."))
		else
			to_chat(user, SPAN_NOTICE("There is no room for it in the hoppers."))
	return TRUE

// ---------------------------------------------------------------- printing

/// Adds one batch of piece or utility id to the queue. Returns FALSE when it cannot.
/obj/structure/print_loom/proc/order(id)
	if (!unfolded || folding || queue.len >= LOOM_QUEUE_MAX || !loom_catalog(id))
		return FALSE
	queue += id
	wake()
	return TRUE

/// Adds every batch of a room of three by three tiles inside to the queue. Returns FALSE when there is no space for them.
/obj/structure/print_loom/proc/order_room()
	var/list/batches = loom_room_batches()
	if (!unfolded || folding || queue.len + batches.len > LOOM_QUEUE_MAX)
		return FALSE
	queue += batches
	wake()
	return TRUE

/// Takes a batch of piece id out of the queue: number n, or the nearest one before it when the queue has moved up since. Returns FALSE when there is none.
/obj/structure/print_loom/proc/cancel(n, id)
	if (!isnum(n) || n < 1 || n != round(n))
		return FALSE
	n = min(n, queue.len)
	while (n && queue[n] != id)
		n--
	if (!n)
		return FALSE
	queue.Cut(n, n + 1)
	wake()
	return TRUE

/// Cancels the batch currently printing, refunding the unprinted share of its feed so the Loom can be folded or reused.
/obj/structure/print_loom/proc/abort_print()
	if (!printing)
		return FALSE
	var/list/piece = loom_catalog(printing)
	if (piece)
		var/share = clamp((LOOM_LAYERS - layers) / LOOM_LAYERS, 0, 1)
		var/back_grit = round(piece[LOOM_GRIT] * share)
		var/back_metal = round(piece[LOOM_METAL] * share)
		if (back_grit > 0)
			grit = min(LOOM_GRIT_MAX, grit + back_grit)
		if (back_metal > 0)
			metal = min(LOOM_METAL_MAX, metal + back_metal)
	stop_steps()
	printing = null
	layers = 0
	waits_for = null
	show_rising()
	wake()
	return TRUE

/// Stops the timer of the next layer.
/obj/structure/print_loom/proc/stop_steps()
	if (step_timer)
		deltimer(step_timer)
		step_timer = null

/// Looks at once whether there is something to print, and goes on with it.
/obj/structure/print_loom/proc/wake()
	if (step_timer && !waits_for)
		return // it is on its way
	stop_steps()
	if (!unfolded || QDELETED(src))
		return
	if (!printing && !next_batch())
		if (queue.len)
			step_later(LOOM_WAIT)
		return
	step_later(layer_time())

/// Has the next layer laid in delay.
/obj/structure/print_loom/proc/step_later(delay)
	stop_steps()
	step_timer = addtimer(CALLBACK(src, PROC_REF(next_layer)), delay, TIMER_STOPPABLE)

/// Returns how long one layer of the batch in hand takes, in deciseconds.
/obj/structure/print_loom/proc/layer_time()
	var/list/piece = loom_catalog(printing)
	return piece[LOOM_SECONDS] * 10 / LOOM_LAYERS

/// Notes what the print waits for ("grit", "metal", "power" or null) and says so when that is new.
/obj/structure/print_loom/proc/wait_for(what)
	if (waits_for == what)
		return
	waits_for = what
	if (what)
		visible_message(SPAN_WARNING("\The [src] stops: [what == "power" ? "its battery is flat" : "it needs more [what]"]."))

/// Pays for the first batch in the queue and takes it in hand. Returns FALSE when there is none or its feed is short.
/obj/structure/print_loom/proc/next_batch()
	if (!queue.len)
		wait_for(null)
		return FALSE
	var/list/piece = loom_catalog(queue[1])
	if (!piece)
		queue.Cut(1, 2)
		return next_batch()
	if (grit < piece[LOOM_GRIT] || metal < piece[LOOM_METAL])
		wait_for(grit < piece[LOOM_GRIT] ? "grit" : "metal")
		return FALSE
	wait_for(null)
	grit -= piece[LOOM_GRIT]
	metal -= piece[LOOM_METAL]
	printing = queue[1]
	queue.Cut(1, 2)
	layers = 0
	show_rising()
	playsound(loc, 'sound/machines/printer.ogg', 25, TRUE)
	return TRUE

/// Lays one layer of the batch in hand, sets the pieces down when it was the last, and goes on.
/obj/structure/print_loom/proc/next_layer()
	step_timer = null
	if (QDELETED(src) || !unfolded)
		return
	if (!printing)
		wake()
		return
	settle_charge()
	var/used = layer_time() / 10
	if (charge < used)
		wait_for("power")
		step_later(LOOM_WAIT)
		return
	wait_for(null)
	charge -= used
	keep_charging()
	layers++
	if (layers >= LOOM_LAYERS)
		finish()
		wake()
		return
	show_rising()
	step_later(layer_time())

/// Sets the finished batch down in front of it, merging into a matching stack when room allows. Returns the output item.
/obj/structure/print_loom/proc/finish()
	var/list/piece = loom_catalog(printing)
	printing = null
	layers = 0
	show_rising()
	var/path = piece[LOOM_PATH]
	var/count = piece[LOOM_COUNT]
	var/turf/drop = out_turf()
	if (ispath(path, /obj/item/stack))
		for (var/obj/item/stack/S in storey_contents(drop, src))
			if (S.type == path && S.can_stack && S.amount + count <= S.max_amount)
				S.amount += count
				S.update_icon()
				return S
		return new path(drop, count)
	. = null
	for (var/i in 1 to count)
		. = new path(drop)
	return .

/// Returns where finished pieces go: the tile in front, or another clear one beside it.
/obj/structure/print_loom/proc/out_turf()
	for (var/d in list(dir, turn(dir, 45), turn(dir, -45), turn(dir, 90), turn(dir, -90), turn(dir, 180)))
		var/turf/T = get_step(src, d)
		if (!T || T.density)
			continue
		var/blocked = FALSE
		for (var/obj/O in storey_contents(T, src))
			if (O.density)
				blocked = TRUE
				break
		if (!blocked)
			return T
	return get_turf(src)

/// Shows the batch in hand as high as it is now, or nothing.
/obj/structure/print_loom/proc/show_rising()
	if (!printing || !isturf(loc))
		if (rising)
			qdel(rising)
			rising = null
		return
	if (QDELETED(rising))
		rising = new(loc)
	var/list/piece = loom_catalog(printing)
	var/rise_kind = (piece && length(piece) >= LOOM_RISE) ? piece[LOOM_RISE] : printing
	rising.icon_state = "rise_[rise_kind]_[clamp(layers, 0, LOOM_LAYERS - 1)]"

/// The piece that rises under a Loom's arch while it prints.
/obj/effect/effect/loom_print
	name = "print"
	icon = 'icons/obj/loom.dmi'
	icon_state = "rise_wall_0"
	pixel_x = -16
	layer = OBJ_LAYER + 0.02
	anchored = TRUE

// The Loom makes another one when it goes on.
/obj/effect/effect/loom_print/after_load()
	..()
	qdel(src)

// ---------------------------------------------------------------- its window

/obj/structure/print_loom/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	open_panel(user, name, 460, 560, sections(), ui = ui, force_open = force_open, auto_update = TRUE)

/// Returns the sections of its window (Feed, Print, Queue).
/obj/structure/print_loom/proc/sections()
	settle_charge()
	var/list/catalog = ui_tab == "outpost" ? loom_utilities() : loom_pieces()
	. = list()
	. += list(panel_section("Feed", rows = list(
		panel_row("Grit", "[round(grit)] of [LOOM_GRIT_MAX]", grit > 0 ? "good" : "warn"),
		panel_row("Metal", "[round(metal)] of [LOOM_METAL_MAX]", metal > 0 ? "good" : "warn"),
		panel_row("Battery", "[round(100 * charge / LOOM_BATTERY)]%", charge > LOOM_BATTERY * 0.1 ? "good" : "bad"),
		panel_row("Charged by", charging_from(), "muted")),
		buttons = list(panel_button(lander_draw ? "Lander draw: On" : "Lander draw: Off", "lander_draw", selected = lander_draw))))
	var/list/rows = list()
	for (var/id in catalog)
		var/list/piece = catalog[id]
		var/list/parts = list()
		if (piece[LOOM_GRIT])
			parts += "[piece[LOOM_GRIT]] grit"
		if (piece[LOOM_METAL])
			parts += "[piece[LOOM_METAL]] metal"
		parts += "[piece[LOOM_SECONDS]] seconds"
		var/cost = jointext(parts, ", ")
		rows += list(panel_row("[piece[LOOM_NAME]][piece[LOOM_COUNT] > 1 ? " x[piece[LOOM_COUNT]]" : ""]", cost, null, list(panel_button("Print", "print", id, disabled = queue.len >= LOOM_QUEUE_MAX))))
	var/list/print_buttons = list(
		panel_button("Building", "tab", "build", selected = ui_tab != "outpost"),
		panel_button("Outpost & refining", "tab", "outpost", selected = ui_tab == "outpost"))
	if (ui_tab != "outpost")
		print_buttons += list(panel_button("Whole room (3 by 3 inside)", "room", disabled = queue.len + length(loom_room_batches()) > LOOM_QUEUE_MAX))
	. += list(panel_section("Print", rows = rows, buttons = print_buttons))
	rows = list()
	if (printing)
		var/list/active_piece = loom_catalog(printing)
		var/active_name = active_piece ? active_piece[LOOM_NAME] : printing
		rows += list(panel_row(active_name, waits_for == "power" ? "Waiting for power" : "[round(100 * layers / LOOM_LAYERS)]%", waits_for ? "warn" : "progress", list(panel_button("Abort", "abort"))))
	for (var/n in 1 to queue.len)
		var/list/piece = loom_catalog(queue[n])
		if (piece)
			rows += list(panel_row(piece[LOOM_NAME], n == 1 && waits_for && !printing ? "Waiting for [waits_for]" : "In line", n == 1 && waits_for && !printing ? "warn" : "muted", list(panel_button("Cancel", "cancel", "[n] [queue[n]]"))))
	. += list(panel_section("Queue", rows = rows, empty = "Nothing to print.", buttons = list(panel_button("Clear the queue", "clear", disabled = !queue.len), panel_button("Fold up", "fold", disabled = printing || queue.len))))

/obj/structure/print_loom/ui_actions(ui_key)
	return list("print", "room", "cancel", "abort", "clear", "fold", "tab", "lander_draw")

/obj/structure/print_loom/ui_act(action, list/params, mob/viewer, datum/nanoui/ui)
	if (!ishuman(viewer) || viewer.incapacitated() || !within_reach(viewer, src))
		return TRUE
	var/value = params ? params["value"] : null
	switch (action)
		if ("print")
			order(value)
		if ("room")
			order_room()
		if ("cancel")
			var/list/which = splittext("[value]", " ")
			if (which.len == 2)
				cancel(text2num(which[1]), which[2])
		if ("abort")
			abort_print()
		if ("clear")
			queue.Cut()
			wake()
		if ("fold")
			fold_by(viewer)
		if ("tab")
			ui_tab = value == "outpost" ? "outpost" : "build"
		if ("lander_draw")
			settle_charge()
			lander_draw = !lander_draw
		else
			return ..()
	if (GLOB.nanomanager)
		GLOB.nanomanager.update_uis(src)
	return TRUE

#undef LOOM_CHARGE_LOOK
#undef LOOM_NAME
#undef LOOM_PATH
#undef LOOM_COUNT
#undef LOOM_GRIT
#undef LOOM_METAL
#undef LOOM_SECONDS
#undef LOOM_RISE
#undef LOOM_GRIT_MAX
#undef LOOM_METAL_MAX
#undef LOOM_BATTERY
#undef LOOM_SUN_GAIN
#undef LOOM_LANDER_GAIN
#undef LOOM_LANDER_REACH
#undef LOOM_LANDER_KEEP
#undef LOOM_LAYERS
#undef LOOM_WAIT
#undef LOOM_FOLD_TIME
#undef LOOM_QUEUE_MAX
#undef LOOM_SHOVEL_TIME
#undef LOOM_SHOVEL_GRIT
#undef LOOM_SINTER_TIME
#undef LOOM_SINTER_POWER
