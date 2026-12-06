// Focused native entry point. No metal contents/capacity/icon states are seeded.
// Only the client numeric prompt is replaced in a temporary production include.
var/list/stone_casting_ci_cases = list()
var/list/stone_casting_ci_sprites = list()

/mob/living/human/handle_ci/stone_casting_ci
	var/transfer_amount = 1
	var/transfer_prompts = 0
	// While a prompt is open: "click" pours reenter_source into reenter_target
	// again (lagged double-click); "away" moves reenter_source out of reach.
	var/reenter_mode = null
	var/obj/item/weapon/clay/mold/reenter_target = null
	var/obj/item/weapon/clay/mold/reenter_source = null

/mob/living/human/handle_ci/stone_casting_ci/getStatCoeff(statname)
	return 2

/proc/stone_casting_ci_amount(mob/living/human/handle_ci/stone_casting_ci/H, available)
	if (!istype(H))
		recipe_ci_fail("stone casting", "numeric prompt received another actor")
		return null
	H.transfer_prompts++
	var/mode = H.reenter_mode
	H.reenter_mode = null
	if (mode == "click")
		H.reenter_target.attackby(H.reenter_source, H)
	else if (mode == "away")
		H.reenter_source.loc = locate(4, 3, 1)
	return H.transfer_amount

/proc/stone_casting_ci_expect(condition, label)
	stone_casting_ci_cases += list(list("case" = label, "passed" = !!condition))
	if (!condition)
		recipe_ci_fail("stone casting", label)
	return condition

/proc/stone_casting_ci_heads(turf/T)
	var/count = 0
	for (var/obj/item/weapon/material/part/pickaxe/P in T)
		stone_casting_ci_expect(P.get_material_name() == "copper", "cast output retains copper material")
		count++
	return count

/proc/stone_casting_ci_export(obj/item/weapon/clay/mold/M, shape, surface, state)
	var/filename = "stone-casting-[shape]-[surface]-[state].png"
	var/icon/actual = getFlatIcon(M)
	stone_casting_ci_expect(fcopy(actual, filename), "engine PNG export: [shape]/[surface]/[state]")
	stone_casting_ci_sprites += list(list("file" = filename, "shape" = shape, "surface" = surface, "state" = state, "type" = "[M.type]", "icon_state" = M.icon_state, "color" = M.color, "capacity" = M.capacity, "material" = M.current_material))

/proc/stone_casting_ci_body()
	populate_material_list()
	map = new /obj/map_metadata/recipe_ci
	map.ordinal_age = 0
	// The anvil's mold outputs are research-gated (crafting_recipe_allowed), and
	// only build_research_tree() maps an output to its node.
	build_research_tree()
	for (var/node_id in research_nodes)
		var/list/entry = map.ensure_node_entry("recipe_ci", node_id)
		entry[RNODE_ENTRY_STATUS] = RNODE_DONE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.name_set_event = new
	GLOB.stat_set_event = new
	var/turf/T = locate(2,1,1)
	var/mob/living/human/handle_ci/stone_casting_ci/H = new(T)
	H.original_job_title = "Blacksmith"
	H.civilization = "recipe_ci"
	H.a_intent = I_HELP
	var/obj/structure/furnace/kiln/stone/K = new(T)
	var/obj/structure/anvil/stone/A = new(T)
	var/obj/item/weapon/clay/mold/claypot/fired/V = new(T)
	var/obj/item/stack/ore/copper/ore = new(T, 25, FALSE)
	V.attackby(ore, H)
	if (!stone_casting_ci_expect(ore.amount == 5 && V.contents_materials["copper"] == 20 && V.capacity == 0, "actual pot loading debits twenty ore and respects vessel capacity"))
		return
	K.attackby(V, H)
	stone_casting_ci_expect(V.loc == K, "actual kiln admission retains vessel")
	K.process()
	if (!stone_casting_ci_expect(V.loc == T && V.capacity == 20 && V.current_material == "copper" && !V.contents_materials.len, "actual kiln processing converts charged ore to copper"))
		return
	var/obj/item/weapon/clay/mold/claypot/fired/G = new(T)
	var/obj/item/stack/ore/gold/gold_ore = new(T, 6, FALSE)
	G.attackby(gold_ore, H)
	stone_casting_ci_expect(QDELETED(gold_ore), "actual loading consumes exhausted gold ore stack")
	K.attackby(G, H)
	K.process()
	if (!stone_casting_ci_expect(G.capacity == 6 && G.current_material == "gold", "actual kiln processing produces separate gold charge"))
		return
	// #5143: bronze bars were refused by jugs ("You cannot use this material on a kiln.").
	var/obj/item/weapon/clay/mold/clayjug/fired/J = new(T)
	var/obj/item/stack/material/bronze/bars = new(T)
	bars.amount = 2
	J.attackby(bars, H)
	stone_casting_ci_expect(QDELETED(bars) && J.contents_materials["bronze"] == 2, "bronze bars load into a clay jug")
	var/obj/item/stack/ore/tin/tin_ore = new(T, 3, FALSE)
	J.attackby(tin_ore, H)
	stone_casting_ci_expect(tin_ore.amount == 3 && J.contents_materials.len == 1, "a jug of bronze refuses tin ore")
	K.attackby(J, H)
	K.process()
	if (!stone_casting_ci_expect(J.capacity == 2 && J.current_material == "bronze", "actual kiln processing remelts bronze bars"))
		return
	var/obj/item/weapon/clay/mold/pickaxe/fired/sandstone/M = new(T)
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 1 && M.current_material == "copper" && V.capacity == 19 && V.current_material == "copper", "production pour moves one copper with matching debit")
	var/prompts_before = H.transfer_prompts
	M.attackby(G, H)
	stone_casting_ci_expect(M.capacity == 1 && M.current_material == "copper" && G.capacity == 6 && G.current_material == "gold" && H.transfer_prompts == prompts_before, "mixed-metal pour rejects before prompting despite free mold space")
	H.transfer_amount = 0
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 1 && V.capacity == 19, "zero transfer preserves source and target")
	H.transfer_amount = 999
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 3 && M.current_material == "copper" && V.capacity == 17 && V.current_material == "copper", "oversized request clamps to two free units and preserves metal")
	prompts_before = H.transfer_prompts
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 3 && V.capacity == 17 && H.transfer_prompts == prompts_before, "full mold refuses further transfer")
	for (var/iteration = 1, iteration <= 2, iteration++)
		A.attackby(M, H)
		stone_casting_ci_expect(stone_casting_ci_heads(T) == iteration && M.capacity == 0 && isnull(M.current_material) && M.icon_state == "pickaxe_mold_empty" && M.stone_mold && !QDELETED(M) && !A.in_use, "actual anvil creates one copper head and preserves reusable empty mold: [iteration]")
		if (iteration == 1)
			H.transfer_amount = 3
			M.attackby(V, H)
			stone_casting_ci_expect(M.capacity == 3 && V.capacity == 14, "same mold refills from remaining production copper")
	// Lagged double-click: a second pour issued while the first prompt is open
	// must be refused instead of paying again from stale amounts.
	H.reenter_target = M
	H.reenter_source = V
	H.reenter_mode = "click"
	H.transfer_amount = 2
	prompts_before = H.transfer_prompts
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 2 && M.current_material == "copper" && V.capacity == 12 && H.transfer_prompts == prompts_before + 1 && !M.pouring && !V.pouring, "repeated pour during an open prompt is refused and metal is conserved")
	// Source moved out of reach while the prompt is open: nothing transfers.
	H.reenter_mode = "away"
	H.transfer_amount = 1
	M.attackby(V, H)
	stone_casting_ci_expect(M.capacity == 2 && V.capacity == 12 && V.current_material == "copper" && !M.pouring && !V.pouring, "pour rechecks reach after the prompt")
	V.loc = T
	H.transfer_amount = 2
	V.attackby(M, H)
	stone_casting_ci_expect(M.capacity == 0 && isnull(M.current_material) && V.capacity == 14, "re-entry checks return their copper to the vessel")
	var/obj/item/weapon/clay/mold/pickaxe/fired/sandstone/gold_mold = new(T)
	H.transfer_amount = 3
	gold_mold.attackby(G, H)
	A.attackby(gold_mold, H)
	stone_casting_ci_expect(gold_mold.capacity == 3 && gold_mold.current_material == "gold" && G.capacity == 3 && G.current_material == "gold" && stone_casting_ci_heads(T) == 2 && !A.in_use, "stone anvil rejects gold without consuming metal or producing a head")
	// Export actual empty/filled stone and clay appearances for all eight shapes.
	// Both materials are filled and emptied through the same production pour proc.
	var/list/shapes = list("ingot" = /obj/item/weapon/clay/mold/fired, "axehead" = /obj/item/weapon/clay/mold/axehead/fired, "sword" = /obj/item/weapon/clay/mold/sword/fired, "knife" = /obj/item/weapon/clay/mold/knife/fired, "spearhead" = /obj/item/weapon/clay/mold/spearhead/fired, "pickaxe" = /obj/item/weapon/clay/mold/pickaxe/fired, "shovel" = /obj/item/weapon/clay/mold/shovel/fired, "arrowhead" = /obj/item/weapon/clay/mold/arrowhead/fired)
	H.transfer_amount = 1
	for (var/shape in shapes)
		var/clay_type = shapes[shape]
		var/stone_type = text2path("[clay_type]/sandstone")
		var/obj/item/weapon/clay/mold/stone = new stone_type(T)
		var/obj/item/weapon/clay/mold/clay = new clay_type(T)
		stone_casting_ci_export(stone, shape, "stone", "empty")
		stone_casting_ci_export(clay, shape, "clay", "empty")
		stone.attackby(V, H)
		clay.attackby(V, H)
		stone_casting_ci_expect(stone.capacity == 1 && clay.capacity == 1 && stone.current_material == "copper" && clay.current_material == "copper" && V.capacity == 12, "actual pours fill sprite pair: [shape]")
		stone_casting_ci_export(stone, shape, "stone", "full")
		stone_casting_ci_export(clay, shape, "clay", "full")
		V.attackby(stone, H)
		V.attackby(clay, H)
		stone_casting_ci_expect(stone.capacity == 0 && clay.capacity == 0 && isnull(stone.current_material) && isnull(clay.current_material) && V.capacity == 14 && V.current_material == "copper", "sprite charges returned by real pouring without loss: [shape]")
	stone_casting_ci_expect(ore.amount + V.capacity + 3 * stone_casting_ci_heads(T) == 25, "all copper conserved across ore, vessel and two cast outputs")
	// An alloy takes equal parts; the copper left over stays in the jug
	// (it used to vanish) and melts on the next firing.
	var/obj/item/weapon/clay/mold/clayjug/fired/AJ = new(T)
	var/obj/item/stack/ore/copper/alloy_copper = new(T, 5, FALSE)
	var/obj/item/stack/ore/tin/alloy_tin = new(T, 2, FALSE)
	AJ.attackby(alloy_copper, H)
	AJ.attackby(alloy_tin, H)
	K.attackby(AJ, H)
	K.process()
	stone_casting_ci_expect(AJ.capacity == 2 && AJ.current_material == "bronze" && AJ.contents_materials.len == 1 && AJ.contents_materials["copper"] == 3, "uneven bronze charge keeps the spare copper in the jug")
	AJ.capacity = 0
	AJ.current_material = null
	K.attackby(AJ, H)
	K.process()
	stone_casting_ci_expect(AJ.capacity == 3 && AJ.current_material == "copper" && !AJ.contents_materials.len, "the spare copper melts on the next firing")
	stone_casting_ci_expect(G.capacity + gold_mold.capacity == 6, "all gold preserved after rejected casting")

/proc/stone_casting_ci_flat_canvas()
	var/icon/expected = icon(icon('icons/32x32.dmi', "nothing"))
	expected.Insert(icon('icons/effects/effects.dmi', "nothing"), "", SOUTH, 1, 0)
	expected.Scale(32, 32)
	var/icon/painted = getFlatIcon(null)
	var/image/invisible_input = new
	invisible_input.alpha = 0
	var/icon/untouched = getFlatIcon(invisible_input)
	stone_casting_ci_expect(painted.Width() == expected.Width() && painted.Height() == expected.Height() && json_encode(icon_states(painted)) == json_encode(icon_states(expected)), "flat canvas preserves dimensions and states")
	var/pixels_match = TRUE
	for (var/x in 1 to 32)
		for (var/y in 1 to 32)
			if (painted.GetPixel(x, y) != expected.GetPixel(x, y))
				pixels_match = FALSE
	stone_casting_ci_expect(pixels_match, "flat canvas preserves every blank pixel")

	painted.DrawBox("#ff00ff", 2, 2, 2, 2)
	var/icon/later = getFlatIcon(null)
	var/blank_pixel = expected.GetPixel(2, 2)
	stone_casting_ci_expect(painted.GetPixel(2, 2) != blank_pixel, "painting the returned canvas changes the negative control")
	stone_casting_ci_expect(untouched.GetPixel(2, 2) == blank_pixel && later.GetPixel(2, 2) == blank_pixel, "painting one canvas leaves prior and later results blank")

	var/image/parent = new
	var/image/child = new(painted, icon_state = "")
	child.pixel_x = 4
	child.pixel_y = 5
	parent.overlays += child
	var/icon/layered = getFlatIcon(parent)
	stone_casting_ci_expect(layered.GetPixel(6, 7) == "#ff00ff" && layered.GetPixel(2, 2) == blank_pixel, "recursive overlay paints the marker only at its offset")

/proc/stone_casting_ci_flat_layers()
	var/icon/base = getFlatIcon(null)
	base.DrawBox("#00ff00", 2, 2, 2, 2)
	var/icon/red = getFlatIcon(null)
	red.DrawBox("#ff0000", 2, 2, 4, 2)
	var/icon/blue = getFlatIcon(null)
	blue.DrawBox("#0000ff", 3, 2, 4, 2)
	var/image/parent = new(base, icon_state = "")

	var/icon/base_only = getFlatIcon(parent)
	stone_casting_ci_expect(base_only.GetPixel(2, 2) == "#00ff00" && base_only.GetPixel(3, 2) == base.GetPixel(3, 2), "flat icon keeps the base with both layer lists empty")

	var/image/under_high = new(blue, icon_state = "", layer = 3)
	var/image/under_low = new(red, icon_state = "", layer = 2)
	parent.underlays += list(under_high, under_low)
	var/icon/underlay_only = getFlatIcon(parent)
	stone_casting_ci_expect(underlay_only.GetPixel(2, 2) == "#00ff00" && underlay_only.GetPixel(3, 2) == "#0000ff", "flat icon sorts underlays before drawing the base")

	var/image/over_first = new(blue, icon_state = "", layer = 3)
	var/image/over_second = new(red, icon_state = "", layer = 3)
	over_first.pixel_y = 2
	over_second.pixel_y = 2
	parent.overlays += list(over_first, over_second)
	var/icon/both = getFlatIcon(parent)
	stone_casting_ci_expect(both.GetPixel(3, 2) == "#0000ff" && both.GetPixel(3, 4) == "#ff0000", "flat icon draws both layer lists and keeps overlay insertion order for equal layers")

	parent.underlays.Cut()
	parent.overlays.Cut()
	parent.overlays += list(over_second, over_first)
	var/icon/overlay_only = getFlatIcon(parent)
	stone_casting_ci_expect(overlay_only.GetPixel(2, 2) == "#00ff00" && overlay_only.GetPixel(3, 2) == base.GetPixel(3, 2) && overlay_only.GetPixel(3, 4) == "#0000ff", "flat icon reverses equal-layer winners when the inputs are reversed")

	parent.overlays.Cut()
	var/image/over_low = new(red, icon_state = "", layer = 1)
	var/image/over_middle = new(red, icon_state = "", layer = 2)
	over_low.pixel_y = 2
	over_middle.pixel_y = 2
	parent.overlays += list(over_low, over_first, over_middle)
	var/icon/insert_before_last = getFlatIcon(parent)
	stone_casting_ci_expect(insert_before_last.GetPixel(3, 4) == "#0000ff", "flat icon compares the last overlay slot before appending")

	// A worn backpack is raised to layer + 0.02 over float-layer body overlays
	// (hair among them); a flattened portrait must keep it on top, as in game.
	parent.overlays.Cut()
	parent.layer = 4
	var/image/float_before = new(red, icon_state = "")
	var/image/raised = new(blue, icon_state = "", layer = 4.02)
	var/image/float_after = new(red, icon_state = "")
	float_before.layer = FLOAT_LAYER
	float_after.layer = FLOAT_LAYER
	parent.overlays += list(float_before, raised, float_after)
	var/icon/raised_over_float = getFlatIcon(parent)
	stone_casting_ci_expect(raised_over_float.GetPixel(3, 2) == "#0000ff" && raised_over_float.GetPixel(2, 2) == "#ff0000", "flat icon keeps a raised overlay over float-layer overlays added after it")

/proc/stone_casting_ci_flat_base_properties()
	var/icon/marker = getFlatIcon(null)
	var/icon/source_icon = new
	marker.DrawBox("#ff0000", 2, 2, 2, 2)
	source_icon.Insert(marker, "explicit", SOUTH, 1, 0)
	marker.DrawBox("#0000ff", 2, 2, 2, 2)
	source_icon.Insert(marker, "fallback", SOUTH, 1, 0)
	var/icon/default_icon = new
	marker.DrawBox("#00ff00", 2, 2, 2, 2)
	default_icon.Insert(marker, "explicit", SOUTH, 1, 0)
	marker.DrawBox("#ffff00", 2, 2, 2, 2)
	default_icon.Insert(marker, "fallback", SOUTH, 1, 0)

	var/image/source = new(source_icon, icon_state = "explicit")
	var/icon/explicit_base = getFlatIcon(source, deficon = default_icon, defstate = "fallback")
	stone_casting_ci_expect(explicit_base.GetPixel(2, 2) == "#ff0000", "flat icon selects the explicit icon and state over their defaults")

	source.icon_state = ""
	var/icon/default_state = getFlatIcon(source, deficon = default_icon, defstate = "fallback")
	stone_casting_ci_expect(default_state.GetPixel(2, 2) == "#0000ff", "flat icon selects the default state for an empty source state")

	source.icon = null
	source.icon_state = "explicit"
	var/icon/default_base = getFlatIcon(source, deficon = default_icon, defstate = "fallback")
	stone_casting_ci_expect(default_base.GetPixel(2, 2) == "#00ff00", "flat icon selects the default icon for a missing source icon")

	source.icon_state = ""
	var/icon/defaults = getFlatIcon(source, deficon = default_icon, defstate = "fallback")
	stone_casting_ci_expect(defaults.GetPixel(2, 2) == "#ffff00", "flat icon selects both defaults when both source properties are absent")

/proc/stone_casting_ci_flat_color()
	var/icon/base_icon = getFlatIcon(null)
	base_icon.DrawBox("#ff0000", 2, 2, 2, 2)
	base_icon.DrawBox("#00ff00", 3, 2, 3, 2)
	var/image/source = new(base_icon, icon_state = "")

	var/icon/untinted = getFlatIcon(source)
	stone_casting_ci_expect(untinted.GetPixel(2, 2) == "#ff0000" && untinted.GetPixel(3, 2) == "#00ff00", "flat icon preserves both source pixels without an appearance color")

	source.color = "#00ffff"
	var/icon/multiplied = getFlatIcon(source)
	stone_casting_ci_expect(multiplied.GetPixel(2, 2) == "#000000" && multiplied.GetPixel(3, 2) == "#00ff00", "flat icon multiplies both source pixels by a string appearance color")

	source.color = list(
		0, 0, 1, 0,
		0, 1, 0, 0,
		1, 0, 0, 0,
		0, 0, 0, 1,
		0, 0, 0, 0
	)
	var/icon/mapped = getFlatIcon(source)
	stone_casting_ci_expect(mapped.GetPixel(2, 2) == "#0000ff" && mapped.GetPixel(3, 2) == "#00ff00", "flat icon swaps red and blue through an appearance color matrix")

	var/icon/overlay_icon = getFlatIcon(null)
	overlay_icon.DrawBox("#ffffff", 2, 2, 2, 2)
	source.color = "#ff00ff"
	var/icon/tinted_before_overlay = getFlatIcon(source)
	tinted_before_overlay.Blend(overlay_icon, ICON_OVERLAY)
	stone_casting_ci_expect(tinted_before_overlay.GetPixel(2, 2) == "#ffffff", "flat icon early tint control leaves the overlaid pixel white")

	var/image/overlay = new(overlay_icon, icon_state = "")
	source.overlays += list(overlay)
	var/icon/composited = getFlatIcon(source)
	stone_casting_ci_expect(composited.GetPixel(2, 2) == "#ff00ff" && composited.GetPixel(3, 2) == "#000000", "flat icon applies the appearance color after overlay composition")

/proc/stone_casting_ci_flat_blend()
	var/icon/base = getFlatIcon(null)
	base.DrawBox("#0000ff", 2, 2, 3, 2)
	var/icon/marker = getFlatIcon(null)
	marker.DrawBox("#ff0000", 2, 2, 2, 2)
	var/image/source = new(base, icon_state = "")
	var/image/child = new(marker, icon_state = "")
	child.blend_mode = BLEND_ADD
	source.overlays += child
	var/icon/additive = getFlatIcon(source)
	// ICON_ADD makes a pixel transparent when either input is transparent.
	if (!stone_casting_ci_expect(additive.GetPixel(2, 2) == "#ff00ff" && isnull(additive.GetPixel(3, 2)), "flat icon blends a child overlay additively"))
		world.log << "[json_encode(list(additive.GetPixel(2, 2), additive.GetPixel(3, 2)))]"

	source.blend_mode = BLEND_MULTIPLY
	var/icon/parent_blend = getFlatIcon(source, defblend = BLEND_SUBTRACT)
	if (!stone_casting_ci_expect(parent_blend.GetPixel(2, 2) == "#ff00ff" && isnull(parent_blend.GetPixel(3, 2)), "flat icon keeps the child's additive blend with a parent mode and caller default"))
		world.log << "[json_encode(list(parent_blend.GetPixel(2, 2), parent_blend.GetPixel(3, 2)))]"

	source.overlays.Cut()
	child.blend_mode = BLEND_DEFAULT
	source.overlays += child
	var/icon/default_blend = getFlatIcon(source, defblend = BLEND_ADD)
	stone_casting_ci_expect(default_blend.GetPixel(2, 2) == "#ff0000" && default_blend.GetPixel(3, 2) == "#0000ff", "flat icon uses ordinary overlay for a default child despite the parent mode and caller default")

/proc/stone_casting_ci_flat_alpha()
	var/icon/base = getFlatIcon(null)
	base.DrawBox("#ff0000", 2, 2, 2, 2)
	var/icon/overlay = getFlatIcon(null)
	overlay.DrawBox("#0000ff", 3, 2, 3, 2)
	var/image/parent = new(base, icon_state = "")
	parent.overlays += image(overlay, icon_state = "")

	var/icon/opaque = getFlatIcon(parent)
	var/icon/expected = icon(opaque)
	expected.Blend(rgb(255, 255, 255, 128), ICON_MULTIPLY)
	stone_casting_ci_expect(opaque.GetPixel(2, 2) == "#ff0000" && opaque.GetPixel(3, 2) == "#0000ff", "flat icon at full alpha preserves the base and overlay")
	stone_casting_ci_expect(expected.GetPixel(2, 2) != opaque.GetPixel(2, 2) && expected.GetPixel(3, 2) != opaque.GetPixel(3, 2), "flat icon alpha control distinguishes an opaque base and overlay")

	parent.alpha = 128
	var/icon/translucent = getFlatIcon(parent)
	stone_casting_ci_expect(translucent.GetPixel(2, 2) == expected.GetPixel(2, 2) && translucent.GetPixel(3, 2) == expected.GetPixel(3, 2), "flat icon applies partial alpha after compositing the overlay")

	parent.alpha = 0
	var/icon/invisible = getFlatIcon(parent)
	var/icon/blank = getFlatIcon(null)
	stone_casting_ci_expect(invisible.GetPixel(2, 2) == blank.GetPixel(2, 2) && invisible.GetPixel(3, 2) == blank.GetPixel(3, 2), "flat icon returns blank for a fully transparent source")

/proc/stone_casting_ci_flat_direction()
	var/icon/marker = getFlatIcon(null)
	var/icon/directional = new
	marker.DrawBox("#ff0000", 2, 2, 2, 2)
	directional.Insert(marker, "marker", SOUTH, 1, 0)
	marker.DrawBox("#00ff00", 2, 2, 2, 2)
	directional.Insert(marker, "marker", NORTH, 1, 0)
	marker.DrawBox("#0000ff", 2, 2, 2, 2)
	directional.Insert(marker, "marker", EAST, 1, 0)
	marker.DrawBox("#ffff00", 2, 2, 2, 2)
	directional.Insert(marker, "marker", WEST, 1, 0)

	var/image/source = new(directional, icon_state = "marker", dir = NORTH)
	var/icon/explicit = getFlatIcon(source, defdir = EAST)
	stone_casting_ci_expect(explicit.GetPixel(2, 2) == "#00ff00", "flat icon keeps a non-south source direction over the default")
	var/icon/forced = getFlatIcon(source, defdir = EAST, always_use_defdir = TRUE)
	stone_casting_ci_expect(forced.GetPixel(2, 2) == "#0000ff", "flat icon honors the forced direction over a non-south source")

	source.dir = SOUTH
	var/icon/south = getFlatIcon(source)
	var/icon/fallback = getFlatIcon(source, defdir = WEST)
	stone_casting_ci_expect(south.GetPixel(2, 2) == "#ff0000" && fallback.GetPixel(2, 2) == "#ffff00", "flat icon uses the caller default for a south-facing source")

	var/image/parent = new
	parent.dir = NORTH
	parent.overlays += source
	var/icon/inherited = getFlatIcon(parent, defdir = EAST)
	stone_casting_ci_expect(inherited.GetPixel(2, 2) == "#00ff00", "flat icon passes the resolved parent direction to a south-facing overlay")

/proc/stone_casting_ci_capture_layer_order()
	var/obj/low = new
	var/obj/middle = new
	var/obj/high = new
	var/obj/tied = new
	low.layer = 1
	middle.layer = 2
	high.layer = 3
	tied.layer = 2

	var/list/empty = list()
	var/list/sorted = sort_atoms_by_layer(empty)
	stone_casting_ci_expect(sorted != empty && !sorted.len, "capture layer sort returns a fresh empty list")
	var/list/single = list(middle)
	sorted = sort_atoms_by_layer(single)
	stone_casting_ci_expect(sorted != single && sorted.len == 1 && sorted[1] == middle, "capture layer sort preserves a single atom")

	var/list/unsorted = list(low, high, middle)
	sorted = sort_atoms_by_layer(unsorted)
	stone_casting_ci_expect(sorted.len == 3 && sorted[1] == low && sorted[2] == middle && sorted[3] == high, "capture layer sort compares the final adjacent pair")
	stone_casting_ci_expect(unsorted[1] == low && unsorted[2] == high && unsorted[3] == middle, "capture layer sort leaves the input order intact")

	sorted = sort_atoms_by_layer(list(middle, low, tied))
	stone_casting_ci_expect(sorted.len == 3 && sorted[1] == low && sorted[2] == middle && sorted[3] == tied, "capture layer sort leaves equal compared layers in place")

	stone_casting_ci_expect(sort_atoms_by_layer(empty, in_place = TRUE) == empty && !empty.len, "capture in-place layer sort returns the empty input list")
	stone_casting_ci_expect(sort_atoms_by_layer(single, in_place = TRUE) == single && single.len == 1 && single[1] == middle, "capture in-place layer sort returns the singleton input list")

	var/list/private_atoms = list(middle, low, tied)
	var/list/in_place_result = sort_atoms_by_layer(private_atoms, in_place = TRUE)
	stone_casting_ci_expect(in_place_result == private_atoms, "capture in-place layer sort returns the input list")
	stone_casting_ci_expect(private_atoms.len == sorted.len && private_atoms[1] == sorted[1] && private_atoms[2] == sorted[2] && private_atoms[3] == sorted[3], "capture in-place layer sort preserves the copying sort order for tied layers")

/proc/run_stone_casting_checks()
	stone_casting_ci_flat_canvas()
	stone_casting_ci_flat_layers()
	stone_casting_ci_flat_base_properties()
	stone_casting_ci_flat_color()
	stone_casting_ci_flat_blend()
	stone_casting_ci_flat_alpha()
	stone_casting_ci_flat_direction()
	stone_casting_ci_body()
	stone_casting_ci_capture_layer_order()
	text2file(json_encode(list("cases" = stone_casting_ci_cases, "sprites" = stone_casting_ci_sprites, "limits" = "Headless getFlatIcon/MapColors output; no connected client, scene lighting, fuel cycle or save/load")), "stone-casting-checks.json")
	var/report = "Focused actual ore/pour/anvil path and engine sprite checks.\n"
	for (var/error in recipe_ci_errors)
		report += "FAIL [error]\n"
	report += recipe_ci_errors.len ? "FAIL\n" : "PASS\n"
	text2file(report, "recipe-checks.txt")
	del(world)
