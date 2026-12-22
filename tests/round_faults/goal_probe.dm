// Headless probe of a goal on the football map. Test-only: goal_probe.py appends
// it to a temporary copy of civ13.dme with maps/special/football.dmm.
var/global/datum/round_faults_probe/round_faults_probe = new

/mob/living/human/round_faults_actor
/mob/living/human/round_faults_actor/ssd_check()
	return FALSE

/datum/round_faults_probe
	var/list/checks = list()
	var/list/failures = list()
	var/refuse = FALSE

/obj/map_metadata/football/goal_return_points()
	return round_faults_probe.refuse ? null : ..()

/datum/round_faults_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	spawn(10)
		drive()

/// Records check name, passed when problem is empty.
/datum/round_faults_probe/proc/report(name, problem, list/details)
	if (problem)
		failures += "[name]: [problem]"
	else
		checks += list(list("check" = name, "details" = details))
	world.log << "[problem ? "FAIL" : "PASS"] [name] [problem] [json_encode(details)]"

/datum/round_faults_probe/proc/goals()
	var/obj/map_metadata/football/MF = map
	. = 0
	for (var/name in MF.teams)
		. += MF.teams[name][2]

/// The ball lies on goal, counted once and out of everyone's reach, then goes back to a ball spot.
/datum/round_faults_probe/proc/check_goal(name, obj/item/football/FB, obj/effect/step_trigger/goal/goal, mob/living/human/H, before)
	var/list/problems = list()
	if (FB.loc != goal.loc)
		problems += "the ball is at [FB.x],[FB.y], not in the net at [goal.x],[goal.y]"
	if (goals() != before + 1)
		problems += "[goals() - before] goals counted"
	H.forceMove(goal.loc)
	FB.Crossed(H)
	H.football_bump(FB)
	H.football_hitby(FB)
	goal.Trigger(FB)
	if (H.football || FB.owner)
		problems += "a player took the ball out of the net"
	if (goals() != before + 1)
		problems += "the ball counted again in the net"
	sleep(30)
	if (!(FB.loc in latejoin_turfs["football"]))
		problems += "the ball is not back on its spot but at [FB.x],[FB.y]"
	if (FB.in_net)
		problems += "the ball is still out of play"
	report(name, jointext(problems, "; "), null)

/datum/round_faults_probe/proc/play()
	var/until = world.time + 6000
	while (!(ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME))
		if (world.time > until)
			throw EXCEPTION("the ticker never became ready")
		sleep(5)
	ticker.admin_started = TRUE
	ticker.pregame_timeleft = min(ticker.pregame_timeleft, 1)
	until = world.time + 3000
	while (ticker.current_state != GAME_STATE_PLAYING)
		if (world.time > until)
			throw EXCEPTION("the round did not start")
		sleep(5)
	sleep(20)
	var/obj/item/football/FB = locate() in world
	var/obj/effect/step_trigger/goal/red/goal = locate() in world
	if (!FB || !goal)
		throw EXCEPTION("no ball or no goal")
	var/turf/front = locate(goal.x + 4, goal.y, goal.z)
	var/mob/living/human/round_faults_actor/H = new(front)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/football(H), slot_shoes)
	// Kicked from four tiles out.
	var/before = goals()
	FB.forceMove(front)
	FB.throw_at(goal.loc, FB.throw_range, FB.throw_speed, H)
	sleep(12)
	check_goal("kicked goal", FB, goal, H, before)
	// Walked over the line.
	H.forceMove(get_step(goal, EAST))
	FB.forceMove(H.loc)
	SET_WEAK_ON(FB, owner, H)
	SET_WEAK_ON(H, football, FB)
	before = goals()
	step(H, WEST)
	sleep(2)
	check_goal("dribbled goal", FB, goal, H, before)
	// While a save holds the players back the goal does not count, and a ball already in the net waits there.
	var/list/problems = list()
	refuse = TRUE
	before = goals()
	FB.forceMove(goal.loc)
	if (goals() != before || FB.in_net)
		problems += "a goal counted while nobody could go back"
	refuse = FALSE
	FB.forceMove(front)
	FB.forceMove(goal.loc)
	refuse = TRUE
	sleep(35)
	if (FB.loc != goal.loc || !FB.in_net)
		problems += "the ball left the net while it was held"
	refuse = FALSE
	sleep(15)
	if (FB.in_net || !(FB.loc in latejoin_turfs["football"]))
		problems += "the ball never went back after the save"
	report("saving", jointext(problems, "; "), null)

/datum/round_faults_probe/proc/drive()
	try
		play()
	catch (var/exception/e)
		failures += "[e.name] [e.file]:[e.line]"
	var/out = file("result.json")
	out << json_encode(list("passed" = !failures.len, "failure" = failures, "checks" = checks))
	del(world)
