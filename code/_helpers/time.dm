#define TimeOfGame (get_game_time())
#define TimeOfTick (world.tick_usage*0.01*world.tick_lag)

var/midnight_rollovers = 0
var/rollovercheck_last_timeofday = 0
var/rollovercheck_last_realtime = 0

#define REALTIMEOFDAY (world.timeofday + (864000 * MIDNIGHT_ROLLOVER_CHECK))
#define MIDNIGHT_ROLLOVER_CHECK ( rollovercheck_last_timeofday != world.timeofday ? update_midnight_rollover() : midnight_rollovers )

/// Counts every midnight passed since the last check, including several at once
/// after the host froze the server for hours or days (see wall_clock.dm).
/proc/update_midnight_rollover(now_timeofday = world.timeofday, now_realtime = world.realtime)
	if(rollovercheck_last_realtime)
		var/elapsed = wall_clock_elapsed(rollovercheck_last_timeofday, rollovercheck_last_realtime, now_timeofday, now_realtime)
		midnight_rollovers += max(0, round((rollovercheck_last_timeofday + elapsed) / 864000))
	else if(now_timeofday < rollovercheck_last_timeofday)
		midnight_rollovers++

	rollovercheck_last_timeofday = now_timeofday
	rollovercheck_last_realtime = now_realtime
	return midnight_rollovers

var/global/cached_game_time
var/global/last_world_time
var/global/time_offset = 0

/// Returns the current game time in ticks, adjusted for how much of the current tick has been used.
/proc/get_game_time()
    if (world.time != last_world_time)
        last_world_time = world.time
        time_offset = (world.tick_usage > 100) ? (world.tick_usage - 100) * 0.01 : 0
        cached_game_time = world.time + (time_offset + world.tick_usage * 0.01) * world.tick_lag

    return cached_game_time
	
var/roundstart_hour = 0
var/station_date = ""
var/next_station_date_change = 1 DAYS

#define roundduration2text_in_ticks (round_start_time || round_elapsed_offset ? max(0, world.time - round_start_time) + round_elapsed_offset : 0)
#define station_time_in_ticks (roundstart_hour HOURS + roundduration2text_in_ticks)

/// Returns the in-world station time as hh:mm text.
/proc/stationtime2text()
	if (!roundstart_hour) roundstart_hour = pick(2,7,12,17)
	return time2text(station_time_in_ticks, "hh:mm")

/// Returns the in-world station date as text.
/proc/stationdate2text()
	var/update_time = FALSE
	if (station_time_in_ticks > next_station_date_change)
		next_station_date_change += 1 DAYS
		update_time = TRUE
	if (!station_date || update_time)
		var/extra_days = round(station_time_in_ticks / (1 DAYS)) DAYS
		var/timeofday = world.timeofday + extra_days
		station_date = num2text((text2num(time2text(timeofday, "YYYY"))+544)) + "-" + time2text(timeofday, "MM-DD")
	return station_date

/// Returns the real clock time as hh:mm:ss text.
/proc/time_stamp()
	return time2text(world.timeofday, "hh:mm:ss")

var/next_duration_update = 0
var/next_duration_update_days= 0
var/last_roundduration2text = 0
var/last_roundduration2text_days = 0
var/round_start_time = 0
/// Saved active-server time, independent of the new process's world.time.
var/round_elapsed_offset = 0

/// Round start hook that records the start time of the round.
/hook/roundstart/proc/start_timer()
	round_start_time = world.time
	round_elapsed_offset = 0
	time_offset = 0
	return TRUE

/// Returns the elapsed round time as hh:mm text.
/proc/roundduration2text()
	if (!round_start_time && !round_elapsed_offset)
		return "00:00"
	if (last_roundduration2text && world.time < next_duration_update)
		return last_roundduration2text

	var/mills = roundduration2text_in_ticks // 1/10 of a second, not real milliseconds but whatever
	//var/secs = ((mills % 36000) % 600) / 10 //Not really needed, but I'll leave it here for reference.. or something
	var/mins = round((mills % 36000) / 600)
	var/hours = round(mills / 36000)

	mins = mins < 10 ? add_zero(mins, TRUE) : mins
	hours = hours < 10 ? add_zero(hours, TRUE) : hours

	last_roundduration2text = "[hours]:[mins]"
	next_duration_update = world.time + 1 MINUTES
	return last_roundduration2text

/// Returns the elapsed round time as text with days, hours and minutes.
/proc/roundduration2text_days()
	if (!round_start_time && !round_elapsed_offset)
		return "0 mins"

	if (last_roundduration2text_days && world.time < next_duration_update_days)
		return last_roundduration2text_days

	var/mills = roundduration2text_in_ticks // 1/10 of a second, not real milliseconds but whatever
	var/mins = round((mills % 36000) / 600)
	var/hours = round(mills / 36000)
	var/days = round(hours/24)
	hours = hours - (days*24)
	if (hours >=1 && days >= 1)
		last_roundduration2text_days = "[days] day[days >= 2 ? "s" : ""], [hours] hour[hours >= 2 ? "s" : ""], [mins] min[mins >= 2 ? "s" : ""]"
	else if (hours >=1 && days < 1)
		last_roundduration2text_days = "[hours] hour[hours >= 2 ? "s" : ""], [mins] min[mins >= 2 ? "s" : ""]"
	else
		last_roundduration2text_days = "[mins] min[mins >= 2 ? "s" : ""]"
	next_duration_update_days = world.time + 1 MINUTES
	return last_roundduration2text_days

///Returns the world time in english
/proc/worldtime2text(time = world.time)
	return "[round(time / 36000)+12]:[(time / 600 % 60) < 10 ? add_zero(time / 600 % 60, 1) : time / 600 % 60]"
