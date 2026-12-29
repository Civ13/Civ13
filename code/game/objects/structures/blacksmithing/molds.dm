///////////RAW MOLDS/////////////
/obj/item/weapon/clay/mold
	name = "unfired clay ingot mold"
	desc = "An unfired mold."
	icon = 'icons/obj/metallurgy.dmi'
	icon_state = "ingot_mold_raw"
	base_icon = "ingot_mold"
	result = /obj/item/weapon/clay/mold/fired
	var/fired = FALSE
	var/list/contents_materials = list()
	var/capacity = 0
	var/max_capacity = 0
	var/current_material = null
	var/craftable_classes = null
	// Stone variants retain the existing casting/prototype type contracts.
	var/stone_mold = FALSE
	// Set while a pour prompt is open on this mold (as source or target), so a
	// lagged double-click cannot open a second prompt that pays from stale values.
	var/tmp/pouring = FALSE

/obj/item/weapon/clay/mold/update_icon()
	..()
	if (!fired)
		icon_state = "[base_icon]_raw"
	else if (capacity > 0)
		icon_state = "[base_icon]_full"
	else
		icon_state = "[base_icon]_empty"

/obj/item/weapon/clay/mold/examine(mob/user)
	..()
	if (capacity > 0)
		to_chat(user, "Has [capacity] unit[capacity > 1 ? "s" : ""] of [current_material] in it.")
	if (contents_materials.len)
		for (var/i in contents_materials)
			if (contents_materials[i]>0)
				to_chat(user, "Has <b>[contents_materials[i]]</b> unit[contents_materials[i] > 1 ? "s" : ""] of [i] in it.")
	if (max_capacity > 0)
		to_chat(user, "Has a maximum capacity of <b>[max_capacity]</b> units.")
// Raw charge and molten metal share the same space.
/// Returns how much more metal the mold can still hold.
/obj/item/weapon/clay/mold/proc/free_capacity()
	var/used_capacity = capacity
	for (var/metal in contents_materials)
		used_capacity += contents_materials[metal]
	return max(0, max_capacity - used_capacity)

// TRUE when ML can pour into src right now: both fired, same or no target metal,
// free space, metal in the source, and both still within the user's reach.
/// Returns TRUE when mold ML can pour its metal into this mold for user.
/obj/item/weapon/clay/mold/proc/can_receive_pour(obj/item/weapon/clay/mold/ML, mob/user)
	if (QDELETED(src) || QDELETED(ML) || QDELETED(user) || ML == src)
		return FALSE
	if (!fired || !ML.fired || ML.capacity <= 0 || !ML.current_material || !free_capacity())
		return FALSE
	if (current_material && current_material != ML.current_material)
		return FALSE
	if (user.incapacitated())
		return FALSE
	var/turf/user_turf = get_turf(user)
	for (var/obj/item/weapon/clay/mold/M in list(src, ML))
		var/turf/mold_turf = get_turf(M)
		if (!user_turf || !mold_turf || mold_turf.z != user_turf.z || !within_reach(user, M, 1))
			return FALSE
	return TRUE

/obj/item/weapon/clay/mold/attackby(obj/item/I as obj, mob/user as mob)
	if (!fired)
		to_chat(user, "<span class='warning'>[src] is unfired!</span>")
		return
	if (istype(I, /obj/item/weapon/clay/mold))
		var/obj/item/weapon/clay/mold/ML = I
		if (!ML.fired)
			to_chat(user, "<span class='warning'>[ML] is unfired!</span>")
			return
		if (ML.pouring || pouring)
			to_chat(user, "<span class='warning'>Finish the current pour first.</span>")
			return
		if (can_receive_pour(ML, user))
			var/amt_to_transfer = min(free_capacity(), ML.capacity)
			pouring = TRUE
			ML.pouring = TRUE
			var/input = player_input(user, "How much of the [ML.current_material] do you want to transfer? Free capacity: [amt_to_transfer]", "Transfer", amt_to_transfer, "num", null, FALSE)
			pouring = FALSE
			ML.pouring = FALSE
			if (!isnum(input) || input <= 0)
				return
			if (!can_receive_pour(ML, user))
				to_chat(user, "<span class='warning'>You can't pour that now.</span>")
				return
			amt_to_transfer = min(input, free_capacity(), ML.capacity)
			user.visible_message("[user] pours [amt_to_transfer] unit[amt_to_transfer > 1 ? "s" : ""] of [ML.current_material] into \the [src].")
			current_material = ML.current_material
			capacity += amt_to_transfer
			ML.capacity = max(ML.capacity - amt_to_transfer, 0)
			if (!ML.capacity)
				ML.current_material = null
			ML.update_icon()
			update_icon()
	else if (istype(I, /obj/item/stack/ore) || istype(I, /obj/item/stack/material))
		if (istype(src, /obj/item/weapon/clay/mold/clayjug) || istype(src, /obj/item/weapon/clay/mold/claypot))
			var/obj/item/stack/O = I
			var/metal = vessel_metal_key(O)
			if (!metal)
				to_chat(user, "<span class='warning'>\The [O] can't be melted in \the [src]. Use metal ore or metal bars.</span>")
				return
			if (!vessel_accepts_metal(metal))
				to_chat(user, "<span class='warning'>\The [O] can't be mixed with what is already in \the [src].</span>")
				return
			var/room = free_capacity()
			if (!room)
				to_chat(user, "<span class='warning'>[src] is full!</span>")
				return
			var/cap_to_add = min(room, O.amount)
			if (metal in contents_materials)
				contents_materials[metal] += cap_to_add
			else
				contents_materials[metal] = cap_to_add
			O.amount -= cap_to_add
			if (O.amount <= 0)
				qdel(O)
			else
				O.update_icon()
			to_chat(user, "You put some [O] in \the [src].")
			return

// Smelting vessels take metal ore or bars (#5143: bronze bars were refused).
// Returns the contents_materials key the kiln melts it into, or null.
/// Returns the metal name for stack O, or null if it is not a metal this vessel accepts.
/obj/item/weapon/clay/mold/proc/vessel_metal_key(obj/item/stack/O)
	var/obj/item/stack/ore/casting_scrap/pieces = O
	if (istype(pieces)) // sand_casting.dm
		return istype(pieces, /obj/item/stack/ore/casting_scrap/iron) ? null : pieces.scrap_metal // iron needs a blast furnace
	if (istype(O, /obj/item/stack/ore))
		for (var/metal in list("gold", "silver", "copper", "tin", "lead", "zinc"))
			if (istype(O, text2path("/obj/item/stack/ore/[metal]")))
				return metal
		return null
	if (istype(O, /obj/item/stack/material))
		var/obj/item/stack/material/MT = O
		if (MT.default_type in list("gold", "silver", "copper", "tin", "lead", "zinc", "iron", "steel", "bronze", "brass"))
			return MT.default_type
	return null

// One metal at a time, except copper with tin (bronze) or zinc (brass), which the kiln alloys.
/// Returns TRUE when the vessel may take the given metal alongside what it already holds.
/obj/item/weapon/clay/mold/proc/vessel_accepts_metal(metal)
	if (!contents_materials.len || (metal in contents_materials))
		return TRUE
	if (contents_materials.len != 1)
		return FALSE
	var/other = contents_materials[1]
	if (metal == "copper")
		return other == "tin" || other == "zinc"
	return other == "copper" && (metal == "tin" || metal == "zinc")

/obj/item/weapon/clay/mold/axehead
	name = "unfired clay axehead mold"
	icon_state = "axehead_mold_raw"
	base_icon = "axehead_mold"
	result = /obj/item/weapon/clay/mold/axehead/fired


/obj/item/weapon/clay/mold/sword
	name = "unfired clay sword mold"
	icon_state = "sword_mold_raw"
	base_icon = "sword_mold"
	result = /obj/item/weapon/clay/mold/sword/fired


/obj/item/weapon/clay/mold/knife
	name = "unfired clay knife mold"
	icon_state = "knife_mold_raw"
	base_icon = "knife_mold"
	result = /obj/item/weapon/clay/mold/knife/fired


/obj/item/weapon/clay/mold/spearhead
	name = "unfired clay spearhead mold"
	icon_state = "spearhead_mold_raw"
	base_icon = "spearhead_mold"
	result = /obj/item/weapon/clay/mold/spearhead/fired


/obj/item/weapon/clay/mold/pickaxe
	name = "unfired clay pickaxe mold"
	icon_state = "pickaxe_mold_raw"
	base_icon = "pickaxe_mold"
	result = /obj/item/weapon/clay/mold/pickaxe/fired


/obj/item/weapon/clay/mold/shovel
	name = "unfired clay shovel mold"
	icon_state = "shovel_mold_raw"
	base_icon = "shovel_mold"
	result = /obj/item/weapon/clay/mold/shovel/fired


/obj/item/weapon/clay/mold/arrowhead
	name = "unfired clay arrowhead mold"
	icon_state = "arrowhead_mold_raw"
	base_icon = "arrowhead_mold"
	result = /obj/item/weapon/clay/mold/arrowhead/fired


/obj/item/weapon/clay/mold/claypot
	name = "unfired clay blacksmith pot"
	desc = "An unfired blacksmith pot."
	icon_state = "clay_pot_raw"
	base_icon = "clay_pot"
	result = /obj/item/weapon/clay/mold/claypot/fired

/obj/item/weapon/clay/mold/clayjug
	name = "unfired clay blacksmith jug"
	desc = "An unfired blacksmith jug."
	icon_state = "clay_jug_raw"
	base_icon = "clay_jug"
	result = /obj/item/weapon/clay/mold/clayjug/fired

// One mold for every cast machine part; the shape is picked at the anvil.
/obj/item/weapon/clay/mold/parts
	name = "unfired clay parts mold"
	desc = "An unfired mold with the shapes of a toothed wheel, a bushing and a bar pressed into it."
	icon = 'icons/obj/machine_parts.dmi'
	icon_state = "parts_mold_raw"
	base_icon = "parts_mold"
	result = /obj/item/weapon/clay/mold/parts/fired

/obj/item/weapon/clay/mold/key
	name = "unfired clay guard key mold"
	icon_state = "key_mold_raw"
	base_icon = "key_mold"
	result = /obj/item/weapon/clay/mold/key/fired
//////FIRED MOLDS/////////
/obj/item/weapon/clay/mold/fired
	name = "ingot mold"
	desc = "A mold."
	icon_state = "ingot_mold_empty"
	base_icon = "ingot_mold"
	fired = TRUE
	craftable_classes = "ingots"
	max_capacity = 100

/obj/item/weapon/clay/mold/axehead/fired
	name = "axehead mold"
	icon_state = "axehead_mold_empty"
	base_icon = "axehead_mold"
	fired = TRUE
	craftable_classes = "axes"
	max_capacity = 10

/obj/item/weapon/clay/mold/sword/fired
	name = "sword mold"
	icon_state = "sword_mold_empty"
	base_icon = "sword_mold"
	fired = TRUE
	craftable_classes = "swords"
	max_capacity = 40

/obj/item/weapon/clay/mold/knife/fired
	name = "knife mold"
	icon_state = "knife_mold_empty"
	base_icon = "knife_mold"
	fired = TRUE
	craftable_classes = "knives"
	max_capacity = 20

/obj/item/weapon/clay/mold/spearhead/fired
	name = "spearhead mold"
	icon_state = "spearhead_mold_empty"
	base_icon = "spearhead_mold"
	fired = TRUE
	craftable_classes = "spearheads"
	max_capacity = 3

/obj/item/weapon/clay/mold/pickaxe/fired
	name = "pickaxe mold"
	icon_state = "pickaxe_mold_empty"
	base_icon = "pickaxe_mold"
	fired = TRUE
	craftable_classes = "pickaxes"
	max_capacity = 3

/obj/item/weapon/clay/mold/shovel/fired
	name = "shovel mold"
	icon_state = "shovel_mold_empty"
	base_icon = "shovel_mold"
	fired = TRUE
	craftable_classes = "shovels"
	max_capacity = 3

/obj/item/weapon/clay/mold/arrowhead/fired
	name = "arrowhead mold"
	icon_state = "arrowhead_mold_empty"
	base_icon = "arrowhead_mold"
	fired = TRUE
	craftable_classes = "arrowheads"
	max_capacity = 50

/obj/item/weapon/clay/mold/parts/fired
	name = "parts mold"
	desc = "A mold for machine parts: gear sets, shafts and bushings. Fill it from a blacksmith pot, then work it on an anvil."
	icon_state = "parts_mold_empty"
	fired = TRUE
	craftable_classes = "parts"
	max_capacity = 12

/obj/item/weapon/clay/mold/claypot/fired
	name = "clay blacksmith pot"
	desc = "A blacksmith pot."
	icon_state = "clay_pot_empty"
	base_icon = "clay_pot"
	fired = TRUE
	max_capacity = 20

/obj/item/weapon/clay/mold/clayjug/fired
	name = "clay blacksmith jug"
	desc = "A blacksmith jug."
	icon_state = "clay_jug_empty"
	base_icon = "clay_jug"
	fired = TRUE
	max_capacity = 70

/obj/item/weapon/clay/mold/key/fired
	name = "key mold"
	icon_state = "key_mold_empty"
	base_icon = "key_mold"
	fired = TRUE
	craftable_classes = "keys"
	max_capacity = 3

// Carved sandstone molds inherit each fired shape so existing pouring, anvil
// classes and research-prototype checks accept both materials. No clay vessels
// or key molds are added. The color matrix desaturates and tints existing art.
#define SANDSTONE_MOLD_COLOR list(0.255,0.227,0.142,0, 0.501,0.446,0.279,0, 0.097,0.086,0.054,0, 0,0,0,1, 0,0,0,0)

/obj/item/weapon/clay/mold/fired/sandstone
	name = "sandstone ingot mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/axehead/fired/sandstone
	name = "sandstone axehead mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/sword/fired/sandstone
	name = "sandstone sword mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/knife/fired/sandstone
	name = "sandstone knife mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/spearhead/fired/sandstone
	name = "sandstone spearhead mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/pickaxe/fired/sandstone
	name = "sandstone pickaxe mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/shovel/fired/sandstone
	name = "sandstone shovel mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

/obj/item/weapon/clay/mold/arrowhead/fired/sandstone
	name = "sandstone arrowhead mold"
	desc = "A reusable mold carved from sandstone. Ready for pouring without firing; use a fired clay blacksmith pot or jug to supply molten metal, then work the filled mold on an anvil."
	stone_mold = TRUE
	result = null
	color = SANDSTONE_MOLD_COLOR

#undef SANDSTONE_MOLD_COLOR

/proc/stone_mold_type(result_type)
	if (!ispath(result_type, /obj/item/weapon/clay/mold))
		return FALSE
	var/obj/item/weapon/clay/mold/M = result_type
	return initial(M.stone_mold)

/proc/stone_mold_tool_available(mob/living/human/H, obj/item/I, role)
	if (QDELETED(H) || QDELETED(I) || I.woodwork_owner || (!isnull(I.health) && I.health <= 0))
		return FALSE
	if (!(I.loc == H && H.get_inventory_slot(I)) && !(isturf(I.loc) && I.loc == get_turf(H)))
		return FALSE
	return role == "chisel" ? istype(I, /obj/item/weapon/chisel) : (istype(I, /obj/item/weapon/hammer) || istype(I, /obj/item/weapon/gongmallet))

// This datum is owned only by the local crafting call, never stored on an atom.
/datum/stone_mold_carving
	var/mob/living/human/actor
	var/obj/item/stack/material/sandstone/stock
	var/datum/stack_recipe/recipe
	var/atom/stock_loc
	var/turf/site
	var/datum/save_epoch
	var/list/tools = list()

/datum/stone_mold_carving/New(obj/item/stack/S, mob/living/human/H, datum/stack_recipe/R)
	..()
	actor = H
	if (istype(S, /obj/item/stack/material/sandstone))
		stock = S
	recipe = R
	stock_loc = S.loc
	site = get_turf(H)
	save_epoch = persistence_admission_identity
	if (!istype(H))
		return
	for (var/role in list("chisel", "hammer"))
		for (var/slot in (list(slot_l_hand, slot_r_hand) + slot_equipment_priority))
			var/obj/item/I = H.get_equipped_item(slot)
			if (stone_mold_tool_available(H, I, role))
				tools[role] = I
				break
		if (!tools[role])
			var/visited = 0
			for (var/atom/movable/A in storey_contents(site, H))
				if (++visited > 32)
					break
				if (istype(A, /obj/item) && stone_mold_tool_available(H, A, role))
					tools[role] = A
					break

/datum/stone_mold_carving/proc/valid()
	if (QDELETED(actor) || QDELETED(stock) || actor.incapacitated() || !recipe || !stone_mold_type(recipe.result_type))
		return FALSE
	if (persistence_save_in_progress || persistence_active_operation || persistence_load_recovery_required || save_epoch != persistence_admission_identity)
		return FALSE
	if (actor.woodwork_owner || stock.woodwork_owner || stock.loc != stock_loc || !stock.crafting_stack_accessible(actor) || get_turf(actor) != site)
		return FALSE
	var/material/actual = stock.get_material()
	if (!actual || actual.type != /material/sandstone || !stock.can_use(recipe.req_amount))
		return FALSE
	var/node = get_recipe_node_req("[recipe.result_type]")
	if (!map || !node || !crafting_node_allowed(actor, node))
		return FALSE
	for (var/role in list("chisel", "hammer"))
		if (!stone_mold_tool_available(actor, tools[role], role))
			return FALSE
	return TRUE
