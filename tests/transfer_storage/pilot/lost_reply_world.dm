// One region that sends characters away and takes them in through the real
// transfer bridge, for lost_reply.py. A character is only a name here: a trip
// adds or removes names, and the driver compares both regions at the end.
//
//   config.json   peer, people (names here at the start)
//   people.json   written after every change
//   timing.json   milliseconds each recorded departure took, written when all have tried

/turf

/world
	turf = /turf
	maxx = 1
	maxy = 1
	maxz = 1

var/global/list/pilot_people
var/global/list/pilot_took = list()

/world/New()
	..()
	spawn(0)
		pilot_main()

/proc/pilot_payload_name(payload)
	return json_decode(payload)["owner"]

/proc/region_travel_arrival_turf()
	return locate(1, 1, 1)

/proc/region_travel_arrive(list/payloads, incoming, turf/T, replayed = FALSE, list/return_scholars = null)
	for(var/payload in payloads)
		pilot_people += pilot_payload_name(payload)
	pilot_write()

/proc/region_travel_replay_departure(list/payloads)
	for(var/payload in payloads)
		pilot_people -= pilot_payload_name(payload)
	pilot_write()

/proc/pilot_write()
	fdel("people.json")
	text2file(json_encode(pilot_people), "people.json")

/proc/pilot_main()
	var/list/config = json_decode(file2text("config.json"))
	pilot_people = config["people"]
	pilot_write()
	var/map_storage/storage = new
	storage.transfer_loaded(null)
	while(!transfer_bridge.ready())
		sleep(1)
	var/list/leaving = pilot_people.Copy()
	while(leaving.len)
		var/name = leaving[1]
		if(!(name in pilot_people))
			leaving -= name // a lost departure was applied late
			continue
		rustg_time_reset("trip")
		var/list/result = transfer_bridge.begin_escrow(config["peer"], list(json_encode(list("v" = 1, "kind" = "character", "owner" = name))), TRUE)
		var/took = rustg_time_microseconds("trip") / 1000
		if(result)
			pilot_took += took
			pilot_people -= name
			pilot_write()
			leaving -= name
		else
			// Refused at once: the way is busy, so try again. Refused after a lost
			// answer: this traveller believes the message and stays.
			if(took > 4000) leaving -= name
			sleep(1)
	text2file(json_encode(pilot_took), "timing.json")
