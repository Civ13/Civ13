// python3 tests/ecology_spawning/run_linux.py . tests/tgui/still_camera_frame_probe.dm 180
// Intercept the printed photo to sample its native bitmap before opening a viewer.
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

var/photo_probe_failed = 0
var/photo_probe_runtime = FALSE

/world/Error(exception/e)
	photo_probe_runtime = TRUE
	world.log << "runtime error: [e] [e.file]:[e.line]"

/mob/living/human/photo_probe/New()
	return

/obj/item/camera/photo_probe
	var/obj/item/weapon/photo/output

/obj/item/camera/photo_probe/printpicture(mob/user, obj/item/weapon/photo/p)
	output = p

/proc/photo_probe_color(x, y)
	return lowertext(rgb(10 + x * 12, 10 + y * 12, 110))

/proc/photo_probe_check(label, actual, expected)
	var/ok = actual == expected
	if (!ok)
		photo_probe_failed++
	world.log << "[ok ? "PASS" : "FAIL"] [label] got=[actual] expected=[expected]"

/world/New()
	OpenPort("none")
	GLOB.all_observable_events = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	for (var/turf/T in world)
		var/icon/sample = icon('icons/effects/96x96.dmi', "")
		sample.Scale(32, 32)
		sample.Blend(photo_probe_color(T.x, T.y), ICON_OVERLAY)
		T.icon = sample
		T.icon_state = ""
		T.opacity = FALSE
	var/mob/living/human/photo_probe/user = new(locate(1, 4, 1))
	user.name = "Photographer"
	var/obj/item/camera/photo_probe/camera = new(user)
	camera.pictures_left = 5
	var/turf/target = locate(4, 5, 1)
	for (var/size in list(1, 3, 5, 7))
		camera.size = size
		camera.afterattack(target, user, FALSE)
		var/icon/bitmap = camera.output.img
		var/mid = (size - 1) / 2
		photo_probe_check("size [size] width", bitmap.Width(), size * 32)
		photo_probe_check("size [size] center", lowertext(bitmap.GetPixel(16 + mid * 32, 16 + mid * 32)), photo_probe_color(4, 5))
		photo_probe_check("size [size] first pixel", lowertext(bitmap.GetPixel(1, 1)), photo_probe_color(4 - mid, 5 - mid))
		photo_probe_check("size [size] last pixel", lowertext(bitmap.GetPixel(size * 32, size * 32)), photo_probe_color(4 + mid, 5 + mid))
		photo_probe_check("size [size] east edge", lowertext(bitmap.GetPixel(size * 32, 16 + mid * 32)), photo_probe_color(4 + mid, 5))
		photo_probe_check("size [size] north edge", lowertext(bitmap.GetPixel(16 + mid * 32, size * 32)), photo_probe_color(4, 5 + mid))
		photo_probe_check("size [size] southwest", lowertext(bitmap.GetPixel(16, 16)), photo_probe_color(4 - mid, 5 - mid))
		photo_probe_check("size [size] northeast", lowertext(bitmap.GetPixel(size * 32 - 16, size * 32 - 16)), photo_probe_color(4 + mid, 5 + mid))
	photo_probe_check("film used once per capture", camera.pictures_left, 1)
	text2file(json_encode(list("failures" = photo_probe_failed, "runtime_error" = photo_probe_runtime)), "result.json")
	del(world)
