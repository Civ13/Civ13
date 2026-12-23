// Only input/time and unrelated infrastructure are adapted; production bodies
// provide the consumption arithmetic, activity decision and timed action loops.
#define CONSCIOUS 0
#define UNCONSCIOUS 1
#define DEAD 2
#define TRUE 1
#define FALSE 0
#define INCAPACITATION_DEFAULT 0
#define MAP_NOMADS_DESERT "desert"
/world
	maxx = 2
	maxy = 2
	maxz = 1
	fps = 10
	hub = ""
/datum/proc/persistence_runtime_var(key)
	return key == "parent_sentinel"
/datum/progressbar
/datum/progressbar/New(mob/user, goal, atom/target)
	return
/datum/progressbar/proc/update(progress)
	return
// Mining is outside this fixture: production do_after is called only with its
// default null context. Keep its optional interface declared and fail closed if
// a future probe accidentally supplies a mining context.
/datum/pickaxe_mining_action
	var/wait_started = FALSE
	var/wait_workload = 0
	var/wait_repeat_lock = FALSE
	var/datum/progressbar/progressbar
/datum/pickaxe_mining_action/proc/claim(mob/user, atom/target)
	check(FALSE, "unexpected mining context in metabolism fixture")
	return FALSE
/datum/pickaxe_mining_action/proc/valid(mob/user, atom/target)
	check(FALSE, "unexpected mining context in metabolism fixture")
	return FALSE
// Ship crafting is likewise outside this fixture.
/datum/ship_construction
	var/obj/workpiece
/datum/ship_construction/proc/fixture_stationary(atom/target)
	check(FALSE, "unexpected ship fixture in metabolism probe")
	return FALSE
/datum/ship_construction/proc/stationary(mob/user)
	check(FALSE, "unexpected ship wait in metabolism probe")
	return FALSE
/proc/qdel(datum/D)
	del(D)
/proc/weather_heat_at(atom/A)
	return map.heat_wave
/datum/species
	var/body_temperature = 310.15
/obj/structure/bed
/obj/structure/cross
// No ground water, so no dry land: thirst follows the map and the weather alone.
/proc/groundwater_enabled()
	return FALSE
/proc/storey_of(atom/A)
	return 0
var/season = "SPRING"
/area
	var/location
	var/climate
/obj/map_metadata
	var/heat_wave = FALSE
	var/ID = "plain"
var/obj/map_metadata/map
/mob
	var/may_do_mob = TRUE
	var/may_do_after = TRUE
	var/last_movement = -1
	var/next_click = 0
	var/next_move = 0
	var/probe_incapacitated = FALSE
/mob/proc/get_active_hand()
	return null
/mob/proc/incapacitated(flags = 0)
	return probe_incapacitated
/mob/living/human
	var/nutrition = 100
	var/max_nutrition = 600
	var/calories = 100
	var/water = 100
	var/stat = CONSCIOUS
	var/inducedSSD = FALSE
	var/obj/buckled
	var/orc = FALSE
	var/goblin = FALSE
	var/crab = FALSE
	var/gorillaman = FALSE
	var/droid = FALSE
	var/exercise_equipment = null
	var/probe_clock = 1000
	var/probe_inactivity = 1000
	var/list/probe_traits = list()
	var/bodytemperature = 310.15
	var/datum/species/species = new
	var/probe_workload = 2
/mob/living/human/proc/find_trait(trait)
	return trait in probe_traits
/mob/living/human/proc/trait_food_mult()
	return 1
/mob/living/human/proc/home_rest_hunger_mult()
	return 1 // Home comforts are not set in this fixture.
// Nor are faction wards or divine favour.
/mob/living/human/proc/justice_ward_hunger_m()
	return 1
/mob/living/human/proc/divine_favour_hunger_m()
	return 1
// Item and target classification is a separate type table (survival_workload.dm).
/mob/living/human/proc/survival_workload_for(atom/target)
	return probe_workload
/mob/living/human/probe
	var/probe_wait_finished = FALSE
	var/probe_wait_result
/mob/living/human/probe/survival_metabolism_time()
	return probe_clock
/mob/living/human/probe/survival_input_inactivity()
	return probe_inactivity
/proc/check(condition, label)
	if (!condition)
		text2file("FAIL: [label]", "result.txt")
		shutdown()
		sleep(100) // shutdown is deferred; do not continue into unrelated assertions.
// food: points burned from the calorie store by work. stomach: points the
// stomach empties by, whatever the work (docs/calories.md).
/proc/consume(mob/living/human/H, food, drink, label, stomach = 0.5)
	H.calories = 100
	H.nutrition = 100
	H.water = 100
	H.probe_consume()
	check(abs((100 - H.calories) / KCAL_PER_FOOD_POINT - food) < 0.00003, "[label] food")
	check(abs((100 - H.nutrition) - stomach) < 0.00003, "[label] stomach")
	check(abs((100 - H.water) - drink) < 0.00003, "[label] water")
/world/Error(exception/E)
	text2file("ERROR: [E]", "result.txt")
	world.log << "runtime error: [E]"
	shutdown()
/world/New()
	world.OpenPort("none")
	map = new
	var/mob/living/human/probe/H = new(locate(1,1,1))
	consume(H, 0.05184, 0.05184, "awake resting")
	H.probe_clock = 1599
	consume(H, 0.05184, 0.05184, "before idle threshold")
	H.probe_clock = 1600
	consume(H, 0.005184, 0.005184, "idle ordinary")
	map.heat_wave = TRUE
	consume(H, 0.005184, 0.0114048, "idle heat")
	H.probe_inactivity = 0
	consume(H, 0.05184, 0.114048, "input reengagement heat")
	map.heat_wave = FALSE
	map.ID = MAP_NOMADS_DESERT
	consume(H, 0.05184, 0.114048, "resting desert")
	map.ID = "plain"
	H.probe_inactivity = 10000
	H.probe_clock += 600
	H.last_movement = H.probe_clock
	consume(H, 0.0864, 0.0864, "movement reengagement")
	H.bodytemperature = 304
	consume(H, 0.11232, 0.0864, "walking chilled")
	H.bodytemperature = 290
	consume(H, 0.13824, 0.0864, "walking cold")
	H.bodytemperature = 314
	consume(H, 0.0864, 0.1296, "walking overheated")
	H.bodytemperature = 310.15
	H.probe_clock += 600
	H.next_click = H.probe_clock + 1
	consume(H, 0.05184, 0.05184, "stationary combat click")
	H.probe_clock += 600
	H.next_move = H.probe_clock + 50
	consume(H, 0.0864, 0.0864, "combat cooldown")
	H.next_move = 0
	H.probe_clock += 600
	consume(H, 0.005184, 0.005184, "idle after cooldown")
	H.probe_traits = list("Gigantism")
	consume(H, 0.0072576, 0.005184, "idle gigantism", 0.7)
	H.probe_traits = list("Dwarfism")
	consume(H, 0.0041472, 0.005184, "idle dwarfism", 0.4)
	H.probe_traits = list()
	H.crab = TRUE
	consume(H, 0.0041472, 0.01296, "idle crab", 0.4)
	H.crab = FALSE
	H.orc = TRUE
	consume(H, 0.007776, 0.005184, "idle orc", 0.75)
	H.orc = FALSE
	H.goblin = TRUE
	consume(H, 0.0041472, 0.005184, "idle goblin", 0.4)
	H.goblin = FALSE
	H.gorillaman = TRUE
	consume(H, 0.005184, 0.0010368, "idle gorilla")
	H.gorillaman = FALSE
	H.droid = TRUE
	consume(H, 0, 0, "idle droid", 0)
	H.droid = FALSE
	H.buckled = new /obj/structure/cross
	consume(H, 0.007776, 0.02592, "idle cross", 0.75)
	H.buckled = new /obj/structure/bed
	H.stat = UNCONSCIOUS
	consume(H, 0, 0.0032, "bed sleep", 0.0208333)
	H.buckled = null
	consume(H, 0, 0.0032, "asleep off a bed", 0.0208333)
	map.heat_wave = TRUE
	consume(H, 0, 0.0032, "asleep in heat", 0.0208333)
	H.inducedSSD = TRUE
	consume(H, 0, 0, "SSD", 0)
	H.inducedSSD = FALSE
	H.stat = DEAD
	consume(H, 0, 0, "dead", 0)
	map.heat_wave = FALSE
	H.stat = CONSCIOUS
	H.probe_inactivity = -1
	consume(H, 0.05184, 0.05184, "no client")
	H.probe_inactivity = 10000
	H.probe_clock = 0
	consume(H, 0.05184, 0.05184, "clock reset")
	H.last_movement = -1
	H.next_click = 0
	H.probe_clock += 600
	consume(H, 0.005184, 0.005184, "idle before action")
	spawn(0)
		do_after(H, 5, progress = FALSE, check_for_repeats = FALSE)
	sleep(1)
	H.probe_clock += 1000
	consume(H, 0.0864, 0.0864, "stationary unrestricted action")
	check(H.survival_actions == 1, "timed action ownership")
	check(H.survival_current_workload() == 2, "ordinary action workload")
	sleep(6)
	check(H.survival_actions == 0, "completed action releases ownership")
	check(H.survival_current_workload() == 0, "completed action releases workload")
	consume(H, 0.05184, 0.05184, "completed action grace")
	probe_overlapping_work(H)
	probe_repeat_lock(H)

	H.probe_workload = 2
	H.probe_clock += 600
	spawn(0)
		do_after(H, 6, progress = FALSE, check_for_repeats = FALSE)
	spawn(0)
		do_after(H, 3, progress = FALSE, check_for_repeats = FALSE)
	sleep(1)
	check(H.survival_actions == 2, "overlapping action count")
	sleep(3)
	check(H.survival_actions == 1, "short action preserves longer action")
	sleep(4)
	check(H.survival_actions == 0, "overlapping actions finish")
	H.probe_incapacitated = TRUE
	do_after(H, 5, progress = FALSE)
	check(H.survival_actions == 0, "cancelled action releases ownership")
	H.probe_incapacitated = FALSE
	spawn(0)
		do_mob(H, H, 3, progress = FALSE)
	sleep(1)
	check(H.survival_actions == 1, "do_mob starts activity")
	sleep(4)
	check(H.survival_actions == 0, "do_mob finishes activity")
	check(H.persistence_runtime_var("survival_rest_since"), "runtime clock exclusion")
	check(H.persistence_runtime_var("survival_actions"), "runtime actions exclusion")
	check(H.persistence_runtime_var("survival_workload"), "legacy runtime workload exclusion")
	check(H.persistence_runtime_var("survival_ordinary_actions"), "runtime ordinary actions exclusion")
	check(H.persistence_runtime_var("survival_heavy_actions"), "runtime heavy actions exclusion")
	check(H.persistence_runtime_var("exercise_equipment"), "existing exclusion retained")
	check(H.persistence_runtime_var("parent_sentinel"), "parent exclusion retained")
	check(!H.persistence_runtime_var("nutrition"), "durable nutrition retained")
	text2file("PASS: idle metabolism, workload, climate, reengagement, heat, bed, floor sleep, SSD, traits, actions and exclusions", "result.txt")
	shutdown()
// This extracted metabolism fixture has no agent control or delegated actions.
/proc/agent_handover_in_progress(mob/user)
	return null
/datum/agent_character/var/queue_generation
/datum/agent_character/proc/handover_current(generation, force)
	CRASH("The metabolism fixture has no delegated action")
