// Isolated real-client pixel fixture. No game startup, live state or credentials.
#define TRUE 1
#define FALSE 0
#define GAME_PLANE 1
#define LIGHTING_PLANE 3
#define LIGHTING_MASK_PLANE 4
#define ROOT_TREE_PLANE 6
#define ROOT_WEATHER_PLANE 7
#define HUD_PLANE 15
#define LIGHTING_COMPOSITION_V2 1
#define CIV13_GEOMETRIC_LOS_CORE 1
#define CIV13_ROOT_TREE_PRESENTATION 1
#define INVISIBILITY_LIGHTING 20
#define INVISIBILITY_LEVEL_TWO 45
#define LIGHTING_LAYER 13
#define GAME_STATE_PREGAME 1
#define RR 1
#define GR 5
#define BR 9
#define AR 13
#define LIGHTING_BASE_MATRIX list(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)
#define ismovable(A) istype(A,/atom/movable)
#define isturf(A) istype(A,/turf)
#define OPPOSITE_DIR(D) turn(D,180)
/world
	name = "Civ13 root RGB pixel fixture"
	hub = ""
	visibility = 0
	view = 7
	fps = 20
	maxx = 21
	maxy = 21
	maxz = 1
	turf = /turf/floor/plating
	mob = /mob/living/human
/datum
	var/should_save = FALSE
	proc/Destroy()
		return
/atom
	var/gcDestroyed = FALSE
	var/gc_destroyed = FALSE
	var/simulated = FALSE
	proc/InCone(mob/user, facing)
		return FALSE
/atom/movable
	plane = GAME_PLANE
	var/anchored = FALSE
/area
	var/dynamic_lighting = TRUE
/turf
	var/atom/movable/lighting_overlay/lighting_overlay
	var/datum/lighting_corner/corner_ne
	var/datum/lighting_corner/corner_se
	var/datum/lighting_corner/corner_sw
	var/datum/lighting_corner/corner_nw
	proc/get_corner(i)
		switch(i)
			if(1)
				return corner_ne
			if(2)
				return corner_se
			if(3)
				return corner_sw
			if(4)
				return corner_nw
		return null
	proc/set_corner(i, datum/lighting_corner/C)
		switch(i)
			if(1)
				corner_ne = C
			if(2)
				corner_se = C
			if(3)
				corner_sw = C
			if(4)
				corner_nw = C
	proc/plain_daylight() // TRUE on streamed ground only
		return FALSE
	proc/plain_daylight_colour()
		return list(1, 1, 1)
	proc/get_window_coeff()
		return 1
/turf/floor/plating
	icon = 'icons/turf/floors.dmi'
	icon_state = "white"
	luminosity = 1
/turf/wall
/obj/structure/simple_door
/obj/structure/wild/tree/live_tree
	name = "tree"
	icon = 'icons/obj/flora/bigtrees.dmi'
	icon_state = "tree_1"
	pixel_x = -16
	layer = 5.11
	opacity = TRUE
	density = TRUE
	anchored = TRUE
/atom/movable/lighting_overlay
	icon = 'icons/effects/icon.png'
	color = LIGHTING_BASE_MATRIX
	plane = LIGHTING_MASK_PLANE
	layer = 13
	blend_mode = BLEND_OVERLAY
	var/needs_update = FALSE
	var/tmp/color_committed = FALSE
	var/last_luminosity
/atom/movable/lighting_fullbright
/datum/lighting_corner
	var/lum_r
	var/lum_g
	var/lum_b
	var/x = 0
	var/y = 0
/datum/lighting_corner/proc/master_direction(turf/T)
	return ((T.x > x) ? EAST : WEST) | ((T.y > y) ? NORTH : SOUTH)
/obj/screen
	plane = HUD_PLANE
/obj/screen/fov
/obj/screen/plane_master
	screen_loc = "CENTER"
	appearance_flags = PLANE_MASTER | NO_CLIENT_COLOR
	blend_mode = BLEND_OVERLAY
	mouse_opacity = 0
	proc/backdrop(mob/M)
		return
/obj/screen/plane_master/game
	plane = GAME_PLANE
/obj/screen/plane_master/weather
	plane = LIGHTING_PLANE
/obj/screen/plane_master/light_mask
	plane = LIGHTING_MASK_PLANE
	blend_mode = BLEND_MULTIPLY
	color = list(1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,0,0,0,0,1)
	var/last_lighting_bypass
/obj/screen/calibration
	icon = 'icons/turf/floors.dmi'
	icon_state = "white"
	color = "#f012b3"
	plane = HUD_PLANE
	screen_loc = "WEST,SOUTH"
	mouse_opacity = 0
/obj/hidden_witness
	icon = 'icons/turf/floors.dmi'
	icon_state = "white"
	color = "#ff00ff"
	invisibility = 100
/datum/hud
	var/list/plane_masters = list()
/datum/configuration
	var/disable_fov = TRUE
/datum/fixture_global_hud
	var/obj/screen/fov/fov = new
/mob
	var/datum/hud/hud_used
/mob/living/human
	var/list/HUDtech = list()
	var/stat = 0
	var/resting = FALSE
	var/lying = FALSE
	var/prone = FALSE
	var/mob/pulling
/proc/is_blind(mob/M)
	return FALSE
/proc/isobserver(mob/M)
	return FALSE
/proc/get_area(atom/A)
	return isturf(A) ? A.loc : null
/proc/environment_sweep_pause(work)
	return FALSE
/datum/fixture_map
	var/list/zlevels_without_lighting = list()
var/global/datum/fixture_map/map
/proc/warning(message)
	CRASH(message)
/proc/qdel(datum/D)
	if(D)
		root_tree_invalidate(D)
		D.Destroy()
		del(D)
var/global/lighting_startup_in_progress = FALSE
var/global/created_lighting_corners_and_overlays = TRUE
var/global/persistence_active_operation
var/global/datum/configuration/config = new
var/global/datum/fixture_global_hud/global_hud = new
var/global/list/time_of_day2luminosity = list("test"=0)
var/global/time_of_day = "test"
var/global/list/fixture_trees = list()
var/global/datum/root_tree_presenter/fixture_presenter
var/global/image/fixture_weather
var/global/client/fixture_client
var/global/fixture_failed = FALSE
var/global/fixture_run
var/global/fixture_manifest
var/global/fixture_head
var/global/fixture_failure_control
var/global/fixture_renderer_control
var/global/fixture_authorized_session = FALSE
var/global/fixture_authorized_identity
var/global/list/fixture_identity_controls = list()

/proc/fixture_fail(reason)
	if(!fixture_failed)
		fixture_failed = TRUE
		fdel("complete.txt")
		text2file(json_encode(list("schema"=2,"run"=fixture_run,"status"="failed","reason"=reason)), "fixture.failed.json")
	return FALSE

/world/Error(exception/E, datum/E_src)
	fixture_fail("native_runtime")
	return ..()

/proc/fixture_hex(value, size)
	if(!istext(value) || length(value) != size)
		return FALSE
	for(var/i = 1, i <= size, i++)
		if(!findtext("0123456789abcdef", copytext(value, i, i+1)))
			return FALSE
	return TRUE

/proc/fixture_check(name, passed)
	if(passed != TRUE)
		return fixture_fail("identity_control_[name]")
	fixture_identity_controls[name] = TRUE
	return TRUE

/proc/fixture_publish(phase, list/witness)
	if(fixture_failed || !islist(witness) || witness["phase"] != phase)
		return fixture_fail("invalid_ack")
	var/path = "phase-[phase].ready.json"
	// Never append to or delete a file a polling reader may hold open.
	if(fexists(path))
		return fixture_fail("duplicate_ack")
	if(!text2file(json_encode(witness), path))
		return fixture_fail("ack_write")
	return TRUE

/proc/fixture_client_allowed(client/C)
	if(!C || C.address != "127.0.0.1")
		return FALSE
	if(copytext(C.key,1,6) == "Guest")
		return TRUE
	return fixture_authorized_session && fixture_authorized_identity && C.ckey == fixture_authorized_identity

/client/New()
	if(!fixture_client_allowed(src) || fixture_client)
		return null
	fixture_client = src
	return ..()
/client/var/adminobs = FALSE

/client/Del()
	if(los_context)
		los_context.retire()
	if(root_tree_presenter)
		root_tree_presenter.retire()
	if(fixture_client == src)
		fixture_client = null
	return ..()

/proc/set_fixture_light(turf/T, red, green, blue)
	if(!T.lighting_overlay)
		var/atom/movable/lighting_overlay/L = new(T)
		T.lighting_overlay = L
	var/list/diagonals = list(NORTHEAST,SOUTHEAST,SOUTHWEST,NORTHWEST)
	for(var/i = 1 to 4)
		var/d = diagonals[i]
		var/datum/lighting_corner/C = new
		C.lum_r = red
		C.lum_g = green
		C.lum_b = blue
		C.x = T.x + ((d & EAST) ? 0.5 : -0.5)
		C.y = T.y + ((d & NORTH) ? 0.5 : -0.5)
		T.set_corner(i, C)
	T.lighting_overlay.update_overlay()

/world/New()
	..()
	var/list/binding = json_decode(file2text("run.binding.json"))
	if(!islist(binding) || binding["schema"] != 2 || !fixture_hex(binding["run"], 32) || !fixture_hex(binding["manifest"], 64) || !fixture_hex(binding["head"], 40) || !(binding["failure_control"] in list(null, "runtime", "admission")))
		fixture_fail("run_binding")
		return
	fixture_run = binding["run"]
	fixture_manifest = binding["manifest"]
	fixture_head = binding["head"]
	fixture_failure_control = binding["failure_control"]
	fixture_renderer_control = binding["renderer_control"]
	if(!(fixture_renderer_control in list(null, "neighbor", "visibility")) || (fixture_renderer_control && fixture_failure_control))
		fixture_fail("control_binding")
		return
	fixture_authorized_session = binding["authorized_session"] == TRUE
	if(fixture_authorized_session)
		if(!fixture_hex(binding["authorized_identity_sha256"], 64))
			fixture_fail("session_binding")
			return
		fixture_authorized_identity = ckey(file2text("authorized-identity.txt"))
		if(!fixture_authorized_identity)
			fixture_fail("session_identity_missing")
			return
	for(var/turf/T in world)
		set_fixture_light(T, 1, 1, 1)
	for(var/point in list(list(9,12),list(10,12),list(14,11),list(16,13)))
		var/obj/structure/wild/tree/live_tree/T = new(locate(point[1],point[2],1))
		fixture_trees += T
	var/obj/structure/wild/tree/live_tree/hidden = fixture_trees[4]
	hidden.color = "#0000ff"
	fixture_weather = image('icons/turf/floors.dmi', locate(10,12,1), "white")
	fixture_weather.color = "#24c8ff"
	fixture_weather.plane = LIGHTING_PLANE
	fixture_weather.layer = 20
	fixture_weather.pixel_y = 32

/mob/living/human/Login()
	..()
	if(fixture_failed || !fixture_run)
		fixture_fail("login_after_failure")
		del(client)
		return
	if(!fixture_client_allowed(client))
		fixture_fail("client_not_allowed")
		del(client)
		return
	loc = locate(11,8,1)
	client.eye = src
	client.view = 7
	see_invisible = 25
	HUDtech["fov"] = new /obj/screen/fov
	hud_used = new
	for(var/path in list(/obj/screen/plane_master/game,/obj/screen/plane_master/weather,/obj/screen/plane_master/light_mask))
		var/obj/screen/plane_master/P = new path
		hud_used.plane_masters["[P.plane]"] = P
		client.screen += P
	client.screen += new /obj/screen/calibration
	client.images += fixture_weather
	update_lighting_plane()
	text2file("READY", "client-ready.txt")
	spawn(1)
		var/phase = 0
		while(client && phase < 9 && !fixture_failed)
			var/requested = text2num(file2text("phase.request"))
			if(requested != phase+1)
				sleep(1)
				continue
			phase = requested
			if(fixture_phase(phase, src) != TRUE || fixture_failed)
				fixture_fail("phase_failed")
				break
			sleep(5)
			var/list/witness = fixture_checkpoint(phase, src)
			if(fixture_failed || !witness)
				fixture_fail("settled_frame_failed")
				break
			if(!fixture_publish(phase, witness))
				break
		if(phase == 9 && !fixture_failed)
			text2file("COMPLETE", "complete.txt")

/proc/fixture_phase(phase, mob/living/human/M)
	if(phase == 1)
		return TRUE // Native identity baseline; no root presenter.
	if(phase == 2)
		if(fixture_failure_control == "runtime")
			CRASH("Injected fixture runtime control")
		if(fixture_failure_control == "admission")
			var/obj/structure/wild/tree/live_tree/rejected_tree = fixture_trees[1]
			rejected_tree.pixel_w = 1
		var/datum/los_context/V = new(M.client)
		for(var/obj/structure/wild/tree/live_tree/T in fixture_trees)
			if(!V.admit_root_tree(T))
				return fixture_fail("root_admission")
		if(!fixture_transform_controls(M, V))
			return FALSE
		fixture_presenter = new(M.client, V)
		if(fixture_presenter.retired)
			return fixture_fail("presenter_admission")
		if(!fixture_plane_refresh_controls(M))
			return FALSE
	else
		fixture_presenter.invalidate()
	if(phase == 3)
		set_fixture_light(locate(9,12,1), 1, 0.2, 0.1)
		set_fixture_light(locate(10,12,1), 0.1, 1, 0.2)
		set_fixture_light(locate(14,11,1), 0.12, 0.18, 0.24)
		set_fixture_light(locate(9,13,1), 0, 0, 0)
	if(phase == 4)
		var/obj/structure/wild/tree/live_tree/T = fixture_trees[1]
		T.loc = locate(8,12,1)
		set_fixture_light(T.loc, 0.2, 0.3, 1)
	if(phase == 5)
		var/obj/structure/wild/tree/live_tree/T = fixture_trees[2]
		qdel(T)
	if(phase == 6)
		M.client.view = "15x15"
	if(phase == 7)
		M.see_invisible = INVISIBILITY_LEVEL_TWO
		M.update_lighting_plane()
	if(phase == 8)
		M.see_invisible = 25
		M.update_lighting_plane()
		var/turf/T = locate(14,11,1)
		var/atom/movable/lighting_overlay/L = T.lighting_overlay
		T.lighting_overlay = null
		qdel(L)
		var/area/A = T.loc
		A.dynamic_lighting = FALSE
		T.sync_fullbright_coverage()
	if(phase == 9)
		new /obj/hidden_witness(locate(11,12,1))
	var/accepted = fixture_presenter.refresh()
	if((phase == 9 && accepted) || (phase != 9 && !accepted))
		return fixture_fail("frame_admission")
	return !fixture_failed

// Native controls execute before phase 2 can be acknowledged. No controller
// may infer that a runtime in this callee automatically aborts its caller.
/proc/fixture_transform_controls(mob/living/human/M, datum/los_context/V)
	var/obj/structure/wild/tree/live_tree/T = fixture_trees[1]
	var/obj/screen/plane_master/G = M.hud_used.plane_masters["[GAME_PLANE]"]
	var/matrix/original_tree = T.transform
	var/matrix/original_plane = G.transform
	if(!fixture_check("helper_null", root_tree_identity_transform(null)) || !fixture_check("tree_default", V.root_tree_admitted(T)))
		return FALSE
	T.transform = null
	if(!fixture_check("tree_null", V.root_tree_admitted(T)))
		return FALSE
	T.transform = matrix(1,0,0,0,1,0)
	if(!fixture_check("tree_identity", V.root_tree_admitted(T)))
		return FALSE
	var/list/changes = list("translate"=matrix(1,0,1,0,1,0), "scale"=matrix(2,0,0,0,1,0), "shear"=matrix(1,1,0,0,1,0), "rotate"=matrix(0,-1,0,1,0,0))
	for(var/name in changes)
		T.transform = changes[name]
		if(!fixture_check("tree_[name]", !root_tree_identity_transform(T.transform) && !V.root_tree_admitted(T)))
			return FALSE
	T.transform = original_tree
	if(!fixture_check("plane_default", root_tree_identity_transform(G.transform)))
		return FALSE
	G.transform = null
	if(!fixture_check("plane_null", root_tree_identity_transform(G.transform)))
		return FALSE
	G.transform = matrix(1,0,0,0,1,0)
	if(!fixture_check("plane_identity", root_tree_identity_transform(G.transform)))
		return FALSE
	for(var/name in changes)
		G.transform = changes[name]
		var/datum/root_tree_presenter/probe = new(M.client, V)
		var/rejected = probe.retired
		probe.retire()
		qdel(probe)
		if(!fixture_check("plane_constructor_[name]", rejected))
			return FALSE
	G.transform = matrix(1,0,0,0,1,0)
	var/datum/root_tree_presenter/identity_probe = new(M.client, V)
	var/identity_admitted = !identity_probe.retired && identity_probe.planes_admitted()
	identity_probe.retire()
	qdel(identity_probe)
	if(!fixture_check("plane_constructor_identity", identity_admitted))
		return FALSE
	G.transform = original_plane
	return !fixture_failed

/proc/fixture_plane_refresh_controls(mob/living/human/M)
	var/obj/screen/plane_master/G = M.hud_used.plane_masters["[GAME_PLANE]"]
	var/matrix/original_plane = G.transform
	var/list/changes = list("translate"=matrix(1,0,1,0,1,0), "scale"=matrix(2,0,0,0,1,0), "shear"=matrix(1,1,0,0,1,0), "rotate"=matrix(0,-1,0,1,0,0))
	for(var/name in changes)
		G.transform = changes[name]
		if(!fixture_check("plane_refresh_[name]", !fixture_presenter.planes_admitted() && !fixture_presenter.refresh() && (fixture_presenter.shutter in M.client.screen)))
			return FALSE
	G.transform = matrix(1,0,0,0,1,0)
	if(!fixture_check("plane_refresh_identity", fixture_presenter.planes_admitted() && fixture_presenter.refresh()))
		return FALSE
	G.transform = original_plane
	return fixture_check("plane_restore", fixture_presenter.planes_admitted() && fixture_presenter.refresh())

/proc/fixture_checkpoint(phase, mob/living/human/M)
	if(fixture_failed || !M || !M.client)
		return null
	var/active = fixture_presenter && !fixture_presenter.retired && M.client.root_tree_presenter == fixture_presenter
	var/rendered = 0
	var/closed = FALSE
	if(phase > 1)
		if(!active)
			return null
		var/accepted = fixture_presenter.refresh()
		closed = (fixture_presenter.shutter in M.client.screen)
		for(var/image/I in fixture_presenter.owned_images)
			if(I.icon)
				rendered++
		var/expected = phase == 9 ? 0 : (phase < 5 ? 3 : 2)
		if(fixture_renderer_control == "visibility" && phase != 9)
			expected++
		if(rendered != expected || (phase == 9 ? (accepted || !closed) : (!accepted || closed)))
			return null
	return list("schema"=2,"run"=fixture_run,"manifest"=fixture_manifest,"head"=fixture_head,"renderer_control"=fixture_renderer_control,"phase"=phase,"status"=(phase == 9 ? "denied" : "ready"),"renderer_active"=!!active,"rendered"=rendered,"shutter"=closed,"identity_controls"=fixture_identity_controls.Copy())
