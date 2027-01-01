// Full-source probe for falls (docs/death-falls.md): the blow is noted where damage lands, blasts throw people away from
// their source, the fall follows it, the slope and walls count, the pose ends up on the body as still overlays with no
// moving limbs left, it is saved as text, and it ends when somebody gets up or is laid in a bed.
// With falls.flag present it also writes what bodies look like for a picture (views.json).
/world
	hub = ""
	hub_password = ""
	visibility = 0
	maxx = 60
	maxy = 60
	maxz = 1
	fps = 20
	turf = /turf/floor/grass
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/falls_probe/New()
	map = src

// Somebody is always near enough to see them.
/mob/living/human/falls_probe
	var/seen = TRUE

/mob/living/human/falls_probe/body_motion_watched()
	return seen

/mob/living/human/falls_probe/limbs_seen()
	return seen

/mob/living/human/falls_probe/Life()
	return

var/falls_failures = 0
var/falls_runtime_error = FALSE
var/list/falls_measured = list()

/proc/falls_check(condition, label)
	if (!condition)
		falls_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	falls_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]\n[e.desc]"

/world/New()
	OpenPort("none")
	spawn(1)
		try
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
			map = new /obj/map_metadata/falls_probe
			map.ordinal_age = 0
			scheduler().start() // addtimer()
			falls_blows()
			falls_falls()
			falls_saved()
			falls_ends()
			falls_many()
			if (fexists("falls.flag"))
				falls_views()
		catch (var/exception/e)
			falls_check(FALSE, "exception [e] [e.file]:[e.line]")
		text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = falls_failures, "runtime_error" = falls_runtime_error, "measured" = falls_measured, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
		del(world)

/proc/falls_person(x, y, way = SOUTH)
	var/mob/living/human/falls_probe/H = new(locate(x, y, 1))
	H.set_dir(way)
	H.equip_to_slot_or_del(new /obj/item/clothing/under/medieval/blue(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/black(H), slot_shoes)
	H.update_icons()
	H.body_motion_drawn_turned = FALSE
	return H

/// Strikes H down dead with a blow.
/proc/falls_kill(mob/living/human/H, kind, way, force, zone)
	if (kind)
		H.note_blow(kind, way, force, zone)
	H.death()

/proc/falls_wait(mob/living/human/H, most = 90)
	for (var/i = 1 to most)
		if (H.fall_pictures)
			return i
		sleep(1)
	return 0

/proc/falls_blows()
	var/mob/living/human/H = falls_person(10, 10)
	var/mob/living/human/A = falls_person(9, 10, EAST)
	var/obj/item/weapon/material/sword/gladius/S = new(A)
	A.put_in_active_hand(S)
	H.apply_damage(10, BRUTE, "l_foot", 0, S, TRUE, TRUE)
	falls_check(H.death_blow && H.death_blow["kind"] == "cut" && H.death_blow["way"] == 90 && H.death_blow["part"] == "l_leg", "a sword's blow goes away from whoever strikes ([json_encode(H.death_blow)])")
	S.throw_source = locate(10, 14, 1)
	H.apply_damage(10, BRUTE, "chest", 0, S, TRUE, TRUE)
	falls_check(H.death_blow["kind"] == "cut" && H.death_blow["way"] == 90, "a weapon that was thrown before and is held now strikes as held ([json_encode(H.death_blow)])")
	S.throw_source = null
	for (var/list/shot in list(list(14, 10, 270), list(10, 6, 0), list(6, 6, 45)))
		var/obj/item/projectile/P = new(locate(shot[1], shot[2], 1))
		P.trajectory = new
		P.trajectory.setup(P.loc, H.loc)
		H.death_blow = null
		H.note_harm(40, "chest", P)
		falls_check(H.death_blow["kind"] == "shot" && abs(limb_fall_fold(H.death_blow["way"] - shot[3])) < 1, "a shot drives the way it flies ([json_encode(H.death_blow)] for [shot[3]])")
		qdel(P)
	H.death_blow = null
	H.apply_damage(10, BRUTE, "chest")
	falls_check(!H.death_blow, "damage without a thing that struck is no blow")
	H.note_blast(locate(10, 14, 1), 2)
	falls_check(H.death_blow["way"] == 180 && H.death_blow["force"] == 2, "a blast to the north throws south")
	H.note_blow("shot", 0, 0.5, "head")
	falls_check(H.death_blow["kind"] == "blast", "the harder of two blows in one moment counts")
	H.death_blow_at = world.time - 100
	falls_check(!H.fresh_blow(), "an old blow doesn't count")
	qdel(H)
	qdel(A)
	// What floors somebody is known before they go down.
	H = falls_person(10, 10)
	var/obj/item/projectile/bullet/shotgun/beanbag/bag = new(locate(6, 10, 1))
	bag.trajectory = new
	bag.trajectory.setup(bag.loc, H.loc)
	H.bullet_act(bag, "chest")
	falls_check(H.lying && H.fall?.kind == "shot" && H.fall.blow == 90, "a beanbag's own way decides the fall it causes ([H.fall?.kind], [H.fall?.blow])")
	qdel(H)
	H = falls_person(10, 10)
	var/obj/item/weapon/material/sword/gladius/flying = new(locate(10, 11, 1))
	flying.throwforce = 120
	flying.throwing = TRUE
	flying.throw_source = locate(10, 12, 1)
	H.hitby(flying, THROWFORCE_SPEED_DIVISOR)
	falls_check(H.lying && H.fall?.kind == "thrown" && H.fall.blow == 180, "so does a thrown thing's ([H.fall?.kind], [H.fall?.blow])")
	qdel(H)
	H = falls_person(10, 10)
	var/obj/structure/closet/locker = new(locate(10, 10, 1))
	H.forceMove(locker)
	note_blast_on(locker, locate(6, 10, 1), 1)
	falls_check(H.death_blow?["kind"] == "blast" && H.death_blow["way"] == 90, "whoever a blast throws out of a locker goes its way ([json_encode(H.death_blow)])")
	qdel(locker)
	qdel(H)
	// The real blast, all round its source.
	var/list/round = list()
	for (var/list/at in list(list(30, 33), list(33, 30), list(30, 27), list(27, 30), list(32, 32)))
		round += falls_person(at[1], at[2])
	var/datum/explosiondata/data = new
	data.epicenter = locate(30, 30, 1)
	data.devastation_range = 0
	data.heavy_impact_range = 0
	data.light_impact_range = 5
	data.flash_range = 0
	data.adminlog = FALSE
	data.z_transfer = 0
	data.sound = null
	data.objects_with_immunity = list()
	var/process/explosion/P = processes?.explosion || new /process/explosion
	P.explosion(data)
	var/list/went = list()
	for (var/mob/living/human/one in round)
		went += one.death_blow ? one.death_blow["way"] : "none"
	falls_check(json_encode(went) == json_encode(list(0, 90, 180, -90, 45)), "a blast throws everybody away from its source ([json_encode(went)])")
	for (var/mob/living/human/one in round)
		qdel(one)

/proc/falls_falls()
	var/list/angles = list()
	var/list/poses = list()
	var/wrong = null
	for (var/i = 1 to 24)
		var/mob/living/human/H = falls_person(5 + i * 2, 20, pick(NORTH, SOUTH, EAST, WEST))
		falls_kill(H, "shot", 90, 1.5, "chest")
		if (!H.fall_pose || !H.lying)
			wrong = "no fall"
			break
		angles["[H.fall_angle]"] = TRUE
		poses[H.fall_rest] = TRUE
		if (H.fall_x <= 0 || (H.fall_angle < 0 && H.fall_shown != SOUTH && H.fall_angle < -118))
			wrong = "shot to the east it lies at [H.fall_x], turned [H.fall_angle]"
		if (!H.dance_rig)
			wrong = "no moving limbs on the way down"
	falls_check(!wrong, "a shot from the west drives them east[wrong ? ": [wrong]" : ""]")
	falls_check(angles.len > 12 && poses.len == 24, "no two of 24 lie the same ([angles.len] angles, [poses.len] poses)")
	sleep(60)
	var/rigs = 0
	var/laid = 0
	for (var/mob/living/human/H in range(30, locate(30, 20, 1)))
		if (H.dance_rig || H.limb_rig || length(H.vis_contents))
			rigs++
		if (H.fall_pictures && H.overlays.len >= 9 && H.alpha == 255)
			laid++
	falls_check(!rigs && laid == 24, "all lie still in pieces, with no moving limbs left ([laid] drawn, [rigs] with limbs)")
	for (var/mob/living/human/H in range(30, locate(30, 20, 1)))
		qdel(H)
	// Hills: the ground drops to the east by 2 levels a tile.
	var/datum/terrain_heights/T = new
	T.maxx = world.maxx
	T.maxy = world.maxy
	var/row = ""
	for (var/x = 1 to world.maxx)
		row += terrain_height_char(clamp(80 - x * 2, 0, 31))
	var/list/rows = list()
	for (var/y = 1 to world.maxy)
		rows += row
	T.rows_by_z["1"] = rows
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = T
	var/down = 0
	for (var/i = 1 to 20)
		var/mob/living/human/H = falls_person(30, 20)
		falls_kill(H)
		if (H.fall_x > 0)
			down++
		qdel(H)
	falls_check(down == 20, "whoever gives out on a hill goes down it ([down] of 20)")
	// High flat ground at the very edge of the map.
	row = ""
	for (var/x = 1 to world.maxx)
		row += terrain_height_char(20)
	for (var/y = 1 to world.maxy)
		rows[y] = row
	var/edges = 0
	for (var/turf/edge in list(locate(1, 1, 1), locate(1, 20, 1), locate(world.maxx, world.maxy, 1)))
		var/mob/living/human/H = falls_person(edge.x, edge.y)
		var/datum/limb_fall/F = new
		H.fall_ground(F)
		if (F.grade || !isnull(F.downhill))
			edges++
		qdel(H)
	falls_check(!edges, "the edge of the map is no slope ([edges])")
	map.terrain_height_file = null
	map.terrain_heights_cache = null
	// A wall behind.
	var/turf/W = locate(30, 21, 1)
	W.ChangeTurf(/turf/wall, FALSE, FALSE)
	var/slumped = 0
	var/through = 0
	for (var/i = 1 to 20)
		var/mob/living/human/H = falls_person(30, 20)
		falls_kill(H, "shot", 0, 1.5, "chest")
		if (abs(H.fall_angle) < 20)
			slumped++
		if (H.fall_y > 3)
			through++
		qdel(H)
	falls_check(slumped > 5 && !through, "against a wall they slump and never go through it ([slumped] slumped, [through] through)")
	W = locate(30, 21, 1)
	W.ChangeTurf(/turf/floor/grass, FALSE, FALSE)

/proc/falls_same(list/A, list/B)
	for (var/k in A | B)
		if ((A[k] || 0) != (B[k] || 0))
			return FALSE
	return TRUE

/proc/falls_saved()
	var/mob/living/human/H = falls_person(10, 30)
	falls_kill(H, "blunt", 270, 2, "head")
	falls_wait(H)
	var/list/read = limb_fall_read(H.fall_rest)
	falls_check(read && read[1] == H.fall_shown && abs(read[2] - H.fall_angle) < 1 && falls_same(read[5], H.fall_pose), "the saved text gives the same pose")
	falls_check(!limb_fall_read("1;2;bad") && !limb_fall_read("1;99;0;0;0;") && !limb_fall_read(null), "bad text gives none")
	// A body out of a save: only the text is there.
	var/mob/living/human/B = falls_person(12, 30)
	B.stat = DEAD
	B.lying = TRUE
	B.body_motion_drawn_turned = null
	B.fall_rest = H.fall_rest
	B.update_icons()
	falls_check(falls_wait(B) && B.fall_angle == read[2] && falls_same(B.fall_pose, H.fall_pose), "a body out of a save is drawn as it lay ([B.fall_angle] for [read[2]])")
	// Its clothes are taken: drawn again.
	var/list/before = B.fall_pictures
	B.drop_from_inventory(B.w_uniform)
	B.update_icons()
	falls_check(B.fall_pictures == before, "the old look stays until the new one is there")
	for (var/i = 1 to 90)
		if (B.fall_pictures != before)
			break
		sleep(1)
	falls_check(B.fall_pictures && B.fall_pictures != before, "undressed it is drawn anew in the same pose")
	qdel(H)
	qdel(B)

/proc/falls_ends()
	var/mob/living/human/H = falls_person(20, 30)
	H.note_blow("blunt", 90, 1.5, "chest")
	H.Weaken(5)
	H.update_canmove()
	falls_check(H.lying && H.fall_pose, "whoever is knocked down falls in their own way too")
	falls_wait(H)
	H.weakened = 0
	H.update_canmove()
	falls_check(!H.lying && !H.fall_pose && !H.fall_rest && H.icon != 'icons/effects/dance_masks.dmi' && H.dir == SOUTH, "and gets up as before ([!!H.fall_pose], [H.fall_rest], [H.icon], [H.dir])")
	H.resting = TRUE
	H.update_canmove()
	falls_check(H.lying && !H.fall_pose, "lying down on purpose is no fall")
	H.resting = FALSE
	H.update_canmove()
	sleep(10)
	// Down, up and down again at once: the first fall's end must not cut the second short.
	H.note_blow("blunt", 90, 1.5, "chest")
	H.Weaken(5)
	H.update_canmove()
	sleep(8)
	H.weakened = 0
	H.update_canmove()
	H.Weaken(5)
	H.update_canmove()
	var/datum/limb_fall/second = H.fall
	var/fell_at = world.time
	while (H.fall == second && world.time < fell_at + 60)
		sleep(1)
	falls_check(second && H.fall != second && world.time - fell_at >= second.moving_time(), "a second fall is played to its end ([world.time - fell_at] of [second?.moving_time()])")
	falls_check(falls_wait(H), "and then drawn as it lies")
	// Awake again and lying on by choice, with nothing else drawing the body.
	H.weakened = 0
	H.resting = TRUE
	H.update_posture_transform()
	falls_check(!H.fall_pose && H.icon != 'icons/effects/dance_masks.dmi', "a pose that ends gives the body its own picture back ([H.icon])")
	H.resting = FALSE
	H.update_canmove()
	sleep(10)
	falls_kill(H, "cut", 90, 1, "groin")
	falls_wait(H)
	// Laid in a bed in the middle of a fall.
	var/mob/living/human/early = falls_person(23, 30)
	falls_kill(early, "cut", 90, 1, "groin")
	sleep(3)
	var/had = !!early.dance_rig
	var/obj/structure/bed/soon = new(early.loc)
	soon.buckle_mob(early)
	falls_check(had && !early.fall_pose && QDELETED(early.dance_rig) && early.alpha == 255, "laid in a bed while still falling, the moving limbs go at once ([had], [early.dance_rig], [early.alpha])")
	qdel(soon)
	qdel(early)
	// Everybody who saw it leaves before it is over.
	var/mob/living/human/falls_probe/lone = falls_person(26, 30)
	falls_kill(lone, "cut", 90, 1, "groin")
	sleep(3)
	had = !!lone.dance_rig
	lone.seen = FALSE
	sleep(25)
	falls_check(had && QDELETED(lone.dance_rig) && lone.fall_pose && lone.alpha == 255, "with nobody left to see it the moving limbs go too ([had], [lone.dance_rig], [!!lone.fall_pose], [lone.alpha])")
	qdel(lone)
	var/obj/structure/bed/bed = new(H.loc)
	bed.buckle_mob(H)
	falls_check(!H.fall_pose && H.icon != 'icons/effects/dance_masks.dmi' && abs(H.transform.a) < 0.01, "in a bed a body is laid out straight ([!!H.fall_pose], [H.buckled], [H.transform.a])")
	qdel(bed)
	qdel(H)
	// A turning ship or vehicle deck carries a fallen sailor round with it and keeps their true facing for standing up.
	var/mob/living/human/deckhand = falls_person(28, 30, EAST)
	deckhand.note_blow("shot", 90, 1.8, "chest")
	deckhand.Weaken(6)
	deckhand.update_canmove()
	falls_wait(deckhand)
	deckhand.fall_x = 6
	deckhand.fall_y = -4
	var/orig_angle = deckhand.fall_angle
	var/orig_shown = deckhand.fall_shown
	deckhand.carried_round(90)
	var/list/turned_read = limb_fall_read(deckhand.fall_rest)
	falls_check(deckhand.fall_x == 4 && deckhand.fall_y == 6 && deckhand.posture_side == NORTH && deckhand.dir == orig_shown && turned_read && turned_read[3] == 4 && turned_read[4] == 6, "a turning deck rotates a fallen body's offset and saved pose without corrupting posture_side ([deckhand.fall_x],[deckhand.fall_y], side=[deckhand.posture_side], dir=[deckhand.dir])")
	deckhand.carried_round(90)
	var/expected_half = round(limb_fall_fold(orig_angle - 180), 0.5)
	falls_check(deckhand.fall_angle == expected_half && deckhand.fall_x == -6 && deckhand.fall_y == 4 && deckhand.posture_side == WEST, "half a turn round rotates the fallen body 180 degrees across the deck ([deckhand.fall_angle] vs [expected_half], [deckhand.fall_x],[deckhand.fall_y])")
	deckhand.carried_round(180)
	falls_check(deckhand.fall_angle == orig_angle && deckhand.fall_x == 6 && deckhand.fall_y == -4 && deckhand.posture_side == EAST, "a full turn round restores the exact original angle and offset without drift ([deckhand.fall_angle], [deckhand.fall_x],[deckhand.fall_y])")
	deckhand.carried_round(90)
	deckhand.weakened = 0
	deckhand.update_canmove()
	falls_check(!deckhand.lying && deckhand.dir == NORTH, "standing up after a quarter turn faces the rotated deck direction ([deckhand.dir])")
	qdel(deckhand)
	config.death_falls = FALSE
	H = falls_person(20, 30)
	falls_kill(H, "shot", 90, 2, "chest")
	falls_check(!H.fall_pose && H.lying, "switched off, everybody falls as before")
	qdel(H)
	config.death_falls = TRUE

/proc/falls_pieces()
	. = 0
	for (var/obj/effect/limb_piece/P)
		if (!QDELETED(P))
			.++

/proc/falls_many()
	// The first round is the one old fall, to compare with.
	for (var/many in list(-50, 1, 50, 200))
		config.death_falls = many > 0
		many = abs(many)
		var/list/bodies = list()
		for (var/i = 1 to many)
			bodies += falls_person(2 + (i % 50), 35 + round(i / 50) * 3, pick(NORTH, SOUTH, EAST, WEST))
			CHECK_TICK
		sleep(5)
		var/spent = 0
		var/worst = 0
		for (var/mob/living/human/H in bodies)
			H.note_blow("shot", rand(0, 359), 1.5, pick("chest", "head", "l_leg", "groin"))
			var/was = world.tick_usage
			H.lying = TRUE
			H.stat = DEAD
			H.update_icons()
			var/took = (world.tick_usage - was) * world.tick_lag // a tick of 0.5 ds is 50 ms, so 1% is 0.5 ms
			spent += took
			worst = max(worst, took)
			if (world.tick_usage > 80)
				sleep(world.tick_lag)
		var/moving = falls_pieces()
		var/started = world.time
		var/busiest = 0
		while (falls_pieces() && world.time < started + 150)
			sleep(world.tick_lag)
			busiest = max(busiest, world.cpu)
		var/settled = world.time - started
		var/idle = 0
		sleep(20)
		for (var/i = 1 to 20)
			sleep(world.tick_lag)
			idle = max(idle, world.cpu)
		var/pictures = 0
		for (var/mob/living/human/H in bodies)
			pictures += H.overlays.len
		falls_measured += list(list("bodies" = many, "own_falls" = config.death_falls, "ms_each" = round(spent / many, 0.01), "worst_ms" = round(worst, 0.01), "moving_pieces" = moving, "pieces_left" = falls_pieces(), "settled_after_ds" = settled, "busiest_cpu" = busiest, "cpu_after" = idle, "overlays_each" = pictures / many))
		falls_check(!falls_pieces(), "[many] bodies leave no moving pieces")
		for (var/mob/living/human/H in bodies)
			qdel(H)

/// Somebody dressed for a picture.
/proc/falls_dressed(x, y, way)
	var/mob/living/human/H = new /mob/living/human/falls_probe(locate(x, y, 1))
	H.set_dir(way)
	var/static/list/uniforms = list(/obj/item/clothing/under/medieval/blue, /obj/item/clothing/under/medieval/red, /obj/item/clothing/under/medieval/green, /obj/item/clothing/under/medieval/yellow)
	var/uniform = pick(uniforms)
	H.equip_to_slot_or_del(new uniform(H), slot_w_uniform)
	H.equip_to_slot_or_del(new /obj/item/clothing/shoes/black(H), slot_shoes)
	H.h_style = pick("Short Hair", "Bald", "Ponytail 1")
	H.update_hair()
	H.regenerate_icons()
	H.body_motion_drawn_turned = FALSE
	return H

/proc/falls_dump(name, x, y, radius)
	sleep(120)
	text2file(json_encode(agent_view_dump(locate(x, y, 1), radius, null, TRUE)), "view_[name].json")

/// Writes three scenes: rows of deaths by one cause each, a blast, and a hill that goes down to the east.
/proc/falls_views()
	for (var/file in list("shots", "blast", "hill"))
		fdel("view_[file].json")
	var/area/A = get_area(locate(1, 1, 1))
	A.dynamic_lighting = FALSE
	var/list/rows = list(
		list("shot", 270, 1.5, "chest", EAST), list("shot", 90, 1.4, "head", EAST), list("blunt", 180, 1.8, "l_leg", EAST),
		list("cut", 90, 1, "groin", WEST), list("shot", 90, 1.5, "r_arm", SOUTH), list(null, null, 0, null, SOUTH))
	var/list/people = list()
	for (var/r = 1 to rows.len)
		var/list/row = rows[r]
		for (var/c = 0 to 5)
			var/mob/living/human/H = falls_dressed(10 + c * 2, 22 - r * 2, row[5])
			people += H
			falls_kill(H, row[1], row[2], row[3], row[4])
	falls_dump("shots", 15, 15, 6)
	for (var/mob/living/human/H in people)
		qdel(H)
	people = list()
	for (var/list/at in list(list(0, 2), list(2, 2), list(2, 0), list(3, -1), list(2, -2), list(0, -3), list(-2, -2), list(-3, 0), list(-2, 1), list(-1, 3)))
		var/mob/living/human/H = falls_dressed(40 + at[1], 15 + at[2], pick(NORTH, SOUTH, EAST, WEST))
		people += H
		H.note_blast(locate(40, 15, 1), get_dist(H, locate(40, 15, 1)) > 2 ? 2 : 1)
		H.death()
	new /obj/effect/decal/cleanable/ash(locate(40, 15, 1))
	falls_dump("blast", 40, 15, 5)
	for (var/mob/living/human/H in people)
		qdel(H)
	people = list()
	var/datum/terrain_heights/T = new
	T.maxx = world.maxx
	T.maxy = world.maxy
	var/line = ""
	for (var/x = 1 to world.maxx)
		line += terrain_height_char(clamp(105 - x * 2, 0, 31))
	var/list/lines = list()
	for (var/y = 1 to world.maxy)
		lines += line
	T.rows_by_z["1"] = lines
	map.terrain_height_file = "probe"
	map.terrain_heights_cache = T
	for (var/n = 0 to 11)
		var/mob/living/human/H = falls_dressed(41 + (n % 4) * 2, 13 + round(n / 4) * 2, pick(EAST, WEST, SOUTH))
		people += H
		falls_kill(H, "shot", rand(0, 359), 1, "chest")
	falls_dump("hill", 44, 15, 4)
	map.terrain_height_file = null
	map.terrain_heights_cache = null
