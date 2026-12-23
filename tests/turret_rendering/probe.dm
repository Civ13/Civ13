// Minimal native world for the production turret presenter. The image sink
// stands in for the client; BYOND still implements range(), loc and images.
world
	maxx = 80
	maxy = 80
	maxz = 2
	turf = /turf

/world/OpenPort(port)
	return FALSE

/world/IsBanned(key, address, computer_id)
	return TRUE

/datum/turret_viewer
	var/view = "21x15"
	var/pixel_x = 0
	var/pixel_y = 0
	var/list/images = list()
	var/list/turret_images_shown
	var/datum/turned_view/free_view // none: this player's view is not turned

/datum/turned_view/proc/vehicle_tops_update()
	return

/mob/living/human
	var/datum/turret_viewer/turret_viewer = new
	var/buckled = FALSE
	var/looking = FALSE

/obj/structure/vehicleparts/frame
	var/obj/structure/vehicleparts/axis/axis

/obj/structure/vehicleparts/axis

/obj/structure/turret
	var/image/turret_image
	var/image/turret_roof_image

// The production turret joins the world's list the same way (siege/turret.dm).
/obj/structure/turret/New()
	if (!vehicle_turrets)
		vehicle_turrets = list()
	vehicle_turrets[src] = TRUE
	..()

/obj/structure/turret/proc/replace_images()
	var/sheet = 'icons/obj/vehicles/vehicles256x256.dmi'
	turret_image = image(sheet, src, "t34_turret", layer = 12, pixel_x = -112, pixel_y = -112)
	turret_roof_image = image(sheet, src, "t34_turret_roof", layer = 13, pixel_x = -112, pixel_y = -112)

var/list/failures = list()
var/checks = 0
var/publications = 0

/proc/check(condition, name)
	checks++
	if (!condition)
		failures += name

/proc/make_turret(turf/at)
	var/obj/structure/turret/T = new(at)
	T.replace_images()
	return T

/world/New()
	var/mob/living/human/H = new(locate(40, 40, 1))
	var/datum/turret_viewer/V = H.turret_viewer
	var/obj/structure/turret/edge = make_turret(locate(55, 40, 1))
	var/image/old_body = edge.turret_image
	var/image/old_roof = edge.turret_roof_image
	H.process_turret_roofs()
	check((old_body in V.images) && (old_roof in V.images), "inclusive preload boundary on first publication")
	edge.replace_images()
	H.process_turret_roofs()
	check(!(old_body in V.images) && !(old_roof in V.images), "replacement retires old images at preload boundary")
	check((edge.turret_image in V.images) && (edge.turret_roof_image in V.images), "replacement publishes new boundary images on same refresh")
	var/list/obsolete_images = list(old_body, old_roof)
	for (var/i = 1 to 31)
		obsolete_images += edge.turret_image
		obsolete_images += edge.turret_roof_image
		edge.replace_images()
		H.process_turret_roofs()
	var/stale_at_edge = length(obsolete_images & V.images)
	check(!stale_at_edge, "no obsolete images after 32 replacements at the preload boundary")
	old_body = edge.turret_image
	old_roof = edge.turret_roof_image
	edge.loc = locate(56, 40, 1)
	H.process_turret_roofs()
	check(!(old_body in V.images) && !(old_roof in V.images), "leaving preload window retires images")

	var/obj/structure/turret/nearby = make_turret(locate(41, 40, 1))
	H.process_turret_roofs()
	check((nearby.turret_image in V.images) && !(nearby.turret_roof_image in V.images), "on foot keeps body and hides nearby stationary turret roof")
	H.buckled = TRUE
	H.looking = TRUE
	H.process_turret_roofs()
	check(nearby.turret_roof_image in V.images, "buckled lookout keeps roof")
	H.buckled = FALSE
	H.looking = FALSE
	var/obj/structure/vehicleparts/frame/viewer_frame = new(H.loc)
	var/obj/structure/vehicleparts/frame/turret_frame = new(nearby.loc)
	viewer_frame.axis = new
	turret_frame.axis = viewer_frame.axis
	H.process_turret_roofs()
	check(!(nearby.turret_roof_image in V.images), "same vehicle hides nearby roof")
	turret_frame.axis = new
	H.process_turret_roofs()
	check(nearby.turret_roof_image in V.images, "different vehicle keeps nearby roof")
	V.pixel_x = 32
	var/obj/structure/turret/ahead = make_turret(locate(65, 40, 1))
	H.process_turret_roofs()
	check(ahead.turret_image in V.images, "eastward pan preloads the offset window")
	V.pixel_x = 0
	H.process_turret_roofs()
	check(!(ahead.turret_image in V.images), "resetting pan retires pictures outside the window")
	H.loc = locate(40, 40, 2)
	H.process_turret_roofs()
	check(!(nearby.turret_image in V.images), "z transition retires previous level pictures")
	H = new(locate(40, 40, 1))
	V = H.turret_viewer
	var/image/other_picture = image('icons/obj/vehicles/vehicles256x256.dmi', H.loc)
	V.images += other_picture
	var/list/parked = list()
	for (var/i = 1 to 24)
		var/obj/structure/turret/T = make_turret(locate(42 + i % 8, 36 + round(i / 8), 1))
		parked += T.turret_image
		parked += T.turret_roof_image
	H.process_turret_roofs()
	check(other_picture in V.images, "unrelated image using turret sheet survives refresh")
	check(!length(parked - V.images), "all 48 parked turret images are published")
	publications = 0
	for (var/i = 1 to 100)
		H.process_turret_roofs()
	var/stationary_publications = publications
	check(!stationary_publications, "stationary scene performs zero image list mutations")
	check(!length(parked - V.images), "all 48 parked images remain published")
	var/image/published_body = nearby.turret_image
	V.images = list()
	V.turret_images_shown = null
	H.process_turret_roofs()
	check(published_body in V.images, "cleared login sink repopulates on first refresh")
	check(port == 0, "headless fixture has no listening port")
	text2file(json_encode(list("checks" = checks, "failures" = failures, "stale_images_after_32_replacements" = stale_at_edge, "parked_turrets" = parked.len / 2, "steady_refreshes" = 100, "steady_image_list_mutations" = stationary_publications)), "result.json")
	del(world)
