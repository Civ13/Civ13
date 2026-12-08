// Native card labels, flip actions and a legacy save with a revealing label.
/world
	hub = ""
	hub_password = ""
	maxx = 8
	maxy = 8
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/concealed_card_probe/New()
	map = src

/mob/living/human/concealed_card_probe/New()
	return

var/card_probe_checks = 0
var/card_probe_failures = 0
var/card_probe_runtime = FALSE

/proc/card_probe_check(condition, label)
	card_probe_checks++
	if (!condition)
		card_probe_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	card_probe_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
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
		new /obj/map_metadata/concealed_card_probe
		card_probe_check(!world.port, "the probe closed its listening port")
		card_probe_labels()
	catch(var/exception/e)
		card_probe_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "checks" = card_probe_checks, "failures" = card_probe_failures, "runtime_error" = card_probe_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/card_probe_labels()
	var/turf/site = locate(4, 4, 1)
	var/mob/living/human/concealed_card_probe/player = new(site)
	var/obj/item/weapon/hand/card = new(site)
	var/datum/playingcard/queen = new
	queen.name = "queen of clubs"
	queen.desc = "A black queen."
	queen.card_icon = "black_col"
	card.cards += queen
	card.update_icon()
	card_probe_check(card.name == queen.name && card.desc == queen.desc, "a face-up card shows its ordinary label")
	card.attack_self(player)
	card_probe_check(card.concealed && !findtext(card.name, queen.name) && card.desc != queen.desc && length(card.overlays) == 1, "turning a single card face down hides its identity and retains its back sprite")
	card.attack_self(player)
	card_probe_check(!card.concealed && card.name == queen.name && card.desc == queen.desc, "flipping it back over reveals the same card")

	// Model a save made before the hidden label was fixed.
	card.attack_self(player)
	card.name = queen.name
	card.desc = queen.desc
	var/savefile/F = new("concealed-card.sav")
	F["/format_version"] << 2
	map_storage.clear_bookkeeping()
	map_storage.saving_z = 1
	var/id = map_storage.BuildVarDirectory(F, card, 1)
	F.Flush()
	del(F)
	qdel(card)
	F = new("concealed-card.sav")
	map_storage.clear_bookkeeping()
	var/obj/item/weapon/hand/restored = map_storage.Load_Entry(F, id, starting_loc = site)
	restored?.after_load()
	restored?.persistence_restore_finished()
	del(F)
	if (!restored || length(restored.cards) != 1)
		card_probe_check(FALSE, "saving and loading keeps one card")
		return
	var/datum/playingcard/restored_queen = restored.cards[1]
	card_probe_check(istype(restored_queen) && restored_queen.name == queen.name && restored.concealed, "the saved face-down card keeps its actual identity internally")
	card_probe_check(!findtext(restored.name, queen.name) && restored.desc != queen.desc, "a legacy save no longer exposes the face-down card's identity")
	restored.attack_self(player)
	card_probe_check(restored.name == queen.name && restored.desc == queen.desc, "revealing the loaded card restores its original identity")
