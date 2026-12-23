/obj/item/stack/farming/seeds
	name = "seeds"
	desc = "Some seeds."
	icon = 'icons/farming/seeds.dmi'
	icon_state = "seeds"

	w_class = ITEM_SIZE_TINY
	value = 0.1
	amount = 1
	max_amount = 100
	singular_name = "seed"

	var/plant = "plant_name" // The string for the plant to appear when sowing; (i.e; /obj/structure/farming/plant/plant_name )
	var/list/biomes = list("tundra", "temperate", "sea", "desert", "jungle", "savanna", "taiga", "semiarid")
	var/list/seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

/* 
/////// Plant seeds; (Different than structure code, this is object code for the seed and stack handling...)
*/

/obj/item/stack/farming/seeds/mushroom
	name = "mushroom spores"
	plant = "mushroom"
	icon_state = "mushroomseeds"
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "sea", "tundra", "taiga", "jungle", "savanna")

// Forage remains available in every biome for cave farms. Reject only sites
// where inherited mushroom growth cannot advance, before planting pays resources.
/obj/item/stack/farming/seeds/mushroompsy
	name = "strange mushroom spores"
	plant = "mushroompsy"
	icon_state = "mushroomseeds"
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "sea", "tundra", "taiga", "jungle", "savanna")

/obj/item/stack/farming/seeds/tobacco
	name = "tobacco seeds"
	plant = "tobacco"
	color = "#d88046" //orange brown
	biomes = list("temperate", "sea", "semiarid", "savanna", "jungle")

/obj/item/stack/farming/seeds/juniper
	name = "juniper seeds"
	plant = "juniper"
	color = "#5F9EA0"
	biomes = list("taiga", "tundra", "temperate")

/obj/item/stack/farming/seeds/liquorice
	name = "liquorice seeds"
	plant = "liquorice"
	icon_state = "seeds_dark"
	biomes = list("desert", "semiarid", "temperate")

/obj/item/stack/farming/seeds/celery
	name = "celery seeds"
	plant = "celery"
	color = "#c38452"
	biomes = list("semiarid", "temperate")

/obj/item/stack/farming/seeds/redpepper
	name = "red pepper seeds"
	plant = "redpepper"
	icon_state = "seeds_dark"
	color = "#ff5959" //redish black
	biomes = list("desert", "temperate", "semiarid", "sea")

/obj/item/stack/farming/seeds/parsnip
	name = "parsnip seeds"
	plant = "parsnip"
	color = "#f3bc5f" //paletan
	biomes = list("temperate", "semiarid")

/obj/item/stack/farming/seeds/parsley
	name = "parsley seeds"
	plant = "parsley"
	icon_state = "seeds_dark"
	color = "#d3cdb4" //dark shaded yellow
	biomes = list("temperate", "semiarid", "sea")

/obj/item/stack/farming/seeds/sugarcane
	name = "sugarcane seeds"
	plant = "sugarcane"
	color = "#f8ed8b" //sugary yellow? pale.
	biomes = list("jungle", "savanna", "sea")

/obj/item/stack/farming/seeds/hemp
	name = "hemp seeds"
	plant = "hemp"
	color = "#7cfc00"  //lawn green, just like the t-shirts.
	biomes = list("temperate", "taiga", "sea", "semiarid", "savanna")
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

// Drug cannabis: the same species as hemp, grown for its flowering tops
// instead of its stalk fibre.
/obj/item/stack/farming/seeds/cannabis
	name = "cannabis seeds"
	desc = "Seeds of cannabis grown for its flowering tops rather than for fibre."
	plant = "cannabis"
	color = "#4f8a2b"
	biomes = list("temperate", "sea", "semiarid", "savanna")
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/flax
	name = "flax seeds"
	plant = "flax"
	color = "#5f9ea0"  //cadet navy blue like its flowers.
	biomes = list("temperate", "taiga", "tundra")

/obj/item/stack/farming/seeds/tea
	name = "tea seeds"
	plant = "tea"
	color = "#008080" //tea(l)
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")
	biomes = list("jungle", "savanna", "sea", "semiarid")

/obj/item/stack/farming/seeds/peyote
	name = "peyote seeds"
	plant = "peyote"
	icon_state = "seeds_dark"
	color = "#8475d8" //black-blue
	biomes = list("desert")

/obj/item/stack/farming/seeds/poppy
	name = "poppy seeds"
	desc = "Seeds of the opium poppy."
	plant = "poppy"
	color = "#5f5c54" //grey
	biomes = list("temperate", "sea", "semiarid", "desert", "savanna")

/obj/item/stack/farming/seeds/coffee
	name = "coffee seeds"
	plant = "coffee"
	icon_state = "seeds_dark"
	color = "#e68c38" //coffee-brown
	biomes = list("jungle", "savanna", "semiarid")

/obj/item/stack/farming/seeds/tree
	name = "tree seeds"
	plant = "tree"
	icon_state = "seeds_dark"
	color = "#eeaf78" //orange-brown
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/bamboo
	name = "bamboo seeds"
	plant = "bamboo"
	icon_state = "bambooseeds"
	biomes = list("jungle", "sea")
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")

/obj/item/stack/farming/seeds/cotton
	name = "cotton seeds"
	plant = "cotton"
	color = "#e4e0dc" //creamy grey
	biomes = list("temperate", "desert", "sea", "semiarid")
	seasons = list("SUMMER", "SPRING", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/coca
	name = "coca seeds"
	plant = "coca"
	color = "#90ee90" //light green
	biomes = list("jungle", "savanna")

/obj/item/stack/farming/seeds/herbs
	//Technically it's not a seed
	name = "herbs seeds"
	plant = "herbs"
	color = "#2e8d2e"
	biomes = list()

/* 
/////// Vegetable seeds.
* Organic

*/

/obj/item/stack/farming/seeds/turnip
	name = "turnip seeds"
	desc = "Seeds of a winter-hardy root crop. Plant outdoors in ploughed soil and keep watered."
	plant = "turnip"
	icon = 'icons/farming/pocket_stronghold_turnip.dmi'
	icon_state = "turnip-seeds"
	biomes = list("temperate", "sea", "tundra", "taiga")
	seasons = list("WINTER", "SPRING", "SUMMER", "FALL")

/obj/item/stack/farming/seeds/turnip/planting_error(turf/T)
	return winter_crop_plot_error(T)

/obj/item/stack/farming/seeds/tomato
	name = "tomato seeds"
	plant = "tomato"
	color = "#cd5c5c" //indian red
	biomes = list("temperate", "sea", "semiarid", "desert", "jungle", "savanna")
	seasons = list("SUMMER", "SPRING", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/cabbage
	name = "cabbage seeds"
	plant = "cabbage"
	color = "#8fbc8f" //dark sea green
	biomes = list("temperate", "tundra", "taiga", "sea", "semiarid")

/obj/item/stack/farming/seeds/potato
	name = "seed potato"
	desc = "A potato selected for breeding because of its characteristics."
	plant = "potato"
	icon_state = "potato"
	biomes = list("temperate", "taiga", "semiarid")

/*
/obj/item/stack/farming/seeds/sweetpotato
	name = "seed sweet potato"
	plant = "sweetpotato"
	icon_state = "potato"
	color = null
	biomes = list("jungle", "savanna", "sea")
	seasons = list("SUMMER", "SPRING", "Wet Season", "Dry Season")
*/

/obj/item/stack/farming/seeds/carrot
	name = "carrot seeds"
	plant = "carrot"
	icon_state = "seeds_dark"
	color = "#f88761"

/obj/item/stack/farming/seeds/corn
	name = "corn seeds"
	plant = "corn"
	color = "#ffff00" //yellow
	biomes = list("temperate", "jungle", "savanna", "desert", "sea", "semiarid", "taiga")
	seasons = list( "SUMMER", "SPRING", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/beans
	name = "bean seeds"
	plant = "beans"
	color = "#bc8f8f" //rosy brown
	biomes = list("temperate", "savanna", "desert", "sea", "semiarid") 	//beans are notoriously frost vunerable
	seasons = list( "SUMMER", "SPRING", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/zucchini
	name = "zucchini seeds"
	plant = "zucchini"
	icon_state = "seeds_dark"
	color = "#d6d0b5" //dark shaded yellow
	biomes = list("jungle", "sea")

/*
/////// Grain seeds.
* small, hard, dry fruits
*/

/obj/item/stack/farming/seeds/wheat
	name = "wheat seeds"
	plant = "wheat"
	color = "#b87333" //copper
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "tundra", "taiga", "sea")

/obj/item/stack/farming/seeds/barley
	name = "barley seeds"
	plant = "barley"
	icon_state = "seeds_dark"
	color = "#e0d6af"
	biomes = list("temperate", "semiarid", "taiga", "sea")
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")

/obj/item/stack/farming/seeds/oat
	name = "oat seeds"
	plant = "oat"
	color = "#b1c11b"
	biomes = list("temperate", "tundra", "taiga", "sea")
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")

/obj/item/stack/farming/seeds/rice
	name = "rice seeds"
	desc = "rice seeds selected for their characteristics."
	plant = "rice"
	icon_state = "riceseeds"
	biomes = list("jungle", "savanna", "sea")

/*
/////// Fruit seeds
*/

/obj/item/stack/farming/seeds/apple
	name = "apple seeds"
	plant = "apple"
	color = "#adff2f" //green yellow
	biomes = list("temperate", "tundra", "taiga", "sea", "semiarid")

/obj/item/stack/farming/seeds/orange
	name = "orange seeds"
	plant = "orange"
	color = "#ff8c00" //dark orange
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")

/obj/item/stack/farming/seeds/lime
	name = "lime seeds"
	plant = "lime"
	color = "#00ff00" //lime(color)
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")

/obj/item/stack/farming/seeds/lemon
	name = "lemon seeds"
	plant = "lemon"
	color = "#ffff00" //yellow
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")

/obj/item/stack/farming/seeds/watermelon
	name = "watermelon seeds"
	plant = "watermelon"
	icon_state = "seeds_dark"
	biomes = list("desert", "semiarid", "jungle")

/obj/item/stack/farming/seeds/pumpkin
	name = "pumpkin seeds"
	plant = "pumpkin"
	color = "#fbe151" //cinnamon
	biomes = list("temperate", "taiga", "tundra")

/obj/item/stack/farming/seeds/agave
	name = "agave seeds"
	plant = "agave"
	icon_state = "seeds_dark"
	color = "#4fda94" //green blue
	biomes = list("desert", "semiarid")

/obj/item/stack/farming/seeds/banana
	name = "banana seeds"
	plant = "banana"
	color = "#ffe135" //banana yellow
	biomes = list("jungle", "savanna")

/obj/item/stack/farming/seeds/cherry
	name = "cherry seeds"
	plant = "cherry"
	icon_state = "seeds_dark"
	color = "#9191b6" //black
	biomes = list("jungle", "temperate", "desert", "savanna")

/obj/item/stack/farming/seeds/apricot
	name = "apricot seeds"
	plant = "apricot"
	color = "#b59a00" //murky yellow
	biomes = list("jungle", "temperate", "desert", "savanna")

/obj/item/stack/farming/seeds/grapes
	name = "grape seeds"
	plant = "grapes"
	color = "#9370db" //medium purple
	biomes = list("temperate", "desert", "sea", "semiarid")
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/olives
	name = "olive seeds"
	plant = "olives"
	color = "#6b8e23" //olive drab
	biomes = list("temperate", "desert", "sea", "semiarid")

/obj/item/stack/farming/seeds/coconut
	name = "coconut seeds"
	plant = "coconut"
	icon_state = "coconut"
	biomes = list("sea", "jungle")

/obj/item/stack/farming/seeds/cocoa
	name = "cocoa seeds"
	plant = "cocoa"
	color = "#4a2601" //chocolate brown
	biomes = list("temperate", "jungle")

/obj/item/stack/farming/seeds/sapodilla
	name = "sapodilla seeds"
	plant = "sapodilla"
	color = "#f3bc5f" //paletan
	biomes = list("jungle", "sea")

/obj/item/stack/farming/seeds/sapote
	name = "sapote seeds"
	plant = "sapote"
	color = "#8f5101" //orange brown
	biomes = list("jungle", "temperate")

/*
/////// Plant structure code.
*/

/obj/structure/farming/plant
	name = "plant"
	desc = "A generic plant."
	icon = 'icons/farming/plants.dmi'
	icon_state = "tomato-grow1"

	anchored = TRUE
	opacity = FALSE
	density = FALSE

	var/stage = 1
	var/counter = 0
	var/harvest_verb = "harvest"
	var/readyStageMin = 7
	var/readyStageMax = 10
	// Keep legacy ripe stages harvestable when loading older saves.
	// Weather and watering still apply after reaching this range.
	var/plant = "name" // icon and name control, also harvested product type: /obj/item/weapon/reagent_containers/food/snacks/grown/plant
	var/sprite_plant = null // Optional existing sprite family for new crops.
	var/last_growth_sprite = 6 // Keep the last drawn stage visible until the crop ripens.
	var/condiment = "product_name" // change it if product is condiment type: /obj/item/weapon/reagent_containers/food/condiment/product_name
	var/stack = "product_name" // change it if product is stack type: /obj/item/stack/product_name
	var/stack_amount = 1 // if product is stack type, then this is amount of harvested material, change it if it not 1

	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE

	var/list/biomes = list("tundra", "taiga", "temperate", "sea", "semiarid", "desert", "jungle", "savanna")
	var/list/seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")

	var/vstatic = FALSE // to "freeze" the image, so it can be used as a prop
	var/water = 60
	var/max_water = 60
	var/plant_nutrition = 100
	var/max_plant_nutrition = 150
	// Seasonal crop policy, not a Celsius survival threshold. Ordinary crops stay unchanged.
	var/winter_hardy = FALSE

/obj/structure/farming/plant/New()
	..()
	water = max_water

/*
/////// Miscellaneous plants
* Cash crop
- Tea
- Tobacco
- Flax
- Coca...
*/

/obj/structure/farming/plant/poppy
	name = "poppy plant"
	desc = "An opium poppy plant."
	icon_state = "poppy-grow1"
	plant = "poppy"
	stack = "material/poppy"
	biomes = list("temperate", "sea", "semiarid", "desert", "savanna")
	max_water = 75

/obj/structure/farming/plant/tobacco
	name = "tobacco plant"
	desc = "A tobacco plant."
	icon_state = "tobacco-grow1"
	plant = "tobacco"
	stack = "material/tobacco_green"
	biomes = list("temperate", "sea", "semiarid", "savanna", "jungle")
	max_water = 55

/obj/structure/farming/plant/hemp
	name = "hemp plant"
	desc = "A fibre hemp plant, grown tall and close for its stalks. Good for rope and cloth."
	icon_state = "hemp-grow1"
	plant = "hemp"
	stack = "material/hemp"
	biomes = list("temperate", "taiga", "sea", "semiarid", "savanna")
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")
	max_water = 60

/obj/structure/farming/plant/cannabis
	name = "cannabis plant"
	desc = "A bushy cannabis plant grown for its sticky flowering tops."
	icon_state = "hemp-grow1"
	plant = "cannabis"
	sprite_plant = "hemp"
	stack = "material/cannabis_fresh"
	stack_amount = 2
	biomes = list("temperate", "sea", "semiarid", "savanna")
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")
	max_water = 60

/obj/structure/farming/plant/flax
	name = "flax plant"
	desc = "A flax plant. Like fibre hemp, its stalks make rope and linen."
	icon_state = "flax-grow1"
	plant = "flax"
	stack ="material/flax"
	biomes = list("temperate", "taiga", "tundra")
	max_water = 60

/obj/structure/farming/plant/sugarcane
	name = "sugarcane"
	desc = "A sugar cane. You can extract sugar from it."
	icon_state = "sugarcane-grow1"
	plant = "sugarcane"
	condiment = "bsugar"
	biomes = list("jungle", "savanna", "sea")
	max_water = 60

/obj/structure/farming/plant/tea
	name = "tea"
	desc = "A tea plant."
	icon_state = "tea-grow1"
	plant = "tea"
	condiment = "tealeaves"
	biomes = list("jungle", "savanna", "sea", "semiarid")
	max_water = 50

/obj/structure/farming/plant/peyote
	name = "peyote"
	desc = "A peyote cactus plant."
	icon_state = "peyote-grow1"
	plant = "peyote"
	biomes = list("desert")
	max_water = 100

/obj/structure/farming/plant/coffee
	name = "coffee"
	desc = "A coffee plant."
	icon_state = "coffee-grow1"
	plant = "coffee"
	biomes = list("jungle", "savanna", "semiarid")
	max_water = 80

/obj/structure/farming/plant/juniper
	name = "juniper"
	desc = "A juniper bush."
	icon_state = "juniper-grow1"
	plant = "juniper"
	biomes = list("tundra", "taiga", "temperate")
	max_water = 85

/obj/structure/farming/plant/cotton
	name = "cotton"
	desc = "A cotton plant."
	icon_state = "cotton-grow1"
	plant = "cotton"
	stack = "material/cotton"
	harvest_verb = "pick"
	biomes = list("temperate", "desert", "sea", "semiarid")
	seasons = list( "SUMMER", "SPRING", "Wet Season", "Dry Season")
	max_water = 50

/obj/structure/farming/plant/tree
	name = "tree seedling"
	desc = "A young tree. Keep its outdoor plot clear until it matures. Nearby fresh water can water it for you."
	icon_state = "tree-grow1"
	plant = "tree"
	stack = "material/wood"
	stack_amount = 3
	harvest_verb = "cut some logs from"
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")
	max_water = 80
	var/growth_time_left = 600 // Remaining active-server ticks in this stage.
	var/tmp/last_growth_tick = 0

/obj/structure/farming/plant/tree/New()
	..()
	water = max_water
	last_growth_tick = world.time

// The inherited constructor calls growth virtually. Register once instead of
// starting the ordinary crop's sleeping recursion, including during import.
/obj/structure/farming/plant/tree/growth()
	processing_objects |= src

/obj/structure/farming/plant/tree/persistence_runtime_var(key)
	return key == "last_growth_tick" || ..()

/obj/structure/farming/plant/tree/after_load()
	..()
	last_growth_tick = world.time
	growth()

/obj/structure/farming/plant/tree/Destroy()
	processing_objects -= src
	return ..()

/obj/structure/farming/plant/tree/Del()
	processing_objects -= src
	..()

/obj/structure/farming/plant/tree/proc/growing_season()
	var/area/A = get_area(src)
	return A && (A.climate in biomes) && (season in seasons)

/obj/structure/farming/plant/tree/process_interval(configured_seconds = 2)
	var/elapsed = min(max(0, configured_seconds * 10), max(0, world.time - last_growth_tick))
	last_growth_tick = world.time
	// Import/export can yield. Never mature a constructor shell or mutate the
// crop graph while the serializer owns it; offline time earns no growth.
	if (persistence_active_operation)
		return
	if (gc_destroyed || gcDestroyed || vstatic || stage > readyStageMax)
		return PROCESS_KILL
	if (!isturf(loc) || tree_planting_error(loc, src))
		return
	growth_time_left = max(0, growth_time_left - elapsed)
	if (growth_time_left > 0)
		return
	growth_time_left = 600
	soil_nutrition_proc()
	water_proc()
	if (stage > readyStageMax)
		return PROCESS_KILL
	if (growing_season() && stage < readyStageMin)
		stageGrowth()
	if (growing_season() && stage >= readyStageMin)
		var/obj/structure/wild/tree/live_tree/T = new(loc)
		// Keep the sprite anchor, but not the random offset used by wild trees.
		T.pixel_x = initial(T.pixel_x)
		T.pixel_y = initial(T.pixel_y)
		T.radiation = radiation
		T.change_season()
		visible_message(SPAN_NOTICE("The young tree has matured."))
		qdel(src)
		return PROCESS_KILL
	icon_state = "tree-grow[min(stage, readyStageMin - 1)]"

// Seedlings are uprooted, never harvested as the old renewable log crop.
/obj/structure/farming/plant/tree/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (istype(W, /obj/item/weapon/material/shovel))
		to_chat(user, SPAN_WARNING("You uproot the [name] with the [W.name]."))
		qdel(src)
		return
	if (istype(W, /obj/item/weapon/material/hatchet) || istype(W, /obj/item/weapon/attachment/bayonet) || istype(W, /obj/item/weapon/material/kitchen/utensil/knife) || istype(W, /obj/item/weapon/material/scythe) || istype(W, /obj/item/weapon/foldable_shovel))
		to_chat(user, SPAN_WARNING("You need an unfolded shovel to uproot the [name]."))

/obj/structure/farming/plant/tree/farming_diagnostics(farming_skill)
	. = ..()
	. -= "The plant is well nourished and may give extra crops."
	if (!vstatic && stage <= readyStageMax && farming_skill >= 1.3)
		. += "This seedling will grow into a full tree. Uproot it with a shovel for no logs or seeds."
		var/site_error = tree_planting_error(get_turf(src), src)
		if (site_error)
			. += site_error
		else if (!growing_season())
			. += "Growth is paused by the current climate or season."

/obj/structure/farming/plant/bamboo
	name = "bamboo"
	desc = "A bamboo tree, grown for its shoots."
	icon_state = "bamboo-grow1"
	plant = "bamboo"
	stack = "material/bamboo"
	stack_amount = 3
	harvest_verb = "cut some shoots from"
	biomes = list("jungle", "sea")
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")
	max_water = 80

/obj/structure/farming/plant/coca
	name = "coca"
	desc = "A coca shrub. Its leaves are chewed or brewed as a mild stimulant."
	icon_state = "coca-grow1"
	plant = "coca"
	stack = "material/coca"
	biomes = list("jungle", "savanna")
	max_water = 75

// Turnips use the existing soil, watering and finite harvest lifecycle.
// Hardiness affects snowstorm damage only, not drought, sandstorms or old age.
/obj/structure/farming/plant/turnip
	name = "turnip"
	desc = "A winter-hardy root crop. Needs open sky, ploughed soil and water."
	plant = "turnip"
	icon = 'icons/farming/pocket_stronghold_turnip.dmi'
	icon_state = "turnip-grow1"
	biomes = list("temperate", "sea", "tundra", "taiga")
	seasons = list("WINTER", "SPRING", "SUMMER", "FALL")
	max_water = 90
	winter_hardy = TRUE

/obj/structure/farming/plant/turnip/stageGrowth()
	// Recheck shelter before maturity; shelter must not stop a ripe crop aging.
	if (stage < readyStageMin && winter_crop_plot_error(get_turf(src)))
		return
	return ..()

/obj/structure/farming/plant/turnip/examine(mob/user)
	..(user)
	to_chat(user, SPAN_NOTICE("Turnips tolerate winter snowstorms, but still need water and either open sky or a lit greenhouse. Clear snow before ploughing."))

/proc/winter_crop_plot_error(turf/T)
	if (!istype(T, /turf/floor/dirt/ploughed) || !T.is_plowed || T.density)
		return "Turnips need a ploughed plot."
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || A.is_void_area || (locate(/obj/roof) in T))
		if (!greenhouse_has_crop_light(T))
			return "Turnips need an outdoor plot or a lit greenhouse."
	return null

/obj/structure/farming/plant/mushroom
	name = "mushroom"
	desc = "A bunch of mushrooms. Can be grown inside and underground."
	icon_state = "mushroom-grow1"
	plant = "mushroom"
	harvest_verb = "harvest"
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "sea", "tundra", "taiga", "jungle", "savanna")
	max_water = 0

// Explicit mushroom ancestry preserves existing indoor growth and water exemptions.
/obj/structure/farming/plant/mushroompsy
	//yes it have equal icon... for fun and roleplay, enjoy
	name = "Psilocybin mushrooms"
	desc = "A bunch of mushrooms. Can be grown inside and underground."
	icon_state = "mushroompsy-grow1"
	plant = "mushroompsy"
	harvest_verb = "harvest"
	seasons = list("WINTER", "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "sea", "tundra", "taiga", "jungle", "savanna")
	max_water = 0

/obj/structure/farming/plant/herbs
	//technically not have a seeds, for planting used /obj/item/stack/medical/advanced/herbs
	name = "herbs"
	desc = "A herb plant."
	icon = 'icons/farming/plants.dmi'
	icon_state = "herbs-grow1"
	plant = "herbs"
	stack = "medical/advanced/herbs"
	stack_amount = 3
	biomes = list("temperate", "semiarid", "sea", "jungle")
	max_water = 38

/*
/////// Grain plants...
/// * From grain seeds
*/

/obj/structure/farming/plant/wheat
	name = "wheat plant"
	desc = "A wheat plant."
	icon_state = "wheat-grow1"
	plant = "wheat"
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "tundra", "taiga", "sea", "desert", "semiarid")
	max_water = 50

/obj/structure/farming/plant/oat
	name = "oat plant"
	desc = "An oat plant."
	icon_state = "oat-grow1"
	plant = "oat"
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("temperate", "tundra", "taiga", "sea")
	max_water = 50

/obj/structure/farming/plant/barley
	name = "barley plant"
	desc = "A barley plant."
	icon_state = "barley-grow1"
	plant = "barley"
	seasons = list( "SUMMER", "SPRING", "FALL", "Wet Season")
	biomes = list("semiarid", "temperate", "taiga", "sea")
	max_water = 50

/obj/structure/farming/plant/rice
	name = "rice"
	desc = "A rice plant."
	icon_state = "rice-grow1"
	plant = "rice"
	harvest_verb = "harvest"
	biomes = list("jungle", "savanna", "sea")
	max_water = 30

/*
/////// Vegetable plants...
/// * From vegetable seeds
*/

/obj/structure/farming/plant/potato
	name = "potato plant"
	desc = "A potato plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "potato-grow1"
	plant = "potato"
	biomes = list("temperate", "taiga", "semiarid")
	max_water = 75

/*/obj/structure/farming/plant/sweetpotato
	name = "sweet-potato plant"
	desc = "A sweet-potato plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "sweetpotato-grow1"
	plant = "sweetpotato"
	biomes = list("jungle", "savanna", "sea")
	seasons = list("SUMMER", "SPRING", "Wet Season", "Dry Season")
	max_water = 75*/

/obj/structure/farming/plant/carrot
	name = "carrot plant"
	desc = "A carrot plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "carrot-grow1"
	plant = "carrot"
	max_water = 75

/obj/structure/farming/plant/cabbage
	name = "cabbage plant"
	desc = "A cabbage plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "cabbage-grow1"
	plant = "cabbage"
	biomes = list("temperate", "tundra", "taiga", "sea", "semiarid")
	max_water = 70

/obj/structure/farming/plant/tomato
	name = "tomato plant"
	desc = "A tomato plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "tomato-grow1"
	plant = "tomato"
	biomes = list("temperate", "sea", "semiarid", "desert", "jungle", "savanna")
	seasons = list("SUMMER", "SPRING", "Wet Season", "Dry Season")
	max_water = 55

/obj/structure/farming/plant/corn
	name = "corn plant"
	desc = "A corn plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "corn-grow1"
	plant = "corn"
	biomes = list("temperate", "jungle", "savanna", "desert", "sea", "semiarid", "taiga")
	seasons = list( "SUMMER", "SPRING", "Wet Season", "Dry Season")
	max_water = 70

/obj/structure/farming/plant/beans
	name = "bean plant"
	desc = "A bean plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "beans-grow1"
	plant = "beans"
	biomes = list("temperate", "savanna", "desert", "sea", "semiarid", "taiga")
	max_water = 50

/obj/structure/farming/plant/parsnip
	name = "parsnip plant"
	desc = "A parsnip plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "parsnip-grow1"
	plant = "parsnip"
	biomes = list("temperate", "semiarid")
	max_water = 60

/*
/////// Fruit plants...
/// * From fruit seeds
*/

/obj/structure/farming/plant/apple
	name = "apple tree"
	desc = "An apple tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "orange-grow1"
	plant = "apple"
	biomes = list("temperate", "tundra", "taiga", "sea", "semiarid")
	max_water = 75

/obj/structure/farming/plant/orange
	name = "orange tree"
	desc = "An orange tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "orange-grow1"
	plant = "orange"
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")
	max_water = 75

/obj/structure/farming/plant/lime
	name = "lime tree"
	desc = "A lime tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "lime-grow1"
	plant = "lime"
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")
	max_water = 75

/obj/structure/farming/plant/lemon
	name = "lemon tree"
	desc = "An lemon tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "lemon-grow1"
	plant = "lemon"
	biomes = list("temperate", "desert", "sea", "semiarid", "jungle")
	max_water = 75

/obj/structure/farming/plant/watermelon
	name = "watermelon vine"
	desc = "A watermelon vine."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "watermelon-grow1"
	plant = "watermelon"
	biomes = list("desert", "semiarid", "jungle")
	seasons = list( "SUMMER", "SPRING", "Wet Season")
	max_water = 90

/obj/structure/farming/plant/pumpkin
	name = "pumpkin vine"
	desc = "A pumpkin vine."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "pumpkin-grow1"
	plant = "pumpkin"
	biomes = list("temperate", "taiga", "tundra")
	max_water = 90

/obj/structure/farming/plant/grapes
	name = "grapes"
	desc = "A grape vine plant."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "grapes-grow1"
	plant = "grapes"
	biomes = list("temperate", "desert", "sea", "semiarid")
	seasons = list("SUMMER", "SPRING", "FALL", "Wet Season", "Dry Season")
	max_water = 65

/obj/structure/farming/plant/banana
	name = "banana"
	desc = "A banana plant."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "banana-grow1"
	plant = "banana"
	biomes = list("jungle", "savanna")
	max_water = 45

/obj/structure/farming/plant/olives
	name = "olive"
	desc = "An olive tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "olives-grow1"
	plant = "olives"
	biomes = list("temperate", "desert", "sea", "semiarid")
	max_water = 70

/obj/structure/farming/plant/zucchini
	name = "zucchini"
	desc = "A zucchini vine."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "zucchini-grow1"
	plant = "zucchini"
	biomes = list("temperate", "sea", "jungle")
	max_water = 70

/obj/structure/farming/plant/cherry
	name = "cherry"
	desc = "A cherry tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "cherry-grow1"
	plant = "cherry"
	biomes = list("jungle", "temperate", "desert", "savanna")
	max_water = 40

/obj/structure/farming/plant/redpepper
	name = "red pepper"
	desc = "A red pepper bush."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "redpepper-grow1"
	plant = "redpepper"
	biomes = list("desert", "temperate", "semiarid", "sea")
	max_water = 30

/obj/structure/farming/plant/sapodilla
	name = "sapodilla"
	desc = "A sapodilla tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "sapodilla-grow1"
	plant = "sapodilla"
	biomes = list("jungle", "sea")
	max_water = 75

/obj/structure/farming/plant/agave
	name = "agave"
	desc = "An agave bush."
	icon = 'icons/farming/plants.dmi'
	icon_state = "agave-grow1"
	plant = "agave"
	biomes = list("desert", "semiarid")
	max_water = 45

/obj/structure/farming/plant/parsley
	name = "parsley"
	desc = "A parsley plant."
	icon = 'icons/farming/plants.dmi'
	icon_state = "parsley-grow1"
	plant = "parsley"
	biomes = list("temperate", "semiarid", "sea")
	max_water = 80

/obj/structure/farming/plant/celery
	name = "celery"
	desc = "A celery plant."
	icon = 'icons/farming/vegetables.dmi'
	icon_state = "celery-grow1"
	plant = "celery"
	biomes = list("temperate", "semiarid", "sea", "jungle")
	max_water = 45

/obj/structure/farming/plant/liquorice
	name = "liquorice"
	desc = "A liquorice plant."
	icon = 'icons/farming/plants.dmi'
	icon_state = "liquorice-grow1"
	last_growth_sprite = 5
	plant = "liquorice"
	biomes = list("temperate", "semiarid", "sea", "desert")
	max_water = 38

/obj/structure/farming/plant/apricot
	name = "apricot"
	desc = "An apricot tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "apricot-grow1"
	plant = "apricot"
	biomes = list("jungle", "temperate", "desert", "savanna")
	max_water = 40

/obj/structure/farming/plant/coconut
	name = "coconut"
	desc = "A coconut tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "coconut-grow1"
	plant = "coconut"
	biomes = list("sea", "jungle")
	max_water = 100

/obj/structure/farming/plant/cocoa
	name = "cocoa"
	desc = "A cocoa tree."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "cocoa-grow1"
	plant = "cocoa"
	biomes = list("temperate", "jungle")
	max_water = 100

/obj/structure/farming/plant/sapote
	name = "sapote plant"
	desc = "A sapote plant."
	icon = 'icons/farming/fruits.dmi'
	icon_state = "sapote-grow1"
	plant = "sapote"
	biomes = list("jungle", "temperate",)
	max_water = 65

/*
/////// Plant spawn code...
///
*/

/obj/item/stack/farming/seeds/proc/spawn_plant(turf/loc_to_plant)
	var/plantpath = "/obj/structure/farming/plant/[plant]"
	var/obj/structure/farming/plant/P
	if (isturf(loc_to_plant))
		P = new plantpath(loc_to_plant)
	else
		P = new plantpath(loc)
	sow_genes(P) // the seed's strain (crop_genetics.dm)
	return P

// Ordinary crops retain their existing planting admission.
/obj/item/stack/farming/seeds/proc/planting_error(turf/T)
	return null

/obj/item/stack/farming/seeds/tree/planting_error(turf/T)
	return tree_planting_error(T)

// Shared by seed admission and maturation: a tree must not grow inside a roof,
// wall, building or occupant that arrived after the seed was planted.
/proc/tree_planting_error(turf/T, obj/structure/farming/plant/tree/seedling = null)
	if (!istype(T, /turf/floor/dirt/ploughed) || !T.is_plowed || T.density)
		return "Trees need a ploughed plot."
	var/area/A = get_area(T)
	if (!A || A.location != AREA_OUTSIDE || A.is_void_area || (locate(/obj/roof) in T))
		return "Trees need an outdoor plot with open sky."
	for (var/atom/movable/blocker in T) // any storey: a tree needs the whole tile clear up to the sky
		if (blocker != seedling && (blocker.density || istype(blocker, /mob/living) || istype(blocker, /obj/structure/farming/plant)))
			return "Clear the plot before growing a tree here."
	return null

// bonus is the harvester's farming skill bonus (see harvest_skills.dm).
/obj/structure/farming/plant/proc/spawn_seeds(bonus = 0)
	if (istype(src, /obj/structure/farming/plant/herbs))
		return
	var/seedpath = "/obj/item/stack/farming/seeds/[plant]"
	// The seed keeps this crop's strain (crop_genetics.dm).
	crop_spawn_seeds(text2path(seedpath), loc, harvest_skill_amount(2, bonus), src)

/obj/structure/farming/plant/proc/spawn_produce(bonus = 0, list/excluded_piles = null)
	var/fruitpath
	var/obj/item/I
	if (stack <> "product_name") // Routine to spawn produces when in stack
		fruitpath = text2path("/obj/item/stack/[stack]")
		// Finish the yield first so bonuses are applied before any stack merges.
		var/total = stack_amount
		if (plant_nutrition >= 80)
			total *= rand(1, 3)
		total = harvest_skill_amount(total, bonus)
		total = crop_thirst_yield(total) // harvest lost while wilted (crop_watering.dm)
		var/stack_limit = initial(fruitpath:max_amount)
		while (total > 0)
			var/batch = stack_limit ? min(total, stack_limit) : total
			spawn_crop_stack(fruitpath, loc, batch, excluded_piles)
			total -= batch
	else
		if (condiment <> "product_name") // Routine to spawn produces when condiment
			fruitpath = "/obj/item/weapon/reagent_containers/food/condiment/[condiment]"
		else // Routine to spawn produces when fruit itself
			fruitpath = "/obj/item/weapon/reagent_containers/food/snacks/grown/[plant]"
		var/count = 1
		if (plant_nutrition >= 80) // If the soil is fed, randomly increase production from 1 to 3
			count += rand(0, 2) // If 0, no extra crops. Up to 2 extras, 3 counting with the main produce
		count = harvest_skill_amount(count, bonus)
		count = crop_thirst_yield(count) // harvest lost while wilted (crop_watering.dm)
		for (var/l = 1, l <= count, l++)
			I = new fruitpath(loc)
			I.radiation = radiation/2

// Keep each batch's radiation separate before letting it top up a matching pile.
// A harvester excludes piles that were on the ground before it cut the crop.
/obj/structure/farming/plant/proc/spawn_crop_stack(stackpath, atom/target, batch, list/excluded_piles = null)
	var/obj/item/stack/I = new stackpath(target, batch, FALSE)
	I.radiation = radiation/2
	if (!I.can_stack)
		return I
	for (var/obj/item/stack/S in target)
		if (S == I || QDELETED(S) || !istype(S, I.type) || S.radiation != I.radiation)
			continue
		if (excluded_piles && (S in excluded_piles))
			continue
		I.merge(S)
		if (QDELETED(I))
			return S
	return I

/*
/////// Plant life processing code...
/// * Growth, harvest, death.
// * Stages
/ * Yield and attackby (harvest) procs.
*/

//stages: 1-6 growth, 7 harvest, 8 dead
/obj/structure/farming/plant/New()
	..()
	// Nullspace crop samples expose type defaults without starting growth.
	if (!loc)
		return
	growth()
	var/turf/T = get_turf(src)
	if (T && T.radiation >= 5)
		radiation = 5

/obj/structure/farming/plant/proc/readyHarvest()
	if (stage >= readyStageMin && stage <= readyStageMax)
		return TRUE

/// Returns whether ordinary crop growth checks the map's climate and season.
/proc/field_crops_check_climate(map_id)
	return map_id in list(MAP_NOMADS_CONTINENTAL, MAP_NOMADS_PANGEA, MAP_NOMADS_NEW_WORLD, MAP_NOMADS_MEDITERRANEAN, MAP_NOMADS_EUROPE, MAP_NOMADS_GAIA, MAP_NOMADS_AMERICAS_NORTH, MAP_NOMADS_AMERICAS_SOUTH, MAP_NOMADS_ASIA, MAP_NOMADS_EARTH_EUROPE, MAP_NOMADS_EARTH_MEDITERRANEAN, MAP_NOMADS_EARTH_AFRICA, MAP_NOMADS_EARTH_ASIA, MAP_NOMADS_EARTH_OCEANIA, MAP_NOMADS_EARTH_GREENLAND, MAP_NOMADS_EARTH_ANTARCTICA)

/// Returns whether this climate removes the season restriction for ordinary crops.
/proc/field_crop_climate_waives_season(climate)
	return climate in list("jungle", "desert", "savanna")

/obj/structure/farming/plant/proc/growth()
	// Dead and display-only plants do not consume soil or own another growth wait.
	if (vstatic || stage > readyStageMax)
		return
	var/sprite_name = sprite_plant ? sprite_plant : plant
	var/turf/floor/dirt/D = get_turf(loc)
	if(!istype(D, /turf/floor/dirt/ploughed))
		water_proc() // Plant will still consume resources and respond to the climate, but will not be able to develop
		return // Stops plant growth if the soil is no longer ploughed
	else if (!vstatic && stage < 12)
		soil_nutrition_proc()
		water_proc()
		// Preserve the specific drought/storm death message and stop immediately.
		if (stage > readyStageMax)
			return
		if (stage < readyStageMin)
			icon_state = "[sprite_name]-grow[min(stage, last_growth_sprite)]"
			desc = "A young [plant] plant."
			name = "young [plant] plant"
		else if (readyHarvest())
			icon_state = "[sprite_name]-harvest"
			desc = "A ready to harvest [plant] plant."
			name = "ready [plant] plant"
		else
			icon_state = "[sprite_name]-dead"
			desc = "A dead [plant] plant."
			name = "dead [plant] plant"
		spawn(600) // 1 minute 
			if (!src || vstatic || stage > readyStageMax)
				return
			var/turf/t = null
			var/area/a = null
			var/allow_stage = FALSE
			if (src)
				t = get_turf(src)
			if (t)
				a = get_area(t)

			if (a && a.location == 0 && (istype(src, /obj/structure/farming/plant/mushroom) || istype(src, /obj/structure/farming/plant/mushroompsy)))
				allow_stage = TRUE
			else if (a)
				var/currcl = a.climate
				if (((currcl in biomes) && (field_crop_climate_waives_season(currcl) || (season in seasons))) || !field_crops_check_climate(map.ID))
					allow_stage = TRUE
			advance_stage_if_allowed(allow_stage)
			if (streamed_ground)
				outbreak_garden_minute() // weeds and slugs (outbreak/garden_pests.dm)
			growth()

// Shared stage boundary only: callers own eligibility, resources and cadence.
// Keep virtual stageGrowth dispatch and the terminal check even when paused.
/obj/structure/farming/plant/proc/advance_stage_if_allowed(allow_stage)
	if (allow_stage)
		stageGrowth()
	if (stage > readyStageMax)
		set_dead()

/obj/structure/farming/plant/proc/stageGrowth()
	// Ripeness does not expire. The normal field tick still checks weather and water.
	if (stage >= readyStageMin)
		return
	// A wilted crop grows at a third of its pace (crop_watering.dm).
	if (crop_wilting_holds_growth())
		return
	var/grows = FALSE
	if(plant_nutrition > 80) // Good soil, keep growing
		grows = TRUE
	else if (plant_nutrition >= 40 && prob(plant_nutrition))
		grows = TRUE
	else if (plant_nutrition > 0 && plant_nutrition < 40 && prob(40))
		grows = TRUE
	else if(prob(20))
		grows = TRUE
	if (!grows)
		return
	stage += 1

/obj/structure/farming/plant/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (crop_genetics_tool(W, user)) // pollinating brush, breeder's notebook (crop_genetics.dm)
		return
	if (istype(W, /obj/item/weapon/material/hatchet) || istype(W, /obj/item/weapon/attachment/bayonet) || istype(W, /obj/item/weapon/material/kitchen/utensil/knife) || istype(W, /obj/item/weapon/material/scythe))
		if (stage < readyStageMin) // destroy
			to_chat(user, SPAN_WARNING("You uproot the [name]."))
			qdel(src)
		else if (readyHarvest()) // harvest
			// A skilled farmer saves more seed and gathers more crop.
			var/bonus = harvest_skill_user_bonus(user, "farming")
			// Seed selection and bred yield (crop_genetics.dm).
			crop_genetics_harvest(user, bonus)
			spawn_seeds(bonus)
			spawn_produce(bonus)
			crop_gene_extra_yield()
			to_chat(user, SPAN_NOTICE("You [harvest_verb] the [name]."))
			// Book research: Soil Science feeds the plot; a harvest is field work.
			soil_node_return(user, get_turf(src))
			note_field_work(user, "harvests", 1)
			if (ishuman(user))
				var/mob/living/human/H = user
				H.adaptStat("farming", 1, type)
			qdel(src)
		else // destroy
			to_chat(user, SPAN_WARNING("You uproot the dead [name]."))
			qdel(src)

/obj/structure/farming/plant/proc/soil_nutrition_proc()
	var/turf/floor/dirt/D = get_turf(loc)
	var/nutrition_consumed = 3
	D.soil_nutrition -= nutrition_consumed // Plant eats nutrition from the soil
	if(D.soil_nutrition < D.min_soil_nutrition)
		D.soil_nutrition = D.min_soil_nutrition // Cap soil nutrition at mininum possible
	if (!D.soil_recovery_index)
		D.soil_recovery_schedule() // Depleted soil joins the shared recovery registry
	src.plant_nutrition = crop_gene_nutrition(D.soil_nutrition) // bred vigour (crop_genetics.dm)

// Helper function to set plant to dead
/obj/structure/farming/plant/proc/set_dead(type = "dead")
    stage = 11
    icon_state = "[sprite_plant ? sprite_plant : plant]-dead"
    desc = "A " + type + " [plant] plant."
    name = type + " [plant] plant"

/// Liquid fresh water, including filled irrigation, keeps crops watered within two tiles; a well within three.
/proc/farming_has_freshwater(turf/plot)
	if (!plot)
		return FALSE
	if (crop_well_waters(plot))
		return TRUE
	return farming_surface_freshwater(plot)

/// Returns TRUE when liquid fresh water or a filled irrigation channel lies within two tiles of plot.
/proc/farming_surface_freshwater(turf/plot)
	if (!plot)
		return FALSE
	for (var/turf/floor/source in range(2, plot))
		if (source.salty || istype(source, /turf/floor/beach/water/coastwater))
			continue
		if (is_liquid_water(source) || (source.flooded && (source.irrigation || istype(source, /turf/floor/trench/flooded))))
			return TRUE
	return FALSE

/obj/structure/farming/plant/proc/water_proc()
	// Exit early if the plant is a mushroom
	if (istype(src, /obj/structure/farming/plant/mushroom) || istype(src, /obj/structure/farming/plant/mushroompsy))
		return

	// Night frost (crop_frost.dm): nips a tender crop back, or kills it.
	if (frost_plant_step())
		return

	// Hail (crop_frost.dm): beats a growing crop back.
	hail_plant_step()

	// River floodwater (flood_effects.dm): waters, drowns, or leaves silt.
	if (flood_plant_step())
		return

	// Blight (crop_genetics.dm): a blighted crop spreads it and wastes away.
	if (crop_blight_step())
		return

	// Storms can still kill a plant even when its soil has enough water.
	var/area/A = get_area(loc)
	if (!A)
		return
	var/falling = weather_look_at(src)
	if (falling == "snow_storm" && !winter_hardy)
		set_dead("frozen")
		return
	if (falling == "sandstorm")
		set_dead("destroyed")
		return

	// Open fresh water or a filled channel within two tiles waters the crop for nothing.
	if (farming_surface_freshwater(get_turf(src)))
		water = max_water
		return

	// Rain counts as a full watering.
	if (findtext(falling, "rain") || falling == "monsoon")
		water = max_water
		return

	// A well within three tiles waters it out of the water the well holds (crop_watering.dm).
	if (crop_well_step(A.climate))
		water = max_water
		return

	// A full watering lasts a season; dry lands, dry seasons and heat waves need more (crop_watering.dm).
	var/water_before = water
	water = max(0, water - crop_water_drain(A.climate))
	water += crop_gene_water_saved(water_before - water) // bred hardiness (crop_genetics.dm)

	// A thirsty plant wilts: it grows slowly and loses harvest, but does not die.
	if (water <= 0)
		crop_thirst_step()

/obj/structure/farming/plant/proc/farming_diagnostics(farming_skill)
	var/list/messages = list()
	if (vstatic)
		return messages
	if (stage > readyStageMax)
		if (farming_skill >= 1.3)
			messages += "This plant is dead and cannot be harvested. Uproot it before replanting."
		return messages
	if (farming_skill >= 1.6 && farming_skill < 2.2)
		if (max_water)
			var/water_desc = "healthy"
			if (crop_wilted())
				water_desc = "wilted"
			else if (water/max_water < 0.66)
				water_desc = "dry"
			messages += "\The [src] seems <b>[water_desc]</b>."
		else
			messages += "This crop does not need watering."
		if (plant_nutrition <= 0)
			messages += "The soil is exhausted; growth may be slow."
		else if (plant_nutrition < 40)
			messages += "The soil is poor; growth may be slow."
		else if (plant_nutrition <= 80)
			messages += "The soil has some nutrients; growth may be slow."
	else if (farming_skill >= 2.2)
		if (max_water)
			messages += "[src]'s water level is at <b>[round(water)]/[max_water]</b>."
		else
			messages += "This crop does not need watering."
		messages += "[src]'s nutrition level is at <b>[plant_nutrition]/[max_plant_nutrition]</b>."
	if (farming_skill >= 1.3 && plant_nutrition > 80)
		messages += "The plant is well nourished and may give extra crops."
	if (pest_proof)
		messages += "It has been sprayed against pests."
	messages += crop_strain_lines(src, farming_skill)
	return messages

/obj/structure/farming/plant/examine(mob/user)
	..(user)
	if (ishuman(user))
		var/mob/living/human/H = user
		if (!vstatic && !wild && max_water && stage <= readyStageMax && farming_has_freshwater(get_turf(src)))
			to_chat(H, SPAN_NOTICE("Nearby fresh water keeps this plant watered."))
		for (var/message in crop_thirst_lines() + outbreak_garden_lines())
			to_chat(H, message)
		for (var/message in farming_diagnostics(H.getStatCoeff("farming")))
			to_chat(user, message)
