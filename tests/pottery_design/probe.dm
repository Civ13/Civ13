// Native probe: a designed clay vessel keeps its shape, band and glaze
// through firing, and a decorated pot set down counts as art.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/pottery_design/probe.dm
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/pd_failures = 0
var/pd_runtime_error = FALSE
/proc/pd_check(condition, label)
	if (!condition)
		pd_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pd_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		pd_checks()
		pd_reshaped_band_checks()
		pd_travel_capacity_checks()
		pd_tile_checks()
	catch(var/exception/e)
		pd_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pd_failures, "runtime_error" = pd_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pd_checks()
	var/turf/T = locate(2, 2, 1)
	for (var/id in pottery_shapes)
		var/list/rect = pottery_shapes[id]["band"]
		pd_check(("[id]_unfired" in icon_states('icons/obj/pottery_designs.dmi')) && ("[id]_glaze" in icon_states('icons/obj/pottery_designs.dmi')) && ("[id]_shade" in icon_states('icons/obj/pottery_designs.dmi')) && (id in icon_states('icons/obj/pottery_designs.dmi')), "[id] has all four sprites")
		pd_check(rect[1] >= 0 && rect[2] >= 0 && rect[1] + rect[3] <= 32 && rect[2] + rect[4] <= 32, "[id]'s band fits the sprite")

	var/obj/item/weapon/clay/vessel/V = new(T)
	pd_check(V.name == "unfired clay jar" && V.icon_state == "jar_unfired", "a new vessel is an unfired jar ([V.name])")
	V.shape = "amphora"
	V.update_icon()
	pd_check(V.name == "unfired clay amphora" && V.w_class == ITEM_SIZE_NORMAL, "it can be thrown into an amphora")

	// The band: a 12x5 canvas, bisque left bare, two colours painted.
	var/obj/item/canvas/pottery_band/C = new(null)
	C.target = V
	V.band_canvas = C
	C.canvas_w = 12
	C.canvas_h = 5
	var/plain = ""
	for (var/i = 1, i <= 60, i++)
		plain += i <= 12 ? "1" : (i > 48 ? "2" : "0")
	C.palette = "#c97b52,#2e2927,#e9dcc0"
	C.paint_data = painting_pack(plain)
	var/mob/painter = new
	painter.real_name = "Ada Potter"
	C.on_finished(painter)
	pd_check(QDELETED(C) && V.band_data && V.band_by == "Ada Potter" && !V.band_canvas, "finishing the band puts it on the pot")
	var/icon/B = pottery_band_icon("amphora", V.band_palette, V.band_data)
	pd_check(B && B.GetPixel(11, 32 - 13) == "#2e2927" && B.GetPixel(11, 32 - 15) == null && B.GetPixel(11, 32 - 17) == "#e9dcc0", "the band draws painted rows and leaves bisque bare")
	pd_check(!pottery_band_icon("amphora", "#c97b52", painting_pack("000000000000000000000000000000000000000000000000000000000000")), "an unpainted band draws nothing")
	var/icon/coloured_band = pottery_band_icon("amphora", "#2e2927", "0~60.")
	pd_check(coloured_band && coloured_band.GetPixel(11, 32 - 13) == "#2e2927", "palette index zero paints when its colour is not bisque")
	pd_check(!pottery_band_icon("amphora", "#c97b52,#2e2927", "2~60."), "an out-of-range band palette index never renders")
	pd_check(!pottery_band_icon("amphora", "#c97b52,#2e2927", "1~59."), "a band with the wrong pixel count never renders")

	// Glazes: slips for anyone, others need research.
	pd_check(pottery_glaze_allowed(painter, "white slip") && pottery_glaze_allowed(painter, "red ochre slip"), "slips need no research")
	pd_check(!pottery_glaze_allowed(painter, "cobalt blue") && !pottery_glaze_allowed(painter, "no such glaze"), "cobalt needs fine arts")
	V.glaze = "black gloss"

	// Firing.
	var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/P = V.fired_result(T)
	pd_check(istype(P) && P.shape == "amphora" && P.glaze == "black gloss" && P.band_data == V.band_data && P.band_by == "Ada Potter", "firing keeps the design")
	pd_check(P.volume == 150 && P.reagents && P.reagents.maximum_volume == 150, "an amphora holds 150")
	pd_check(P.name == "black gloss amphora" && P.icon_state == "amphora" && length(P.overlays) == 3, "it shows glaze, band and shading ([P.name] [length(P.overlays)])")
	var/obj/item/weapon/clay/vase/plain_vase = new(T)
	var/obj/O = plain_vase.fired_result(T)
	pd_check(istype(O, /obj/item/weapon/reagent_containers/food/drinks/clay/clayvase), "ordinary clay still fires as before")

	// Art.
	pd_check(mood_is_art(P), "a decorated pot on the floor is art")
	P.loc = painter
	pd_check(!mood_is_art(P), "but not while carried")
	var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/bare = new(T)
	pd_check(!mood_is_art(bare), "a bare pot is not art")

/proc/pd_travel_capacity_checks()
	var/turf/here = locate(1, 2, 1)
	var/turf/there = locate(5, 5, 1)
	for (var/shape in list("cup", "amphora"))
		var/capacity = pottery_shapes[shape]["volume"]
		var/held_water = shape == "cup" ? 20 : 40
		var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/P = new(here)
		P.set_design(shape, "white slip", null, null, null)
		P.reagents.add_reagent("water", held_water, safety = TRUE)
		var/kind = region_travel_generic_kind(P)
		var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/arrival = region_travel_make_generic(kind, there)
		pd_check(istype(arrival) && arrival.shape == shape && arrival.glaze == "white slip", "travelling [shape] retains its shape and glaze")
		if (!istype(arrival))
			continue
		pd_check(arrival.reagents.get_reagent_amount("water") == held_water, "travelling [shape] retains its water")
		pd_check(arrival.volume == capacity && arrival.reagents.maximum_volume == capacity, "travelling [shape] still holds its original [capacity] units")
		pd_check(arrival.reagents.get_free_space() == capacity - held_water, "travelling [shape] can still be filled to the correct level")

	// Cups restored by earlier versions could already hold more than 30.
	var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/old_cup = new(here)
	old_cup.set_design("cup", null, null, null, null)
	old_cup.reagents.maximum_volume = 100
	old_cup.reagents.add_reagent("water", 45, safety = TRUE)
	var/obj/item/weapon/reagent_containers/food/drinks/clay/designed/loaded = region_travel_make_generic(region_travel_generic_kind(old_cup), there)
	pd_check(istype(loaded) && loaded.reagents.get_reagent_amount("water") == 45 && loaded.reagents.get_free_space() == 0, "a previously overfilled cup keeps its liquid but refuses a refill")
	if (istype(loaded))
		loaded.reagents.remove_reagent("water", 10, safety = TRUE)
		pd_check(loaded.reagents.total_volume == 35 && loaded.reagents.get_free_space() == 0, "an overfilled cup cannot be topped up after partial draining")
		loaded.reagents.remove_reagent("water", 15, safety = TRUE)
		pd_check(loaded.reagents.total_volume == 20 && loaded.reagents.get_free_space() == 10, "draining an old overfilled cup restores its 30-unit limit")

/mob/living/human/pd_painter/New()
	return

/proc/pd_tile_checks()
	var/turf/T = locate(3, 3, 1)
	T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)
	T = locate(3, 3, 1)
	var/obj/covers/stone/slab/decorative/terracotta/F = new(T)
	var/mob/living/human/pd_painter/H = new(T)
	H.ckey = "tileprobe"
	var/list/design_verbs = list(/obj/covers/stone/slab/decorative/terracotta/verb/design_floor_tile, /obj/covers/stone/slab/decorative/terracotta/verb/copy_floor_design)
	var/obj/covers/stone/slab/decorative/terracotta/edge/E = new(locate(3, 4, 1))
	pd_check(length(F.verbs & design_verbs) == 2 && !length(E.verbs & design_verbs), "ordinary terracotta is paintable and fixed borders retain their own art")
	var/obj/item/canvas/floor_tile/C = new(null)
	C.target = F
	F.tile_design_editor = C
	pd_check(painting_can_reach(H, C), "the painter can work on the tile they stand on")
	var/mob/living/human/pd_painter/far = new(locate(1, 1, 1))
	pd_check(!painting_can_reach(far, C) && !C.should_save && F.persistence_runtime_var("tile_design_editor"), "distant edits and saving a temporary editor are refused")
	var/obj/item/pigment/charcoal/pigment = new(H)
	pigment.pigment_uses = 4
	var/blank = ""
	for (var/i = 1 to 256)
		blank += "0"
	pd_check(istext(C.accept_painting(H, painting_pack(blank), C.base_colour, TRUE, "Blank")) && !F.tile_design_pixels, "a blank upload does not finish")
	var/packed = painting_pack("1" + copytext(blank, 2))
	var/pal = "[C.base_colour],#1e1b19"
	pd_check(istext(C.accept_painting(far, packed, pal, TRUE, "Far")) && pigment.pigment_uses == 4, "a stale remote commit does not spend pigments")
	pd_check(isnull(C.accept_painting(H, packed, pal, TRUE, "Northwest")) && QDELETED(C) && !F.tile_design_editor, "finishing applies the pattern and removes the editor")
	pd_check(pigment.pigment_uses == 3 && F.tile_design_title == "Northwest" && F.tile_design_pixels == packed && F.tile_design_author == "tileprobe", "finishing costs one pigment use and preserves the title, pixels and owner")
	var/icon/I = floor_design_icon(F.tile_design_palette, F.tile_design_pixels)
	pd_check(I && I.GetPixel(1, 32) == "#1e1b19" && I.GetPixel(2, 31) == "#1e1b19" && !I.GetPixel(3, 32), "one northwest pixel paints a two-by-two square and leaves blank clay visible")
	pd_check(!floor_design_icon(pal, "2" + copytext(blank, 2)), "out-of-range palette indices never render")
	pd_check(!floor_design_icon("#2e2927,#1e1b19", packed), "a floor pattern still requires the clay base at index zero")
	pd_check(!floor_design_icon(pal, "0~256."), "an unpainted floor pattern draws nothing")
	pd_check(!floor_design_icon(pal, "1~255."), "a floor pattern with the wrong pixel count never renders")
	var/list/D = painting_parse_design_code(painting_design_code(16, 16, pal, packed))
	pd_check(D && D["plain"] == "1" + copytext(blank, 2), "a tile pattern exports and parses as an ordinary design code")
	var/list/saved = F.get_saved_vars()
	pd_check(("tile_design_pixels" in saved) && ("tile_design_palette" in saved) && ("tile_design_title" in saved) && !("tile_design_editor" in saved), "save captures the design fields but not the editor")
	var/obj/covers/stone/slab/decorative/terracotta/L = new(T)
	L.tile_design_title = F.tile_design_title
	L.tile_design_palette = F.tile_design_palette
	L.tile_design_pixels = F.tile_design_pixels
	L.after_load()
	pd_check(length(L.overlays) == 1 && L.health == F.health && L.buildstack == F.buildstack, "the restored pattern is visible and keeps standard terracotta mechanics")
	pd_check(F.can_strip_floor_design(H) && !F.can_strip_floor_design(far), "the artist may strip their design, another player cannot")

/proc/pd_reshaped_band_checks()
	var/mob/living/human/pd_painter/H = new(locate(4, 4, 1))
	H.ckey = "potprobe"
	H.real_name = "Potter"
	var/obj/item/weapon/clay/vessel/V = new(H)
	var/obj/item/pigment/charcoal/pigment = new(H)
	pigment.pigment_uses = 4
	V.shape = "jug"
	V.update_icon()
	var/obj/item/canvas/pottery_band/C = new(null)
	C.target = V
	V.band_canvas = C
	// Set the same editor fields as opening a 10-by-4 jug band.
	C.shape_at_open = V.shape
	C.canvas_w = 10
	C.canvas_h = 4
	var/code = "1~40."
	var/pal = "[C.base_colour],#1e1b19"
	// A vase is a different shape with the same number of pixels in its band.
	V.shape = "vase"
	V.update_icon()
	var/stale = C.accept_painting(H, code, pal, TRUE, "Old jug band")
	pd_check(istext(stale) && !V.band_data && pigment.pigment_uses == 4, "a stale jug editor cannot spend pigment or paint a reshaped vase")
	if (!QDELETED(C))
		qdel(C)
	var/obj/item/canvas/pottery_band/fresh = new(null)
	fresh.target = V
	V.band_canvas = fresh
	fresh.shape_at_open = V.shape
	fresh.canvas_w = 10
	fresh.canvas_h = 4
	pd_check(isnull(fresh.accept_painting(H, code, pal, TRUE, "New vase band")) && V.band_data && V.band_by == "Potter" && QDELETED(fresh), "a current vase editor can still finish its band")
