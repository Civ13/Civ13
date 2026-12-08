// Native probe for character recognition (code/modules/recognition): appearance
// names, learning names from speech and the shorthand, fading, newest-wins
// merging, masks, travel and the memory cap.
// Run: python3 tests/ecology_spawning/run_linux.py . tests/recognition/probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/recognition_probe/New()
	return
var/recognition_probe_failures = 0
var/recognition_probe_runtime_error = FALSE
/proc/recognition_probe_check(condition, label)
	if (!condition)
		recognition_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	recognition_probe_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/recognition_probe
		Master.start_timer_loop()
		recognition_probe_checks()
	catch(var/exception/e)
		recognition_probe_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = recognition_probe_failures, "runtime_error" = recognition_probe_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/recognition_probe_body(x, name, gender, list/hair, style, beard, list/clothes)
	var/mob/living/human/H = new /mob/living/human(locate(x, 5, 1))
	sleep(2)
	H.gender = gender
	H.real_name = name
	H.name = name
	H.r_hair = hair[1]
	H.g_hair = hair[2]
	H.b_hair = hair[3]
	H.r_facial = hair[1]
	H.g_facial = hair[2]
	H.b_facial = hair[3]
	H.h_style = style
	H.h_growth = 3
	H.f_style = beard
	H.f_growth = beard == "Shaved" ? 0 : 3
	for (var/slot in clothes)
		var/path = clothes[slot]
		H.equip_to_slot_or_del(new path(H), text2num(slot))
	H.update_hair()
	H.regenerate_icons()
	return H

/proc/recognition_probe_checks()
	var/mob/living/human/bob = recognition_probe_body(3, "Bob Hart", MALE, list(40, 34, 30), "Mohawk", "Full Beard",
		list("[slot_w_uniform]" = /obj/item/clothing/under/medieval/red, "[slot_shoes]" = /obj/item/clothing/shoes/leather))
	var/mob/living/human/ann = recognition_probe_body(5, "Ann Brook", FEMALE, list(190, 150, 70), "Shoulder-length Hair", "Shaved",
		list("[slot_w_uniform]" = /obj/item/clothing/under/medieval/blue, "[slot_shoes]" = /obj/item/clothing/shoes/leather))
	bob.age = 65
	ann.age = 22

	// Round worlds keep real names.
	map.persistence = FALSE
	recognition_probe_check(!names_masked() && ann.known_name_of(bob) == "Bob Hart", "round worlds show real names")
	recognition_probe_check(isnull(bob.spoken_introduction("My name is Bob")), "round worlds learn nothing from introductions")
	recognition_probe_check(bob.fill_name_shorthand("I am \[name], call me \[FN] \[ln].") == "I am Bob Hart, call me Bob Hart.", "the shorthand fills in the speaker's own name")

	map.persistence = TRUE
	bob.name = bob.appearance_name()
	ann.name = ann.appearance_name()
	recognition_probe_check(bob.name == "old bearded man in a red tunic" || findtext(bob.name, "old bearded man") == 1, "appearance name reads [bob.name]")
	recognition_probe_check(findtext(ann.name, "young ") == 1 && findtext(ann.name, "-haired woman"), "appearance name reads [ann.name]")
	recognition_probe_check(ann.known_name_of(bob) == "the [bob.name]" && ann.known_name_of(bob, FALSE) == bob.name, "a stranger is known only by appearance")
	recognition_probe_check(bob.known_name_of(bob) == "Bob Hart", "everyone knows their own name")
	recognition_probe_check(ann.voice_name_of(bob) == "an unknown man's voice", "an unknown voice on the radio")
	recognition_probe_check(!findtext(ann.recognize_in("[bob.name] waves.", list(bob)), "Bob"), "a stranger's line keeps the appearance")

	// Introductions in speech.
	var/list/intro = bob.spoken_introduction("Hello, my name is Bob. Nice day.")
	recognition_probe_check(intro && intro["f"] == "Bob" && intro.len == 1, "'my name is Bob' introduces a first name")
	intro = bob.spoken_introduction("I'm Bob Hart!")
	recognition_probe_check(intro && intro["n"] == "Bob Hart", "'I'm Bob Hart' introduces a full name")
	recognition_probe_check(isnull(bob.spoken_introduction("I'm hungry")) && isnull(bob.spoken_introduction("I'm Fine, thanks")), "'I'm' with anything but their own name is not an introduction")
	intro = bob.spoken_introduction("Call me Ghost.")
	recognition_probe_check(intro && intro["f"] == "Ghost", "'call me' takes any name, so aliases work")
	recognition_probe_check(isnull(bob.spoken_introduction("my name is <b>x</b>")) && isnull(bob.spoken_introduction("my name is bob")), "only capitalised plain names count")
	intro = bob.spoken_introduction("They know me, \[fn].")
	recognition_probe_check(intro && intro["f"] == "Bob", "\[fn] always introduces the first name")
	intro = bob.spoken_introduction("\[ln] is the name")
	recognition_probe_check(intro && intro["l"] == "Hart", "\[ln] introduces the last name")
	recognition_probe_check(isnull(bob.spoken_introduction("Seamy name is Bob")), "the phrase must start a word")

	// Learning and recalling.
	recognition_probe_check(ann.learn_name(bob, "f", "Bob") && ann.known_name_of(bob) == "Bob", "a learned first name is shown")
	recognition_probe_check(ann.recognize_in("The [bob.name] waves at the [bob.name].", list(bob)) == "Bob waves at Bob.", "lines about a known person use their name")
	ann.learn_name(bob, "l", "Hart")
	recognition_probe_check(ann.known_name_of(bob) == "Bob Hart", "first and last name combine")
	recognition_probe_check(ann.voice_name_of(bob) == "Bob Hart", "a known voice on the radio")
	recognition_probe_check(!ann.learn_name(bob, "f", "<i>x</i>") && ann.known_name_of(bob) == "Bob Hart", "markup is never learned")
	bob.title = "Sir"
	recognition_probe_check(ann.known_name_of(bob) == "Sir Bob Hart", "titles show with a known name")
	bob.title = ""
	recognition_probe_check(!bob.learn_name(bob, "f", "Robert"), "nobody learns their own name")

	// Masks hide the face.
	var/obj/item/clothing/mask/balaclava/mask = new(bob)
	bob.equip_to_slot_or_del(mask, slot_wear_mask)
	bob.name = bob.appearance_name()
	recognition_probe_check(bob.face_hidden() && findtext(bob.name, "masked") == 1, "a masked face reads [bob.name]")
	recognition_probe_check(ann.known_name_of(bob) == "the [bob.name]" && ann.recalled_name_of(bob) == "Bob Hart", "a masked friend is not known by face, but their voice still is")
	// Watching a friend mask up keeps knowing them; a mask put on out of sight hides them again.
	bob.recognition_face_changed(TRUE)
	ann.acquaintance_entry(bob)["m"] = bob.mask_event
	recognition_probe_check(ann.known_name_of(bob) == "Bob Hart" && ann.recognize_in("[bob.name] waves.", list(bob)) == "Bob Hart waves.", "a mask put on in front of a friend hides nothing")
	bob.mask_event = "remaskedaway"
	recognition_probe_check(ann.known_name_of(bob) == "the [bob.name]", "a mask put on out of sight hides them again")
	var/mob/living/human/masked_traveller = new /mob/living/human(locate(10, 5, 1))
	var/list/mask_record = list()
	bob.region_travel_pack_recognition(mask_record)
	masked_traveller.region_travel_restore_recognition(json_decode(json_encode(mask_record)))
	recognition_probe_check(masked_traveller.mask_event == bob.mask_event && masked_traveller.face_was_hidden, "the masking travels with the body")
	bob.u_equip(mask)
	qdel(mask)
	bob.name = bob.appearance_name()

	// Fading, and a close look bringing it back.
	var/list/entry = ann.acquaintance_entry(bob)
	entry["s"] = recognition_now() - RECOGNITION_FADE_TIME - 60
	recognition_probe_check(isnull(ann.recalled_name_of(bob)) && ann.known_name_of(bob) == "the [bob.name]", "a name unseen for two weeks fades")
	ann.refresh_sighting(bob)
	recognition_probe_check(isnull(ann.recalled_name_of(bob)), "a glance does not bring a faded name back")
	ann.note_seen(bob, TRUE)
	recognition_probe_check(ann.recalled_name_of(bob) == "Bob Hart", "a close look brings it back")

	// Newest wins when merging a record.
	var/token = bob.get_identity_token()
	var/now = recognition_now()
	ann.recognition_merge(token, list("n" = "Robert Hart", "nt" = now - 1440))
	recognition_probe_check(ann.known_name_of(bob) == "Bob Hart", "an older record does not overwrite a newer memory")
	ann.recognition_merge(token, list("n" = "Robert Hart", "nt" = now + 1440))
	recognition_probe_check(ann.known_name_of(bob) == "Robert Hart", "a newer record updates the memory")
	recognition_probe_check(token == bob.get_identity_token() && recognition_token_valid(token), "the identity token is stable")

	// Travel keeps the token and the memory; malformed entries are dropped.
	var/list/P = list()
	ann.acquaintances["bogus<token>"] = list("f" = "X", "ft" = 1)
	ann.acquaintances["abcdefgh12"] = list("f" = "<script>", "ft" = 1)
	ann.region_travel_pack_recognition(P)
	var/list/carried = json_decode(json_encode(P))
	var/mob/living/human/arrival = new /mob/living/human(locate(9, 5, 1))
	arrival.region_travel_restore_recognition(carried)
	recognition_probe_check(arrival.identity_token == ann.identity_token && arrival.recalled_name_of(bob) == "Robert Hart", "the token and memory travel")
	recognition_probe_check(!("bogus<token>" in arrival.acquaintances) && !("abcdefgh12" in arrival.acquaintances), "malformed entries do not travel")
	arrival.region_travel_restore_recognition(list("acquaintances" = "junk", "identity" = 5))
	recognition_probe_check(isnull(arrival.acquaintances), "a junk record is cleaned, never refused")

	// The memory stays bounded, dropping nameless strangers first.
	for (var/i in 1 to RECOGNITION_MEMORY_MAX + 5)
		ann.acquaintances["stranger[1000 + i]x"] = list("s" = now + i)
	ann.prune_acquaintances()
	recognition_probe_check(ann.acquaintances.len == RECOGNITION_MEMORY_MAX && ann.acquaintance_entry(bob), "memory is capped and keeps named people")

	// Voices from another land are named only if already known by that exact name.
	recognition_probe_check(ann.remote_voice_name("Robert Hart") == "Robert Hart" && ann.remote_voice_name("Ann Brook") == "an unknown voice", "relayed radio names only voices already known")
	recognition_probe_check(bob.karma_seen(ann)["name"] == "Robert Hart" && findtext(ann.karma_seen(bob)["name"], "woman"), "Remember saves the name as the giver knows them")

	// Tags hold weak references only, are reused per thing, capped and dropped when the thing goes.
	var/datum/reference_tags/tags = new /datum/reference_tags(null)
	var/obj/item/weapon/rifle = new /obj/item/weapon(locate(4, 4, 1))
	rifle.name = "rifle"
	var/first_tag = tags.tag_for(rifle)
	recognition_probe_check(first_tag == "R1" && tags.tag_for(rifle) == "R1" && tags.resolve("R1") == rifle && tags.holds(rifle), "a thing keeps one tag")
	for (var/i in 1 to 35)
		tags.tag_for(new /obj/item/weapon(locate(4, 4, 1)))
	recognition_probe_check(length(tags.tags) == 30, "a client holds at most 30 tags")
	var/obj/item/weapon/doomed = new /obj/item/weapon(locate(4, 4, 1))
	var/doomed_tag = tags.tag_for(doomed)
	qdel(doomed)
	recognition_probe_check(isnull(tags.resolve(doomed_tag)), "a deleted thing's tag resolves to nothing")
	var/list/said = list("R1" = WEAKREF(rifle))
	recognition_probe_check(ann.hear_references("Take \[R1] now.", said, TRUE) == "Take the rifle now.", "a hearer with no client reads the plain name")
	recognition_probe_check(ann.hear_references("Take \[R1] now.", list("R1" = null), TRUE) == "Take that now.", "a lost tag reads as 'that'")

	// Remembering things lasts; the memory travels and can be forgotten.
	ann.note_thing(rifle, "Grandpa's rifle")
	recognition_probe_check(ann.remembers_thing(rifle) && findtext(ann.remembered_thing_text(rifle), "Grandpa's rifle") && recognition_token_valid(rifle.memory_id), "a remembered thing keeps its label and a saved id")
	recognition_probe_check(!bob.remembers_thing(rifle), "only the one who remembered it knows it")
	var/list/thing_record = list()
	ann.region_travel_pack_recognition(thing_record)
	var/mob/living/human/thing_traveller = new /mob/living/human(locate(11, 5, 1))
	thing_traveller.region_travel_restore_recognition(json_decode(json_encode(thing_record)))
	recognition_probe_check(thing_traveller.remembers_thing(rifle), "remembered things travel")
	ann.remembered_things -= rifle.memory_id
	recognition_probe_check(!ann.remembers_thing(rifle), "a thing can be forgotten")

	// Forgetting.
	ann.forget_acquaintance(bob)
	recognition_probe_check(isnull(ann.acquaintance_entry(bob)) && ann.known_name_of(bob) == "the [bob.name]", "forgetting removes the person")
