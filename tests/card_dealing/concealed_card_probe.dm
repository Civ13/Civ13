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
		card_probe_discard()
		card_probe_deal()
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

/proc/card_probe_discard()
	var/turf/edge = locate(world.maxx, 3, 1)
	var/mob/living/human/concealed_card_probe/player = new(edge)
	var/obj/item/weapon/hand/held = new(player)
	var/datum/playingcard/selected = new
	selected.name = "Ace of hearts"
	var/datum/playingcard/other = new
	other.name = "Joker"
	held.cards += selected
	held.cards += other
	var/datum/agent_character/choices = new
	agent_characters[player] = choices
	usr = player
	player.dir = EAST
	choices.pending_choice_until = world.time + 120
	choices.pending_choice = selected.name
	held.discard()
	card_probe_check(held.cards.len == 2 && (selected in held.cards) && (other in held.cards), "outward Discard preserves the hand at the map edge")
	player.dir = WEST
	choices.pending_choice = selected.name
	held.discard()
	usr = null
	var/turf/destination = get_step(player, WEST)
	var/obj/item/weapon/hand/played = locate() in destination
	card_probe_check(held.cards.len == 1 && (other in held.cards), "a valid Discard removes only the chosen card")
	card_probe_check(played && !played.concealed && played.cards.len == 1 && (selected in played.cards), "the chosen card lands face up in front of the player")
	agent_characters -= player

/proc/card_probe_deal()
	var/turf/edge = locate(world.maxx, 6, 1)
	var/turf/inner = get_step(edge, WEST)
	var/mob/living/human/concealed_card_probe/dealer = new(edge)
	var/mob/living/human/concealed_card_probe/recipient = new(inner)
	var/obj/item/weapon/deck/deck = new(edge)
	var/datum/playingcard/card = new
	deck.cards += card
	var/datum/agent_character/choices = new
	agent_characters[dealer] = choices
	usr = dealer
	dealer.dir = EAST
	choices.pending_choice = dealer
	choices.pending_choice_until = world.time + 100
	deck.deal_card()
	card_probe_check(deck.cards.len == 1 && deck.cards[1] == card, "outward self-deal keeps the top card in the deck")
	recipient.dir = NORTH
	deck.MouseDrop(recipient)
	card_probe_check(deck.cards.len == 1 && deck.cards[1] == card, "missing launch tile preserves a drag deal")
	dealer.loc = inner
	deck.loc = inner
	dealer.dir = NORTH
	recipient.loc = edge
	recipient.dir = EAST
	deck.MouseDrop(recipient)
	card_probe_check(deck.cards.len == 1 && deck.cards[1] == card, "missing landing tile preserves a drag deal")
	recipient.dir = WEST
	deck.MouseDrop(recipient)
	usr = null
	sleep(8)
	var/obj/item/weapon/hand/dealt
	for (var/obj/item/weapon/hand/hand in world)
		if (card in hand.cards)
			dealt = hand
	card_probe_check(!deck.cards.len && dealt && dealt.concealed && get_turf(dealt), "a valid deal still places one face-down card")
	agent_characters -= dealer
