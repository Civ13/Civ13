// Native probe for the icon picker (code/modules/nano/modules/picker.dm) and the
// knapping rows it shows (processing_recipe_options in processing_recipes.dm).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/tgui/picker_probe.dm
// No client is attached, so the window itself is not opened here.
/world
	hub = ""
	hub_password = ""
	maxx = 10
	maxy = 10
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/mob/living/human/picker_probe/New()
	return
/mob/living/human/picker_probe/update_icons()
	return
var/picker_failures = 0
var/picker_runtime_error = FALSE
/proc/picker_check(condition, label)
	if (!condition)
		picker_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	picker_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	try
		picker_checks()
	catch(var/exception/e)
		picker_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = picker_failures, "runtime_error" = picker_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

// The rows a station shows, with each picture's icon file and state, for previews.
/proc/picker_probe_rows(station, mob/living/human/H, list/choices, plain_display)
	. = list()
	for (var/list/O in processing_recipe_options(station, H, choices, plain_display))
		var/atom/prototype = O["icon"]
		. += list(list("name" = O["name"], "desc" = picker_option_desc(O), "details" = O["details"],
			"icon" = ispath(prototype) ? "[initial(prototype.icon)]" : "", "state" = ispath(prototype) ? "[initial(prototype.icon_state)]" : ""))

/proc/picker_checks()
	var/mob/living/human/picker_probe/H = new(locate(5, 5, 1))
	H.species = new /datum/species/human
	H.stat = CONSCIOUS

	// Option rows.
	var/list/option = picker_option("Hide scraper", null, /obj/item/weapon/material/hide_scraper, list("About 5 s"))
	picker_check(option["name"] == "Hide scraper" && length(picker_option_desc(option)), "an option described by a type shows that type's description")
	picker_check(picker_option_desc(picker_option("A", "Own text", /obj/item/weapon/flint)) == "Own text", "an option's own description wins")
	picker_check(picker_image(null, /obj/item/weapon/flint, list(5, FALSE)) == "", "no picture is sent without a client")

	// The knapping rows.
	var/list/flint = processing_recipe_options("flint knapping", H, processing_recipe_choices("flint knapping", H), /obj/item/weapon/flint/sharpened)
	picker_check(length(flint) >= 5, "flint knapping offers its ungated rows ([length(flint)])")
	var/all_drawn = TRUE
	var/all_described = TRUE
	var/all_detailed = TRUE
	for (var/list/O in flint)
		var/atom/prototype = O["icon"]
		if (!ispath(prototype, /atom) || !initial(prototype.icon) || !length(initial(prototype.icon_state)) || !(initial(prototype.icon_state) in icon_states(initial(prototype.icon))))
			all_drawn = FALSE
			world.log << "no picture: [O["name"]]"
		if (!length(picker_option_desc(O)))
			all_described = FALSE
		if (length(O["details"]) != 2)
			all_detailed = FALSE
	picker_check(all_drawn, "every flint row has a picture that exists in its icon file")
	picker_check(all_described, "every flint row has a description")
	picker_check(all_detailed, "every flint row shows its time and its chance to break")
	var/list/first = flint[1]
	picker_check(first["name"] == "Sharp flake" && first["icon"] == /obj/item/weapon/flint/sharpened, "the sharp flake row shows the sharpened flint")
	var/list/every_flint = list()
	for (var/datum/processing_recipe/R in processing_recipes_for("flint knapping"))
		every_flint += R.choice
	var/list/every_obsidian = list()
	for (var/datum/processing_recipe/R in processing_recipes_for("obsidian knapping"))
		every_obsidian += R.choice
	var/list/obsidian = processing_recipe_options("obsidian knapping", H, every_obsidian)
	var/obsidian_drawn = length(obsidian) == length(every_obsidian)
	for (var/list/O in obsidian)
		var/atom/prototype = O["icon"]
		if (!ispath(prototype, /atom) || !(initial(prototype.icon_state) in icon_states(initial(prototype.icon))))
			obsidian_drawn = FALSE
			world.log << "no picture: [O["name"]]"
	picker_check(obsidian_drawn, "every obsidian row has a picture that exists in its icon file")
	text2file(json_encode(list("flint" = picker_probe_rows("flint knapping", H, every_flint, /obj/item/weapon/flint/sharpened), "obsidian" = picker_probe_rows("obsidian knapping", H, every_obsidian))), "picker_rows.json")

	// Products shown by the digging, hay, whittling and brick mould pickers.
	var/menus_drawn = TRUE
	for (var/path in list(/obj/structure/multiz/ladder/ww2/tunneltop/pit, /obj/structure/religious/grave, /obj/structure/toilet/pit_latrine, /obj/structure/sewer_piece/drain/ditch,
		/obj/structure/sewer_piece/cesspit, /obj/structure/sink/well, /obj/structure/hay_bale, /obj/item/weapon/roofbuilder/leaves, /obj/item/weapon/material/wooden_wedge,
		/obj/item/weapon/hammer/tribalhammer, /obj/item/weapon/clay/claybricks, /obj/item/weapon/clay/advclaybricks, /obj/item/weapon/clay/advclaybricks/cement))
		var/atom/prototype = path
		if (!(initial(prototype.icon_state) in icon_states(initial(prototype.icon))))
			menus_drawn = FALSE
			world.log << "no picture: [path]"
	picker_check(menus_drawn && ("irrigation0" in icon_states('icons/turf/trench.dmi')), "the digging, hay, whittling and brick rows have pictures that exist")
	// The benches show the finished ware: the fired form of every clay piece, and every glass ware.
	var/benches_drawn = TRUE
	for (var/ware in potters_wheel_wares + brick_bench_batches + glass_bench_wares)
		var/atom/prototype = clay_fired_type(ware)
		if (!ispath(prototype, /atom) || !(initial(prototype.icon_state) in icon_states(initial(prototype.icon))))
			benches_drawn = FALSE
			world.log << "no picture: [ware] shown as [prototype]"
	picker_check(benches_drawn, "every potter's wheel, brick bench and glass bench row has a picture that exists")
	picker_check(clay_fired_type(/obj/item/weapon/clay/claybricks) == /obj/item/weapon/clay/claybricks/fired && clay_fired_type(/obj/item/weapon/flint) == /obj/item/weapon/flint, "clay rows show the fired piece; other types show themselves")
	// Why a choice cannot be dug on a tile.
	var/obj/item/weapon/material/shovel/spade = new(locate(1, 1, 1))
	var/turf/floor/wood/boards = new /turf/floor/wood(locate(2, 2, 1))
	var/turf/floor/dirt/soil = new /turf/floor/dirt(locate(3, 3, 1))
	picker_check(spade.dig_refusal(H, boards, "Grave") == "This floor can't be dug" && spade.dig_refusal(H, boards, "Cesspit") == "This floor can't be dug", "a wooden floor refuses a grave and a cesspit with the reason")
	picker_check(isnull(spade.dig_refusal(H, soil, "Grave")) && isnull(spade.dig_refusal(H, soil, "Drain Ditch")) && isnull(spade.dig_refusal(H, soil, "Tunnel")), "open soil refuses nothing")
	soil.irrigation = TRUE
	picker_check(spade.dig_refusal(H, soil, "Irrigation Channel") == "There is already a channel here", "a tile with a channel refuses a second one")
	soil.irrigation = FALSE
	new /obj/structure/sewer_piece/drain/ditch(soil)
	picker_check(spade.dig_refusal(H, soil, "Cesspit") == "There is already a drain or a cesspit here" && isnull(spade.dig_refusal(H, soil, "Grave")), "a tile with a drain refuses another drain piece, not a grave")
	var/anvil_drawn = 0
	var/anvil_rows = 0
	for (var/i in anvil_recipes)
		var/list/row = anvil_recipes[i]
		var/atom/prototype = row[9]
		if (!ispath(prototype, /atom))
			continue
		anvil_rows++
		if (initial(prototype.icon_state) in icon_states(initial(prototype.icon)))
			anvil_drawn++
		else
			world.log << "anvil row without a picture: [i]"
	picker_check(anvil_rows > 20 && anvil_drawn >= anvil_rows * 0.9, "anvil rows have pictures ([anvil_drawn] of [anvil_rows])")

	// Tailoring: every garment can be drawn for the picker, in every material.
	var/garments_drawn = 0
	var/list/bodies = tailoring_bodies()
	for (var/body_id in bodies)
		var/list/source = tailoring_picker_icon(body_id, jointext(tailoring_colors(body_id, "#a8342c"), "|"))
		var/drawn = picker_is_layered(source) && length(source["layers"])
		if (drawn)
			for (var/list/layer in source["layers"])
				if (!(layer[2] in icon_states(layer[1])))
					drawn = FALSE
					world.log << "garment layer without a sprite: [body_id] [layer[2]]"
		if (drawn)
			garments_drawn++
		else
			world.log << "garment without a picture: [body_id]"
	picker_check(bodies.len > 10 && garments_drawn == bodies.len, "every tailoring garment draws a picker picture ([garments_drawn] of [bodies.len])")
	picker_check(isnull(tailoring_picker_icon("no_such_garment", "#ffffff")), "an unknown garment has no picture")
	var/list/saved = pattern_book_row("1. long tunic", list("body" = "long_tunic", "colors" = "#3e5a86", "pieces" = null))
	picker_check(saved["name"] == "1. long tunic" && length(saved["swatches"]) == 1 && saved["swatches"][1] == "#3e5a86" && picker_is_layered(saved["icon"]) && saved["icon"]["layers"][1][3] == "#3e5a86", "a saved pattern row carries its layers, tint and colours")
	picker_check(!length(picker_layer_rows(null, /obj/item/weapon/flint, list(5, FALSE))) && length(picker_layer_rows(null, saved["icon"], list(5, FALSE))) == 1, "only a layered source gives layer rows")
	picker_check(picker_swatch_valid("#A8342c") && !picker_swatch_valid("red") && !picker_swatch_valid("#12345") && !picker_swatch_valid("#12345g"), "only plain hex colours are swatches")
	var/datum/nano_module/prompt/picker/dyes = new(H, "Dye", "Dye", list(picker_option("madder red", null, null, null, null, "#a8342c", list("#A8342C", "url(x)"))))
	var/list/dye_rows = dyes.prompt_data()["options"]
	picker_check(length(dye_rows[1]["swatches"]) == 1 && dye_rows[1]["swatches"][1] == "#a8342c", "the snapshot sends only valid swatches, lower case")
	qdel(dyes)

	// Gardens: every hedge shape and bloom is drawn from sprites that exist.
	var/garden_drawn = TRUE
	var/list/topiary_states = icon_states('icons/obj/topiary.dmi')
	for (var/shape_key in topiary_shape_table())
		if (!("topiary_[shape_key]" in topiary_states) || !length(topiary_shape_desc(shape_key)))
			garden_drawn = FALSE
			world.log << "hedge shape without a picture or description: [shape_key]"
	for (var/state in list("flowerbed_soil", "flowerbed_leaves", "flowerbed_bloom"))
		if (!(state in topiary_states))
			garden_drawn = FALSE
	for (var/species in flower_bed_species())
		for (var/colour in flower_bed_species()[species][2])
			if (!picker_swatch_valid(flower_bed_species()[species][2][colour]))
				garden_drawn = FALSE
				world.log << "bloom colour the picker cannot tint: [species] [colour]"
	picker_check(garden_drawn, "every hedge shape and bloom colour can be drawn")
	// Fabricator: one row per recipe, with the product's picture.
	var/obj/structure/factory_fabricator/computerized/fab = new(locate(5, 5, 1))
	var/fab_rows = 0
	var/fab_drawn = 0
	var/list/fab_names = list()
	for (var/recipe_name in factory_get_recipes())
		var/list/row = fab.fab_recipe_row(H, factory_get_recipes()[recipe_name])
		fab_rows++
		fab_names |= row["name"]
		var/atom/prototype = row["icon"]
		if (ispath(prototype, /atom) && (initial(prototype.icon_state) in icon_states(initial(prototype.icon))))
			fab_drawn++
		else
			world.log << "fabricator row without a picture: [recipe_name]"
	picker_check(fab_rows > 30 && fab_names.len == fab_rows && fab_drawn >= fab_rows * 0.9, "fabricator rows are unique and have pictures ([fab_drawn] of [fab_rows])")
	var/list/fab_row = fab.fab_recipe_row(H, factory_get_recipes()[factory_get_recipes()[1]])
	picker_check(length(fab_row["details"]) == 3 && findtext(fab_row["details"][2], " s a cycle") && findtext(fab_row["desc"], "Takes ") && isnull(fab_row["disabled"]), "a fabricator row gives yield, cycle time, group and inputs")
	// Well improvements say what is fitted and why one cannot be worked on.
	var/obj/structure/sink/well/well = new(locate(6, 6, 1))
	H.loc = locate(6, 5, 1)
	var/list/rim_row = well.well_improvement_row(H, "Build Raised Rim", "rim")
	picker_check(rim_row["disabled"] == "Hold a hammer in one hand." && ("Not fitted" in rim_row["details"]) && ("3 stone" in rim_row["details"]), "an unfitted rim row shows its cost and the missing tool")
	well.well_cover = TRUE
	var/list/cover_row = well.well_improvement_row(H, "Remove Cover", "cover")
	picker_check(("Fitted" in cover_row["details"]) && ("No materials" in cover_row["details"]), "a fitted cover row says so and costs nothing to remove")
	for (var/picture in list(rim_row["icon"], cover_row["icon"], well.well_improvement_row(H, "Dig Runoff Drain", "drain")["icon"]))
		var/atom/prototype = picture
		picker_check(initial(prototype.icon_state) in icon_states(initial(prototype.icon)), "well row picture exists: [picture]")
	// Tutorial stores: every stocked kind has a picture and a description.
	var/stores_drawn = 0
	var/list/stock = practice_stores_stock()
	for (var/label in stock)
		var/atom/prototype = stock[label]
		if ((initial(prototype.icon_state) in icon_states(initial(prototype.icon))) && length(practice_stores_note(label)))
			stores_drawn++
		else
			world.log << "stores row without a picture or usage note: [label]"
	picker_check(stores_drawn == stock.len, "every tutorial stores row has a picture and a usage note ([stores_drawn] of [stock.len])")

	// Engine maker: fuel, size range and what the steel in hand allows, before the size prompt.
	var/list/hotbulb_row = enginemaker_row("Hot Bulb Engine (33 sheets per 1000 cc)", /obj/structure/engine/internal/hotbulb, 100)
	picker_check(hotbulb_row["name"] == "Hot Bulb Engine" && hotbulb_row["value"] == "Hot Bulb Engine (33 sheets per 1000 cc)" && isnull(hotbulb_row["disabled"]) && ("Runs on: Any liquid fuel" in hotbulb_row["details"]) && ("200 to 45000 cc" in hotbulb_row["details"]) && ("Up to 3030 cc with your steel" in hotbulb_row["details"]), "an engine row gives fuel, size range and the largest size the steel allows")
	var/list/short_row = enginemaker_row("Hot Bulb Engine (33 sheets per 1000 cc)", /obj/structure/engine/internal/hotbulb, 6)
	picker_check(short_row["disabled"] == "The smallest needs 7 steel; you hold 6." && isnull(enginemaker_row("Hot Bulb Engine (33 sheets per 1000 cc)", /obj/structure/engine/internal/hotbulb, 7)["disabled"]), "too little steel for the smallest engine greys the row with the amount")
	var/engines_drawn = TRUE
	for (var/engine_path in list(/obj/structure/engine/internal/turbine, /obj/structure/engine/internal/hotbulb, /obj/structure/engine/internal/gasoline, /obj/structure/engine/internal/gasoline/efficient, /obj/structure/engine/internal/gasoline/ethanol, /obj/structure/engine/internal/gasoline/twostroke, /obj/structure/engine/internal/diesel, /obj/structure/engine/internal/diesel/biodiesel, /obj/structure/engine/internal/hesselman))
		var/atom/prototype = engine_path
		var/list/facts = enginemaker_facts(engine_path)
		if (!(initial(prototype.icon_state) in icon_states(initial(prototype.icon))) || !length(initial(prototype.desc)) || facts[1] <= 0 || facts[2] <= facts[1] || !length(facts[3]))
			engines_drawn = FALSE
			world.log << "engine row incomplete: [engine_path]"
	picker_check(engines_drawn, "every engine the maker offers has a picture, a description, a size range and fuels")
	// Bookcase and keychain rows answer with the object itself.
	var/obj/structure/bookcase/shelf = new(locate(7, 7, 1))
	var/obj/item/weapon/book/first_book = new(shelf)
	var/obj/item/weapon/book/second_book = new(shelf)
	first_book.name = "ledger"
	second_book.name = "ledger"
	second_book.author = "Ada"
	var/list/shelf_rows = list()
	for (var/obj/item/I in shelf.contents)
		shelf_rows += list(picker_option("[shelf_rows.len + 1]. [I.name]", null, I, null, null, I))
	picker_check(shelf_rows.len == 2 && shelf_rows[1]["name"] != shelf_rows[2]["name"] && shelf_rows[2]["value"] == second_book, "two books with one name are two rows that each carry their own book")

	// Furniture projects: every frame, finish and covering is drawn from sprites that exist.
	var/furniture_drawn = TRUE
	for (var/frame_shape in list("Chair", "Bed", "Stool"))
		for (var/finish_name in list("Natural", "Honey", "Dark"))
			var/list/picture = furniture_design_picture(frame_shape, finish_name, furniture_upholstery_record("cloth", "#a8342c"), furniture_upholstery_record("leather"))
			var/list/stack = picture["layers"]
			if (!picker_is_layered(picture) || stack.len != (frame_shape == "Stool" ? 2 : 3) || stack[1][3] != furniture_finish_color(finish_name))
				furniture_drawn = FALSE
				world.log << "furniture picture wrong: [frame_shape] [finish_name]"
			for (var/list/layer in stack)
				if (!(layer[2] in icon_states(layer[1])))
					furniture_drawn = FALSE
					world.log << "furniture layer without a sprite: [frame_shape] [layer[2]]"
	picker_check(furniture_drawn, "every furniture frame, finish and covering is drawn from sprites that exist")
	var/list/chair_slots = furniture_slot_rows("Chair", "Natural", furniture_upholstery_record("leather"), null, "Already bare")
	picker_check(chair_slots.len == 2 && chair_slots[1]["name"] == "Seat" && isnull(chair_slots[1]["disabled"]) && chair_slots[1]["desc"] == "Now leather." && chair_slots[2]["disabled"] == "Already bare" && length(furniture_slot_rows("Stool", "Natural", null, null)) == 1, "upholstery rows say what covers each part and grey a bare part for removal")

	// Arms and flags: every charge is drawn on the banner from sprites that exist.
	var/heraldry_drawn = TRUE
	for (var/charge_shape in faction_symbol_shapes)
		var/list/banner = heraldry_picture(charge_shape, "#1F4E9A", "#D4AF37")
		var/list/banner_stack = banner["layers"]
		if (banner_stack.len != 4 || banner_stack[2][3] != "#D4AF37" || banner_stack[3][3] != "#1F4E9A" || banner_stack[4][3] != "#D4AF37")
			heraldry_drawn = FALSE
		for (var/list/layer in banner_stack)
			if (!(layer[2] in icon_states(layer[1])))
				heraldry_drawn = FALSE
				world.log << "banner layer without a sprite: [charge_shape] [layer[2]]"
	for (var/tincture in house_arms_tinctures())
		if (!picker_swatch_valid(house_arms_tinctures()[tincture]))
			heraldry_drawn = FALSE
	picker_check(heraldry_drawn && faction_symbol_shapes.len >= 6, "every charge and tincture can be drawn on the banner preview")
	picker_check(isnull(heraldry_edit(H, "House Arms", null)), "an arms editor nobody answers decides nothing")

	// The window's answers.
	var/list/options = list(picker_option("One", "First"), picker_option("Two", "Second", null, null, "Not now"), picker_option("Three", "Third", null, null, null, 33))
	var/datum/nano_module/prompt/picker/P = new(H, "Pick <b>one</b>", "Probe", options, 33)
	var/list/data = P.prompt_data()
	var/list/rows = data["options"]
	picker_check(length(rows) == 3 && rows[2]["why"] == "Not now" && rows[3]["id"] == 3 && data["usual"] == 3, "the snapshot lists every option with its id, the reason one is off and the usual choice")
	picker_check(data["message"] == "Pick &lt;b&gt;one&lt;/b&gt;", "text is sent escaped")
	picker_check(!P.choose(2) && !P.finished, "an option that is off cannot be picked")
	picker_check(!P.choose(4) && !P.choose(-1) && !P.choose(1.5) && !P.choose("1") && !P.finished, "an answer out of range is dropped")
	picker_check(P.choose(3) && P.finished && P.answer == 3, "a valid answer finishes the picker with its index")
	picker_check(!P.choose(1) && P.answer == 3, "a finished picker takes no second answer")
	qdel(P)
	P = new(H, "Pick", "Probe", options)
	picker_check(P.choose(0) && P.finished && isnull(P.answer), "answer 0 cancels")
	qdel(P)
	picker_check(isnull(pick_option(H, "Pick", "Probe", list())), "nothing to choose returns null")

	// An agent-controlled character has no window: it answers through WWinput.
	var/datum/agent_character/C = new
	C.body = H
	agent_characters[H] = C
	picker_check(isnull(pick_option(H, "Pick", "Probe", options)), "an agent with no usual choice cancels")
	picker_check(pick_option(H, "Pick", "Probe", options, "One") == "One", "an agent takes the usual choice by name")
	picker_check(pick_option(H, "Pick", "Probe", options, 33) == 33, "an agent's pick returns the option's value")
	picker_check(pick_option(H, "Which book?", "Bookcase", shelf_rows, second_book) == second_book, "a pick among same-named books returns the book itself")
	picker_check(isnull(pick_option(H, "Pick", "Probe", list(options[2]))), "only options that are off: nothing to pick")
