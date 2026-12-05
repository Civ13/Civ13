// Headless regression for the symptoms emitted by handle_pain().
/world
	hub = ""
	hub_password = ""
	maxx = 3
	maxy = 3
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/pc_failures = 0
var/pc_runtime_error = FALSE
/proc/pc_check(condition, label)
	if (!condition)
		pc_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	pc_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/mob/living/human/pc_tester
	var/list/notices = list()

/mob/living/human/pc_tester/New()
	return

/mob/living/human/pc_tester/custom_pain(message, power = 0, force = FALSE, obj/item/organ/external/affecting, nohalloss = FALSE, flash_pain = 0)
	if (istext(message))
		notices |= message

/mob/living/human/pc_tester/proc/has_notice(fragment)
	for (var/message in notices)
		if (findtext(message, fragment))
			return TRUE
	return FALSE

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		pc_cases()
	catch(var/exception/e)
		pc_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = pc_failures, "runtime_error" = pc_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/pc_cases()
	var/mob/living/human/pc_tester/H = new(locate(2, 2, 1))
	H.species = new /datum/species/human
	var/obj/item/organ/external/chest/chest = new
	var/obj/item/organ/living_tissue = new
	var/obj/item/organ/dead_tissue = new
	living_tissue.parent_organ = "chest"
	living_tissue.organ_tag = "lungs"
	living_tissue.damage = 11
	dead_tissue.parent_organ = "chest"
	dead_tissue.organ_tag = "heart"
	dead_tissue.damage = 60
	dead_tissue.status = ORGAN_DEAD
	chest.internal_organs = list(living_tissue, dead_tissue)
	H.organs = list(chest)
	H.organs_by_name = list("chest" = chest)
	H.internal_organs = list(living_tissue, dead_tissue)
	pc_check(!chest.get_damage() && chest.internal_ache_damage() == 11, "one injured living organ aches despite no visible wound")
	// Sample far more turns than the lowest real symptom chance needs.
	for (var/i in 1 to 2000)
		H.handle_pain()
	pc_check(H.has_notice("deep ache beneath your ribs") && !H.has_notice("breastbone") && !H.has_notice("lungs"), "chest pain gives a location without naming the organ or reporting dead tissue")
	pc_check(!H.has_notice("hurts badly"), "internal injury is not reported as whole-body sickness")
	H.notices.Cut()
	living_tissue.damage = 0
	for (var/i in 1 to 2000)
		H.handle_pain()
	pc_check(!length(H.notices) && !chest.internal_ache_damage(), "recovered or dead tissue cannot keep the ache going")
	chest.burn_dam = 12
	for (var/i in 1 to 2000)
		H.handle_pain()
	pc_check(H.has_notice("burns.") && !H.has_notice("deep ache"), "a surface burn keeps its ordinary explanation")
	H.notices.Cut()
	chest.burn_dam = 0
	var/obj/item/organ/external/groin/abdomen = new
	var/obj/item/organ/abdominal_tissue = new
	abdominal_tissue.organ_tag = "liver"
	abdominal_tissue.parent_organ = "groin"
	abdominal_tissue.damage = 25
	abdomen.internal_organs = list(abdominal_tissue)
	H.organs += abdomen
	H.organs_by_name["groin"] = abdomen
	H.internal_organs += abdominal_tissue
	for (var/i in 1 to 2000)
		H.handle_pain()
	pc_check(H.has_notice("deep ache under your right ribs") && !H.has_notice("lower body") && !H.has_notice("liver"), "abdominal pain gives a more specific location without a diagnosis")
	abdominal_tissue.organ_tag = "unmapped"
	pc_check(abdomen.internal_ache_location() == "in your lower abdomen", "unmapped organs still give a useful location")
	abdominal_tissue.damage = 0
	H.notices.Cut()
	H.toxloss = 35
	for (var/i in 1 to 2000)
		H.handle_pain()
	pc_check(H.has_notice("whole body hurts badly") && H.has_notice("sick all over") && !H.has_notice("deep ache"), "systemic damage describes sickness, not a local injury")
