// Standalone harness for code/modules/persistence/shutdown_notice.dm: stubs the chat,
// webhook and admin helpers it calls, runs countdowns at a fast tick and writes result.json.
var/game_id = "probe"
var/list/sent = list()
var/list/said = list()
var/list/failures = list()
var/test_pilot_at_risk = FALSE
/proc/any_flight_at_disconnect_risk() return test_pilot_at_risk
/proc/webhook_enabled() return TRUE
/proc/webhook_send(method, list/query) sent += "[method]:[query["event"]]:[query["kind"]]:[query["seconds"]]"
/proc/webhook_add_region(list/query) return query
/proc/to_chat(target, message) said += message
/proc/check_rights() return TRUE
/proc/WWinput() return "Yes"
/proc/log_admin()
/proc/message_admins()
/proc/key_name()
/proc/key_name_admin()
var/test_round_saves = TRUE
/proc/persistence_round_active() return test_round_saves
/world/proc/rejoin_link() return "byond://probe:1"
/datum/admins/var/fakekey
/client/var/datum/admins/holder

/proc/expect(condition, message)
	if(!condition) failures += message

/world/New()
	..()
	spawn(0) probe_run()

/proc/probe_run()
	host_countdown_type = /datum/host_countdown/civ13
	var/datum/host_countdown/notice = host_countdown()
	expect(notice.time_text(1) == "1 second", "one second")
	expect(notice.time_text(90) == "1 minute 30 seconds", "minute and seconds")
	expect(notice.time_text(300) == "5 minutes", "whole minutes")
	// Nobody online: Discord hears of it and the stop goes ahead at once, not cancellable.
	expect(planned_shutdown_countdown("restart", 0) && !notice.cancellable && !notice.cancel(), "zero-second countdown")
	expect(!said.len, "a zero-second countdown says nothing in chat")
	// 12 s: the opening line, then the 10 second mark.
	var/started = world.time
	expect(planned_shutdown_countdown("maintenance", 12), "a countdown that runs out returns TRUE")
	expect(world.time - started == 120, "it lasts its seconds ([world.time - started])")
	expect(said.len == 2 && findtext(said[1], "go down for maintenance in 12 seconds") && findtext(said[2], "shutdown in 10 seconds"), "milestones: [json_encode(said)]")
	expect(notice.status_text() == "now" && !notice.cancellable, "after the countdown the stop is under way")
	// Called off part way.
	var/list/result = list()
	spawn(0) result += planned_shutdown_countdown("update", 600)
	sleep(20)
	expect(notice.status_text() == "9:58" && planned_shutdown_remaining() == 598, "Status tab line ([notice.status_text()])")
	expect(notice.cancel("probe"), "an admin can call it off")
	sleep(20)
	expect(result.len == 1 && result[1] == FALSE, "the called-off countdown returns FALSE")
	expect(findtext(said[said.len], "update was called off"), "players hear that it was called off")
	expect(isnull(notice.status_text()) && !notice.cancel(), "nothing left to cancel")
	expect(json_encode(sent) == json_encode(list("shutdown_notice:scheduled:restart:0", "shutdown_notice:scheduled:maintenance:12", "shutdown_notice:scheduled:update:600", "shutdown_notice:cancelled:update:0")), "Discord notices: [json_encode(sent)]")
	// A world that does not save is restarted instead of handed over: its players hear where to rejoin.
	expect(findtext(notice.detail("update"), "moved over automatically"), "a saving world's update moves its players")
	test_round_saves = FALSE
	expect(notice.detail("update") == "Rejoin in about a minute: byond://probe:1", "another world's update says where to rejoin")
	test_round_saves = TRUE
	// Opt-in waits keep running gameplay, and a current provider may clear
	// between poll ticks. An emergency countdown never enters that wait.
	test_pilot_at_risk = TRUE
	started = world.time
	expect(planned_shutdown_countdown("reboot", 0) && world.time == started, "forced reboot bypasses the vehicle wait")
	spawn(20) test_pilot_at_risk = FALSE
	expect(planned_shutdown_countdown("restart", 0, defer_for_vehicle_risk = TRUE), "routine restart proceeds once the pilot is safe")
	expect(world.time - started >= 50 && world.time - started < 100, "routine restart rechecks at its first risk poll")
	test_pilot_at_risk = TRUE
	result.Cut()
	spawn(0) result += planned_shutdown_countdown("restart", 0, defer_for_vehicle_risk = TRUE)
	sleep(20)
	expect(planned_shutdown_remaining() > 0 && notice.cancel("probe"), "admins can cancel during the vehicle wait")
	sleep(50)
	expect(result.len == 1 && result[1] == FALSE, "cancelled vehicle wait does not proceed to saving")
	test_pilot_at_risk = FALSE
	text2file(json_encode(list("failures" = failures.len, "messages" = failures)), "result.json")
	del(world)
