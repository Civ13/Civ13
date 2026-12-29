// Electric light fixtures (light fixtures phase 4, Val 2026-12-13).
//
// An electric fixture feeds itself from a cable, which can be a hidden run
// (hidden_runs.dm) so that no wire shows:
// - a ceiling or floor light takes the cable on its own tile and storey: a
//   ceiling run above it, a run under the floor, or a buried one;
// - a wall light takes the cable in the wall chase behind it
//   (building_services.dm), or one on its own tile.
// It needs a working bulb of its kind. An empty hand works its switch. Switched
// on, it checks its power on a timer: it goes dark when the grid can't feed it
// and comes back on its own when power returns. Alt-click takes the bulb out
// while it is switched off.
//
// LED lights (phase 5, Consumer Electronics): an LED bulb or tube fits the same
// socket as the old kind and draws a quarter of the power, with a whiter light.
// The LED fixtures come with LEDs fitted.

#define ELECTRIC_LIGHT_CHECK (10 SECONDS)
#define LED_POWER_FACTOR 0.25
#define LED_LIGHT_COLOR "#F4F8FF"

/obj/structure/light_fixture/electric
	name = "electric light"
	desc = "An electric light fed from a cable."
	light_color = "#FFF1D6"
	powerneeded = 1
	/// The bulb type it takes: "lbulb" or "ltube" (/obj/item/lightbulb ltype).
	var/bulb_type = "lbulb"
	/// TRUE while a bulb is fitted.
	var/bulb_fitted = TRUE
	/// TRUE when the fitted bulb is broken.
	var/bulb_broken = FALSE
	/// TRUE when its switch is on; it shines while switched on and powered.
	var/switched_on = FALSE
	/// TRUE when the fitted bulb or tube is an LED.
	var/bulb_led = FALSE

/obj/structure/light_fixture/electric/New()
	..()
	apply_bulb_kind()

/obj/structure/light_fixture/electric/persistence_runtime_var(key)
	return key == "powersource_ref" || key == "lit" || ..()

/obj/structure/light_fixture/electric/after_load()
	..()
	apply_bulb_kind()
	if (switched_on)
		switch_on()

/obj/structure/light_fixture/electric/Destroy()
	release_feed()
	return ..()

/obj/structure/light_fixture/electric/is_open_flame()
	return FALSE

/obj/structure/light_fixture/electric/update_icon()
	if (!bulb_fitted || bulb_broken)
		icon_state = "[base_state]_empty"
	else if (lit)
		icon_state = "[base_state]_on"
	else
		icon_state = base_state

/// Sets its power need and light colour for the kind of bulb fitted: an LED draws a quarter of the power.
/obj/structure/light_fixture/electric/proc/apply_bulb_kind()
	if (bulb_fitted && bulb_led)
		powerneeded = initial(powerneeded) * LED_POWER_FACTOR
		light_color = LED_LIGHT_COLOR
	else
		powerneeded = initial(powerneeded)
		light_color = initial(light_color)

/// Returns the bulb or tube name for messages.
/obj/structure/light_fixture/electric/proc/bulb_name()
	return "[bulb_led ? "LED " : ""][bulb_type == "ltube" ? "light tube" : "lightbulb"]"

/// Returns the cable that feeds this fixture, or null: the wall chase behind a wall light, else a cable on its own tile and storey.
/obj/structure/light_fixture/electric/proc/feed_cable()
	var/my_storey = storey_of(src)
	if (mount == "wall")
		var/atom/W = service_wall_at(get_step(src, dir), my_storey) // multiz/storey_plan_fish.dm: a wall of its storey
		if (W && service_wall_chased(W))
			var/obj/structure/cable/chase = service_wall_cable(W)
			if (chase)
				return chase
	for (var/obj/structure/cable/C in get_turf(src)) // any storey: the storey is checked below
		if (!QDELETED(C) && storey_of(C) == my_storey)
			return C
	return null

/// Connects to the feeding cable. Returns it, or null when none reaches.
/obj/structure/light_fixture/electric/proc/connect_feed()
	var/obj/structure/cable/C = feed_cable()
	if (powersource && powersource != C)
		release_feed()
	if (!C)
		return null
	SET_LAZY(powersource, C)
	if (!(src in C.connections))
		C.connections += src
	return C

/// Lets go of the feeding cable and its power reservation.
/obj/structure/light_fixture/electric/proc/release_feed()
	if (!powersource)
		return
	var/obj/structure/cable/C = powersource
	if (!QDELETED(C))
		C.update_power(0, 1, src)
		C.connections -= src
	SET_LAZY(powersource, null)

/// TRUE when a working bulb is fitted and the feeding cable powers it.
/obj/structure/light_fixture/electric/proc/power_ok()
	if (!bulb_fitted || bulb_broken)
		release_feed()
		return FALSE
	if (outbreak_powered(src)) // outbreak/utilities.dm
		return TRUE
	if (!connect_feed())
		return FALSE
	return draw_cable_power()

/obj/structure/light_fixture/electric/has_fuel()
	return power_ok()

/// Turns the switch on and starts the power checks.
/obj/structure/light_fixture/electric/proc/switch_on()
	switched_on = TRUE
	stop_burning()
	burn_timer = addtimer(CALLBACK(src, PROC_REF(burn_tick)), ELECTRIC_LIGHT_CHECK, TIMER_STOPPABLE | TIMER_LOOP)
	lit = power_ok()
	update_fixture_light()

/// Turns the switch off, stops the checks and frees the power.
/obj/structure/light_fixture/electric/proc/switch_off()
	switched_on = FALSE
	lit = FALSE
	stop_burning()
	release_feed()
	update_fixture_light()

/obj/structure/light_fixture/electric/light_up()
	switch_on()
	return lit

/obj/structure/light_fixture/electric/put_out()
	switch_off()

/obj/structure/light_fixture/electric/start_burning()
	switch_on()

// The power check: shine while powered, dark while not.
/obj/structure/light_fixture/electric/burn_tick()
	if (!switched_on)
		stop_burning()
		return
	var/was_lit = lit
	lit = power_ok()
	if (lit != was_lit)
		update_fixture_light()

/obj/structure/light_fixture/electric/examine(mob/user)
	..()
	if (!bulb_fitted)
		to_chat(user, "It has no [bulb_type == "ltube" ? "light tube" : "lightbulb"] in it.")
	else if (bulb_broken)
		to_chat(user, "Its [bulb_name()] is broken.")
	else if (bulb_led)
		to_chat(user, "It has an [bulb_name()] in it.")
	var/obj/structure/cable/C = feed_cable()
	if (!C && !(streamed_ground && outbreak()))
		to_chat(user, mount == "wall" ? "No cable reaches it: run one through the wall behind it or along its tile." : "No cable reaches it: run one along its tile, under the floor or through the ceiling above.")
	to_chat(user, "It is switched [switched_on ? "on" : "off"][switched_on && !lit && (C || streamed_ground) ? ", but gets no power" : ""].")

/obj/structure/light_fixture/electric/attackby(obj/item/W, mob/user)
	if (istype(W, /obj/item/lightbulb))
		var/obj/item/lightbulb/L = W
		if (bulb_fitted)
			to_chat(user, SPAN_NOTICE("\The [src] already has a bulb. Switch it off and alt-click it to take the bulb out."))
		else if (L.ltype != bulb_type)
			to_chat(user, SPAN_WARNING("\The [L] doesn't fit \the [src]."))
		else
			bulb_fitted = TRUE
			bulb_broken = L.broken
			bulb_led = L.led
			apply_bulb_kind()
			qdel(L)
			to_chat(user, SPAN_NOTICE("You fit \the [L] into \the [src]."))
			if (switched_on)
				burn_tick()
			update_icon()
		return TRUE
	if (isflamesource(W))
		to_chat(user, SPAN_NOTICE("\The [src] is electric. An empty hand works its switch."))
		return TRUE
	return ..()

/obj/structure/light_fixture/electric/attack_hand(mob/user)
	if (switched_on)
		switch_off()
		user.visible_message(SPAN_NOTICE("[user] switches off \the [src]."), SPAN_NOTICE("You switch off \the [src]."))
		return
	switch_on()
	if (lit)
		user.visible_message(SPAN_NOTICE("[user] switches on \the [src]."), SPAN_NOTICE("You switch on \the [src]."))
	else
		to_chat(user, SPAN_WARNING("You switch on \the [src], but it stays dark: [!bulb_fitted ? "it has no bulb" : bulb_broken ? "its bulb is broken" : !feed_cable() && !streamed_ground ? "no cable reaches it" : (streamed_ground ? "there is no power" : "its cable has no power")]."))

/obj/structure/light_fixture/electric/AltClick(mob/user)
	if (!ishuman(user) || !Adjacent(user))
		return ..()
	if (switched_on)
		to_chat(user, SPAN_WARNING("Switch \the [src] off first."))
		return
	if (!bulb_fitted)
		to_chat(user, SPAN_NOTICE("\The [src] has no bulb in it."))
		return
	var/bulb_path
	if (bulb_type == "ltube")
		bulb_path = bulb_broken ? /obj/item/lightbulb/tube/broken : (bulb_led ? /obj/item/lightbulb/tube/led : /obj/item/lightbulb/tube)
	else
		bulb_path = bulb_broken ? /obj/item/lightbulb/broken : (bulb_led ? /obj/item/lightbulb/led : /obj/item/lightbulb)
	var/obj/item/lightbulb/L = new bulb_path(get_turf(user))
	user.put_in_hands(L)
	bulb_fitted = FALSE
	bulb_broken = FALSE
	bulb_led = FALSE
	apply_bulb_kind()
	update_icon()
	to_chat(user, SPAN_NOTICE("You take \the [L] out of \the [src]."))

/obj/structure/light_fixture/electric/bullet_act(obj/item/projectile/P)
	if (bulb_fitted && !bulb_broken && prob(50))
		bulb_broken = TRUE
		lit = FALSE
		release_feed()
		update_fixture_light()
		visible_message(SPAN_WARNING("\The [src]'s bulb shatters!"))
		playsound(src, 'sound/effects/hit_on_shattered_glass.ogg', 70, TRUE)
	return ..()

/obj/structure/light_fixture/electric/pendant
	name = "ceiling pendant light"
	desc = "A lightbulb under an enamelled shade, hung from the ceiling on its flex. It takes a lightbulb and is fed from a cable on its tile or in the ceiling above. An empty hand works its switch."
	icon_state = "electric_pendant"
	base_state = "electric_pendant"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 7

/obj/structure/light_fixture/electric/chandelier
	name = "electric chandelier"
	desc = "A brass chandelier with five lightbulbs in frosted glass tulips. It runs off one lightbulb fitting and is fed from a cable on its tile or in the ceiling above. An empty hand works its switch."
	icon_state = "electric_chandelier"
	base_state = "electric_chandelier"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 9
	powerneeded = 2

/obj/structure/light_fixture/electric/tube_fitting
	name = "fluorescent tube fitting"
	desc = "A long metal fitting that holds a fluorescent light tube under the ceiling. It takes a light tube and is fed from a cable on its tile or in the ceiling above. An empty hand works its switch."
	icon_state = "tube_fitting"
	base_state = "tube_fitting"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 8
	bulb_type = "ltube"
	light_color = "#EEF6FF"

/obj/structure/light_fixture/electric/wall_sconce
	name = "electric wall sconce"
	desc = "A lightbulb in a glass shade on a wall bracket. It takes a lightbulb and is fed from the cable in the wall behind it. An empty hand works its switch."
	icon_state = "electric_sconce"
	base_state = "electric_sconce"
	mount = "wall"
	lit_range = 6

/obj/structure/light_fixture/electric/standard_lamp
	name = "electric standard lamp"
	desc = "A tall floor lamp with a fabric shade over a lightbulb. It takes a lightbulb and is fed from a cable under the floor or along its tile. An empty hand works its switch."
	icon_state = "electric_standard"
	base_state = "electric_standard"
	mount = "floor"
	lit_range = 6

// LED bulbs and tubes (Consumer Electronics).
/obj/item/lightbulb/led
	name = "LED bulb"
	desc = "A lightbulb with LEDs under a frosted dome. It fits an ordinary lightbulb socket and draws a quarter of the power."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "led_bulb"
	led = TRUE

/obj/item/lightbulb/tube/led
	name = "LED tube"
	desc = "A light tube lined with LEDs. It fits an ordinary light tube fitting and draws a quarter of the power."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "led_tube"
	led = TRUE

// LED fixtures (Consumer Electronics): they come with LEDs fitted.
/obj/structure/light_fixture/electric/led
	bulb_led = TRUE

/obj/structure/light_fixture/electric/led/panel
	name = "LED ceiling panel"
	desc = "A flat square panel set into the ceiling, lit by an LED tube behind a white diffuser. It is fed from a cable on its tile or in the ceiling above. An empty hand works its switch."
	icon_state = "led_panel"
	base_state = "led_panel"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 9
	bulb_type = "ltube"

/obj/structure/light_fixture/electric/led/downlight
	name = "LED downlight"
	desc = "A small round light set flush into the ceiling, with an LED bulb behind its lens. It is fed from a cable on its tile or in the ceiling above. An empty hand works its switch."
	icon_state = "led_downlight"
	base_state = "led_downlight"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 7

/obj/structure/light_fixture/electric/led/wall_light
	name = "LED wall light"
	desc = "A slim wall light that throws an LED bulb's light up and down the wall. It is fed from the cable in the wall behind it. An empty hand works its switch."
	icon_state = "led_wall_light"
	base_state = "led_wall_light"
	mount = "wall"
	lit_range = 7

/obj/structure/light_fixture/electric/led/street_lamp
	name = "LED street lamp"
	desc = "A slender steel post with a flat LED head that lights the street around it. It is fed from a cable buried under its tile or run along it. An empty hand works its switch."
	icon_state = "led_street_lamp"
	base_state = "led_street_lamp"
	mount = "floor"
	lit_range = 9
	powerneeded = 2

#undef ELECTRIC_LIGHT_CHECK
#undef LED_POWER_FACTOR
#undef LED_LIGHT_COLOR
