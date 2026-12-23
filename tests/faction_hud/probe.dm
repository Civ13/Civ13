// The transport is a counted list. The selector still uses BYOND view(),
// actual image identities, and the production faction HUD decision.
#define CONSCIOUS 0
#define BASE_FACTION 1
#define FACTION_TO_ENEMIES 2
#define HUD_PLANE 30
#define MAP_AFRICAN_WARLORDS "warlords"
#define ishuman(M) istype(M, /mob/living/human)

world
	maxx = 40
	maxy = 40
	maxz = 2

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/datum/faction_image_sink
	var/list/images = list()
	var/list/faction_hud_images_shown
	// Never set: a plain view, not one turned to an angle (code/modules/free_view).
	var/datum/free_view/free_view

/datum/free_view/proc/badges(list/want)
	CRASH("the fixture's viewer has no turned view")

/datum/job
	var/flag = "red"

/datum/job/proc/base_type_flag()
	return flag

/mob
	var/datum/faction_image_sink/faction_image_sink
	var/original_job_title = "Soldier"
	var/stat = CONSCIOUS

/mob/proc/in_view(turf/T)
	return view(T)

/proc/get_turf(atom/A)
	return A.loc

/mob/living/human
	var/datum/job/original_job = new
	var/base_faction = "red"
	var/civilization = "none"
	var/nationality
	var/leader = FALSE
	var/list/hud_list

/mob/living/human/New()
	..()
	var/sheet = 'icons/mob/hud_1713.dmi'
	hud_list = list(image(sheet, src, "civ1"), image(sheet, src, "civ2"))

/datum/map_stub
	var/civilizations = FALSE
	var/nomads = FALSE
	var/ID = "fixture"

var/datum/map_stub/map = new
var/list/faction_hud_users = list()
var/list/failures = list()
var/checks = 0
var/publications = 0

/proc/check(condition, name)
	checks++
	if (!condition)
		failures += name

/world/New()
	var/mob/living/human/H = new(locate(20, 20, 1))
	var/mob/living/human/T = new(locate(21, 20, 1))
	var/datum/faction_image_sink/V = new
	H.faction_image_sink = V
	var/image/ally = T.hud_list[BASE_FACTION]
	var/image/enemy = T.hud_list[FACTION_TO_ENEMIES]
	var/image/unrelated = image('icons/mob/hud_1713.dmi', T)
	V.images += unrelated
	process_faction_hud(H)
	check((ally in V.images) && !(enemy in V.images), "first refresh publishes exactly the allied badge")

	T.original_job.flag = "blue"
	process_faction_hud(H)
	var/stale_after_switch = (ally in V.images)
	check((enemy in V.images) && !stale_after_switch, "changing faction replaces the old badge on the same refresh")
	T.invisibility = 50
	process_faction_hud(H)
	check(!(enemy in V.images), "visibility loss retires the previous badge")
	T.invisibility = 0
	process_faction_hud(H)
	check(enemy in V.images, "becoming visible republishes the current badge")

	T.loc = locate(21, 20, 2)
	process_faction_hud(H)
	check(!(enemy in V.images), "changing levels retires the old badge")
	var/mob/alternate = new(locate(20, 20, 2))
	process_faction_hud(H, alternate)
	check(enemy in V.images, "the supplied viewpoint controls publication")
	process_faction_hud(H)
	check(!(enemy in V.images), "returning from the alternate view retires its badges")

	var/list/crowd = list()
	for (var/i = 1 to 30)
		var/mob/living/human/F = new(locate(17 + i % 6, 16 + round(i / 6), 1))
		crowd += F.hud_list[BASE_FACTION]
	process_faction_hud(H)
	check(!length(crowd - V.images), "all 30 nearby badges appear on the first refresh")
	publications = 0
	for (var/i = 1 to 100)
		process_faction_hud(H)
	var/steady = publications
	check(!steady && !length(crowd - V.images), "100 steady refreshes attempt no image-list writes")
	H.stat = 1
	process_faction_hud(H)
	check(V.images.len == 1 && (unrelated in V.images), "losing HUD eligibility clears only owned images")
	H.stat = CONSCIOUS
	process_faction_hud(H)
	check(!length(crowd - V.images), "regaining eligibility publishes the current images")
	H.base_faction = null
	process_faction_hud(H)
	check(V.images.len == 1 && (unrelated in V.images), "losing the viewer's faction clears owned images")
	H.base_faction = "red"
	V.images = list()
	V.faction_hud_images_shown = null
	process_faction_hud(H)
	check(!length(crowd - V.images), "resetting the login sink repopulates the HUD")
	check(!port, "fixture has no listening socket")
	text2file(json_encode(list("checks" = checks, "failures" = failures, "stale_allied_badge_after_faction_change" = stale_after_switch, "steady_refreshes" = 100, "nearby_targets" = 30, "steady_image_list_writes" = steady)), "result.json")
	del(world)
