/* Filing cabinets!
 * Contains:
 *		Filing Cabinets
 *		Security Record Cabinets
 *		Medical Record Cabinets
 */


/*
 * Filing Cabinets
 */
/obj/structure/filingcabinet
	name = "filing cabinet"
	desc = "A large cabinet with drawers."
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "filingcabinet"
	density = TRUE
	anchored = TRUE
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = TRUE

/obj/structure/filingcabinet/chestdrawer
	name = "chest drawer"
	icon_state = "chestdrawer"

/obj/structure/filingcabinet/chestdrawer/wood
	name = "wooden document drawers"
	desc = "Peg-joined wooden drawers for papers, paper bundles and folders."
	color = "#A07449"


/obj/structure/filingcabinet/filingcabinet	//not changing the path to avoid unnecessary map issues, but please don't name stuff like this in the future -Pete
	icon_state = "tallcabinet"

/// Returns TRUE when item I is a paper, paper bundle or folder that can be filed.
/obj/structure/filingcabinet/proc/is_fileable_document(obj/item/I)
	return istype(I, /obj/item/weapon/paper) || istype(I, /obj/item/weapon/paper_bundle) || istype(I, /obj/item/weapon/folder)

/obj/structure/filingcabinet/initialize()
	for (var/obj/item/I in loc)
		if (is_fileable_document(I))
			I.loc = src


/obj/structure/filingcabinet/attackby(obj/item/P as obj, mob/user as mob)
	if (is_fileable_document(P))
		var/mob/living/holder = user
		if (!istype(holder) || !holder.transfer_held_item_to(P, src) || QDELETED(src))
			return
		to_chat(user, "<span class='notice'>You put [P] in [src].</span>")
		icon_state = "[initial(icon_state)]-open"
		sleep(5)
		icon_state = initial(icon_state)
		updateUsrDialog()
	else if (istype(P, /obj/item/weapon/wrench))
		if (wall_mount_holds(user))
			return
		playsound(loc, 'sound/items/Ratchet.ogg', 50, TRUE)
		anchored = !anchored
		to_chat(user, "<span class='notice'>You [anchored ? "wrench" : "unwrench"] \the [src].</span>")
	else
		to_chat(user, "<span class='notice'>You can't put [P] in [src]!</span>")


/obj/structure/filingcabinet/attack_hand(mob/user as mob)
	if (contents.len <= 0)
		to_chat(user, "<span class='notice'>\The [src] is empty.</span>")
		return

	ui_interact(user)

/obj/structure/filingcabinet/ui_actions(ui_key)
	return list("retrieve", "read")

/obj/structure/filingcabinet/ui_interact(mob/user, ui_key = "main", var/datum/nanoui/ui = null, var/force_open = TRUE)
	if (!contents.len)
		GLOB.nanomanager.close_user_uis(user, src)
		return
	// Filed by name, so a drawer reads like an index. Papers can be read in place.
	var/list/by_name = list()
	for (var/obj/item/P in src)
		by_name += P
	by_name = sortAtom(by_name)
	var/list/items = list()
	for (var/obj/item/P in by_name)
		var/list/buttons = list()
		if (istype(P, /obj/item/weapon/paper))
			buttons += list(panel_button("Read", "read", "\ref[P]"))
		buttons += list(panel_button("Take", "retrieve", "\ref[P]"))
		items += list(panel_item(P.name, buttons = buttons))
	open_panel(user, name, 380, 420, list(panel_section("Filed", items = items)), ui = ui, force_open = force_open)

/obj/structure/filingcabinet/Topic(href, href_list)
	if (!usr || usr.stat || usr.restrained() || !Adjacent(usr))
		return
	if (href_list["read"])
		var/obj/item/weapon/paper/R = locate(href_list["read"])
		if (istype(R) && R.loc == src)
			R.show_document(usr, FALSE, "filing", src)
		return
	if (href_list["retrieve"])
		//var/retrieveindex = text2num(href_list["retrieve"])
		var/obj/item/P = locate(href_list["retrieve"])//contents[retrieveindex]
		if (istype(P) && (P.loc == src) && Adjacent(usr))
			usr.put_in_hands(P)
			updateUsrDialog()
			icon_state = "[initial(icon_state)]-open"
			spawn(0)
				sleep(5)
				icon_state = initial(icon_state)

/*
/*
 * Security Record Cabinets
 */
/obj/structure/filingcabinet/security
	var/virgin = TRUE


/// Fills the cabinet with security record folders the first time it is used.
/obj/structure/filingcabinet/security/proc/populate()
	if (virgin)
		for (var/datum/data/record/G in data_core.general)
			var/datum/data/record/S
			for (var/datum/data/record/R in data_core.security)
				if ((R.fields["name"] == G.fields["name"] || R.fields["id"] == G.fields["id"]))
					S = R
					break
			var/obj/item/weapon/paper/P = new /obj/item/weapon/paper(src)
			P.info = "<CENTER><b>Security Record</b></CENTER><BR>"
			P.info += "Name: [G.fields["name"]] ID: [G.fields["id"]]<BR>\nSex: [G.fields["sex"]]<BR>\nAge: [G.fields["age"]]<BR>\nFingerprint: [G.fields["fingerprint"]]<BR>\nPhysical Status: [G.fields["p_stat"]]<BR>\nMental Status: [G.fields["m_stat"]]<BR>"
			P.info += "<BR>\n<CENTER><b>Security Data</b></CENTER><BR>\nCriminal Status: [S.fields["criminal"]]<BR>\n<BR>\nMinor Crimes: [S.fields["mi_crim"]]<BR>\nDetails: [S.fields["mi_crim_d"]]<BR>\n<BR>\nMajor Crimes: [S.fields["ma_crim"]]<BR>\nDetails: [S.fields["ma_crim_d"]]<BR>\n<BR>\nImportant Notes:<BR>\n\t[S.fields["notes"]]<BR>\n<BR>\n<CENTER><b>Comments/Log</b></CENTER><BR>"
			var/counter = TRUE
			while (S.fields["com_[counter]"])
				P.info += "[S.fields["com_[counter]"]]<BR>"
				counter++
			P.info += "</TT>"
			P.name = "Security Record ([G.fields["name"]])"
			virgin = FALSE	//tabbing here is correct- it's possible for people to try and use it
						//before the records have been generated, so we do this inside the loop.
	..()

/obj/structure/filingcabinet/security/attack_hand()
	populate()
	..()

/obj/structure/filingcabinet/security/attack_tk()
	populate()
	..()

/*
 * Medical Record Cabinets
 */
/obj/structure/filingcabinet/medical
	var/virgin = TRUE

/// Fills the cabinet with medical record folders the first time it is used.
/obj/structure/filingcabinet/medical/proc/populate()
	if (virgin)
		for (var/datum/data/record/G in data_core.general)
			var/datum/data/record/M
			for (var/datum/data/record/R in data_core.medical)
				if ((R.fields["name"] == G.fields["name"] || R.fields["id"] == G.fields["id"]))
					M = R
					break
			if (M)
				var/obj/item/weapon/paper/P = new /obj/item/weapon/paper(src)
				P.info = "<CENTER><b>Medical Record</b></CENTER><BR>"
				P.info += "Name: [G.fields["name"]] ID: [G.fields["id"]]<BR>\nSex: [G.fields["sex"]]<BR>\nAge: [G.fields["age"]]<BR>\nFingerprint: [G.fields["fingerprint"]]<BR>\nPhysical Status: [G.fields["p_stat"]]<BR>\nMental Status: [G.fields["m_stat"]]<BR>"

				P.info += "<BR>\n<CENTER><b>Medical Data</b></CENTER><BR>\nBlood Type: [M.fields["b_type"]]<BR>\nDNA: [M.fields["b_dna"]]<BR>\n<BR>\nMinor Disabilities: [M.fields["mi_dis"]]<BR>\nDetails: [M.fields["mi_dis_d"]]<BR>\n<BR>\nMajor Disabilities: [M.fields["ma_dis"]]<BR>\nDetails: [M.fields["ma_dis_d"]]<BR>\n<BR>\nAllergies: [M.fields["alg"]]<BR>\nDetails: [M.fields["alg_d"]]<BR>\n<BR>\nCurrent Diseases: [M.fields["cdi"]] (per disease info placed in log/comment section)<BR>\nDetails: [M.fields["cdi_d"]]<BR>\n<BR>\nImportant Notes:<BR>\n\t[M.fields["notes"]]<BR>\n<BR>\n<CENTER><b>Comments/Log</b></CENTER><BR>"
				var/counter = TRUE
				while (M.fields["com_[counter]"])
					P.info += "[M.fields["com_[counter]"]]<BR>"
					counter++
				P.info += "</TT>"
				P.name = "Medical Record ([G.fields["name"]])"
			virgin = FALSE	//tabbing here is correct- it's possible for people to try and use it
						//before the records have been generated, so we do this inside the loop.
	..()

/obj/structure/filingcabinet/medical/attack_hand()
	populate()
	..()

/obj/structure/filingcabinet/medical/attack_tk()
	populate()
	..()
*/
