// The page inside Discord reaches Hotel Delphine through the agent control door (agent_control.dm, scope "hotel"):
// hotel_read for what a room, a look or a movement is, and hotel_do for what a player does. The page's service
// (tools/discord_activity/hotel.mjs) reads a room once for everybody in it, and says which player asks for what. The
// host gives that scope to the dedicated Hotel Delphine world, so the first request opens the hotel there.

/// Agent action: reads something. what = "room" (id, after), "look" (id), "move" (name) or "lists".
/datum/agent_control/proc/act_hotel_read(datum/agent_identity/A, list/req)
	hotel_open()
	switch (req["what"])
		if ("room")
			var/datum/hotel_room/R = hotel.rooms["[req["id"]]"]
			if (!R)
				agent_fail("bad_request", "There is no such room.")
			for (var/player in req["here"])
				hotel.guest_of("[player]")?.heard = world.time
			. = R.news(req["after"])
			.["rate"] = 200 // requests a second the page's service may send (agent_control.dm allows this scope 240)
			return
		if ("look")
			. = hotel.drawn["[req["id"]]"]
		if ("move")
			. = hotel.move("[req["name"]]")
		if ("lists")
			var/list/rooms = list()
			for (var/id in hotel.rooms)
				var/datum/hotel_room/R = hotel.rooms[id]
				rooms += list(list("id" = id, "name" = R.plan["name"], "guests" = R.guests.len))
			return list("rooms" = rooms, "dances" = hotel_dances(), "gestures" = hotel_gestures(), "kinds" = hotel_kinds())
	if (!.)
		agent_fail("absent", "There is no such thing.")

/// Agent action: does something for a player. Returns list(said = why it can't be done) when it can't.
/datum/agent_control/proc/act_hotel_do(datum/agent_identity/A, list/req)
	hotel_open()
	var/player = "[req["player"]]"
	if (!length(player))
		agent_fail("bad_request", "Who asks is missing.")
	var/datum/hotel_guest/G = hotel.guest_of(player)
	if (req["do"] == "enter")
		var/got = hotel.enter(player, req["name"], hotel.rooms["lobby"])
		if (istext(got))
			return list("said" = got)
		G = got
		return list("me" = G.id, "room" = G.room.id)
	if (!G)
		agent_fail("absent", "You left the hotel.")
	G.heard = world.time
	var/datum/hotel_thing/T = req["thing"] ? G.room.things["[req["thing"]]"] : null
	var/said = null
	switch (req["do"])
		if ("leave")
			hotel.leave(G)
		if ("room")
			var/datum/hotel_room/target = hotel.rooms["[req["id"]]"]
			if (target && target != G.room)
				G.move_to(target)
			return list("room" = G.room.id)
		if ("walk")
			if (isnum(req["x"]) && isnum(req["y"]) && !G.go_to(req["x"], req["y"]))
				said = "You can't get there."
		if ("use")
			if (T && T.use())
				if (T.user && T.user != G)
					said = "Somebody is using it."
				else if (!G.go_to(T.x, T.y, T))
					said = "You can't get there."
		if ("say")
			said = G.say(req["text"])
		if ("dance")
			said = G.dance(req["name"])
		if ("gesture")
			if (req["name"] in hotel_gestures())
				G.act(req["name"])
		if ("place")
			if (T && isnum(req["x"]) && isnum(req["y"]) && isnum(req["dir"]))
				said = G.room.place(T, req["x"], req["y"], req["dir"])
		else
			agent_fail("bad_request", "There is no such thing to do.")
	return list("said" = said)
