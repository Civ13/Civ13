// The page inside Discord reaches Hotel Delphine through the agent control door (agent_control.dm, scope "hotel"):
// hotel_read for what a room, a look or a movement is, and hotel_do for what a player does. The page's service
// (tools/discord_activity/hotel.mjs) reads a room once for everybody in it, and says which player asks for what. The
// host gives that scope to the dedicated Hotel Delphine world, which has the hotel open from its start.

/// Agent action: reads something. what = "room", "look", "preview", "move", "lists", "profile", "friends", "whispers", "doorbells", or "modlog".
/datum/agent_control/proc/act_hotel_read(datum/agent_identity/A, list/req)
	hotel_open()
	switch (req["what"])
		if ("room")
			var/datum/hotel_room/R = hotel.rooms["[req["id"]]"]
			if (!R)
				agent_fail("not_found", "There is no such room.")
			for (var/player in req["here"])
				hotel.guest_of("[player]")?.heard = world.time
			. = R.news(req["after"])
			.["rate"] = 200 // requests a second the page's service may send (agent_control.dm allows this scope 240)
			return
		if ("look")
			. = hotel.drawn["[req["id"]]"]
		if ("preview")
			var/player = "[req["player"]]"
			var/datum/hotel_guest/PG = length(player) ? hotel.guest_of(player) : null
			var/list/P = length(player) ? hotel.ensure_profile_look(player) : null
			var/list/base = PG ? PG.look_spec() : (P ? hotel_profile_look_spec(P) : hotel_default_look_spec())
			var/list/earned = islist(P) ? P["badges_earned"] : list("guest")
			var/list/look_req = islist(req["look"]) ? req["look"] : list()
			var/list/res = hotel_clean_look_spec(base, look_req, earned, TRUE)
			if (res["error"])
				agent_fail("bad_request", res["error"])
			var/look_id = hotel.ensure_look(res["spec"])
			return list("id" = look_id, "ready" = !!hotel.drawn[look_id])
		if ("move")
			. = hotel.move("[req["name"]]")
		if ("lists")
			var/list/rooms = list()
			for (var/id in hotel.rooms)
				var/datum/hotel_room/R = hotel.rooms[id]
				rooms += list(list(
					"id" = id,
					"name" = R.plan["name"],
					"guests" = R.guests.len,
					"max_guests" = R.max_guests,
					"owner" = R.owner,
					"access" = R.access,
					"public" = R.is_public,
					"floor" = R.plan["floor"],
					"wall" = R.plan["wall"]))
			return list(
				"rooms" = rooms,
				"dances" = hotel_dances(),
				"gestures" = hotel_gestures(),
				"kinds" = hotel_kinds(),
				"hall_kinds" = hotel_hall_kinds(),
				"outfits" = hotel_outfit_meta(),
				"hairs" = list("male" = hotel_hairs_male(), "female" = hotel_hairs_female(), "all" = hotel_all_hairs()),
				"facial_hairs" = hotel_facial_hairs(),
				"hair_colours" = hotel_hair_colours(),
				"eye_colours" = hotel_eye_colours(),
				"accent_colours" = hotel_accent_colours(),
				"skins" = hotel_skins(),
				"suits" = hotel_suits_meta(),
				"headwear" = hotel_headwear_meta(),
				"eyewear" = hotel_eyewear_meta(),
				"neckwear" = hotel_neckwear_meta(),
				"gloves" = hotel_gloves_meta(),
				"footwear" = hotel_footwear_meta(),
				"tailoring" = hotel_tailoring_meta(),
				"badges" = hotel_badges(),
				"stations" = hotel_stations(),
				"floors" = hotel_floors(),
				"wall_colours" = hotel_wall_colours(),
				"tracks" = hotel_tracks(),
				"drinks" = hotel_drinks())
		if ("profile")
			var/player = "[req["player"]]"
			if (!length(player))
				agent_fail("bad_request", "Who asks is missing.")
			return hotel.profile_view(player)
		if ("friends")
			var/player = "[req["player"]]"
			if (!length(player))
				agent_fail("bad_request", "Who asks is missing.")
			return hotel.friends_view(player)
		if ("whispers")
			var/player = "[req["player"]]"
			if (!length(player))
				agent_fail("bad_request", "Who asks is missing.")
			return hotel.private_news(player, req["after"])
		if ("doorbells")
			var/player = "[req["player"]]"
			var/datum/hotel_room/R = hotel.rooms["[req["room"]]"]
			if (!R)
				agent_fail("bad_request", "There is no such room.")
			if (!R.can_manage(player, !!req["is_mod"]))
				agent_fail("forbidden", "Only the room owner can view doorbells.")
			var/list/reqs = list()
			for (var/pid in R.doorbells)
				reqs += list(R.doorbells[pid])
			return list("requests" = reqs)
		if ("modlog")
			if (!req["is_mod"])
				agent_fail("forbidden", "Moderator access is required.")
			return hotel.modlog_view()
	if (!.)
		agent_fail("absent", "There is no such thing.")

/// Agent action: does something for a player. Returns list(said = why it can't be done) when it can't.
/datum/agent_control/proc/act_hotel_do(datum/agent_identity/A, list/req)
	hotel_open()
	var/player = "[req["player"]]"
	if (!length(player))
		agent_fail("bad_request", "Who asks is missing.")
	var/is_mod = !!req["is_mod"]
	var/datum/hotel_guest/G = hotel.guest_of(player)
	if (req["do"] == "enter")
		var/datum/hotel_room/start_room = hotel.rooms["[req["room"]]"] || hotel.rooms["lobby"]
		if (!start_room || (!start_room.is_public && start_room.access != "open" && !start_room.can_manage(player, is_mod)))
			start_room = hotel.rooms["lobby"]
		var/list/accolades = islist(req["accolades"]) ? req["accolades"] : null
		var/got = hotel.enter(player, req["name"], start_room, accolades)
		if (istext(got))
			return list("said" = got)
		G = got
		return list("me" = G.id, "room" = G.room.id, "profile" = hotel.profile_view(player), "is_mod" = is_mod)
	if (!G && !(req["do"] in list("set_look", "save_look", "delete_look")))
		agent_fail("absent", "You left the hotel.")
	if (G)
		G.heard = world.time
	var/datum/hotel_thing/T = (G && req["thing"]) ? G.room.things["[req["thing"]]"] : null
	var/said = null
	switch (req["do"])
		if ("leave")
			hotel.leave(G)
		if ("room")
			var/datum/hotel_room/target = hotel.rooms["[req["id"]]"]
			if (!target)
				return list("said" = "There is no such room.", "room" = G.room.id)
			if (target != G.room)
				if (target.guests.len >= target.max_guests && !is_mod && target.owner != player)
					return list("said" = "That room is full.", "room" = G.room.id)
				if (!target.is_public && !target.can_manage(player, is_mod))
					if (target.access == "locked")
						return list("said" = "That room is locked.", "room" = G.room.id)
					if (target.access == "doorbell" && !(player in target.approved))
						target.doorbells[player] = list("player" = player, "name" = G.name, "time" = world.realtime)
						if (target.owner)
							hotel.tell_private(target.owner, "doorbell", target.id, player, G.name, world.realtime)
						return list("said" = "You rang the doorbell. Waiting for the host.", "doorbell" = TRUE, "room" = G.room.id)
				G.move_to(target)
			return list("room" = G.room.id)
		if ("walk")
			if (isnum(req["x"]) && isnum(req["y"]) && !G.go_to(req["x"], req["y"], req["z"] || 0))
				said = "You can't get there."
		if ("use")
			if (T && T.use())
				if (T.user && T.user != G)
					said = "Somebody is using it."
				else
					G.want_drink = istext(req["drink"]) ? req["drink"] : null
					if (!G.go_to(T.x, T.y, T.z, T))
						said = "You can't get there."
		if ("say")
			said = G.say(req["text"])
		if ("dance")
			said = G.dance(req["name"])
			if (!said && istext(req["name"]))
				G.room.check_dance_match(G, req["name"])
		if ("gesture")
			if (req["name"] in hotel_gestures())
				G.act(req["name"])
		if ("place")
			if (T && isnum(req["x"]) && isnum(req["y"]) && isnum(req["dir"]))
				said = G.room.place(T, req["x"], req["y"], req["dir"], player, is_mod)
		if ("set_look")
			said = G ? G.set_look(req) : hotel.set_profile_look(player, req)
			return list("said" = said, "profile" = hotel.profile_view(player))
		if ("save_look")
			said = hotel.save_named_look(player, req["slot_name"], req)
			return list("said" = said, "profile" = hotel.profile_view(player))
		if ("delete_look")
			said = hotel.delete_named_look(player, req["slot_id"])
			return list("said" = said, "profile" = hotel.profile_view(player))
		if ("mod_mute")
			if (!is_mod)
				said = "Moderator access is required."
			else
				said = hotel.mod_mute(player, req["target"], req["minutes"], req["reason"])
		if ("mod_unmute")
			if (!is_mod)
				said = "Moderator access is required."
			else
				said = hotel.mod_unmute(player, req["target"])
		if ("mod_kick")
			if (!is_mod)
				said = "Moderator access is required."
			else
				said = hotel.mod_kick(player, req["target"], req["reason"])
		if ("mod_ban")
			if (!is_mod)
				said = "Moderator access is required."
			else
				said = hotel.mod_ban(player, req["target"], req["reason"])
		if ("mod_unban")
			if (!is_mod)
				said = "Moderator access is required."
			else
				said = hotel.mod_unban(player, req["target"])
		if ("report")
			said = hotel.log_report(G, req["target"], req["reason"])
		if ("create_room")
			var/made = hotel.create_personal_room(G, req["name"], req["size"], req["wall"], req["floor"])
			if (istext(made))
				return list("said" = made)
			var/datum/hotel_room/R = made
			G.move_to(R)
			return list("room" = R.id, "said" = null)
		if ("delete_room")
			said = hotel.delete_personal_room(req["id"], player, is_mod)
		if ("room_settings")
			var/datum/hotel_room/target_room = hotel.rooms["[req["id"]]"] || G.room
			said = hotel.update_room_settings(target_room, req, player, is_mod)
		if ("doorbell_reply")
			var/datum/hotel_room/R = hotel.rooms["[req["room"]]"] || G.room
			if (!R || !R.can_manage(player, is_mod))
				said = "Only the room owner can answer the doorbell."
			else
				var/tplayer = "[req["target"]]"
				var/allow = !!req["allow"]
				R.doorbells -= tplayer
				if (allow)
					if (!(tplayer in R.approved))
						R.approved += tplayer
					var/datum/hotel_guest/visitor = hotel.guest_of(tplayer)
					if (visitor && visitor.room != R && R.guests.len < R.max_guests)
						visitor.move_to(R)
				hotel.tell_private(tplayer, "doorbell_result", R.id, allow)
		if ("room_kick")
			if (!G.room.can_manage(player, is_mod))
				said = "Only the room owner can kick guests from this room."
			else
				var/tplayer = hotel.resolve_player_id(req["target"])
				var/datum/hotel_guest/target_guest = tplayer ? hotel.guest_of(tplayer) : null
				if (!target_guest || target_guest.room != G.room)
					said = "That guest is not in this room."
				else if (target_guest == G)
					said = "You can't kick yourself."
				else
					G.room.approved -= target_guest.player
					var/datum/hotel_room/lobby = hotel.rooms["lobby"]
					if (lobby && lobby != G.room)
						target_guest.move_to(lobby)
		if ("add_thing")
			if (isnum(req["x"]) && isnum(req["y"]) && isnum(req["dir"]))
				said = G.room.add_thing(req["kind"], req["x"], req["y"], req["dir"], player, is_mod)
			else
				said = "Choose where to place it."
		if ("remove_thing")
			said = G.room.remove_thing(req["thing"], player, is_mod)
		if ("whisper")
			said = hotel.send_whisper(G, req["target"], req["text"])
		if ("typing")
			G.room.tell("typing", G.id, !!req["active"])
		if ("friend_add")
			said = hotel.friend_add(player, req["target"])
		if ("friend_remove")
			said = hotel.friend_remove(player, req["target"])
		if ("radio_station")
			var/st = "[req["station"]]"
			if (!(st in hotel_station_ids()))
				said = "That radio station is not available."
			else
				G.room.radio_station = st
				G.room.tell("radio", st)
				if (!G.room.is_public)
					hotel.save_rooms()
		if ("piano_note")
			if (G.doing != "keys")
				said = "Sit at the piano to play notes."
			else if (!hotel_valid_note(req["note"]))
				said = "That note is out of range."
			else
				G.room.tell("piano", G.id, req["note"])
		if ("roll_dice")
			G.room.roll_dice(G, req["sides"])
		if ("ttt_join")
			said = G.room.ttt_join(G)
		if ("ttt_move")
			said = G.room.ttt_move(G, req["cell"])
		if ("ttt_reset")
			said = G.room.ttt_reset()
		if ("cards_sit")
			said = G.room.cards_sit(G, T, req["game"])
		if ("jukebox_add")
			said = G.room.jukebox_add(G, req["track"])
		if ("jukebox_skip")
			said = G.room.jukebox_skip(G)
		if ("dance_prompt")
			said = G.room.start_dance_prompt(req["dance"])
		else
			agent_fail("bad_request", "There is no such thing to do.")
	return list("said" = said)
