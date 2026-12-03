// Exercise production slot-key creation and the character travel decoder together.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/world/New()
	OpenPort("none")
	var/failures = 0
	var/list/payload = list("v" = 1, "kind" = "character", "name" = "Traveller", "gender" = FEMALE,
		"age" = 30, "nutrition" = 100, "water" = 100, "look" = list(), "skills" = list(), "items" = list())
	var/max_account = "abcdefghijklmnopqrstuvwxyz123456"
	for(var/account in list("a", max_account, "[max_account]7"))
		for(var/slot in 1 to character_slots_max)
			var/owner = owner_key_for(account, slot)
			payload["owner"] = owner
			var/list/decoded = region_travel_decode(json_encode(payload))
			var/accepted = islist(decoded) && decoded["owner"] == owner
			var/expected = length(account) <= 32
			world.log << "[accepted == expected ? "PASS" : "FAIL"]: account length [length(account)], slot [slot], accepted [accepted]"
			if(accepted != expected)
				failures++
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = failures, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
