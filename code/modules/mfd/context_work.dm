// ============================================================
// The context display's WORK page (docs/vehicle-mfd.md "Context display")
// ------------------------------------------------------------
// While the character works, the context display (context_mfd.dm) shows the
// job instead of the room or the road:
//
// - a timed action in progress, the one the progress bar over their head
//   times (/datum/progressbar records itself as the mob's context_work_bar):
//   what they work on and with, how far along it is and the time left. Only
//   actions of CONTEXT_WORK_MIN or longer take the display, so a moment's
//   action does not flick it away and back;
// - a station they work, while they stand at it: a station offers a job by
//   answering mfd_job(user) (below) with what it is doing, how far along,
//   and what stops it, in its own words. The station counts once they have
//   used it (mfd_context_work_used()); walking past one never takes the
//   display. OPEN calls the station's own menu (mfd_job_open()) when it has
//   one, so acting stays where it was.
//
// It only reads. Stations that offer a job: the research bench
// (research_bench.dm) and the rendering kettle (rendering_kettle.dm). Nothing
// here is saved.
// ============================================================

#define CONTEXT_WORK_MIN 30 // deciseconds: shorter timed actions leave the display where it is

/// The progress bar of the timed action this mob is doing now, set by /datum/progressbar.
/mob/var/tmp/datum/progressbar/context_work_bar = null
/// The station this character last worked, as a weak reference: kept while they stand at it.
/mob/living/human/var/tmp/datum/weakref/context_work_station = null

// What a station is doing for user: list("job" = what it does, "progress" =
// 0 to 1 or -1 when it has no measure, "left" = seconds or -1, "blocked" =
// what stops it or "", "menu" = TRUE when OPEN may call its menu), or null
// when it has no job to show.
/// Returns this station's job as the WORK page shows it to user, or null.
/atom/proc/mfd_job(mob/user)
	return null

/// Opens this station's own menu for user, as clicking it would.
/atom/proc/mfd_job_open(mob/user)
	attack_hand(user)

/// Notes that H worked station, so their context display may show its job.
/proc/mfd_context_work_used(mob/living/human/H, atom/station)
	if (istype(H) && station)
		H.context_work_station = WEAKREF(station)

/// Returns the station H worked and still stands at with a job to show, or null.
/mob/living/human/proc/context_worked_station()
	if (!context_work_station)
		return null
	var/atom/A = context_work_station.resolve()
	if (!A || QDELETED(A) || get_turf(A) == null || !within_reach(src, A) || A.z != z || !islist(A.mfd_job(src)))
		context_work_station = null
		return null
	return A

/// Returns the progress bar of H's timed action when it is long enough to show, or null.
/proc/context_work_bar_of(mob/living/human/H)
	var/datum/progressbar/B = H ? H.context_work_bar : null
	if (!B || QDELETED(B) || B.user != H || B.goal < CONTEXT_WORK_MIN)
		return null
	return B

// ---------------------------------------------------------------- the source

/obj/context_work_survey
	name = "work"
	anchored = TRUE
	simulated = FALSE
	should_save = FALSE
	var/mob/living/human/owner = null

/obj/context_work_survey/New(loc, mob/living/human/H)
	..()
	SET_WEAK(owner, H)

/obj/context_work_survey/Destroy()
	SET_WEAK(owner, null)
	return ..()

/obj/context_work_survey/mfd_kind()
	return "work"

/obj/context_work_survey/mfd_usable(mob/user)
	return user == owner && !QDELETED(owner) && (context_work_bar_of(owner) || owner.context_worked_station())

/obj/context_work_survey/mfd_pages(mob/user)
	return mfd_usable(user) ? list("WORK") : null

/obj/context_work_survey/mfd_title(mob/user)
	var/atom/S = owner ? owner.context_worked_station() : null
	return S ? "[S.name]" : "Work"

/obj/context_work_survey/mfd_reading(page, mob/user, datum/mfd/view)
	if (page != "WORK" || user != owner)
		return list()
	var/list/R = list()
	var/datum/progressbar/B = context_work_bar_of(owner)
	if (B)
		var/atom/target = B.work_target ? B.work_target.resolve() : null
		var/obj/item/held = owner.get_active_hand()
		var/done = clamp((world.time - B.started) / B.goal, 0, 1)
		R["action"] = list(
			"on" = target && target != owner ? "[target.name]" : "",
			"with" = held ? "[held.name]" : "",
			"progress" = round(done, 0.01),
			"left" = max(0, round((B.started + B.goal - world.time) / 10, 0.1)))
	var/atom/S = owner.context_worked_station()
	if (S)
		var/list/J = S.mfd_job(owner)
		R["station"] = list(
			"name" = "[S.name]",
			"job" = istext(J["job"]) ? J["job"] : "",
			"progress" = isnum(J["progress"]) ? round(J["progress"], 0.01) : -1,
			"left" = isnum(J["left"]) ? J["left"] : -1,
			"blocked" = istext(J["blocked"]) ? J["blocked"] : "",
			"menu" = !!J["menu"],
			"dir" = get_turf(S) == get_turf(owner) ? "here" : dir2text(get_dir(owner, S)))
	return R

/obj/context_work_survey/mfd_order(page, order, value, mob/user, datum/mfd/view)
	if (page != "WORK" || user != owner)
		return "Nothing answers."
	if (order == "open")
		var/atom/S = owner.context_worked_station()
		if (!S)
			return "You are not at it any more."
		var/list/J = S.mfd_job(owner)
		if (!J["menu"])
			return "Work it by hand."
		S.mfd_job_open(owner)
		return null
	return "Nothing answers."

#undef CONTEXT_WORK_MIN
