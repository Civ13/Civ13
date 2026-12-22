// Things drawn from every side for the 2.5D view.
//
// Flat faces (solid.dm) do for tables and lockers, but not for a barrel, a toilet or a drum kit. Those have sixteen
// pictures in an icon of their own, each turned a sixteenth farther than the last, and the one that suits the bearing
// is shown. tilt_models() names the things that have them; a structure of another file sets tilt_icon and tilt_state.
//
// The pictures of "toilet" are the states "toilet-0" to "toilet-15": 0 shows it facing south from the south, and each
// next one is turned 22.5 degrees anticlockwise seen from above. The middle of the tile, at the height of the floor, is
// half way across the picture and 24 pixels up. The ground is drawn at TILT_SQUASH of its depth, heights in full.

#define MODEL_FOOT 24
#define MODEL_TURNS 16

/obj/structure/var/icon/tilt_icon = null // The icon with its sixteen pictures for a tilted screen (models.dm),
/obj/structure/var/tilt_state = null // its name there,
/obj/structure/var/tilt_foot = MODEL_FOOT // and how many pixels up them the middle of its tile is.
/obj/structure/var/tilt_glows = FALSE // Whether it gives its own light there, and keeps its colour in the dark.

/// Returns an object to hang in each picture of it on a tilted screen, for a light whose colour keeps changing, or null.
/obj/structure/proc/tilt_shine()
	return null

/// Returns whether A keeps its own colour on a tilted screen, whatever the light on its tile.
/proc/tilt_own_light(atom/A)
	if (istype(A, /obj/effect))
		return istype(A, /obj/effect/sparks) || istype(A, /obj/effect/explosion) || istype(A, /obj/effect/expl_particles) || istype(A, /obj/effect/fire)
	var/obj/structure/S = A
	return istype(S) && S.tilt_glows

/// Returns type = list(its name in icons/effects/tilt_models.dmi, the icon_state it shows, or how those it shows begin and a *).
/proc/tilt_models()
	return list(
		/obj/structure/toilet = list("toilet", "toilet*"),
		/obj/structure/sink = list("sink", "sink"),
		/obj/structure/modular_computer/desktop = list("computer", "desktop_off"),
		/obj/item/weapon/barstool = list("bar_stool_red", "barstool_red"),
		/obj/item/weapon/barstool/green = list("bar_stool_green", "barstool_green"),
		/obj/item/weapon/barstool/blue = list("bar_stool_blue", "barstool_blue"),
		/obj/item/weapon/barstool/yellow = list("bar_stool_yellow", "barstool_yellow"),
		/obj/item/weapon/barstool/black = list("bar_stool_black", "barstool_black"),
		/obj/item/weapon/barstool/white = list("bar_stool_white", "barstool_white"),
		/obj/item/weapon/barstool/brown = list("bar_stool_brown", "barstool_brown"),
		/obj/item/weapon/barstool/grey = list("bar_stool_grey", "barstool_grey"),
		/obj/structure/civ_generator/portable_petrol = list("generator", "petrol*"),
		/obj/structure/reagent_dispensers/largebarrel = list("barrel", "beer_barrel"),
		/obj/structure/bedsheetbin = list("linen_bin", "linenbin*"),
		/obj/structure/closet/crate/bin = list("bin", "largebin"),
		/obj/structure/reagent_dispensers/fountain = list("water_cooler", "dispenser_water*"),
		/obj/structure/fluid_tank = list("water_tank", "tank"),
		/obj/structure/props/power_transformer = list("transformer", "powertransformer"),
		/obj/item/flashlight/lamp/littlelamp/desklamp = list("desk_lamp", "lampdesk"),
		/obj/structure/closet/cabinet/first_aid = list("first_aid", "medical_wall"),
		/obj/structure/lamp/lamp_big = list("light_tube", "tube_on"),
		/obj/structure/shelf/palette = list("pallet", "palette"),
		/obj/structure/table/rack/shelf/store = list("bar_shelf", "storeshelf"),
		/obj/structure/vending/sales/market_stall = list("food_stall", "market_stall"),
		/obj/structure/piano = list("grand_piano", "piano"),
		/obj/structure/lamp/streetlight = list("street_light", "streetlight"))

var/global/list/tilt_model_cache = null // lazy: type = list(icon, name, icon_state, how far up its foot is, whether it turns with its dir), or 0

/// Returns how A is drawn from every side as list(icon, name, icon_state it shows or null for any, how far up its foot is, whether its dir turns it), or null.
/proc/tilt_model(atom/A)
	LAZYINITLIST(tilt_model_cache)
	. = tilt_model_cache[A.type]
	if (isnull(.))
		. = 0
		var/nearest = null
		var/list/kinds = tilt_models()
		for (var/kind in kinds)
			if (istype(A, kind) && (!nearest || ispath(kind, nearest)))
				nearest = kind
				. = list('icons/effects/tilt_models.dmi') + kinds[kind] + MODEL_FOOT
		if (istype(A, /obj/structure))
			var/obj/structure/S = A
			if (S.tilt_icon && S.tilt_state)
				. = list(S.tilt_icon, S.tilt_state, null, S.tilt_foot)
		if (.)
			. += !!tilt_art(A.icon, A.icon_state, EAST)
		tilt_model_cache[A.type] = .
	if (!.)
		return null
	var/state = .[3]
	if (state && state != A.icon_state && !(text2ascii(state, -1) == 42 && findtext(A.icon_state, copytext(state, 1, -1), 1, length(state))))
		return null // it is open, broken or alight, and drawn as its own picture is

/// Returns the record of a picture of A from every side.
/datum/free_view/proc/model_picture(atom/A, list/model)
	var/image/I = new /image/free_view_picture(model[1], A, "[model[2]]-0")
	I.override = TRUE
	I.appearance_flags = RESET_TRANSFORM | RESET_COLOR | RESET_ALPHA | KEEP_TOGETHER | PIXEL_SCALE
	I.alpha = A.alpha
	var/list/size = free_view_icon_size(model[1])
	I.pixel_w = 16 - size[1] / 2
	I.pixel_z = 16 - model[4]
	if (ismovable(A))
		// Where it stands in its tile is in the pictures.
		I.pixel_x = -A.pixel_x
		I.pixel_y = -A.pixel_y
	I.plane = TILT_PLANE
	I.layer = tilt_layer(A, storey_of(A), TILT_THINGS)
	if (tilt_own_light(A))
		var/obj/structure/S = A
		var/obj/shine = S.tilt_shine()
		if (shine)
			I.vis_contents += shine
		else
			I.color = A.color
	else
		I.color = tilt_lit(A.color, tile_light(get_turf(A)))
	return list(I, A.appearance, A.dir, TRUE, size[2] / 2 - model[4], list(model[2], model[5] ? 180 - dir2angle(A.dir) : 0))

/// Turns the picture in record pic of A, which has one for every side, through angles, each lasting each.
/datum/free_view/proc/run_model(atom/A, list/pic, list/angles, each, list/sets)
	var/list/model = pic[FREE_PIC_MODEL]
	var/list/states = list()
	for (var/off in angles)
		states += "[model[1]]-[tilt_model_side(quarter + off, model[2])]"
	run_upright(pic[FREE_PIC_IMAGE], angles, each, pic[FREE_PIC_RISE], null, sets, lift_of(A) - TILT_FOOT, tips ? tip_shapes() : null, states)

/// Returns which of its sixteen pictures a model that faces turned degrees anticlockwise from south shows at bearing.
/proc/tilt_model_side(bearing, turned)
	. = round((bearing + turned) / (360 / MODEL_TURNS), 1) % MODEL_TURNS
	if (. < 0)
		. += MODEL_TURNS

#undef MODEL_FOOT
#undef MODEL_TURNS
