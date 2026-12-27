/mob/living/human/var/list/next_look_at = list()
/mob/living/human/examine(var/mob/user)

	if (ishuman(user))
		var/mob/living/human/H = user
		if (!H.next_look_at.Find(getRoundUID(TRUE)) || H.next_look_at[getRoundUID(TRUE)] <= world.time)
			H.visible_message("<small>[user.name] looks at \the [src].</small>", "<small>You look at \the [src].</small>")
			H.next_look_at[getRoundUID(TRUE)] = world.time + 100

	var/skipgloves = FALSE
	var/skipjumpsuit = FALSE
	var/skipshoes = FALSE
	var/skipmask = FALSE
	var/skipears = FALSE
	var/skipface = FALSE

	//exosuits and helmets obscure our view and stuff.
	if (wear_suit)
		skipgloves = wear_suit.flags_inv & HIDEGLOVES
		skipjumpsuit = wear_suit.flags_inv & HIDEJUMPSUIT
		skipshoes = wear_suit.flags_inv & HIDESHOES

	if (head)
		skipmask = head.flags_inv & HIDEMASK
		skipears = head.flags_inv & HIDEEARS
		skipface = head.flags_inv & HIDEFACE

	if (wear_mask)
		skipface |= wear_mask.flags_inv & HIDEFACE

	var/msg = "<span class='info'>*---------*\nThis is "

	var/datum/gender/T = gender_datums[gender]
	if (skipjumpsuit && skipface) //big suits/masks/helmets make it hard to tell their gender
		T = gender_datums[PLURAL]
	else
		if (src)
			msg += "\icon[getFlatIcon(src)] " //fucking BYOND: this should stop dreamseeker crashing if we -somehow- examine somebody before their icon is generated

	if (!T)
		// Just in case someone VVs the gender to something strange. It'll runtime anyway when it hits usages, better to CRASH() now with a helpful message.
		CRASH("Gender datum was null; key was '[(skipjumpsuit && skipface) ? PLURAL : gender]'")

	// Looking closely puts a face to memory (recognition.dm).
	if (ishuman(user) && user != src && names_masked())
		var/mob/living/human/looker = user
		looker.note_seen(src, TRUE)
		looker.read_badge(src) // recognition_badges.dm
	msg += "<EM>[user.known_title_of(src)]</EM>"
	if (species.name != "Human")
		msg += ", a <b><font color='[species.flesh_color]'>[species.name]</font></b>"
	msg += "!\n"
	if (names_masked() && user != src)
		if (user.client?.holder)
			msg += "<span class='notice'>(Admin: [real_name], [ckey ? ckey : "no account"])</span>\n"
		if (ishuman(user) && !face_hidden() && !badge_name() && !user.recalled_name_of(src))
			msg += "<i>You don't know [T.his] name.</i>\n"

	//uniform
	if (w_uniform && !skipjumpsuit)
		//Ties
		var/tie_msg
		if (istype(w_uniform,/obj/item/clothing/under))
			var/obj/item/clothing/under/U = w_uniform
			if (U.accessories.len)
				if (!wear_suit)
					tie_msg += ". Attached to it is [english_list(U.accessories)]"
		if (w_uniform.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] wearing \icon[getFlatIcon(w_uniform)] [w_uniform.gender==PLURAL?"some":"a"] [(w_uniform.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(w_uniform, w_uniform.name)][tie_msg]!</span>\n"
		else
			msg += "[T.He] [T.is] wearing \icon[getFlatIcon(w_uniform)] [examine_item_link(w_uniform, "\a [w_uniform]")][tie_msg].\n"

	//head
	if (head)
		if (head.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] wearing \icon[getFlatIcon(head)] [head.gender==PLURAL?"some":"a"] [(head.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(head, head.name)] on [T.his] head!</span>\n"
		else
			msg += "[T.He] [T.is] wearing \icon[getFlatIcon(head)] [examine_item_link(head, "\a [head]")] on [T.his] head.\n"

	//suit/armor
	if (wear_suit)
		if (wear_suit.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] wearing \icon[getFlatIcon(wear_suit)] [wear_suit.gender==PLURAL?"some":"a"] [(wear_suit.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(wear_suit, wear_suit.name)]!</span>\n"
		else
			msg += "[T.He] [T.is] wearing \icon[getFlatIcon(wear_suit)] [examine_item_link(wear_suit, "\a [wear_suit]")].\n"

	//back
	if (back)
		if (back.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.has] \icon[getFlatIcon(back)] [back.gender==PLURAL?"some":"a"] [(back.blood_color != "#030303") ? "blood" : "oil"]-stained [back] on [T.his] back.</span>\n"
		else
			msg += "[T.He] [T.has] \icon[getFlatIcon(back)] [examine_item_link(back, "\a [back]")] on [T.his] back.\n"

	//shoulder
	if (shoulder)
		if (shoulder.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.has] \icon[getFlatIcon(shoulder)] [shoulder.gender==PLURAL?"some":"a"] [(shoulder.blood_color != "#030303") ? "blood" : "oil"]-stained [shoulder] on [T.his] shoulder.</span>\n"
		else
			msg += "[T.He] [T.has] \icon[getFlatIcon(shoulder)] [examine_item_link(shoulder, "\a [shoulder]")] on [T.his] shoulder.\n"


	//left hand
	if (l_hand)
		if (l_hand.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] holding \icon[getFlatIcon(l_hand)] [l_hand.gender==PLURAL?"some":"a"] [(l_hand.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(l_hand, l_hand.name)] in [T.his] left hand!</span>\n"
		else
			msg += "[T.He] [T.is] holding \icon[getFlatIcon(l_hand)] [examine_item_link(l_hand, "\a [l_hand]")] in [T.his] left hand.\n"

	//right hand
	if (r_hand)
		if (r_hand.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] holding \icon[getFlatIcon(r_hand)] [r_hand.gender==PLURAL?"some":"a"] [(r_hand.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(r_hand, r_hand.name)] in [T.his] right hand!</span>\n"
		else
			msg += "[T.He] [T.is] holding \icon[getFlatIcon(r_hand)] [examine_item_link(r_hand, "\a [r_hand]")] in [T.his] right hand.\n"

	for (var/obj/item/weapon/gun/held_gun in list(l_hand, r_hand))
		if (held_gun.attachment_slots || held_gun.attachments.len || held_gun.firearm_family)
			msg += "[held_gun.weapon_inspect_link("Inspect [T.his] [held_gun.name]")]\n"

	//gloves
	if (gloves && !skipgloves)
		if (gloves.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.has] \icon[getFlatIcon(gloves)] [gloves.gender==PLURAL?"some":"a"] [(gloves.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(gloves, gloves.name)] on [T.his] hands!</span>\n"
		else
			msg += "[T.He] [T.has] \icon[getFlatIcon(gloves)] [examine_item_link(gloves, "\a [gloves]")] on [T.his] hands.\n"
	else if (blood_DNA)
		msg += "<span class='warning'>[T.He] [T.has] [(hand_blood_color != "#030303") ? "blood" : "oil"]-stained hands!</span>\n"

	var/stance_line = combat_stance_examine_line(T)
	if (stance_line)
		msg += "[stance_line]\n"

	//handcuffed?
	if (handcuffed)
		msg += "<span class='warning'>[T.He] [T.is] \icon[getFlatIcon(handcuffed)] handcuffed!</span>\n"

	//buckled
	if (buckled)
		msg += "<span class='warning'>[T.He] [T.is] \icon[getFlatIcon(buckled)] buckled to [buckled]!</span>\n"

	//belt
	if (belt)
		if (belt.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.has] \icon[getFlatIcon(belt)] [belt.gender==PLURAL?"some":"a"] [(belt.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(belt, belt.name)] about [T.his] waist!</span>\n"
		else
			msg += "[T.He] [T.has] \icon[getFlatIcon(belt)] [examine_item_link(belt, "\a [belt]")] about [T.his] waist.\n"

	//shoes
	if (shoes && !skipshoes)
		if (shoes.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.is] wearing \icon[getFlatIcon(shoes)] [shoes.gender==PLURAL?"some":"a"] [(shoes.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(shoes, shoes.name)] on [T.his] feet!</span>\n"
		else
			msg += "[T.He] [T.is] wearing \icon[getFlatIcon(shoes)] [examine_item_link(shoes, "\a [shoes]")] on [T.his] feet.\n"
	else if (feet_blood_DNA)
		msg += "<span class='warning'>[T.He] [T.has] [(feet_blood_color != "#030303") ? "blood" : "oil"]-stained feet!</span>\n"

	//mask
	if (wear_mask && !skipmask)
		var/descriptor = "on [T.his] face"
		if (istype(wear_mask, /obj/item/weapon/grenade))
			descriptor = "in [T.his] mouth"
		if (wear_mask.blood_DNA)
			msg += "<span class='warning'>[T.He] [T.has] \icon[getFlatIcon(wear_mask)] [wear_mask.gender==PLURAL?"some":"a"] [(wear_mask.blood_color != "#030303") ? "blood" : "oil"]-stained [examine_item_link(wear_mask, wear_mask.name)] [descriptor]!</span>\n"
		else
			msg += "[T.He] [T.has] \icon[getFlatIcon(wear_mask)] [examine_item_link(wear_mask, "\a [wear_mask]")] [descriptor].\n"

	//left ear
	if (l_ear && !skipears)
		msg += "[T.He] [T.has] \icon[getFlatIcon(l_ear)] [examine_item_link(l_ear, "\a [l_ear]")] on [T.his] left ear.\n"

	//right ear
	if (r_ear && !skipears)
		msg += "[T.He] [T.has] \icon[getFlatIcon(r_ear)] [examine_item_link(r_ear, "\a [r_ear]")] on [T.his] right ear.\n"

	//ID
	if (wear_id)
		msg += "[T.He] [T.is] wearing \icon[getFlatIcon(wear_id)] [examine_item_link(wear_id, "\a [wear_id]")].\n"

	//Jitters
	if (is_jittery)
		if (jitteriness >= 300)
			msg += "<span class='warning'><b>[T.He] [T.is] convulsing violently!</b></span>\n"
		else if (jitteriness >= 200)
			msg += "<span class='warning'>[T.He] [T.is] extremely jittery.</span>\n"
		else if (jitteriness >= 100)
			msg += "<span class='warning'>[T.He] [T.is] twitching ever so slightly.</span>\n"

	//splints
	for (var/organ in list("l_leg","r_leg","l_arm","r_arm"))
		var/obj/item/organ/external/o = get_organ(organ)
		if (o && o.status & ORGAN_SPLINTED)
			msg += "<span class='warning'>[T.He] [T.has] a splint on [T.his] [o.name]!</span>\n"
	for (var/obj/item/organ/external/o in organs)
		if (o.tourniquet)
			msg += "<span class='warning'>[T.He] [T.has] a tourniquet on [T.his] [o.name]!</span>\n"


	var/distance = get_dist(usr,src)
	if (isghost(usr) || usr.stat == DEAD) // ghosts can see anything
		distance = TRUE
	if (stat)
		msg += "<span class='warning'>[T.He] [T.is]n't responding to anything around [T.him] and seems to be asleep.</span>\n"
		if ((stat == DEAD || losebreath) && distance <= 3)
			msg += "<span class='warning'>[T.He] [T.does] not appear to be breathing.</span>\n"

	if (fire_stacks)
		msg += "[T.He] [T.is] covered in some liquid.\n"
	if (on_fire)
		msg += "<span class='warning'>[T.He] [T.is] on fire!</span>\n"
	msg += "<span class='warning'>"

	msg += "</span>"

	if (away_worked()) // faction_away_work.dm
		msg += "<span class='deadsay'>[T.He] [T.is] busy with the day's work and [T.does] not answer.</span>\n"
	// An agent-controlled character has no key or client but is awake and acting.
	if (!away_worked() && species.show_ssd && (!species.has_organ["brain"] || has_brain()) && stat != DEAD && !agent_character_for(src))
		if (!key)
			msg += "<span class='deadsay'>[T.He] [T.is] [species.show_ssd]. It doesn't look like [T.he] [T.is] waking up anytime soon.</span>\n"
		else if (!client)
			msg += "<span class='deadsay'>[T.He] [T.is] [species.show_ssd].</span>\n"

	var/list/wound_flavor_text = list()
	var/list/is_bleeding = list()

	//old system of checking health was causing problems since monkeys have less total health than humans.

	var/health_percentage = health

	if (istype(user, /mob/living/human) && user:species)
		var/mob/living/human/H = user
		health_percentage = (health/H.species.total_health) * 100

	if (health_percentage <= 75 && health_percentage > 50)//Is the person a little hurt?
		msg += "<span class='warning'><b>[T.He] looks somewhat wounded.\n</b></span>"
	
	if (health_percentage <= 50 && health_percentage > 25)//Hurt.
		msg += "<span class='warning'><b>[T.He] looks wounded.</b></span>\n"

	if (health_percentage <= 25)//Or incredibly hurt.
		msg += "<span class='warning'><b>[T.He] looks incredibly wounded.</b>\n</span>"

	for (var/organ_tag in species.has_limbs)

		var/list/organ_data = species.has_limbs[organ_tag]
		var/organ_descriptor = organ_data["descriptor"]
		var/obj/item/organ/external/E = organs_by_name[organ_tag]
		if (!E)
			wound_flavor_text["[organ_descriptor]"] = "<span class='warning'><b>[T.He] [T.is] missing [T.his] [organ_descriptor].</b></span>\n"
		else if (E.is_stump())
			wound_flavor_text["[organ_descriptor]"] = "<span class='warning'><b>[T.He] [T.has] a stump where [T.his] [organ_descriptor] should be.</b></span>\n"
		else
			continue

	for (var/obj/item/organ/external/temp in organs)
		if (temp)
			if (temp.wounds.len > 0 || temp.open)
				/*if (temp.is_stump() && temp.parent_organ && organs_by_name[temp.parent_organ])
					var/obj/item/organ/external/parent = organs_by_name[temp.parent_organ]
					wound_flavor_text["[temp.name]"] = "<span class='warning'>[T.He] [T.has] [temp.get_wounds_desc()] on [T.his] [parent.name].</span><br>"
				else
					wound_flavor_text["[temp.name]"] = "<span class='warning'>[T.He] [T.has] [temp.get_wounds_desc()] on [T.his] [temp.name].</span><br>"
				*///Removing because they're unneeded bloat descriptions.
				if (temp.status & ORGAN_BLEEDING)
					is_bleeding["[temp.name]"] = "<span class='danger'>[T.His] [temp.name] is bleeding!</span><br>"
			else
				wound_flavor_text["[temp.name]"] = ""
			if (temp.dislocated == 2)
				wound_flavor_text["[temp.name]"] += "<span class='warning'>[T.His] [temp.joint] is dislocated!</span><br>"
			if (((temp.status & ORGAN_BROKEN) && temp.brute_dam > temp.min_broken_damage) || (temp.status & ORGAN_MUTATED))
				wound_flavor_text["[temp.name]"] += "<span class='warning'>[T.His] [temp.name] is shattered!</span><br>"

	//Handles the text strings being added to the actual description.
	//If they have something that covers the limb, and it is not missing, put flavortext.  If it is covered but bleeding, add other flavortext.


	for (var/limb in wound_flavor_text)//Unneeded.
		msg += wound_flavor_text[limb]
		is_bleeding[limb] = null
	for (var/limb in is_bleeding)
		msg += is_bleeding[limb]
	for (var/implant in get_visible_implants(0))
		msg += "<span class='danger'>[src] [T.has] \a [implant] sticking out of [T.his] flesh!</span>\n"
	if (gender == MALE && circumcised && !w_uniform && !wear_suit)
		msg += "<span class='danger'>[src] is circumcised!</span>\n"

	msg += dental_examine_text(T) // dentistry.dm

	msg += drug_examine_text(T)

	if (print_flavor_text()) msg += "[print_flavor_text()]\n"

	msg += "*---------*</span>"
	if (pose)
		if ( findtext(pose,".",length(pose)) == FALSE && findtext(pose,"!",length(pose)) == FALSE && findtext(pose,"?",length(pose)) == FALSE )
			pose = addtext(pose,".") //Makes sure all emotes end with a period.
		msg += "\n[T.He] [T.is] [pose]"
	if (map && !map.civilizations && map.ID != MAP_LITTLE_CREEK && map.ID != MAP_GULAG13 && map.ID != MAP_THE_ART_OF_THE_DEAL && map.ID != MAP_OCCUPATION && map.ID != MAP_WIZARD_BOY)
		if (original_job)
			if (ishuman(user) && user != src)
				var/mob/living/human/H = user
				if (H.original_job)
					if (H.original_job.base_type_flag() == original_job.base_type_flag()) // when you ghost, mind.assigned_job is set to null
						if (original_job.en_meaning)
							msg += "<br><i>You recognize [T.him] as a <b>[original_job.title] ([original_job.en_meaning])</b>.</i>"
						else
							msg += "<br><i>You recognize [T.him] as a <b>[original_job.title]</b>.</i>"
					else // examining someone on another team

			else if (isobserver(user))
				msg += "<br><i>[T.He] [T.is] a [original_job.title].</i>"
	else if (map.ID == MAP_LITTLE_CREEK)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			if (H.original_job)
				if (H.original_job_title == original_job_title && original_job_title == "East Side Gang")
					msg += "<br><i>You recognize [T.him] as a fellow <b>[original_job.title] member</b>!</i>"
				else if (H.original_job_title == original_job_title && original_job_title == "West Side Gang")
					msg += "<br><i>You recognize [T.him] as a fellow <b>[original_job.title] member</b>!</i>"

	else if (map.ID == MAP_GULAG13)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			if (istype(H.original_job, /datum/job/civilian/prisoner) && istype(original_job, /datum/job/civilian/prisoner))
				msg += "<br><i>You recognize [T.him] as a prisoner named <b>[real_name]</b>.</i>"
				if (H.nationality == nationality)
					msg += "<br><i>You recognize [T.him] as a fellow <b>[H.nationality]</b>!</i>"
				if (H.original_job.title == "Collaborator" && original_job.title == H.original_job.title)
					msg += "<br><i>You recognize [T.him] as a fellow <b>collaborator</b>!</i>"
			if (H.faction_text == "RUSSIAN" && original_job.title == "Collaborator")
				msg += "<br><i>You recognize [T.him] as a <b>collaborator</b>!</i>"
	else if (map.ID == MAP_THE_ART_OF_THE_DEAL)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			if (H.civilization == "Sheriff Office" && src.civilization == "Sheriff Office")
				msg += "<br><i>[T.He] is a member of the Sheriff Office.</i>"
			if (H.civilization == "Government" && src.civilization == "Sheriff Office")
				msg += "<br><i>[T.He] is a member of the Sheriff Office.</i>"
			if (src.civilization == "Government")
				msg += "<br><i>[T.He] is a member of the Government.</i>"
			if (src.gun_permit && H.civilization == "Sheriff Office")
				msg += "<br><b>[T.He] has a valid gun permit.</b></b>"
	else if (map.ID == MAP_OCCUPATION)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			if (istype(H.original_job, /datum/job/civilian/ukrainian/occupation) && istype(original_job, /datum/job/civilian/ukrainian/occupation))
				msg += "<br><i>You recognize [T.him] as a fellow Partisan named <b>[real_name]</b>.</i>"
			if (istype(H.original_job, /datum/job/civilian/occupation) && istype(original_job, /datum/job/civilian/occupation))
				if (H.nationality == nationality)
					msg += "<br><i>You recognize [T.him] as a fellow <b>[H.nationality]</b>!</i>"
				if (H.original_job_title == "Auxillary Police" && original_job_title == H.original_job_title)
					msg += "<br><i>You recognize [T.him] as a fellow <b>Auxiliary Police</b>!</i>"
			if (H.faction_text == "GERMAN" && original_job_title == "Auxillary Police")
				msg += "<br><i>You recognize [T.him] as a <b>collaborator</b>!</i>"

	else if (map.ID == MAP_WIZARD_BOY)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			var/obj/map_metadata/wizard_boy/WB = map
			if (istype(WB) && H.ckey && src.ckey && WB.is_moldy_man(H.ckey) && WB.is_moldy_man(src.ckey))
				msg += "<br><i>You recognise [T.him] as a fellow moldy man!</i>"

	else if (map.civilizations)
		if (ishuman(user) && user != src)
			var/mob/living/human/H = user
			if (map.ID == MAP_NATIONSRP || map.ID == MAP_NATIONSRPMED || map.ID == MAP_NATIONSRP_WW2 || map.ID == MAP_NATIONSRP_COLDWAR)
				if (H.original_job_title == original_job_title)
					if (original_job_title == "Civilization A Citizen")
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_a]</b>.</i></font>"
					else
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_b]</b>.</i></font>"
				else
					if (original_job_title == "Civilization A Citizen")
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_a]</b>.</font></i>"
					else
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_b]</b>.</font></i>"

			if (map.ID == MAP_NATIONSRP_COLDWAR_CMP)
				if (H.original_job_title == original_job_title)
					if (original_job_title == "Redmenian Civilian")
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_a]</b>.</i></font>"
					else
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_b]</b>.</i></font>"
				else
					if (original_job_title == "Redmenian Civilian")
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_a]</b>.</font></i>"
					else
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_b]</b>.</font></i>"

			if (map.ID == MAP_NATIONSRP_TRIPLE)
				if (H.original_job_title == original_job_title)
					if (original_job_title == "Civilization A Citizen")
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_a]</b>.</i></font>"
					else if (original_job_title == "Civilization B Citizen")
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_b]</b>.</i></font>"
					else
						msg += "<br><i><font color='green'>You recognize [T.him] as a citizen of your nation, <b>[civname_c]</b>.</i></font>"
				else
					if (original_job_title == "Civilization A Citizen")
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_a]</b>.</font></i>"
					else if (original_job_title == "Civilization B Citizen")
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_b]</b>.</font></i>"
					else
						msg += "<br><font color='red'><i>[T.He] is a citizen of the <b>[civname_c]</b>.</font></i>"

			if (!real_life_parity_world() && H.religion == religion && religion_style == "Cultists" && religious_clergy == "Cultists")
				msg += "<br><i>You recognize [T.him] as an ordained <b>Cultist</b> of your cult, <b>[religion]</b>.</i>"
			else if (!real_life_parity_world() && H.religion == religion && religion_style == "Cultists" && religious_clergy != "Cultists")
				msg += "<br><i>You recognize [T.him] as a member of your cult, <b>[religion]</b>.</i>"
			else if (real_life_parity_world() && H.religion != "none" && H.religion_style == "Cultists")
				var/obj/item/clothing/accessory/armband/talisman/TAL = null
				for (var/obj/item/W in list(l_hand, r_hand, belt, head))
					if (istype(W, /obj/item/clothing/accessory/armband/talisman))
						TAL = W
						break
				if (!TAL && istype(w_uniform, /obj/item/clothing/under))
					var/obj/item/clothing/under/U = w_uniform
					for (var/obj/item/clothing/accessory/A in U.accessories)
						if (istype(A, /obj/item/clothing/accessory/armband/talisman))
							TAL = A
							break
				if (!TAL && istype(wear_suit, /obj/item/clothing/suit))
					var/obj/item/clothing/suit/SU = wear_suit
					for (var/obj/item/clothing/accessory/A in SU.accessories)
						if (istype(A, /obj/item/clothing/accessory/armband/talisman))
							TAL = A
							break
				if (TAL && TAL.religion == H.religion)
					msg += "<br><i>You notice a cult talisman of <b>[TAL.religion]</b> on [T.him].</i>"

			if (H.civilization == civilization && civilization != "none") // when you ghost, mind.assigned_job is set to null
				msg += "<br><i>You recognize [T.him] as a member of your faction, <b>[civilization]</b>.</i>"
				var/list/civ_data = map.custom_civs[H.civilization]
				if (civ_data && civ_data[4])
					var/mob/living/human/L = civ_data[4]
					if (L.real_name == real_name)
						msg += "<br><b>[T.He] is the leader of your faction.</b>"

			else if (civilization == "none")
				msg += "<br><i>[T.He] is a nomad. [T.He] has no faction</b>.</i>"
			else
				msg += "<br><i>[T.He] [T.is] a member of <b>[civilization]</b>.</i>"
			if (user.find_trait("Empathetic"))
				var/md
				switch(mood_tier(mood))
					if(MOOD_TIER_HORRIBLE)
						md = "seems to be in a horrible mood!"
					if(MOOD_TIER_BAD)
						md = "seems to be in a bad mood."
					if(MOOD_TIER_NEUTRAL)
						md = "seems to be in a neutral mood."
					if(MOOD_TIER_GOOD)
						md = "seems to be in a good mood."
					if(MOOD_TIER_EXCELLENT)
						md = "seems to be in an excellent mood!"
				msg += "<br><i>[T.He] [md]</b>.</i>"
		else if (isobserver(user))
			if (civilization != "none")
				msg += "<br><i>[T.He] [T.is] a member of <b>[civilization]</b>.</i>"
			else
				msg += "<br><i>[T.He] is a nomad. [T.He] has no faction</b>.</i>"

		else if (ishuman(user) && user == src)
			var/mob/living/human/H = user
			if (H.civilization != "none")
				msg += "<br><i>You belong to <b>[H.civilization]</b>.</i>"
				var/list/civ_data = map.custom_civs[H.civilization]
				if (civ_data && civ_data[4])
					var/mob/living/human/L = civ_data[4]
					if (L.real_name == H.real_name)
						msg += "<br><b>You are the leader of your group.</b>"
		if (left_factions.len && ishuman(user))
			for (var/i in left_factions)
				if (i[2]>world.realtime)
					msg += "<br><font color='red'>[T.He] has abandoned <b>[i[1]]</b> recently!</font>"
		if (civilization && civilization != "none")
			var/rename_notice = map.faction_rename_notice(civilization)
			if (rename_notice)
				msg += "<br><i>[rename_notice]</i>"
			var/nation = nation_name_of_faction(civilization)
			if (nation)
				msg += "<br><i>[T.He] [T.is] a citizen of [html_encode(nation)].</i>"
	if (find_trait("Menacing") && user != src && stat != DEAD)
		msg += "<br><span class='warning'>[T.He] [T.has] a dangerous look about [T.him].</span>"
	msg += arcane_apostate_examine(user) // arcane_apostate.dm
	msg += heteromorph_examine(user) // heteromorph.dm
	msg += taboo_examine(user) // taboo_powers.dm
	for (var/v in TRUE to embedded.len)
		msg += "<a href='?src=\ref[src];remove_embedded=[v]'>Remove [embedded[v]]</a>"

	if (hair_can_tie_back() && (user == src || (!hair_has_work_cover() && hair_tied_back)))
		msg += "<br><b>Hair:</b> [hair_tied_back ? "Tied back" : "Worn loose"]."
	if (user == src)
		msg += "<br><b>Wetness:</b> [get_wetness_description()]."
	to_chat(user, msg)

/mob/living/human/Topic(href, href_list[], hsrc)

	..()

	if (href_list["remove_embedded"])
		var/mob/living/user = usr
		var/v = text2num(href_list["remove_embedded"])
		if (!isnum(v) || round(v) != v || v < 1 || v > embedded.len)
			return
		var/obj/embedded_obj = embedded[v]
		if (!istype(embedded_obj) || QDELETED(embedded_obj))
			return
		if (!istype(user) || QDELETED(user) || QDELETED(src) || user.incapacitated() || user.restrained() || !user.Adjacent(src))
			return
		visible_message("<span class = 'danger'>[user] starts to pull \the [embedded_obj] out of [src].</span>")
		if (do_after(user, 15 * embedded_obj.w_class, src))
			if (QDELETED(user) || QDELETED(src) || user.incapacitated() || user.restrained() || !user.Adjacent(src))
				return
			if (!(embedded_obj in embedded) || QDELETED(embedded_obj))
				return
			visible_message("<span class = 'danger'>[user] pulls \the [embedded_obj] out of [src]!</span>")
			emote("painscream")
			adjustBruteLoss(rand(10,15))
			embedded -= embedded_obj
			embedded_obj.forceMove(get_turf(src))

	if (href_list["examine_item"])
		var/mob/viewer = usr
		var/obj/item/I = locate(href_list["examine_item"]) in examine_visible_items()
		if (I && viewer && !viewer.stat && !is_blind(viewer) && (src in view(viewer)) && los_read_allowed(viewer, src, "examine"))
			viewer.examine_details(I)

/// Returns a link that examines item I, worn or held by this mob, showing text.
/mob/living/human/proc/examine_item_link(obj/item/I, text)
	return "<a href='?src=\ref[src];examine_item=\ref[I]'>[text]</a>"

/// Returns the worn and held items an onlooker can see: covered slots (gloves under a suit's sleeves, a mask under a helmet) are left out.
/mob/living/human/proc/examine_visible_items()
	. = list()
	var/hide_flags = 0
	if (wear_suit)
		hide_flags |= wear_suit.flags_inv & (HIDEGLOVES|HIDEJUMPSUIT|HIDESHOES)
	if (head)
		hide_flags |= head.flags_inv & (HIDEMASK|HIDEEARS)
	for (var/obj/item/I in list(head, wear_suit, back, shoulder, l_hand, r_hand, belt, wear_id))
		. += I
	if (w_uniform && !(hide_flags & HIDEJUMPSUIT)) . += w_uniform
	if (gloves && !(hide_flags & HIDEGLOVES)) . += gloves
	if (shoes && !(hide_flags & HIDESHOES)) . += shoes
	if (wear_mask && !(hide_flags & HIDEMASK)) . += wear_mask
	if (!(hide_flags & HIDEEARS))
		for (var/obj/item/I in list(l_ear, r_ear))
			. += I
