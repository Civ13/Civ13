// python3 tests/ecology_spawning/run_linux.py . tests/repeat_click_payment/roulette_input_probe.dm 180
// Select Number takes the pending choice. With no second answer, the production
// headless prompt accepts the same Cancel entry offered as the player's default.
/world
	hub = ""
	hub_password = ""
	maxx = 5
	maxy = 5
	maxz = 1
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/roulette_prompt_runtimes = FALSE
var/roulette_prompt_failures = 0
/world/Error(exception/e)
	roulette_prompt_runtimes = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/mob/living/human/roulette_fixture/New()
	return

/proc/roulette_prompt_check(condition, label)
	if (!condition)
		roulette_prompt_failures++
	world.log << "[condition ? "PASS" : "FAIL"] [label]"

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	var/turf/spot = locate(3, 3, 1)
	var/mob/living/human/roulette_fixture/player = new(spot)
	var/datum/agent_character/answers = new
	agent_characters[player] = answers
	var/obj/structure/roulette/table = new(spot)
	var/obj/item/weapon/roulette/chip/chip = new(player)
	chip.value = 5
	answers.pending_choice_until = world.time + 300
	answers.pending_choice = "Cancel"
	table.attackby(chip, player)
	roulette_prompt_check(!table.current_bets.len && !QDELETED(chip) && chip.loc == player, "Cancel at first menu keeps chip")
	answers.pending_choice = "Select Number"
	table.attackby(chip, player)
	roulette_prompt_check(!table.current_bets.len, "Cancel at number menu adds no entry")
	roulette_prompt_check(!QDELETED(chip) && chip.loc == player, "Cancel at number menu keeps chip")
	var/obj/structure/roulette/control = new(spot)
	chip = new(player)
	chip.value = 4
	answers.pending_choice = "Zero"
	control.attackby(chip, player)
	var/list/entry = control.current_bets.len ? control.current_bets[1] : null
	roulette_prompt_check(entry && entry[1] == player && entry[2] == "0" && entry[3] == 4, "choosing Zero records correct number and value")
	var/obj/item/weapon/roulette/chip/red_chip = new(player)
	red_chip.value = 3
	answers.pending_choice = "Red"
	control.attackby(red_chip, player)
	var/list/second = control.current_bets.len == 2 ? control.current_bets[2] : null
	roulette_prompt_check(second && second[1] == player && second[2] == "red" && second[3] == 3, "choosing Red adds one correct entry")
	var/obj/item/weapon/roulette/chip/held = new(player)
	answers.pending_choice = "Select Number"
	control.attackby(held, player)
	roulette_prompt_check(control.current_bets.len == 2 && control.current_bets[1] == entry && control.current_bets[2] == second, "Cancel leaves previous entries alone")
	text2file(json_encode(list("failures" = roulette_prompt_failures, "runtime_error" = roulette_prompt_runtimes)), "result.json")
	del(world)
