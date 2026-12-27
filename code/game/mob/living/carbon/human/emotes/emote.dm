/mob/living/human/var/next_emote = list(
	"surrender" = -1,
	"vocal" = -1,
	"special" = -1,
	"normal" = -1)

var/list/vocal_emotes = list(
	"cry",
	"giggle",// not actually vocal but it will be
	"laugh",
	"chuckle",
	"scream",
	"sigh",
	"sneeze",
	"yawn",
	"charge",
	"medic",
	"gasp",
	"burp")

/mob/living/human/emote(var/act,var/m_type=1,var/message = null,var/typed = FALSE)

	if (!vocal_emotes.Find(act) && world.time < next_emote["normal"])
		return

	else if (vocal_emotes.Find(act) && world.time < next_emote["vocal"])
		return

	if (survivor && (act == "cough" || act == "sneeze" || act == "scream"))
		outbreak_noise(src, act == "scream" ? 12 : 6)
	// putting this here stops spam screaming
	if (vocal_emotes.Find(act))
		next_emote["vocal"] = world.time + 30
	else
		next_emote["normal"] = world.time + 30

	// no more screaming when you shoot yourself
	var/do_after = 0
	if (act == "scream")
		do_after = 1

	spawn (do_after)
		if (stat == UNCONSCIOUS || stat == DEAD)
			return

		var/param = null
		var/mob/living/together = null // who a hug or a handshake is with

		if (findtext(act, "-", TRUE, null))
			var/t1 = findtext(act, "-", TRUE, null)
			param = copytext(act, t1 + 1, length(act) + 1)
			act = copytext(act, TRUE, t1)

		if (findtext(act,"s",-1) && !findtext(act,"_",-2))//Removes ending s's unless they are prefixed with a '_'
			act = copytext(act,1,length(act))

		var/muzzled = istype(wear_mask, /obj/item/clothing/mask/muzzle) || istype(wear_mask, /obj/item/weapon/grenade)
		//var/m_type = 1

/*		for (var/obj/item/weapon/implant/I in src)
			if (I.implanted)
				I.trigger(act, src)*/

		if (stat == 2.0/* && (act != "deathgasp")*/)
			return

		switch(act)
			if ("dance")
				// "dance-jig" starts a dance; "dance" alone stops one, or sways.
				if (!param && dancing())
					start_dance(null)
					message = "stops dancing."
				else if (start_dance(param || "sway"))
					message = dance_rig.partner ? "dances the [dance_rig.dance] with [dance_rig.partner.owner]." : "dances: [dance_rig.dance]."
				else if (param == "crowd surf")
					to_chat(src, "<span class = 'notice'>To be carried, stand facing people who dance \"crowd hands\".</span>")
				else
					to_chat(src, "<span class = 'notice'>You can't dance like that here. Dances: [jointext(dance_names(), ", ")].</span>")
				m_type = 1
			/*
			if ("airguitar")
				if (!restrained())
					message = "is strumming the air and headbanging like a safari chimp."
					m_type = 1
*/
			if ("sit", "sitback", "kneesup", "kneel", "lounge", "lieback")
				// How to rest on the ground (limb_floor.dm).
				var/way = ground_rest_emotes()[act]
				if (ground_rest == way)
					to_chat(src, "<span class = 'notice'>You already rest like that.</span>")
				else if (rest_on_ground(way))
					message = "[limb_floor_ways()[way]]."
				else
					to_chat(src, "<span class = 'warning'>You can't sit down on the ground right now.</span>")
				m_type = 1
			if ("getup")
				if (rise_from_ground())
					message = "gets up."
				m_type = 1
			if ("blink")
				message = "blinks."
				m_type = 1

			if ("blink_r")
				message = "blinks rapidly."
				m_type = 1

			if ("bow")
				if (!buckled)
					var/M = null
					if (param)
						for (var/mob/A in view(null, null))
							if (param == A.name)
								M = A
								break
					if (!M)
						param = null

					if (param)
						message = "bows to [param]."
					else
						message = "bows."
				m_type = 1
/*
			if ("custom")
				var/input = sanitize(player_input(usr, "Choose an emote to display.", null, null, "text", null, TRUE))
				if (!input)
					return
				var/input2 = WWinput(src, "Is this a visible or hearable emote?", "Emote", "Visible", list("Visible", "Hearable"))
				if (input2 == "Visible")
					m_type = 1
				else if (input2 == "Hearable")
					if (miming)
						return
					m_type = 2
				else
					alert("Unable to use this emote, must be either hearable or visible.")
					return
				return custom_emote(m_type, message)
*/
			if ("me")

				//if (silent && silent > 0 && findtext(message,"\"",1, null) > 0)
				//	return //This check does not work and I have no idea why, I'm leaving it in for reference.

				if (client)
					if (client.prefs.muted & MUTE_IC)
						to_chat(src, "<span class = 'red'>You cannot send IC messages (muted).</span>")
						return
					if (client.handle_spam_prevention(message,MUTE_IC))
						return
				if (stat)
					return
				if (!(message))
					return
				// Show it: a bare return here hid every Me emote (the verb and
				// "coughs up blood!"-style body messages alike). Only the Me
				// verb's words are typed, for chat translation.
				return custom_emote(m_type, message, null, typed)

			if ("salute")
				if (!buckled)
					var/M = null
					if (param)
						for (var/mob/A in view(null, null))
							if (param == A.name)
								M = A
								break
					if (!M)
						param = null

					if (param)
						message = "salutes to [param]."
					else
						message = "salutes."
				m_type = 1

			if ("choke")
				if (miming)
					message = "clutches [get_visible_gender() == MALE ? "his" : get_visible_gender() == FEMALE ? "her" : "their"] throat desperately!"
					m_type = 1
				else
					if (!muzzled)
						message = "chokes!"
						m_type = 2
					else
						message = "makes a strong noise."
						m_type = 2

			if ("clap")
				if (!restrained())
					message = "claps."
					m_type = 2
					playsound(get_turf(src), "sound/effects/emotes/clap.ogg", 100)
					if (miming)
						m_type = 1
			if ("flap")
				if (!restrained())
					message = "flaps [get_visible_gender() == MALE ? "his" : get_visible_gender() == FEMALE ? "her" : "their"] wings."
					m_type = 2
					if (miming)
						m_type = 1

			if ("aflap")
				if (!restrained())
					message = "flaps [get_visible_gender() == MALE ? "his" : get_visible_gender() == FEMALE ? "her" : "their"] wings ANGRILY!"
					m_type = 2
					if (miming)
						m_type = 1

			if ("drool")
				message = "drools."
				m_type = 1

			if ("eyebrow")
				message = "raises an eyebrow."
				m_type = 1

			if ("chuckle")
				if (miming)
					message = "appears to chuckle."
					m_type = 1
				else
					if (!muzzled)
						message = "chuckles."
						m_type = 2
						playsound(get_turf(src), "chuckle_[gender]", 100)
					else
						message = "makes a noise."
						m_type = 2

			if ("twitch")
				message = "twitches."
				m_type = 1
/*
			if ("twitch_s")
				message = "twitches."
				m_type = 1
*/
			if ("faint")
				message = "faints."
				if (sleeping)
					return //Can't faint while asleep
				sleeping += 10 //Short-short nap
				m_type = 1

			if ("nap")
				message = "gently nods off."
				if (sleeping)
					return //Can't faint while asleep
				sleeping += 30 //short nap
				m_type = 1

			if ("cough")
				if (miming)
					message = "appears to cough!"
					m_type = 1
				else
					if (!muzzled)
						message = "coughs!"
						m_type = 2
						playsound(get_turf(src), "cough_[gender]", 100)
					else
						message = "makes a strong noise."
						m_type = 2

			if ("frown")
				message = "frowns."
				m_type = 1

			if ("nod")
				message = "nods."
				m_type = 1

			if ("blush")
				message = "blushes."
				m_type = 1

			if ("wave")
				message = "waves."
				m_type = 1

			if ("gasp")
				if (miming)
					message = "appears to be gasping!"
					m_type = 1
				else
					if (!muzzled)
						message = "gasps!"
						m_type = 2
						playsound(get_turf(src), "gasp_[gender]", 100)
					else
						message = "makes a weak noise."
						m_type = 2

			if ("giggle")
				if (miming)
					message = "giggles silently!"
					m_type = 1
				else
					if (!muzzled)
						message = "giggles."
						m_type = 2
					else
						message = "makes a noise."
						m_type = 2
/*
			if ("glare")
				var/M = null
				if (param)
					for (var/mob/A in view(null, null))
						if (param == A.name)
							M = A
							break
				if (!M)
					param = null

				if (param)
					message = "glares at [param]."
				else
					message = "glares."*/

			if ("stare")
				var/M = null
				if (param)
					for (var/mob/A in view(null, null))
						if (param == A.name)
							M = A
							break
				if (!M)
					param = null

				if (param)
					message = "stares at [param]."
				else
					message = "stares."

			if ("look")
				var/M = null
				if (param)
					for (var/mob/A in view(null, null))
						if (param == A.name)
							M = A
							break

				if (!M)
					param = null

				if (param)
					message = "looks at [param]."
				else
					message = "looks."
				m_type = 1

			if ("grin")
				message = "grins."
				m_type = 1

			if ("cry")
				if (miming)
					message = "cries."
					m_type = 1
				else
					if (!muzzled)
						message = "cries."
						m_type = 2
						playsound(get_turf(src), "cry_[gender]", 100)
					else
						message = "makes a weak noise. [get_visible_gender() == MALE ? "He" : get_visible_gender() == FEMALE ? "She" : "They"] [get_visible_gender() == NEUTER ? "frown" : "frowns"]."
						m_type = 2

			if ("charge")
				if (miming)
					message = "charges!"
					m_type = 1
				else
					if (!muzzled)
						message = "charges!"
						m_type = 2
						//Racial charges take priority over normal faction charges
						//Manually set race variables take charge over TDM nonhuman races
						//You should never have more then two races.
						if (orc)
							playsound(get_turf(src), "charge_ORC", 100)
						else if (wolfman)
							playsound(get_turf(src), "charge_WOLFMAN", 100)
						else if (ant)
							playsound(get_turf(src), "charge_ANT", 100)
						else if (crab)
							playsound(get_turf(src), "charge_CRAB", 100)
						else if (lizard)
							playsound(get_turf(src), "charge_LIZARD", 100)
						else if (gorillaman)
							playsound(get_turf(src), "charge_GORILLA", 100)
						else //If you are not a special race, check normal factions.
							//You should never have more then two factions.
							switch(faction_text)
								if (CIVILIAN)
									if (original_job.is_rcw)
										playsound(get_turf(src), "charge_RUSSIAN", 100)
									else if (original_job.is_warlords)
										playsound(get_turf(src), "charge_AFRICAN", 100)
									else if (original_job.is_yellowag)
										playsound(get_turf(src), "charge_AFRICAN", 100)
									/*
									else if (original_job.is_event)
										playsound(get_turf(src), "charge_BLUGOSLAVIA", 100) */
									else if (original_job.is_dra)
										playsound(get_turf(src), "charge_IRANIAN", 100)
									else if (original_job.is_heist && original_job.is_law)
										playsound(get_turf(src), "charge_POLICE", 100)
									else // we default to generic charges if there's no appropriate civilian charge
										playsound(get_turf(src), "charge_GENERIC_[gender]", 100)
								if (PIRATES)								
									playsound(get_turf(src), "charge_PIRATES", 100)
								if (FINNISH)
									playsound(get_turf(src), "charge_FINNISH", 100)
								if (BRITISH)
									playsound(get_turf(src), "charge_BRITISH", 100)
								if (FRENCH)
									if (original_job.is_crusader)
										playsound(get_turf(src), "charge_CRUSADER", 100)
									else
										playsound(get_turf(src), "charge_FRENCH", 100)
								if (SPANISH)
									playsound(get_turf(src), "charge_SPANISH", 100)
								if (PORTUGUESE)
									playsound(get_turf(src), "charge_PORTUGUESE", 100)
								if (INDIANS)
									if (original_job.is_warlords)
										playsound(get_turf(src), "charge_AFRICAN", 100)
									else if (original_job.is_blugi)
										playsound(get_turf(src), "charge_AFRICAN", 100)
									else if (original_job.is_gta)
										playsound(get_turf(src), "charge_BALLAS", 100)
									else
										playsound(get_turf(src), "charge_INDIANS", 100)

								if (DUTCH)
									playsound(get_turf(src), "charge_DUTCH", 100)
								if (ITALIAN)
									playsound(get_turf(src), "charge_ITALIAN", 100)
								if (ROMAN)
									playsound(get_turf(src), "charge_ROMAN", 100)
								if (GREEK)
									playsound(get_turf(src), "charge_GREEK", 100)
								if (ARAB)
									if (!original_job.is_syria)
										playsound(get_turf(src), "charge_ARAB", 100)
									else
										if (original_job_title == "Wagner Group PMC")
											playsound(get_turf(src), "charge_RUROBBERS", 100)
										else
											playsound(get_turf(src), "charge_IRANIAN", 100) //temporary
								if (CHECHEN)
									playsound(get_turf(src), "charge_CHECHEN", 100)
								if (JAPANESE)
									playsound(get_turf(src), "charge_JAPANESE", 100)
								if (RUSSIAN)
									if (original_job.is_heist && original_job.is_outlaw)
										playsound(get_turf(src), "charge_RUROBBERS", 100)
									else
										playsound(get_turf(src), "charge_RUSSIAN", 100)
								if (GERMAN)
									playsound(get_turf(src), "charge_GERMAN", 100)
								if (AMERICAN)
									if (map.ID == MAP_ARAB_TOWN)
										playsound(get_turf(src), "charge_ISRAELI", 100)
									else if (original_job_title == "Filipino Scout")
										playsound(get_turf(src), "charge_FILIPINO", 100)
									else if (original_job.is_gta)
										playsound(get_turf(src), "charge_GROVE", 100)
									else if (original_job.is_syria && original_job_title != "Delta Force Operator")
										playsound(get_turf(src), "charge_ARAB", 100) //temporary
									else
										playsound(get_turf(src), "charge_AMERICAN", 100)
								if (VIETNAMESE)
									playsound(get_turf(src), "charge_VIETNAMESE", 100)
								if (FILIPINO)
									playsound(get_turf(src), "charge_FILIPINO", 100)
								if (BLUEFACTION)
									playsound(get_turf(src), "charge_BLUEFACTION", 100)
								if (REDFACTION)
									playsound(get_turf(src), "charge_REDFACTION", 100)
								else // if no corresponding faction is found we'll default to generic charges
									playsound(get_turf(src), "charge_GENERIC_[gender]", 100)
					else
						message = "makes a weak noise."
						m_type = 2
			
			if ("medic")
				if (miming)
					message = "try to shouts something"
					m_type = 1
				else
					if (!muzzled)
						message = "calls for a medic!"
						m_type = 2

						
						var/image/speech_bubble = image('icons/mob/talk.dmi',src,"medic")
						spawn(30) qdel(speech_bubble)

						for (var/mob/living/M in viewers(7, src))
							to_chat(M, speech_bubble)
						
						playsound(get_turf(src), "medic", 100) // Plays regardless of language for anyone. /probably shouldn't./
						
					else
						message = "makes a weak noise."
						m_type = 2

			if ("sigh")
				if (miming)
					message = "sighs."
					m_type = 1
				else
					if (!muzzled)
						message = "sighs."
						m_type = 2
						playsound(get_turf(src), "sigh_[gender]", 100)
					else
						message = "makes a weak noise."
						m_type = 2

			if ("laugh")
				if (miming)
					message = "acts out a laugh."
					m_type = 1
				else
					if (!muzzled)
						message = "laughs."
						m_type = 2
						playsound(get_turf(src), "laugh_[gender]", 100)
					else
						message = "makes a noise."
						m_type = 2

			if ("mumble")
				message = "mumbles!"
				m_type = 2
				if (miming)
					m_type = 1

			if ("grumble")
				if (miming)
					message = "grumbles!"
					m_type = 1
				else
					if (!muzzled)
						message = "grumbles!"
						m_type = 2
					else
						message = "makes a noise."
						m_type = 2

			if ("groan")
				if (miming)
					message = "appears to groan!"
					m_type = 1
				else
					if (!muzzled)
						message = "groans!"
						m_type = 2
					else
						message = "makes a loud noise."
						m_type = 2

			if ("moan")
				if (miming)
					message = "appears to moan!"
					m_type = 1
				else
					message = "moans!"
					m_type = 2
/*
			if ("johnny")
				var/M
				if (param)
					M = param
				if (!M)
					param = null
				else
					if (miming)
						message = "takes a drag from a cigarette and blows \"[M]\" out in smoke."
						m_type = 1
					else
						message = "says, \"[M], please. He had a family.\" [name] takes a drag from a cigarette and blows his name out in smoke."
						m_type = 2
*/
			if ("point")
				if (!restrained())
					var/mob/M = null
					if (param)
						for (var/atom/A as mob|obj|turf|area in view(null, null))
							if (param == A.name)
								M = A
								break

					if (!M)
						message = "points."
					else
						pointed(M)

					if (M)
						message = "points to [M]."
					else
				m_type = 1

			if ("raise")
				if (!restrained())
					message = "raises a hand."
				m_type = 1

			if ("shake")
				message = "shakes [get_visible_gender() == MALE ? "his" : get_visible_gender() == FEMALE ? "her" : "their"] head."
				m_type = 1

			if ("shrug")
				message = "shrugs."
				m_type = 1

			if ("signal")
				if (!restrained())
					var/t1 = round(text2num(param))
					if (isnum(t1))
						if (t1 <= 5 && (!r_hand || !l_hand))
							message = "raises [t1] finger\s."
						else if (t1 <= 10 && (!r_hand && !l_hand))
							message = "raises [t1] finger\s."
				m_type = 1

			if ("smile")
				message = "smiles."
				m_type = 1

			if ("shiver")
				message = "shivers."
				m_type = 2
				if (miming)
					m_type = 1
/*
			if ("pale")
				message = "goes pale for a second."
				m_type = 1
*/
			if ("tremble")
				message = "trembles in fear!"
				m_type = 1

			if ("sneeze")
				if (miming)
					message = "sneezes."
					m_type = 1
				else
					if (!muzzled)
						message = "sneezes."
						m_type = 2
						playsound(get_turf(src), "sneeze_[gender]", 100)
						sneeze_flu()
					else
						message = "makes a strange noise."
						m_type = 2
			if ("burp")
				if (miming)
					message = "burps."
					m_type = 1
				else
					if (!muzzled)
						message = "burps."
						m_type = 2
						//TO-DO: Add burping sound
					else
						message = "muffles a burp."
						m_type = 1

			if ("sniff")
				message = "sniffs."
				m_type = 2
				if (miming)
					m_type = 1

			if ("snore")
				if (miming)
					message = "sleeps soundly."
					m_type = 1
				else
					if (!muzzled)
						message = "snores."
						m_type = 2
					else
						message = "makes a noise."
						m_type = 2
/*
			if ("whimper")
				if (miming)
					message = "appears hurt."
					m_type = 1
				else
					if (!muzzled)
						message = "whimpers."
						m_type = 2
					else
						message = "makes a weak noise."
						m_type = 2
*/
			if ("wink")
				message = "winks."
				m_type = 1

			if ("yawn")
				if (!muzzled)
					message = "yawns."
					m_type = 2
					if (miming)
						m_type = 1
					else
						playsound(get_turf(src), "yawn_[gender]", 100)

			if ("collapse")
				Paralyse(2)
				message = "collapses!"
				m_type = 2
				if (miming)
					m_type = 1

			if ("hug")
				m_type = 1
				if (!restrained())
					var/M = null
					if (param)
						for (var/mob/A in view(1, null))
							if (param == A.name)
								M = A
								break
					if (M == src)
						M = null

					if (M)
						message = "hugs [M]."
						together = M
					else
						message = "hugs [get_visible_gender() == MALE ? "himself" : get_visible_gender() == FEMALE ? "herself" : "themselves"]."

			if ("handshake")
				m_type = 1
				if (!restrained() && !r_hand)
					var/mob/M = null
					if (param)
						for (var/mob/A in view(1, null))
							if (param == A.name)
								M = A
								break
					if (M == src)
						M = null

					if (M)
						if (M.canmove && !M.r_hand && !M.restrained())
							message = "shakes hands with [M]."
							together = M
						else
							var/datum/gender/g = gender_datums[gender]
							message = "holds out [g.his] hand to [M]."
							act = "hand out"

			if ("scream")
				if (miming)
					message = "acts out a scream!"
					m_type = 1
				else
					if (!muzzled)
						message = "screams!"
						m_type = 2
						warning_scream_sound(src, FALSE)
					else
						message = "makes a very loud noise."
						m_type = 2

			if ("painscream")
				if (miming)
					message = "acts out a painful scream!"
					m_type = 1
				else
					if (!muzzled)
						message = "screams in pain!"
						m_type = 2
						scream_sound(src, FALSE)
					else
						message = "makes a very loud noise."
						m_type = 2

			if ("surrender")
				if (world.time >= next_emote["surrender"])
					if (original_job_title == "Gladiator")
						message = "yields!"
						Weaken(50)
						if (l_hand) unEquip(l_hand)
						if (r_hand) unEquip(r_hand)
						next_emote["surrender"] = world.time + 600
						surrendered = TRUE
						spawn(600) // 1 minute 
							surrendered = FALSE
					else
						message = "surrenders!"
						Weaken(50)
						if (l_hand) unEquip(l_hand)
						if (r_hand) unEquip(r_hand)
						next_emote["surrender"] = world.time + 600
						surrendered = TRUE
						spawn(600) // 1 minute
							surrendered = FALSE

			if ("handsup")
				if (!restrained())
					var/datum/gender/g = gender_datums[gender] || gender_datums[PLURAL]
					message = "puts [g.his] hands up."
				m_type = 1

			if ("pee")
				handle_piss(TRUE)

			if ("poop")
				handle_shit(TRUE)

			if ("help")
				to_chat(src, {"blink, blink_r, blush, bow-(none)/mob, burp, choke, chuckle, clap, collapse, cough,)
	cry, drool, eyebrow, frown, gasp, getup, giggle, groan, grumble, handshake, handsup, hug-(none)/mob,
	grin, kneel, kneesup, laugh, lieback, look-(none)/mob, lounge, moan, mumble, nod, point-atom, raise, salute, shake, shiver, shrug,
	sigh, signal-#1-10, sit, sitback, smile, sneeze, sniff, snore, stare-(none)/mob, scream, surrender, tremble, twitch,
	wink, yawn, charge, pee, poop"})

			else
				to_chat(src, "<span class = 'notice'>Unusable emote '[act]'. Say *help for a list.</span>")

		if (muzzled && m_type == 2)
			to_chat(src, "<span class = 'warning'>You are unable to make noises while something is in your mouth.</span>")
			return

		if (message)
			log_emote("[name]/[key] : [message]")
			if (act == "surrender" && message == "surrenders!")
				custom_emote(m_type,message,"userdanger")
			else if (act == "surrender" && message=="yields!")
				custom_emote(m_type,message,"userdanger_yellow")
			else
				custom_emote(m_type,message)
			body_motion_emote(act, together)
