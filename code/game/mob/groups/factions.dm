/// Gives this human the verbs a nomad uses for factions.
/mob/living/human/proc/make_nomad()
	if (map.nomads)
		verbs += /mob/living/human/proc/create_faction
		verbs += /mob/living/human/proc/abandon_faction
		verbs += /mob/living/human/proc/transfer_faction
		verbs += /mob/living/human/proc/become_leader
		verbs += /mob/proc/faction_list
		verbs += /mob/proc/religion_list
		verbs += /mob/living/human/proc/create_company
		verbs += /mob/living/human/proc/transfer_company_stock
		verbs += /mob/living/human/proc/recruitment_applications
		verbs += /mob/living/human/proc/set_faction_member_limit
		verbs += /mob/living/human/proc/nation_menu
		verbs += /mob/living/human/proc/faction_offices
		verbs += /mob/living/human/proc/faction_justice
		verbs += /mob/living/human/proc/faction_stockpiles_menu
		verbs += /mob/living/human/proc/faction_towns_menu
		verbs += /mob/living/human/proc/faction_work_details_menu
		verbs += /mob/living/human/proc/faction_vehicles_menu
		verbs += /mob/living/human/proc/while_away_menu
		verbs += /mob/living/human/proc/faction_papers
		verbs += /mob/living/human/proc/faction_treaties
		verbs += /mob/living/human/proc/province_holdings
		verbs += /mob/living/human/proc/faction_island
		verbs += /mob/living/human/proc/province_defence_window

/// Gives this human the verbs used in civilization maps for factions.
/mob/living/human/proc/make_nation()
	if (map.civilizations)
		verbs += /mob/living/human/proc/create_faction
		verbs += /mob/living/human/proc/abandon_faction
		verbs += /mob/living/human/proc/transfer_faction
		verbs += /mob/living/human/proc/become_leader
		verbs += /mob/proc/religion_list
		verbs += /mob/living/human/proc/create_religion
		verbs += /mob/living/human/proc/abandon_religion
		verbs += /mob/living/human/proc/clergy
		verbs += /mob/living/human/proc/create_company
		verbs += /mob/living/human/proc/transfer_company_stock
		verbs += /mob/living/human/proc/recruitment_applications
		verbs += /mob/living/human/proc/set_faction_member_limit
		verbs += /mob/living/human/proc/nation_menu
		verbs += /mob/living/human/proc/faction_offices
		verbs += /mob/living/human/proc/faction_justice
		verbs += /mob/living/human/proc/faction_stockpiles_menu
		verbs += /mob/living/human/proc/faction_towns_menu
		verbs += /mob/living/human/proc/faction_work_details_menu
		verbs += /mob/living/human/proc/faction_vehicles_menu
		verbs += /mob/living/human/proc/while_away_menu
		verbs += /mob/living/human/proc/faction_papers
		verbs += /mob/living/human/proc/faction_treaties
		verbs += /mob/living/human/proc/province_holdings
		verbs += /mob/living/human/proc/faction_island
		verbs += /mob/living/human/proc/province_defence_window

/// Gives this human the verbs a tribesman uses.
/mob/living/human/proc/make_tribesman()
	verbs += /mob/living/human/proc/transfer_faction
	verbs += /mob/living/human/proc/become_leader
	verbs += /mob/proc/faction_list
	verbs += /mob/proc/religion_list
	verbs += /mob/living/human/proc/create_religion
	verbs += /mob/living/human/proc/abandon_religion
	verbs += /mob/living/human/proc/clergy
	verbs += /mob/living/human/proc/create_company
	verbs += /mob/living/human/proc/transfer_company_stock

/// Gives this human the company verbs of a businessman.
/mob/living/human/proc/make_businessman()
	verbs += /mob/living/human/proc/create_company
	verbs += /mob/living/human/proc/transfer_company_stock

// Verbs are never saved, so a body restored from a persistent save comes back
// without the role verbs its job's equip() granted (Create Faction, Abandon
// Faction, Create Company, ...). Re-grant the map-wide ones on restore.
/mob/living/human/after_load()
	. = ..()
	restore_role_verbs()

/// Gives back the role verbs this human's map and faction standing entitle them to.
/mob/living/human/proc/restore_role_verbs()
	if (!map)
		return
	if (map.nomads)
		// A bare body (region travel, edge crossing) never ran a job, so it
		// keeps the mob default title. Recruiting, research levels and the
		// faction HUD all key on "Nomad", so name the role it now plays.
		if (original_job_title == initial(original_job_title))
			original_job_title = "Nomad"
		make_nomad()
	else if (map.civilizations)
		make_nation()
	restore_faction_privilege_verbs()

/mob/New()
	..()
	if (map && map.nomads)
		verbs += /mob/proc/faction_list
		verbs += /mob/proc/religion_list

/////////////   FACTIONS   /////////////

// The map types where players may found their own factions -- the condition
// the Create Faction verb has always gated on.
/// Returns TRUE when players can found their own factions on this map.
/obj/map_metadata/proc/allows_custom_factions()
	return nomads == TRUE || nationsrp

// except_faction: a faction renaming itself may take back its own old name.
/// Returns TRUE when name is already used by a faction, other than except_faction.
/obj/map_metadata/proc/faction_name_taken(name, except_faction = null)
	for (var/i = 1, i <= custom_faction_nr.len, i++)
		if (custom_faction_nr[i] == name)
			return TRUE
	// Map-defined factions (e.g. the Tribes clans) live only in custom_civs.
	if (name in custom_civs)
		return TRUE
	// A recently renamed faction's old name stays reserved while examining
	// it still shows "X was recently renamed" (see faction_rename.dm).
	for (var/current in faction_renames)
		if (current != except_faction && faction_previous_name(current) == name)
			return TRUE
	return FALSE

// The whole founding flow -- name, symbol drawing, and the founding itself --
// happens in one Faction Creation window (see faction_creation.dm) instead
// of the old chain of separate popup dialogs.
/// Verb to create a new faction.
/mob/living/human/proc/create_faction()
	set name = "Create Faction"
	set category = "Faction"

	if (!ishuman(src))
		return
	if (!map || !map.allows_custom_factions())
		to_chat(usr, SPAN_WARNING("You cannot create a faction in this map."))
		return
	if (faction_barred)
		to_chat(usr, SPAN_WARNING("You can't belong to a faction."))
		return
	if (civilization != "none")
		to_chat(usr, SPAN_WARNING("You are already in a faction. Abandon it first."))
		return
	var/datum/nano_module/faction_creation/wizard = new(src, src)
	wizard.ui_interact(src)


/// Verb to abandon your faction.
/mob/living/human/proc/abandon_faction()
	set name = "Abandon Faction"
	set category = "Faction"
	var/mob/living/human/U

	if (istype(src, /mob/living/human))
		U = src
	else
		return
	if (map.nomads == TRUE || map.nationsrp)
		if (U.civilization == "none")
			to_chat(usr, "You are not part of any faction.")
			return
		else
			var/faction = U.civilization
			var/confirmation = WWinput(src, "Are you sure you want to leave your faction? Every character of your house leaves with you. You won't be able to re-join it for 24 hours, and everyone will know you're a former member.", "", "Stay in faction", list("Leave", "Stay in faction"))
			if (confirmation != "Leave" || U.civilization != faction)
				return
			else
				faction_leaving_proc()
	else
		to_chat(usr, SPAN_WARNING("You cannot leave a faction in this map."))
		return


// Leaving takes the character's whole house out (faction_houses.dm): each of
// its characters leaves, and the house loses its roster place and starts the
// 24-hour rejoin cooldown.
/// Removes this human from their faction. Returns FALSE when they have none.
/mob/living/human/proc/faction_leaving_proc()
	if (civilization == null || civilization == "none")
		return FALSE
	if (map)
		map.faction_house_move(faction_house_key(src), "none", src, TRUE)
	else
		faction_depart(TRUE)
	to_chat(src, "You left your faction. You are now a Nomad.")
	return TRUE

// This one character leaves its faction: the activity record, its rejoin
// cooldown, the leader seat if it held it, its research appointment and every
// privilege. The house's roster place is faction_house_move()'s to change.
/// Makes this human leave their faction, optionally starting a rejoin cooldown. Returns FALSE when they have none.
/mob/living/human/proc/faction_depart(cooldown = TRUE)
	if (civilization == null || civilization == "none")
		return FALSE
	player_activity.faction_event(src, "faction_leave", civilization)
	if (cooldown)
		left_factions += list(list(civilization,world.realtime+864000)) //24 hours
	if (map)
		map.clear_faction_leader(src, civilization)
	// Shed any research-tree appointment so it can't carry into a new faction.
	if (map && map.faction_research_director[civilization] == src)
		map.faction_research_director[civilization] = null
	civilization = "none"
	// Whoever leaves for good does not travel as a member any more (colony_charter.dm).
	colony_origin = null
	colony_origin_leader = FALSE
	clear_faction_privileges()
	return TRUE

/// Verb for a faction leader to hand leadership to someone else.
/mob/living/human/proc/transfer_faction()
	set name = "Transfer Faction Leadership"
	set category = "Faction"
	if (!map)
		return
	if (!(map.civilizations == TRUE || map.nationsrp))
		to_chat(src, SPAN_WARNING("You cannot transfer leadership of a faction in this map."))
		return
	var/faction = civilization
	var/obj/map_metadata/faction_map = map
	if (!faction || faction == "none")
		to_chat(src, "You are not part of any faction.")
		return
	var/list/civ_data = faction_map.faction_leader_record(faction)
	if (!civ_data || !civ_data[4])
		to_chat(src, SPAN_WARNING("There is no Leader, so you can't transfer the faction's leadership."))
		return
	if (!faction_map.is_faction_leader(src, faction) || stat == DEAD)
		to_chat(src, SPAN_WARNING("You are not the Leader, so you can't transfer the faction's leadership."))
		return
	// The seat belongs to a house: any of its characters may hand it on.
	var/mob/living/human/seat = civ_data[4]
	var/list/closemobs = list("Cancel")
	for (var/mob/living/human/M in range(4, loc))
		if (M != src && M.civilization == faction && M.stat != DEAD && !faction_house_shares(M, src) && !storey_out_of_reach(src, M))
			closemobs += M
	var/mob/living/human/choice = WWinput(src, "Who to nominate as the new Leader?", "Faction Leadership", "Cancel", closemobs)
	// The prompt yields: membership, leadership and location can all change.
	if (!istype(choice) || !(choice in closemobs) || map != faction_map)
		return
	if (!(choice in range(4, loc)) || storey_out_of_reach(src, choice) || !faction_map.change_faction_leader(faction, seat, choice))
		to_chat(src, SPAN_WARNING("Leadership could not be transferred. Check that you are still the leader and the chosen member is nearby."))
		return
	visible_message("<big>[choice] is the new leader of [faction]!</big>")

/// Verb to take over leadership of a faction that has none.
/mob/living/human/proc/become_leader()
	set name = "Become Faction Leader"
	set category = "Faction"
	var/mob/living/human/U

	if (istype(src, /mob/living/human))
		U = src
	else
		return
	if (map.civilizations == TRUE || map.nationsrp)
		if (U.civilization == "none")
			to_chat(usr, "You are not part of any faction.")
			return
		else
			// The seat of a leader away in another land is held for their house (faction_seat_hold.dm).
			if (U.faction_seat_returns())
				visible_message("<big>[U] is again the Leader of [U.civilization]!</big>")
				return
			if (map.faction_seat_blocks_claim(U.civilization, U))
				to_chat(usr, SPAN_WARNING("The leader of [U.civilization] is away in another land, and the seat is held for them for up to [office_leader_away_days()] days."))
				return
			if (!map.change_faction_leader(U.civilization, null, U))
				to_chat(usr, SPAN_WARNING("You cannot claim leadership. The faction must have a vacant leader position and you must be a living member."))
				return
			visible_message("<big>[U] is now the Leader of [U.civilization]!</big>")
	else
		to_chat(usr, SPAN_WARNING("You cannot become a Leader in this map."))
		return


/// Verb for an officer to give a faction title to a member.
/mob/living/human/proc/Add_Title()
	set name = "Give Faction Title"
	set category = "Officer"
	var/mob/living/human/U

	if (map.civilizations == TRUE)
		if (istype(usr, /mob/living/human))
			var/mob/living/human/H = usr
			if (H.civilization == "none")
				to_chat(usr, "You are not part of any faction.")
				return
			else
				if (H.faction_perms[3] == 0)
					to_chat(usr, SPAN_WARNING("You don't have the permissions to give titles."))
					return

				else
					var/list/closemobs = list("Cancel")
					for (var/mob/living/human/M in range(4,loc))
						if (M.civilization == H.civilization)
							closemobs += M
					var/choice2 = WWinput(usr, "Who to give a title to?", "Faction Title", "Cancel", closemobs)
					if (choice2 == "Cancel")
						return
					else
						U = choice2
						var/inp = player_input(usr, "Choose a title to give:", null, null, "text", null, TRUE)
						if (inp == "" || !inp)
							return
						else
							U.title = inp
							U.name = U.get_visible_name()
							to_chat(src, "[U] is now a [U.title].")
							return
	else if (map.ID == MAP_VOYAGE)
		var/list/closemobs = list("Cancel")
		for (var/mob/living/human/M in range(4,loc))
			if (M.original_job_title == "Pirate" || M.title != "")
				if(M.title != "Captain" && M.title != "Boatswain" && M.title != "Quartermaster")
					closemobs += M
		var/choice2 = WWinput(usr, "Who to assign a job to?", "Job Assignment", "Cancel", closemobs)
		if (choice2 == "Cancel" || !choice2)
			return
		else
			U = choice2
			var/list/optlist = list("Cancel","Sailor","Swabber","Carpenter","Nurse","Cannonier","Cook","Marine","Sergeant","Navigator","Deputy Boatswain","Deputy Quartermaster")
			var/inp = WWinput(usr, "Choose a job to give:","Job Assignment","Cancel",optlist)
			if (inp == "Cancel" || !inp)
				return
			else
				if (inp == "Sailor")
					U.original_job_title = "Pirate"
					U.fully_replace_character_name(U.real_name,replacetext(U.real_name,"[U.title] ",""))
					U.title = ""
				else
					U.title = inp
					U.original_job_title = inp
					U.name = "[U.title] [U.name]"
				to_chat(usr, "[U.real_name] has been assigned the job of [inp].")
				var/job_msg = "You have been assigned to the job of [inp]."
				WWalert(U, job_msg, "Job Assignment")
				return
	else
		to_chat(usr, SPAN_WARNING("You cannot give titles in this map."))
		return

/// Verb for an officer to remove a faction title from a member.
/mob/living/human/proc/Remove_Title()
	set name = "Remove Faction Title"
	set category = "Officer"
	var/mob/living/human/U

	if (map.civilizations == TRUE)
		if (istype(usr, /mob/living/human))
			var/mob/living/human/H = usr
			if (H.civilization == "none")
				to_chat(usr, "You are not part of any faction.")
				return
			else
				if (H.faction_perms[3] == 0)
					to_chat(usr, SPAN_WARNING("You don't have the permissions to remove titles."))
					return

				else
					var/list/closemobs = list("Cancel")
					for (var/mob/living/human/M in range(4,loc))
						if (M.civilization == H.civilization && M.title != "")
							closemobs += M
					var/choice2 = WWinput(usr, "Who to remove a title from?", "Faction Title", "Cancel", closemobs)
					if (choice2 == "Cancel")
						return
					else
						U = choice2
						if (U && U.title != "")
							to_chat(usr, "[U]'s title of [U.title] has been removed by [usr].")
							U.title = ""
							U.name = U.get_visible_name()
							return
						else
							to_chat(usr, "[src] has no title.")
							return
	else if (map.ID == MAP_VOYAGE)
		var/list/closemobs = list("Cancel")
		for (var/mob/living/human/M in range(4,loc))
			if ((M.original_job_title != "Pirate") && M.title != "")
				closemobs += M
		var/choice2 = WWinput(usr, "Who to remove a job from?", "Job Assignment", "Cancel", closemobs)
		if (choice2 == "Cancel")
			return
		else
			U = choice2
			if (U && U.title != "")
				U.fully_replace_character_name(U.real_name,replacetext(U.real_name,"[U.title] ",""))
				to_chat(usr, "[U]'s job of [U.title] has been removed by [usr].")
				U.original_job_title = "Pirate"
				U.title = ""
				WWalert(U,"Your job has been removed. You are now a basic sailor.","Job Assignment")
				return
			else
				to_chat(usr, "[U] has no job assigned.")
				return
	else
		to_chat(usr, SPAN_WARNING("You cannot give titles in this map."))
		return

////////////////POSTERS, BANNERS, ETC//////////////////////////////



// Wall art stays on the walkable side, as with paintings and noticeboards.
/obj/structure/banner
	var/banner_mount_dir = 0
	var/banner_was_anchored = FALSE

/// Returns TRUE when this banner type can be mounted on a wall.
/obj/structure/banner/proc/banner_can_mount()
	return type == /obj/structure/banner/faction || type == /obj/structure/banner/faction/banner_a || type == /obj/structure/banner/faction/banner_b || type == /obj/structure/banner/religious

/// Returns TRUE when H is standing next to the banner and able to handle it.
/obj/structure/banner/proc/banner_can_handle(mob/living/human/H)
	return istype(H) && isturf(loc) && H.z == z && !storey_blocks(H, src) && H.Adjacent(src) && H.stat == CONSCIOUS && !H.restrained()

/// Handles a wall mounting tool W used on the banner by H. Returns TRUE when the tool was handled.
/obj/structure/banner/proc/banner_wall_tool(obj/item/W, mob/living/human/H)
	if (!banner_can_mount() || !istype(H) || !W)
		return FALSE
	if (is_tool(W, TOOL_HAMMER) && H.a_intent != I_HARM)
		if (banner_can_handle(H) && H.get_active_hand() == W)
			banner_mount(H)
		return TRUE
	if (is_tool(W, TOOL_WRENCH) && banner_mount_dir)
		if (banner_can_handle(H) && H.get_active_hand() == W)
			banner_unmount(H)
		return TRUE
	return FALSE

/// Mounts the banner on the wall H faces. Returns TRUE on success.
/obj/structure/banner/proc/banner_mount(mob/living/human/H)
	if (!banner_can_mount() || !banner_can_handle(H))
		return FALSE
	if (banner_mount_dir)
		to_chat(H, SPAN_NOTICE("Use a wrench to take the banner down first."))
		return FALSE
	var/turf/T = loc
	var/facing = H.dir
	// Leave any legacy map offsets alone. Floor nudges within the snap
	// travel with the banner and are retained when it comes back down.
	if (T.density || nudge_base(pixel_x) || nudge_base(pixel_y) || !(facing in cardinal) || !painting_is_wall_turf(get_step(T, facing), storey_of(src)))
		to_chat(H, SPAN_WARNING("Face a solid wall beside a freestanding banner to hang it."))
		return FALSE
	if (banner_wall_occupied(T, facing))
		to_chat(H, SPAN_WARNING("Something already hangs there."))
		return FALSE
	banner_was_anchored = anchored
	banner_mount_dir = facing
	anchored = TRUE
	pixel_x += 32 * ((facing == EAST) - (facing == WEST))
	pixel_y += 32 * ((facing == NORTH) - (facing == SOUTH))
	add_fingerprint(H)
	to_chat(H, SPAN_NOTICE("You hang the banner on the wall."))
	return TRUE

/// Returns TRUE when another banner, board or frame already hangs on that side of turf T.
/obj/structure/banner/proc/banner_wall_occupied(turf/T, facing)
	for (var/obj/structure/banner/B in storey_contents(T, src))
		if (B != src && B.banner_mount_dir == facing)
			return TRUE
	for (var/obj/structure/noticeboard/B in storey_contents(T, src))
		if (B.board_mount_dir == facing)
			return TRUE
	for (var/obj/structure/painting_frame/F in storey_contents(T, src))
		if (F.dir == facing)
			return TRUE
	if (facing == NORTH)
		for (var/obj/structure/painting_frame/F in storey_contents(get_step(T, WEST), src))
			var/obj/item/canvas/C = F.held_canvas()
			if (F.dir == NORTH && C && C.wide_hang)
				return TRUE
	return FALSE

/// Takes the banner down from the wall. Returns TRUE on success.
/obj/structure/banner/proc/banner_unmount(mob/living/human/H)
	if (!banner_can_mount() || !banner_can_handle(H) || !banner_mount_dir)
		return FALSE
	var/facing = banner_mount_dir
	pixel_x -= 32 * ((facing == EAST) - (facing == WEST))
	pixel_y -= 32 * ((facing == NORTH) - (facing == SOUTH))
	anchored = banner_was_anchored
	banner_mount_dir = 0
	banner_was_anchored = FALSE
	add_fingerprint(H)
	to_chat(H, SPAN_NOTICE("You take the banner down from the wall."))
	return TRUE


/obj/structure/banner/faction
	name = "faction banner"
	icon = 'icons/obj/banners.dmi'
	icon_state = "banner_a"
	desc = "A white banner."
	var/bstyle = "banner_a"
	var/faction = "none"
	var/symbol = "cross"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	// Raised by an unaligned player house (house_arms.dm): faction holds the
	// house's name and symbol its charge, so no faction row is read.
	var/house_arms = FALSE
	// A national flag (nation_flag.dm): faction holds the nation's name and the
	// arms come from the nation's flag, like house_arms.
	var/nation_flag = FALSE
	flammable = TRUE
	layer = 3.21

/obj/structure/banner/faction/banner_a
	bstyle = "banner_a"
/obj/structure/banner/faction/banner_b
	bstyle = "banner_b"
/obj/structure/banner/faction/New()
	..()
	invisibility = 101
	spawn(10)
		if (faction != "none" && map)
			name = nation_flag ? "flag of [faction]" : "[faction]'s banner"
			desc = nation_flag ? "This is the national flag of [faction]." : "This is a [faction] banner."
			icon_state = bstyle
			var/list/civ = house_arms ? null : faction_banner_civ_data(faction)
			var/image/overc = image("icon" = icon, "icon_state" = "[bstyle]_1")
			overc.color = color1
			overlays += overc
			var/image/overc1 = image("icon" = icon, "icon_state" = "[bstyle]_2")
			overc1.color = color2
			overlays += overc1
			// A custom-drawn symbol (see code/game/mob/groups/faction_symbol.dm)
			// takes over from the fixed shape list when the faction has saved
			// one. It's already full-color pixel art, so -- unlike the fixed
			// shapes -- it's laid down untinted; tinting it with color1 would
			// just recolor over whatever the player actually drew.
			var/icon/custom_symbol = house_arms ? null : map.get_faction_symbol_icon(faction)
			var/image/overs
			if (custom_symbol)
				overs = image("icon" = custom_symbol)
			else if (civ)
				overs = image("icon" = icon, "icon_state" = "b_[civ[6]]")
				overs.color = color1
			else if (house_arms && (symbol in faction_symbol_shapes))
				if (!nation_flag)
					desc = "This is the banner of [faction], a house of no faction."
				// "big cross" is drawn by the state "b_big_cross".
				overs = image("icon" = icon, "icon_state" = "b_[replacetext(symbol, " ", "_")]")
				overs.color = color1
			if (overs)
				overlays += overs
		update_icon()
		invisibility = 0

// The faction's custom_civs row once it can be read, or null when the faction
// is gone. A restored banner runs this while its level loads, before the world
// load has restored map metadata (custom_civs and the drawn symbols), so wait
// for the whole load to finish instead of reading from a null list: that was a
// "cannot read from list" runtime for every faction banner on each restart,
// and the banner lost its symbol.
/// Returns the banner data of faction, or null for none.
/proc/faction_banner_civ_data(faction)
	if (!faction || faction == "none")
		return null
	var/until = world.time + 18000
	while (persistence_active_operation && world.time < until)
		sleep(50)
	if (!map || !islist(map.custom_civs))
		return null
	var/list/row = map.custom_civs[faction]
	return (islist(row) && row.len >= 6) ? row : null


/obj/structure/banner/faction/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (banner_wall_tool(W, user))
		return
	if (W.sharp)
		user.visible_message("<span class ='danger'>[user] starts ripping off \the [src]!</span>", "<span class ='danger'>You start ripping off \the [src]!</span>")
		if (do_after(user, 130, src))
			user.visible_message("<span class ='warning'>[user] rips \the [src]!</span>", "<span class = 'warning'>You rip off \the [src]!</span>")
			qdel(src)
	else
		..()

/obj/structure/banner/faction/team
	var/team = null
	name = "team banner"
	desc = "A sports team banner."

/obj/structure/banner/faction/team/New()
	..()
	assign_team()

/obj/structure/banner/faction/team/attackby(obj/item/weapon/W as obj, mob/user as mob)
	return

/obj/structure/banner/faction/team/attack_hand(mob/user as mob)
	return

/// Sets the banner's colors from a team, using the team kit on the football map.
/obj/structure/banner/faction/team/proc/assign_team(new_team = null)
	if (!new_team)
		new_team = src.team
	if (!new_team)
		return
	if (map && map.ID == MAP_FOOTBALL)
		var/obj/map_metadata/football/FM = map
		if (FM.team1 == src.team)
			color1 = FM.teams[src.team][FM.team1_kit]["shirt_color"]
			color2 = FM.teams[src.team][FM.team1_kit]["shorts_color"]
		else if  (FM.team2 == src.team)
			color1 = FM.teams[src.team][FM.team2_kit]["shirt_color"]
			color2 = FM.teams[src.team][FM.team2_kit]["shorts_color"]
		else
			color1 = FM.teams[src.team]["main uniform"]["shirt_color"]
			color2 = FM.teams[src.team]["main uniform"]["shorts_color"]
		var/image/overc = image("icon" = icon, "icon_state" = "[bstyle]_1")
		overc.color = color1
		overlays += overc
		var/image/overc1 = image("icon" = icon, "icon_state" = "[bstyle]_2")
		overc1.color = color2
		overlays += overc1
		name = "[src.team] banner"
		update_icon()
/obj/structure/banner/faction/team/team1

/obj/structure/banner/faction/team/team2

/obj/item/weapon/poster/faction
	name = "rolled faction poster"
	icon = 'icons/obj/banners.dmi'
	icon_state = "poster_rolled"
	desc = "A rolled poster."
	var/faction = "none"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	var/bstyle = "prop_lead"
	flammable = TRUE
	force = 0
	flags 

/obj/item/weapon/poster/faction/lead
	bstyle = "prop_lead"
/obj/item/weapon/poster/faction/work
	bstyle = "prop_work"
/obj/item/weapon/poster/faction/mil1
	bstyle = "prop_mil1"
/obj/item/weapon/poster/faction/mil2
	bstyle = "prop_mil2"
	
/obj/structure/poster/faction/red
	faction = "Redmenia"
	color2 = "#d60000"
	color1 = "#FFFFFF"
/obj/structure/poster/faction/red/lead
	icon_state = "prop_lead"
	bstyle = "prop_lead"
/obj/structure/poster/faction/red/work
	icon_state = "prop_work"
	bstyle = "prop_work"
/obj/structure/poster/faction/red/mil1
	icon_state = "prop_mil1"
	bstyle = "prop_mil1"
/obj/structure/poster/faction/red/mil2
	icon_state = "prop_mil2"
	bstyle = "prop_mil2"

/obj/structure/poster/faction/blue
	faction = "Blugoslavia"
	color2 = "#0000d6"
	color1 = "#FFD700"
/obj/structure/poster/faction/blue/lead
	icon_state = "prop_lead"
	bstyle = "prop_lead"
/obj/structure/poster/faction/blue/work
	icon_state = "prop_work"
	bstyle = "prop_work"
/obj/structure/poster/faction/blue/mil1
	icon_state = "prop_mil1"
	bstyle = "prop_mil1"
/obj/structure/poster/faction/blue/mil2
	icon_state = "prop_mil2"
	bstyle = "prop_mil2"
/obj/item/weapon/poster/faction/New()
	..()
	spawn(10)
		if (faction != "none")
			name = "rolled [faction]'s poster"
			desc = "This is a rolled [faction] propaganda poster. Ready to deploy."

/obj/structure/poster/faction
	name = "faction propaganda poster"
	icon = 'icons/obj/banners.dmi'
	icon_state = "prop_lead"
	desc = "A blank poster."
	var/faction = "none"
	var/color1 = "#000000"
	var/color2 = "#FFFFFF"
	var/bstyle = "prop_lead"
	flammable = TRUE
	layer = 3.2
/obj/structure/poster/faction/New()
	..()
	invisibility = 101
	spawn(10)
		if (faction != "none")
			name = "[faction]'s poster"
			desc = "This is a [faction] propaganda poster."
			var/image/overc = image("icon" = icon, "icon_state" = "[bstyle]_c1")
			overc.color = color1
			overlays += overc
			var/image/overc1 = image("icon" = icon, "icon_state" = "[bstyle]_c2")
			overc1.color = color2
			overlays += overc1
			var/image/overs = image("icon" = icon, "icon_state" = "[bstyle]_base")
			overlays += overs
		update_icon()
		invisibility = 0

/obj/structure/poster/faction/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (W.sharp)
		user.visible_message("<span class ='danger'>[user] starts ripping off \the [src]!</span>", "<span class ='danger'>You start ripping off \the [src]!</span>")
		if (do_after(user, 70, src))
			user.visible_message("<span class ='warning'>[user] rips \the [src]!</span>", "<span class = 'warning'>You rip off \the [src]!</span>")
			overlays.Cut()
			icon_state = "poster_ripped"
			color = color2
			update_icon()
	else
		..()

/// Verb to check the list of factions.
/mob/proc/faction_list()
	set name = "Check Faction List"
	set category = "Faction"
	set src = usr
	if (usr != src)
		return
	show_faction_list()

/// Returns a list of faction names with their current number of members.
/obj/map_metadata/proc/faction_list_tally()
	var/list/counts = list()
	// Keep player-founded factions in their existing order, then add preset clans.
	for (var/faction in custom_faction_nr)
		counts[faction] = 0
	for (var/faction in custom_civs)
		counts[faction] = 0
	for (var/mob/living/human/H in human_mob_list)
		var/faction = H.civilization
		if (H.stat != DEAD && !isnull(counts[faction]))
			counts[faction] += 1
	return counts

/// Shows this client the faction list window.
/mob/proc/show_faction_list()
	if (!nano_viewer_present(src) || !map || !map.civilizations)
		return
	// Preserve the existing map.facl tally side effect, only on explicit reopen.
	map.facl = map.faction_list_tally()

	var/list/entries = list()
	for (var/relf in map.facl)
		if (map.facl[relf] > 0)
			var/icon/symbol = map.get_faction_symbol_icon(relf)
			if (!symbol)
				var/list/civ_data = map.custom_civs[relf]
				if (civ_data && civ_data.len >= 7)
					symbol = new/icon('icons/obj/banners.dmi', "b_[civ_data[6]]")
					symbol.Blend(civ_data[7], ICON_MULTIPLY)
			var/symbol_file = ""
			if (symbol)
				// Keep the existing resource name and send before either renderer opens.
				symbol_file = "flist_[ckey(relf)].png"
				src << browse_rsc(symbol, symbol_file)
			// Motto/flavour are already HTML-encoded by the existing creation flow.
			entries += list(list("name" = html_encode("[relf]"), "motto" = map.faction_motto[relf], "flavour" = map.faction_flavour[relf], "members" = map.facl[relf], "symbol" = symbol_file, "renamed" = html_encode(map.faction_rename_notice(relf)), "calling" = immigration_faction_calling(relf) ? 1 : 0, "nation" = html_encode(nation_name_of_faction(relf) || "")))
	var/list/data = list("factions" = entries)
	var/mob/user = src
	var/ui_key = "faction_list"
	var/datum/nanoui/ui = GLOB.nanomanager.try_update_ui(user, src, ui_key, null, data, TRUE)
	if (!ui)
		var/datum/topic_state/reader/faction_list/reader_state = new(user, user)
		ui = new /datum/nanoui/tgui/snapshot(user, src, ui_key, "faction_list.tmpl", "Faction List", 420, 520, _state = reader_state)
		ui.use_on_close_logic(FALSE)
		ui.set_initial_data(data)
		ui.open()

// Retain the original public /mob reader, including observer/dead owners.
/datum/topic_state/reader/faction_list/reader_allowed(mob/user)
	return map && map.civilizations
