// Light fixtures (Val, 2026-12-13): ceiling, wall, floor, table and handheld
// lights for every era. Plan: https://claude.ai/artifact/L5AyMsJV1QeD5KhvoYdXd8
//
// One fixture type handles where a light hangs and what it burns:
// - mount: a ceiling light is built under a roof or indoors, draws above
//   people and lights the widest circle; a wall light is built facing a wall
//   beside it and draws against that wall (its sprite has a state per wall
//   side); a floor light is a free-standing stand. None of them block the tile.
// - fuel: candle fixtures hold real candles (/obj/item/weapon/flame/candle)
//   that burn down and leave their stubs; oil fixtures hold a reservoir filled
//   like a lantern (light_fuel.dm).
// Table lights (candlestick, candelabrum) are items holding candles the same
// way; the clay oil lamp and rushlight are lanterns (lantern.dm).
//
// Burning runs on one timer per lit light, once a minute, and stops when the
// light goes out. Nothing scans or ticks while a light is dark.

#define LIGHT_FIXTURE_TICK (60 SECONDS)
#define LIGHT_FIXTURE_TICK_SECONDS 60

///////////////////////
// SHARED CANDLE CODE //
///////////////////////

/// Number of candles held directly in holder.
/proc/light_holder_candles(atom/holder)
	. = 0
	for (var/obj/item/weapon/flame/candle/C in holder)
		.++

/// Puts candle C into holder for user, out of the candle's own processing. Returns TRUE when it went in.
/proc/light_holder_insert_candle(obj/holder, obj/item/weapon/flame/candle/C, mob/user, slots, holder_lit)
	if (light_holder_candles(holder) >= slots)
		to_chat(user, SPAN_WARNING("\The [holder] has no room for another candle."))
		return FALSE
	if (user && !user.unEquip(C, FALSE, holder))
		return FALSE
	C.forceMove(holder)
	// The holder burns its candles itself; a candle in a dark holder goes out.
	processing_objects -= C
	C.set_light(0)
	C.lit = holder_lit ? TRUE : FALSE
	C.pixel_x = 0
	C.pixel_y = 0
	C.update_icon()
	holder.update_icon()
	if (user)
		to_chat(user, SPAN_NOTICE("You fit \the [C] into \the [holder]."))
	return TRUE

/// Takes the last candle out of holder into user's hands. Returns the candle or null.
/proc/light_holder_remove_candle(atom/holder, mob/user)
	var/obj/item/weapon/flame/candle/last = null
	for (var/obj/item/weapon/flame/candle/C in holder)
		last = C
	if (!last)
		return null
	last.forceMove(get_turf(holder))
	if (last.lit)
		last.set_light(CANDLE_LUM)
		processing_objects |= last
	last.update_icon()
	if (user)
		user.put_in_hands(last)
		to_chat(user, SPAN_NOTICE("You take \the [last] out of \the [holder]."))
	return last

/// Lights or puts out every candle in holder.
/proc/light_holder_set_candles(atom/holder, lit)
	for (var/obj/item/weapon/flame/candle/C in holder)
		C.lit = lit ? TRUE : FALSE
		C.update_icon()

/// Burns seconds of wax from every candle in holder; spent candles leave their stubs at the holder's turf. Returns the candles left.
/proc/light_holder_burn_candles(atom/holder, seconds)
	var/turf/T = get_turf(holder)
	. = 0
	for (var/obj/item/weapon/flame/candle/C in holder)
		C.wax = max(0, C.wax - seconds / 2)
		if (C.wax <= 0)
			if (T)
				C.forceMove(T)
				C.create_candle_remains()
			qdel(C)
			continue
		C.update_icon()
		.++

/// Drops every candle in holder onto its turf, still burning if they were lit.
/proc/light_holder_spill_candles(atom/holder)
	var/turf/T = get_turf(holder)
	for (var/obj/item/weapon/flame/candle/C in holder)
		if (!T)
			qdel(C)
			continue
		C.forceMove(T)
		if (C.lit)
			C.set_light(CANDLE_LUM)
			processing_objects |= C

/// Light range for count lit candles in a holder that is full at slots and full_range.
/proc/light_holder_range(count, slots, full_range)
	if (count <= 0 || slots <= 0)
		return 0
	return clamp(round(full_range * count / slots + 0.5), min(CANDLE_LUM, full_range), full_range)

/// TRUE when turf T has a roof or ceiling above it for a ceiling light.
/proc/light_fixture_ceiling_over(turf/T)
	if (!istype(T))
		return FALSE
	if (locate(/obj/roof) in T)
		return TRUE
	var/area/A = get_area(T)
	return A && A.location == AREA_INSIDE

/////////////
// FIXTURE //
/////////////

/obj/structure/light_fixture
	name = "light fixture"
	desc = "A fixed light."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "candle_sconce_empty"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	flammable = FALSE
	not_movable = FALSE
	not_disassemblable = FALSE
	crushable = FALSE
	layer = 3.2
	light_color = "#E09D37"
	/// Where it hangs: "ceiling", "wall" or "floor".
	var/mount = "floor"
	/// Icon state stem; "_on" is added lit and "_empty" for a candle fixture with no candles.
	var/base_state = "candle_sconce"
	var/lit = FALSE
	/// Light range when lit and full.
	var/lit_range = 4
	/// Candles it holds; 0 for an oil fixture.
	var/candle_slots = 0
	/// Seconds of oil light left, and the reservoir size.
	var/fuel = 0
	var/max_fuel = 0
	/// Reagent id = seconds of light per unit, for an oil fixture.
	var/list/refuel_reagents = null
	var/tmp/burn_timer = null

/obj/structure/light_fixture/New()
	..()
	if (mount == "ceiling")
		layer = LIGHT_FIXTURE_CEILING_LAYER
		alpha = LIGHT_FIXTURE_CEILING_ALPHA
	if (mount != "floor")
		not_movable = TRUE // hung up: a hammer takes it down, a wrench does nothing
	update_icon()

/obj/structure/light_fixture/persistence_runtime_var(key)
	return key == "burn_timer" || ..()

/obj/structure/light_fixture/after_load()
	..()
	if (lit)
		start_burning()
	update_icon()

/obj/structure/light_fixture/Destroy()
	stop_burning()
	light_holder_spill_candles(src)
	return ..()

/obj/structure/light_fixture/is_open_flame()
	return lit

/obj/structure/light_fixture/update_icon()
	if (lit)
		icon_state = "[base_state]_on"
	else if (candle_slots && !light_holder_candles(src))
		icon_state = "[base_state]_empty"
	else
		icon_state = base_state

/// TRUE when the fixture has something to burn.
/obj/structure/light_fixture/proc/has_fuel()
	return candle_slots ? light_holder_candles(src) > 0 : fuel > 0

/// Sets the light this fixture gives from its fuel.
/obj/structure/light_fixture/proc/update_fixture_light()
	if (!lit)
		set_light(0)
	else if (candle_slots)
		set_light(light_holder_range(light_holder_candles(src), candle_slots, lit_range), 1, light_color)
	else
		set_light(lit_range, 1, light_color)
	update_icon()

/// Starts the burn timer.
/obj/structure/light_fixture/proc/start_burning()
	stop_burning()
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), LIGHT_FIXTURE_TICK, TIMER_STOPPABLE | TIMER_LOOP)
	update_fixture_light()

/// Stops the burn timer.
/obj/structure/light_fixture/proc/stop_burning()
	if (burn_timer)
		deltimer(burn_timer)
		burn_timer = null

/// Lights the fixture. Returns FALSE when it has nothing to burn.
/obj/structure/light_fixture/proc/light_up()
	if (lit)
		return TRUE
	if (!has_fuel())
		return FALSE
	lit = TRUE
	if (candle_slots)
		light_holder_set_candles(src, TRUE)
	start_burning()
	return TRUE

/// Puts the fixture out.
/obj/structure/light_fixture/proc/put_out()
	lit = FALSE
	stop_burning()
	if (candle_slots)
		light_holder_set_candles(src, FALSE)
	update_fixture_light()

/// Burns one minute of fuel and goes out when it is spent.
/obj/structure/light_fixture/proc/burn_tick()
	if (!lit)
		stop_burning()
		return
	if (candle_slots)
		if (light_holder_burn_candles(src, LIGHT_FIXTURE_TICK_SECONDS) <= 0)
			visible_message(SPAN_NOTICE("The last candle in \the [src] gutters out."))
			put_out()
			return
	else
		fuel = max(0, fuel - LIGHT_FIXTURE_TICK_SECONDS)
		if (fuel <= 0)
			visible_message(SPAN_NOTICE("\The [src] runs dry and goes out."))
			put_out()
			return
	update_fixture_light()

/obj/structure/light_fixture/examine(mob/user)
	..()
	if (candle_slots)
		to_chat(user, "It holds [light_holder_candles(src)] of [candle_slots] candle\s. [lit ? "They are burning." : "Light it with a flame."]")
	else if (max_fuel)
		to_chat(user, "Oil: about [round(100 * max(0, fuel) / max_fuel)]%. Fill it with [light_fuel_names(refuel_reagents)]. [lit ? "It is burning." : "Light it with a flame."]")
	if (lit)
		to_chat(user, "An empty hand puts it out.")

/obj/structure/light_fixture/attackby(obj/item/W, mob/user)
	if (candle_slots && istype(W, /obj/item/weapon/flame/candle))
		var/obj/item/weapon/flame/candle/C = W
		var/was_lit = C.lit
		if (light_holder_insert_candle(src, C, user, candle_slots, lit))
			if (was_lit && !lit)
				light_up()
			update_fixture_light()
		return TRUE
	if (refuel_reagents && istype(W, /obj/item/weapon/reagent_containers))
		refuel_from(W, user)
		return TRUE
	if (isflamesource(W))
		if (lit)
			to_chat(user, SPAN_NOTICE("\The [src] is already burning."))
		else if (light_up())
			user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You light \the [src] from \the [W]."))
		else
			to_chat(user, SPAN_WARNING(candle_slots ? "\The [src] has no candles in it." : "\The [src] has no oil in it."))
		return TRUE
	return ..()

/obj/structure/light_fixture/attack_hand(mob/user)
	if (lit)
		put_out()
		user.visible_message(SPAN_NOTICE("[user] puts out \the [src]."), SPAN_NOTICE("You put out \the [src]."))
		return
	if (candle_slots && light_holder_candles(src))
		light_holder_remove_candle(src, user)
		update_icon()
		return
	..()

/// Fills the reservoir from container C for user. Returns the seconds of light added.
/obj/structure/light_fixture/proc/refuel_from(obj/item/weapon/reagent_containers/C, mob/user)
	if (fuel >= max_fuel)
		to_chat(user, "\The [src] is already full.")
		return 0
	var/list/result = light_fuel_from_container(C, refuel_reagents, max_fuel - max(0, fuel))
	if (!result)
		to_chat(user, SPAN_WARNING(light_fuel_lid_on(C) ? "Take the lid off \the [C] first." : "\The [src] burns [light_fuel_names(refuel_reagents)]; \the [C] has none."))
		return 0
	fuel = min(max_fuel, max(0, fuel) + result[1])
	to_chat(user, SPAN_NOTICE("You fill \the [src] with [lowertext(result[2])]."))
	return result[1]

// Ceiling lights need a roof or ceiling over the builder; wall lights and
// light switches need a wall in front of the builder, which becomes the wall
// they hang on.
/datum/craft_guard/light_fixture_mount
	order = 90
	after_wait = TRUE

/datum/craft_guard/light_fixture_mount/refusal(mob/living/human/H, datum/stack_recipe/R, phase)
	if (ispath(R.result_type, /obj/structure/light_switch) && phase != CRAFT_GUARD_MENU) // light_switches.dm
		return wall_mount_is_wall(get_step(get_turf(H), H.dir), storey_of(H)) ? null : "Face the wall you want to put it on."
	if (!ispath(R.result_type, /obj/structure/light_fixture) || phase == CRAFT_GUARD_MENU)
		return null
	var/obj/structure/light_fixture/F = R.result_type
	var/fixture_mount = initial(F.mount)
	var/turf/T = get_turf(H)
	if (fixture_mount == "ceiling" && !light_fixture_ceiling_over(T))
		return "A ceiling light needs a roof or ceiling over where you stand."
	if (fixture_mount == "wall" && !wall_mount_is_wall(get_step(T, H.dir), storey_of(H)))
		return "Face the wall you want to hang it on."
	return null

/////////////////////////
// STONE AGE (era 0)   //
/////////////////////////

/obj/structure/light_fixture/hanging_fat_lamp
	name = "hanging fat lamp"
	desc = "A hollowed stone dish of animal fat with a moss wick, hung from the roof on a cord. Fill it with fat or oil and light it with a flame."
	icon_state = "hanging_fat_lamp"
	base_state = "hanging_fat_lamp"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 4
	max_fuel = 3600
	refuel_reagents = list("lard" = 180, "fat_oil" = 360, "olive_oil" = 360, "cornoil" = 360, "sunflower_oil" = 360, "linseed_oil" = 360)

///////////////////////////////
// BRONZE AGE / CLASSICAL (1) //
///////////////////////////////

/obj/structure/light_fixture/hanging_bronze_lamp
	name = "hanging bronze lamp"
	desc = "A bronze oil lamp with several nozzles, hung from the ceiling on chains. Fill it with oil and light it with a flame."
	icon_state = "hanging_bronze_lamp"
	base_state = "hanging_bronze_lamp"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 6
	max_fuel = 5400
	refuel_reagents = list("olive_oil" = 240, "fat_oil" = 240, "cornoil" = 240, "sunflower_oil" = 240, "linseed_oil" = 240, "kerosene" = 360, "lard" = 120)

/obj/structure/light_fixture/wall_oil_lamp
	name = "wall lamp bracket"
	desc = "A clay oil lamp sitting on a bracket fixed to the wall. Fill it with oil and light it with a flame."
	icon_state = "wall_oil_lamp"
	base_state = "wall_oil_lamp"
	mount = "wall"
	lit_range = 4
	max_fuel = 3600
	refuel_reagents = list("olive_oil" = 240, "fat_oil" = 240, "cornoil" = 240, "sunflower_oil" = 240, "linseed_oil" = 240, "kerosene" = 360, "lard" = 120)

/obj/structure/light_fixture/bronze_lampstand
	name = "bronze lampstand"
	desc = "A tall bronze stand with an oil lamp on top, to light a room from its corner. Fill it with oil and light it with a flame."
	icon_state = "bronze_lampstand"
	base_state = "bronze_lampstand"
	mount = "floor"
	lit_range = 5
	max_fuel = 3600
	refuel_reagents = list("olive_oil" = 240, "fat_oil" = 240, "cornoil" = 240, "sunflower_oil" = 240, "linseed_oil" = 240, "kerosene" = 360, "lard" = 120)

/////////////////////
// MIDDLE AGES (2) //
/////////////////////

/obj/structure/light_fixture/candle_wheel
	name = "iron candle wheel"
	desc = "An iron hoop hung from the ceiling on a chain, with spikes for six candles."
	icon_state = "candle_wheel_empty"
	base_state = "candle_wheel"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	candle_slots = 6
	lit_range = 7

/obj/structure/light_fixture/candle_sconce
	name = "candle sconce"
	desc = "An iron back plate fixed to the wall, with a cup for one candle."
	icon_state = "candle_sconce_empty"
	base_state = "candle_sconce"
	mount = "wall"
	candle_slots = 1
	lit_range = 3

/obj/structure/light_fixture/pricket_stand
	name = "pricket stand"
	desc = "A standing iron stand with spikes for three candles."
	icon_state = "pricket_stand_empty"
	base_state = "pricket_stand"
	mount = "floor"
	candle_slots = 3
	lit_range = 5

///////////////////////
// IMPERIAL AGE (3)  //
///////////////////////

/obj/structure/light_fixture/crystal_chandelier
	name = "crystal chandelier"
	desc = "A brass chandelier hung with cut glass drops, holding twelve candles. The glass throws the light around the whole room."
	icon_state = "crystal_chandelier_empty"
	base_state = "crystal_chandelier"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	candle_slots = 12
	lit_range = 9
	light_color = "#F2C27A"

/obj/structure/light_fixture/mirror_sconce
	name = "mirrored sconce"
	desc = "A wall sconce with a mirror behind two candles in glass chimneys, which throws back their light."
	icon_state = "mirror_sconce_empty"
	base_state = "mirror_sconce"
	mount = "wall"
	candle_slots = 2
	lit_range = 5
	light_color = "#F2C27A"

/obj/structure/light_fixture/floor_candelabrum
	name = "floor candelabrum"
	desc = "A tall brass candelabrum standing on the floor, with five branches for candles."
	icon_state = "floor_candelabrum_empty"
	base_state = "floor_candelabrum"
	mount = "floor"
	candle_slots = 5
	lit_range = 6
	light_color = "#F2C27A"

//////////////////////////
// TABLE CANDLE HOLDERS //
//////////////////////////

/obj/item/candle_holder
	name = "candlestick"
	desc = "An iron candlestick for one candle. Light it with a flame; alt-click to take the candle out."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "candlestick_empty"
	item_state = "candle1"
	w_class = ITEM_SIZE_SMALL
	flammable = FALSE
	value = 3
	light_color = "#E09D37"
	var/base_state = "candlestick"
	var/candle_slots = 1
	var/lit_range = 3
	var/lit = FALSE
	var/tmp/burn_timer = null

/obj/item/candle_holder/New()
	..()
	update_icon()

/obj/item/candle_holder/persistence_runtime_var(key)
	return key == "burn_timer" || ..()

/obj/item/candle_holder/after_load()
	..()
	if (lit)
		start_burning()
	update_icon()

/obj/item/candle_holder/Destroy()
	stop_burning()
	light_holder_spill_candles(src)
	return ..()

/obj/item/candle_holder/is_open_flame()
	return lit

/obj/item/candle_holder/update_icon()
	if (lit)
		icon_state = "[base_state]_on"
	else if (!light_holder_candles(src))
		icon_state = "[base_state]_empty"
	else
		icon_state = base_state

/obj/item/candle_holder/examine(mob/user)
	..()
	to_chat(user, "It holds [light_holder_candles(src)] of [candle_slots] candle\s.")

/// Sets the holder's light from its lit candles.
/obj/item/candle_holder/proc/update_holder_light()
	set_light(lit ? light_holder_range(light_holder_candles(src), candle_slots, lit_range) : 0, 1, light_color)
	update_icon()

/// Starts the burn timer.
/obj/item/candle_holder/proc/start_burning()
	stop_burning()
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), LIGHT_FIXTURE_TICK, TIMER_STOPPABLE | TIMER_LOOP)
	update_holder_light()

/// Stops the burn timer.
/obj/item/candle_holder/proc/stop_burning()
	if (burn_timer)
		deltimer(burn_timer)
		burn_timer = null

/// Lights the candles. Returns FALSE when there are none.
/obj/item/candle_holder/proc/light_up()
	if (lit)
		return TRUE
	if (!light_holder_candles(src))
		return FALSE
	lit = TRUE
	light_holder_set_candles(src, TRUE)
	start_burning()
	return TRUE

/// Puts the candles out.
/obj/item/candle_holder/proc/put_out()
	lit = FALSE
	stop_burning()
	light_holder_set_candles(src, FALSE)
	update_holder_light()

/// Burns one minute of wax and goes out when the candles are spent.
/obj/item/candle_holder/proc/burn_tick()
	if (!lit)
		stop_burning()
		return
	if (light_holder_burn_candles(src, LIGHT_FIXTURE_TICK_SECONDS) <= 0)
		visible_message(SPAN_NOTICE("The last candle in \the [src] gutters out."))
		put_out()
		return
	update_holder_light()

/obj/item/candle_holder/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/weapon/flame/candle))
		var/obj/item/weapon/flame/candle/C = W
		var/was_lit = C.lit
		if (light_holder_insert_candle(src, C, user, candle_slots, lit))
			if (was_lit && !lit)
				light_up()
			update_holder_light()
		return TRUE
	if (isflamesource(W))
		if (lit)
			to_chat(user, SPAN_NOTICE("\The [src] is already burning."))
		else if (light_up())
			user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You light \the [src] from \the [W]."))
		else
			to_chat(user, SPAN_WARNING("\The [src] has no candles in it."))
		return TRUE
	return ..()

/obj/item/candle_holder/attack_self(mob/user)
	if (lit)
		put_out()
		to_chat(user, SPAN_NOTICE("You put out \the [src]."))
		return TRUE
	return ..()

/obj/item/candle_holder/AltClick(mob/user)
	if (!Adjacent(user) || user.incapacitated())
		return ..()
	if (!light_holder_candles(src))
		to_chat(user, SPAN_NOTICE("\The [src] has no candles in it."))
		return TRUE
	var/obj/item/weapon/flame/candle/C = light_holder_remove_candle(src, user)
	if (C && lit && !light_holder_candles(src))
		lit = FALSE
		stop_burning()
	update_holder_light()
	return TRUE

/obj/item/candle_holder/brass_candelabrum
	name = "brass candelabrum"
	desc = "A brass table candelabrum with three branches. Light it with a flame; alt-click to take a candle out."
	icon_state = "brass_candelabrum_empty"
	base_state = "brass_candelabrum"
	candle_slots = 3
	lit_range = 5
	value = 10
	light_color = "#F2C27A"

///////////////////////
// HANDHELD OIL LAMPS //
///////////////////////

/obj/item/flashlight/lantern/clay_oil_lamp
	name = "clay oil lamp"
	desc = "A small fired clay lamp with a spout for the wick. It burns olive oil or other oils with a small, steady flame."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "clay_oil_lamp"
	on_state = "clay_oil_lamp_on"
	off_state = "clay_oil_lamp"
	item_state = "candle1"
	brightness_on = 4
	light_color = "#E09D37"
	slot_flags = 0
	value = 3
	fuel = 0
	max_fuel = 3600
	turn_on_sound = 'sound/effects/woodhit.ogg'
	empty_message = "has no oil in it"
	refuel_reagents = list("olive_oil" = 240, "fat_oil" = 240, "cornoil" = 240, "sunflower_oil" = 240, "linseed_oil" = 240, "kerosene" = 360, "lard" = 120)

/obj/item/flashlight/lantern/clay_oil_lamp/New()
	..()
	flags &= ~CONDUCT

/obj/item/flashlight/lantern/rushlight
	name = "rushlight"
	desc = "A peeled rush dipped in fat, held in a split-stick nip on a wooden block. It gives a small, short-lived light. Dip it in fat or plant oil again to keep it going."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "rushlight"
	on_state = "rushlight_on"
	off_state = "rushlight"
	item_state = "candle1"
	brightness_on = CANDLE_LUM
	light_color = "#E09D37"
	slot_flags = 0
	value = 1
	fuel = 0
	max_fuel = 1200
	turn_on_sound = 'sound/effects/woodhit.ogg'
	empty_message = "has burnt down to the nip"
	refuel_reagents = list("lard" = 120, "fat_oil" = 240, "olive_oil" = 180, "sunflower_oil" = 180, "linseed_oil" = 180, "cornoil" = 180)

#undef LIGHT_FIXTURE_TICK
#undef LIGHT_FIXTURE_TICK_SECONDS
