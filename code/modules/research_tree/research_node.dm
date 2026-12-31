// ============================================================
// Research Tree - node datum + global registry
// ------------------------------------------------------------
// A node is one "invention" in the tree. Nodes are faction-agnostic
// (shared definitions); per-faction progress lives on the map
// metadata (see research_faction.dm).
//
// Phase 0 ships a tiny stub tree so benches have something real to
// research. Phase 2 replaces build_research_tree() with the ~60-120
// nodes clustered from the crafting catalogue.
// ============================================================

// id => /datum/research_node
var/global/list/research_nodes = list()

// Nodes that exist only on book-research worlds (see /datum/research_node/book_only).
var/global/list/book_only_research_nodes = list("emergency_medicine", "soil_science", "crop_breeding", "support_weapons", "guided_weapons")

// Whether a node plays no part on this world: a book-only node off a
// book-research world.
/proc/research_node_dormant(datum/research_node/N)
	return istype(N) && N.book_only && !(map && map.book_research_enabled())

// result-path string (recipe field i[3]) => required node id.
// Populated in build_research_tree(). A recipe present here is gated on
// its node being DONE for the faction instead of the legacy research
// thresholds; recipes NOT present here keep using thresholds unchanged.
var/global/list/recipe_node_requirements = list()

/proc/get_recipe_node_req(result_path_string)
	if (is_basic_crafting_recipe(result_path_string))
		return null
	return recipe_node_requirements[result_path_string]

// The research node a sample teaches: the mapping of its nearest mapped type.
// A subtype with its own node (a knife sheath under the sword sheath) teaches
// that node, not its parent's.
/proc/research_sample_node(obj/W)
	if (!W)
		return null
	get_node_recipe_paths(null) // builds recipe_paths_by_node
	var/best_node = null
	var/best_len = 0
	for (var/nid in recipe_paths_by_node)
		for (var/ptype in recipe_paths_by_node[nid])
			// Ancestor paths are prefixes, so the longest match is the nearest.
			var/plen = length("[ptype]")
			if (plen > best_len && istype(W, ptype))
				best_len = plen
				best_node = nid
	return best_node

// Reverse index: node id => list of unique recipe display names it unlocks.
// Built lazily (not at boot) and cached, since craftlist_lists is only
// populated partway through world/New() -- by the time any player actually
// opens a bench UI, boot has long finished, so there's no ordering hazard.
// "global" is representative enough for a UI hint list even though a few
// faction-specific catalogues rename or add entries.
var/global/list/recipe_names_by_node = null

/proc/get_node_recipe_names(node_id)
	if (!recipe_names_by_node)
		recipe_names_by_node = list()
		for (var/list/i in craftlist_lists["global"])
			if (!istype(i) || i.len < 3)
				continue
			var/node_req = get_recipe_node_req(i[3])
			if (!node_req)
				continue
			var/list/names = recipe_names_by_node[node_req]
			if (!names)
				names = list()
				recipe_names_by_node[node_req] = names
			if (!(i[2] in names))
				names += i[2]
	var/list/result = recipe_names_by_node[node_id]
	return result ? result : list()

// Reverse index: node id => list of result TYPE PATHS it unlocks. Used to decide
// whether a fed item is a valid "sample" for the node being researched (studying
// an existing example of what the tech produces -- reverse-engineering). Built
// straight from recipe_node_requirements (result path => node), text2path'd once
// and cached.
var/global/list/recipe_paths_by_node = null

/proc/get_node_recipe_paths(node_id)
	if (!recipe_paths_by_node)
		recipe_paths_by_node = list()
		for (var/path_string in recipe_node_requirements)
			var/nid = recipe_node_requirements[path_string]
			var/ptype = text2path(path_string)
			if (!ptype)
				continue
			var/list/paths = recipe_paths_by_node[nid]
			if (!paths)
				paths = list()
				recipe_paths_by_node[nid] = paths
			paths += ptype
	var/list/result = recipe_paths_by_node[node_id]
	return result ? result : list()

// Grid column layout for the tree UI: one BLOCK of columns per era, in era
// order, with each era-changing capstone (PROTOTYPE mode) given its own
// single dedicated column sitting between the block it graduates FROM and
// the block it starts. So: [era0 nodes...][capstone->era1][era1 nodes...]
// [capstone->era2][era2 nodes...] and so on. Within an era's own block, a
// node normally sits at the block's first column, UNLESS it depends on
// ANOTHER regular (non-capstone) node of the SAME era -- e.g. Rifling (era4)
// depends on Steelmaking (era4) -- in which case it shifts one column further
// into the block per level of that same-era chain ("plus extras if
// dependent"). Prereqs from earlier eras (or the block's own capstone, which
// always sits immediately before it) never need to shift anything within the
// block: they're already satisfied by an earlier column purely from block
// ordering. Every capstone in the current tree has all of its own prereqs in
// strictly earlier eras, so it can always take a single column safely.
var/global/list/node_grid_col_cache = null

/proc/get_node_grid_col(node_id)
	if (!node_grid_col_cache)
		build_tree_grid_columns()
	var/col = node_grid_col_cache[node_id]
	return col ? col : 1

/proc/build_tree_grid_columns()
	node_grid_col_cache = list()
	// Each standalone tree (Main, Agriculture, ...) is laid out in its own grid
	// and so gets its own column numbering, reset to 1 per tree. Discover the
	// trees in registration order (Main first).
	var/list/trees = list()
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		if (!(N.tree in trees))
			trees += N.tree
	for (var/tree_name in trees)
		var/col_cursor = 1
		var/list/tree_node_ids = list()   // this tree's nodes, for the normalize pass
		for (var/era = 0, era <= LATEST_ORDINAL_AGE, era++)
			// This tree's regular (non-capstone) nodes for this era.
			var/list/regular_ids = list()
			for (var/node_id in research_nodes)
				var/datum/research_node/N = research_nodes[node_id]
				if (N.tree == tree_name && N.era_tier == era && N.mode != RESEARCH_MODE_PROTOTYPE)
					regular_ids += node_id
			var/list/local_depth = list()
			var/block_width = 0
			for (var/node_id in regular_ids)
				block_width = max(block_width, get_local_era_depth(node_id, regular_ids, local_depth))
			for (var/node_id in regular_ids)
				node_grid_col_cache[node_id] = col_cursor + local_depth[node_id] - 1
				tree_node_ids += node_id
			col_cursor += max(block_width, 1)
			// The capstone that graduates era -> era+1 (if any) gets the next
			// column, immediately after this era's block.
			for (var/node_id in research_nodes)
				var/datum/research_node/N = research_nodes[node_id]
				if (N.tree == tree_name && N.mode == RESEARCH_MODE_PROTOTYPE && N.era_tier == era + 1)
					node_grid_col_cache[node_id] = col_cursor
					col_cursor++
					tree_node_ids += node_id
		// Normalize: a tree whose earliest node isn't era 0 (e.g. Agriculture
		// starts at era 2) would otherwise render with empty leading columns.
		// Shift the whole tree left so its leftmost node sits at column 1.
		if (tree_node_ids.len)
			var/min_col = 0
			for (var/node_id in tree_node_ids)
				if (!min_col || node_grid_col_cache[node_id] < min_col)
					min_col = node_grid_col_cache[node_id]
			if (min_col > 1)
				for (var/node_id in tree_node_ids)
					node_grid_col_cache[node_id] -= (min_col - 1)

// Depth within a single era's block: 1 for a node with no SAME-ERA regular
// prereq, otherwise 1 + the deepest such prereq's local depth. Prereqs
// outside regular_ids (earlier eras, or this era's own capstone) don't count
// -- they're already positioned before the block regardless.
/proc/get_local_era_depth(node_id, list/regular_ids, list/memo)
	if (memo[node_id])
		return memo[node_id]
	var/datum/research_node/N = get_research_node(node_id)
	var/depth = 1
	for (var/req in N.prereqs)
		if (req in regular_ids)
			depth = max(depth, get_local_era_depth(req, regular_ids, memo) + 1)
	memo[node_id] = depth
	return depth

/datum/research_node
	var/id = null                    // unique string key, e.g. "basic_tools"
	var/name = "research node"       // display name
	var/category = "General"         // grouping (mirrors crafting subtitles)
	var/desc = ""                    // flavour / what it unlocks
	var/list/prereqs = list()        // list of node ids that must be DONE first
	var/cost_ticks = 100             // analysis ticks needed to complete
	var/min_bench_tier = 0           // lowest bench tier that can research this
	// Era this node belongs to (ordinal_age). Nodes at era_tier <= the map's
	// current ordinal_age are BASELINE: auto-granted to every faction and to
	// factionless players (you never re-research past eras). Only frontier
	// nodes (era_tier > current era) actually need bench/book/prototype work.
	var/era_tier = 0
	var/mode = RESEARCH_MODE_ANALYSIS
	// Which standalone tree/tab this node lives in for the bench UI. "Main" is
	// the default; specialized trees (e.g. "Agriculture") render as their own
	// switchable tab. Columns are laid out independently per tree.
	var/tree = "Main"
	var/list/unlocks = list()        // recipe ids / feature flags (wired in Phase 1)
	// TRUE for nodes that exist only on book-research worlds: elsewhere they
	// are never done, never listed at a bench and unlock nothing.
	var/book_only = FALSE
	// Alternate-completion payloads (used in later phases):
	var/prototype_type = null        // PROTOTYPE mode: item type to build & consume
	var/book_subject = null          // BOOK mode: matching research-book subject
	var/tmp/prototype_name_cache = null // lazily-resolved display name of prototype_type

/datum/research_node/New(_id, _name, _category, _cost_ticks = 100, _min_bench_tier = 0, _mode = RESEARCH_MODE_ANALYSIS, list/_prereqs = null, _era_tier = 0, _prototype_type = null, _tree = "Main")
	..()
	id = _id
	name = _name
	category = _category
	cost_ticks = _cost_ticks
	min_bench_tier = _min_bench_tier
	mode = _mode
	era_tier = _era_tier
	prototype_type = _prototype_type
	tree = _tree
	if (_prereqs)
		prereqs = _prereqs

/datum/research_node/proc/has_portable_research_prototype()
	return mode == RESEARCH_MODE_PROTOTYPE && ispath(prototype_type, /obj/item)

// Human-readable name of the item this PROTOTYPE node needs, so the UI can tell
// the researcher what to build instead of leaving them guessing. Resolved once
// by briefly instantiating the type in nullspace, then cached (only the handful
// of prototype nodes ever hit this, once each).
/datum/research_node/proc/prototype_display_name()
	if (!prototype_type)
		return null
	if (isnull(prototype_name_cache))
		var/atom/A = new prototype_type()
		prototype_name_cache = A ? "[A.name]" : "[prototype_type]"
		if (A)
			qdel(A)
	return prototype_name_cache

// Registers a node, warning on duplicate ids so tree authoring mistakes surface.
/proc/register_research_node(datum/research_node/N)
	if (!istype(N) || !N.id)
		return
	if (research_nodes[N.id])
		log_debug("research_tree: duplicate node id '[N.id]' ignored")
		return
	research_nodes[N.id] = N

/proc/get_research_node(node_id)
	return research_nodes[node_id]

// Called once at world setup. Phase 0 = stub content only.
/proc/build_research_tree()
	research_nodes = list()

	// Args: id, name, category(layer), cost_ticks, min_bench_tier, mode, prereqs, era_tier
	// Three intersecting layers (Industrial/Military/Health) plus the Tailoring
	// and Agriculture specialist trees, laddered across the 9 eras. Capstones
	// (PROTOTYPE mode) advance the age.
	// Groundwork order (Val, 2026-11-14): a prereq must be a real need - the
	// same craft one step earlier, the material the thing is made of, or the
	// power that drives it - never just "the previous era's node". Tools,
	// metals and power are the trunk every late branch may lean on; a node
	// that is one era's flavour of a craft (Irrigation, Imperial Architecture,
	// Classical Dress, Siege Engines, Mail & Plate) is a side node nothing
	// later needs. No civil node needs a military one. tests/research_tree_order
	// holds these rules.
	// Rebalanced 2026-07: recipe unlocks re-clustered from the actual crafting
	// catalogue so every node earns its place (see recipe_node_requirements).
	// --- Industrial: Toolmaking ---
	register_research_node(new /datum/research_node("basic_tools", "Basic Toolmaking", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("iron_tools", "Iron Tools", "Industrial", 130, 0, RESEARCH_MODE_ANALYSIS, list("basic_tools","iron_smithing"), 1))
	register_research_node(new /datum/research_node("machined_tools", "Machined Tools", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("iron_tools","steelmaking"), 4))
	register_research_node(new /datum/research_node("power_tools", "Power Tools", "Industrial", 270, 5, RESEARCH_MODE_ANALYSIS, list("machined_tools","electricity"), 6))
	// --- Industrial: Metallurgy ---
	// Prototype: a cast axehead mold (gated on stone_arms, era-0 baseline --
	// always available, so it can never be circular with bronze_working itself).
	register_research_node(new /datum/research_node("bronze_working", "Bronze Working", "Industrial", 142, 0, RESEARCH_MODE_PROTOTYPE, list("basic_tools"), 1, /obj/item/weapon/clay/mold/axehead))
	// Iron is Classical (313 B.C. is the Iron Age); Watermills opens the
	// Medieval age instead (2026-11-30).
	register_research_node(new /datum/research_node("iron_smithing", "Iron Smithing", "Industrial", 195, 0, RESEARCH_MODE_ANALYSIS, list("bronze_working"), 1))
	register_research_node(new /datum/research_node("steelmaking", "Steelmaking", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("blast_furnaces"), 4))
	// Japanese iron-sand steel (tatara.dm): iron sand smelted in a clay
	// furnace, so steel without rock ore. A trunk metal: Iron Smithing's clay
	// mould already teaches the clay work.
	register_research_node(new /datum/research_node("tatara_smelting", "Tatara Smelting", "Industrial", 165, 1, RESEARCH_MODE_ANALYSIS, list("iron_smithing"), 2))
	// Crucible steel (crucible_steel.dm): wootz cakes from iron and charcoal
	// sealed in clay crucibles and fired in a kiln under a bellows blast.
	register_research_node(new /datum/research_node("crucible_steel", "Crucible Steel", "Industrial", 165, 1, RESEARCH_MODE_ANALYSIS, list("iron_smithing"), 2))
	// Blast furnaces driven by water power, coke, and refining pig iron into
	// wrought iron and blister steel in bulk (steel_works.dm). A trunk metal.
	register_research_node(new /datum/research_node("blast_furnaces", "Blast Furnaces & Coke", "Industrial", 200, 2, RESEARCH_MODE_ANALYSIS, list("iron_smithing","watermills"), 3))
	// Ore processing and quicksilver (mercury.dm, docs/mercury.md): washing and
	// stamping ore, then mercury amalgamation, then powered milling.
	register_research_node(new /datum/research_node("ore_dressing", "Ore Dressing", "Industrial", 165, 1, RESEARCH_MODE_ANALYSIS, list("resource_processing"), 2))
	register_research_node(new /datum/research_node("deep_quarrying", "Deep Quarrying", "Industrial", 185, 3, RESEARCH_MODE_ANALYSIS, list("ore_dressing"), 4))
	register_research_node(new /datum/research_node("amalgamation", "Amalgamation", "Industrial", 200, 2, RESEARCH_MODE_ANALYSIS, list("ore_dressing","apothecary"), 3))
	// Open hearth steel (steel_works.dm): pig iron and scrap melted slowly into fine steel.
	register_research_node(new /datum/research_node("open_hearth", "Open Hearth Steel", "Industrial", 235, 4, RESEARCH_MODE_ANALYSIS, list("steelmaking","factories"), 5))
	register_research_node(new /datum/research_node("alloys", "Alloys", "Industrial", 270, 4, RESEARCH_MODE_ANALYSIS, list("steelmaking"), 5))
	// Hall-Heroult (1886) and Bayer (1888): aluminium from bauxite (aluminium.dm).
	register_research_node(new /datum/research_node("aluminium_refining", "Aluminium Refining", "Industrial", 305, 4, RESEARCH_MODE_ANALYSIS, list("electricity","alloys"), 5))
	// Long-distance lines (1900s): steel pylons, aluminium conductor, substations.
	register_research_node(new /datum/research_node("hv_transmission", "High Voltage Transmission", "Industrial", 320, 5, RESEARCH_MODE_ANALYSIS, list("electricity","steelmaking"), 6))
	// Chobham-type armour (1970s): ceramic tiles bonded to aramid (composite_armour.dm).
	register_research_node(new /datum/research_node("composite_armour", "Composite Armour", "Military", 420, 7, RESEARCH_MODE_ANALYSIS, list("modern_armor","mechanized_war"), 8))
	// Chemical cells precede electrical power distribution: Galvanic Cells are
	// groundwork for Electricity.
	register_research_node(new /datum/research_node("early_cells", "Early Chemical Cells", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("bronze_working"), 1))
	register_research_node(new /datum/research_node("galvanic_cells", "Galvanic Cells", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("early_cells"), 4))
	// --- Industrial: Construction (one node per building era) ---
	register_research_node(new /datum/research_node("primitive_construction", "Primitive Construction", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("stone_masonry", "Stone Masonry", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("primitive_construction"), 1))
	register_research_node(new /datum/research_node("brickmaking", "Brickmaking", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, list("stone_masonry"), 2))
	register_research_node(new /datum/research_node("imperial_architecture", "Imperial Architecture", "Industrial", 165, 2, RESEARCH_MODE_ANALYSIS, list("brickmaking"), 3))
	register_research_node(new /datum/research_node("reinforced_concrete", "Reinforced Concrete", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("brickmaking","steelmaking"), 4))
	register_research_node(new /datum/research_node("modern_construction", "Modern Construction", "Industrial", 270, 5, RESEARCH_MODE_ANALYSIS, list("reinforced_concrete"), 6))
	// --- Industrial: Culture & Faith ---
	register_research_node(new /datum/research_node("ritual_worship", "Ritual & Worship", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	// Era 0: faction banners and the flag maker must be craftable the day a
	// faction is founded (they were ungated before the rebalance).
	register_research_node(new /datum/research_node("regalia", "Regalia & Heraldry", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, list("weaving"), 0))
	register_research_node(new /datum/research_node("monuments", "Monuments & Statuary", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, list("stone_masonry","ritual_worship"), 2))
	register_research_node(new /datum/research_node("fine_arts", "Fine Arts & Leisure", "Industrial", 165, 2, RESEARCH_MODE_ANALYSIS, list("ritual_worship"), 3))
	// --- Industrial: Production & Trade ---
	register_research_node(new /datum/research_node("pottery_storage", "Pottery & Cookware", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("cooperage", "Cooperage & Containers", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("basic_tools"), 1))
	register_research_node(new /datum/research_node("resource_processing", "Resource Processing", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("basic_tools"), 1))
	register_research_node(new /datum/research_node("early_economy", "Trade & Coinage", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, null, 1))
	register_research_node(new /datum/research_node("workshops", "Workshops", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, list("bronze_working"), 2))
	register_research_node(new /datum/research_node("glassworking", "Glassworking", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, list("pottery_storage"), 2))
	register_research_node(new /datum/research_node("papermaking", "Papermaking", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, null, 2))
	// Peaceful era milestones (Val, 2026-11-14): civil and military progress stay
	// independent, so each weapon-era capstone has a civil twin that opens the
	// same era - Printing Press beside Gunpowder (Imperial), Powered Flight
	// beside Mechanized Warfare (WW2). Either one moves the world; the era is
	// kept while a written record of either survives (era_loss.dm).
	// Prototype: a carved stamp, the first movable type (gated on papermaking,
	// its own direct prereq).
	register_research_node(new /datum/research_node("printing_currency", "Printing Press", "Industrial", 165, 2, RESEARCH_MODE_PROTOTYPE, list("papermaking"), 3, /obj/item/weapon/stamp/mail))
	register_research_node(new /datum/research_node("optics_instruments", "Optics & Instruments", "Industrial", 165, 2, RESEARCH_MODE_ANALYSIS, list("glassworking"), 3))
	register_research_node(new /datum/research_node("factories", "Factories", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("workshops","steam_power"), 4))
	register_research_node(new /datum/research_node("assembly_line", "Assembly Line", "Industrial", 235, 4, RESEARCH_MODE_ANALYSIS, list("factories"), 5))
	register_research_node(new /datum/research_node("industrial_plastics", "Industrial Plastics", "Industrial", 270, 5, RESEARCH_MODE_ANALYSIS, list("assembly_line","combustion","electricity"), 6))
	register_research_node(new /datum/research_node("automation", "Automation", "Industrial", 305, 6, RESEARCH_MODE_ANALYSIS, list("assembly_line","electricity"), 7))
	// Prototype: an early electronic device (gated on assembly_line, era5, well
	// before this node's era8 -- assembly_line is baseline-granted by then).
	// Electronic Computing (1969): transistor minicomputers with a command-line
	// OS, tape drives, diskettes and line printers (modular computers plan).
	register_research_node(new /datum/research_node("electronic_computing", "Electronic Computing", "Industrial", 380, 6, RESEARCH_MODE_ANALYSIS, list("automation","electricity"), 7))
	// Thyristors and transistors (1960s): static converters, HVDC links, control rooms.
	register_research_node(new /datum/research_node("power_electronics", "Power Electronics", "Industrial", 400, 6, RESEARCH_MODE_ANALYSIS, list("electronic_computing","hv_transmission"), 7))
	register_research_node(new /datum/research_node("digital_computing", "Digital Computing", "Industrial", 510, 7, RESEARCH_MODE_PROTOTYPE, list("automation","electricity","electronic_computing"), 8, /obj/item/camera/coldwar))
	// Capstone into the Digital Age (2026). Prototype: a mobile phone (gated on
	// digital_computing, era8, so it is always buildable before this node).
	register_research_node(new /datum/research_node("additive_manufacturing", "3D Printing", "Industrial", 420, 8, RESEARCH_MODE_ANALYSIS, list("digital_computing"), 9))
	register_research_node(new /datum/research_node("digital_networks", "Digital Networks", "Industrial", 560, 8, RESEARCH_MODE_PROTOTYPE, list("digital_computing"), 9, /obj/item/weapon/telephone/mobile))
	// Digital Age consumer hardware: smartphones, LED lighting, lithium-ion storage.
	register_research_node(new /datum/research_node("consumer_electronics", "Consumer Electronics", "Industrial", 420, 8, RESEARCH_MODE_ANALYSIS, list("digital_networks"), 9))
	// Smart home (2026): a hub that runs lights, plugs and locks by voice.
	register_research_node(new /datum/research_node("smart_home", "Smart Home", "Industrial", 380, 8, RESEARCH_MODE_ANALYSIS, list("consumer_electronics"), 9))
	register_research_node(new /datum/research_node("uav_drones", "Drones", "Military", 450, 8, RESEARCH_MODE_ANALYSIS, list("consumer_electronics","powered_flight"), 9))
	// Spaceflight (space settlement phase 1): probes fly over a survey map of a
	// barren world. Samples a probe brings home are analysed into notes on
	// Planetary Survey. Not PROTOTYPE mode: that marks an era-changing capstone.
	// The Moon opens in 1969 (Val, 2026-11-06), so the chain follows Missiles and
	// a Cold War bench (tier 7) can research it; era 9 keeps it from being
	// granted for free before 2026. Mars waits for 2026 (survey_region_open).
	register_research_node(new /datum/research_node("rocketry", "Rocketry", "Industrial", 480, 7, RESEARCH_MODE_ANALYSIS, list("aviation_rocketry"), 9))
	register_research_node(new /datum/research_node("planetary_survey", "Planetary Survey", "Industrial", 420, 7, RESEARCH_MODE_ANALYSIS, list("rocketry"), 9))
	register_research_node(new /datum/research_node("crewed_flight", "Crewed Flight", "Industrial", 560, 7, RESEARCH_MODE_ANALYSIS, list("planetary_survey"), 9))
	register_research_node(new /datum/research_node("orbital_flight", "Orbital Flight", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("crewed_flight"), 9))
	register_research_node(new /datum/research_node("sealed_habitats", "Sealed Habitats", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("crewed_flight"), 9))
	register_research_node(new /datum/research_node("life_support", "Life Support", "Industrial", 560, 7, RESEARCH_MODE_ANALYSIS, list("sealed_habitats"), 9))
	register_research_node(new /datum/research_node("pressure_suits", "Pressure Suits", "Industrial", 560, 7, RESEARCH_MODE_ANALYSIS, list("sealed_habitats"), 9))
	register_research_node(new /datum/research_node("off_world_mining", "Off-world Mining", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("pressure_suits"), 9))
	register_research_node(new /datum/research_node("surface_vehicles", "Surface Vehicles", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("off_world_mining"), 9))
	register_research_node(new /datum/research_node("local_resources", "Local Resources", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("surface_vehicles"), 9))
	// The space tech after 2026 (docs/antarctic-frontier-plan.md): studied only
	// at a working polar station on Antarctica (antarctic_programme.dm).
	register_research_node(new /datum/research_node("polar_programme", "Polar Analogue Programme", "Industrial", 650, 7, RESEARCH_MODE_ANALYSIS, list("life_support","local_resources"), 9))
	register_research_node(new /datum/research_node("nuclear_thermal", "Nuclear Thermal Propulsion", "Industrial", 620, 7, RESEARCH_MODE_ANALYSIS, list("polar_programme","nuclear_power"), 9))
	// Long stays in space (long_stays.dm).
	register_research_node(new /datum/research_node("closed_loop_habitats", "Closed-loop Habitats", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("polar_programme"), 9))
	register_research_node(new /datum/research_node("long_duration_crews", "Long-duration Crews", "Industrial", 600, 7, RESEARCH_MODE_ANALYSIS, list("polar_programme"), 9))
	// --- Industrial: Textiles gateway (the clothing lines live in the
	// standalone Tailoring tree, registered at the bottom of this proc) ---
	register_research_node(new /datum/research_node("weaving", "Weaving", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	// Furriery (fur coats, hats and caps from pelts) is survival clothing, so it
	// lives in the Main tree: its era baseline reaches factionless players, who
	// can never research the specialist Tailoring tree. Without it, any era past
	// the Stone Age left them no warm coat at all.
	register_research_node(new /datum/research_node("furriery", "Furriery", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("weaving"), 1))
	// --- Industrial: Furniture ---
	register_research_node(new /datum/research_node("basic_furniture", "Basic Furniture", "Industrial", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("fine_furniture", "Fine Furniture", "Industrial", 130, 1, RESEARCH_MODE_ANALYSIS, list("basic_furniture"), 2))
	register_research_node(new /datum/research_node("manufactured_furniture", "Manufactured Furniture", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("fine_furniture"), 4))
	// --- Industrial: Power ---
	// Medieval: water and wind mills, trip hammers and water-driven saws were
	// common long before 1713. Watermills is the milestone that opens the
	// Medieval age; its mills are ironbound. Prototype: a bag of flour (taught
	// by Resource Processing, its own direct prereq).
	register_research_node(new /datum/research_node("watermills", "Watermills", "Industrial", 165, 1, RESEARCH_MODE_PROTOTYPE, list("resource_processing","iron_smithing"), 2, /obj/item/weapon/reagent_containers/food/condiment/flour))
	// Prototype: a machined component (gated on basic_tools, era0 baseline --
	// placeholder until a dedicated "engine prototype" item exists).
	register_research_node(new /datum/research_node("steam_power", "Steam Power", "Industrial", 300, 3, RESEARCH_MODE_PROTOTYPE, list("watermills","iron_smithing"), 4, /obj/item/weapon/material/handle))
	// Prototype: a spool of cable (gated on paved_infrastructure, era3, well
	// before this node's era5).
	register_research_node(new /datum/research_node("hydraulic_fracturing", "Hydraulic Fracturing", "Industrial", 400, 7, RESEARCH_MODE_ANALYSIS, list("combustion","electricity"), 8))
	register_research_node(new /datum/research_node("electricity", "Electricity", "Industrial", 352, 4, RESEARCH_MODE_PROTOTYPE, list("steam_power","galvanic_cells"), 5, /obj/item/stack/cable_coil))
	register_research_node(new /datum/research_node("combustion", "Combustion Engine", "Industrial", 235, 3, RESEARCH_MODE_ANALYSIS, list("steam_power","steelmaking"), 4))
	// Prototype: a geiger counter (gated on factories, era4, well before this
	// node's era7).
	register_research_node(new /datum/research_node("nuclear_power", "Nuclear Power", "Industrial", 458, 6, RESEARCH_MODE_PROTOTYPE, list("electricity","alloys","atomic_piles"), 7, /obj/item/weapon/geiger_counter))
	// The first graphite piles (1943): natural uranium, graphite and concrete.
	register_research_node(new /datum/research_node("atomic_piles", "Atomic Piles", "Industrial", 400, 5, RESEARCH_MODE_ANALYSIS, list("electricity","alloys"), 6))
	// Power-station reactors on natural uranium (1956, 1962).
	register_research_node(new /datum/research_node("gas_cooled_reactors", "Gas-Cooled Reactors", "Industrial", 450, 5, RESEARCH_MODE_ANALYSIS, list("atomic_piles"), 6))
	register_research_node(new /datum/research_node("heavy_water_reactors", "Heavy Water Reactors", "Industrial", 480, 5, RESEARCH_MODE_ANALYSIS, list("atomic_piles"), 6))
	register_research_node(new /datum/research_node("research_reactors", "Research Reactors", "Industrial", 420, 6, RESEARCH_MODE_ANALYSIS, list("nuclear_power"), 7))
	register_research_node(new /datum/research_node("compact_reactors", "Compact Reactors", "Industrial", 520, 6, RESEARCH_MODE_ANALYSIS, list("nuclear_power"), 7))
	// Thorium molten-salt reactors (MSRE 1965; China's TMSR-LF1, thorium from 2024).
	register_research_node(new /datum/research_node("molten_salt_reactors", "Molten-Salt Reactors", "Industrial", 520, 6, RESEARCH_MODE_ANALYSIS, list("research_reactors"), 7))
	// --- Industrial: Vehicles ---
	register_research_node(new /datum/research_node("carts", "Carts", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, null, 1))
	register_research_node(new /datum/research_node("wagons_ships", "Wagons & Ships", "Industrial", 165, 2, RESEARCH_MODE_ANALYSIS, list("carts"), 3))
	register_research_node(new /datum/research_node("oared_ships", "Oared Ships", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, list("carts"), 1))
	register_research_node(new /datum/research_node("rail_steam", "Rail & Steam", "Industrial", 200, 3, RESEARCH_MODE_ANALYSIS, list("wagons_ships","steam_power"), 4))
	register_research_node(new /datum/research_node("industrial_milling", "Industrial Milling", "Industrial", 235, 3, RESEARCH_MODE_ANALYSIS, list("amalgamation","steam_power"), 4))
	register_research_node(new /datum/research_node("automobiles", "Automobiles", "Industrial", 235, 4, RESEARCH_MODE_ANALYSIS, list("wagons_ships","combustion"), 5))
	// A wooden dirigible can fly on hydrogen from the Utilities water-gas retort.
	// This analysis subject does not advance the era or unlock powered aircraft.
	register_research_node(new /datum/research_node("lighter_than_air_flight", "Lighter-than-Air Flight", "Industrial", 235, 4, RESEARCH_MODE_ANALYSIS, list("wagons_ships","utilities"), 5))
	// Powered Flight unlocks the light plane's hangar and advances the era to 1903:
	// aircraft are WW1's, alongside Electricity. Prototype: a small fuel tank
	// (gated on combustion, its own direct prereq). Combustion (Otto 1876, Benz
	// 1886) is 1873's.
	register_research_node(new /datum/research_node("powered_flight", "Powered Flight", "Industrial", 270, 4, RESEARCH_MODE_PROTOTYPE, list("combustion"), 5, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/small))
	// Submarines (1900s) unlock the submarine pen that launches a diving boat.
	register_research_node(new /datum/research_node("submarines", "Submarines", "Industrial", 270, 4, RESEARCH_MODE_ANALYSIS, list("wagons_ships","combustion","electricity"), 5))
	// Aviation & Rocketry is the civil twin of Mechanized Warfare: either opens
	// 1943. Prototype: an aluminium airframe plank (taught by Powered Flight,
	// its own direct prereq).
	register_research_node(new /datum/research_node("aviation_rocketry", "Aviation & Rocketry", "Industrial", 305, 5, RESEARCH_MODE_PROTOTYPE, list("powered_flight","alloys"), 6, /obj/item/airship_planks/aluminium))
	// Rotorcraft (1950s turboshaft helicopters) builds the UH-1 at the hangar.
	register_research_node(new /datum/research_node("rotorcraft", "Rotorcraft", "Industrial", 340, 6, RESEARCH_MODE_ANALYSIS, list("aviation_rocketry"), 7))
	// Naval Aviation (1920s) unlocks the shipyard office that lays down an
	// aircraft carrier. Era 6: the carrier war is 1943's, not 1969's.
	register_research_node(new /datum/research_node("naval_aviation", "Naval Aviation", "Industrial", 305, 5, RESEARCH_MODE_ANALYSIS, list("powered_flight","wagons_ships"), 6))
	// Scuba Diving (1940s aqualung) unlocks the dive mask, swim fins and scuba set.
	register_research_node(new /datum/research_node("scuba_diving", "Scuba Diving", "Industrial", 305, 5, RESEARCH_MODE_ANALYSIS, list("submarines"), 6))
	// Mixed-Gas Diving (1960s nitrox and helium mixes) unlocks the gas blending
	// panel that fills dive tanks with nitrox or helitrox (ships/dive_gas_mixes.dm)
	// and the recompression chamber that cures the bends (ships/recompression.dm).
	register_research_node(new /datum/research_node("mixed_gas_diving", "Mixed-Gas Diving", "Industrial", 340, 6, RESEARCH_MODE_ANALYSIS, list("scuba_diving","utilities"), 7))
	// Atmospheric Diving Suits (1970s one-atmosphere hard suits) unlock the
	// abyss-rated atmospheric diving suit and helmet (ships/dive_gas_mixes.dm).
	register_research_node(new /datum/research_node("atmospheric_diving", "Atmospheric Diving Suits", "Industrial", 340, 6, RESEARCH_MODE_ANALYSIS, list("scuba_diving","aluminium_refining"), 7))
	// Saturation Diving (1960s-70s heliox divers living at depth) unlocks the
	// saturation chamber for seabed bases (ships/saturation_diving.dm).
	register_research_node(new /datum/research_node("saturation_diving", "Saturation Diving", "Industrial", 375, 6, RESEARCH_MODE_ANALYSIS, list("mixed_gas_diving"), 7))
	// Naval Mines (1850s) unlock the contact mine; Magnetic Mines & Degaussing
	// (1939) the magnetic mine and the counters to it (naval/naval_mines.dm),
	// and the anti-submarine depth charge, rack and hydrophone (naval/anti_submarine.dm).
	register_research_node(new /datum/research_node("naval_mines", "Naval Mines", "Military", 235, 3, RESEARCH_MODE_ANALYSIS, list("gunpowder","wagons_ships"), 4))
	register_research_node(new /datum/research_node("magnetic_mines", "Magnetic Mines & Degaussing", "Military", 305, 5, RESEARCH_MODE_ANALYSIS, list("naval_mines","electricity"), 6))
	// --- Industrial: Infrastructure ---
	// Roman roads, cisterns and culverts are classical; the asphalt road is
	// under Reinforced Concrete (moved from era 3, 2026-11-30).
	register_research_node(new /datum/research_node("paved_infrastructure", "Paved Infrastructure", "Industrial", 165, 0, RESEARCH_MODE_ANALYSIS, list("stone_masonry"), 1))
	register_research_node(new /datum/research_node("utilities", "Utilities", "Industrial", 235, 4, RESEARCH_MODE_ANALYSIS, list("electricity"), 5))
	// --- Industrial: Agriculture ---
	// Basic Agriculture is the Bronze Age gateway for farming: it unlocks the
	// basic farming tools AND opens the specialized Agriculture tree below.
	register_research_node(new /datum/research_node("basic_agriculture", "Basic Agriculture", "Industrial", 95, 0, RESEARCH_MODE_ANALYSIS, null, 1))
	// The specialized Agriculture nodes live in their OWN standalone tree/tab
	// ("Agriculture"), reachable once Basic Agriculture (in the Main tree) is done.
	// Irrigation gates the "dig an irrigation channel" shovel action -- see
	// /obj/item/weapon/material/shovel/attack_self() in code/modules/1713/tools.dm.
	register_research_node(new /datum/research_node("irrigation", "Irrigation", "Agriculture", 165, 1, RESEARCH_MODE_ANALYSIS, list("basic_agriculture"), 2, null, "Agriculture"))
	register_research_node(new /datum/research_node("advanced_agriculture", "Advanced Agriculture", "Agriculture", 235, 3, RESEARCH_MODE_ANALYSIS, list("basic_agriculture"), 4, null, "Agriculture"))
	// Mendelian Genetics (docs/genetics-plan.md phase 3): crosses by hand, the
	// breeder's notebook and Bordeaux mixture against blight (crop_genetics.dm).
	register_research_node(new /datum/research_node("mendelian_genetics", "Mendelian Genetics", "Agriculture", 270, 3, RESEARCH_MODE_ANALYSIS, list("advanced_agriculture"), 4, null, "Agriculture"))
	// Hybrid Seed and Mutation Breeding (docs/genetics-plan.md phase 5): F1
	// hybrids from two pure lines, and radiation-shaken seed (crop_genetics.dm).
	register_research_node(new /datum/research_node("hybrid_seed", "Hybrid Seed", "Agriculture", 305, 5, RESEARCH_MODE_ANALYSIS, list("mendelian_genetics"), 6, null, "Agriculture"))
	register_research_node(new /datum/research_node("mutation_breeding", "Mutation Breeding", "Agriculture", 420, 6, RESEARCH_MODE_ANALYSIS, list("hybrid_seed", "nuclear_power"), 7, null, "Agriculture"))
	// Livestock lines (docs/genetics-plan.md phase 4, livestock_genetics.dm):
	// Bakewell's herd books (1760s) and artificial insemination (1940s).
	register_research_node(new /datum/research_node("stock_breeding", "Stock Breeding", "Agriculture", 200, 2, RESEARCH_MODE_ANALYSIS, list("basic_agriculture"), 3, null, "Agriculture"))
	register_research_node(new /datum/research_node("artificial_insemination", "Artificial Insemination", "Agriculture", 305, 5, RESEARCH_MODE_ANALYSIS, list("stock_breeding", "germ_theory"), 6, null, "Agriculture"))
	// Hydroponics (docs/hydroponics-design.md H5): era 6, the end of the water line, after Irrigation and Electricity.
	register_research_node(new /datum/research_node("hydroponics", "Hydroponics", "Agriculture", 305, 5, RESEARCH_MODE_ANALYSIS, list("irrigation","electricity"), 6, null, "Agriculture"))
	// --- Military: Melee ---
	register_research_node(new /datum/research_node("stone_arms", "Stone Arms", "Military", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("bronze_weapons", "Bronze Arms & Armor", "Military", 95, 0, RESEARCH_MODE_ANALYSIS, list("stone_arms","bronze_working"), 1))
	register_research_node(new /datum/research_node("steel_blades", "Steel Blades", "Military", 130, 1, RESEARCH_MODE_ANALYSIS, list("bronze_weapons","iron_smithing"), 2))
	// Clay-hardened Japanese blades and the tachi (tatara.dm).
	register_research_node(new /datum/research_node("japanese_swordsmithing", "Japanese Swordsmithing", "Military", 165, 1, RESEARCH_MODE_ANALYSIS, list("steel_blades","tatara_smelting"), 2))
	// --- Military: Archery ---
	register_research_node(new /datum/research_node("archery", "Archery", "Military", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("crossbows", "Crossbows", "Military", 130, 1, RESEARCH_MODE_ANALYSIS, list("archery"), 2))
	// --- Military: Martial disciplines (hand_conditioning.dm) ---
	register_research_node(new /datum/research_node("martial_disciplines", "Martial Disciplines", "Military", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	// Martial schools (martial_schools.dm): one per school, from its own era on.
	register_research_node(new /datum/research_node("school_grappling", "Grappling", "Military", 80, 0, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 0))
	register_research_node(new /datum/research_node("school_pugilism", "Classical Pugilism", "Military", 115, 0, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 1))
	register_research_node(new /datum/research_node("school_pankration", "Pankration", "Military", 115, 0, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 1))
	register_research_node(new /datum/research_node("school_shaolin", "Shaolin Kung Fu", "Military", 150, 1, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 2))
	register_research_node(new /datum/research_node("school_wing_chun", "Wing Chun", "Military", 185, 2, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 3))
	register_research_node(new /datum/research_node("school_hard_hand", "Hard-Hand Striking", "Military", 185, 2, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 3))
	register_research_node(new /datum/research_node("school_savate", "Savate", "Military", 220, 3, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 4))
	register_research_node(new /datum/research_node("school_judo", "Judo", "Military", 255, 4, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 5))
	register_research_node(new /datum/research_node("school_combatives", "Military Combatives", "Military", 290, 5, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 6))
	register_research_node(new /datum/research_node("school_krav_maga", "Krav Maga", "Military", 325, 6, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 7))
	register_research_node(new /datum/research_node("school_bjj", "Brazilian Jiu-Jitsu", "Military", 360, 7, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 8))
	register_research_node(new /datum/research_node("school_mma", "Mixed Martial Arts", "Military", 395, 8, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 9))
	// Weapon schools (martial_weapons.dm).
	register_research_node(new /datum/research_node("school_spear", "Spear and Staff", "Military", 80, 0, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 0))
	register_research_node(new /datum/research_node("school_shield_sword", "Shield and Short Sword", "Military", 115, 0, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 1))
	register_research_node(new /datum/research_node("school_longsword", "Longsword", "Military", 150, 1, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 2))
	register_research_node(new /datum/research_node("school_archery", "Archery", "Military", 150, 1, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 2))
	register_research_node(new /datum/research_node("school_fencing", "Fencing", "Military", 185, 2, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 3))
	register_research_node(new /datum/research_node("school_bayonet", "Bayonet Drill", "Military", 220, 3, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 4))
	register_research_node(new /datum/research_node("school_knife", "Knife Fighting", "Military", 290, 5, RESEARCH_MODE_ANALYSIS, list("martial_disciplines"), 6))
	// --- Military: Order & Defense ---
	// Law & Order era 1: organized justice (jails, cuffs, batons). The truly
	// primitive pieces (noose, rope cuffs) live in stone_arms era0 instead.
	register_research_node(new /datum/research_node("law_order", "Law & Order", "Military", 95, 0, RESEARCH_MODE_ANALYSIS, null, 1))
	// Criminal Investigation era 5: fingerprint bureaux (Scotland Yard 1901),
	// lifted latent prints, evidence bags and the forensic microscope.
	register_research_node(new /datum/research_node("criminal_investigation", "Criminal Investigation", "Military", 235, 4, RESEARCH_MODE_ANALYSIS, list("law_order"), 5))
	// Field Defenses era 0: wood palisades/barricades were free at a stone-age
	// start before the rebalance and must stay so; sandbags and dressed-stone
	// walls moved up to fortifications. Sandbags were briefly in the Tailoring
	// tree's trench_warfare, which factionless players can never research.
	register_research_node(new /datum/research_node("field_defenses", "Field Defenses", "Military", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	// Fortifications moved to the Main tree's Military layer in the rebalance:
	// crenelated walls and castle gates are siegecraft, not tailoring. Castles
	// are medieval; barbed wire (1874) is under Field Artillery.
	register_research_node(new /datum/research_node("fortifications", "Fortifications", "Military", 165, 1, RESEARCH_MODE_ANALYSIS, list("field_defenses","stone_masonry"), 2))
	// --- Military: Firearms ---
	// Prototype: a pouch of black powder (gated on iron_smithing, its own
	// direct prereq).
	register_research_node(new /datum/research_node("gunpowder", "Gunpowder", "Military", 248, 2, RESEARCH_MODE_PROTOTYPE, list("iron_smithing"), 3, /obj/item/weapon/reagent_containers/food/drinks/gunpowder))
	// Gunsmithing: the craft of building and maintaining firearms. Trench digging
	// uses Field Defenses, matching the trench shovel's unlock below.
	register_research_node(new /datum/research_node("gunsmithing", "Gunsmithing", "Military", 200, 2, RESEARCH_MODE_ANALYSIS, list("gunpowder"), 3))
	register_research_node(new /datum/research_node("rifling", "Rifling", "Military", 200, 3, RESEARCH_MODE_ANALYSIS, list("gunpowder","steelmaking"), 4))
	// The three nodes below also gate the gunsmithing bench's part catalogue
	// (see gunsmith.dm): cartridge_ammo opens the bench's basic receivers,
	// selfloading_firearms the self-loading ones, automatic_weapons full-auto.
	register_research_node(new /datum/research_node("cartridge_ammo", "Cartridge Firearms", "Military", 235, 4, RESEARCH_MODE_ANALYSIS, list("rifling"), 5))
	register_research_node(new /datum/research_node("selfloading_firearms", "Self-Loading Firearms", "Military", 270, 5, RESEARCH_MODE_ANALYSIS, list("cartridge_ammo"), 6))
	register_research_node(new /datum/research_node("automatic_weapons", "Automatic Weapons", "Military", 305, 6, RESEARCH_MODE_ANALYSIS, list("selfloading_firearms"), 7))
	// --- Military: Artillery ---
	register_research_node(new /datum/research_node("siege_engines", "Siege Engines", "Military", 130, 0, RESEARCH_MODE_ANALYSIS, list("primitive_construction"), 1))
	register_research_node(new /datum/research_node("cannon", "Cannon", "Military", 165, 2, RESEARCH_MODE_ANALYSIS, list("gunpowder"), 3))
	register_research_node(new /datum/research_node("field_artillery", "Field Artillery", "Military", 200, 3, RESEARCH_MODE_ANALYSIS, list("cannon","steelmaking"), 4))
	// Prototype: a tank shell casing (gated on field_artillery, its own direct prereq).
	register_research_node(new /datum/research_node("mechanized_war", "Mechanized Warfare", "Military", 405, 5, RESEARCH_MODE_PROTOTYPE, list("field_artillery","combustion","steelmaking"), 6, /obj/item/stack/ammopart/casing/tank))
	register_research_node(new /datum/research_node("missiles", "Missiles", "Military", 305, 6, RESEARCH_MODE_ANALYSIS, list("aviation_rocketry","gunpowder"), 7))
	// --- Military: Armor gateway (advanced armour lives in the Tailoring tree) ---
	register_research_node(new /datum/research_node("padded_armor", "Primitive Armor", "Military", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	// --- Health: Medicine ---
	register_research_node(new /datum/research_node("herbalism", "Herbalism", "Health", 60, 0, RESEARCH_MODE_ANALYSIS, null, 0))
	register_research_node(new /datum/research_node("apothecary", "Apothecary", "Health", 130, 1, RESEARCH_MODE_ANALYSIS, list("herbalism"), 2))
	register_research_node(new /datum/research_node("pharmacology", "Pharmacology", "Health", 235, 4, RESEARCH_MODE_ANALYSIS, list("apothecary"), 5))
	register_research_node(new /datum/research_node("immunization", "Immunization", "Health", 235, 4, RESEARCH_MODE_ANALYSIS, list("germ_theory", "pharmacology"), 5))
	// Field Medicine (1943): blood banks and stretcher evacuation, the war's
	// answer to blood loss between the front and the operating table.
	register_research_node(new /datum/research_node("field_medicine", "Field Medicine", "Health", 270, 5, RESEARCH_MODE_ANALYSIS, list("anesthetic_surgery","germ_theory"), 6))
	register_research_node(new /datum/research_node("modern_medicine", "Modern Medicine", "Health", 305, 6, RESEARCH_MODE_ANALYSIS, list("pharmacology"), 7))
	// --- Health: Surgery ---
	register_research_node(new /datum/research_node("field_surgery", "Field Surgery", "Health", 95, 0, RESEARCH_MODE_ANALYSIS, list("herbalism"), 1))
	register_research_node(new /datum/research_node("surgical_theory", "Surgical Theory", "Health", 165, 2, RESEARCH_MODE_ANALYSIS, list("field_surgery","papermaking"), 3))
	register_research_node(new /datum/research_node("anesthetic_surgery", "Anesthetic Surgery", "Health", 235, 3, RESEARCH_MODE_ANALYSIS, list("surgical_theory","apothecary"), 4))
	// --- Health: Sanitation ---
	register_research_node(new /datum/research_node("hygiene", "Hygiene", "Health", 95, 0, RESEARCH_MODE_ANALYSIS, null, 1))
	register_research_node(new /datum/research_node("sanitation", "Sanitation", "Health", 165, 2, RESEARCH_MODE_ANALYSIS, list("hygiene"), 3))
	register_research_node(new /datum/research_node("germ_theory", "Germ Theory", "Health", 235, 3, RESEARCH_MODE_ANALYSIS, list("sanitation"), 4))
	register_research_node(new /datum/research_node("public_health", "Public Health", "Health", 305, 6, RESEARCH_MODE_ANALYSIS, list("germ_theory"), 7))
	register_research_node(new /datum/research_node("municipal_water", "Municipal Waterworks", "Industrial", 270, 5, RESEARCH_MODE_ANALYSIS, list("germ_theory", "steam_power"), 6))
	// --- Tailoring tree: Textiles (clothing by era, reachable via Weaving) ---
	register_research_node(new /datum/research_node("classical_dress", "Classical Dress", "Textiles", 95, 0, RESEARCH_MODE_ANALYSIS, list("weaving"), 1, null, "Tailoring"))
	register_research_node(new /datum/research_node("tailoring", "Tailoring", "Textiles", 130, 1, RESEARCH_MODE_ANALYSIS, list("weaving"), 2, null, "Tailoring"))
	register_research_node(new /datum/research_node("fine_garments", "Fine Garments", "Textiles", 165, 2, RESEARCH_MODE_ANALYSIS, list("tailoring"), 3, null, "Tailoring"))
	register_research_node(new /datum/research_node("haberdashery", "Haberdashery", "Textiles", 165, 2, RESEARCH_MODE_ANALYSIS, list("tailoring"), 3, null, "Tailoring"))
	register_research_node(new /datum/research_node("textile_mills", "Textile Mills", "Textiles", 200, 3, RESEARCH_MODE_ANALYSIS, list("tailoring","steam_power"), 4, null, "Tailoring"))
	register_research_node(new /datum/research_node("ready_made", "Ready-Made Clothing", "Textiles", 235, 4, RESEARCH_MODE_ANALYSIS, list("textile_mills"), 5, null, "Tailoring"))
	register_research_node(new /datum/research_node("synthetics", "Synthetic Fabrics", "Textiles", 305, 6, RESEARCH_MODE_ANALYSIS, list("textile_mills","combustion"), 7, null, "Tailoring"))
	// --- Tailoring tree: Armour ---
	register_research_node(new /datum/research_node("mail_plate", "Mail & Plate", "Armour", 130, 1, RESEARCH_MODE_ANALYSIS, list("padded_armor","iron_smithing"), 2, null, "Tailoring"))
	register_research_node(new /datum/research_node("trench_warfare", "Trench Warfare", "Armour", 235, 4, RESEARCH_MODE_ANALYSIS, list("padded_armor","field_defenses","steelmaking"), 5, null, "Tailoring"))
	register_research_node(new /datum/research_node("modern_armor", "Modern Armor", "Armour", 305, 6, RESEARCH_MODE_ANALYSIS, list("trench_warfare","alloys"), 7, null, "Tailoring"))

	// --- Late lines for book-research worlds (Val, 2026-11-12) ---
	// Health, Agriculture and Military used to stop a tier or two before the
	// rest of the tree. These carry them on, and exist only where research is
	// done in books (book_only).
	register_research_node(new /datum/research_node("emergency_medicine", "Emergency Medicine", "Health", 400, 7, RESEARCH_MODE_ANALYSIS, list("modern_medicine","anesthetic_surgery"), 8))
	register_research_node(new /datum/research_node("soil_science", "Soil Science", "Agriculture", 340, 6, RESEARCH_MODE_ANALYSIS, list("advanced_agriculture"), 7, null, "Agriculture"))
	register_research_node(new /datum/research_node("crop_breeding", "Crop Breeding", "Agriculture", 400, 7, RESEARCH_MODE_ANALYSIS, list("advanced_agriculture"), 8, null, "Agriculture"))
	// Genetic Engineering and Gene Editing (docs/genetics-plan.md phase 6): the
	// gene lab bench, gene gun, broad-spectrum herbicide and DNA analyzer (gene_lab.dm).
	register_research_node(new /datum/research_node("genetic_engineering", "Genetic Engineering", "Agriculture", 460, 7, RESEARCH_MODE_ANALYSIS, list("crop_breeding", "modern_medicine"), 8, null, "Agriculture"))
	register_research_node(new /datum/research_node("gene_editing", "Gene Editing", "Agriculture", 520, 8, RESEARCH_MODE_ANALYSIS, list("genetic_engineering"), 9, null, "Agriculture"))
	// Infantry Support Weapons is a 1943 subject (land mines); the WW1 trench
	// mortar and flamethrower sit on Trench Warfare instead.
	register_research_node(new /datum/research_node("support_weapons", "Infantry Support Weapons", "Military", 340, 5, RESEARCH_MODE_ANALYSIS, list("field_artillery","selfloading_firearms"), 6))
	register_research_node(new /datum/research_node("guided_weapons", "Guided Missiles", "Military", 400, 7, RESEARCH_MODE_ANALYSIS, list("missiles","support_weapons"), 8))
	for (var/late_id in book_only_research_nodes)
		var/datum/research_node/LN = research_nodes[late_id]
		LN.book_only = TRUE

	// Era-changing capstones (PROTOTYPE-mode nodes) keep 5x ticks on round maps
	// only. On book-research worlds, active Discovery Points (100 Std / 150 Cap)
	// replace passive timers (research_tasks.dm).
	for (var/node_id in research_nodes)
		var/datum/research_node/PN = research_nodes[node_id]
		if (PN.mode == RESEARCH_MODE_PROTOTYPE && !(map && map.book_research_enabled()))
			PN.cost_ticks *= 5

	// Phase 2: full catalogue mapping. Generated from config/crafting/
	// material_recipes_*.txt (1325 unique result paths across all 9 faction
	// files) via keyword+era classification, spot-checked and corrected for
	// misclassifications. Unmapped paths (not listed here) keep the legacy
	// threshold gate unchanged (see generate_recipes_civs in civ_recipes.dm).
	recipe_node_requirements = list(
		"/obj/structure/optable" = "anesthetic_surgery",
		"/obj/item/clothing/accessory/armor/modern/resin_shield" = "trench_warfare",
		// Late lines for book-research worlds (book_only nodes).
		"/obj/item/weapon/defibrillator/loaded" = "emergency_medicine",
		"/obj/item/weapon/medical_analyzer" = "emergency_medicine",
		"/obj/item/weapon/cell/standard" = "emergency_medicine",
		"/obj/item/weapon/reagent_containers/syringe/autoinjector" = "emergency_medicine",
		"/obj/item/bodybag" = "emergency_medicine",
		"/obj/item/organ/heart/artificial" = "emergency_medicine",
		"/obj/item/organ/kidneys/artificial" = "emergency_medicine",
		"/obj/item/organ/cochlear_implant" = "emergency_medicine",
		"/obj/item/organ/eyes/retinal_implant" = "emergency_medicine",
		"/obj/item/weapon/reagent_containers/glass/fertilizer_sack" = "soil_science",
		"/obj/item/weapon/reagent_containers/glass/farm_chemical/herbicide" = "soil_science",
		"/obj/item/weapon/reagent_containers/glass/farm_chemical/pesticide" = "crop_breeding",
		"/obj/item/weapon/reagent_containers/glass/farm_chemical/sprayer" = "crop_breeding",
		"/obj/item/crop_duster_hopper" = "crop_breeding",
		"/obj/item/pollinating_brush" = "mendelian_genetics",
		"/obj/item/breeders_notebook" = "mendelian_genetics",
		"/obj/item/weapon/reagent_containers/glass/farm_chemical/bordeaux" = "mendelian_genetics",
		"/obj/item/herd_book" = "stock_breeding",
		"/obj/item/semen_straw" = "artificial_insemination",
		"/obj/structure/gene_lab" = "genetic_engineering",
		"/obj/item/gene_gun" = "genetic_engineering",
		"/obj/item/gene_cartridge" = "genetic_engineering",
		"/obj/item/weapon/reagent_containers/glass/farm_chemical/glyphosate" = "genetic_engineering",
		"/obj/machinery/dnaforensics" = "genetic_engineering",
		"/obj/item/weapon/storage/cold_flask" = "artificial_insemination",
		// Trench mortars and flamethrowers are WW1 (1915): Trench Warfare, era 5.
		"/obj/item/weapon/foldable/generic" = "trench_warfare",
		"/obj/item/cannon_ball/mortar_shell" = "trench_warfare",
		"/obj/item/cannon_ball/mortar_shell/smoke" = "trench_warfare",
		"/obj/item/weapon/flamethrower" = "trench_warfare",
		"/obj/item/weapon/reagent_containers/glass/flamethrower" = "trench_warfare",
		"/obj/item/mine/ap" = "support_weapons",
		"/obj/item/mine/at" = "support_weapons",
		"/obj/item/weapon/foldable/atgm" = "guided_weapons",
		"/obj/item/ammo_casing/rocket/atgm" = "guided_weapons",
		"/obj/item/ammo_casing/rocket/atgm/he" = "guided_weapons",
		// Phase 0: source-audited station and hand-crafting coverage (#4239).
		"/obj/item/stack/material/rettedfabric" = "weaving",
		"/obj/item/stack/material/preparedkevlar" = "synthetics",
		"/obj/item/stack/material/gold" = "early_economy",
		"/obj/item/ammo_casing/arrow/gods" = "archery",
		"/obj/item/ammo_casing/bolt/gods" = "crossbows",
		"/obj/item/weapon/material/part/spearhead" = "stone_arms",
		"/obj/structure/mill/large" = "watermills",
		// archery
		"/obj/item/ammo_casing/arrow/bronze" = "archery",
		"/obj/item/ammo_casing/arrow/copper" = "archery",
		"/obj/item/ammo_casing/arrow/flint" = "archery",
		"/obj/item/ammo_casing/arrow/obsidian" = "archery",
		"/obj/item/ammo_casing/arrow/iron" = "archery",
		"/obj/item/ammo_casing/arrow/steel" = "archery",
		"/obj/item/ammo_casing/arrow/stone" = "archery",
		"/obj/item/ammo_casing/arrow/vial" = "archery",
		"/obj/structure/component_workbench/fletching" = "archery",
		"/obj/structure/component_workbench/bowyer" = "archery",
		"/obj/item/weapon/gun/projectile/bow/composite" = "archery",
		// basic_tools
		// Stone Age hide working (scrape, wash, dry, tan) is basic toolmaking.
		"/obj/item/stack/material/dryhide" = "basic_tools",
		"/obj/structure/fluid_pipe/plain" = "basic_tools",
		"/obj/item/stack/material/hairlesshide" = "basic_tools",
		"/obj/item/stack/material/leather" = "basic_tools",
		"/obj/item/stack/material/wethide" = "basic_tools",
		"/obj/item/weapon/hole_ladder" = "basic_tools",
		"/obj/item/hemp_rope_bundle" = "basic_tools",
		"/obj/item/stack/bark" = "basic_tools",
		"/obj/item/stack/dressed_hemp" = "basic_tools",
		"/obj/item/stack/material/crude_plank" = "basic_tools",
		"/obj/item/stack/material/wood_piece" = "basic_tools",
		"/obj/item/stack/material/woodplank" = "basic_tools",
		"/obj/item/weapon/material/handle/crude" = "basic_tools",
		"/obj/item/stack/material/hardwood" = "basic_tools",
		"/obj/item/stack/rope_yarn/flax" = "basic_tools",
		"/obj/item/stack/rope_yarn/hemp" = "basic_tools",
		"/obj/item/weapon/hammer/tribalhammer" = "basic_tools",
		"/obj/item/weapon/material/hatchet" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/fork" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/knife" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/knife/butcher" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/knife/circumcision" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/spoon" = "basic_tools",
		"/obj/item/weapon/material/part/axehead/hatchet" = "basic_tools",
		"/obj/item/weapon/material/part/pickaxe" = "basic_tools",
		"/obj/item/weapon/material/part/shovel" = "basic_tools",
		"/obj/item/weapon/material/pickaxe" = "basic_tools",
		"/obj/item/weapon/material/shovel" = "basic_tools",
		"/obj/item/weapon/material/wooden_wedge" = "basic_tools",
		"/obj/item/weapon/stone_rammer" = "basic_tools",
		"/obj/structure/component_workbench" = "basic_tools",
		"/obj/item/stack/material/rope" = "basic_tools",
		"/obj/structure/research_bench" = "basic_tools",
		"/obj/structure/researchdesk" = "basic_tools",
		// bronze_weapons
		"/obj/item/clothing/head/helmet/anax" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/asterix" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/asterix/conspicious" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/chinese_warrior" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/egyptian/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/gladiator/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/greek/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/greek_commander/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/greek_sl/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/horned" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/roman/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/roman_centurion/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/roman_decurion/nomads" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/solinvictus" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/ancient/bronze_lamellar" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/ancient/bronze_lamellar/chinese" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/ancient/chainmail" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/ancient/scale" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/ancient/scaled" = "bronze_weapons",
		"/obj/item/armor_part/lames/metal/bronze" = "bronze_weapons",
		// Mail riveted by hand: early chainmail's rings and rivets share its node.
		"/obj/item/armor_part/rings/iron" = "bronze_weapons",
		"/obj/item/armor_part/rivets/bronze" = "bronze_weapons",
		"/obj/item/armor_part/rivets/iron" = "bronze_weapons",
		"/obj/item/weapon/material/sword/gaelic" = "bronze_weapons",
		"/obj/item/weapon/material/sword/gladius" = "bronze_weapons",
		"/obj/item/weapon/material/sword/khopesh" = "bronze_weapons",
		"/obj/item/weapon/material/sword/xiphos" = "bronze_weapons",
		// Short sword sheath holds the bronze swords above, so it unlocks with them.
		"/obj/item/clothing/accessory/storage/sheath" = "bronze_weapons",
		"/obj/item/weapon/shield/bronze" = "bronze_weapons",
		"/obj/item/weapon/shield/egyptian" = "bronze_weapons",
		"/obj/item/weapon/shield/iron" = "bronze_weapons",
		"/obj/item/weapon/shield/iron/orc" = "bronze_weapons",
		"/obj/item/weapon/shield/nomads/aspis" = "bronze_weapons",
		"/obj/item/weapon/shield/nomads/aspis/owl" = "bronze_weapons",
		"/obj/item/weapon/shield/nomads/aspis/pegasus" = "bronze_weapons",
		"/obj/item/weapon/shield/nomads/spartan" = "bronze_weapons",
		"/obj/item/weapon/shield/roman" = "bronze_weapons",
		"/obj/item/weapon/shield/roman/blue" = "bronze_weapons",
		"/obj/item/weapon/shield/roman/praetorian" = "bronze_weapons",
		"/obj/item/weapon/shield/scutum" = "bronze_weapons",
		// bronze_working
		"/obj/structure/component_workbench/toolsmith" = "bronze_working",
		"/obj/item/clothing/accessory/pendant_hone" = "bronze_working",
		"/obj/structure/fluid_tank/plain" = "bronze_working",
		"/obj/structure/weather_instrument/rain_gauge" = "bronze_working",
		"/obj/covers/copper_plate" = "bronze_working",
		"/obj/covers/bronze_plate" = "bronze_working",
		"/obj/covers/lead_sheet" = "bronze_working",
		// cooperage
		"/obj/structure/simple_door/key_door/anyone/ship" = "wagons_ships",
		// crossbows
		"/obj/item/ammo_casing/bolt/bronze" = "crossbows",
		"/obj/item/ammo_casing/bolt/copper" = "crossbows",
		"/obj/item/ammo_casing/bolt/flint" = "crossbows",
		"/obj/item/ammo_casing/bolt/iron" = "crossbows",
		"/obj/item/ammo_casing/bolt/steel" = "crossbows",
		"/obj/item/ammo_casing/bolt/stone" = "crossbows",
		"/obj/item/ammo_casing/bolt/vial" = "crossbows",
		// early_cells
		"/obj/structure/battery" = "early_cells",
		"/obj/structure/gilding_dish" = "early_cells",
		// field_defenses
		// fortifications
		"/obj/covers/sandstone_wall/fortress" = "fortifications",
		// galvanic_cells
		"/obj/structure/battery/lead_acid" = "galvanic_cells",
		"/obj/structure/battery/pile" = "galvanic_cells",
		"/obj/structure/lightning_rod" = "galvanic_cells",
		// gunsmithing
		"/obj/item/field_music/drum" = "gunsmithing",
		"/obj/item/field_music/fife" = "gunsmithing",
		"/obj/item/field_music/bugle" = "gunsmithing",
		"/obj/item/blackpowder_part/barrel/musket" = "gunsmithing",
		"/obj/item/blackpowder_part/barrel/pistol" = "gunsmithing",
		"/obj/item/blackpowder_part/mechanism" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/flintlock/blunderbuss" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/flintlock/crude" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/flintlock/musket" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/flintlock/musketoon" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/flintlock/pistol" = "gunsmithing",
		// haberdashery
		"/obj/item/clothing/head/pimphat" = "haberdashery",
		// herbalism
		"/obj/item/stack/medical/bruise_pack/silver" = "herbalism",
		"/obj/item/stack/medical/splint/wooden" = "herbalism",
		"/obj/structure/table/wood/anatomy" = "herbalism",
		// iron_tools
		"/obj/item/weapon/saw" = "iron_tools",
		"/obj/item/weapon/crowbar" = "iron_tools",
		// machine parts: the material and the shaping station are the real gates
		"/obj/item/machine_part/gear" = "basic_tools",
		"/obj/item/machine_part/shaft" = "basic_tools",
		"/obj/item/machine_part/bearing" = "basic_tools",
		"/obj/item/machine_part/belt" = "basic_tools",
		"/obj/item/machine_part/wheel" = "basic_tools",
		"/obj/item/machine_part/wheel/shod" = "basic_tools",
		"/obj/item/machine_part/spring" = "basic_tools",
		"/obj/item/weapon/clay/mold/parts" = "bronze_working",
		"/obj/structure/workshop_machine/lathe/pole" = "workshops",
		"/obj/item/weapon/storage/food_carrier/tiffin" = "workshops",
		"/obj/structure/fluid_pump/hand" = "workshops",
		"/obj/structure/yard_office" = "workshops",
		"/obj/structure/workshop_machine/lathe/engine" = "machined_tools",
		// law_order
		"/obj/item/weapon/key/soviet/guard" = "law_order",
		// machined_tools
		"/obj/structure/component_workbench/toolsmith/foundry" = "machined_tools",
		"/obj/structure/steel_works/cupola" = "machined_tools",
		"/obj/item/weapon/foundry_ladle" = "machined_tools",
		"/obj/structure/oven/woodstove/cast" = "machined_tools",
		"/obj/item/stack/pipe_lengths" = "machined_tools",
		"/obj/item/weapon/casting_pattern/stove" = "machined_tools",
		"/obj/item/weapon/casting_pattern/lamp_post" = "machined_tools",
		"/obj/item/weapon/casting_pattern/pipe" = "machined_tools",
		"/obj/item/weapon/casting_pattern/cannon_ball" = "machined_tools",
		"/obj/item/weapon/casting_pattern/gear" = "machined_tools",
		"/obj/item/weapon/casting_pattern/wheel" = "machined_tools",
		// mail_plate armor (steel_blades)
		"/obj/item/clothing/gloves/gauntlets" = "mail_plate",
		"/obj/structure/component_workbench/armourer" = "mail_plate",
		"/obj/item/clothing/gloves/gauntlets/orc" = "mail_plate",
		"/obj/item/clothing/head/helmet/bascinet" = "mail_plate",
		"/obj/item/clothing/head/helmet/imperial/cabasset" = "mail_plate",
		"/obj/item/clothing/head/helmet/imperial/morion" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/coif" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/coif_helmet" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/crusader" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/helmet1" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/helmet2" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/helmet3" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/imperial_chinese" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/mamluk/coif" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/mamluk/helmet" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/nomads/longarab" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/viking" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/viking/valkyrie" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/viking/varangian" = "mail_plate",
		"/obj/item/clothing/head/helmet/modern/pickelhaube" = "mail_plate",
		"/obj/item/clothing/head/helmet/modern/pith" = "mail_plate",
		"/obj/item/clothing/head/helmet/orc_beserker" = "mail_plate",
		"/obj/item/clothing/head/helmet/orc_grunt" = "mail_plate",
		"/obj/item/clothing/head/helmet/orc_spearman" = "mail_plate",
		"/obj/item/clothing/head/helmet/sallet/burg" = "mail_plate",
		"/obj/item/clothing/head/helmet/sallet/german" = "mail_plate",
		"/obj/item/clothing/head/helmet/sallet/italian" = "mail_plate",
		"/obj/item/clothing/head/helmet/samurai" = "mail_plate",
		"/obj/item/clothing/head/helmet/samurai/black" = "mail_plate",
		"/obj/item/clothing/head/helmet/samurai/blue" = "mail_plate",
		"/obj/item/clothing/head/helmet/samurai/lord/brown" = "mail_plate",
		"/obj/item/clothing/head/helmet/samurai/red" = "mail_plate",
		"/obj/item/clothing/head/helmet/scrap" = "mail_plate",
		"/obj/item/clothing/mask/bossjaw" = "mail_plate",
		"/obj/item/clothing/shoes/medieval/knight" = "mail_plate",
		"/obj/item/clothing/shoes/orc" = "mail_plate",
		"/obj/item/clothing/suit/armor/imperial/imperial_chestplate" = "mail_plate",
		"/obj/item/clothing/suit/armor/proof_cuirass" = "mail_plate",
		"/obj/item/clothing/suit/armor/proof_cuirass/japanese" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/chainmail" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/emirate" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/hauberk" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/imperial_chinese" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/iron_chestplate" = "mail_plate",
		"/obj/item/clothing/suit/armor/medieval/varangian" = "mail_plate",
		"/obj/item/clothing/suit/armor/ork_grunt" = "mail_plate",
		"/obj/item/clothing/suit/armor/ork_urukhai" = "mail_plate",
		"/obj/item/clothing/suit/armor/samurai/lord" = "mail_plate",
		"/obj/item/clothing/suit/armor/samurai/warrior" = "mail_plate",
		"/obj/item/clothing/suit/armor/samurai/warrior/black" = "mail_plate",
		"/obj/item/clothing/suit/armor/samurai/warrior/blue" = "mail_plate",
		"/obj/item/clothing/suit/armor/samurai/warrior/red" = "mail_plate",
		// Lamellar laced by hand from lames (armour_parts.dm).
		"/obj/item/armor_part/lames/metal/iron" = "mail_plate",
		"/obj/item/armor_part/lames/metal/steel" = "mail_plate",
		"/obj/item/armor_part/rings/steel" = "mail_plate",
		"/obj/item/clothing/suit/armor/coat_of_plates" = "mail_plate",
		"/obj/item/clothing/suit/armor/brigandine" = "mail_plate",
		"/obj/item/armor_part/rivets/steel" = "mail_plate",
		"/obj/item/clothing/gloves/gauntlets/kote" = "mail_plate",
		"/obj/item/clothing/shoes/tsuranuki" = "mail_plate",
		"/obj/item/weapon/shield/iron/nomads/semioval" = "steel_blades",
		"/obj/item/weapon/shield/iron/nomads/semioval/templar" = "steel_blades",
		"/obj/item/weapon/shield/steel" = "steel_blades",
		// missiles
		"/obj/item/weapon/gun/launcher/rocket/rpg7/makeshift" = "missiles",
		// mechanized_war: the infantry's answer to the tank (1942-43)
		"/obj/item/weapon/gun/launcher/rocket/bazooka" = "mechanized_war",
		"/obj/item/weapon/gun/launcher/rocket/rpb54" = "mechanized_war",
		"/obj/item/weapon/gun/launcher/rocket/piat" = "mechanized_war",
		// modern_armor (automatic_weapons)
		"/obj/item/armor_component/aramid_panels" = "modern_armor",
		"/obj/item/clothing/accessory/armor/coldwar/pasgt" = "composite_armour",
		"/obj/item/clothing/accessory/armor/coldwar/pasgt/khaki" = "composite_armour",
		"/obj/item/clothing/accessory/armor/nomads/kevlarblack" = "modern_armor",
		"/obj/item/clothing/head/helmet/kevlarhelmet" = "composite_armour",
		"/obj/item/clothing/head/helmet/korean/usm1" = "modern_armor",
		"/obj/item/clothing/head/helmet/modern/a6b47" = "composite_armour",
		"/obj/item/clothing/head/helmet/modern/lwh" = "composite_armour",
		"/obj/item/clothing/head/helmet/modern/lwh/black" = "composite_armour",
		"/obj/item/clothing/head/helmet/modern/pasgt" = "composite_armour",
		"/obj/item/clothing/head/helmet/modern/pasgt/desert" = "composite_armour",
		"/obj/item/clothing/head/helmet/modern/sovietfacehelmet/nomads" = "modern_armor",
		"/obj/item/clothing/head/helmet/modern/sovietfacehelmet/welding/nomads" = "modern_armor",
		"/obj/item/clothing/head/helmet/modern/ssh_68" = "modern_armor",
		"/obj/item/clothing/head/helmet/modern/ushelmet" = "modern_armor",
		"/obj/item/clothing/head/helmet/modern/zsh1" = "composite_armour",
		"/obj/item/clothing/head/helmet/swat" = "modern_armor",
		"/obj/item/clothing/head/helmet/tactical" = "composite_armour",
		"/obj/item/clothing/suit/armor/scrap" = "modern_armor",
		"/obj/item/clothing/suit/police" = "modern_armor",
		"/obj/item/clothing/suit/swat" = "modern_armor",
		// optics_instruments
		"/obj/item/clothing/glasses/redglasses" = "optics_instruments",
		// papermaking
		"/obj/item/weapon/cartography_map" = "papermaking",
		// pharmacology
		"/obj/item/weapon/reagent_containers/pill" = "pharmacology",
		// pottery_storage
		"/obj/item/weapon/reagent_containers/food/snacks/boiledrice" = "pottery_storage",
		"/obj/structure/workshop_machine/potters_wheel" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/snacks/boiledspagetti" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/snacks/ramen" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/snacks/rawlobster/boiled" = "pottery_storage",
		// primitive_construction
		// rail_steam
		"/obj/item/weapon/fishing/trawl" = "rail_steam",
		"/obj/structure/region_gate/railway_station" = "rail_steam",
		"/obj/structure/trains/locomotive/coal" = "rail_steam",
		"/obj/structure/trains/storage/closed" = "rail_steam",
		"/obj/structure/trains/storage/miningcart" = "rail_steam",
		"/obj/structure/trains/storage/tender" = "rail_steam",
		"/obj/structure/trains/transport/cabin" = "rail_steam",
		"/obj/structure/trains/transport/flatbed" = "rail_steam",
		// ready_made
		"/obj/item/clothing/suit/pimpsuit" = "ready_made",
		// resource_processing
		"/obj/item/weapon/reagent_containers/food/condiment/flour" = "resource_processing",
		"/obj/item/weapon/reagent_containers/food/condiment/flour/barleyflour" = "resource_processing",
		"/obj/item/weapon/reagent_containers/food/condiment/flour/oatflour" = "resource_processing",
		"/obj/item/weapon/reagent_containers/food/snacks/rice" = "resource_processing",
		// rifling
		"/obj/item/weapon/gun/projectile/boltaction/gewehr71" = "rifling",
		"/obj/item/weapon/gun/projectile/boltaction/singleshot" = "rifling",
		"/obj/item/weapon/gun/projectile/boltaction/singleshot/martini_henry" = "rifling",
		"/obj/item/weapon/gun/projectile/leveraction/evansrepeater" = "rifling",
		"/obj/item/weapon/gun/projectile/leveraction/henryrepeater" = "rifling",
		"/obj/item/weapon/gun/projectile/leveraction/winchesterm1873" = "rifling",
		"/obj/item/weapon/gun/projectile/revolver/derringer" = "rifling",
		"/obj/item/weapon/gun/projectile/revolver/peacemaker" = "rifling",
		"/obj/item/weapon/gun/projectile/shotgun/coachgun" = "rifling",
		// ritual_worship
		"/obj/item/statue_figurine" = "ritual_worship",
		"/obj/item/canvas/mosaic" = "stone_masonry",
		"/obj/item/canvas/mosaic/medium" = "stone_masonry",
		"/obj/item/canvas/mosaic/large" = "stone_masonry",
		"/obj/item/canvas/mosaic/grand" = "stone_masonry",
		"/obj/structure/altar/bamboo" = "ritual_worship",
		"/obj/structure/altar/stone/material/obsidian" = "ritual_worship",
		"/obj/structure/researchdesk/chad" = "ritual_worship",
		// steel_blades
		"/obj/item/weapon/material/boarding_axe" = "steel_blades",
		"/obj/item/weapon/material/kitchen/utensil/knife/bowie" = "steel_blades",
		"/obj/item/weapon/material/kitchen/utensil/knife/military" = "steel_blades",
		"/obj/item/weapon/material/kitchen/utensil/knife/tanto" = "steel_blades",
		"/obj/item/weapon/material/kitchen/utensil/knife/trench" = "steel_blades",
		"/obj/item/weapon/material/naginata" = "steel_blades",
		"/obj/item/weapon/material/spear/halberd" = "steel_blades",
		"/obj/item/weapon/material/spear/sarissa/pike" = "steel_blades",
		"/obj/item/weapon/material/sword/arabsword" = "steel_blades",
		"/obj/item/weapon/material/sword/arabsword2" = "steel_blades",
		"/obj/item/weapon/material/sword/armingsword" = "steel_blades",
		"/obj/item/weapon/material/sword/bolo" = "steel_blades",
		"/obj/item/weapon/material/sword/cutlass" = "steel_blades",
		"/obj/item/weapon/material/sword/katana" = "steel_blades",
		"/obj/item/weapon/material/sword/kukri" = "steel_blades",
		"/obj/item/weapon/material/sword/longquan" = "steel_blades",
		"/obj/item/weapon/material/sword/longsword" = "steel_blades",
		"/obj/item/weapon/material/sword/rapier" = "steel_blades",
		"/obj/item/weapon/material/sword/sabre" = "steel_blades",
		"/obj/item/weapon/material/sword/saif" = "steel_blades",
		"/obj/item/weapon/material/sword/scimitar" = "steel_blades",
		"/obj/item/weapon/material/sword/smallsword" = "steel_blades",
		"/obj/item/weapon/material/sword/spadroon" = "steel_blades",
		"/obj/item/weapon/material/sword/urukhaiscimitar" = "steel_blades",
		"/obj/item/weapon/material/sword/wakazashi" = "steel_blades",
		"/obj/item/weapon/material/sword/tachi" = "japanese_swordsmithing",
		"/obj/item/weapon/material/thrown/throwing_knife" = "steel_blades",
		// stone_arms
		"/obj/item/weapon/flint/sharpened" = "stone_arms",
		"/obj/item/weapon/obsidian_core" = "stone_arms",
		"/obj/item/weapon/material/hatchet/battleaxe" = "stone_arms",
		"/obj/item/weapon/material/part/axehead/battleaxe" = "stone_arms",
		"/obj/item/weapon/material/part/axehead/throwing" = "stone_arms",
		"/obj/item/weapon/material/thrown/throwing_axe" = "stone_arms",
		"/obj/structure/component_workbench/weapon" = "stone_arms",
		// trench_warfare armor (cartridge_ammo)
		"/obj/item/clothing/accessory/armor/modern/british" = "trench_warfare",
		"/obj/item/clothing/accessory/armor/modern/british/heavy" = "trench_warfare",
		"/obj/item/clothing/accessory/armor/modern/plate" = "trench_warfare",
		"/obj/item/clothing/head/helmet/modern/stahlhelm" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/adrian" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/adrian/greek" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/adrianm26" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/adriansoviet" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/mk1brodieag" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/mk1brodiedeb" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/mk2brodieog" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww/pickelhaube2" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww2/japhelm" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww2/soviet" = "trench_warfare",
		"/obj/item/clothing/head/helmet/ww2/usm1" = "trench_warfare",
		// utilities
		"/obj/structure/props/piping/small/plastic" = "utilities",
		"/obj/structure/props/piping/small/plastic/elbow" = "utilities",
		"/obj/structure/props/piping/small/plastic/junction" = "utilities",
		// weaving
		"/obj/item/armor_component/carrier" = "weaving",
		"/obj/item/weapon/lifting_weight" = "basic_tools",
		"/obj/item/weapon/lifting_weight/heavy" = "basic_tools",
		"/obj/item/weapon/lifting_weight/great" = "basic_tools",
		"/obj/item/weapon/lifting_weight/hand_weights" = "bronze_working",
		"/obj/item/weapon/lifting_weight/barbell" = "factories",
		"/obj/item/weapon/skipping_rope" = "basic_tools",
		"/obj/structure/treadwheel" = "primitive_construction",
		"/obj/structure/treadwheel/treadmill" = "factories",
		// --- alloys (1) ---
		"/obj/item/clothing/shoes/weather/climbing_boots" = "alloys",
		// --- anesthetic_surgery (4) ---
		"/obj/item/dentures/vulcanite" = "anesthetic_surgery",
		"/obj/item/dental_crown" = "anesthetic_surgery",
		"/obj/item/weapon/clay/porcelain_dentures" = "anesthetic_surgery",
		"/obj/item/clothing/mask/sterile" = "anesthetic_surgery",
		"/obj/item/clothing/suit/storage/jacket/surgeon" = "anesthetic_surgery",
		// --- apothecary (9) ---
		"/obj/item/stack/medical/advanced/bruise_pack" = "apothecary",
		"/obj/item/stack/medical/advanced/ointment" = "apothecary",
		"/obj/item/weapon/reagent_containers/dropper" = "apothecary",
		"/obj/item/weapon/reagent_containers/glass/beaker" = "apothecary",
		"/obj/item/weapon/reagent_containers/glass/beaker/large" = "apothecary",
		"/obj/item/weapon/reagent_containers/glass/beaker/vial" = "apothecary",
		"/obj/item/weapon/stirring_rod" = "apothecary",
		"/obj/item/weapon/reagent_containers/glass/extraction_kit" = "apothecary",
		"/obj/item/weapon/reagent_containers/pill/cocaine" = "apothecary",
		"/obj/structure/lab_distillery" = "apothecary",
		"/obj/structure/reaction_bench" = "apothecary",
		"/obj/item/weapon/laboratory_burner" = "apothecary",
		// --- archery (7) ---
		"/obj/item/ammo_casing/arrow" = "archery",
		"/obj/item/ammo_casing/stone" = "archery",
		"/obj/item/weapon/gun/projectile/bow" = "archery",
		"/obj/item/weapon/gun/projectile/bow/shortbow" = "archery",
		"/obj/item/weapon/gun/projectile/bow/sling" = "archery",
		"/obj/item/weapon/gun/projectile/bow/sling/atlatl" = "archery",
		"/obj/item/weapon/gun/projectile/bow/sling/staff" = "archery",
		"/obj/item/ammo_casing/atlatl_dart" = "archery",
		"/obj/item/ammo_casing/atlatl_dart/flint" = "archery",
		"/obj/item/ammo_casing/atlatl_dart/obsidian" = "archery",
		"/obj/item/ammo_casing/atlatl_dart/stone" = "archery",
		"/obj/item/weapon/gun/projectile/dartgun/blowgun" = "archery",
		"/obj/item/weapon/storage/backpack/quiver" = "archery",
		// --- assembly_line (24) ---
		"/obj/item/train_coupling/automatic" = "assembly_line",
		"/obj/structure/train_car_kit/bogie_coach" = "assembly_line",
		"/obj/structure/train_car_kit/bogie_sleeper" = "assembly_line",
		"/obj/structure/train_car_kit/bogie_dining" = "assembly_line",
		"/obj/structure/train_car_kit/dining" = "assembly_line",
		"/obj/structure/train_car_kit/sleeper" = "assembly_line",
		"/obj/structure/train_car_kit/storage" = "assembly_line",
		"/obj/item/camera/coldwar" = "assembly_line",
		"/obj/item/conveyor_construct" = "assembly_line",
		"/obj/item/conveyor_switch_construct" = "assembly_line",
		"/obj/structure/factory_fabricator" = "assembly_line",
		"/obj/structure/factory_fabricator/plastic_molder" = "industrial_plastics",
		"/obj/item/weapon/material/handle/molded" = "industrial_plastics",
		"/obj/item/weapon/flame/lighter/random" = "assembly_line",
		"/obj/item/weapon/flame/lighter/zippo" = "assembly_line",
		"/obj/item/weapon/radio/walkietalkie" = "mechanized_war",
		// Secure communications and listening (secure_comms.dm).
		"/obj/structure/cipher_machine" = "electricity",
		"/obj/structure/radio_jammer" = "mechanized_war",
		"/obj/item/voice_scrambler" = "electronic_computing",
		"/obj/item/listening_bug" = "electronic_computing",
		"/obj/item/bug_receiver" = "electronic_computing",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/custom/fastfoodcup" = "industrial_plastics",
		"/obj/item/weapon/storage/food_carrier/plastic_box" = "industrial_plastics",
		"/obj/structure/vacuum_sealer" = "industrial_plastics",
		"/obj/item/vacuum_bag_roll" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/cola" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/condiment" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/gallonjug" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/sodacan" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/tallcan" = "industrial_plastics",
		"/obj/item/weapon/reagent_containers/food/drinks/shaker" = "assembly_line",
		"/obj/item/weapon/storage/foodbox/chippack" = "assembly_line",
		"/obj/item/weapon/storage/ww2/slunch" = "assembly_line",
		"/obj/structure/TV/television" = "automation",
		"/obj/structure/radio/receiver/loudspeaker" = "assembly_line",
		"/obj/item/alarm_device/loud" = "assembly_line",
		"/obj/structure/radio/transmitter_receiver" = "assembly_line",
		// --- automation (17) ---
		"/obj/structure/fluid_meter" = "automation",
		"/obj/structure/fax_machine" = "automation",
		"/obj/structure/fluid_bottler" = "automation",
		"/obj/structure/fluid_vessel/fast" = "automation",
		"/obj/item/camera" = "automation",
		"/obj/item/tape_recorder" = "automation",
		"/obj/item/cassette" = "automation",
		// Cold War photovoltaics: off-grid panels followed 1950s-70s space cells.
		"/obj/structure/civ_generator/solar/panel" = "automation",
		"/obj/structure/factory_arm/sorting" = "automation",
		"/obj/structure/factory_fabricator/automated" = "automation",
		"/obj/item/factory_belt_assembly/gate" = "automation",
		"/obj/item/factory_belt_assembly/gate/reagent" = "automation",
		"/obj/item/factory_belt_assembly/splitter" = "automation",
		"/obj/item/factory_belt_assembly/fast" = "automation",
		"/obj/structure/factory_monitor" = "automation",
		"/obj/item/factory_belt_assembly/tunnel" = "automation",
		"/obj/item/factory_belt_assembly/tunnel_exit" = "automation",
		// Postwar home appliances and music (postwar_home.dm).
		"/obj/structure/postwar_appliance/air_conditioner" = "automation",
		"/obj/structure/ground_heat_pump" = "automation",
		"/obj/structure/postwar_appliance/dishwasher" = "automation",
		"/obj/item/vacuum_cleaner" = "automation",
		"/obj/structure/postwar_appliance/music_player/record_player" = "automation",
		"/obj/item/vinyl_record" = "automation",
		"/obj/structure/postwar_appliance/music_player/jukebox" = "automation",
		"/obj/structure/postwar_appliance/film_projector" = "automation",
		"/obj/structure/cinema_screen" = "automation",
		"/obj/structure/oven/microwave" = "electronic_computing",
		"/obj/structure/oven/stove" = "electricity",
		"/obj/structure/oven/griddle" = "electricity",
		"/obj/structure/oven/fryer" = "electricity",
		"/obj/item/shamisen/era/guitar/electric" = "electronic_computing",
		"/obj/structure/postwar_appliance/guitar_amp" = "electronic_computing",
		"/obj/structure/vending/sales/vending" = "assembly_line",
		// --- automobiles (14) ---
		"/obj/structure/cargo_hold" = "automobiles",
		"/obj/item/coupling_lines" = "automobiles",
		"/obj/structure/car_workshop" = "automobiles",
		"/obj/structure/assembly_line_bay" = "automobiles",
		"/obj/item/prefab_subassembly_kit/powerpack" = "automobiles",
		"/obj/item/prefab_subassembly_kit/body_kit" = "automobiles",
		"/obj/item/prefab_subassembly_kit/precast_wall_panel" = "automobiles",
		"/obj/item/prefab_subassembly_kit/turret_ring" = "mechanized_war",
		"/obj/structure/car_workshop/hangar" = "powered_flight",
		"/obj/structure/car_workshop/airship_yard" = "lighter_than_air_flight",
		"/obj/structure/vehicleparts/frame/car/aircraft/section" = "powered_flight",
		"/obj/structure/vehicleparts/axis/aircraft/airframe" = "powered_flight",
		"/obj/structure/bed/chair/drivers/aircraft/loose" = "powered_flight",
		"/obj/structure/ils/localizer" = "powered_flight",
		"/obj/structure/ils/glideslope" = "powered_flight",
		"/obj/structure/car_workshop/submarine_pen" = "submarines",
		"/obj/structure/vehicleparts/frame/ship/steel/submarine/section" = "submarines",
		"/obj/structure/vehicleparts/axis/ship/submarine/controls" = "submarines",
		"/obj/structure/vehicleparts/sub_station/loose" = "submarines",
		"/obj/structure/vehicleparts/sub_fitting/battery/loose" = "submarines",
		"/obj/structure/vehicleparts/sub_fitting/air/loose" = "submarines",
		"/obj/structure/car_workshop/shipyard" = "naval_aviation",
		"/obj/item/weapon/shoring_kit" = "submarines",
		"/obj/item/clothing/suit/pressure_suit/diving" = "naval_mines",
		"/obj/item/clothing/head/pressure_helmet/diving" = "naval_mines",
		"/obj/item/pressure_tank/air_hose" = "naval_mines",
		"/obj/structure/diving_air_pump" = "naval_mines",
		"/obj/structure/diving_bell" = "wagons_ships",
		"/obj/item/pressure_tank/diving" = "submarines",
		"/obj/item/clothing/suit/pressure_suit/diving/hard" = "naval_aviation",
		"/obj/item/clothing/head/pressure_helmet/diving/hard" = "naval_aviation",
		"/obj/item/clothing/mask/dive_mask" = "scuba_diving",
		"/obj/item/clothing/shoes/swim_fins" = "scuba_diving",
		"/obj/item/pressure_tank/scuba" = "scuba_diving",
		"/obj/structure/gas_blending_panel" = "mixed_gas_diving",
		"/obj/structure/saturation_chamber" = "saturation_diving",
		"/obj/structure/recompression_chamber" = "mixed_gas_diving",
		"/obj/item/dive_computer" = "electronic_computing",
		"/obj/item/clothing/suit/pressure_suit/diving/atmospheric" = "atmospheric_diving",
		"/obj/item/clothing/head/pressure_helmet/diving/atmospheric" = "atmospheric_diving",
		"/obj/item/sub_hull_plating" = "naval_aviation",
		"/obj/structure/submersible" = "naval_aviation",
		"/obj/structure/life_support/submersible_charger" = "naval_aviation",
		"/obj/item/naval_mine" = "naval_mines",
		"/obj/item/naval_mine/magnetic" = "magnetic_mines",
		"/obj/structure/degaussing_coil" = "magnetic_mines",
		"/obj/structure/wiping_station" = "magnetic_mines",
		"/obj/structure/radar_station" = "powered_flight",
		"/obj/structure/gun_director" = "powered_flight",
		"/obj/structure/fuel_pump" = "combustion",
		"/obj/item/vehicle_drawbar" = "wagons_ships",
		"/obj/item/vehicle_lashing" = "wagons_ships",
		"/obj/structure/vehicle_joint/hinge" = "wagons_ships",
		"/obj/structure/vehicle_joint/piston" = "wagons_ships",
		"/obj/structure/vehicle_joint/rotor" = "steam_power",
		"/obj/structure/vehicle_joint/wing_fold" = "aviation_rocketry",
		"/obj/structure/workshop_machine/shear_legs/crane/steam/vehicle" = "steam_power",
		"/obj/structure/replenishment_rig" = "wagons_ships",
		// civil defence (civil_defence.dm)
		"/obj/structure/air_raid_siren" = "mechanized_war",
		"/obj/structure/simple_door/key_door/anyone/blast_door" = "mechanized_war",
		"/obj/structure/multiz/ladder/shelter_hatch" = "mechanized_war",
		"/obj/item/civil_defence_rations" = "mechanized_war",
		"/obj/structure/air_filter" = "nuclear_power",
		"/obj/item/weapon/storage/backpack/paratrooper" = "powered_flight",
		"/obj/structure/mine_sweep/magnetic" = "magnetic_mines",
		"/obj/structure/mine_sweep/oropesa" = "naval_mines",
		"/obj/structure/torpedo_tube" = "naval_mines",
		"/obj/structure/cannon/modern/ship_turret" = "naval_mines",
		"/obj/structure/hull_armour" = "naval_mines",
		"/obj/item/naval_torpedo" = "naval_mines",
		"/obj/item/naval_torpedo/magnetic" = "magnetic_mines",
		// Anti-submarine gear (naval/anti_submarine.dm).
		"/obj/item/depth_charge" = "magnetic_mines",
		"/obj/structure/depth_charge_rack" = "magnetic_mines",
		"/obj/structure/hydrophone" = "magnetic_mines",
		"/obj/item/weapon/aircraft_bomb" = "powered_flight",
		// Bomb kinds, racks and the sight (aircraft_bombs.dm).
		"/obj/item/weapon/aircraft_bomb/light" = "powered_flight",
		"/obj/item/aircraft_bombsight" = "powered_flight",
		"/obj/item/weapon/aircraft_bomb/heavy" = "aviation_rocketry",
		"/obj/item/weapon/aircraft_bomb/fire" = "aviation_rocketry",
		"/obj/item/weapon/aircraft_bomb/cluster" = "aviation_rocketry",
		"/obj/item/aircraft_bomb_bay" = "aviation_rocketry",
		"/obj/item/aircraft_flaps" = "aviation_rocketry",
		"/obj/item/weapon/aircraft_bomb/guided" = "guided_weapons",
		"/obj/item/airship_planks" = "lighter_than_air_flight",
		"/obj/item/airship_planks/aluminium" = "powered_flight",
		"/obj/item/airship_planks/steel" = "powered_flight",
		"/obj/item/airship_gas_cell" = "lighter_than_air_flight",
		"/obj/item/airship_gas_cell/rubber" = "lighter_than_air_flight",
		"/obj/item/airship_helm_kit" = "lighter_than_air_flight",
		"/obj/structure/airship_bomb_hatch" = "powered_flight",
		"/obj/item/weapon/reagent_containers/gas_vessel" = "lighter_than_air_flight",
		"/obj/item/gas_hose" = "powered_flight",
		"/obj/structure/gas_works/hydrogen_generator" = "powered_flight",
		"/obj/structure/gas_works/helium_separator" = "powered_flight",
		"/obj/structure/gas_works/electrolysis_tank" = "galvanic_cells",
		"/obj/structure/gas_works/brine_cell" = "electricity",
		"/obj/structure/gas_works/air_separation" = "electricity",
		"/obj/structure/gas_works/water_gas_retort" = "factories",
		"/obj/item/weapon/reagent_containers/gas_vessel/cylinder" = "utilities",
		"/obj/structure/gas_compressor" = "utilities",
		"/obj/structure/gas_holder" = "factories",
		"/obj/structure/vehicle_garage" = "automobiles",
		"/obj/item/vehicleparts/frame/bike" = "automobiles",
		"/obj/item/vehicleparts/frame/boat/rhib" = "synthetics",
		"/obj/structure/bed/chair/carseat/left" = "automobiles",
		"/obj/structure/bed/chair/carseat/right" = "automobiles",
		"/obj/structure/bed/chair/drivers" = "automobiles",
		"/obj/structure/bed/chair/drivers/car" = "automobiles",
		"/obj/structure/closet/crate/cart/steel" = "automobiles",
		"/obj/structure/shopping_cart" = "automobiles",
		"/obj/structure/vehicleparts/axis/car" = "automobiles",
		"/obj/structure/vehicleparts/axis/heavy" = "automobiles",
		"/obj/structure/vehicleparts/frame" = "automobiles",
		"/obj/structure/vehicleparts/frame/wood" = "automobiles",
		"/obj/structure/vehicleparts/movement" = "automobiles",
		"/obj/item/vehicle_body_part" = "automobiles",
		"/obj/item/vehicle_body_part/door" = "automobiles",
		"/obj/item/vehicle_body_part/door/glazed" = "automobiles",
		"/obj/item/vehicle_body_part/glass" = "automobiles",
		"/obj/item/vehicle_body_part/glass/windshield" = "automobiles",
		"/obj/item/car_battery" = "electricity",
		"/obj/item/headlight" = "automobiles",
		"/obj/item/vehicle_jack" = "automobiles",
		"/obj/item/vehicle_jack/hydraulic" = "assembly_line",
		"/obj/item/wheel_upgrade/snow_chains" = "automobiles",
		"/obj/item/wheel_upgrade/mud_tyre" = "automobiles",
		"/obj/item/wheel_upgrade/runflat_tyre" = "synthetics",
		"/obj/item/wheel_upgrade/grousers" = "automobiles",
		// --- irrigation (10) ---
		"/obj/structure/sluice_gate" = "irrigation",
		"/obj/structure/retention_pond" = "irrigation",
		"/obj/structure/water_lift/archimedes_screw" = "irrigation",
		"/obj/structure/aqueduct/channel" = "irrigation",
		"/obj/structure/aqueduct/flume" = "irrigation",
		"/obj/structure/aqueduct/arch" = "irrigation",
		"/obj/structure/aqueduct/qanat" = "irrigation",
		"/obj/structure/aqueduct_intake" = "irrigation",
		"/obj/structure/aqueduct_intake/noria" = "irrigation",
		"/obj/structure/sink/aqueduct_fountain" = "irrigation",
		"/obj/structure/aqueduct/pipe" = "irrigation",
		"/obj/structure/earth_tube" = "irrigation",
		"/obj/structure/floor_sleeve" = "irrigation",
		// --- basic_agriculture (12) ---
		"/obj/structure/water_lift/shaduf" = "basic_agriculture",
		"/obj/structure/river_gauge" = "basic_agriculture",
		"/obj/item/stack/material/wool" = "basic_agriculture",
		"/obj/item/weapon/berriesgatherer" = "basic_agriculture",
		"/obj/item/animal_tack/saddle" = "basic_agriculture",
		"/obj/item/animal_tack/harness" = "basic_agriculture",
		"/obj/item/weapon/material/pitchfork" = "basic_agriculture",
		"/obj/item/weapon/material/trowel" = "basic_agriculture",
		"/obj/item/weapon/plough" = "basic_agriculture",
		"/obj/item/weapon/plough/iron" = "basic_agriculture",
		"/obj/item/weapon/plough/hoe" = "basic_agriculture",
		"/obj/structure/hydroponics_tray/planter" = "basic_agriculture",
		"/obj/item/weapon/material/kitchen/utensil/knife/sickle" = "basic_agriculture",
		"/obj/item/weapon/material/part/hoe" = "basic_agriculture",
		"/obj/item/weapon/material/part/sickle" = "basic_agriculture",
		"/obj/item/weapon/material/part/pitchfork" = "basic_agriculture",
		"/obj/item/weapon/shears" = "basic_agriculture",
		"/obj/item/weapon/storage/produce_basket" = "basic_agriculture",
		"/obj/item/weapon/storage/seed_collector" = "basic_agriculture",
		"/obj/item/weapon/farmers_almanac" = "basic_agriculture",
		// --- hydroponics (2) ---
		"/obj/structure/hydroponics_frame" = "hydroponics",
		"/obj/structure/hydroponics_tray" = "hydroponics",
		// --- basic_furniture (19) ---
		"/obj/item/game_board/senet" = "basic_furniture",
		"/obj/item/weapon/stool/wood" = "basic_furniture",
		"/obj/item/weapon/bedsheet" = "basic_furniture",
		"/obj/item/weapon/bedsheet/blue" = "basic_furniture",
		"/obj/item/weapon/bedsheet/brown" = "basic_furniture",
		"/obj/item/weapon/bedsheet/red" = "basic_furniture",
		"/obj/structure/bed/chair/comfy/brown" = "basic_furniture",
		"/obj/structure/bed/chair/wood" = "basic_furniture",
		"/obj/structure/bed/wood" = "basic_furniture",
		"/obj/item/furniture_project" = "basic_furniture",
		"/obj/structure/bed/chair/modular" = "basic_furniture",
		"/obj/structure/bed/wood/modular" = "basic_furniture",
		"/obj/item/weapon/stool/wood/modular" = "basic_furniture",
		"/obj/structure/brazier" = "basic_furniture",
		"/obj/structure/brazier/obsidian" = "basic_furniture",
		"/obj/item/mirror/obsidian" = "basic_furniture",
		"/obj/structure/brazier/sandstone" = "basic_furniture",
		"/obj/structure/brazier/stone" = "basic_furniture",
		"/obj/structure/closet/coffin" = "basic_furniture",
		"/obj/structure/closet/coffin/generic" = "basic_furniture",
		"/obj/structure/table" = "basic_furniture",
		"/obj/structure/table/rack" = "basic_furniture",
		"/obj/structure/table/wood" = "basic_furniture",
		"/obj/structure/component_workbench/joiner" = "basic_furniture",
		"/obj/structure/recruitment_station" = "basic_furniture",
		"/obj/structure/colony_charter" = "basic_furniture",
		"/obj/structure/faction_hall" = "basic_furniture",
		"/obj/structure/faction_hall/nation_assembly" = "basic_furniture",
		// --- basic_tools (28) ---
		"/obj/item/wrist_loop" = "basic_tools",
		"/obj/structure/converter/tanning" = "basic_tools",
		"/obj/structure/dehydrator" = "basic_tools",
		"/obj/item/stack/wooden_dowels" = "basic_tools",
		"/obj/item/rope_spindle" = "basic_tools",
		"/obj/item/weapon/book/research" = "basic_tools",
		"/obj/item/weapon/cane" = "basic_tools",
		"/obj/item/clothing/accessory/storage/harness" = "basic_tools",
		"/obj/item/clothing/accessory/storage/belt_pouch" = "basic_tools",
		"/obj/item/weapon/reagent_containers/glass/grease_horn" = "basic_tools",
		"/obj/item/clothing/accessory/necklace" = "basic_tools",
		"/obj/structure/easel" = "basic_tools",
		"/obj/item/canvas" = "basic_tools",
		"/obj/item/canvas/miniature" = "basic_tools",
		"/obj/item/canvas/table" = "basic_tools",
		"/obj/item/clothing/accessory/necklace/bead" = "basic_tools",
		"/obj/item/clothing/pouch_belt" = "basic_tools",
		"/obj/item/clothing/accessory/storage/baldric" = "basic_tools",
		"/obj/item/clothing/accessory/storage/tool_loop" = "basic_tools",
		"/obj/item/clothing/accessory/storage/sheath/knife" = "basic_tools",
		"/obj/item/clothing/accessory/storage/belt_pouch/fire_pouch" = "basic_tools",
		"/obj/item/weapon/flame/fire_drill" = "basic_tools",
		"/obj/item/clothing/accessory/storage/needle_case" = "basic_tools",
		"/obj/item/clothing/accessory/storage/sheath/neck" = "basic_tools",
		"/obj/item/weapon/chisel" = "basic_tools",
		"/obj/item/weapon/chisel/metal" = "basic_tools",
		"/obj/item/weapon/clay/mold/shovel" = "basic_tools",
		"/obj/item/weapon/clay/mold/fired/sandstone" = "bronze_working",
		"/obj/item/weapon/clay/mold/axehead/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/clay/mold/sword/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/clay/mold/knife/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/clay/mold/spearhead/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/clay/mold/pickaxe/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/clay/mold/shovel/fired/sandstone" = "basic_tools",
		"/obj/item/weapon/clay/mold/arrowhead/fired/sandstone" = "stone_arms",
		"/obj/item/weapon/fishing" = "basic_tools",
		"/obj/item/weapon/fishing/net" = "basic_tools",
		"/obj/item/weapon/longline" = "basic_tools",
		"/obj/item/weapon/mooring" = "wagons_ships",
		"/obj/item/weapon/hammer" = "basic_tools",
		"/obj/item/weapon/material/part/hammer" = "basic_tools",
		"/obj/item/weapon/material/handle" = "basic_tools",
		"/obj/item/weapon/material/hatchet/tribal" = "basic_tools",
		"/obj/item/weapon/material/hatchet/tribal/bone" = "basic_tools",
		"/obj/item/weapon/material/kitchen/rollingpin" = "basic_tools",
		"/obj/item/weapon/material/shovel/bone" = "basic_tools",
		"/obj/item/weapon/material/shovel/spade/wood" = "basic_tools",
		"/obj/item/weapon/plough/digging_stick" = "basic_tools",
		"/obj/item/weapon/material/hatchet/tribal/hand_axe" = "basic_tools",
		"/obj/item/weapon/material/hide_scraper" = "basic_tools",
		"/obj/item/weapon/material/hide_scraper/obsidian" = "basic_tools",
		"/obj/item/weapon/bone_needle" = "basic_tools",
		"/obj/item/weapon/material/hatchet/tribal/adze" = "basic_tools",
		"/obj/item/weapon/material/part/adze" = "basic_tools",
		"/obj/item/weapon/mop" = "basic_tools",
		"/obj/item/weapon/researchkit" = "basic_tools",
		"/obj/item/weapon/swatter" = "basic_tools",
		"/obj/item/weapon/swatter/modern" = "basic_tools",
		"/obj/item/weapon/wrench" = "basic_tools",
		"/obj/structure/fishing_cage" = "basic_tools",
		"/obj/structure/fish_pen" = "basic_tools",
		"/obj/item/weapon/snake_hook" = "herbalism",
		"/obj/structure/snake_box" = "herbalism",
		"/obj/item/weapon/smoke_bundle" = "basic_tools",
		"/obj/structure/kept_hive" = "basic_agriculture",
		"/obj/structure/kept_hive/clay" = "basic_agriculture",
		"/obj/structure/kept_hive/skep" = "basic_agriculture",
		"/obj/structure/beehive" = "advanced_agriculture",
		"/obj/item/honey_frame" = "advanced_agriculture",
		"/obj/item/nucleus_box" = "advanced_agriculture",
		"/obj/item/hive_tool" = "advanced_agriculture",
		"/obj/item/bee_smoker" = "advanced_agriculture",
		"/obj/structure/honey_extractor" = "advanced_agriculture",
		// Farm machinery (farm_machinery.dm).
		"/obj/item/weapon/material/scythe/old" = "iron_tools",
		"/obj/item/weapon/material/part/scythe" = "iron_tools",
		"/obj/structure/closet/crate/cart/seed_drill" = "advanced_agriculture",
		"/obj/structure/closet/crate/cart/reaper" = "advanced_agriculture",
		"/obj/structure/workshop_machine/hopper/threshing_machine" = "advanced_agriculture",
		"/obj/structure/workshop_machine/sewing_machine" = "ready_made",
		"/obj/structure/closet/crate/rover_trailer/gang_plough" = "automobiles",
		"/obj/structure/closet/crate/rover_trailer/goods" = "automobiles",
		"/obj/structure/closet/crate/rover_trailer/goods/livestock" = "automobiles",
		"/obj/structure/closet/crate/rover_trailer/combine" = "power_tools",
		"/obj/item/weapon/trap_kit/snare" = "basic_tools",
		"/obj/item/weapon/trap_kit/deadfall" = "basic_tools",
		"/obj/item/weapon/trap_kit/weir" = "basic_tools",
		"/obj/structure/dugout_log" = "basic_tools",
		"/obj/item/weapon/paddle" = "basic_tools",
		"/obj/item/boat_rollers" = "basic_tools",
		"/obj/item/weapon/leash" = "basic_tools",
		// --- brickmaking (12) ---
		"/obj/covers/stone_wall/brick" = "brickmaking",
		"/obj/covers/stone_wall/brick/archway" = "brickmaking",
		"/obj/covers/stonebrickfloor" = "brickmaking",
		"/obj/covers/brick_paving" = "brickmaking",
		"/obj/item/stack/material/stonebrick" = "brickmaking",
		"/obj/item/stack/material/marblebrick" = "brickmaking",
		"/obj/covers/marble_wall/plain/brick" = "brickmaking",
		"/obj/item/weapon/clay/advclaybricks" = "brickmaking",
		"/obj/structure/workshop_machine/brick_bench" = "brickmaking",
		"/obj/item/weapon/clay/advclaybricks/cement" = "brickmaking",
		"/obj/item/weapon/clay/roofing/black" = "brickmaking",
		"/obj/item/weapon/clay/roofing/blue" = "brickmaking",
		"/obj/item/weapon/stucco/generic" = "brickmaking",
		"/obj/item/weapon/stucco/roman" = "brickmaking",
		// --- bronze_weapons (10) ---
		"/obj/item/ammo_casing/bolt" = "crossbows",
		"/obj/item/clothing/accessory/armband/punk" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/montefortino" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/napoleonic/dragoon" = "bronze_weapons",
		"/obj/item/clothing/head/helmet/phrigian" = "bronze_weapons",
		"/obj/item/clothing/suit/armor/medieval/bronze_chestplate" = "bronze_weapons",
		"/obj/item/stack/ammopart/stoneball" = "bronze_weapons",
		"/obj/item/weapon/material/thrown/kunai_normal" = "bronze_weapons",
		"/obj/item/weapon/material/thrown/star" = "bronze_weapons",
		"/obj/item/weapon/melee/classic_baton/whip" = "bronze_weapons",
		// --- bronze_working (8) ---
		"/obj/structure/bell" = "bronze_working",
		"/obj/structure/molding_box" = "bronze_working",
		"/obj/item/weapon/casting_pattern/bell" = "bronze_working",
		"/obj/item/weapon/clay/mold" = "bronze_working",
		"/obj/item/weapon/storage/ore_collector" = "bronze_working",
		"/obj/structure/furnace/kiln" = "bronze_working",
		"/obj/structure/furnace/kiln/sandstone" = "bronze_working",
		"/obj/structure/furnace/kiln/stone" = "bronze_working",
		"/obj/structure/workshop_machine/bellows" = "bronze_working",
		"/obj/item/weapon/caltrops" = "bronze_working",
		// --- cannon (2) ---
		"/obj/item/cannon_ball" = "cannon",
		"/obj/structure/cannon" = "cannon",
		"/obj/item/weapon/casting_pattern/cannon" = "cannon",
		"/obj/structure/cannon/hooped" = "cannon",
		"/obj/structure/cannon/rocket/war_frame" = "cannon",
		"/obj/item/cannon_ball/rocket/war" = "cannon",
		"/obj/structure/closet/crate/cart/limber" = "cannon",
		"/obj/structure/railing/built/gunwale/gun_port" = "cannon",
		// --- cartridge_ammo (5) ---
		"/obj/item/clothing/accessory/storage/lanyard/pistol" = "cartridge_ammo",
		"/obj/item/ammo_magazine/emptybelt" = "cartridge_ammo",
		// Emplaced machine guns, forged at the anvil: the water-cooled WW1 guns
		// with cartridges, the WW2 guns and the 12.7mm heavies with self-loading
		// arms, the post-war general-purpose guns with automatic weapons.
		"/obj/item/weapon/gun/projectile/automatic/stationary/gatling" = "rifling",
		"/obj/item/ammo_magazine/gatling" = "rifling",
		"/obj/item/weapon/gun/projectile/automatic/stationary/maxim" = "cartridge_ammo",
		"/obj/item/weapon/gun/projectile/automatic/stationary/mg08" = "cartridge_ammo",
		"/obj/item/weapon/gun/projectile/automatic/stationary/vickers" = "cartridge_ammo",
		"/obj/item/weapon/gun/projectile/automatic/stationary/hotchkiss1914" = "cartridge_ammo",
		"/obj/item/weapon/gun/projectile/automatic/stationary/type3" = "cartridge_ammo",
		"/obj/item/weapon/gun/projectile/automatic/stationary/mg34" = "selfloading_firearms",
		"/obj/item/weapon/gun/projectile/automatic/stationary/browning" = "selfloading_firearms",
		"/obj/item/weapon/gun/projectile/automatic/stationary/breda30" = "selfloading_firearms",
		"/obj/item/weapon/gun/projectile/automatic/stationary/type98" = "selfloading_firearms",
		"/obj/item/weapon/gun/projectile/automatic/stationary/dshk" = "selfloading_firearms",
		"/obj/item/weapon/gun/projectile/automatic/stationary/m2browning" = "selfloading_firearms",
		// The 40mm anti-aircraft gun and its flak (aa_gun.dm).
		"/obj/item/weapon/gun/projectile/automatic/stationary/autocannon/bofors" = "selfloading_firearms",
		"/obj/item/ammo_magazine/a40mm_flak" = "selfloading_firearms",
		// Cold War air defence and air-launched weapons (air_defence.dm).
		"/obj/item/weapon/sam_launcher" = "missiles",
		"/obj/structure/sam_site" = "missiles",
		"/obj/item/aircraft_rocket_pod/empty" = "missiles",
		"/obj/item/flare_dispenser" = "missiles",
		"/obj/item/guided_missile" = "missiles",
		"/obj/item/ejection_seat" = "aviation_rocketry",
		"/obj/item/aircraft_transponder" = "aviation_rocketry",
		"/obj/structure/control_tower" = "aviation_rocketry",
		"/obj/item/weapon/gun/projectile/automatic/stationary/pkm" = "automatic_weapons",
		"/obj/item/ammo_feed" = "automatic_weapons",
		"/obj/item/weapon/gun/projectile/automatic/stationary/mg3" = "automatic_weapons",
		"/obj/item/weapon/gun/projectile/automatic/stationary/fnmag" = "automatic_weapons",
		"/obj/item/weapon/gun/projectile/automatic/stationary/nsvt" = "automatic_weapons",
		"/obj/item/weapon/gun/projectile/automatic/stationary/autocannon" = "mechanized_war",
		"/obj/item/ammo_magazine/emptymagazine" = "cartridge_ammo",
		"/obj/item/ammo_magazine/emptymagazine/rifle" = "cartridge_ammo",
		"/obj/item/stack/ammopart/casing/grenade" = "cartridge_ammo",
		// --- carts (6) ---
		"/obj/structure/closet/crate/cart/copper" = "carts",
		"/obj/structure/closet/crate/cart/stone" = "carts",
		"/obj/structure/closet/crate/cart/wooden" = "carts",
		"/obj/covers/wood/ramp" = "carts",
		"/obj/structure/vehicle/carriage" = "carts",
		"/obj/item/weapon/bridge_span/pontoon" = "mechanized_war",
		"/obj/item/weapon/bridge_span/bailey" = "mechanized_war",
		"/obj/item/weapon/bridge_span/bailey_set" = "mechanized_war",
		"/obj/structure/balloon/hot_air" = "optics_instruments",
		"/obj/structure/balloon/gas/observation" = "lighter_than_air_flight",
		"/obj/structure/balloon/gas/barrage" = "selfloading_firearms",
		"/obj/structure/gas_lamp" = "factories",
		"/obj/item/navigation_instrument/astrolabe" = "workshops",
		"/obj/item/navigation_instrument/sextant" = "optics_instruments",
		"/obj/item/navigation_instrument/chronometer" = "optics_instruments",
		"/obj/item/navigation_instrument/lodestone" = "workshops",
		"/obj/item/navigation_instrument/binnacle" = "optics_instruments",
		"/obj/item/navigation_instrument/log_line" = "optics_instruments",
		"/obj/item/navigation_instrument/gyrocompass" = "naval_aviation",
		"/obj/item/navigation_instrument/direction_finder" = "naval_aviation",
		"/obj/structure/leading_mark/radio" = "naval_aviation",
		"/obj/item/weapon/greek_fire_pot" = "fortifications",
		"/obj/structure/greek_fire_siphon" = "fortifications",
		"/obj/structure/vehicle/carriage/chariot" = "bronze_weapons",
		"/obj/structure/vehicle/bicycle/running" = "wagons_ships",
		"/obj/structure/vehicle/raft" = "carts",
		"/obj/structure/safehouse_depot" = "carts",
		// --- classical_dress (37) ---
		"/obj/item/clothing/head/ainu_bandana" = "classical_dress",
		"/obj/item/clothing/head/egyptian_headdress_black" = "classical_dress",
		"/obj/item/clothing/head/egyptian_headdress_blue" = "classical_dress",
		"/obj/item/clothing/head/egyptian_headdress_red" = "classical_dress",
		"/obj/item/clothing/head/fiendish" = "classical_dress",
		"/obj/item/clothing/head/mayan_headdress" = "classical_dress",
		"/obj/item/clothing/head/nemes" = "classical_dress",
		"/obj/item/clothing/head/pakol" = "classical_dress",
		"/obj/item/clothing/head/pharoah" = "classical_dress",
		"/obj/item/clothing/head/rice_hat" = "classical_dress",
		"/obj/item/clothing/head/semitic_cap" = "classical_dress",
		"/obj/item/clothing/head/steppe_shaman" = "classical_dress",
		"/obj/item/clothing/shoes/aztec_sandals" = "classical_dress",
		"/obj/item/clothing/shoes/geta" = "classical_dress",
		"/obj/item/clothing/shoes/roman" = "classical_dress",
		"/obj/item/clothing/shoes/steppe_shoes" = "classical_dress",
		"/obj/item/clothing/suit/storage/jacket/steppe_shaman" = "classical_dress",
		"/obj/item/clothing/under/ainu" = "classical_dress",
		"/obj/item/clothing/under/ainu2" = "classical_dress",
		"/obj/item/clothing/under/celtic_long_braccae" = "classical_dress",
		"/obj/item/clothing/under/celtic_short_braccae" = "classical_dress",
		"/obj/item/clothing/under/custom/celtic" = "classical_dress",
		"/obj/item/clothing/under/custom/shendyt" = "classical_dress",
		"/obj/item/clothing/under/custom/stola" = "classical_dress",
		"/obj/item/clothing/under/custom/toga" = "classical_dress",
		"/obj/item/clothing/under/halfhuipil" = "classical_dress",
		"/obj/item/clothing/under/hanfu" = "classical_dress",
		"/obj/item/clothing/under/hanfu/green" = "classical_dress",
		"/obj/item/clothing/under/hanfu/light" = "classical_dress",
		"/obj/item/clothing/under/huipil" = "classical_dress",
		"/obj/item/clothing/under/kimono" = "classical_dress",
		"/obj/item/clothing/under/mayan_loincloth" = "classical_dress",
		"/obj/item/clothing/under/medieval/steppe_tunic" = "classical_dress",
		"/obj/item/clothing/under/pharaoh" = "classical_dress",
		"/obj/item/clothing/under/pharaoh2" = "classical_dress",
		"/obj/item/clothing/under/sari/blue" = "classical_dress",
		"/obj/item/clothing/under/sari/red" = "classical_dress",
		// --- combustion (17) ---
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike25" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/bike75" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/small" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank" = "combustion",
		"/obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank" = "combustion",
		"/obj/structure/fuelpump/n" = "combustion",
		"/obj/structure/fuelpump/s" = "combustion",
		"/obj/structure/fuelpump/small" = "combustion",
		"/obj/structure/fuelpump/star" = "combustion",
		"/obj/structure/oil_deposits" = "combustion",
		"/obj/structure/oilwell" = "combustion",
		"/obj/item/weapon/offshore_survey_kit" = "modern_construction",
		"/obj/item/weapon/prospector_kit" = "steam_power",
		"/obj/item/weapon/seismic_survey_set" = "electricity",
		"/obj/structure/oil_derrick" = "steam_power",
		"/obj/structure/oil_derrick/rotary" = "combustion",
		"/obj/structure/oilwell/pump_jack" = "combustion",
		"/obj/item/weapon/bridge_span/offshore" = "modern_construction",
		"/obj/item/weapon/reagent_containers/glass/barrel/modern/offshore" = "modern_construction",
		"/obj/structure/oilwell/offshore" = "modern_construction",
		"/obj/structure/refinery" = "combustion",
		"/obj/structure/coal_liquefaction" = "industrial_plastics",
		"/obj/structure/refinery/biofuel" = "combustion",
		"/obj/structure/train_car_kit/loco_diesel" = "combustion",
		"/obj/structure/train_car_kit/loco_dieselmain" = "combustion",
		// The bakelizer turns crude petroleum into plastic, so it belongs with the
		// refineries in the Main tree. Under the specialist Tailoring tree
		// (Synthetic Fabrics) factionless players could never unlock it.
		"/obj/structure/bakelizer" = "combustion",
		"/obj/structure/hot_press" = "combustion",
		// Particle board is pressed in the hot press (particle_board.dm).
		"/obj/structure/table/rack/shelf/wooden/particle_board" = "combustion",
		"/obj/structure/table/modern/table/particle_board" = "combustion",
		"/obj/structure/closet/cabinet/particle_board" = "combustion",
		"/obj/structure/closet/cabinet/particle_board/wall" = "combustion",
		"/obj/structure/bookcase/particle_board" = "combustion",
		"/obj/covers/wood_wall/particle_board" = "combustion",
		"/obj/covers/wood/particle_board" = "combustion",
		"/obj/structure/layup_table" = "modern_construction",
		// --- cooperage (17) ---
		"/obj/structure/closet/ice_house" = "cooperage",
		"/obj/item/weapon/storage/food_carrier/bento" = "cooperage",
		"/obj/structure/well_fitting/windlass" = "cooperage",
		"/obj/item/weapon/reagent_containers/glass/barrel" = "cooperage",
		"/obj/structure/fluid_tank/cistern" = "cooperage",
		"/obj/structure/fluid_intake/wooden" = "cooperage",
		"/obj/structure/water_tap/trough" = "cooperage",
		"/obj/item/weapon/storage/backpack" = "cooperage",
		"/obj/item/weapon/storage/backpack/pack_frame" = "cooperage",
		"/obj/item/weapon/storage/backpack/rucksack" = "cooperage",
		"/obj/item/weapon/storage/belt/leather" = "cooperage",
		"/obj/item/weapon/storage/foodbox" = "cooperage",
		"/obj/item/weapon/storage/ww2/shaving_kit" = "cooperage",
		"/obj/structure/closet/crate/chest" = "cooperage",
		"/obj/structure/closet/crate/sea_strongbox" = "wagons_ships",
		"/obj/structure/sea_bounty_board" = "wagons_ships",
		"/obj/structure/closet/crate/empty" = "cooperage",
		"/obj/structure/cargo_hatch" = "cooperage",
		"/obj/structure/closet/deck_locker" = "cooperage",
		"/obj/structure/loft_stairs/below_deck" = "cooperage",
		"/obj/structure/loft/below_deck" = "cooperage",
		"/obj/structure/loft_stairs/below_deck/hatch" = "cooperage",
		"/obj/structure/loft/below_deck/bilge" = "cooperage",
		"/obj/structure/loft_stairs/below_deck/hatch/bilge" = "cooperage",
		"/obj/structure/loft_stairs/deck_ladder" = "cooperage",
		"/obj/structure/loft_stairs/deck_ladder/upper" = "cooperage",
		"/obj/structure/closet/crate/empty/large" = "cooperage",
		"/obj/structure/closet/crate/large" = "cooperage",
		"/obj/structure/closet/crate/ww2" = "cooperage",
		"/obj/structure/cutting_board" = "cooperage",
		"/obj/structure/meat_grinder" = "cooperage",
		"/obj/structure/reagent_dispensers/largebarrel" = "cooperage",
		// --- crossbows (3) ---
		"/obj/item/weapon/gun/projectile/bow/compoundbow" = "synthetics",
		"/obj/item/weapon/gun/projectile/bow/crossbow" = "crossbows",
		"/obj/item/weapon/gun/projectile/bow/longbow" = "crossbows",
		// --- digital_computing (8) ---
		"/obj/structure/fluid_vessel/industrial" = "digital_computing",
		"/obj/structure/factory_arm/stack" = "digital_computing",
		"/obj/structure/factory_fabricator/computerized" = "digital_computing",
		// --- additive_manufacturing (9) ---
		"/obj/structure/factory_fabricator/printer" = "additive_manufacturing",
		"/obj/structure/factory_fabricator/printer/resin" = "additive_manufacturing",
		// --- consumer_electronics (9) ---
		"/obj/item/weapon/telephone/mobile/smartphone" = "consumer_electronics",
		"/obj/structure/lamp/lamp_big/led" = "digital_computing",
		"/obj/structure/battery/lithium_ion" = "digital_computing",
		// --- smart_home (9) ---
		"/obj/structure/smart_hub" = "smart_home",
		"/obj/structure/smart_speaker" = "smart_home",
		"/obj/item/weapon/smart_lock" = "smart_home",
		"/obj/structure/smart_sensor" = "smart_home",
		"/obj/structure/smart_sensor/doorbell" = "smart_home",
		"/obj/structure/smart_thermostat" = "smart_home",
		"/obj/structure/smart_heater" = "smart_home",
		"/obj/structure/smart_hub/steward" = "smart_home",
		// --- uav_drones (9) ---
		"/obj/item/drone_controller" = "uav_drones",
		"/obj/structure/drone/flying" = "uav_drones",
		"/obj/structure/drone/flying/grenade" = "uav_drones",
		// --- rocketry / planetary_survey / crewed_flight / orbital_flight / sealed_habitats / life_support / pressure_suits / off_world_mining / surface_vehicles / local_resources (9) ---
		"/obj/structure/launch_rail" = "rocketry",
		"/obj/item/space_probe" = "rocketry",
		"/obj/structure/survey_console" = "rocketry",
		"/obj/item/space_probe/advanced" = "planetary_survey",
		"/obj/structure/region_gate/trail_marker/launch_pad" = "crewed_flight",
		"/obj/structure/crewed_lander" = "crewed_flight",
		"/obj/item/lunar_kit" = "crewed_flight",
		"/obj/structure/crewed_lander/kettle" = "crewed_flight",
		"/obj/item/transfer_hose" = "crewed_flight",
		"/obj/structure/bulk_tank" = "crewed_flight",
		"/obj/item/rover_kit" = "surface_vehicles",
		"/obj/structure/crewed_lander/orbital_rocket" = "orbital_flight",
		"/obj/structure/rocket_works" = "orbital_flight",
		"/obj/structure/rocket_stand" = "orbital_flight",
		"/obj/item/engine_overhaul_kit" = "orbital_flight",
		"/obj/structure/crewed_lander/orbital_rocket/reusable" = "orbital_flight",
		"/obj/structure/crewed_lander/freighter" = "orbital_flight",
		"/obj/structure/docking_port" = "orbital_flight",
		"/obj/structure/ils/docking_beacon" = "orbital_flight",
		"/obj/structure/freight_dispatcher" = "orbital_flight",
		"/obj/structure/zero_g_lab" = "orbital_flight",
		"/obj/structure/zero_g_lab/refinery" = "orbital_flight",
		"/obj/structure/orbital_battery" = "orbital_flight",
		"/obj/item/orbital_shell" = "orbital_flight",
		"/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars/rangefinder/target_designator" = "orbital_flight",
		"/obj/item/hull_plate" = "orbital_flight",
		"/obj/structure/point_defence" = "orbital_flight",
		"/obj/structure/crewed_lander/satellite_launcher" = "orbital_flight",
		"/obj/structure/satellite_station" = "orbital_flight",
		"/obj/item/satellite/weather" = "orbital_flight",
		"/obj/item/satellite/comms" = "orbital_flight",
		"/obj/item/satellite/navigation" = "orbital_flight",
		"/obj/item/satellite/data_relay" = "orbital_flight",
		"/obj/item/satellite/survey" = "orbital_flight",
		"/obj/item/satellite/spy" = "orbital_flight",
		"/obj/item/gps_receiver" = "digital_computing",
		"/obj/structure/orbit_truss" = "orbital_flight",
		"/obj/item/eva_tether" = "orbital_flight",
		"/obj/item/habitat_kit/orbital_workshop" = "orbital_flight",
		"/obj/item/habitat_kit/node" = "orbital_flight",
		"/obj/item/sector_beacon" = "orbital_flight",
		"/obj/structure/telecom/relay/station" = "electricity",
		"/obj/structure/orbit_thruster" = "orbital_flight",
		"/obj/structure/orbit_rcs_jets" = "orbital_flight",
		"/obj/structure/orbit_gyroscope" = "orbital_flight",
		"/obj/structure/civ_generator/solar/wing/tracking" = "orbital_flight",
		"/obj/structure/civ_generator/isotope" = "orbital_flight",
		"/obj/structure/civ_generator/solar/wing" = "orbital_flight",
		"/obj/structure/civ_generator/fuel_cell" = "orbital_flight",
		"/obj/structure/life_support/radiator" = "orbital_flight",
		"/obj/structure/region_gate/launch_complex" = "orbital_flight",
		"/obj/structure/orbit_console" = "orbital_flight",
		"/obj/structure/chart_helm/orbit" = "orbital_flight",
		"/obj/item/habitat_kit" = "sealed_habitats",
		"/obj/item/habitat_kit/greenhouse" = "sealed_habitats",
		"/obj/item/habitat_kit/workshop" = "sealed_habitats",
		"/obj/item/habitat_kit/storage" = "sealed_habitats",
		"/obj/item/habitat_kit/airlock" = "sealed_habitats",
		"/obj/item/habitat_kit/moon_pool" = "sealed_habitats",
		"/obj/structure/seabed_works" = "sealed_habitats",
		"/obj/item/stack/cable_coil/subsea" = "sealed_habitats",
		"/obj/item/hull_gland" = "sealed_habitats",
		"/obj/structure/cable_landing" = "sealed_habitats",
		"/obj/structure/subsea_cable_drum" = "sealed_habitats",
		"/obj/structure/civ_generator/interconnector" = "sealed_habitats",
		"/obj/structure/hull_ballast" = "sealed_habitats",
		"/obj/structure/hull_dive_station" = "sealed_habitats",
		"/obj/structure/hull_sonar_station" = "sealed_habitats",
		"/obj/structure/reactor_desk" = "compact_reactors",
		"/obj/structure/hull_periscope" = "sealed_habitats",
		"/obj/structure/hull_sub_bay" = "sealed_habitats",
		"/obj/structure/hull_sub_bay/moon_pool" = "sealed_habitats",
		"/obj/structure/buoy/marker" = "sealed_habitats",
		"/obj/item/habitat_sealant" = "sealed_habitats",
		"/obj/structure/life_support/electrolyser" = "life_support",
		"/obj/structure/life_support/scrubber" = "life_support",
		"/obj/item/sorbent_cartridge" = "life_support",
		"/obj/structure/life_support/heater" = "life_support",
		"/obj/structure/life_support/bilge_pump" = "life_support",
		"/obj/structure/life_support/water_recycler" = "life_support",
		"/obj/structure/life_support/oxygen_reclaimer" = "life_support",
		"/obj/structure/life_support/oxygen_reclaimer/sabatier" = "closed_loop_habitats",
		"/obj/structure/life_support/scrubber/swing_bed" = "closed_loop_habitats",
		"/obj/structure/life_support/water_recycler/closed_loop" = "closed_loop_habitats",
		"/obj/item/clothing/suit/pressure_suit" = "pressure_suits",
		"/obj/item/clothing/shoes/magboots" = "pressure_suits",
		"/obj/item/clothing/head/pressure_helmet" = "pressure_suits",
		"/obj/item/pressure_tank" = "pressure_suits",
		"/obj/item/pressure_suit_patch" = "pressure_suits",
		"/obj/structure/drill/regolith_rig" = "off_world_mining",
		"/obj/structure/reagent_dispensers/ice_melter" = "off_world_mining",
		"/obj/structure/car_workshop/rover_bay" = "surface_vehicles",
		"/obj/structure/rover_charger" = "surface_vehicles",
		"/obj/structure/closet/crate/rover_trailer" = "surface_vehicles",
		"/obj/structure/reagent_dispensers/propellant_plant" = "local_resources",
		"/obj/structure/reagent_dispensers/propellant_plant/methalox" = "local_resources",
		"/obj/item/weapon/analyser" = "digital_computing",
		"/obj/item/weapon/telephone/mobile" = "digital_computing",
		"/obj/item/integrated_circuit" = "digital_computing",
		"/obj/item/computer_module/processor/microprocessor" = "digital_computing",
		"/obj/item/computer_module/storage/hard_drive" = "digital_computing",
		"/obj/structure/modular_computer/desktop" = "digital_computing",
		"/obj/structure/modular_computer/laptop" = "digital_computing",
		"/obj/item/computer_module/battery" = "digital_computing",
		"/obj/structure/data_router" = "digital_computing",
		"/obj/structure/data_access_point" = "digital_computing",
		"/obj/structure/data_uplink" = "digital_networks",
		"/obj/structure/data_dish" = "digital_networks",
		"/obj/structure/data_router/backbone" = "digital_networks",
		"/obj/structure/data_access_point/mesh" = "digital_networks",
		"/obj/item/computer_module/network_card/wireless" = "digital_computing",
		"/obj/item/stack/data_lan_cable/fibre" = "digital_computing",
		"/obj/item/computer_module/processor/multicore" = "digital_computing",
		"/obj/item/computer_module/storage/solid_state" = "consumer_electronics",
		// --- electronic_computing (7) ---
		"/obj/structure/modular_computer" = "electronic_computing",
		"/obj/item/computer_module/processor" = "electronic_computing",
		"/obj/item/computer_module/storage" = "electronic_computing",
		"/obj/item/computer_module/media_reader" = "electronic_computing",
		"/obj/item/computer_module/disk" = "electronic_computing",
		"/obj/item/computer_module/network_card" = "electronic_computing",
		"/obj/structure/data_switch" = "electronic_computing",
		"/obj/structure/modular_computer/terminal" = "electronic_computing",
		"/obj/structure/data_modem" = "electronic_computing",
		"/obj/structure/data_microwave" = "electronic_computing",
		"/obj/structure/microwave_reflector" = "electronic_computing",
		"/obj/item/computer_module/printer" = "electronic_computing",
		"/obj/item/circuit_shell/compact_remote" = "digital_computing",
		"/obj/item/circuit_shell/mechanism_port" = "digital_computing",
		"/obj/item/car_alarm" = "digital_computing",
		"/obj/item/circuit_shell/vehicle_port" = "digital_computing",
		"/obj/item/circuit_shell/turret_mount" = "digital_computing",
		"/obj/item/iff_badge" = "digital_computing",
		"/obj/item/fitted_lock/card" = "digital_computing",
		"/obj/item/weapon/key/blank/card" = "digital_computing",
		"/obj/item/card_encoder" = "digital_computing",
		"/obj/item/weapon/punch_card" = "digital_computing",
		"/obj/structure/punch_assembler" = "digital_computing",
		"/obj/item/weapon/radio/walkietalkie/headset" = "digital_computing",
		"/obj/structure/cell_tower" = "digital_computing",
		"/obj/structure/civ_generator/solar" = "digital_computing",
		"/obj/structure/civ_generator/wind/turbine" = "digital_computing",
		// --- early_economy (19) ---
		"/obj/item/clothing/accessory/storage/coinpouch" = "early_economy",
		"/obj/item/coin_die" = "early_economy",
		"/obj/structure/boundary_stone" = "early_economy",
		"/obj/structure/closet/crate/faction_strongbox" = "early_economy",
		"/obj/structure/war_banner" = "early_economy",
		"/obj/structure/closet/crate/money_changer" = "early_economy",
		"/obj/item/stack/money/coppercoin" = "early_economy",
		"/obj/item/stack/money/goldcoin" = "early_economy",
		"/obj/item/stack/money/silvercoin" = "early_economy",
		"/obj/item/weapon/storage/bag/cash" = "early_economy",
		"/obj/structure/closet/crate/cash_register" = "factories",
		"/obj/structure/specialist_trader/apothecary" = "early_economy",
		"/obj/structure/specialist_trader/armourer" = "early_economy",
		"/obj/structure/specialist_trader/jeweller" = "early_economy",
		"/obj/structure/specialist_trader/provisioner" = "early_economy",
		"/obj/structure/specialist_trader/scrap_dealer" = "early_economy",
		"/obj/structure/stockmarket" = "printing_currency",
		"/obj/structure/closet/crate/bank_counter" = "printing_currency",
		"/obj/structure/supplier" = "early_economy",
		"/obj/structure/vending/sales/market_stall" = "early_economy",
		"/obj/structure/voting" = "early_economy",
		// --- electricity (24) ---
		"/obj/structure/workshop_machine/wire_bench" = "electricity",
		"/obj/structure/mechanism_relay" = "electricity",
		"/obj/item/gem_tester/refractometer" = "electricity",
		"/obj/item/connector" = "electricity",
		"/obj/item/connector/bus_tie" = "electricity",
		"/obj/structure/civ_generator/shore_port/outlet" = "electricity",
		"/obj/structure/civ_generator/shore_port/inlet" = "electricity",
		"/obj/item/weapon/battery" = "electricity",
		"/obj/item/connector/riser" = "electricity",
		"/obj/structure/lift_drive/electric" = "electricity",
		"/obj/structure/lift_call/button" = "electricity",
		"/obj/item/stack/cable_coil/blue" = "electricity",
		"/obj/item/stack/data_lan_cable" = "electronic_computing",
		"/obj/item/stack/data_lan_cable/sealed" = "electronic_computing",
		"/obj/item/stack/cable_coil/cyan" = "electricity",
		"/obj/item/stack/cable_coil/green" = "electricity",
		"/obj/item/stack/cable_coil/iron" = "electricity",
		"/obj/item/stack/cable_coil/aluminium" = "electricity",
		"/obj/item/stack/cable_coil/silver" = "electricity",
		"/obj/item/stack/cable_coil/gold" = "electricity",
		"/obj/item/stack/cable_coil/orange" = "electricity",
		"/obj/item/stack/cable_coil/pink" = "electricity",
		"/obj/item/stack/cable_coil/red" = "electricity",
		// Plain cable supplies the Electricity prototype before that node unlocks:
		// it is taught by Galvanic Cells, a prerequisite of Electricity.
		"/obj/item/stack/cable_coil/white" = "galvanic_cells",
		"/obj/item/stack/cable_coil/yellow" = "electricity",
		"/obj/item/stack/material/electronics" = "electricity",
		"/obj/structure/grinder/constructed" = "electricity",
		"/obj/structure/telegraph" = "galvanic_cells",
		"/obj/structure/weather_instrument/station" = "electricity",
		"/obj/structure/teleprinter" = "electricity",
		// Wind chargers (1920s-30s) need only dynamos and cable.
		"/obj/structure/civ_generator/wind/charger" = "electricity",
		"/obj/structure/power_point/transformer" = "electricity",
		"/obj/structure/power_meter" = "electricity",
		"/obj/structure/power_point/outlet" = "electricity",
		"/obj/structure/power_point/pole" = "electricity",
		// Electric traction (train_electric.dm).
		"/obj/structure/train_catenary" = "electricity",
		"/obj/structure/train_car_kit/loco_electric" = "electricity",
		"/obj/structure/train_car_kit/loco_tram" = "electricity",
		"/obj/structure/civ_generator/waterwheel" = "electricity",
		"/obj/structure/civ_generator/dynamo" = "electricity",
		"/obj/structure/civ_generator/dynamo/alternator" = "electricity",
		"/obj/structure/civ_generator/power_converter" = "electricity",
		"/obj/structure/civ_generator/power_converter/rotary" = "electricity",
		"/obj/structure/civ_generator/power_converter/transformer" = "electricity",
		"/obj/item/stack/cable_coil/medium_voltage" = "electricity",
		"/obj/structure/power_point/pole/concrete" = "electricity",
		"/obj/structure/power_protection" = "electricity",
		"/obj/structure/power_protection/breaker" = "electricity",
		"/obj/structure/power_protection/isolator" = "electricity",
		"/obj/structure/power_protection/line_switch" = "electricity",
		"/obj/structure/power_protection/line_switch/time_switch" = "electricity",
		"/obj/structure/power_protection/line_switch/daylight_switch" = "consumer_electronics",
		"/obj/structure/power_point/power_strip" = "electricity",
		"/obj/item/power_adapter" = "electricity",
		"/obj/item/portable_generator/hand_crank" = "electricity",
		"/obj/item/portable_generator/petrol" = "combustion",
		"/obj/item/portable_generator/solar" = "automation",
		"/obj/structure/synchroscope" = "electricity",
		"/obj/item/stack/cable_coil/high_voltage" = "hv_transmission",
		"/obj/structure/power_point/pole/pylon" = "hv_transmission",
		"/obj/structure/civ_generator/power_converter/transformer/substation" = "hv_transmission",
		"/obj/structure/civ_generator/power_converter/mercury_arc" = "hv_transmission",
		"/obj/structure/civ_generator/power_converter/solid_state_rectifier" = "power_electronics",
		"/obj/structure/civ_generator/power_converter/inverter" = "power_electronics",
		"/obj/structure/civ_generator/power_converter/hvdc_station" = "power_electronics",
		"/obj/item/stack/cable_coil/subsea/high_voltage" = "power_electronics",
		"/obj/structure/grid_panel" = "power_electronics",
		"/obj/structure/inductive_pad" = "consumer_electronics",
		"/obj/structure/power_beam_transmitter" = "orbital_flight",
		"/obj/structure/civ_generator/power_converter/rectenna" = "orbital_flight",
		"/obj/structure/workshop_machine/mover/electric_motor" = "electricity",
		"/obj/structure/closet/crate/shipping_container" = "automation",
		"/obj/structure/container_crane" = "automation",
		"/obj/structure/vehicle/motorcycle/forklift" = "power_tools",
		"/obj/structure/civ_generator/hydro_turbine" = "electricity",
		"/obj/structure/hydro_dam" = "electricity",
		"/obj/structure/hydro_dam/spillway" = "electricity",
		"/obj/structure/plating_bath" = "electricity",
		"/obj/structure/aluminium_works/digester" = "aluminium_refining",
		"/obj/structure/aluminium_works/reduction_pot" = "aluminium_refining",
		// --- factories (29) ---
		"/obj/structure/workshop_machine/fitting/hydraulic_press" = "factories",
		// Steam-era factory floor: plain belts, their drive, parts bins and
		// the feeder arm run on a steam engine and plain cable.
		"/obj/item/factory_belt_assembly" = "factories",
		"/obj/structure/closet/crate/factory_bin" = "factories",
		"/obj/structure/tanning_drum" = "factories",
		"/obj/structure/factory_drive" = "factories",
		"/obj/structure/vehicle/bicycle" = "factories",
		"/obj/structure/vehicle/bicycle/airship" = "factories",
		"/obj/structure/factory_arm" = "factories",
		"/obj/item/camera/earlymodern" = "factories",
		// nuclear_power's prototype item: must be researchable BEFORE that
		// node, or the tree deadlocks (can't craft the geiger counter the
		// node itself demands).
		"/obj/item/weapon/geiger_counter" = "electricity",
		"/obj/item/weapon/can" = "factories",
		"/obj/item/weapon/can/large" = "factories",
		"/obj/item/weapon/can/small" = "factories",
		"/obj/item/weapon/reagent_containers/food/drinks/britmug" = "factories",
		"/obj/item/weapon/reagent_containers/food/drinks/sillycup" = "factories",
		"/obj/item/weapon/reagent_containers/glass/barrel/jerrycan" = "factories",
		"/obj/item/weapon/reagent_containers/glass/barrel/modern" = "factories",
		"/obj/structure/reagent_dispensers/largebarrel/factory_station" = "factories",
		"/obj/structure/fluid_pipe" = "factories",
		"/obj/structure/fluid_pipe/valve" = "factories",
		"/obj/structure/fluid_pump" = "factories",
		"/obj/structure/fluid_tank" = "factories",
		"/obj/structure/fluid_tank/water_tower" = "factories",
		"/obj/structure/fluid_vessel" = "factories",
		"/obj/structure/fluid_intake" = "factories",
		"/obj/structure/water_tap" = "factories",
		"/obj/structure/shower/piped" = "factories",
		"/obj/machinery/washing_machine/piped" = "factories",
		"/obj/item/weapon/reagent_containers/glass/small_pot/hangou" = "factories",
		"/obj/item/weapon/storage/ww2" = "factories",
		"/obj/item/weapon/storage/food_carrier/paper_bag" = "factories",
		"/obj/item/weapon/storage/food_carrier/lunch_pail" = "factories",
		"/obj/structure/closet" = "factories",
		"/obj/item/stack/pipe_lengths/steel" = "factories",
		"/obj/structure/closet/crate" = "factories",
		"/obj/structure/closet/crate/bin" = "factories",
		"/obj/structure/radio" = "electricity",
        "/obj/structure/telecom" = "electricity",
        "/obj/structure/telecom/station" = "electricity",
        "/obj/structure/telecom/relay" = "electricity",
        "/obj/structure/telecom/antenna" = "electricity",
        "/obj/structure/telecom/tv" = "automation",
        "/obj/item/tv_camera" = "automation",
        "/obj/item/tv_camera/street" = "automation",
        "/obj/item/tv_camera/helmet" = "automation",
        "/obj/structure/telecom/station/tv" = "automation",
        "/obj/structure/telecom/terminal" = "assembly_line",
        "/obj/structure/telecom/terminal/data_lan" = "electronic_computing",
        "/obj/item/weapon/telephone/landline" = "utilities",
		"/obj/structure/radio/transmitter" = "electricity",
		// --- field_artillery (7) ---
		"/obj/item/stack/ammopart/casing/artillery" = "field_artillery",
		"/obj/item/stack/ammopart/casing/tank" = "field_artillery",
		"/obj/item/weapon/siegeladder/metal" = "field_artillery",
		"/obj/structure/barricade/antitank" = "field_artillery",
		"/obj/structure/cannon/modern" = "field_artillery",
		"/obj/structure/train_car_kit/railgun" = "field_artillery",
		"/obj/structure/train_car_kit/loco_armored" = "field_artillery",
		"/obj/structure/trains/locomotive/coal/armored" = "field_artillery",
		// --- field_defenses (14) ---
		"/obj/item/weapon/beartrap" = "iron_tools",
		"/obj/item/weapon/pit_cover" = "field_defenses",
		"/obj/item/weapon/dummy_armor" = "field_defenses",
		"/obj/item/weapon/material/shovel/trench" = "field_defenses",
		"/obj/item/weapon/punji_sticks" = "field_defenses",
		"/obj/structure/barricade" = "field_defenses",
		"/obj/structure/barricade/horizontal" = "field_defenses",
		"/obj/structure/barricade/jap" = "field_defenses",
		"/obj/structure/barricade/vertical" = "field_defenses",
		"/obj/structure/barricade/wood_pole" = "field_defenses",
		"/obj/structure/grille/logfence" = "field_defenses",
		"/obj/structure/practice_dummy" = "field_defenses",
		"/obj/structure/practice_dummy/target" = "field_defenses",
		"/obj/structure/window/barrier/rock" = "field_defenses",
		"/obj/structure/window/barrier/sandstone" = "field_defenses",
		// --- field_surgery (20) ---
		"/obj/item/dental_bridge" = "field_surgery",
		"/obj/item/weapon/prosthesis/arm_wood" = "field_surgery",
		"/obj/item/weapon/prosthesis/hook" = "field_surgery",
		"/obj/item/weapon/surgery/dental_forceps" = "field_surgery",
		"/obj/item/weapon/surgery/dental_forceps/bronze" = "field_surgery",
		"/obj/item/weapon/reagent_containers/syringe" = "anesthetic_surgery",
		"/obj/item/weapon/storage/firstaid/surgery_empty" = "field_surgery",
		"/obj/item/weapon/storage/organ_box" = "field_surgery",
		"/obj/item/weapon/surgery/bone_saw" = "field_surgery",
		"/obj/item/weapon/surgery/bone_saw/bronze" = "field_surgery",
		"/obj/item/weapon/surgery/bonesetter" = "field_surgery",
		"/obj/item/weapon/surgery/bonesetter/bronze" = "field_surgery",
		"/obj/item/weapon/surgery/cautery" = "field_surgery",
		"/obj/item/weapon/surgery/cautery/bronze" = "field_surgery",
		"/obj/item/weapon/surgery/hemostat" = "field_surgery",
		"/obj/item/weapon/surgery/hemostat/bronze" = "field_surgery",
		"/obj/item/weapon/surgery/retractor" = "field_surgery",
		"/obj/item/weapon/surgery/retractor/bronze" = "field_surgery",
		"/obj/item/weapon/surgery/scalpel" = "field_surgery",
		"/obj/item/weapon/surgery/scalpel/bronze" = "field_surgery",
		// --- fine_arts (35) --- (dice open with Basic Furniture and playing cards with Papermaking)
		"/obj/item/game_board/chess" = "fine_arts",
		"/obj/item/canvas/gallery" = "fine_arts",
		"/obj/item/canvas/gallery/wide" = "fine_arts",
		"/obj/item/pigment/oil_paints" = "fine_arts",
		"/obj/item/clothing/mask/smokable/cigarette" = "fine_arts",
		"/obj/item/clothing/mask/smokable/cigarette/cigar" = "fine_arts",
		"/obj/item/clothing/mask/smokable/cigarette/cigar/havana" = "fine_arts",
		"/obj/item/clothing/mask/smokable/cigarette/joint" = "fine_arts",
		"/obj/item/clothing/mask/smokable/pipe" = "fine_arts",
		"/obj/item/trombone" = "fine_arts",
		"/obj/item/violin" = "fine_arts",
		"/obj/item/weapon/deck/cards" = "papermaking",
		"/obj/item/weapon/dice" = "basic_furniture",
		"/obj/item/weapon/dice/d00" = "basic_furniture",
		"/obj/item/weapon/dice/d10" = "basic_furniture",
		"/obj/item/weapon/dice/d12" = "basic_furniture",
		"/obj/item/weapon/dice/d2" = "basic_furniture",
		"/obj/item/weapon/dice/d20" = "basic_furniture",
		"/obj/item/weapon/dice/d4" = "basic_furniture",
		"/obj/item/weapon/dice/d8" = "basic_furniture",
		"/obj/item/weapon/matchbox" = "fine_arts",
		"/obj/item/weapon/material/ashtray" = "fine_arts",
		"/obj/item/weapon/material/ashtray/bronze" = "fine_arts",
		"/obj/item/weapon/material/ashtray/glass" = "fine_arts",
		"/obj/item/weapon/material/ashtray/marble" = "fine_arts",
		"/obj/item/weapon/material/ashtray/stone" = "fine_arts",
		"/obj/item/weapon/storage/fancy/cigar" = "fine_arts",
		"/obj/item/weapon/storage/fancy/cigarettes" = "fine_arts",
		"/obj/structure/piano" = "fine_arts",
		"/obj/structure/sign/painting1" = "fine_arts",
		"/obj/structure/sign/painting10" = "fine_arts",
		"/obj/structure/sign/painting11" = "fine_arts",
		"/obj/structure/sign/painting12" = "fine_arts",
		"/obj/structure/sign/painting13" = "fine_arts",
		"/obj/structure/sign/painting2" = "fine_arts",
		"/obj/structure/sign/painting3" = "fine_arts",
		"/obj/structure/sign/painting4" = "fine_arts",
		"/obj/structure/sign/painting5" = "fine_arts",
		"/obj/structure/sign/painting6" = "fine_arts",
		"/obj/structure/sign/painting7" = "fine_arts",
		"/obj/structure/sign/painting8" = "fine_arts",
		"/obj/structure/sign/painting9" = "fine_arts",
		"/obj/structure/table/wood/poker" = "fine_arts",
		// --- fine_furniture (27) ---
		"/obj/covers/carpet/blackcarpet" = "fine_furniture",
		"/obj/covers/carpet/bluecarpet" = "fine_furniture",
		"/obj/covers/carpet/greencarpet" = "fine_furniture",
		"/obj/covers/carpet/orangecarpet" = "fine_furniture",
		"/obj/covers/carpet/pinkcarpet" = "fine_furniture",
		"/obj/covers/carpet/purplecarpet" = "fine_furniture",
		"/obj/covers/carpet/redcarpet" = "fine_furniture",
		"/obj/covers/carpet/tealcarpet" = "fine_furniture",
		"/obj/covers/carpet/whitecarpet" = "fine_furniture",
		"/obj/structure/TV/grandfather" = "fine_furniture",
		"/obj/structure/bed/chair/wood/red" = "fine_furniture",
		"/obj/structure/bed/chair/wood/wings" = "fine_furniture",
		"/obj/structure/bed/psych" = "fine_furniture",
		"/obj/structure/bed/sofa" = "fine_furniture",
		"/obj/structure/bed/sofa/left" = "fine_furniture",
		"/obj/structure/bed/sofa/right" = "fine_furniture",
		"/obj/structure/bookcase" = "fine_furniture",
		"/obj/structure/closet/cabinet" = "fine_furniture",
		"/obj/structure/closet/cabinet/ceiling" = "fine_furniture",
		"/obj/structure/filingcabinet/chestdrawer" = "fine_furniture",
		"/obj/structure/filingcabinet/chestdrawer/wood" = "fine_furniture",
		"/obj/structure/oven" = "fine_furniture",
		"/obj/structure/oven/woodstove" = "fine_furniture",
		"/obj/structure/sign/clock" = "fine_furniture",
		"/obj/structure/table/fancy" = "fine_furniture",
		"/obj/structure/table/modern/table" = "fine_furniture",
		"/obj/structure/table/rack/coatrack" = "fine_furniture",
		"/obj/structure/table/rack/shelf" = "fine_furniture",
		"/obj/structure/table/rack/shelf/wooden" = "fine_furniture",
		// --- fine_garments (55) ---
		"/obj/item/clothing/accessory/storage/coinpouch/gator_wallet" = "fine_garments",
		"/obj/item/clothing/accessory/storage/coinpouch/lizard_wallet" = "fine_garments",
		"/obj/item/clothing/gloves/oven" = "fine_garments",
		"/obj/item/clothing/shoes/blackboots" = "fine_garments",
		"/obj/item/clothing/shoes/gator_ankleboots" = "fine_garments",
		"/obj/item/clothing/shoes/leatherboots" = "fine_garments",
		"/obj/item/clothing/shoes/lizard_ankleboots" = "fine_garments",
		"/obj/item/clothing/shoes/riding1" = "fine_garments",
		"/obj/item/clothing/shoes/riding1/gator_cowboy" = "fine_garments",
		"/obj/item/clothing/shoes/riding1/lizard_cowboy" = "fine_garments",
		"/obj/item/clothing/shoes/riding2" = "fine_garments",
		"/obj/item/clothing/shoes/soldiershoes" = "fine_garments",
		"/obj/item/clothing/suit/storage/coat/fur/white/wool" = "fine_garments",
		"/obj/item/clothing/suit/storage/coat/japcoat2/brown" = "fine_garments",
		"/obj/item/clothing/suit/storage/coat/ruscoat/grey" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/blackvest" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/bluevest" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/leatherovercoat1" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/leatherovercoat2" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/olivevest" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/piratejacket1" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/piratejacket3" = "fine_garments",
		"/obj/item/clothing/suit/storage/jacket/piratejacket4" = "fine_garments",
		"/obj/item/clothing/under/blackdress" = "fine_garments",
		"/obj/item/clothing/under/blackdress/short" = "fine_garments",
		"/obj/item/clothing/under/christian_priest" = "fine_garments",
		"/obj/item/clothing/under/civ2" = "fine_garments",
		"/obj/item/clothing/under/civ3" = "fine_garments",
		"/obj/item/clothing/under/civ4" = "fine_garments",
		"/obj/item/clothing/under/civ5" = "fine_garments",
		"/obj/item/clothing/under/civ6" = "fine_garments",
		"/obj/item/clothing/under/civf1" = "fine_garments",
		"/obj/item/clothing/under/civf2" = "fine_garments",
		"/obj/item/clothing/under/civf3" = "fine_garments",
		"/obj/item/clothing/under/civfg" = "fine_garments",
		"/obj/item/clothing/under/civfr" = "fine_garments",
		"/obj/item/clothing/under/count_outfit" = "fine_garments",
		"/obj/item/clothing/under/crinoline_dress" = "fine_garments",
		"/obj/item/clothing/under/custom/tunic" = "fine_garments",
		"/obj/item/clothing/under/customdress" = "fine_garments",
		"/obj/item/clothing/under/customdress2" = "fine_garments",
		"/obj/item/clothing/under/custompontifical" = "fine_garments",
		"/obj/item/clothing/under/custompyjamas" = "fine_garments",
		"/obj/item/clothing/under/customuniform/colonial" = "fine_garments",
		"/obj/item/clothing/under/industrial1" = "fine_garments",
		"/obj/item/clothing/under/industrial2" = "fine_garments",
		"/obj/item/clothing/under/industrial3" = "fine_garments",
		"/obj/item/clothing/under/lederhosen" = "fine_garments",
		"/obj/item/clothing/under/medieval/kilt" = "fine_garments",
		"/obj/item/clothing/under/merchant_suit" = "fine_garments",
		"/obj/item/clothing/under/nun" = "fine_garments",
		"/obj/item/clothing/under/pilgrim" = "fine_garments",
		"/obj/item/weapon/storage/belt/gator_belt" = "fine_garments",
		"/obj/item/weapon/storage/belt/lizard_belt" = "fine_garments",
		"/obj/item/weapon/storage/briefcase" = "fine_garments",
		// --- fortifications (29) ---
		"/obj/item/stack/material/barbwire" = "field_artillery",
		"/obj/item/weapon/barrier/sandbag/empty" = "fortifications",
		"/obj/structure/barbwire" = "field_artillery",
		"/obj/structure/barricade/jap_h" = "fortifications",
		"/obj/structure/barricade/jap_h_l" = "fortifications",
		"/obj/structure/barricade/jap_h_r" = "fortifications",
		"/obj/structure/barricade/jap_v" = "fortifications",
		"/obj/structure/barricade/jap_v_b" = "fortifications",
		"/obj/structure/barricade/jap_v_t" = "fortifications",
		"/obj/structure/barricade/sandstone_h/crenelated" = "fortifications",
		"/obj/structure/barricade/sandstone_v/crenelated" = "fortifications",
		"/obj/structure/barricade/stone_h" = "fortifications",
		"/obj/structure/barricade/stone_h/crenelated" = "fortifications",
		"/obj/structure/barricade/stone_v" = "fortifications",
		"/obj/structure/barricade/stone_v/crenelated" = "fortifications",
		"/obj/structure/gate" = "fortifications",
		"/obj/structure/catapult/trebuchet" = "fortifications",
		"/obj/structure/castle_gate/portcullis" = "fortifications",
		"/obj/structure/castle_gate/drawbridge" = "fortifications",
		"/obj/structure/castle_winch" = "fortifications",
		"/obj/structure/murder_hole" = "fortifications",
		"/obj/structure/castle_overhang" = "fortifications",
		"/obj/structure/window/barrier/rock/parapet" = "fortifications",
		"/obj/structure/window/barrier/sandstone/parapet" = "fortifications",
		"/obj/item/castle_trapdoor_kit" = "fortifications",
		"/obj/structure/castle_trap_lever" = "fortifications",
		"/obj/structure/gate/sandstone" = "fortifications",
		"/obj/structure/gatecontrol" = "fortifications",
		"/obj/structure/gatecontrol/sandstone" = "fortifications",
		// --- furriery (11) ---
		"/obj/item/clothing/head/furcap" = "furriery",
		"/obj/item/clothing/head/furhat" = "furriery",
		"/obj/item/clothing/head/furhat/bison" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fancy_fur_coat" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/black" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/brown" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/grey" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/orc" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/pink" = "furriery",
		"/obj/item/clothing/suit/storage/coat/fur/white" = "furriery",
		// --- germ_theory (6) ---
		"/obj/structure/sewer_settling_tank" = "germ_theory",
		"/obj/structure/sewage_works/trickling_filter" = "germ_theory",
		"/obj/item/weapon/reagent_containers/food/drinks/plastic/carton" = "germ_theory",
		"/obj/structure/canner" = "germ_theory",
		"/obj/structure/converter/acid_bath" = "germ_theory",
		"/obj/structure/shower/bathtub/big/steel" = "germ_theory",
		"/obj/structure/shower/bathtub/steel" = "germ_theory",
		// --- immunization (1) ---
		"/obj/structure/workshop_machine/immunization_clinic" = "immunization",
		// --- glassworking (12) ---
		// Corrective eyewear follows the first glass (Nearsighted/Farsighted traits).
		"/obj/item/clothing/glasses/monocle" = "glassworking",
		"/obj/item/clothing/glasses/regular" = "glassworking",
		"/obj/item/hourglass" = "glassworking",
		"/obj/structure/frog_terrarium" = "glassworking",
		"/obj/item/canvas/stained_glass" = "glassworking",
		"/obj/structure/lighthouse_lantern" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/bottle/large" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/bottle/small" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/bottle/small/custom/beer" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/bottle/small/custom/fancybeer" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/beermug" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/tea/empty" = "glassworking",
		"/obj/item/weapon/reagent_containers/food/drinks/teapot" = "glassworking",
		// --- gunpowder (9) ---
		// The arquebus is the first matchlock and comes with Gunpowder; the
		// better matchlock musket and tanegashima need Gunsmithing as well.
		"/obj/item/ammo_magazine/emptypouch" = "gunpowder",
		"/obj/item/stack/ammopart/blunderbuss" = "gunpowder",
		"/obj/item/stack/ammopart/bullet" = "gunpowder",
		"/obj/item/stack/ammopart/musketball" = "gunpowder",
		"/obj/item/stack/ammopart/musketball_pistol" = "gunpowder",
		"/obj/item/weapon/grenade/dynamite" = "deep_quarrying",
		"/obj/item/weapon/grenade/charge/thunderclap" = "gunpowder",
		"/obj/item/weapon/grenade/charge/grenado" = "gunpowder",
		"/obj/item/weapon/grenade/charge/petard" = "cannon",
		"/obj/item/weapon/grenade/charge/satchel" = "field_artillery",
		"/obj/item/weapon/grenade/charge/bangalore" = "field_artillery",
		"/obj/item/weapon/grenade/charge/shaped" = "mechanized_war",
		"/obj/item/weapon/c4_wrapper" = "mechanized_war",
		"/obj/item/weapon/blasting_cap" = "deep_quarrying",
		"/obj/item/weapon/time_fuse" = "field_artillery",
		"/obj/item/weapon/blasting_machine" = "electricity",
		"/obj/item/weapon/blasting_machine/radio" = "mechanized_war",
		"/obj/structure/closet/crate/powder_magazine" = "gunpowder",
		"/obj/item/weapon/gun/projectile/ancient/arquebus" = "gunpowder",
		"/obj/item/weapon/gun/projectile/ancient/firelance" = "gunpowder",
		"/obj/item/weapon/gun/projectile/ancient/handcannon" = "gunpowder",
		// --- gunsmithing (25) ---
		"/obj/item/weapon/gun/projectile/ancient/matchlock" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/tanegashima" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/arquebus" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/arquebus/forkrest" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/caliver" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/istinggar" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/musketoon" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/tanegashima/hinawaju" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/carabine" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/handgonne" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/matchlock/huochai" = "gunsmithing",
		"/obj/item/weapon/gun/projectile/ancient/tanegashima/bajozutsu" = "gunsmithing",
		"/obj/item/weapon/gun_mount" = "gunsmithing",
		"/obj/item/blackpowder_part/stock/pistol" = "gunsmithing",
		"/obj/item/blackpowder_part/stock/musket" = "gunsmithing",
		"/obj/item/clothing/accessory/holster/hip" = "gunsmithing",
		"/obj/item/clothing/accessory/holster/hip/double" = "gunsmithing",
		"/obj/item/clothing/accessory/storage/webbing" = "gunsmithing",
		"/obj/item/weapon/attachment/bayonet" = "gunsmithing",
		"/obj/item/weapon/gun_cleaning_kit" = "gunsmithing",
		"/obj/structure/gunbench" = "gunsmithing",
		"/obj/structure/repair/gun" = "gunsmithing",
		"/obj/structure/shellrack" = "gunsmithing",
		"/obj/structure/vending/craftable/rifles" = "gunsmithing",
		"/obj/structure/vending/craftable/rifles/wood" = "gunsmithing",
		// --- haberdashery (42) ---
		"/obj/item/clothing/accessory/custom/apron" = "haberdashery",
		"/obj/item/clothing/accessory/custom/bowtie" = "haberdashery",
		"/obj/item/clothing/accessory/custom/priest_band" = "haberdashery",
		"/obj/item/clothing/accessory/custom/scarf" = "haberdashery",
		"/obj/item/clothing/accessory/custom/tie" = "haberdashery",
		"/obj/item/clothing/accessory/storage/coinpouch/wallet" = "haberdashery",
		"/obj/item/clothing/accessory/suspenders" = "haberdashery",
		"/obj/item/clothing/accessory/suspenders/dark" = "haberdashery",
		"/obj/item/clothing/head/bandit" = "haberdashery",
		"/obj/item/clothing/head/bicorne_british_soldier" = "haberdashery",
		"/obj/item/clothing/head/blue_sailorberet" = "haberdashery",
		"/obj/item/clothing/head/bowler_hat" = "haberdashery",
		"/obj/item/clothing/head/capotain" = "haberdashery",
		"/obj/item/clothing/head/capotain/pilgrim" = "haberdashery",
		"/obj/item/clothing/head/count_hat" = "haberdashery",
		"/obj/item/clothing/head/cowboyhat" = "haberdashery",
		"/obj/item/clothing/head/cowboyhat2" = "haberdashery",
		"/obj/item/clothing/head/custom/custombandana" = "haberdashery",
		"/obj/item/clothing/head/custom/customberet" = "haberdashery",
		"/obj/item/clothing/head/custom_feathered_hat" = "haberdashery",
		"/obj/item/clothing/head/feathered_hat" = "haberdashery",
		"/obj/item/clothing/head/helmet/constable" = "haberdashery",
		"/obj/item/clothing/head/helmet/leather_infantry" = "haberdashery",
		"/obj/item/clothing/head/helmet/leather_infantry/blue" = "haberdashery",
		"/obj/item/clothing/head/helmet/leather_infantry/brown" = "haberdashery",
		"/obj/item/clothing/head/helmet/leather_infantry/red" = "haberdashery",
		"/obj/item/clothing/head/helmet/napoleonic/bearskin" = "haberdashery",
		"/obj/item/clothing/head/helmet/napoleonic/bearskin/brown" = "haberdashery",
		"/obj/item/clothing/head/helmet/napoleonic/bearskin/white" = "haberdashery",
		"/obj/item/clothing/head/kerchief" = "haberdashery",
		"/obj/item/clothing/head/nun_hood" = "haberdashery",
		"/obj/item/clothing/head/nurse" = "haberdashery",
		"/obj/item/clothing/head/piratebandana1" = "haberdashery",
		"/obj/item/clothing/head/red_sailorberet" = "haberdashery",
		"/obj/item/clothing/head/roundcap" = "haberdashery",
		"/obj/item/clothing/head/sombrero" = "haberdashery",
		"/obj/item/clothing/head/tarred_hat" = "haberdashery",
		"/obj/item/clothing/head/tricorne_black" = "haberdashery",
		"/obj/item/clothing/head/vaquerohat" = "haberdashery",
		"/obj/item/clothing/head/ww2/sov_ushanka/nomads" = "haberdashery",
		"/obj/item/clothing/mask/shemagh/greykerchief" = "haberdashery",
		"/obj/item/clothing/mask/shemagh/redkerchief" = "haberdashery",
		// --- herbalism (12) ---
		"/obj/item/stack/medical/bruise_pack/bint" = "herbalism",
		"/obj/item/stack/medical/bruise_pack/bint/leather" = "herbalism",
		"/obj/item/stack/medical/splint" = "herbalism",
		"/obj/item/weapon/bedsheet/medical" = "herbalism",
		"/obj/item/weapon/prosthesis/pegleg" = "herbalism",
		"/obj/item/weapon/prosthesis/woodfoot" = "herbalism",
		"/obj/item/weapon/prosthesis/hook_wood" = "herbalism",
		"/obj/item/weapon/reagent_containers/food/snacks/leaf_salad" = "herbalism",
		"/obj/item/weapon/reagent_containers/glass/mortar" = "herbalism",
		"/obj/item/weapon/reagent_containers/glass/mortar/coffee_mill" = "basic_tools",
		"/obj/item/weapon/reagent_containers/pill/hashish" = "herbalism",
		"/obj/item/weapon/reagent_containers/pill/opium" = "herbalism",
		"/obj/structure/drying_rack" = "herbalism",
		// --- hygiene (15) ---
		"/obj/item/weapon/tooth_cleaner/chewing_stick" = "hygiene",
		"/obj/structure/aqueduct_bath" = "hygiene",
		"/obj/item/weapon/material/kitchen/utensil/knife/razorblade" = "hygiene",
		"/obj/structure/shower/bathtub/bronze" = "hygiene",
		"/obj/structure/shower/bathtub/copper" = "hygiene",
		"/obj/structure/shower/bathtub/stone" = "hygiene",
		"/obj/structure/shower/bathtub/wooden" = "hygiene",
		"/obj/structure/sink/well" = "hygiene",
		"/obj/structure/sink/well/marble" = "hygiene",
		"/obj/structure/sink/well/sandstone" = "hygiene",
		"/obj/structure/toilet/outhouse" = "hygiene",
		"/obj/structure/toilet/outhouse/female" = "hygiene",
		"/obj/structure/toilet/outhouse/male" = "hygiene",
		"/obj/item/weapon/clay/washbasin" = "hygiene",
		"/obj/structure/washbasin/washstand" = "hygiene",
		// --- imperial_architecture (48) ---
		"/obj/structure/flood_wall" = "imperial_architecture",
		"/obj/structure/workshop_machine/shear_legs/crane" = "imperial_architecture",
		"/obj/structure/lift_platform" = "imperial_architecture",
		"/obj/structure/lift_call" = "imperial_architecture",
		// air ducts, vent grilles and air units (hvac_ducts.dm)
		"/obj/item/hvac_duct_section" = "steam_power",
		"/obj/item/hvac_duct_section/riser" = "steam_power",
		"/obj/item/hvac_duct_section/crawlway" = "steam_power",
		"/obj/item/hvac_duct_section/crawlway/riser" = "steam_power",
		"/obj/structure/hvac_vent" = "steam_power",
		"/obj/structure/hvac_unit/furnace" = "steam_power",
		"/obj/structure/hvac_unit/air_handler" = "automation",
		// electric room heating and air conditioning (room_climate.dm)
		"/obj/structure/room_climate/electric_heater" = "electricity",
		"/obj/structure/room_climate/oil_radiator" = "electricity",
		"/obj/structure/room_thermostat" = "electricity",
		"/obj/structure/room_climate/storage_heater" = "automation",
		"/obj/structure/room_climate/window_ac" = "automation",
		"/obj/structure/room_climate/split_indoor" = "power_electronics",
		"/obj/structure/split_outdoor_unit" = "power_electronics",
		// chutes and dumbwaiters between storeys (storey_chutes.dm)
		"/obj/structure/closet/crate/dumbwaiter" = "imperial_architecture",
		"/obj/structure/chute_inlet" = "sanitation",
		"/obj/structure/chute_inlet/laundry" = "sanitation",
		"/obj/structure/chute_inlet/iron" = "iron_smithing",
		"/obj/structure/closet/crate/chute_bin" = "sanitation",
		"/obj/structure/closet/crate/chute_bin/iron" = "iron_smithing",
		"/obj/structure/closet/crate/chute_bin/laundry" = "sanitation",
		// fire escapes down the outside of houses with storeys (storey_fire_escape.dm)
		"/obj/structure/loft/built/fire_escape" = "factories",
		"/obj/structure/loft_stairs/built/fire_escape" = "factories",
		"/obj/structure/loft_stairs/built/fire_escape/drop_ladder" = "factories",
		"/obj/structure/workshop_machine/pile_driver" = "imperial_architecture",
		"/obj/structure/sewer_piece/drain/brick" = "imperial_architecture",
		"/obj/item/weapon/bridge_span/timber" = "imperial_architecture",
		"/obj/covers/decorative_marbletile" = "imperial_architecture",
		"/obj/covers/decorative_marbletile/black" = "imperial_architecture",
		"/obj/covers/decorative_marbletile/pink" = "imperial_architecture",
		"/obj/covers/marble_checkerboard" = "imperial_architecture",
		"/obj/covers/marble_checkerboard/pink" = "imperial_architecture",
		"/obj/covers/marble_checkerboard/reverse" = "imperial_architecture",
		"/obj/covers/marble_grid" = "imperial_architecture",
		"/obj/covers/marble_wall" = "imperial_architecture",
		"/obj/covers/marble_wall/classic" = "imperial_architecture",
		"/obj/covers/marble_wall/grecian" = "imperial_architecture",
		"/obj/covers/marble_wall/grecian/archway" = "imperial_architecture",
		"/obj/covers/marble_wall/grecian/archway/modern" = "imperial_architecture",
		"/obj/covers/marblefloor" = "imperial_architecture",
		"/obj/covers/marbletile" = "imperial_architecture",
		"/obj/covers/marbletile/black" = "imperial_architecture",
		"/obj/covers/marbletile/pink" = "imperial_architecture",
		"/obj/covers/ornatemarblefloor" = "imperial_architecture",
		"/obj/covers/ornatemarblefloor/black" = "imperial_architecture",
		"/obj/covers/raw_marblefloor" = "imperial_architecture",
		"/obj/covers/raw_marblefloor/black" = "imperial_architecture",
		"/obj/covers/raw_marblefloor/pink" = "imperial_architecture",
		"/obj/item/weapon/roofbuilder/glass" = "imperial_architecture",
		"/obj/structure/mine_support/stone/aztec/marble" = "imperial_architecture",
		"/obj/structure/mine_support/stone/aztec/obsidian" = "imperial_architecture",
		"/obj/structure/mine_support/stone/ionic" = "imperial_architecture",
		"/obj/structure/building_brace/flying" = "imperial_architecture",
		"/obj/structure/mine_support/stone/ionic/obsidian" = "imperial_architecture",
		"/obj/structure/mine_support/stone/ionic/rock" = "imperial_architecture",
		"/obj/structure/mine_support/stone/ionic/sandstone" = "imperial_architecture",
		"/obj/structure/mine_support/stone/marble" = "imperial_architecture",
		"/obj/structure/mine_support/stone/obsidian" = "imperial_architecture",
		"/obj/covers/obsidian_tile" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/obsidian" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/rock" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/sandstone" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/thick" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/thick/obsidian" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/thick/rock" = "imperial_architecture",
		"/obj/structure/mine_support/stone/solomonic/thick/sandstone" = "imperial_architecture",
		"/obj/structure/sign/custom/golden" = "imperial_architecture",
		"/obj/structure/sign/custom/metallic" = "imperial_architecture",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/marble" = "imperial_architecture",
		"/obj/structure/window_frame/marble" = "imperial_architecture",
		"/obj/structure/window_frame/marblefull" = "imperial_architecture",
		// --- iron_smithing (12) ---
		"/obj/item/weapon/material/thrown/chakram" = "iron_smithing",
		"/obj/item/weapon/grapnel" = "iron_smithing",
		"/obj/item/weapon/branding_iron" = "iron_smithing",
		"/obj/structure/lighthouse_beacon" = "iron_smithing",
		"/obj/structure/bollard/iron" = "iron_smithing",
		"/obj/covers/iron_plate" = "iron_smithing",
		"/obj/covers/iron_grating" = "iron_smithing",
		"/obj/item/horseshoes" = "iron_smithing",
		"/obj/item/weapon/reagent_containers/food/drinks/gunpowder" = "iron_smithing",
		"/obj/structure/anvil" = "iron_smithing",
		"/obj/structure/quench_tub" = "iron_smithing",
		"/obj/structure/furnace" = "iron_smithing",
		"/obj/structure/furnace/blast_furnace" = "blast_furnaces",
		"/obj/structure/anvil/cast" = "blast_furnaces",
		"/obj/item/weapon/casting_pattern/anvil" = "blast_furnaces",
		"/obj/item/weapon/casting_pattern/machine_frame" = "blast_furnaces",
		"/obj/item/machine_frame" = "iron_smithing",
		"/obj/structure/steel_works/coke_bank" = "blast_furnaces",
		"/obj/structure/steel_works/finery" = "blast_furnaces",
		"/obj/structure/steel_works/cementation" = "blast_furnaces",
		"/obj/structure/steel_works/puddling" = "blast_furnaces",
		"/obj/structure/steel_works/bessemer" = "steelmaking",
		"/obj/structure/railing/built/steel_pipe" = "steelmaking",
		"/obj/structure/railing/built/steel_pipe/gate" = "steelmaking",
		"/obj/structure/railing/built/gunwale/bulwark" = "steelmaking",
		"/obj/structure/loft/below_deck/hold" = "steelmaking",
		"/obj/structure/railing/built/gunwale/bulwark/gangway" = "steelmaking",
		"/obj/structure/railing/built/gunwale/bulwark/gun_port" = "steelmaking",
		"/obj/structure/lifeboat_davit" = "steelmaking",
		"/obj/structure/steel_works/open_hearth" = "open_hearth",
		"/obj/structure/steel_works/arc_furnace" = "alloys",
		"/obj/structure/carburizing_pot" = "iron_smithing",
		"/obj/item/weapon/clay/crucible" = "crucible_steel",
		"/obj/structure/tatara" = "tatara_smelting",
		"/obj/structure/workshop_machine/mercury_retort" = "amalgamation",
		"/obj/item/weapon/reagent_containers/glass/mercury_flask" = "ore_dressing",
		"/obj/structure/placer_washer/sluice" = "bronze_working",
		"/obj/structure/placer_washer/rocker" = "ore_dressing",
		"/obj/structure/placer_washer/buddle" = "ore_dressing",
		"/obj/structure/drill/stamp_mill/water" = "ore_dressing",
		"/obj/structure/workshop_machine/amalgam_press" = "amalgamation",
		"/obj/structure/patio_heap" = "amalgamation",
		"/obj/structure/drill/stamp_mill/water/mill/trommel" = "industrial_milling",
		"/obj/structure/drill/stamp_mill/water/mill/drum" = "industrial_milling",
		"/obj/structure/mercury_separator" = "industrial_milling",
		"/obj/structure/drill/stamp_mill/water/mill/table" = "industrial_milling",
		"/obj/item/amalgamation_plates" = "industrial_milling",
		"/obj/structure/hydraulic_monitor" = "industrial_milling",
		"/obj/structure/placer_washer/cyanide_vat" = "industrial_milling",
		"/obj/structure/kanna_channel" = "tatara_smelting",
		"/obj/structure/heatsource" = "iron_smithing",
		"/obj/item/clothing/shoes/weather/hobnail_boots" = "iron_smithing",
		// --- iron_tools (7) ---
		"/obj/item/weapon/mousetrap" = "iron_tools",
		"/obj/item/weapon/turnspit" = "iron_tools",
		"/obj/structure/well_fitting/pump" = "iron_tools",
		"/obj/item/weapon/fire_hook" = "iron_tools",
		"/obj/item/weapon/flame/lighter/striker" = "iron_tools",
		"/obj/item/clothing/accessory/storage/sheath/fitting" = "iron_tools",
		"/obj/item/clothing/accessory/storage/sheath/fitting/sleeve" = "iron_tools",
		"/obj/item/clothing/accessory/storage/belt_pouch/fire_pouch/strike_a_light" = "iron_tools",
		"/obj/item/clothing/accessory/storage/chatelaine" = "iron_tools",
		"/obj/item/flashlight/lantern" = "iron_tools",
		"/obj/item/weapon/hammer/modern" = "iron_tools",
		"/obj/item/weapon/material/fancycane" = "iron_tools",
		"/obj/item/weapon/wirecutters" = "iron_tools",
		// --- martial_disciplines (3) ---
		"/obj/structure/striking_post" = "martial_disciplines",
		"/obj/structure/striking_post/gravel_pail" = "martial_disciplines",
		"/obj/structure/martial_gear/heavy_bag" = "martial_disciplines",
		// --- school_grappling (1) ---
		"/obj/structure/martial_gear/wrestling_mat" = "school_grappling",
		// --- school_wing_chun (1) ---
		"/obj/structure/martial_gear/wooden_dummy" = "school_wing_chun",
		// --- law_order (15) ---
		"/obj/covers/jail/steeljail" = "law_order",
		"/obj/covers/jail/woodjail" = "law_order",
		"/obj/item/garrote" = "law_order",
		"/obj/item/weapon/handcuffs" = "law_order",
		"/obj/item/weapon/material/kitchen/utensil/knife/shank" = "law_order",
		"/obj/item/weapon/material/kitchen/utensil/knife/shank/glass" = "law_order",
		"/obj/item/weapon/material/kitchen/utensil/knife/shank/iron" = "law_order",
		"/obj/item/weapon/melee/classic_baton" = "law_order",
		"/obj/item/weapon/whistle" = "law_order",
		"/obj/item/weapon/megaphone" = "electricity",
		"/obj/item/weapon/tripwire_kit" = "basic_tools",
		"/obj/structure/mechanism/lever" = "basic_tools",
		"/obj/structure/mechanism/pull_cord" = "basic_tools",
		"/obj/structure/vehicle_lever_board" = "basic_tools",
		"/obj/structure/spring_gun" = "basic_tools",
		"/obj/structure/vehicle_lever_board/cam_drum" = "optics_instruments",
		"/obj/structure/vehicle_lever_board/relay_panel" = "electricity",
		"/obj/item/mechanism_kit/pressure_plate" = "field_defenses",
		"/obj/structure/rock_drop" = "field_defenses",
		"/obj/structure/mechanism_pulley" = "resource_processing",
		"/obj/item/flashlight/flare/glowstick" = "synthetics",
		"/obj/item/flashlight/flare/glowstick/blue" = "synthetics",
		"/obj/item/flashlight/flare/glowstick/red" = "synthetics",
		"/obj/item/flashlight/flare/glowstick/yellow" = "synthetics",
		"/obj/structure/display_case" = "glassworking",
		"/obj/covers/glass_block" = "glassworking",
		"/obj/structure/workshop_machine/glass_bench" = "glassworking",
		"/obj/item/weapon/attachment/under/bipod" = "gunsmithing",
		"/obj/item/weapon/storage/lockbox" = "pottery_storage",
		"/obj/item/weapon/attachment/under/weapon_light" = "digital_computing",
		"/obj/item/weapon/gun_sling" = "gunsmithing",
		// Coloured marker smoke and flak cars are WW2 (era 6); armoured
		// trains go back to the Boer War and WW1 (era 5).
		"/obj/item/weapon/grenade/smokebomb/marker/red" = "selfloading_firearms",
		"/obj/structure/train_car_kit/armored" = "cartridge_ammo",
		"/obj/structure/train_car_kit/flak" = "selfloading_firearms",
		"/obj/item/weapon/grenade/smokebomb/marker/green" = "selfloading_firearms",
		"/obj/item/weapon/grenade/smokebomb/marker/yellow" = "selfloading_firearms",
		"/obj/item/weapon/grenade/smokebomb/marker/purple" = "selfloading_firearms",
		"/obj/item/weapon/motion_detector" = "digital_computing",
		"/obj/item/alarm_device/motion" = "digital_computing",
		"/obj/item/weapon/mine_detector" = "mechanized_war",
		"/obj/item/weapon/attachment/scope/adjustable/binoculars/binoculars/rangefinder" = "digital_computing",
		"/obj/item/clothing/glasses/nvg" = "electronic_computing",
		"/obj/item/weapon/breaching_charge" = "automatic_weapons",
		"/obj/item/helmet_camera" = "digital_computing",
		"/obj/item/overwatch_laptop" = "digital_computing",
		"/obj/item/clothing/suit/storage/ghillie" = "rifling",
		"/obj/item/clothing/suit/storage/ghillie/winter" = "rifling",
		"/obj/item/clothing/head/ghillie" = "rifling",
		"/obj/structure/cross" = "law_order",
		"/obj/structure/cross/tau" = "law_order",
		"/obj/structure/gallows" = "law_order",
		"/obj/structure/pillory" = "law_order",
		"/obj/structure/simple_door/key_door/custom/jail/steeljail" = "law_order",
		"/obj/structure/simple_door/key_door/custom/jail/woodjail" = "law_order",
		// --- machined_tools (10) ---
		"/obj/structure/workshop_machine/fitting/drill_press" = "machined_tools",
		"/obj/structure/workshop_machine/transmission/line_shaft/iron" = "machined_tools",
		"/obj/structure/workshop_machine/transmission/rope_drive" = "machined_tools",
		"/obj/structure/workshop_machine/mover/belt_pulley" = "machined_tools",
		"/obj/structure/factory_arm/geared" = "machined_tools",
		"/obj/structure/workshop_machine/transmission/line_shaft/iron/gauge" = "machined_tools",
		"/obj/structure/workshop_machine/transmission/line_shaft/steel" = "factories",
		"/obj/item/weapon/enginemaker" = "machined_tools",
		"/obj/item/weapon/fishing/modern" = "machined_tools",
		"/obj/item/weapon/reagent_containers/glass/fire_extinguisher/empty" = "machined_tools",
		"/obj/structure/fire_pump/reel" = "machined_tools",
		"/obj/item/weapon/weldingtool" = "machined_tools",
		// --- mail_plate (7) ---
		"/obj/item/clothing/head/helmet/jingasa" = "mail_plate",
		"/obj/item/clothing/head/helmet/kasa" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/emirate" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/nomads/arab" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/nomads/arab2" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/nomads/arab3" = "mail_plate",
		"/obj/item/clothing/head/helmet/medieval/nomads/arab4" = "mail_plate",
		// --- manufactured_furniture (7) ---
		"/obj/item/weapon/radio" = "electricity",
		"/obj/structure/bed/chair/office/dark" = "manufactured_furniture",
		"/obj/structure/bed/chair/office/light" = "manufactured_furniture",
		"/obj/structure/bed/chair/steel" = "manufactured_furniture",
		"/obj/structure/oven/grill" = "manufactured_furniture",
		"/obj/structure/table/modern/retable" = "manufactured_furniture",
		"/obj/structure/wallclock" = "manufactured_furniture",
		"/obj/structure/mannequin" = "manufactured_furniture",
		// --- mechanized_war (5) ---
		"/obj/structure/bed/chair/commander" = "mechanized_war",
		"/obj/structure/bed/chair/gunner" = "mechanized_war",
		"/obj/structure/bed/chair/loader" = "mechanized_war",
		"/obj/structure/cannon/modern/tank" = "mechanized_war",
		"/obj/structure/turret/built" = "mechanized_war",
		"/obj/structure/turret/built/gun_mount" = "automobiles",
		"/obj/structure/turret/built/gun_mount/rear" = "automobiles",
		"/obj/item/vehicle_body_part/armour_plate" = "mechanized_war",
		"/obj/item/aircraft_blades" = "powered_flight",
		"/obj/item/aircraft_blades/rotor" = "rotorcraft",
		"/obj/structure/vehicleparts/movement/tracks" = "mechanized_war",
		// --- missiles (2) ---
		// WW2 rocket launchers (bazooka, Panzerschreck, PIAT) share the parts.
		"/obj/item/stack/ammopart/casing/booster" = "mechanized_war",
		"/obj/item/stack/ammopart/warhead" = "mechanized_war",
		// --- modern_armor (7) ---
		"/obj/item/clothing/accessory/armor/nomads/civiliankevlar" = "composite_armour",
		"/obj/item/clothing/head/nbc" = "modern_armor",
		"/obj/item/clothing/head/nbc/olive" = "modern_armor",
		"/obj/item/clothing/mask/gas/modern" = "modern_armor",
		"/obj/item/clothing/mask/gas/modern2" = "modern_armor",
		"/obj/item/clothing/suit/nbc" = "modern_armor",
		"/obj/item/clothing/suit/nbc/olive" = "modern_armor",
		// --- modern_construction (11) ---
		"/obj/structure/flood_wall/barrier" = "modern_construction",
		"/obj/structure/workshop_machine/shear_legs/crane/steam/tower" = "modern_construction",
		"/obj/structure/railing/built/glass" = "modern_construction",
		"/obj/structure/railing/built/glass/gate" = "modern_construction",
		"/obj/covers/sidewalk" = "modern_construction",
		"/obj/item/clothing/head/helmet/modern/hardhat" = "modern_construction",
		"/obj/item/clothing/head/helmet/modern/hardhat/orange" = "modern_construction",
		"/obj/item/clothing/head/helmet/modern/hardhat/yellow" = "modern_construction",
		"/obj/item/weapon/trafficcone" = "modern_construction",
		"/obj/structure/sign/traffic/crossing" = "modern_construction",
		"/obj/structure/sign/traffic/noentry" = "modern_construction",
		"/obj/structure/sign/traffic/stop" = "modern_construction",
		"/obj/structure/sign/traffic/yeld" = "modern_construction",
		"/obj/structure/window/barrier/jersey" = "modern_construction",
		// --- field_medicine (2) ---
		"/obj/item/weapon/reagent_containers/blood/empty" = "field_medicine",
		"/obj/item/roller" = "field_medicine",
		// --- modern_medicine (2) ---
		"/obj/item/dentures/acrylic" = "modern_medicine",
		"/obj/item/weapon/surgery/endodontic_files" = "modern_medicine",
		"/obj/item/weapon/clay/porcelain_crown" = "modern_medicine",
		"/obj/item/dental_braces" = "modern_medicine",
		"/obj/item/weapon/toothpaste" = "modern_medicine",
		"/obj/item/weapon/prosthesis/arm_jointed" = "modern_medicine",
		"/obj/item/organ/pacemaker" = "modern_medicine",
		// --- monuments (17) ---
		"/obj/item/weapon/material/bust" = "monuments",
		"/obj/item/weapon/material/hippocratic" = "monuments",
		"/obj/item/weapon/material/marx" = "monuments",
		"/obj/structure/religious/angel" = "monuments",
		"/obj/structure/religious/gargoyle" = "monuments",
		"/obj/structure/religious/monument/crucero" = "monuments",
		"/obj/structure/religious/monument/cultist/cthulu" = "monuments",
		"/obj/structure/religious/monument/cultist/moloch" = "monuments",
		"/obj/structure/religious/monument/cultist/outsider" = "monuments",
		"/obj/structure/religious/monument/cultist/sauron" = "monuments",
		"/obj/structure/religious/monument/karl_marx" = "monuments",
		"/obj/structure/religious/monument/monk/quangshi" = "monuments",
		"/obj/structure/religious/monument/obelisk" = "monuments",
		"/obj/structure/religious/monument/pillar_monument" = "monuments",
		"/obj/structure/religious/monument/priesthood/saint" = "monuments",
		"/obj/structure/religious/monument/venus" = "monuments",
		"/obj/structure/religious/statue" = "monuments",
		// --- nuclear_power (1) ---
		// geiger counter deliberately NOT here: it's this node's prototype
		// item, so it must be craftable earlier (it's under factories, era4).
		"/obj/structure/sign/radiation" = "nuclear_power",
		// --- optics_instruments (21) ---
		"/obj/structure/tower_clock" = "optics_instruments",
		"/obj/structure/clock_face" = "optics_instruments",
		"/obj/structure/lighthouse_beacon/reflector" = "optics_instruments",
		"/obj/item/gem_tester" = "optics_instruments",
		"/obj/item/gem_tester/scale" = "optics_instruments",
		"/obj/item/clothing/accessory/storage/lanyard/fob_chain" = "optics_instruments",
		"/obj/item/camera/early" = "factories",
		"/obj/item/camera_film" = "factories",
		"/obj/item/clothing/glasses/gglasses" = "optics_instruments",
		"/obj/item/clothing/glasses/sunglasses" = "optics_instruments",
		"/obj/item/clothing/glasses/sunglasses/large" = "optics_instruments",
		"/obj/item/clothing/gloves/watch/goldwatch" = "optics_instruments",
		"/obj/item/clothing/gloves/watch/specialwatch" = "optics_instruments",
		"/obj/item/clothing/gloves/watch/watch" = "optics_instruments",
		"/obj/item/alarm_device" = "optics_instruments",
		"/obj/item/weapon/attachment/scope/adjustable/binoculars" = "optics_instruments",
		"/obj/item/weapon/barometer/empty" = "optics_instruments",
		"/obj/item/weapon/thermometer/empty" = "optics_instruments",
		"/obj/item/weapon/hygrometer" = "optics_instruments",
		"/obj/item/weapon/compass" = "optics_instruments",
		"/obj/item/weapon/globe" = "optics_instruments",
		"/obj/item/weapon/watch/pocket" = "optics_instruments",
		// --- padded_armor (34) ---
		"/obj/item/clothing/head/helmet/aged_eisenbruck" = "padded_armor",
		"/obj/item/clothing/head/helmet/bone" = "padded_armor",
		"/obj/item/clothing/head/helmet/brown_eisenbruck" = "padded_armor",
		"/obj/item/clothing/head/helmet/chitin" = "padded_armor",
		"/obj/item/clothing/head/helmet/grey_eisenbruck" = "padded_armor",
		"/obj/item/clothing/head/helmet/hatchigane" = "padded_armor",
		"/obj/item/clothing/head/helmet/khepresh" = "padded_armor",
		"/obj/item/clothing/head/helmet/leather" = "padded_armor",
		"/obj/item/clothing/head/helmet/leather_skullcap" = "padded_armor",
		"/obj/item/clothing/head/helmet/samurai/guard" = "padded_armor",
		"/obj/item/clothing/head/helmet/samurai/guard/black" = "padded_armor",
		"/obj/item/clothing/head/helmet/samurai/guard/blue" = "padded_armor",
		"/obj/item/clothing/head/helmet/samurai/guard/red" = "padded_armor",
		"/obj/item/clothing/suit/armor/ancient/aztec_harness" = "padded_armor",
		"/obj/item/clothing/suit/armor/ancient/gator_scale_armor" = "padded_armor",
		"/obj/item/clothing/suit/armor/ancient/linen" = "padded_armor",
		"/obj/item/clothing/accessory/armor/padded_jack" = "padded_armor",
		"/obj/item/clothing/suit/armor/chitin" = "padded_armor",
		"/obj/item/clothing/suit/armor/medieval/leather" = "padded_armor",
		"/obj/item/clothing/suit/armor/medieval/steppe_leather" = "padded_armor",
		"/obj/item/clothing/suit/armor/samurai" = "padded_armor",
		"/obj/item/clothing/suit/armor/samurai/black" = "padded_armor",
		"/obj/item/clothing/suit/armor/samurai/blue" = "padded_armor",
		"/obj/item/clothing/suit/armor/samurai/red" = "padded_armor",
		"/obj/item/armor_part/lames/leather" = "padded_armor",
		"/obj/item/clothing/suit/armor/gambeson" = "padded_armor",
		"/obj/item/clothing/suit/hairbonearmor" = "padded_armor",
		"/obj/item/clothing/suit/storage/jacket/bonearmor" = "padded_armor",
		"/obj/item/clothing/suit/woodarmor" = "padded_armor",
		"/obj/item/weapon/shield" = "padded_armor",
		"/obj/item/weapon/shield/chimalli" = "padded_armor",
		"/obj/item/weapon/shield/chitin" = "padded_armor",
		"/obj/item/weapon/shield/chitin/large" = "padded_armor",
		"/obj/item/weapon/shield/nguni_shield" = "padded_armor",
		"/obj/structure/repair/workbench" = "padded_armor",
		// --- papermaking (16) ---
		"/obj/item/weapon/book" = "papermaking",
		"/obj/item/weapon/book/holybook" = "papermaking",
		"/obj/item/weapon/book/language_book" = "papermaking",
		"/obj/item/weapon/storage/songbook" = "papermaking",
		"/obj/item/weapon/clipboard" = "papermaking",
		"/obj/item/weapon/folder" = "papermaking",
		"/obj/item/weapon/folder/red" = "papermaking",
		"/obj/item/weapon/folder/yellow" = "papermaking",
		"/obj/item/weapon/gavelblock" = "papermaking",
		"/obj/item/weapon/gavelhammer" = "papermaking",
		"/obj/item/weapon/paper" = "papermaking",
		"/obj/item/ship_draught" = "papermaking",
		"/obj/item/weapon/pen" = "papermaking",
		"/obj/item/weapon/stamp/mail" = "papermaking",
		"/obj/item/weapon/stamp/faction_seal" = "papermaking",
		"/obj/item/weapon/storage/envelope" = "papermaking",
		"/obj/structure/filingcabinet" = "papermaking",
		"/obj/structure/filingcabinet/filingcabinet" = "papermaking",
		// --- paved_infrastructure (5) ---
		"/obj/structure/reagent_dispensers/cistern" = "paved_infrastructure",
		"/obj/covers/road" = "paved_infrastructure",
		"/obj/covers/roads/cobble" = "paved_infrastructure",
		"/obj/covers/roads/modern" = "reinforced_concrete",
		"/obj/covers/roads/modern/runway" = "powered_flight",
		"/obj/covers/roads/roman" = "paved_infrastructure",
		"/obj/structure/culvert" = "paved_infrastructure",
		// --- pharmacology (5) ---
		"/obj/structure/fluid_tablet_press" = "pharmacology",
		"/obj/structure/centrifuge" = "pharmacology",
		"/obj/structure/chem_master" = "pharmacology",
		"/obj/structure/chem_master/tablet_press/constructed" = "pharmacology",
		"/obj/structure/chemical_dispenser" = "pharmacology",
		"/obj/structure/chemical_dispenser/full/laboratory" = "pharmacology",
		"/obj/structure/closet/fridge" = "pharmacology",
		// --- pottery_storage (37) ---
		"/obj/item/weapon/paper/clay_tablet" = "pottery_storage",
		"/obj/item/weapon/pen/stylus" = "pottery_storage",
		"/obj/structure/water_clock" = "pottery_storage",
		"/obj/item/kitchen/wood_bowl" = "pottery_storage",
		"/obj/item/stack/material/stone" = "pottery_storage",
		"/obj/item/weapon/clay/bigclaypot" = "pottery_storage",
		"/obj/item/weapon/clay/claybowl" = "pottery_storage",
		"/obj/item/weapon/clay/claybricks" = "pottery_storage",
		"/obj/item/weapon/clay/floortiles" = "pottery_storage",
		"/obj/covers/stone/slab/decorative/terracotta" = "pottery_storage",
		"/obj/covers/stone/slab/decorative/terracotta/edge" = "pottery_storage",
		"/obj/covers/stone/slab/decorative/terracotta/inside" = "pottery_storage",
		"/obj/covers/stone/slab/decorative/terracotta/outside" = "pottery_storage",
		"/obj/covers/stone/slab/decorative/terracotta/inset" = "pottery_storage",
		"/obj/item/weapon/clay/claycup" = "pottery_storage",
		"/obj/item/weapon/clay/crock" = "pottery_storage",
		"/obj/item/weapon/clay/storage_jar" = "pottery_storage",
		"/obj/item/weapon/clay/storage_jar/zeer_pot" = "pottery_storage",
		"/obj/item/weapon/clay/clayjug" = "pottery_storage",
		"/obj/item/weapon/clay/claypitcher" = "pottery_storage",
		"/obj/item/weapon/clay/claypot" = "pottery_storage",
		"/obj/item/weapon/clay/cookingpot" = "pottery_storage",
		"/obj/item/weapon/clay/largeclaypitcher" = "pottery_storage",
		"/obj/item/weapon/clay/mold/clayjug" = "pottery_storage",
		"/obj/item/weapon/clay/mold/claypot" = "pottery_storage",
		"/obj/item/weapon/clay/roofing" = "pottery_storage",
		"/obj/item/weapon/clay/roofing/kerawa" = "pottery_storage",
		"/obj/item/weapon/clay/smallclaypot" = "pottery_storage",
		"/obj/item/weapon/clay/vase" = "pottery_storage",
		"/obj/item/weapon/clay/vessel" = "pottery_storage",
		"/obj/item/canvas/woven" = "weaving",
		"/obj/item/canvas/woven/runner" = "weaving",
		"/obj/item/canvas/woven/large" = "weaving",
		"/obj/item/canvas/woven/tapestry" = "weaving",
		"/obj/item/bath_mat" = "weaving",
		"/obj/item/canvas/woven/tapestry/wide" = "weaving",
		"/obj/item/weapon/clay/verysmallclaypot" = "pottery_storage",
		"/obj/item/weapon/clay/winecup" = "pottery_storage",
		"/obj/item/weapon/key" = "pottery_storage",
		"/obj/item/weapon/material/kitchen/utensil/chopsticks" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/tribalpot" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/wood" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/bucket" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/butter_churn" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/small_pot" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/small_pot/copper_large" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/small_pot/copper_small" = "pottery_storage",
		"/obj/item/weapon/reagent_containers/glass/preserve_jar" = "pottery_storage",
		"/obj/item/weapon/starterjar" = "pottery_storage",
		"/obj/structure/flower_bed" = "basic_agriculture",
		"/obj/structure/plant_pot/clay/light" = "pottery_storage",
		"/obj/structure/plant_pot/medium_planter/clay/yellow" = "pottery_storage",
		"/obj/structure/pot" = "pottery_storage",
		"/obj/structure/reagent_dispensers/rendering_kettle" = "pottery_storage",
		// --- power tools and resource extraction ---
		"/obj/item/weapon/material/pickaxe/jackhammer" = "power_tools",
		"/obj/item/weapon/material/shovel/navvy" = "machined_tools",
		"/obj/item/weapon/material/shovel/mattock" = "bronze_working",
		"/obj/item/weapon/material/part/mattock" = "bronze_working",
		"/obj/structure/wheelbarrow" = "iron_tools",
		"/obj/structure/closet/crate/cart/slip_scraper" = "wagons_ships",
		"/obj/item/weapon/grenade/blasting_charge" = "gunpowder",
		"/obj/item/weapon/grenade/blasting_charge/reinforced" = "deep_quarrying",
		"/obj/item/weapon/material/hatchet/chainsaw" = "power_tools",
		"/obj/structure/drill" = "electricity",
		"/obj/structure/drill/fracking" = "hydraulic_fracturing",
		"/obj/structure/drill/sifter" = "electricity",
		"/obj/structure/drill/sifter/panner" = "electricity",
		"/obj/structure/drill/stamp_mill" = "electricity",
		"/obj/item/weapon/resource_sieve" = "basic_tools",
		// --- primitive_construction (28) ---
		"/obj/structure/charcoal_clamp" = "primitive_construction",
		"/obj/structure/sink/well/timber" = "primitive_construction",
		"/obj/structure/flood_platform/stilts" = "primitive_construction",
		"/obj/covers/fancywood" = "primitive_construction",
		"/obj/covers/straw_wall" = "primitive_construction",
		"/obj/structure/workshop_machine/shear_legs" = "primitive_construction",
		"/obj/covers/tatami" = "primitive_construction",
		"/obj/covers/tatami/trim" = "primitive_construction",
		"/obj/covers/tatami/trim/angle" = "primitive_construction",
		"/obj/covers/tatami/trim/corner" = "primitive_construction",
		"/obj/covers/tatami/trim/cee" = "primitive_construction",
		"/obj/covers/tatami/trim/full" = "primitive_construction",
		"/obj/covers/tatami_dark" = "primitive_construction",
		"/obj/covers/tatami_dark_vertical" = "primitive_construction",
		"/obj/covers/tatami_vertical" = "primitive_construction",
		"/obj/covers/thatch" = "primitive_construction",
		"/obj/covers/rush_matting" = "primitive_construction",
		"/obj/covers/thatch2" = "primitive_construction",
		"/obj/covers/wood" = "primitive_construction",
		"/obj/covers/wood/alt/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/two/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/three/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/four/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/five/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/six/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/seven/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/eight/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/nine/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/ten/constructed" = "primitive_construction",
		"/obj/covers/wood/alt/eleven/constructed" = "primitive_construction",
		"/obj/covers/wood/stairs" = "primitive_construction",
		"/obj/covers/cobblestone/ramp_earth" = "primitive_construction",
		"/obj/covers/wood_wall/adjustable" = "primitive_construction",
		"/obj/covers/wood_wall/aztec" = "primitive_construction",
		"/obj/covers/wood_wall/log" = "primitive_construction",
		"/obj/covers/wood_wall/log/corner" = "primitive_construction",
		"/obj/covers/wood_wall/log_build" = "primitive_construction",
		"/obj/covers/wood_wall/log_build/corner" = "primitive_construction",
		"/obj/covers/wood_wall/nordic" = "primitive_construction",
		"/obj/item/flashlight/tiki_torch" = "primitive_construction",
		"/obj/item/flashlight/lantern/fat_lamp" = "primitive_construction",
		"/obj/item/flashlight/torch" = "primitive_construction",
		"/obj/item/weapon/covers" = "primitive_construction",
		"/obj/item/weapon/fire_beater" = "primitive_construction",
		"/obj/item/weapon/fire_beater/flapper" = "primitive_construction",
		"/obj/item/weapon/roofbuilder" = "primitive_construction",
		"/obj/item/weapon/roofbuilder/leaves" = "primitive_construction",
		"/obj/structure/lean_to" = "primitive_construction",
		"/obj/item/canopy_stake" = "primitive_construction",
		"/obj/item/canopy_pole" = "primitive_construction",
		"/obj/item/canopy_kit/thatch" = "primitive_construction",
		"/obj/item/canopy_kit/palm" = "primitive_construction",
		"/obj/item/canopy_kit/hide" = "primitive_construction",
		"/obj/item/canopy_sheet/hide" = "primitive_construction",
		"/obj/structure/weather_vane" = "primitive_construction",
		"/obj/item/clothing/suit/straw_rain_cape" = "weaving",
		"/obj/item/weapon/umbrella/paper" = "papermaking",
		"/obj/item/clothing/head/souwester" = "haberdashery",
		"/obj/item/clothing/suit/oilskin_coat" = "textile_mills",
		"/obj/item/clothing/suit/beekeeper_suit" = "textile_mills",
		"/obj/item/clothing/head/bee_veil" = "tailoring",
		"/obj/item/weapon/umbrella/cloth" = "textile_mills",
		"/obj/item/weapon/umbrella/nylon" = "synthetics",
		"/obj/item/canopy_kit/ship/nylon" = "synthetics",
		"/obj/item/canopy_sheet/nylon" = "synthetics",
		"/obj/item/clothing/suit/storage/polar_suit" = "synthetics",
		"/obj/item/clothing/gloves/polar_mittens" = "synthetics",
		"/obj/item/clothing/shoes/polar_boots" = "synthetics",
		"/obj/item/clothing/suit/fire_proximity" = "synthetics",
		"/obj/item/clothing/head/fire_proximity_hood" = "synthetics",
		"/obj/item/clothing/accessory/cooling_vest" = "synthetics",
		"/obj/item/weapon/roofbuilder/palm" = "primitive_construction",
		"/obj/structure/closet/crate/travois" = "primitive_construction",
		"/obj/structure/grille/fence" = "primitive_construction",
		"/obj/structure/grille/fence/picket" = "primitive_construction",
		"/obj/structure/railing/built" = "primitive_construction",
		"/obj/structure/railing/built/gate" = "primitive_construction",
		"/obj/structure/railing/built/gunwale" = "primitive_construction",
		"/obj/structure/railing/built/gunwale/gangway" = "primitive_construction",
		"/obj/structure/figurehead" = "primitive_construction",
		"/obj/structure/mine_support" = "primitive_construction",
		"/obj/structure/roof_support" = "primitive_construction",
		"/obj/structure/chimney" = "primitive_construction",
		"/obj/structure/bollard" = "primitive_construction",
		"/obj/structure/building_brace/corbel/wood" = "primitive_construction",
		"/obj/structure/roof_support/bamboo" = "primitive_construction",
		"/obj/structure/roof_support/nordic" = "primitive_construction",
		"/obj/structure/loft/built" = "primitive_construction",
		"/obj/structure/loft_stairs/built" = "primitive_construction",
		"/obj/structure/loft_stairs/scaffold" = "primitive_construction",
		"/obj/structure/loft_stairs/scaffold/bamboo" = "primitive_construction",
		"/obj/structure/loft_stairs/scaffold/iron" = "iron_smithing",
		"/obj/structure/loft/wall/built" = "primitive_construction",
		"/obj/structure/sign/custom" = "primitive_construction",
		"/obj/structure/sign/custom/plaque" = "primitive_construction",
		"/obj/structure/sign/signpost" = "primitive_construction",
		"/obj/structure/leading_mark" = "primitive_construction",
		"/obj/structure/simple_door/fence" = "primitive_construction",
		"/obj/structure/simple_door/fence/picket" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/aztec" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/bamboo" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/wood" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/nordic" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/rustic" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/wood" = "primitive_construction",
		// door fittings (door_fittings.dm)
		"/obj/item/door_wedge" = "primitive_construction",
		"/obj/item/door_fitting/counterweight" = "primitive_construction",
		"/obj/item/door_wedge/iron" = "iron_smithing",
		"/obj/item/door_fitting/spring_closer" = "bronze_working",
		"/obj/item/door_fitting/spring_hinge" = "bronze_working",
		"/obj/item/door_fitting/hydraulic" = "factories",
		// fitted locks (fitted_locks.dm)
		"/obj/item/fitted_lock/knot" = "primitive_construction",
		"/obj/item/door_bar" = "primitive_construction",
		"/obj/item/door_brackets" = "primitive_construction",
		"/obj/item/fitted_lock/pin" = "basic_tools",
		"/obj/item/weapon/key/blank/wooden" = "basic_tools",
		"/obj/item/fitted_lock/hidden_catch" = "bronze_working",
		"/obj/item/fitted_lock/seal" = "pottery_storage",
		"/obj/item/fitted_lock/warded" = "iron_smithing",
		"/obj/item/door_bar/iron" = "iron_smithing",
		"/obj/item/door_bolt" = "iron_smithing",
		// door features (door_features.dm)
		"/obj/item/door_feature/peephole" = "optics_instruments",
		"/obj/item/door_feature/judas_hatch" = "iron_smithing",
		"/obj/item/door_feature/mail_slot" = "bronze_working",
		"/obj/item/door_feature/pet_door" = "primitive_construction",
		"/obj/item/door_feature/door_chime" = "bronze_working",
		// opening windows and shutters (window_fittings.dm)
		"/obj/structure/simple_door/key_door/anyone/casement" = "glassworking",
		"/obj/structure/cellar_window" = "glassworking",
		"/obj/structure/simple_door/key_door/anyone/window_shutters" = "primitive_construction",
		"/obj/structure/simple_door/key_door/anyone/window_shutters/iron" = "iron_smithing",
		// trapdoors and hatches (trapdoors.dm)
		"/obj/item/trapdoor_kit" = "primitive_construction",
		"/obj/item/trapdoor_kit/iron" = "iron_smithing",
		// fire doors (fire_doors.dm)
		"/obj/structure/simple_door/key_door/anyone/fire_door" = "steelmaking",
		"/obj/structure/simple_door/key_door/anyone/fire_door/steel" = "modern_construction",
		"/obj/item/fusible_link" = "steelmaking",
		"/obj/item/fire_seals" = "steelmaking",
		"/obj/item/panic_bar" = "factories",
		// watertight compartments for built hulls (hull_compartments.dm)
		"/obj/structure/hull_bulkhead" = "steelmaking",
		"/obj/structure/simple_door/key_door/anyone/fire_door/steel/watertight" = "steelmaking",
		// watertight hatches between storeys (sub_storeys.dm)
		"/obj/structure/loft_stairs/below_deck/hatch/watertight" = "steelmaking",
		"/obj/structure/loft_stairs/deck_ladder/watertight" = "steelmaking",
		"/obj/structure/loft_stairs/deck_ladder/upper/watertight" = "steelmaking",
		"/obj/item/fitted_lock/padlock" = "iron_smithing",
		"/obj/item/weapon/key/blank" = "iron_smithing",
		"/obj/item/weapon/key/skeleton" = "iron_smithing",
		"/obj/item/fitted_lock/latch" = "bronze_working",
		"/obj/item/fitted_lock/tumbler" = "machined_tools",
		"/obj/item/weapon/key/blank/tumbler" = "machined_tools",
		"/obj/item/fitted_lock/combination" = "machined_tools",
		"/obj/item/fitted_lock/padlock/combination" = "machined_tools",
		"/obj/structure/torch_stand" = "primitive_construction",
		"/obj/item/weapon/storage_pit_lining" = "primitive_construction",
		"/obj/structure/storage_container/rack/peg_post" = "primitive_construction",
		"/obj/structure/wallframe" = "primitive_construction",
		"/obj/structure/wallframe/bamboo" = "primitive_construction",
		"/obj/structure/window_frame" = "primitive_construction",
		"/obj/structure/window_frame/joined" = "primitive_construction",
		"/obj/structure/window_frame/joined/high" = "primitive_construction",
		"/obj/structure/window_frame/joined/low" = "primitive_construction",
		// --- printing_currency (22) ---
		"/obj/item/clothing/accessory/storage/passport" = "printing_currency",
		"/obj/item/weapon/paper/official" = "printing_currency",
		"/obj/item/weapon/poster/faction/lead" = "printing_currency",
		"/obj/item/weapon/poster/faction/mil1" = "printing_currency",
		"/obj/item/weapon/poster/faction/mil2" = "printing_currency",
		"/obj/item/weapon/poster/faction/work" = "printing_currency",
		"/obj/item/weapon/poster/religious" = "printing_currency",
		"/obj/item/weapon/stamp/approved" = "printing_currency",
		"/obj/item/weapon/stamp/denied" = "printing_currency",
		"/obj/item/weapon/storage/photo_album" = "printing_currency",
		"/obj/item/weapon/visa" = "printing_currency",
		"/obj/structure/closet/crate/wall_mailbox" = "printing_currency",
		"/obj/structure/closet/crate/wall_mailbox/wood_mailbox" = "printing_currency",
		"/obj/structure/money_printer" = "printing_currency",
		"/obj/structure/noticeboard" = "printing_currency",
		"/obj/structure/printingpress" = "printing_currency",
		// --- public_health (4) ---
		"/obj/structure/sewer_piece/cesspit/septic" = "public_health",
		"/obj/structure/septic_leach_field" = "public_health",
		"/obj/structure/water_chlorinator" = "public_health",
		"/obj/item/weapon/paper_bin/empty" = "public_health",
		"/obj/item/weapon/storage/bag/trash" = "public_health",
		"/obj/structure/closet/crate/dumpster" = "public_health",
		// --- rail_steam (23) ---
		"/obj/structure/culvert/iron" = "rail_steam",
		"/obj/structure/workshop_machine/rolling_mill" = "rail_steam",
		// beams, sheets and what only they make (rolled_metal.dm)
		"/obj/item/stack/material/metal_beam" = "rail_steam",
		"/obj/item/stack/material/sheet_metal" = "rail_steam",
		"/obj/structure/mine_support/stone/metal" = "rail_steam",
		"/obj/item/weapon/roofbuilder/sheet_metal" = "rail_steam",
		"/obj/structure/workshop_machine/steam_site/road_roller" = "rail_steam",
		"/obj/structure/rail_warehouse" = "rail_steam",
		"/obj/item/train_coupling" = "rail_steam",
		"/obj/item/fusible_plug" = "rail_steam",
		"/obj/structure/train_car_kit/tender" = "rail_steam",
		"/obj/structure/rail_water" = "rail_steam",
		"/obj/structure/rail_water/tower" = "rail_steam",
		"/obj/structure/train_car_kit" = "rail_steam",
		"/obj/structure/train_car_kit/coach" = "rail_steam",
		"/obj/structure/train_car_kit/long_flatbed" = "rail_steam",
		"/obj/structure/train_car_kit/open_wagon" = "rail_steam",
		"/obj/structure/train_car_kit/boxcar" = "rail_steam",
		"/obj/structure/train_car_kit/brake_van" = "rail_steam",
		"/obj/structure/train_car_kit/hopper" = "rail_steam",
		"/obj/structure/train_hopper_lever" = "rail_steam",
		"/obj/structure/rail_drop_pit" = "rail_steam",
		"/obj/structure/train_car_kit/tank_car" = "rail_steam",
		"/obj/structure/train_tank_valve" = "rail_steam",
		"/obj/structure/train_car_kit/stock_car" = "rail_steam",
		"/obj/structure/train_car_kit/ice_car" = "rail_steam",
		"/obj/structure/train_car_kit/mail_van" = "rail_steam",
		"/obj/structure/train_car_kit/crane_car" = "rail_steam",
		"/obj/structure/workshop_machine/shear_legs/crane/steam/rail" = "rail_steam",
		"/obj/structure/train_brake_wheel" = "rail_steam",
		"/obj/structure/rail_works" = "rail_steam",
		"/obj/item/train_fire_rake" = "rail_steam",
		"/obj/structure/rail_ash_pit" = "rail_steam",
		"/obj/item/train_brake_shoes" = "rail_steam",
		"/obj/item/train_key" = "rail_steam",
		"/obj/item/train_ticket_punch" = "rail_steam",
		"/obj/item/train_ticket_book" = "rail_steam",
		"/obj/item/train_list" = "rail_steam",
		"/obj/item/train_flags" = "rail_steam",
		"/obj/structure/train_lineside/signal" = "rail_steam",
		"/obj/structure/train_lineside/board" = "rail_steam",
		"/obj/structure/train_lever_frame" = "rail_steam",
		"/obj/structure/train_token_instrument" = "rail_steam",
		"/obj/item/train_signal_wire" = "rail_steam",
		"/obj/item/train_jack" = "rail_steam",
		"/obj/item/train_lamp" = "rail_steam",
		"/obj/structure/train_lineside/station" = "rail_steam",
		"/obj/structure/train_crossing_boards" = "rail_steam",
		"/obj/structure/train_lineside/gate" = "rail_steam",
		"/obj/structure/train_buffer_stop" = "rail_steam",
		"/obj/structure/train_turntable" = "rail_steam",
		"/obj/structure/train_turntable/large" = "rail_steam",
		"/obj/structure/rail_depot/loading_stage" = "rail_steam",
		"/obj/structure/workshop_machine/shear_legs/crane/goods" = "rail_steam",
		"/obj/structure/train_livestock_ramp" = "rail_steam",
		"/obj/structure/trains/transport/handcar" = "rail_steam",
		"/obj/structure/rail_depot/coal_stage" = "rail_steam",
		"/obj/structure/rail_depot/sand_bin" = "rail_steam",
		"/obj/item/train_snowplough" = "rail_steam",
		"/obj/structure/train_car_kit/loco_steam" = "rail_steam",
		"/obj/structure/train_car_kit/loco_mainline" = "rail_steam",
		"/obj/item/stack/rail_lengths" = "rail_steam",
		"/obj/structure/rails/rotate" = "rail_steam",
		"/obj/structure/rails/split/switcher" = "rail_steam",
		"/obj/structure/rails/split/switcher/right" = "rail_steam",
		"/obj/structure/train_lever" = "rail_steam",
		"/obj/structure/vehicleparts/movement/reversed" = "rail_steam",
		// --- ready_made (30) ---
		"/obj/item/clothing/head/custom/custom_beanie" = "ready_made",
		"/obj/item/clothing/head/flatcap1" = "ready_made",
		"/obj/item/clothing/head/flatcap2" = "ready_made",
		"/obj/item/clothing/head/flatcap3" = "ready_made",
		"/obj/item/clothing/shoes/punk" = "ready_made",
		"/obj/item/clothing/shoes/sneakers/courier" = "ready_made",
		"/obj/item/clothing/suit/hawaiian" = "ready_made",
		"/obj/item/clothing/suit/hawaiian/green" = "ready_made",
		"/obj/item/clothing/suit/hawaiian/orange" = "ready_made",
		"/obj/item/clothing/suit/hawaiian/purple" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/biker" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/biker/gator_jacket" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/biker/lizard_jacket" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/bomberjacketblack" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/bomberjacketbrown" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/german/civ" = "ready_made",
		"/obj/item/clothing/suit/storage/coat/ww2/moderncoat" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/black_suit" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/burgundy_suit" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/charcoal_suit" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/checkered_suit" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/navy_suit" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/punk" = "ready_made",
		"/obj/item/clothing/suit/storage/jacket/really_black_suit" = "ready_made",
		"/obj/item/clothing/under/customuniform" = "ready_made",
		"/obj/item/clothing/under/customuniform/baggy" = "ready_made",
		"/obj/item/clothing/under/customuniform/short" = "ready_made",
		"/obj/item/clothing/under/punk" = "ready_made",
		"/obj/item/clothing/shoes/weather/rubber_boots" = "ready_made",
		// --- regalia (24) ---
		"/obj/item/clothing/accessory/necklace/copper" = "regalia",
		"/obj/item/clothing/accessory/necklace/silver" = "regalia",
		"/obj/item/clothing/accessory/necklace/gold" = "regalia",
		"/obj/item/clothing/accessory/jewellery" = "regalia",
		"/obj/item/clothing/accessory/jewellery/brooch" = "regalia",
		"/obj/item/clothing/accessory/jewellery/pendant" = "regalia",
		"/obj/item/clothing/head/circlet" = "regalia",
		"/obj/item/clothing/accessory/custom/armband" = "regalia",
		"/obj/item/clothing/accessory/custom/cape" = "regalia",
		"/obj/item/clothing/accessory/custom/sash" = "regalia",
		"/obj/item/clothing/accessory/custom/tabard" = "regalia",
		"/obj/item/clothing/accessory/medal/bronze" = "regalia",
		"/obj/item/clothing/accessory/medal/gold" = "regalia",
		"/obj/item/clothing/accessory/medal/silver" = "regalia",
		"/obj/item/clothing/head/deshret" = "regalia",
		"/obj/item/clothing/head/hedjet" = "regalia",
		"/obj/item/clothing/head/helmet/gold_crown" = "regalia",
		"/obj/item/clothing/head/helmet/silver_crown" = "regalia",
		"/obj/item/clothing/head/laurelcrown" = "regalia",
		"/obj/item/clothing/head/laurelcrown/gold" = "regalia",
		"/obj/item/clothing/head/leaves/crown" = "regalia",
		"/obj/item/clothing/head/pschent" = "regalia",
		"/obj/item/clothing/suit/storage/jacket/regal" = "regalia",
		"/obj/item/flagmaker" = "regalia",
		"/obj/item/weapon/goldsceptre" = "regalia",
		"/obj/structure/banner/faction/banner_a" = "regalia",
		"/obj/structure/banner/faction/banner_b" = "regalia",
		"/obj/structure/flag/pole" = "regalia",
		// --- reinforced_concrete (14) ---
		"/obj/structure/flood_wall/concrete" = "reinforced_concrete",
		"/obj/covers/concretefloor" = "reinforced_concrete",
		"/obj/covers/concretefloor/ramp" = "reinforced_concrete",
		"/obj/covers/cobblestone/ramp_gentle" = "reinforced_concrete",
		"/obj/item/weapon/bridge_span" = "reinforced_concrete",
		"/obj/item/weapon/bridge_span/concrete" = "reinforced_concrete",
		"/obj/covers/steelplating" = "reinforced_concrete",
		"/obj/covers/steelplating/white" = "reinforced_concrete",
		"/obj/covers/steel_tread" = "reinforced_concrete",
		"/obj/covers/stone_wall/roman/modern" = "reinforced_concrete",
		"/obj/item/weapon/roofbuilder/concrete" = "reinforced_concrete",
		"/obj/structure/gate/blast" = "reinforced_concrete",
		"/obj/structure/gatecontrol/blastcontrol" = "reinforced_concrete",
		"/obj/structure/grille/chainlinkfence" = "reinforced_concrete",
		"/obj/structure/grille/metalsheetfence" = "reinforced_concrete",
		"/obj/structure/mine_support/stone/concrete" = "reinforced_concrete",
		"/obj/structure/bollard/concrete" = "reinforced_concrete",
		"/obj/structure/window_frame/metal" = "reinforced_concrete",
		"/obj/structure/workshop_machine/cement_mixer" = "reinforced_concrete",
		// --- resource_processing (10) ---
		"/obj/structure/workshop_machine/mover/horse_gin" = "resource_processing",
		"/obj/structure/compost" = "resource_processing",
		"/obj/item/stack/crushed_shell" = "resource_processing",
		"/obj/structure/converter/retting_trough" = "resource_processing",
		"/obj/structure/flax_comb" = "resource_processing",
		"/obj/structure/hemp_dressing_bench" = "resource_processing",
		"/obj/structure/ropewalk" = "resource_processing",
		"/obj/structure/distillery" = "resource_processing",
		"/obj/structure/mill" = "resource_processing",
		"/obj/structure/stone_crusher" = "resource_processing",
		"/obj/structure/repair/grindstone" = "resource_processing",
		"/obj/structure/salting_container" = "resource_processing",
		"/obj/structure/sawmill" = "resource_processing",
		// --- rifling (6) ---
		"/obj/item/ammo_magazine/emptyclip" = "rifling",
		"/obj/item/ammo_magazine/emptymagazine/pistol" = "rifling",
		"/obj/item/ammo_magazine/emptymagazine/pistol/a45" = "rifling",
		"/obj/item/ammo_magazine/emptyspeedloader" = "rifling",
		"/obj/item/stack/ammopart/casing/pistol" = "rifling",
		"/obj/item/stack/ammopart/casing/rifle" = "rifling",
		// --- ritual_worship (30) ---
		"/obj/item/stack/material/bone" = "ritual_worship",
		"/obj/item/weapon/gongmallet" = "ritual_worship",
		"/obj/item/weapon/handbell" = "ritual_worship",
		"/obj/item/weapon/service_bell" = "bronze_working",
		"/obj/item/weapon/horn" = "ritual_worship",
		"/obj/structure/altar/iron" = "ritual_worship",
		"/obj/structure/altar/marble" = "ritual_worship",
		"/obj/structure/altar/sandstone" = "ritual_worship",
		"/obj/structure/altar/stone" = "ritual_worship",
		"/obj/structure/altar/wood" = "ritual_worship",
		"/obj/structure/banner/religious" = "ritual_worship",
		"/obj/structure/bell_stand" = "ritual_worship",
		"/obj/structure/closet/coffin/sarcophagus" = "ritual_worship",
		"/obj/structure/closet/coffin/sarcophagus/gold" = "ritual_worship",
		"/obj/structure/gong" = "ritual_worship",
		"/obj/structure/religious/aztec_statue" = "ritual_worship",
		"/obj/structure/religious/gravestone" = "ritual_worship",
		"/obj/structure/religious/cairn" = "ritual_worship",
		"/obj/structure/altar/holy_site/menhir" = "ritual_worship",
		"/obj/structure/altar/holy_site/fire_altar" = "stone_masonry",
		"/obj/structure/altar/holy_site/shrine" = "workshops",
		"/obj/structure/altar/holy_site/shrine/icon" = "workshops",
		"/obj/structure/altar/holy_site/shrine/lamp" = "workshops",
		"/obj/structure/altar/holy_site/stupa" = "monuments",
		"/obj/structure/altar/holy_site/prayer_wheel" = "fine_arts",
		"/obj/structure/religious/torii" = "fine_arts",
		"/obj/structure/faith_offering_box" = "ritual_worship",
		"/obj/structure/feast_mat" = "ritual_worship",
		"/obj/item/stack/barter_beads/stone" = "regalia",
		"/obj/item/stack/barter_beads/bone" = "regalia",
		"/obj/item/stack/barter_beads/chitin" = "regalia",
		"/obj/structure/barter_mat" = "basic_tools",
		"/obj/item/weighing_balance" = "basic_tools",
		"/obj/item/stone_age_instrument/bone_flute" = "ritual_worship",
		"/obj/item/stone_age_instrument/frame_drum" = "ritual_worship",
		"/obj/structure/religious/impaledskull" = "ritual_worship",
		"/obj/structure/religious/moai" = "ritual_worship",
		"/obj/structure/religious/moai/long" = "ritual_worship",
		"/obj/structure/religious/monument/megalith" = "ritual_worship",
		"/obj/structure/religious/monument/shaman/ape" = "ritual_worship",
		"/obj/structure/religious/olmec_head" = "ritual_worship",
		"/obj/structure/religious/tiki_statue" = "ritual_worship",
		"/obj/structure/religious/tiki_statue/small" = "ritual_worship",
		"/obj/structure/religious/totem" = "ritual_worship",
		"/obj/structure/religious/totem/sandstone" = "ritual_worship",
		"/obj/structure/religious/totem_pole" = "ritual_worship",
		"/obj/structure/religious/woodcross1" = "ritual_worship",
		"/obj/structure/religious/woodcross2" = "ritual_worship",
		// --- sanitation (14) ---
		"/obj/item/weapon/tooth_cleaner/toothbrush" = "sanitation",
		"/obj/structure/aqueduct/pipe/lead" = "sanitation",
		"/obj/structure/sink/aqueduct_fountain/tap" = "sanitation",
		"/obj/structure/mirror/unsilvered" = "sanitation",
		"/obj/structure/shower" = "sanitation",
		"/obj/structure/shower/bathtub/big/bronze" = "sanitation",
		"/obj/structure/shower/bathtub/big/copper" = "sanitation",
		"/obj/structure/shower/bathtub/big/stone" = "sanitation",
		"/obj/structure/shower/bathtub/big/wooden" = "sanitation",
		"/obj/structure/sink" = "sanitation",
		"/obj/structure/sink/kitchen" = "sanitation",
		"/obj/structure/toilet" = "sanitation",
		"/obj/structure/sewer_piece/drain/stone" = "sanitation",
		"/obj/structure/aqueduct/sand_filter" = "sanitation",
		"/obj/structure/sewer_piece/drain/floor" = "sanitation",
		"/obj/structure/sewer_flap_gate" = "sanitation",
		// --- siege_engines (9) ---
		"/obj/item/catapult_ball" = "siege_engines",
		"/obj/item/weapon/siegeladder" = "siege_engines",
		"/obj/structure/catapult" = "siege_engines",
		"/obj/structure/siege_engine/ram" = "siege_engines",
		"/obj/structure/siege_engine/ballista" = "siege_engines",
		"/obj/structure/castle_overhang/hoarding" = "siege_engines",
		"/obj/item/ballista_bolt" = "siege_engines",
		"/obj/item/weapon/ladder_fork" = "siege_engines",
		"/obj/structure/siege_engine/tower" = "siege_engines",
		// --- steam_power (7) ---
		"/obj/structure/cellar_pump/steam" = "steam_power",
		"/obj/structure/weather_instrument/anemometer" = "steam_power",
		"/obj/structure/polar_station" = "steam_power",
		"/obj/structure/ice_core_drill" = "electricity",
		"/obj/structure/sewer_pump/steam" = "steam_power",
		"/obj/structure/workshop_machine/steam_site/steam_shovel" = "steam_power",
		"/obj/structure/workshop_machine/shear_legs/crane/steam" = "steam_power",
		"/obj/structure/lift_platform/iron" = "steam_power",
		"/obj/structure/lift_drive/steam" = "steam_power",
		"/obj/structure/workshop_machine/trip_hammer/steam" = "steam_power",
		"/obj/structure/workshop_machine/mover/steam_engine" = "steam_power",
		"/obj/structure/engine/external/steam" = "steam_power",
		"/obj/structure/steam_boiler" = "steam_power",
		"/obj/structure/steam_boiler/water_tube" = "factories",
		"/obj/structure/steam_condenser" = "steam_power",
		"/obj/structure/civ_generator/steam_turbine" = "electricity",
		"/obj/structure/workshop_machine/mover/steam_turbine" = "electricity",
		"/obj/structure/steam_condenser/cooling_tower" = "electricity",
		"/obj/structure/heatsource/boiler_firebox" = "factories",
		"/obj/structure/geothermal_well" = "electricity",
		"/obj/structure/steam_boiler/supercritical" = "automation",
		"/obj/structure/cellar_pump/steam/atmospheric" = "blast_furnaces",
		"/obj/structure/reactor_core/graphite_pile" = "atomic_piles",
		"/obj/structure/uranium_mill" = "atomic_piles",
		"/obj/structure/fuel_fabrication_bench" = "atomic_piles",
		"/obj/structure/spent_fuel_pool" = "atomic_piles",
		"/obj/structure/closet/crate/lead/dry_cask" = "atomic_piles",
		"/obj/item/reactor_fuel_element/natural_slug" = "atomic_piles",
		"/obj/structure/reactor_core/gas_cooled" = "gas_cooled_reactors",
		"/obj/item/reactor_fuel_element/magnox" = "gas_cooled_reactors",
		"/obj/structure/reactor_core/heavy_water" = "heavy_water_reactors",
		"/obj/structure/heavy_water_plant" = "heavy_water_reactors",
		"/obj/item/reactor_fuel_element/candu" = "heavy_water_reactors",
		"/obj/structure/civ_generator/nuclear" = "nuclear_power", // retired: no recipe, kept for saved ones
		"/obj/structure/reactor_fuel_processor" = "nuclear_power", // retired: no recipe, kept for saved ones
		"/obj/structure/reactor_core/light_water" = "nuclear_power",
		"/obj/structure/steam_boiler/steam_generator" = "nuclear_power",
		"/obj/structure/conversion_plant" = "nuclear_power",
		"/obj/structure/centrifuge_cascade" = "nuclear_power",
		"/obj/item/reactor_fuel_element/light_water" = "nuclear_power",
		"/obj/structure/reactor_core/research" = "research_reactors",
		"/obj/structure/reactor_core/compact" = "compact_reactors",
		"/obj/structure/engine/external/steam/nuclear" = "compact_reactors",
		"/obj/item/reactor_fuel_element/sealed_core" = "compact_reactors",
		"/obj/item/irradiation_capsule" = "research_reactors",
		"/obj/item/reactor_fuel_element/research" = "research_reactors",
		"/obj/structure/reactor_core/molten_salt" = "molten_salt_reactors",
		"/obj/structure/heat_radiator/unbolted" = "molten_salt_reactors",
		"/obj/item/reactor_fuel_element/fuel_salt" = "molten_salt_reactors",
		"/obj/item/thorium_salt" = "molten_salt_reactors",
		"/obj/structure/workshop_machine/mover/steam_engine/beam" = "blast_furnaces",
		// --- steel_blades (5) ---
		"/obj/item/wrist_loop/sword_knot" = "steel_blades",
		"/obj/item/clothing/accessory/storage/sheath/daisho" = "steel_blades",
		"/obj/item/clothing/accessory/storage/sheath/katana" = "steel_blades",
		"/obj/item/clothing/accessory/storage/sheath/longer" = "steel_blades",
		"/obj/item/clothing/accessory/storage/sheath/longsword" = "steel_blades",
		// --- steelmaking (2) ---
		"/obj/structure/anvil/steel" = "steelmaking",
		"/obj/structure/machinery/factory/coinsmelter" = "steelmaking",
		// --- stone_arms (32) ---
		"/obj/item/ammo_casing/chemdart/bone" = "stone_arms",
		// Metal arrowheads cast in an arrowhead mold and finished on an anvil.
		"/obj/item/stack/arrowhead/bronze" = "stone_arms",
		"/obj/item/stack/arrowhead/copper" = "stone_arms",
		"/obj/item/stack/arrowhead/iron" = "stone_arms",
		"/obj/item/stack/arrowhead/steel" = "stone_arms",
		"/obj/item/stack/arrowhead/stone" = "stone_arms",
		"/obj/item/stack/arrowhead/vial" = "stone_arms",
		"/obj/item/weapon/clay/mold/arrowhead" = "stone_arms",
		"/obj/item/weapon/clay/mold/axehead" = "stone_arms",
		"/obj/item/weapon/clay/mold/knife" = "stone_arms",
		"/obj/item/weapon/clay/mold/pickaxe" = "stone_arms",
		"/obj/item/weapon/clay/mold/spearhead" = "stone_arms",
		"/obj/item/weapon/clay/mold/sword" = "stone_arms",
		"/obj/item/weapon/handcuffs/rope" = "stone_arms",
		"/obj/item/weapon/macuahuitl" = "stone_arms",
		"/obj/item/weapon/macuahuitl/unedged" = "stone_arms",
		"/obj/item/weapon/macuahuitl/tepoztopilli/unedged" = "stone_arms",
		"/obj/item/weapon/material/hatchet/bone_battleaxe" = "stone_arms",
		"/obj/item/weapon/material/kitchen/utensil/knife/bone" = "basic_tools",
		"/obj/item/weapon/material/kitchen/utensil/knife/wood" = "basic_tools",
		"/obj/item/weapon/material/pickaxe/bone" = "basic_tools",
		"/obj/item/weapon/material/pickaxe/stone" = "basic_tools",
		"/obj/item/weapon/material/pilum" = "stone_arms",
		"/obj/item/weapon/material/quarterstaff" = "stone_arms",
		"/obj/item/weapon/material/spear" = "stone_arms",
		"/obj/item/weapon/material/spear/dory" = "stone_arms",
		"/obj/item/weapon/material/spear/sarissa" = "stone_arms",
		"/obj/item/weapon/material/sword/training" = "stone_arms",
		"/obj/item/weapon/material/sword/training/bamboo" = "stone_arms",
		"/obj/item/weapon/material/thrown/tomahawk" = "stone_arms",
		"/obj/item/weapon/melee/classic_baton/club" = "stone_arms",
		"/obj/item/weapon/melee/classic_baton/club/stone" = "stone_arms",
		"/obj/item/weapon/material/javelin" = "stone_arms",
		"/obj/item/weapon/legcuffs/bola" = "stone_arms",
		"/obj/item/weapon/material/harpoon/bone" = "stone_arms",
		"/obj/item/weapon/material/harpoon/chitin" = "stone_arms",
		"/obj/structure/anvil/stone" = "stone_arms",
		"/obj/structure/noose" = "stone_arms",
		// --- stone_masonry (48) ---
		"/obj/structure/sundial" = "stone_masonry",
		"/obj/structure/railing/built/stone" = "stone_masonry",
		"/obj/structure/railing/built/stone/gate" = "stone_masonry",
		"/obj/structure/railing/built/sandstone" = "stone_masonry",
		"/obj/structure/railing/built/sandstone/gate" = "stone_masonry",
		"/obj/structure/flood_platform/plinth" = "stone_masonry",
		"/obj/structure/workshop_machine/mover/treadwheel" = "stone_masonry",
		"/obj/covers/cobblestone" = "stone_masonry",
		"/obj/covers/flagstone" = "stone_masonry",
		"/obj/structure/furnace/lime_kiln" = "stone_masonry",
		"/obj/structure/tar_kiln" = "stone_masonry",
		"/obj/structure/workshop_machine/masons_saw" = "stone_masonry",
		"/obj/covers/cobblestone/stairs" = "stone_masonry",
		"/obj/covers/roads/sandstone" = "stone_masonry",
		"/obj/covers/sandstone" = "stone_masonry",
		"/obj/covers/sandstone/brick" = "stone_masonry",
		"/obj/covers/sandstone/slab" = "stone_masonry",
		"/obj/covers/sandstone/slab/red" = "stone_masonry",
		"/obj/covers/sandstone/stairs" = "stone_masonry",
		"/obj/covers/sandstone/tile" = "stone_masonry",
		"/obj/covers/sandstone/tile/decorative" = "stone_masonry",
		"/obj/covers/sandstone/tile/decorative/red" = "stone_masonry",
		"/obj/covers/sandstone_smooth_wall/plain" = "stone_masonry",
		"/obj/covers/sandstone_wall/classic" = "stone_masonry",
		"/obj/covers/sandstone_wall/classic/archway" = "stone_masonry",
		"/obj/covers/sandstone_wall/classic/archway/red" = "stone_masonry",
		"/obj/covers/sandstone_wall/classic/red" = "stone_masonry",
		"/obj/covers/sandstone_wall/egyptian" = "stone_masonry",
		"/obj/covers/sandstone_wall/egyptian/archway" = "stone_masonry",
		"/obj/covers/slatefloor" = "stone_masonry",
		"/obj/covers/cobblestone/vertical" = "stone_masonry",
		"/obj/covers/cobblestone/horizontal" = "stone_masonry",
		"/obj/covers/cobblestone/horizontal/dark" = "stone_masonry",
		"/obj/covers/stone/slab/decorative/mossy" = "stone_masonry",
		"/obj/covers/stone/slab/decorative" = "stone_masonry",
		"/obj/covers/stone_wall" = "stone_masonry",
		"/obj/covers/stone_wall/classic" = "stone_masonry",
		"/obj/covers/stone_wall/classic/archway" = "stone_masonry",
		"/obj/covers/stone_wall/fortress" = "stone_masonry",
		"/obj/covers/stone_wall/fortress/archway" = "stone_masonry",
		"/obj/covers/stone_wall/mayan" = "stone_masonry",
		"/obj/covers/stone_wall/roman" = "stone_masonry",
		"/obj/item/weapon/roofbuilder/mayan" = "stone_masonry",
		"/obj/item/weapon/roofbuilder/sandstone" = "stone_masonry",
		"/obj/structure/mine_support/stone" = "stone_masonry",
		"/obj/structure/loft/wall/built/stone" = "stone_masonry",
		"/obj/structure/bollard/stone" = "stone_masonry",
		"/obj/structure/building_brace" = "stone_masonry",
		"/obj/structure/building_brace/corbel" = "stone_masonry",
		"/obj/structure/mine_support/stone/aztec" = "stone_masonry",
		"/obj/structure/mine_support/stone/aztec/sandstone" = "stone_masonry",
		"/obj/structure/mine_support/stone/egyptian" = "stone_masonry",
		"/obj/structure/mine_support/stone/sandstone" = "stone_masonry",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/sandstone" = "stone_masonry",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/stone" = "stone_masonry",
		"/obj/structure/simple_door/key_door/anyone/roman" = "stone_masonry",
		"/obj/structure/window_frame/redsandstone" = "stone_masonry",
		"/obj/structure/window_frame/redsandstonefull" = "stone_masonry",
		"/obj/structure/window_frame/sandstone" = "stone_masonry",
		"/obj/structure/window_frame/sandstonefull" = "stone_masonry",
		"/obj/structure/window_frame/stone" = "stone_masonry",
		"/obj/structure/window_frame/joined/stonebrick" = "stone_masonry",
		"/obj/structure/window_frame/joined/stonebrick/high" = "stone_masonry",
		"/obj/structure/window_frame/joined/stonebrick/low" = "stone_masonry",
		"/obj/structure/window_frame/stonefull" = "stone_masonry",
		// --- surgical_theory (7) ---
		"/obj/item/dentures/bone" = "surgical_theory",
		"/obj/item/dentures/human" = "surgical_theory",
		"/obj/item/organ/eyes/glass" = "surgical_theory",
		"/obj/item/weapon/surgery/dental_pick" = "surgical_theory",
		"/obj/item/weapon/doctor_handbook" = "surgical_theory",
		"/obj/item/weapon/surgery/surgicaldrill" = "surgical_theory",
		"/obj/structure/bed/chair/wheelchair" = "surgical_theory",
		"/obj/structure/iv_drip" = "surgical_theory",
		// --- synthetics (22) ---
		"/obj/item/clothing/accessory/storage/lanyard/retention" = "synthetics",
		"/obj/item/clothing/glasses/univisorcyan" = "synthetics",
		"/obj/item/clothing/glasses/univisorflashy" = "synthetics",
		"/obj/item/clothing/glasses/univisorgreen" = "synthetics",
		"/obj/item/clothing/glasses/univisorred" = "synthetics",
		"/obj/item/clothing/glasses/univisorwhite" = "synthetics",
		"/obj/item/clothing/glasses/univisoryellow" = "synthetics",
		"/obj/item/clothing/mask/bat" = "synthetics",
		"/obj/item/clothing/mask/bear" = "synthetics",
		"/obj/item/clothing/mask/bee" = "synthetics",
		"/obj/item/clothing/mask/cow" = "synthetics",
		"/obj/item/clothing/mask/frog" = "synthetics",
		"/obj/item/clothing/mask/gorilla" = "synthetics",
		"/obj/item/clothing/mask/jackal" = "synthetics",
		"/obj/item/clothing/mask/joy" = "synthetics",
		"/obj/item/clothing/mask/owl" = "synthetics",
		"/obj/item/clothing/mask/pig" = "synthetics",
		"/obj/item/clothing/mask/rat" = "synthetics",
		"/obj/item/clothing/mask/raven" = "synthetics",
		"/obj/item/clothing/suit/gorillasuit" = "synthetics",
		"/obj/item/clothing/suit/storage/coat/oldyjacket" = "synthetics",
		"/obj/item/weapon/storage/bag/plasticbag" = "synthetics",
		"/obj/item/weapon/storage/food_carrier/cooler_bag" = "synthetics",
		// --- tailoring (58) ---
		"/obj/item/clothing/accessory/ruffle/neck" = "tailoring",
		"/obj/item/clothing/head/artisan" = "tailoring",
		"/obj/item/clothing/head/cavalier" = "tailoring",
		"/obj/item/clothing/head/custom/customnoblehat" = "tailoring",
		"/obj/item/clothing/head/custom/hijab" = "tailoring",
		"/obj/item/clothing/head/custom/kippa" = "tailoring",
		"/obj/item/clothing/head/custom/taqiyah" = "tailoring",
		"/obj/item/clothing/head/custom_hennin" = "tailoring",
		"/obj/item/clothing/head/custom_keffiyeh" = "tailoring",
		"/obj/item/clothing/head/gat" = "tailoring",
		"/obj/item/clothing/head/hooded_cape" = "tailoring",
		"/obj/item/clothing/head/phrigian_hat" = "tailoring",
		"/obj/item/clothing/head/phrigian_hat/blue" = "tailoring",
		"/obj/item/clothing/head/phrigian_hat/doge" = "tailoring",
		"/obj/item/clothing/head/phrigian_hat/red" = "tailoring",
		"/obj/item/clothing/head/plaguedoctor" = "tailoring",
		"/obj/item/clothing/head/turban" = "tailoring",
		"/obj/item/clothing/head/turban/imam" = "tailoring",
		"/obj/item/clothing/head/turban/sultan" = "tailoring",
		"/obj/item/clothing/mask/plaguedoctor" = "tailoring",
		"/obj/item/clothing/mask/shemagh" = "tailoring",
		"/obj/item/clothing/mask/wooden/african" = "tailoring",
		"/obj/item/clothing/shoes/medieval" = "tailoring",
		"/obj/item/clothing/shoes/medieval/arab" = "tailoring",
		"/obj/item/clothing/shoes/medieval/emirate" = "tailoring",
		"/obj/item/clothing/suit/storage/coat/monk_robes" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/custom/haori_jacket" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/custom/poncho" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/tailored" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/customcolonial" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/customcolonialcoat" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/piratejacket2" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/piratejacket5" = "tailoring",
		"/obj/item/clothing/suit/storage/jacket/plaguedoctor" = "tailoring",
		"/obj/item/clothing/under/artisan" = "tailoring",
		"/obj/item/clothing/under/artisan/dark" = "tailoring",
		"/obj/item/clothing/under/artisan/light" = "tailoring",
		"/obj/item/clothing/under/civ1" = "tailoring",
		"/obj/item/clothing/under/conquistador" = "tailoring",
		"/obj/item/clothing/under/custom/arabictunic" = "tailoring",
		"/obj/item/clothing/under/customren" = "tailoring",
		"/obj/item/clothing/under/customuniform/colonial/short" = "tailoring",
		"/obj/item/clothing/under/haori" = "tailoring",
		"/obj/item/clothing/under/haori/blue" = "tailoring",
		"/obj/item/clothing/under/haori/red" = "tailoring",
		"/obj/item/clothing/under/landschneckt" = "tailoring",
		"/obj/item/clothing/under/landschneckt/blue" = "tailoring",
		"/obj/item/clothing/under/landschneckt/red" = "tailoring",
		"/obj/item/clothing/under/medieval/arab1" = "tailoring",
		"/obj/item/clothing/under/medieval/arab2" = "tailoring",
		"/obj/item/clothing/under/medieval/beggar_clothing" = "tailoring",
		"/obj/item/clothing/under/medieval/emirate" = "tailoring",
		"/obj/item/clothing/under/pirate1" = "tailoring",
		"/obj/item/clothing/under/pirate2" = "tailoring",
		"/obj/item/clothing/under/pirate3" = "tailoring",
		"/obj/item/clothing/under/renaissance" = "tailoring",
		"/obj/item/clothing/under/renaissance/doge" = "tailoring",
		"/obj/item/clothing/under/renaissance_pontifical" = "tailoring",
		"/obj/item/clothing/shoes/weather/pattens" = "tailoring",
		// --- textile_mills (67) ---
		"/obj/item/clothing/glasses/pilot" = "textile_mills",
		"/obj/item/clothing/gloves/motorist" = "textile_mills",
		"/obj/item/clothing/head/custom/fieldcap" = "textile_mills",
		"/obj/item/clothing/head/custom_off_cap" = "textile_mills",
		"/obj/item/clothing/head/ten_gallon" = "textile_mills",
		"/obj/item/clothing/head/top_hat" = "textile_mills",
		"/obj/item/clothing/head/traffic_police" = "textile_mills",
		"/obj/item/clothing/mask/balaclava" = "textile_mills",
		"/obj/item/clothing/shoes/gator_laceup" = "textile_mills",
		"/obj/item/clothing/shoes/laceup" = "textile_mills",
		"/obj/item/clothing/shoes/laceup/brown" = "textile_mills",
		"/obj/item/clothing/shoes/leather" = "textile_mills",
		"/obj/item/clothing/shoes/lizard_laceup" = "textile_mills",
		"/obj/item/clothing/shoes/workboots" = "textile_mills",
		"/obj/item/clothing/suit/storage/closechest_apron_f" = "textile_mills",
		"/obj/item/clothing/suit/storage/coat/victorian_peacoat" = "textile_mills",
		"/obj/item/clothing/suit/storage/coat/ww2/servicejacket" = "textile_mills",
		"/obj/item/clothing/suit/storage/jacket/motorist" = "textile_mills",
		"/obj/item/clothing/suit/storage/jacket/texan" = "textile_mills",
		"/obj/item/clothing/suit/storage/jacket/vict_tailcoat" = "textile_mills",
		"/obj/item/clothing/suit/storage/openchest_apron_f" = "textile_mills",
		"/obj/item/clothing/under/cheongsam" = "textile_mills",
		"/obj/item/clothing/under/constable" = "textile_mills",
		"/obj/item/clothing/under/customuniform_modern" = "textile_mills",
		"/obj/item/clothing/under/customvicuniform" = "textile_mills",
		"/obj/item/clothing/under/debutante/blue" = "textile_mills",
		"/obj/item/clothing/under/debutante/orange" = "textile_mills",
		"/obj/item/clothing/under/debutante/purple" = "textile_mills",
		"/obj/item/clothing/under/debutante/red" = "textile_mills",
		"/obj/item/clothing/under/debutante/yellow" = "textile_mills",
		"/obj/item/clothing/under/farmer_outfit" = "textile_mills",
		"/obj/item/clothing/under/gatorpants" = "textile_mills",
		"/obj/item/clothing/under/industrial4" = "textile_mills",
		"/obj/item/clothing/under/industrial5" = "textile_mills",
		"/obj/item/clothing/under/lizardpants" = "textile_mills",
		"/obj/item/clothing/under/mechanic_outfit" = "textile_mills",
		"/obj/item/clothing/under/modern1" = "textile_mills",
		"/obj/item/clothing/under/modern2" = "textile_mills",
		"/obj/item/clothing/under/modern3" = "textile_mills",
		"/obj/item/clothing/under/modern4" = "textile_mills",
		"/obj/item/clothing/under/motorist" = "textile_mills",
		"/obj/item/clothing/under/nightingale" = "textile_mills",
		"/obj/item/clothing/under/saloondress" = "textile_mills",
		"/obj/item/clothing/under/sundress" = "textile_mills",
		"/obj/item/clothing/under/sundress/blue" = "textile_mills",
		"/obj/item/clothing/under/sundress/orange" = "textile_mills",
		"/obj/item/clothing/under/sundress/purple" = "textile_mills",
		"/obj/item/clothing/under/sundress/red" = "textile_mills",
		"/obj/item/clothing/under/texan" = "textile_mills",
		"/obj/item/clothing/under/tradwife" = "textile_mills",
		"/obj/item/clothing/under/tradwife/orange" = "textile_mills",
		"/obj/item/clothing/under/tradwife/purple" = "textile_mills",
		"/obj/item/clothing/under/tradwife/red" = "textile_mills",
		"/obj/item/clothing/under/tradwife/yellow" = "textile_mills",
		"/obj/item/clothing/under/traffic_police" = "textile_mills",
		"/obj/item/clothing/under/victorian_dress" = "textile_mills",
		"/obj/item/clothing/under/victorian_prim" = "textile_mills",
		"/obj/item/clothing/under/victorian_vest" = "textile_mills",
		"/obj/item/clothing/under/victorian_vest/redshirt" = "textile_mills",
		"/obj/item/clothing/under/victorian_vest/redvest" = "textile_mills",
		"/obj/item/clothing/under/waistcoat" = "textile_mills",
		"/obj/item/clothing/under/wedding" = "textile_mills",
		"/obj/item/weapon/storage/backpack/duffel" = "textile_mills",
		"/obj/item/weapon/storage/backpack/satchel" = "textile_mills",
		"/obj/item/weapon/storage/backpack/satchel/gator_satchel" = "textile_mills",
		"/obj/item/weapon/storage/backpack/satchel/lizard_satchel" = "textile_mills",
		// --- trench_warfare (6) ---
		"/obj/item/clothing/accessory/storage/webbing/green_webbing" = "trench_warfare",
		"/obj/item/clothing/accessory/storage/webbing/khaki_webbing" = "trench_warfare",
		"/obj/item/clothing/accessory/storage/webbing/light" = "trench_warfare",
		"/obj/item/clothing/mask/gas/british" = "trench_warfare",
		"/obj/item/clothing/mask/gas/german" = "trench_warfare",
		"/obj/item/clothing/suit/b3" = "trench_warfare",
		// --- utilities (11) ---
		"/obj/structure/cellar_pump/sump" = "utilities",
		"/obj/structure/sewer_pump/electric" = "utilities",
		"/obj/structure/sewage_works/aeration_basin" = "utilities",
		"/obj/item/lightbulb" = "utilities",
		"/obj/item/lightbulb/tube" = "utilities",
		"/obj/item/weapon/telephone" = "utilities",
		"/obj/item/weapon/telephone/switchboard" = "utilities",
		"/obj/structure/lamp/lamp_big" = "utilities",
		"/obj/structure/lamp/lamp_small" = "utilities",
		"/obj/structure/lamp/grow_light" = "utilities",
		"/obj/structure/lamp/grow_light/climate_controller" = "utilities",
		"/obj/structure/lamp/lamppost_small" = "utilities",
		"/obj/structure/searchlight" = "utilities",
		"/obj/structure/phoneline" = "galvanic_cells",
		"/obj/structure/telex" = "utilities",
		// --- wagons_ships (29) ---
		"/obj/structure/canal_lock" = "wagons_ships",
		"/obj/structure/canal_lock/dock_gate" = "wagons_ships",
		"/obj/structure/keel_blocks" = "wagons_ships",
		"/obj/item/stack/rail_sleepers" = "wagons_ships",
		"/obj/item/stack/rail_lengths/wooden" = "wagons_ships",
		"/obj/structure/trains/storage/chaldron" = "wagons_ships",
		"/obj/structure/fire_pump" = "wagons_ships",
		"/obj/structure/fire_pump/steam" = "steam_power",
		"/obj/structure/fire_hydrant" = "steam_power",
		"/obj/structure/slipway" = "wagons_ships",
		"/obj/structure/boathouse" = "wagons_ships",
		"/obj/structure/berth/quay" = "wagons_ships",
		"/obj/structure/berth/quay/depot" = "wagons_ships",
		"/obj/structure/berth/deck" = "wagons_ships",
		"/obj/structure/hull_tiller" = "wagons_ships",
		"/obj/structure/bridge_helm" = "wagons_ships",
		"/obj/structure/bridge_helm/telegraph" = "steam_power",
		"/obj/structure/tug_winch" = "steam_power",
		"/obj/structure/sea_desalinator" = "factories",
		"/obj/structure/hull_anchor" = "wagons_ships",
		"/obj/structure/hull_capstan" = "wagons_ships",
		"/obj/item/life_ring" = "wagons_ships",
		"/obj/structure/sea_still" = "wagons_ships",
		"/obj/structure/strait_winch" = "wagons_ships",
		"/obj/structure/hull_tiller/steering_oar" = "oared_ships",
		"/obj/structure/hull_anchor/stone" = "oared_ships",
		"/obj/structure/bed/chair/wood/rowing_bench" = "oared_ships",
		"/obj/item/sail" = "oared_ships",
		"/obj/item/sail/wool" = "oared_ships",
		"/obj/item/sail/tarred" = "oared_ships",
		"/obj/item/weapon/reagent_containers/glass/finishing_pot" = "fine_furniture",
		"/obj/item/weapon/covers/ship" = "wagons_ships",
		"/obj/structure/barricade/ship/aport0" = "wagons_ships",
		"/obj/structure/barricade/ship/aport0/north" = "wagons_ships",
		"/obj/structure/barricade/ship/blue/b9" = "wagons_ships",
		"/obj/structure/barricade/ship/wall2" = "wagons_ships",
		"/obj/structure/barricade/ship/wall2/doorway" = "wagons_ships",
		"/obj/structure/barricade/ship/wood/a2" = "wagons_ships",
		"/obj/structure/barricade/ship/wood/a6" = "wagons_ships",
		"/obj/structure/barricade/ship/wood/a7" = "wagons_ships",
		"/obj/structure/closet/crate/cart/bronze" = "carts",
		"/obj/structure/vehicleparts/axis/ship" = "wagons_ships",
		"/obj/structure/vehicleparts/axis/ship/heavy" = "wagons_ships",
		"/obj/structure/vehicleparts/frame/ship" = "wagons_ships",
		"/obj/structure/vehicleparts/frame/ship/steel" = "steelmaking",
		"/obj/structure/vehicleparts/frame/ship/steel/ramp" = "mechanized_war",
		"/obj/structure/vehicleparts/movement/sail" = "wagons_ships",
		"/obj/structure/vehicleparts/movement/sail/crows_nest" = "wagons_ships",
		"/obj/structure/vehicleparts/movement/sail/bowsprit" = "wagons_ships",
		"/obj/structure/vehicleparts/shipwheel" = "wagons_ships",
		"/obj/structure/window/barrier/ship/blue/bport0/south" = "wagons_ships",
		"/obj/structure/window/barrier/ship/blue/bport3/south" = "wagons_ships",
		"/obj/structure/window/barrier/ship/wood/port0/north" = "wagons_ships",
		"/obj/structure/window/barrier/ship/wood/port2/north" = "wagons_ships",
		// --- watermills (16) ---
		"/obj/structure/workshop_machine/mover/counterweight" = "watermills",
		"/obj/structure/mechanism/cam_drum" = "watermills",
		"/obj/structure/workshop_machine/hopper/millstones" = "watermills",
		"/obj/structure/workshop_machine/hopper/sash_saw" = "watermills",
		"/obj/structure/workshop_machine/hopper/fulling_stocks" = "watermills",
		"/obj/structure/workshop_machine/hopper/bark_stamps" = "watermills",
		"/obj/structure/workshop_machine/hopper/power_loom" = "textile_mills",
		"/obj/structure/water_lift/windmill" = "watermills",
		"/obj/structure/workshop_machine/transmission/line_shaft" = "watermills",
		"/obj/structure/workshop_machine/transmission/line_shaft/clutch" = "watermills",
		"/obj/structure/workshop_machine/transmission/gear_box" = "watermills",
		"/obj/structure/workshop_machine/trip_hammer" = "watermills",
		"/obj/structure/workshop_machine/mover/mill_wheel" = "watermills",
		"/obj/structure/factory_drive/shaft" = "watermills",
		"/obj/item/factory_belt_assembly/canvas" = "watermills",
		"/obj/item/factory_belt_assembly/bucket_elevator" = "watermills",
		"/obj/structure/workshop_machine/mover/windmill" = "watermills",
		"/obj/structure/sawmill/large" = "watermills",
		"/obj/structure/sawmill/powered" = "watermills",
		// --- weaving (90) ---
		"/obj/item/clothing/accessory/storage/lanyard" = "weaving",
		"/obj/item/clothing/accessory/storage/belt_pouch/cloth" = "weaving",
		"/obj/structure/component_workbench/armor" = "weaving",
		"/obj/item/clothing/accessory/armband/armbangle" = "weaving",
		"/obj/item/clothing/accessory/armband/armbangle/bronze" = "weaving",
		"/obj/item/clothing/accessory/armband/armbangle/copper" = "weaving",
		"/obj/item/clothing/accessory/armband/armbangle/gold" = "weaving",
		"/obj/item/clothing/accessory/armband/armbangle/silver" = "weaving",
		"/obj/item/clothing/accessory/armband/indian2" = "weaving",
		"/obj/item/clothing/accessory/armband/indian2/pygmy" = "weaving",
		"/obj/item/clothing/accessory/armband/talisman" = "weaving",
		"/obj/item/clothing/accessory/wearable_sign" = "weaving",
		"/obj/item/clothing/glasses/eyepatch" = "weaving",
		"/obj/item/clothing/glasses/sunglasses/blindfold" = "weaving",
		"/obj/item/clothing/gloves/thick/leather" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/black" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/brown" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/grey" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/orc" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/pink" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/white" = "weaving",
		"/obj/item/clothing/head/bearpelt/black" = "weaving",
		"/obj/item/clothing/head/bearpelt/brown" = "weaving",
		"/obj/item/clothing/head/bearpelt/white" = "weaving",
		"/obj/item/clothing/head/bisonpelt" = "weaving",
		"/obj/item/clothing/head/chief_hat" = "weaving",
		"/obj/item/clothing/head/custom/customhood" = "weaving",
		"/obj/item/clothing/head/foxpelt" = "weaving",
		"/obj/item/clothing/head/foxpelt/white" = "weaving",
		"/obj/item/clothing/head/gatorpelt" = "weaving",
		"/obj/item/clothing/head/goatpelt" = "weaving",
		"/obj/item/clothing/head/leaves" = "weaving",
		"/obj/item/clothing/head/lionpelt" = "weaving",
		"/obj/item/clothing/head/lizardpelt" = "weaving",
		"/obj/item/clothing/head/pantherpelt" = "weaving",
		"/obj/item/clothing/head/sheeppelt" = "weaving",
		"/obj/item/clothing/head/strawhat" = "weaving",
		"/obj/item/clothing/head/wolfpelt" = "weaving",
		"/obj/item/clothing/head/wolfpelt/white" = "weaving",
		"/obj/item/clothing/head/zulu_umghele" = "weaving",
		"/obj/item/clothing/mask/chitinmask" = "weaving",
		"/obj/item/clothing/mask/skullmask" = "weaving",
		"/obj/item/clothing/mask/wooden" = "weaving",
		"/obj/item/clothing/mask/wooden/expressive" = "weaving",
		"/obj/item/clothing/shoes/fur" = "weaving",
		"/obj/item/clothing/shoes/fur/black" = "weaving",
		"/obj/item/clothing/shoes/fur/brown" = "weaving",
		"/obj/item/clothing/shoes/fur/grey" = "weaving",
		"/obj/item/clothing/shoes/fur/orc" = "weaving",
		"/obj/item/clothing/shoes/fur/pink" = "weaving",
		"/obj/item/clothing/shoes/fur/white" = "weaving",
		"/obj/item/clothing/shoes/sandal" = "weaving",
		"/obj/item/clothing/suit/prehistoricfurcoat" = "weaving",
		"/obj/item/clothing/suit/prehistoricfurcoat/black" = "weaving",
		"/obj/item/clothing/suit/prehistoricfurcoat/brown" = "weaving",
		"/obj/item/clothing/suit/prehistoricfurcoat/grey" = "weaving",
		"/obj/item/clothing/suit/prehistoricfurcoat/white" = "weaving",
		"/obj/structure/pelt_rug" = "weaving",
		"/obj/structure/pelt_rug/black" = "weaving",
		"/obj/structure/pelt_rug/white" = "weaving",
		"/obj/structure/pelt_rug/wolf" = "weaving",
		"/obj/structure/pelt_rug/wolf/white" = "weaving",
		"/obj/item/clothing/suit/zulu_mbata" = "weaving",
		"/obj/item/clothing/under/aztec_loincloth" = "weaving",
		"/obj/item/clothing/under/custom/roman" = "weaving",
		"/obj/item/clothing/under/custom/spartan" = "weaving",
		"/obj/item/clothing/under/customtribalrobe" = "weaving",
		"/obj/item/clothing/under/indian1" = "weaving",
		"/obj/item/clothing/under/indian2" = "weaving",
		"/obj/item/clothing/under/indian3" = "weaving",
		"/obj/item/clothing/under/indianchief" = "weaving",
		"/obj/item/clothing/under/indianchief/pygmy" = "weaving",
		"/obj/item/clothing/under/indianhuge" = "weaving",
		"/obj/item/clothing/under/indianshaman" = "weaving",
		"/obj/item/clothing/under/indianshaman/pygmy" = "weaving",
		"/obj/item/clothing/under/leaves_skirt" = "weaving",
		"/obj/item/clothing/under/leaves_skirt/au_naturel" = "weaving",
		"/obj/item/clothing/under/leaves_skirt/au_naturel/eve" = "weaving",
		"/obj/item/clothing/under/leaves_skirt/long" = "weaving",
		"/obj/item/clothing/under/loincotton" = "weaving",
		"/obj/item/clothing/under/loinleather" = "weaving",
		"/obj/item/clothing/under/zulu_slene" = "weaving",
		"/obj/item/weapon/bedroll" = "weaving",
		"/obj/item/weapon/bedroll/cloth" = "weaving",
		"/obj/structure/bed/hammock" = "weaving",
		"/obj/item/weapon/reagent_containers/glass/rag" = "weaving",
		"/obj/item/weapon/storage/backpack/pack_basket" = "weaving",
		"/obj/item/weapon/storage/backpack/sling_bag" = "weaving",
		"/obj/item/weapon/storage/belt/carry_net" = "weaving",
		"/obj/structure/storage_container/basket" = "weaving",
		"/obj/item/weapon/storage/food_carrier/leaf_wrap" = "weaving",
		"/obj/item/weapon/storage/food_carrier/cloth_bundle" = "weaving",
		"/obj/item/weapon/storage/food_carrier/lunch_basket" = "weaving",
		"/obj/item/weapon/tent" = "weaving",
		"/obj/item/canopy_kit/cloth" = "weaving",
		"/obj/item/canopy_kit/ship" = "weaving",
		"/obj/item/canopy_kit/ship/tarred" = "weaving",
		"/obj/item/canopy_sheet/cloth" = "weaving",
		"/obj/item/canopy_sheet/tarred" = "weaving",
		"/obj/structure/curtain" = "weaving",
		"/obj/structure/curtain/leather" = "weaving",
		"/obj/structure/loom" = "weaving",
		"/obj/structure/spinning" = "tailoring",
		"/obj/structure/spinning/jenny" = "fine_garments",
		"/obj/structure/cotton_gin" = "fine_garments",
		"/obj/structure/silkworm_tray" = "weaving",
		"/obj/structure/religious/tribalmask" = "weaving",
		"/obj/item/clothing/shoes/weather/mukluks" = "weaving",
		"/obj/item/clothing/shoes/weather/snowshoes" = "weaving",
		"/obj/item/tailoring_project" = "weaving",
		"/obj/item/clothing/under/tailored" = "weaving",
		"/obj/item/clothing/head/tailored" = "weaving",
		"/obj/item/clothing/gloves/thick/leather/tailored" = "weaving",
		"/obj/item/clothing/pouch_belt/tailored" = "weaving",
		"/obj/item/clothing/shoes/tailored" = "classical_dress",
		"/obj/item/clothing/shoes/leatherboots/tailored" = "fine_garments",
		// --- workshops (26) ---
		"/obj/structure/cellar_pump/lever" = "workshops",
		"/obj/structure/lapping_wheel" = "workshops",
		"/obj/item/flashlight/lantern/bronze" = "workshops",
		"/obj/item/flashlight/lantern/copper" = "workshops",
		// --- light fixtures (light_fixtures.dm), each under its era's node ---
		"/obj/structure/light_fixture/hanging_fat_lamp" = "primitive_construction",
		"/obj/item/flashlight/lantern/clay_oil_lamp" = "pottery_storage",
		"/obj/structure/light_fixture/wall_oil_lamp" = "pottery_storage",
		"/obj/structure/light_fixture/hanging_bronze_lamp" = "bronze_working",
		"/obj/structure/light_fixture/bronze_lampstand" = "bronze_working",
		"/obj/item/flashlight/lantern/rushlight" = "primitive_construction",
		"/obj/item/candle_holder" = "workshops",
		"/obj/structure/light_fixture/candle_sconce" = "workshops",
		"/obj/structure/light_fixture/pricket_stand" = "workshops",
		"/obj/structure/light_fixture/candle_wheel" = "workshops",
		"/obj/item/candle_holder/brass_candelabrum" = "fine_arts",
		"/obj/structure/light_fixture/floor_candelabrum" = "fine_arts",
		"/obj/structure/light_fixture/crystal_chandelier" = "fine_arts",
		"/obj/structure/light_fixture/mirror_sconce" = "imperial_architecture",
		"/obj/structure/light_fixture/kerosene_pendant" = "factories",
		"/obj/structure/light_fixture/kerosene_wall_lamp" = "factories",
		"/obj/item/flashlight/lantern/kerosene_table_lamp" = "factories",
		"/obj/structure/light_fixture/gas/gasolier" = "factories",
		"/obj/structure/light_fixture/gas/gas_bracket" = "factories",
		"/obj/structure/light_fixture/gas/gas_standard" = "factories",
		"/obj/structure/light_fixture/electric/pendant" = "utilities",
		"/obj/structure/light_fixture/electric/chandelier" = "utilities",
		"/obj/structure/light_fixture/electric/wall_sconce" = "utilities",
		"/obj/structure/light_fixture/electric/standard_lamp" = "utilities",
		"/obj/structure/light_switch" = "utilities",
		"/obj/structure/light_fixture/electric/tube_fitting" = "modern_construction",
		"/obj/structure/light_fixture/electric/led/panel" = "consumer_electronics",
		"/obj/structure/light_fixture/electric/led/downlight" = "consumer_electronics",
		"/obj/structure/light_fixture/electric/led/wall_light" = "consumer_electronics",
		"/obj/structure/light_fixture/electric/led/street_lamp" = "consumer_electronics",
		"/obj/item/lightbulb/led" = "consumer_electronics",
		"/obj/item/lightbulb/tube/led" = "consumer_electronics",
		"/obj/item/weapon/storage/belt/keychain" = "workshops",
		"/obj/item/weapon/storage/toolbox" = "workshops",
		"/obj/item/weapon/storage/toolbox/blue" = "workshops",
		"/obj/item/weapon/storage/toolbox/yellow" = "workshops",
		"/obj/structure/closet/crate/footlocker" = "workshops",
		"/obj/structure/closet/crate/lead" = "workshops",
		"/obj/structure/grille/fence/steel_picket" = "workshops",
		"/obj/structure/railing/built/wrought_iron" = "iron_smithing",
		"/obj/structure/railing/built/wrought_iron/gate" = "iron_smithing",
		"/obj/structure/grille/ironfence" = "workshops",
		"/obj/structure/research_forge" = "workshops",
		"/obj/structure/simple_door/key_door/anyone" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/bronze" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/copper" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/gold" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/iron" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/lead" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/silver" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/steel" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/doubledoor/tin" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/singledoor/housedoor" = "workshops",
		"/obj/structure/simple_door/key_door/anyone/singledoor/privacy" = "workshops",
		"/obj/structure/simple_door/key_door/custom" = "workshops",
		"/obj/structure/simple_door/key_door/faction_door" = "workshops",

		// --- supplied items made craftable (#3563) ---
		"/obj/item/weapon/screwdriver" = "iron_tools",
		"/obj/item/weapon/lockpick" = "iron_tools",
		"/obj/item/weapon/legcuffs" = "law_order",
		"/obj/item/weapon/whistle/tin" = "law_order",
		"/obj/item/taperoll/police" = "law_order",
		// --- mine safety (mine_damp.dm) ---
		"/obj/item/flashlight/lantern/safety" = "blast_furnaces",
		"/obj/item/canary_cage" = "deep_quarrying",
		"/obj/structure/mine_fan" = "steam_power",
		"/obj/item/weapon/material/harpoon/iron" = "wagons_ships",
		"/obj/item/weapon/harpoon_gun" = "field_artillery",
		"/obj/structure/pot/field_kitchen" = "trench_warfare",
		// --- era instruments (era_instruments.dm) ---
		"/obj/item/shamisen/era/lyre" = "bronze_working",
		"/obj/item/shamisen/era/lute" = "workshops",
		"/obj/item/shamisen/era/harp" = "workshops",
		"/obj/item/shamisen/era/guitar" = "manufactured_furniture",
		"/obj/item/shamisen/era/banjo" = "manufactured_furniture",
		"/obj/item/trombone/cornet" = "machined_tools",
		// --- visual signalling (visual_signals.dm) ---
		"/obj/item/signal_flags" = "wagons_ships",
		"/obj/structure/semaphore_tower" = "optics_instruments",
		"/obj/item/flash_signaller/heliograph" = "field_artillery",
		"/obj/item/flash_signaller/signal_lamp" = "electricity",
		// --- criminal_investigation (9) ---
		"/obj/item/weapon/forensics/sample_kit" = "criminal_investigation",
		"/obj/item/weapon/forensics/sample/print" = "criminal_investigation",
		"/obj/item/weapon/forensics/swab" = "criminal_investigation",
		"/obj/item/weapon/forensics/slide" = "criminal_investigation",
		"/obj/item/weapon/evidencebag" = "criminal_investigation",
		"/obj/item/weapon/csi_marker" = "criminal_investigation",
		"/obj/item/weapon/storage/briefcase/crimekit/empty" = "criminal_investigation",
		"/obj/machinery/microscope/optical" = "criminal_investigation",
		"/obj/structure/filingcabinet/fingerprints" = "criminal_investigation",
		"/obj/item/bag_valve_mask" = "modern_medicine",
		"/obj/structure/patient_monitor" = "modern_medicine",
		"/obj/structure/late_medicine/xray" = "modern_medicine",
		"/obj/structure/late_medicine/bedside/ventilator" = "modern_medicine",
		"/obj/structure/late_medicine/bedside/dialysis" = "modern_medicine",
		"/obj/structure/late_medicine/bedside/chemo_pump" = "modern_medicine",
		"/obj/item/weapon/pill_pack" = "pharmacology",
		"/obj/item/clothing/accessory/stethoscope" = "surgical_theory",
		"/obj/item/glass_jar" = "glassworking",
		"/obj/item/weapon/attachment/scope/adjustable/binoculars/small" = "optics_instruments",
		"/obj/item/shamisen" = "fine_arts",
		"/obj/item/weapon/pen/pencil" = "papermaking",
		"/obj/item/weapon/pen/fancy" = "papermaking",
		"/obj/item/weapon/writing_slate" = "basic_tools",
		"/obj/structure/writing_desk" = "basic_furniture",
		"/obj/structure/pigeon_loft" = "basic_furniture",
		"/obj/structure/storage_container/log_chest" = "basic_furniture",
		"/obj/structure/storage_container/rack/tool_rack" = "basic_furniture",
		"/obj/structure/storage_container/parts_cabinet" = "basic_furniture",
		"/obj/structure/storage_container/rack/weapon_rack" = "basic_furniture",
		"/obj/structure/storage_container/rack/coat_stand" = "fine_furniture",
		"/obj/structure/storage_container/rack/clothes_rail" = "fine_furniture",
		"/obj/item/weapon/abacus" = "early_economy",
		"/obj/item/weapon/drafting_set" = "iron_tools",
		"/obj/item/weapon/scholar_practice/model_kit" = "basic_tools",
		"/obj/item/weapon/scholar_practice/specimen_box" = "basic_tools",
		"/obj/item/weapon/scholar_practice/study_bones" = "basic_tools",
		"/obj/item/weapon/scholar_practice/seed_tray" = "basic_tools",
		"/obj/item/weapon/scholar_practice/war_game" = "basic_tools",
		"/obj/item/weapon/haircomb" = "hygiene",
		"/obj/item/weapon/lipstick/black" = "haberdashery",
		"/obj/item/weapon/lipstick/purple" = "haberdashery",
		"/obj/item/video_camera" = "automation",
		"/obj/item/weapon/barstool" = "manufactured_furniture",
		"/obj/item/weapon/barstool/green" = "manufactured_furniture",
		"/obj/item/weapon/barstool/blue" = "manufactured_furniture",
		"/obj/item/weapon/barstool/yellow" = "manufactured_furniture",
		"/obj/item/weapon/barstool/black" = "manufactured_furniture",
		"/obj/item/weapon/barstool/white" = "manufactured_furniture",
		"/obj/item/weapon/barstool/brown" = "manufactured_furniture",
		"/obj/item/weapon/barstool/grey" = "manufactured_furniture",
	)

	validate_research_tree()
	log_startup_progress("	Built research tree: [research_nodes.len] nodes, [recipe_node_requirements.len] gated recipes.")

// Sanity pass: every prereq id must resolve to a real node. Catches typos in
// the tree definition at startup instead of silently locking nodes forever.
/proc/validate_research_tree()
	for (var/node_id in research_nodes)
		var/datum/research_node/N = research_nodes[node_id]
		for (var/req in N.prereqs)
			if (!research_nodes[req])
				log_debug("research_tree: node '[node_id]' has unknown prereq '[req]'")
