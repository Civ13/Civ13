// Names on ID badges (code/modules/recognition/recognition_badges.dm) in a
// running world: a worn badge names its wearer to everyone, a face you know
// names them without it, strangers and outsiders stay nameless, and a
// persistent world never reads a name off a badge.
/obj/map_metadata/badge_fixture
	masked_names = TRUE
/obj/map_metadata/badge_fixture/New()
	return

/proc/badge_done(result)
	text2file(result, "badge_names_result.txt")
	del(world)
	sleep(1)

/proc/badge_check(condition, message)
	if (!condition)
		badge_done("FAIL: [message]")

/// A person with a mind and a key on record at x.
/proc/badge_person(name, x)
	var/mob/living/human/H = new(locate(x, 3, 1))
	H.gender = MALE
	H.name = name
	H.real_name = name
	H.age = 40
	H.equip_to_slot_or_del(new /obj/item/clothing/under/mechanic_outfit(H), slot_w_uniform) // a badge hangs on clothes
	H.ckey = "badgeprobe[ckey(name)]"
	var/datum/mind/M = new(H.key)
	M.name = name
	M.current = H
	H.mind = M
	return H

/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 6
	maxz = 1
	fps = 20
	turf = /turf

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/Topic(T, addr, master, key)
	return "Badge fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	badge_done("FAIL: runtime [e] on [e.file]:[e.line]")
/world/New()
	OpenPort("none")
	generate_gameid()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	GLOB.destroyed_event = new /decl/observ/destroyed
	GLOB.nanomanager = new /datum/nanomanager
	makeDatumRefLists()
	for (var/kind in typesof(/datum/gender))
		var/datum/gender/G = new kind
		gender_datums[G.key] = G
	map = new /obj/map_metadata/badge_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	ticker = new
	season = "SUMMER"
	movementMachine = new
	Master.start_timer_loop()
	for (var/turf/T in world)
		T.ChangeTurf(/turf/floor/plating, FALSE, FALSE)
	spawn(5)
		badge_run()

/proc/badge_run()
	badge_check(names_masked(), "a map with masked_names hides names")
	badge_check(initial(/obj/map_metadata/station_crew::masked_names) && initial(/obj/map_metadata/station_crew/extended::masked_names) && !initial(/obj/map_metadata::masked_names), "both station maps hide names and other round maps do not")
	var/datum/crew_roster/R = crew_roster_start(station_crew_departments())
	var/mob/living/human/bob = badge_person("Bob Hart", 3)
	var/mob/living/human/ann = badge_person("Ann Brook", 5)
	var/mob/living/human/cat = badge_person("Cat Moss", 7)
	R.join(ann.mind, "medical", TRUE)
	R.join(cat.mind, "security", FALSE)

	// A stranger without a badge.
	bob.name = bob.appearance_name()
	badge_check(ann.known_name_of(bob) == "the [bob.name]" && !findtext(bob.name, "Bob") && ann.voice_name_of(bob) == "an unknown man's voice", "without a badge a stranger has no name")

	// The badge a crew member gets on joining names them at once, to everyone.
	var/datum/crew_member/member = R.join(bob.mind, "engineering", FALSE)
	var/obj/item/weapon/id_badge/badge = bob.wear_id
	badge_check(istype(badge) && bob.badge_in_sight() == badge, "joining puts the badge where it is read")
	badge_check(bob.name == "Bob Hart" && ann.known_name_of(bob) == "Bob Hart" && ann.known_title_of(bob) == "Bob Hart (Engineering)", "a crew member reads as the name and department on their badge ([bob.name], [ann.known_title_of(bob)])")
	R.assign(member, "Station Engineer", "the probe")
	badge_check(ann.known_title_of(bob) == "Bob Hart (Station Engineer)", "a new post shows on the badge")
	badge_check(ann.recognition_speaker_name(bob) == "Bob Hart" && ann.voice_name_of(bob) == "Bob Hart" && bob.GetVoice() == "Bob Hart", "speech and the radio name them")
	badge_check(bob.known_title_of(bob) == "Bob Hart", "you are yourself")

	// A mask changes nothing while the badge shows.
	var/obj/item/clothing/mask/balaclava/mask = new(bob)
	bob.equip_to_slot_or_del(mask, slot_wear_mask)
	badge_check(bob.face_hidden() && ann.known_name_of(bob) == "Bob Hart" && ann.recognition_speaker_name(bob) == "Bob Hart", "a badge names its wearer behind a mask")
	badge_check(!ann.read_badge(bob), "a badge under a hidden face teaches no face")

	// Off with the badge: nobody has seen the face yet.
	bob.drop_from_inventory(badge)
	badge_check(!bob.wear_id && findtext(bob.name, "masked"), "taking the badge off shows the look at once ([bob.name])")
	badge_check(ann.known_name_of(bob) == "the [bob.name]" && ann.recognition_speaker_name(bob) == "The [bob.name]" && ann.voice_name_of(bob) == "an unknown man's voice", "a mask and no badge is a stranger")
	bob.drop_from_inventory(mask)

	// Reading a badge under a bare face is how you come to know it.
	bob.equip_to_slot_if_possible(badge, slot_wear_id, FALSE, TRUE)
	badge_check(bob.name == "Bob Hart", "putting it back on names them again")
	usr = ann
	bob.examine(ann)
	usr = null
	badge_check(ann.recalled_name_of(bob) == "Bob Hart", "a look at badge and face teaches the face")
	bob.drop_from_inventory(badge)
	badge_check(ann.known_name_of(bob) == "Bob Hart" && ann.known_title_of(bob) == "Bob Hart" && ann.voice_name_of(bob) == "Bob Hart", "someone who knows the face knows them without the badge")
	badge_check(cat.known_name_of(bob) == "the [bob.name]" && !findtext(bob.name, "Bob"), "someone who does not sees a stranger")
	badge_check(ann.recognize_in("The [bob.name] waves.", list(bob)) == "Bob Hart waves.", "lines about them use the name you know")

	// Somebody else's badge is a disguise, to friends too.
	var/obj/item/weapon/id_badge/agent/fake = new(bob.loc)
	fake.registered_name = "Dan Reed"
	fake.assignment = "Captain"
	fake.refresh_look()
	bob.equip_to_slot_if_possible(fake, slot_wear_id, FALSE, TRUE)
	badge_check(bob.name == "Dan Reed" && ann.known_title_of(bob) == "Dan Reed (Captain)" && ann.voice_name_of(bob) == "Dan Reed" && cat.recognition_speaker_name(bob) == "Dan Reed", "a false badge is believed by everyone")
	badge_check(ann.recognize_in("Dan Reed waves.", list(bob)) == "Dan Reed waves.", "lines about them keep the false name")
	ann.refresh_sighting(bob)
	badge_check(ann.recalled_name_of(bob) == "Bob Hart", "a borrowed badge does not rename a known face")
	fake.registered_name = "Eve Lane"
	fake.refresh_look()
	badge_check(bob.name == "Eve Lane" && bob.real_name == "Bob Hart" && bob.mind.name == "Bob Hart", "a rewritten badge shows at once and records keep the real name")
	badge_check(badge_signature(bob) == "Eve Lane", "a console notes the name on the badge")
	fake.registered_name = null
	fake.refresh_look()
	badge_check(ann.known_name_of(bob) == "Bob Hart" && !bob.badge_name(), "a blank badge names nobody")
	bob.drop_from_inventory(fake)
	badge_check(badge_signature(bob) == "someone without a badge", "a console notes when there is no badge")

	// A badge in a pocket or a hand is not in sight.
	bob.put_in_hands(badge)
	badge_check(badge.loc == bob && !bob.badge_name() && badge_signature(bob) == "Bob Hart", "a badge held in the hand opens consoles but names nobody")

	// Ghosts learn no more than the living.
	var/mob/observer/ghost/spook = new /mob/observer/ghost(null)
	badge_check(spook.ghost_names_masked() && spook.known_name_of(bob) == "the [bob.name]" && spook.known_title_of(cat) == "Cat Moss (Security)" && !findtext(death_notice_text(bob, spook), "Bob"), "a ghost reads badges and nothing else")

	// Raiders wear no badge: strangers to the crew, known to each other in their helmets.
	var/mob/living/human/first = badge_person("First Raider", 8)
	var/mob/living/human/second = badge_person("Second Raider", 9)
	for (var/mob/living/human/H in list(first, second))
		H.equip_to_slot_or_del(new /obj/item/clothing/mask/balaclava(H), slot_wear_mask)
		H.recognition_face_changed(TRUE)
		H.name = H.appearance_name()
	recognition_acquaint(list(first, second))
	badge_check(first.known_name_of(second) == "Second Raider" && second.known_name_of(first) == "First Raider" && second.voice_name_of(first) == "First Raider", "raiders know each other")
	badge_check(ann.known_name_of(first) == "the [first.name]" && findtext(first.name, "masked"), "the crew does not know them")

	// A job on the station: the roster, the badge and the body carry one name.
	var/mob/living/human/newcomer = badge_person("Lobby Name", 10)
	var/datum/job/civilian/crew_round/station/engineering/job = new
	job.equip(newcomer)
	badge_check(newcomer.real_name != "Lobby Name" && newcomer.mind.name == newcomer.real_name && newcomer.badge_name() == newcomer.real_name && newcomer.name == newcomer.real_name, "the roster, the badge and the body carry one name ([newcomer.mind.name], [newcomer.badge_name()], [newcomer.name])")

	// Persistent worlds and other round maps never read a name off a badge.
	bob.drop_from_inventory(badge)
	map.masked_names = FALSE
	map.persistence = TRUE
	cat.name = cat.appearance_name()
	bob.equip_to_slot_if_possible(badge, slot_wear_id, FALSE, TRUE)
	badge_check(!cat.badge_name() && bob.known_name_of(cat) == "the [cat.name]" && bob.known_title_of(cat) == "the [cat.name]" && bob.voice_name_of(cat) == "an unknown man's voice" && cat.GetVoice() == "Cat Moss", "a persistent world never reads a name off a badge")
	badge_check(bob.name != "Bob Hart" && !bob.read_badge(cat) && !spook.ghost_names_masked() && badge_signature(bob) == "Bob Hart", "a badge changes nothing on a persistent world")
	map.persistence = FALSE
	badge_check(!names_masked() && bob.known_title_of(cat) == "Cat Moss", "other round maps show real names")

	badge_done("PASS: badges name their wearers on a station and nowhere else")
