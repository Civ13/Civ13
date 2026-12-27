// What the nomad clans think of each player, by ckey. Word travels between
// clans, so one score covers raiders and traders alike. Trading and paying
// tribute raise it; theft, striking first and killing traders lower it. It
// fades toward zero by one point per real day. Stored with world.realtime in
// data/nomad_reputation.json, never in the world save; in a shard group one
// file per player in the shared account folder (account_files.dm), so the
// clans know a player in every region.
//
// Effects: trusted players get better prices; distrusted ones pay more;
// wanted players are refused trade, and raiders who meet them attack on sight.

#define NOMAD_REP_FILE "data/nomad_reputation.json"
#define NOMAD_REP_LIMIT 30
#define NOMAD_REP_DAY 864000 // world.realtime deciseconds per day
#define NOMAD_REP_FRIEND 15
#define NOMAD_REP_TRUSTED 5
#define NOMAD_REP_DISTRUSTED -4
#define NOMAD_REP_WANTED -8

var/global/list/nomad_reputation // ckey = list("score", "at", "trades", "tributes", "thefts", "attacks", "kills")

/// Returns the reputation change for each kind of action toward nomads.
/proc/nomad_rep_weights()
	return list("trade" = 1, "tribute" = 2, "theft" = -4, "attack" = -3, "kill" = -6)

/// Returns the reputation row with a numeric time, or null when it is malformed.
/proc/nomad_rep_clean_row(list/row)
	if (!islist(row))
		return null
	if (istext(row["at"]))
		row["at"] = text2num(row["at"])
	return isnum(row["score"]) && isnum(row["at"]) ? row : null

/// Loads reputation rows from the file at path, returning them as a list.
/proc/nomad_rep_load_file(path)
	var/list/data = null
	if (fexists(path))
		try
			data = json_decode(file2text(path))
		catch
			data = null
	return islist(data) ? data : list()

/// Loads the nomad reputation table if it is not loaded yet.
/proc/nomad_rep_load()
	if (islist(nomad_reputation))
		return
	nomad_reputation = list()
	// In a shard group rows are read one player at a time (nomad_rep_row).
	if (account_files_shared())
		return
	var/list/data = nomad_rep_load_file(NOMAD_REP_FILE)
	for (var/ckey in data)
		var/list/row = nomad_rep_clean_row(data[ckey])
		if (istext(ckey) && row)
			nomad_reputation[ckey] = row

// A player's row, read from the shared file the first time it is needed (and
// again after they arrive from another region), seeded from the region files.
/// Returns the reputation row for ckey, loading it when needed, or null.
/proc/nomad_rep_row(ckey)
	nomad_rep_load()
	if (!ckey)
		return null
	if (account_files_shared() && !(ckey in nomad_reputation))
		var/list/row = null
		var/path = account_shared_path("nomad_reputation", ckey, "json")
		if (fexists(path))
			row = nomad_rep_clean_row(nomad_rep_load_file(path))
		else if (path)
			for (var/source in account_region_copies(NOMAD_REP_FILE))
				var/list/data = nomad_rep_load_file(source)
				row = nomad_rep_clean_row(data[ckey])
				if (row)
					break
		nomad_reputation[ckey] = row // null: read, nothing kept
	return nomad_reputation[ckey]

/// Drops the cached reputation row for ckey.
/proc/nomad_rep_arrived(ckey)
	if (islist(nomad_reputation))
		nomad_reputation -= ckey

// json_encode keeps six digits of a number, which moves a world.realtime
// stamp by up to several minutes; the stamp is written out in full instead.
/// Returns a copy of the reputation row prepared for saving.
/proc/nomad_rep_row_out(list/row)
	row = row.Copy()
	row["at"] = num2text(row["at"], 12)
	return row

/// Saves the reputation table, or only the row for ckey when files are shared.
/proc/nomad_rep_save(ckey = null)
	if (!islist(nomad_reputation))
		return
	if (account_files_shared())
		if (!ckey)
			return
		var/path = account_shared_path("nomad_reputation", ckey, "json")
		if (!path)
			return
		// A cleared row is written too, so the region files never seed it again.
		var/list/row = nomad_reputation[ckey]
		if (!islist(row))
			row = list("score" = 0, "at" = world.realtime)
		account_file_write(path, json_encode(nomad_rep_row_out(row)))
		return
	var/list/keep = list()
	for (var/ckey_kept in nomad_reputation)
		if (nomad_rep_score(ckey_kept) != 0)
			keep[ckey_kept] = nomad_reputation[ckey_kept]
	nomad_reputation = keep
	var/list/out = list()
	for (var/ckey_kept in keep)
		out[ckey_kept] = nomad_rep_row_out(keep[ckey_kept])
	fdel(NOMAD_REP_FILE)
	text2file(json_encode(out), NOMAD_REP_FILE)

// The score after fading toward zero since it last changed.
/// Returns the current reputation score of ckey with nomads, or 0.
/proc/nomad_rep_score(ckey)
	var/list/row = nomad_rep_row(ckey)
	if (!islist(row))
		return 0
	var/score = row["score"]
	// world.realtime is a float near 1e10, so allow a minute of rounding slack.
	var/faded = max(0, round((world.realtime - row["at"] + 600) / NOMAD_REP_DAY))
	if (score > 0)
		return max(0, score - faded)
	return min(0, score + faded)

/// Returns the standing name for a reputation score, such as friend or trusted.
/proc/nomad_rep_standing(score)
	if (score >= NOMAD_REP_FRIEND)
		return "friend"
	if (score >= NOMAD_REP_TRUSTED)
		return "trusted"
	if (score <= NOMAD_REP_WANTED)
		return "wanted"
	if (score <= NOMAD_REP_DISTRUSTED)
		return "distrusted"
	return "stranger"

/// Records an action what by ckey, changing their reputation. Returns the new score, or 0 when invalid.
/proc/nomad_rep_record(ckey, what)
	var/list/weights = nomad_rep_weights()
	if (!ckey || !(what in weights))
		return 0
	var/score = clamp(nomad_rep_score(ckey) + weights[what], -NOMAD_REP_LIMIT, NOMAD_REP_LIMIT)
	var/list/row = nomad_reputation[ckey]
	if (!islist(row))
		row = list()
	row["score"] = score
	row["at"] = world.realtime
	row["[what]s"] = (row["[what]s"] || 0) + 1
	nomad_reputation[ckey] = row
	nomad_rep_save(ckey)
	return score

/// Returns the current reputation score for human H, using visible face
/// recognition on real-life parity worlds instead of OOC ckey.
/proc/nomad_rep_score_for(mob/living/human/H)
	if (!istype(H))
		return 0
	if (!real_life_parity_world())
		return nomad_rep_score(H.ckey)
	var/face = npc_visible_identity(H)
	if (face == "masked stranger")
		return 0
	var/bonus = 0
	for (var/obj/item/weapon/paper/trade_writ/W in list(H.l_hand, H.r_hand))
		bonus = max(bonus, W.trust_bonus)
	return clamp(nomad_rep_score(face) + bonus, -NOMAD_REP_LIMIT, NOMAD_REP_LIMIT)

// A trader's price for this buyer.
/// Returns price adjusted by the reputation of ckey, cheaper for friends.
/proc/nomad_rep_price(price, ckey)
	var/score = nomad_rep_score(ckey)
	var/factor = 1
	if (score >= NOMAD_REP_FRIEND)
		factor = 0.75
	else if (score >= NOMAD_REP_TRUSTED)
		factor = 0.9
	else if (score <= NOMAD_REP_DISTRUSTED)
		factor = 1.25
	return max(1, round(price * factor))

// Wanted players near a turf, nearest first.
/// Returns the defenders within radius of T whose reputation makes them wanted.
/proc/nomad_rep_wanted_near(turf/T, radius)
	var/list/out = list()
	for (var/mob/living/human/H in nomad_raid_defenders_near(T, radius))
		if (nomad_rep_score(H.ckey) <= NOMAD_REP_WANTED)
			out += H
	return out

/// Admin verb that shows nomad reputation scores.
/client/proc/nomad_reputation_verb()
	set category = "Fun"
	set name = "Nomad Reputation"
	if (!check_rights(R_FUN))
		return
	nomad_rep_load()
	// In a shard group every player's file is read, wherever they were seen.
	if (account_files_shared())
		for (var/folder in flist("../shared-accounts/nomad_reputation/"))
			for (var/name in flist("../shared-accounts/nomad_reputation/[folder]"))
				if (copytext(name, -5) == ".json")
					nomad_rep_row(copytext(name, 1, -5))
	var/list/lines = list()
	for (var/ckey in nomad_reputation)
		var/score = nomad_rep_score(ckey)
		if (score)
			lines += "[ckey]: [score] ([nomad_rep_standing(score)])"
	to_chat(src, SPAN_NOTICE(lines.len ? "Nomad reputation:<br>[jointext(lines, "<br>")]" : "No player has a nomad reputation."))
	var/who = player_input(src, "Clear a player's reputation? Enter their ckey, or leave blank.", "Nomad reputation", null, "text", null, TRUE)
	who = ckey(who)
	if (who && nomad_reputation[who])
		if (account_files_shared())
			nomad_reputation[who] = list("score" = 0, "at" = world.realtime)
			nomad_rep_save(who)
		else
			nomad_reputation -= who
			nomad_rep_save()
		log_admin("[key_name(src)] cleared the nomad reputation of [who].")
		message_admins("[key_name(src)] cleared the nomad reputation of [who].")
