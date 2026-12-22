/// Emote verb that makes you perform the blink emote.
/mob/living/human/verb/blink()
	set category = "Emote"
	emote("blink")

/// Emote verb that makes you perform the bow emote.
/mob/living/human/verb/bow()
	set category = "Emote"
	emote("bow")

/// Emote verb that makes you perform the burp emote.
/mob/living/human/verb/burp()
	set category = "Emote"
	emote("burp")

/// Emote verb that makes you perform the choke emote.
/mob/living/human/verb/choke()
	set category = "Emote"
	emote("choke")

/// Emote verb that makes you perform the chuckle emote.
/mob/living/human/verb/chuckle()
	set category = "Emote"
	emote("chuckle")

/// Emote verb that makes you perform the clap emote.
/mob/living/human/verb/clap()
	set category = "Emote"
	emote("clap")

/// Emote verb that makes you perform the collapse emote.
/mob/living/human/verb/collapse()
	set category = "Emote"
	emote("collapse")

/// Emote verb that makes you perform the cry emote.
/mob/living/human/verb/cry()
	set category = "Emote"
	emote("cry")

/// Emote verb that makes you perform the dance emote.
/mob/living/human/verb/dance()
	set category = "Emote"
	if (dance_rig && dance_rig.mode == LIMBS_DANCE)
		emote("dance")
		return
	var/choice = player_input(usr, "Which dance?", "Dance", null, "anything", dance_names(), TRUE)
	if (choice)
		emote("dance-[choice]")

/// Emote verb that makes you perform the eyebrow emote.
/mob/living/human/verb/eyebrow()
	set category = "Emote"
	emote("eyebrow")

/// Emote verb that makes you perform the frown emote.
/mob/living/human/verb/frown()
	set category = "Emote"
	emote("frown")

/// Emote verb that makes you perform the gasp emote.
/mob/living/human/verb/gasp()
	set category = "Emote"
	emote("gasp")

/// Emote verb that makes you perform the giggle emote.
/mob/living/human/verb/giggle()
	set category = "Emote"
	emote("giggle")

/// Emote verb that makes you perform the groan emote.
/mob/living/human/verb/groan()
	set category = "Emote"
	emote("groan")

/// Emote verb that makes you perform the grumble emote.
/mob/living/human/verb/grumble()
	set category = "Emote"
	emote("grumble")

/// Emote verb that makes you perform the handshake emote.
/mob/living/human/verb/handshake()
	set category = "Emote"
	emote("handshake")

/// Emote verb that makes you perform the hug emote.
/mob/living/human/verb/hug()
	set category = "Emote"
	emote("hug")

/// Emote verb that makes you perform the grin emote.
/mob/living/human/verb/grin()
	set category = "Emote"
	emote("grin")

/// Emote verb that makes you perform the laugh emote.
/mob/living/human/verb/laugh()
	set category = "Emote"
	emote("laugh")

/// Emote verb that makes you perform the look emote.
/mob/living/human/verb/look()
	set category = "Emote"
	emote("look")

/// Emote verb that makes you perform the moan emote.
/mob/living/human/verb/moan()
	set category = "Emote"
	emote("moan")

/// Emote verb that makes you perform the mumble emote.
/mob/living/human/verb/mumble()
	set category = "Emote"
	emote("mumble")

/// Emote verb that makes you perform the nod emote.
/mob/living/human/verb/nod()
	set category = "Emote"
	emote("nod")

/// Emote verb that makes you perform the raise emote.
/mob/living/human/verb/raise()
	set category = "Emote"
	emote("raise")

/// Emote verb that makes you perform the salute emote.
/mob/living/human/verb/salute()
	set category = "Emote"
	emote("salute")

/// Emote verb that makes you perform the shake emote.
/mob/living/human/verb/shake()
	set category = "Emote"
	emote("shake")

/// Emote verb that makes you perform the shiver emote.
/mob/living/human/verb/shiver()
	set category = "Emote"
	emote("shiver")

/// Emote verb that makes you perform the shrug emote.
/mob/living/human/verb/shrug()
	set category = "Emote"
	emote("shrug")

/// Emote verb that makes you perform the sigh emote.
/mob/living/human/verb/sigh()
	set category = "Emote"
	emote("sigh")

/// Emote verb that makes you perform the smile emote.
/mob/living/human/verb/smile()
	set category = "Emote"
	emote("smile")

/// Emote verb that makes you perform the sneeze emote.
/mob/living/human/verb/sneeze()
	set category = "Emote"
	emote("sneeze")

/// Emote verb that makes you perform the sniff emote.
/mob/living/human/verb/sniff()
	set category = "Emote"
	emote("sniff")

/// Emote verb that makes you perform the snore emote.
/mob/living/human/verb/snore()
	set category = "Emote"
	emote("snore")

/// Emote verb that makes you perform the stare emote.
/mob/living/human/verb/stare()
	set category = "Emote"
	emote("stare")

/// Emote verb that makes you perform the scream emote.
/mob/living/human/verb/scream()
	set category = "Emote"
	emote("scream")

/// Emote verb that makes you perform the surrender emote.
/mob/living/human/verb/surrender()
	set category = "Emote"
	set name = "SURRENDER"
	emote("surrender")

/// Emote verb that makes you perform the tremble emote.
/mob/living/human/verb/tremble()
	set category = "Emote"
	emote("tremble")

/// Emote verb that makes you perform the twitch emote.
/mob/living/human/verb/twitch()
	set category = "Emote"
	emote("twitch")

/// Emote verb that makes you perform the wink emote.
/mob/living/human/verb/wink()
	set category = "Emote"
	emote("wink")

/// Emote verb that makes you perform the yawn emote.
/mob/living/human/verb/yawn()
	set category = "Emote"
	emote("yawn")

/// Emote verb that makes you perform the charge emote.
/mob/living/human/verb/charge()
	set category = "Emote"
	emote("charge")

/// Emote verb that makes you perform the medic emote.
/mob/living/human/verb/medic()
	set category = "Emote"
	emote("medic")

/// Emote verb that makes you perform the pee emote.
/mob/living/human/verb/pee()
	set category = "Emote"
	emote("pee")

/// Emote verb that makes you perform the poop emote.
/mob/living/human/verb/poop()
	set category = "Emote"
	emote("poop")