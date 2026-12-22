// ============================================================
// The God role. Hidden mechanic: keep it out of changelog lines, the wiki
// and the public Crafting Atlas.
// ------------------------------------------------------------
// A player given the rank "God" (DIVINE_GOD_RANK) in the admins file holds no
// staff rights at all: no admin datum, no holder, no admin verbs. They get
// only what a god needs - Divine Patron and Divine Sight - and only for the
// god staff gave them (Divine Patron > Pantheon > Give a god player a god, or
// Hand over a god). They can't rename their god, see who plays other gods,
// see players' keys or karma, tend repositories, list the stained, hand out
// heteromorph forms or open the Admin Map. A Champion who became a minor god
// (divine_rising.dm) has the same role without a line in the admins file.
//
// Every divine tool checks divine_rights() instead of R_ADMIN: true for staff
// with admin rights and for God-role players. Staff-only tools keep R_ADMIN.
// ============================================================

// ckey -> TRUE for every God-role player in the admins file. Rebuilt by
// load_admins() and the Permissions Panel.
var/global/list/divine_god_role = null

/proc/divine_god_role_reset()
	divine_god_role = list()

/proc/divine_god_role_add(who)
	who = ckey(who)
	if (!who)
		return FALSE
	if (!islist(divine_god_role))
		divine_god_role = list()
	divine_god_role[who] = TRUE
	return TRUE

/proc/divine_god_role_remove(who)
	who = ckey(who)
	if (!who || !islist(divine_god_role) || !(who in divine_god_role))
		return FALSE
	divine_god_role -= who
	return TRUE

// who: a ckey, a client or a mob.
/proc/divine_god_role_has(who)
	if (ismob(who))
		var/mob/M = who
		who = M.ckey
	else if (istype(who, /client))
		var/client/C = who
		who = C.ckey
	if (!istext(who))
		return FALSE
	who = ckey(who)
	if (islist(divine_god_role) && divine_god_role[who])
		return TRUE
	return divine_minor_player(who) ? TRUE : FALSE // divine_rising.dm: a Champion staff let become a minor god

// Staff with admin rights. They see keys, karma and every staff tool.
/proc/divine_staff_client(client/C)
	return C && C.holder && (C.holder.rights & R_ADMIN)

// May this client act as a god at all?
/proc/divine_client_allowed(client/C)
	return C && (divine_staff_client(C) || divine_god_role_has(C.ckey))

// check_rights(R_ADMIN) for divine tools: staff with admin rights or a
// God-role player. Agents keep their own admin-rights check.
/proc/divine_rights(mob/user = usr, show_msg = TRUE)
	var/client/C = null
	if (istype(user, /client))
		C = user
	else if (user && user.client)
		C = user.client
	if (!C && istype(user, /mob/agent_proxy))
		var/mob/agent_proxy/P = user
		return P.has_rights(R_ADMIN)
	if (divine_client_allowed(C))
		return TRUE
	if (show_msg && user)
		to_chat(user, "<font color='red'>Error: Only staff and gods may do that.</font>")
	return FALSE

// Gives or takes the god verbs after a login, an admins reload or a rank change.
// Staff get these verbs with their admin verbs instead.
/client/proc/divine_god_role_verbs()
	var/list/god_verbs = list(/client/proc/cmd_admin_divine_patron, /client/proc/divine_sight)
	if (holder)
		return
	if (divine_god_role_has(ckey))
		verbs |= god_verbs
	else
		verbs -= god_verbs
		if (isghost(mob))
			var/mob/observer/ghost/G = mob
			G.divine_sight_stop()

/proc/divine_god_role_refresh_clients()
	for (var/client/C in clients)
		C.divine_god_role_verbs()

// How a god sees a person in its menus: staff see the key, a God-role
// player only the character's name.
/client/proc/divine_who(mob/M)
	if (!M)
		return "someone"
	if (divine_staff_client(src))
		return "[M.real_name] ([M.ckey ? M.ckey : "no player"])"
	return M.real_name

// Hidden karma is for staff only.
/client/proc/divine_karma_badge(who_ckey)
	return (who_ckey && divine_staff_client(src)) ? karma_staff_badge(who_ckey) : ""

// ---- Prayer links for God-role players ------------------------------------------
// Staff links go through ?_src_=holder, which a God-role player doesn't have.

var/global/datum/divine_god_links/divine_god_links_datum = null

/datum/divine_god_links

/proc/divine_god_links()
	if (!divine_god_links_datum)
		divine_god_links_datum = new /datum/divine_god_links
	return divine_god_links_datum

/datum/divine_god_links/Topic(href, href_list)
	if (!usr || !usr.client || !divine_rights(usr))
		return
	if (href_list["divine_reply"])
		var/mob/M = locate(href_list["divine_reply"])
		if (ismob(M))
			usr.client.divine_answer_prayer(M)
	else if (href_list["divine_invite"])
		var/mob/M = locate(href_list["divine_invite"])
		if (ismob(M))
			usr.client.divine_invite_follower(M)

// The prayer line a God-role player sees: no keys, karma or staff links.
/proc/divine_god_prayer_text(mob/M, deity_label, answer_kind, msg)
	var/link = ""
	if (answer_kind)
		link = " (<a href='?src=\ref[divine_god_links()];divine_[answer_kind]=\ref[M]'>[answer_kind == "reply" ? "Answer" : "Invite"]</a>)"
	return "<span class='notice'><b><font color=purple>PRAY[deity_label ? " to [deity_label]" : ""]: </font>[M.real_name][link]:</b> [msg]</span>"

// Divine Sight for a God-role player in a body: step out of it like an
// admin ghost, without the admin ghost's sight or powers.
/client/proc/divine_god_role_ghost()
	if (holder || !divine_god_role_has(ckey) || isghost(mob) || istype(mob, /mob/new_player))
		return
	if (ishuman(mob))
		var/mob/living/human/H = mob
		H.handle_look_stuff(TRUE)
	var/mob/body = mob
	var/mob/observer/ghost/ghost = body.ghostize(1)
	if (body && ghost)
		body.teleop = ghost
		if (!body.key)
			body.key = "@[key]"
