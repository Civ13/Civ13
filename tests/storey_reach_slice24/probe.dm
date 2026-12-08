// Full-source probe: reach and sight across storeys (loft_storeys.dm).
// in_range() and Adjacent() keep to one storey (stairs reach both, turfs are
// every storey's ground), nothing changes in a world with no lofts, the loft
// piece and wall lists the checks run on, and wall sight from the wall list.
/world
	hub = ""
	visibility = 0
	maxx = 24
	maxy = 24
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/s24_probe/New()
	map = src

/mob/living/human/s24_probe/human_subtile_authority(client/owner)
	return TRUE

var/list/s24_probe_log = list()
var/list/s24_probe_failed = list()

/proc/s24_probe_check(ok, label)
	s24_probe_log += label
	if (!ok)
		s24_probe_failed += label

/proc/s24_probe_human(x, y)
	var/mob/living/human/s24_probe/H = new(locate(x, y, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	return H

/proc/s24_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/s24_probe

	var/obj/structure/loft/L1 = new(locate(5, 5, 1))
	var/mob/living/human/s24_probe/up = s24_probe_human(5, 5)
	up.loft_floor = L1
	var/mob/living/human/s24_probe/below = s24_probe_human(5, 5)
	var/obj/structure/airship_helm/s24_probe/helm = new(locate(5, 6, 1))
	helm.craft = new /datum/craft
	s24_probe_check(helm.mfd_usable(below), "mfd_same_storey")
	s24_probe_check(!helm.mfd_usable(up), "mfd_loft_refused")
	usr = up
	helm.inspect_airship()
	s24_probe_check(!helm.s24_opened, "inspect_loft_refused")
	usr = below
	helm.inspect_airship()
	s24_probe_check(helm.s24_opened, "inspect_same_storey")
	var/obj/structure/closet/crate/C = new(locate(6, 6, 1))
	C.opened = TRUE
	new /obj/item/stack/money(locate(6, 6, 1))
	s24_probe_check(length(sea_haul_money(helm)) == 1, "money_same_storey")
	C.storey_fitting = 1
	s24_probe_check(!length(sea_haul_money(helm)), "money_loft_crate_skipped")

/obj/structure/airship_helm/s24_probe
	var/s24_opened = FALSE

/obj/structure/airship_helm/s24_probe/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = 1)
	s24_opened = TRUE

/world/New()
	OpenPort("none")
	var/error = null
	try
		s24_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] [probe_error.file]:[probe_error.line]"
	text2file(json_encode(list("failures" = (error ? 1 : 0) + s24_probe_failed.len, "failed" = s24_probe_failed, "checks" = s24_probe_log.len, "log" = s24_probe_log, "error" = error)), "result.json")
	del(world)
