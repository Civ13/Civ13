// Industrial light fixtures (light fixtures phase 3, Val 2026-12-13): the
// kerosene and gas lights of the 19th century, between the candle fixtures
// of light_fixtures.dm and electric lighting.
//
// Kerosene lights are oil fixtures with a glass chimney: they burn kerosene
// longest, and also petroleum, turpentine or plant oils. Gas lights burn town
// gas or natural gas drawn through the mains from the nearest gas holder, the
// same supply as the gas street lamp (gas_lighting.dm), and go out when the
// holder runs dry.


/// Kerosene lamps: kerosene lasts longest; other lamp oils burn too.
#define KEROSENE_LAMP_FUELS list("kerosene" = 480, "petroleum" = 300, "turpentine" = 300, "olive_oil" = 240, "fat_oil" = 240, "cornoil" = 240, "sunflower_oil" = 240, "linseed_oil" = 240)

//////////////
// KEROSENE //
//////////////

/obj/structure/light_fixture/kerosene_pendant
	name = "hanging kerosene lamp"
	desc = "A kerosene lamp with a glass chimney and an enamelled shade, hung from the ceiling on a chain. Fill it with kerosene or lamp oil and light it with a flame."
	icon_state = "kerosene_pendant"
	base_state = "kerosene_pendant"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 7
	max_fuel = 7200
	light_color = "#F4C77E"

/obj/structure/light_fixture/kerosene_pendant/New()
	refuel_reagents = KEROSENE_LAMP_FUELS
	..()

/obj/structure/light_fixture/kerosene_wall_lamp
	name = "reflector wall lamp"
	desc = "A kerosene lamp in a wall bracket with a polished tin reflector behind the chimney. Fill it with kerosene or lamp oil and light it with a flame."
	icon_state = "kerosene_wall_lamp"
	base_state = "kerosene_wall_lamp"
	mount = "wall"
	lit_range = 6
	max_fuel = 5400
	light_color = "#F4C77E"

/obj/structure/light_fixture/kerosene_wall_lamp/New()
	refuel_reagents = KEROSENE_LAMP_FUELS
	..()

/obj/item/flashlight/lantern/kerosene_table_lamp
	name = "kerosene table lamp"
	desc = "A brass kerosene lamp with a glass chimney and a wick you wind up and down, made to stand on a table or desk. It burns kerosene longest, and other lamp oils too."
	icon = 'icons/obj/light_fixtures.dmi'
	icon_state = "kerosene_table_lamp"
	on_state = "kerosene_table_lamp_on"
	off_state = "kerosene_table_lamp"
	item_state = "lantern"
	brightness_on = 6
	light_color = "#F4C77E"
	slot_flags = 0
	value = 14
	fuel = 0
	max_fuel = 7200
	empty_message = "has no oil in it"

/obj/item/flashlight/lantern/kerosene_table_lamp/New()
	refuel_reagents = KEROSENE_LAMP_FUELS
	..()

/////////
// GAS //
/////////

/// A light fed with town gas or natural gas through the mains.
/obj/structure/light_fixture/gas
	name = "gas light"
	desc = "A gas burner fed from the mains."
	light_color = "#FFE2A8"
	/// Gas units burned each minute.
	var/gas_draw = 0.5

/obj/structure/light_fixture/gas/has_fuel()
	return !!gas_mains_holder(src)

/obj/structure/light_fixture/gas/light_up()
	if (lit)
		return TRUE
	if (!gas_mains_draw(src, gas_draw))
		return FALSE
	lit = TRUE
	start_burning()
	return TRUE

/obj/structure/light_fixture/gas/burn_tick()
	if (!lit)
		stop_burning()
		return
	if (!gas_mains_draw(src, gas_draw))
		visible_message(SPAN_NOTICE("\The [src] gutters and goes out."))
		put_out()
		return
	update_fixture_light()

/obj/structure/light_fixture/gas/examine(mob/user)
	..()
	var/obj/structure/gas_holder/H = gas_mains_holder(src)
	to_chat(user, H ? "Its mains run to a gas holder [get_dist(src, H)] tiles away." : "No gas holder with gas stands within [gas_mains_reach()] tiles.")
	if (!lit)
		to_chat(user, "Light it with a flame.")

/obj/structure/light_fixture/gas/attackby(obj/item/W, mob/user)
	if (isflamesource(W) && !lit)
		if (light_up())
			user.visible_message(SPAN_NOTICE("[user] lights \the [src]."), SPAN_NOTICE("You turn the cock and light \the [src]."))
		else
			to_chat(user, SPAN_WARNING("No gas comes: \the [src] needs a gas holder holding town gas or natural gas within [gas_mains_reach()] tiles."))
		return TRUE
	return ..()

/obj/structure/light_fixture/gas/gasolier
	name = "gasolier"
	desc = "A brass gas chandelier with three arms, each ending in a burner under a frosted glass shade. It is fed from the mains; light it with a flame."
	icon_state = "gasolier"
	base_state = "gasolier"
	mount = "ceiling"
	layer = LIGHT_FIXTURE_CEILING_LAYER
	alpha = LIGHT_FIXTURE_CEILING_ALPHA
	lit_range = 8
	gas_draw = 1

/obj/structure/light_fixture/gas/gas_bracket
	name = "gas wall bracket"
	desc = "A brass gas burner on a jointed arm fixed to the wall, with a glass shade. It is fed from the mains; light it with a flame."
	icon_state = "gas_bracket"
	base_state = "gas_bracket"
	mount = "wall"
	lit_range = 6

/obj/structure/light_fixture/gas/gas_standard
	name = "gas standard lamp"
	desc = "A tall cast-iron indoor lamp with a gas burner and a glass globe on top, piped up from the floor. It is fed from the mains; light it with a flame."
	icon_state = "gas_standard"
	base_state = "gas_standard"
	mount = "floor"
	lit_range = 6

#undef KEROSENE_LAMP_FUELS
