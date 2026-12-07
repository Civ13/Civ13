// Works vehicles (docs/craft-core.md "Works vehicles"): the automobile
// workshop also builds trucks, scout and armoured cars, tracked carriers and
// tanks. They are built piece by piece only (vehicle_projects.dm), never in
// one go, from the same body layouts map vehicles use. Each spec is data:
// the layout, the footprint, what it costs, how much of the steel is the
// turret and gun (heavier for bigger tanks), the research it needs beyond the
// press's own, and a fixed hull material if it has one (vehicle_hulls.dm).
//
// A works vehicle leaves with an empty tank, empty shell racks and no loose
// guns, ammunition or supplies: the layout's free extras are left out. A
// tank's turret is the craftable built turret with the craftable tank cannon
// and crew seats (vehicle_turret.dm), not the map tank's armed one.

var/global/list/works_vehicle_specs = works_vehicle_specs_table()
/// Returns the table of vehicles the works can build, with size, cost and research node.
/proc/works_vehicle_specs_table()
	return list(
	"Scout car" = list("path" = /obj/effects/premadevehicles/kurogane/type95, "size" = 3, "node" = null, "gun" = 0,
		"cost" = list("steel" = 50, "glass" = 4, "cloth" = 4, "cable" = 10, "wheels" = 4)),
	"Field car" = list("path" = /obj/effects/premadevehicles/car/mercedes, "size" = 3, "node" = null, "gun" = 0,
		"cost" = list("steel" = 70, "glass" = 6, "cloth" = 4, "cable" = 10, "wheels" = 4)),
	"Cargo truck" = list("path" = /obj/effects/premadevehicles/truck/daf, "size" = 4, "node" = null, "gun" = 0,
		"cost" = list("steel" = 110, "glass" = 8, "cloth" = 6, "cable" = 10, "wheels" = 4)),
	// Longer than the press's usual 4x4 bay: it needs a 5x5 bay when started
	// ("oversize"), but a press can still be set up where only 4x4 fits.
	"Double-decker bus" = list("path" = /obj/effects/premadevehicles/bus/doubledecker, "size" = 5, "node" = null, "gun" = 0, "oversize" = TRUE,
		"cost" = list("steel" = 110, "glass" = 14, "cloth" = 10, "cable" = 12, "wheels" = 4)),
	// The same bus with sides and a roof over its upper deck (vehicle_decks.dm).
	"Covered double-decker bus" = list("path" = /obj/effects/premadevehicles/bus/doubledecker/covered, "size" = 5, "node" = null, "gun" = 0, "oversize" = TRUE,
		"cost" = list("steel" = 130, "glass" = 22, "cloth" = 10, "cable" = 12, "wheels" = 4)),
	// A steam road locomotive with no fuel tank (traction_engine.dm).
	"Traction engine" = list("path" = /obj/effects/premadevehicles/traction_engine, "size" = 3, "node" = null, "gun" = 0,
		"cost" = list("steel" = 90, "cloth" = 2, "cable" = 4, "wheels" = 4)),
	"Armoured car" = list("path" = /obj/effects/premadevehicles/apc/ba64, "size" = 3, "node" = "mechanized_war", "gun" = 0,
		"cost" = list("steel" = 120, "cloth" = 4, "cable" = 10, "wheels" = 4)),
	// Wheels steer at the front and tracks drive at the back (halftracks.dm).
	"Half-track" = list("path" = /obj/effects/premadevehicles/apc/halftrack, "size" = 4, "node" = "mechanized_war", "gun" = 0,
		"cost" = list("steel" = 130, "cloth" = 6, "cable" = 10, "wheels" = 2, "tracks" = 2)),
	"Tankette" = list("path" = /obj/effects/premadevehicles/tank/l3, "size" = 3, "node" = "mechanized_war", "gun" = 0,
		"cost" = list("steel" = 140, "cloth" = 4, "cable" = 10, "tracks" = 4)),
	// The M113 layout is an aluminium hull (1960): only aluminium.
	"Tracked carrier" = list("path" = /obj/effects/premadevehicles/apc/m113, "size" = 4, "node" = "mechanized_war", "gun" = 0, "hull" = "aluminium",
		"cost" = list("aluminium" = 112, "steel" = 40, "cloth" = 6, "cable" = 12, "tracks" = 4)),
	"Light tank" = list("path" = /obj/effects/premadevehicles/tank/bt7, "size" = 4, "node" = "mechanized_war", "gun" = 40, "turret" = "round_tank_turret", "turret_x" = -16,
		"cost" = list("steel" = 190, "cloth" = 4, "cable" = 12, "tracks" = 4)),
	"Medium tank" = list("path" = /obj/effects/premadevehicles/tank/t34, "size" = 4, "node" = "mechanized_war", "gun" = 70, "turret" = "tank_turret", "turret_x" = 0,
		"cost" = list("steel" = 300, "cloth" = 6, "cable" = 14, "tracks" = 4)),
	"Heavy tank" = list("path" = /obj/effects/premadevehicles/tank/kv1, "size" = 4, "node" = "mechanized_war", "gun" = 100, "turret" = "tank_turret", "turret_x" = 0,
		"cost" = list("steel" = 410, "cloth" = 6, "cable" = 14, "tracks" = 4)),
	"Main battle tank" = list("path" = /obj/effects/premadevehicles/tank/t55, "size" = 4, "node" = "modern_armor", "gun" = 130, "turret" = "round_tank_turret", "turret_x" = 0,
		"cost" = list("steel" = 520, "cloth" = 6, "cable" = 16, "tracks" = 4)),
)

// Model -> layout for the works vehicles this press builds.
/// Returns the models this workshop builds, mapped to their vehicle paths.
/obj/structure/car_workshop/proc/works_models()
	. = list()
	for (var/model in works_vehicle_specs)
		var/list/spec = works_vehicle_specs[model]
		.[model] = spec["path"]

// The spec of a works vehicle this press builds, or null for its other models.
/// Returns the spec for model if it is offered here, or null.
/obj/structure/car_workshop/proc/works_spec(model)
	var/list/spec = works_vehicle_specs[model]
	if (!spec)
		return null
	var/list/choices = models()
	return choices[model] == spec["path"] ? spec : null

// TRUE when the press assembles model in one go from its stock.
/// Returns TRUE when model is offered here but has no spec in the works list.
/obj/structure/car_workshop/proc/one_go(model)
	return (model in models()) && !works_spec(model)

// Display names of the research model needs beyond the press's own that H
// has not finished.
/// Returns the names of research H still lacks to build model.
/obj/structure/car_workshop/proc/model_missing_research(mob/living/human/H, model)
	. = list()
	var/list/spec = works_spec(model)
	if (!spec || !spec["node"])
		return
	if (!H || !map || !research_node_known(H, spec["node"]))
		var/datum/research_node/N = get_research_node(spec["node"])
		. += N ? N.name : spec["node"]

// What a layout part becomes when the press builds it, or null to leave it
// out: tanks leave empty, items other than the tank are never made, and the
// free guns, shells, supplies and radios of map vehicles stay behind.
/// Returns the part path a workshop layout uses for partpath, or null for items it ignores.
/proc/workshop_layout_part(partpath)
	if (ispath(partpath, /obj/item/weapon/reagent_containers/glass/barrel/fueltank))
		return ispath(partpath, /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank) ? /obj/item/weapon/reagent_containers/glass/barrel/fueltank/smalltank : /obj/item/weapon/reagent_containers/glass/barrel/fueltank/tank
	if (ispath(partpath, /obj/item))
		return null
	if (ispath(partpath, /obj/structure/shellrack))
		return /obj/structure/shellrack
	// A map tank's own turret comes armed; the press makes the craftable one.
	if (ispath(partpath, /obj/structure/turret))
		return /obj/structure/turret/built
	if (ispath(partpath, /obj/structure/supply_crate) || ispath(partpath, /obj/structure/bed/chair/mgunner) || ispath(partpath, /obj/structure/radio))
		return null
	return partpath

// A works vehicle just assembled as A: its turret gets the craftable tank
// cannon and a gunner's and a loader's seat, fitted as a hand-built tank's
// are (vehicle_turret.dm), and the vehicle counts as hand built, so its
// owners can restyle the turret, refit it or take it apart.
/// Fits turret weapons and seats on the new vehicle A according to spec.
/obj/structure/car_workshop/proc/works_fit(obj/structure/vehicleparts/axis/A, list/spec)
	for (var/obj/structure/turret/built/B in A.built_turrets())
		var/turf/T = get_turf(B)
		var/list/fittings = list(new /obj/structure/cannon/modern/tank(T), new /obj/structure/bed/chair/gunner(T), new /obj/structure/bed/chair/loader(T))
		for (var/obj/O in fittings)
			O.dir = A.dir
		if (spec["turret"])
			B.turret_icon = spec["turret"]
		B.turret_x = spec["turret_x"] || 0
		if (A.color)
			B.turret_color = A.color
		B.fit()
		B.update_icon()
	A.name = lowertext(spec["name"])
	A.hand_built = TRUE

// How many columns wide a layout is.
/// Returns the width of premade vehicle B in tiles.
/proc/workshop_layout_width(obj/effects/premadevehicles/B)
	. = 0
	for (var/coords in B.tocreate)
		var/list/parts = B.tocreate[coords]
		if (!islist(parts) || !parts.len)
			continue
		var/list/C = splittext(coords, ",")
		. = max(., text2num(C[1]))

// Which piece-project material a loose wheel or track pays as, or null.
/// Returns the cost key (wheels or tracks) for mover W, or null.
/proc/workshop_wheel_key(atom/movable/W)
	if (W.type == /obj/structure/vehicleparts/movement)
		return "wheels"
	if (W.type == /obj/structure/vehicleparts/movement/tracks)
		return "tracks"
	return null
