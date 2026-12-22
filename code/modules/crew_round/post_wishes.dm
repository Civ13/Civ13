// Post wishes: the posts a player would like in each department of a crew
// round, best first. A player picks the department itself when joining, so only
// the post inside it is left to wish for. Wishes are set on the Crew posts tab
// of Character Setup, saved with the player's settings and read by the roster
// (crew_roster.dm): whoever hands out posts sees them, and the duty roster
// follows them when nobody does.
//
// A wish is "department id:post". One for a department or post this round does
// not have is kept and ignored, so different crew modes share one list.

#define CREW_WISHES_MAX 60

/datum/preferences
	// Wished posts, best first (post_wishes.dm).
	var/list/crew_posts = null

/// Returns the posts of department D that wishes names, best first.
/proc/crew_wished_posts(list/wishes, datum/department/D)
	. = list()
	if (!D)
		return
	for (var/wish in wishes)
		var/at = istext(wish) ? findtext(wish, ":") : 0
		if (!at || copytext(wish, 1, at) != D.id)
			continue
		var/post = copytext(wish, at + 1)
		if (post in D.posts)
			. |= post

/// Returns this member's wished posts in the department they are in, best first.
/datum/crew_member/proc/wished_posts()
	return crew_wished_posts(wishes, department)

/// Returns the Crew posts tab's data: each department's posts and their place among this player's wishes. Null when this is not a crew round.
/datum/preferences/proc/crew_posts_setup_data()
	var/datum/crew_roster/R = crew_roster()
	if (!R)
		return null
	var/list/rows = list()
	for (var/id in R.departments)
		var/datum/department/D = R.departments[id]
		if (!D.posts.len)
			continue
		var/list/wished = crew_wished_posts(crew_posts, D)
		var/list/posts = list()
		for (var/post in D.posts)
			posts += list(list("name" = post, "value" = "[D.id]:[post]", "place" = wished.Find(post)))
		rows += list(list("id" = D.id, "name" = D.name, "colour" = D.colour, "posts" = posts))
	return list("departments" = rows)

/// Adds wish as the next choice in its department, or takes it out when it is there already. Returns TRUE when it named a post of this round.
/datum/preferences/proc/setup_crew_post(wish, mob/user)
	var/datum/crew_roster/R = crew_roster()
	var/at = istext(wish) ? findtext(wish, ":") : 0
	if (!R || !at)
		return FALSE
	var/datum/department/D = R.department(copytext(wish, 1, at))
	if (!D || !(copytext(wish, at + 1) in D.posts))
		return FALSE
	var/list/kept = list()
	for (var/other in crew_posts)
		if (istext(other) && length(other))
			kept |= other
	if (wish in kept)
		kept -= wish
	else if (kept.len < CREW_WISHES_MAX)
		kept += wish
	crew_posts = kept
	// Someone still waiting for a post may change their mind.
	R.member(user?.mind)?.wishes = kept.Copy()
	return TRUE

#undef CREW_WISHES_MAX
