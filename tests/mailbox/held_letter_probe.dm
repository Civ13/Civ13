// Verify the mail slot keeps held inventory and transfers the exact letters.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/grass
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/mailbox_transfer_probe/New()
	map = src

var/mailbox_transfer_checks = 0
var/mailbox_transfer_failures = 0
var/mailbox_transfer_runtime = FALSE

/proc/mailbox_transfer_check(condition, label)
	mailbox_transfer_checks++
	if (!condition)
		mailbox_transfer_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	mailbox_transfer_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		initialize_chemical_reagents()
		GLOB.all_observable_events = list()
		GLOB.global_listen_count = list()
		GLOB.event_sources_count = list()
		GLOB.moved_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		GLOB.dir_set_event = new
		movementMachine = new
		new /obj/map_metadata/mailbox_transfer_probe
		mailbox_transfer_cases()
	catch(var/exception/e)
		mailbox_transfer_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = mailbox_transfer_checks, "failures" = mailbox_transfer_failures, "runtime_error" = mailbox_transfer_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/mailbox_transfer_cases()
	var/turf/site = locate(4, 4, 1)
	var/obj/structure/closet/crate/wall_mailbox/wood_mailbox/box = new(site)
	var/mob/living/human/H = new(locate(4, 3, 1))
	var/obj/item/weapon/paper/letter = new(get_turf(H))
	var/obj/item/weapon/storage/envelope/envelope = new(get_turf(H))
	letter.info = "Keep this note intact."
	envelope.opened = TRUE
	mailbox_transfer_check(H.put_in_active_hand(letter) && H.put_in_inactive_hand(envelope), "the sender holds a letter and an envelope")
	letter.nodrop = TRUE
	box.attackby(letter, H)
	mailbox_transfer_check(letter.loc == H && H.get_active_hand() == letter && !length(box.contents), "a letter the sender cannot drop stays in the active hand")
	letter.nodrop = FALSE
	if (letter.loc != H)
		letter.forceMove(get_turf(H))
		H.put_in_active_hand(letter)
	box.attackby(envelope, H)
	mailbox_transfer_check(envelope.loc == H && H.get_inactive_hand() == envelope, "the slot still refuses an open envelope")
	box.attackby(letter, H)
	mailbox_transfer_check(letter.loc == box && !H.get_active_hand() && H.get_inactive_hand() == envelope && letter.info == "Keep this note intact.", "posting moves the same letter and leaves the other hand alone")
	var/obj/item/weapon/paper/unheld = new(get_turf(H))
	box.attackby(unheld, H)
	mailbox_transfer_check(unheld.loc == get_turf(H) && !(unheld in box.contents), "posting cannot take a letter the sender never held")
	for (var/i in 1 to box.storagecap)
		if (length(box.contents) >= box.storagecap)
			break
		new /obj/item/weapon/paper(box)
	envelope.opened = FALSE
	box.attackby(envelope, H)
	mailbox_transfer_check(envelope.loc == H && H.get_inactive_hand() == envelope && length(box.contents) == box.storagecap, "a full mailbox leaves a closed envelope in hand")
