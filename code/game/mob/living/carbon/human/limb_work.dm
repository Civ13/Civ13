// Timed work with moving limbs (rig: dancing.dm). Every timed action in the game
// waits in do_after() or do_mob(), and both start and stop this. What the limbs
// do is chosen from what the worker just said they are doing ("starts digging"),
// then from the tool in their hand, then from what they work on, so a new timed
// action gets a fitting motion with nothing added to it.

/// Waits shorter than this many tenths of a second play no work motion.
#define WORK_SHORTEST 8

/// Word in the message = kind of work, the most particular words first.
var/global/list/limb_work_words = null

/mob/living/human
	/// What this person last did or was told they do, and when: read by the timed action that follows.
	var/tmp/limb_work_text = null
	var/tmp/limb_work_text_time = -1
	/// The kind of work the code that waits next asked for by name, and when.
	var/tmp/limb_work_named = null
	var/tmp/limb_work_named_time = -1

/// Returns the words that tell a kind of work.
/proc/limb_work_word_list()
	if (!limb_work_words)
		limb_work_words = list(
			"chest compression" = "press", "cpr" = "press", "resuscitat" = "press",
			"lockpick" = "tinker", "pick the lock" = "tinker", "picking the lock" = "tinker",
			"chop" = "chop", "felling" = "chop", "hew" = "chop",
			"bail" = "scoop", "shovel" = "dig", "digging" = "dig", " dig " = "dig", "dig up" = "dig", "burying" = "dig", "bury" = "dig", "excavat" = "dig", "trench" = "dig",
			"mining" = "mine", "pickaxe" = "mine", "quarry" = "mine", "smash" = "mine", "demolish" = "mine", "crush" = "mine",
			"sawing" = "saw", " saw" = "saw", "filing" = "saw", "planing" = "saw", "scraping" = "saw", "sanding" = "saw", "lapping" = "saw",
			"nail" = "hammer", "hammer" = "hammer", "rivet" = "hammer", "smith" = "hammer", "forging" = "hammer", "driving" = "hammer", "pegging" = "hammer", "breaking" = "hammer", "knocking" = "hammer", "chisel" = "chisel", "knapping" = "chisel", "carv" = "chisel", "chipping" = "chisel", "engrav" = "chisel", "sculpt" = "chisel",
			"weld" = "weld", "solder" = "weld", "cutting torch" = "weld", "braz" = "weld",
			"bolt" = "wrench", "wrench" = "wrench", "tighten" = "wrench", "loosen" = "wrench", "unscrew" = "wrench", "jack" = "wrench",
			"prying" = "pry", "pry" = "pry", "prising" = "pry", "prise" = "pry", "forcing" = "pry", "lever" = "pry",
			"crank" = "crank", "winding" = "crank", "winch" = "crank", "turning the" = "crank", "grind" = "grind", "milling" = "grind", "churn" = "churn", "pump" = "churn", "bellows" = "churn", "pestle" = "grind", "knead" = "grind",
			"running up" = "haul", "works the levers" = "crank", "flashing" = "tinker", "hauls" = "haul", "haul" = "haul", "hoist" = "haul", "pulling" = "haul", "pull " = "haul", "drag" = "haul", "lowering" = "haul", "reel" = "haul", "rigging" = "haul", "break free" = "struggle", "resist" = "struggle", "struggl" = "struggle", "squirm" = "struggle",
			"climb" = "climb", "scal" = "climb", "clamber" = "climb",
			"scrub" = "scrub", "washing" = "scrub", "wash" = "scrub", "clean" = "scrub", "wipe" = "scrub", "wiping" = "scrub", "polish" = "scrub", "paint" = "scrub", "coating" = "scrub", "mopping" = "sweep", "sweep" = "sweep", "raking" = "sweep", "rake" = "sweep", "hoeing" = "till", "tilling" = "till", "plough" = "till",
			"reap" = "reap", "harvest" = "gather", "scyth" = "reap", "mow" = "reap",
			"stitch" = "sew", "sewing" = "sew", "suture" = "sew", "mending" = "sew", "darn" = "sew", "weav" = "sew", "knit" = "sew", "spin" = "sew",
			"bandag" = "treat", "splint" = "treat", "tourniquet" = "treat", "ointment" = "treat", "treat" = "treat", "wound" = "treat", "surg" = "treat", "incision" = "treat", "inject" = "treat",
			"butcher" = "butcher", "skinning" = "butcher", "gutting" = "butcher", "shear" = "butcher", "milk" = "milk",
			"reload" = "load", "loading" = "load", "ramming" = "churn", "cleaning the gun" = "load",
			"drink" = "drink", "eating" = "eat", "eat " = "eat", "feed" = "feed", "swallow" = "eat",
			"stir" = "stir", "mixing" = "stir", "cook" = "stir", "brew" = "stir", "pouring" = "pour", "pour " = "pour", "filling" = "pour", "refill" = "pour", "empt" = "pour", "watering" = "pour", "tipping" = "pour",
			"reading" = "read", "read " = "read", "study" = "read", "writing" = "write", "write" = "write", "copying" = "write", "drawing" = "write", "sketch" = "write", "sign" = "write", "survey" = "read",
			"kindl" = "kindle", "lighting" = "kindle", "ignite" = "kindle", "strik" = "kindle",
			"plant" = "gather", "sow" = "gather", "pick up" = "gather", "forag" = "gather", "gather" = "gather", "collect" = "gather", "picking" = "gather", "search" = "search", "rummag" = "search", "loot" = "search", "frisk" = "search",
			"fishing" = "fish", "cast " = "fish", "pray" = "pray", "ritual" = "pray", "worship" = "pray", "meditat" = "pray",
			"lift" = "lift", "carry" = "lift", "stack" = "lift", "piling" = "lift", "placing" = "lift", "push" = "push", "shov" = "push",
			"strip" = "dress", "undress" = "dress", "putting on" = "dress", "taking off" = "dress", "strap" = "dress", "wearing" = "dress",
			"laying" = "low", "lay " = "low", "set up" = "low", "deploy" = "low", "disarm" = "low", "dismantl" = "wrench", "deconstruct" = "wrench", "disassembl" = "wrench", "repair" = "hammer", "building" = "hammer", "build" = "hammer", "construct" = "hammer", "assembl" = "tinker", "cutting" = "saw", "cut " = "saw")
	return limb_work_words

/// Notes what this person says they are doing, for the timed action that may follow at once.
/mob/living/human/proc/limb_work_said(message, told = FALSE)
	// What others see comes before what only the worker reads.
	if (told && limb_work_text_time == world.time)
		return
	limb_work_text = message
	limb_work_text_time = world.time

/// Names the kind of work the timed action that starts next looks like, for work no words or tool can tell.
/mob/living/human/proc/limb_work_as(kind)
	limb_work_named = kind
	limb_work_named_time = world.time

/// Returns the kind of work a timed action looks like.
/mob/living/human/proc/limb_work_kind(atom/target, obj/item/tool)
	if (limb_work_named && limb_work_named_time == world.time)
		. = limb_work_named
		limb_work_named = null
		return
	if (limb_work_text && limb_work_text_time == world.time)
		var/said = replacetext(replacetext(lowertext(limb_work_text), lowertext(name), ""), lowertext(real_name), "")
		var/list/words = limb_work_word_list()
		var/best = 0
		for (var/word in words)
			// The word that comes first in the message is the deed; later ones name what it is done to.
			var/at = findtext(said, word)
			if (at && (!best || at < best))
				best = at
				. = words[word]
		if (.)
			return
	. = limb_work_by_tool(tool)
	if (.)
		return
	if (ismob(target) && target != src)
		var/mob/living/patient = target
		return istype(patient) && patient.lying ? "treat" : "dress"
	if (istype(target, /obj/structure/anvil))
		return "hammer"
	if (istype(target, /obj/structure/cannon))
		// A shell into the breech, a bomb down the tube, or the piece turned by hand.
		return tool ? (istype(target, /obj/structure/cannon/mortar) ? "drop shell" : "shell") : "crank"
	if (istype(target, /obj/structure/catapult))
		return tool ? "lift" : "haul"
	if (istype(target, /obj/structure/multiz) || istype(target, /obj/structure/wild/tree))
		return "climb"
	if (istype(target, /obj/structure/closet) || istype(target, /obj/item/weapon/storage))
		return "search"
	if (istype(target, /obj/structure/sink))
		return "scrub"
	if (istype(target, /obj/structure/wild) || isturf(target))
		return "gather"
	if (istype(target, /obj/structure/vehicle) || istype(target, /obj/structure/vehicleparts) || istype(target, /obj/structure/engine) || istype(target, /obj/structure/trains))
		return "wrench"
	return "tinker"

/// Returns the kind of work a held tool is for, or null.
/proc/limb_work_by_tool(obj/item/tool)
	if (!tool)
		return null
	if (is_tool(tool, TOOL_PICKAXE))
		return "mine"
	if (is_tool(tool, TOOL_SHOVEL) || istype(tool, /obj/item/weapon/material/trowel))
		return "dig"
	if (is_tool(tool, TOOL_HATCHET) || istype(tool, /obj/item/weapon/material/boarding_axe) || istype(tool, /obj/item/weapon/material/machete))
		return "chop"
	if (istype(tool, /obj/item/weapon/material/scythe))
		return "reap"
	if (istype(tool, /obj/item/weapon/plough) || istype(tool, /obj/item/weapon/material/pitchfork))
		return "till"
	if (is_tool(tool, TOOL_HAMMER))
		return "hammer"
	if (is_tool(tool, TOOL_CHISEL))
		return "chisel"
	if (istype(tool, /obj/item/weapon/saw))
		return "saw"
	if (is_tool(tool, TOOL_WRENCH) || is_tool(tool, TOOL_SCREWDRIVER) || is_tool(tool, TOOL_WIRECUTTER))
		return "wrench"
	if (is_tool(tool, TOOL_CROWBAR))
		return "pry"
	if (is_tool(tool, TOOL_WELDER))
		return "weld"
	if (istype(tool, /obj/item/weapon/surgery) || istype(tool, /obj/item/stack/medical))
		return "treat"
	if (istype(tool, /obj/item/weapon/lockpick) || istype(tool, /obj/item/weapon/key))
		return "tinker"
	if (istype(tool, /obj/item/weapon/mop))
		return "sweep"
	if (istype(tool, /obj/item/weapon/fishing))
		return "fish"
	if (istype(tool, /obj/item/weapon/book))
		return "read"
	if (istype(tool, /obj/item/weapon/pen) || istype(tool, /obj/item/weapon/paper))
		return "write"
	if (istype(tool, /obj/item/weapon/gun) || istype(tool, /obj/item/ammo_magazine))
		return "load"
	if (istype(tool, /obj/item/weapon/reagent_containers/food/drinks))
		return "drink"
	if (istype(tool, /obj/item/weapon/reagent_containers/food))
		return "eat"
	if (istype(tool, /obj/item/weapon/reagent_containers))
		return "pour"
	if (istype(tool, /obj/item/weapon/material/kitchen))
		return "butcher"
	return null

/// Starts the work motion of a timed action. Returns its run number for limb_work_stop(), or 0 when none plays.
/mob/living/human/limb_work_start(atom/target, delay)
	if (delay < WORK_SHORTEST || lying || prone || riding || pulledby || !body_motion_watched() || !limbs_can())
		return 0
	if (dance_rig && (dance_rig.mode == LIMBS_DANCE || (dance_rig.mode == LIMBS_ONCE && !dance_rig.acting && !dance_rig.holding)))
		return 0
	var/obj/item/tool = get_active_hand()
	if (!istype(tool))
		tool = null
	// Taking aim at someone is a timed action too, and the gun is up already.
	if (tool && limb_stance == "aim" && limb_stance_item == tool && ismob(target))
		return 0
	var/kind = limb_work_kind(target, tool)
	if (limb_floor_work(kind) && (dir & (NORTH | SOUTH)))
		set_dir(pick(EAST, WEST))
	var/obj/effect/dance_rig/R = limb_rig()
	return R.work(kind, target, tool && tool == l_hand)

/// Ends the work motion with this run number, if it is still the one going on.
/mob/living/human/limb_work_stop(number)
	if (number && dance_rig && dance_rig.run == number && dance_rig.mode == LIMBS_WORK)
		dance_rig.work_ended()

/// Rests a moment after the work ends, unless more of it begins at once: one stroke then goes on into the next.
/obj/effect/dance_rig/proc/work_ended()
	set waitfor = FALSE
	var/me = ++run
	work_over = TRUE
	sleep(world.tick_lag)
	if (run != me || mode != LIMBS_WORK)
		return
	if (owner && seat_pose && owner.limb_sits())
		mode = LIMBS_SEAT
		arms_free()
	else
		rest(2)

/// Works away until something else moves the limbs. Returns the run number.
/obj/effect/dance_rig/proc/work(kind, atom/target, left_handed)
	leave_group()
	. = ++run
	if (mode == LIMBS_SEAT && !acting && !holding)
		keep_seat()
	mode = LIMBS_WORK
	work_over = FALSE
	grip = 1
	dance = kind
	face_all(dance_facing(owner.dir))
	work_on(., kind, target, left_handed)

/obj/effect/dance_rig/proc/work_on(me, kind, atom/target, left_handed)
	set waitfor = FALSE
	var/seated = owner.buckled
	while (run == me)
		var/list/strokes = limb_work_strokes(kind, facing)
		for (var/i = 1 to strokes.len)
			var/list/stroke = strokes[i]
			if (!owner || !owner.limbs_can())
				qdel(src)
				return
			// Somebody turned them: the strokes are drawn for one way only.
			if (dance_facing(owner.dir) != facing)
				face_all(dance_facing(owner.dir))
				break
			for (var/obj/effect/dance_rig/R in rigs())
				var/list/seen = R == src ? strokes : limb_work_strokes(kind, R.facing)
				seen = seen[i]
				var/list/P = seen[3]
				if (left_handed)
					P = limb_other_hand(P)
				if (seated)
					P = P.Copy()
					for (var/k in list("r_leg", "r_knee", "l_leg", "l_knee", "hop"))
						P[k] = 0
				R.strike(P, stroke[1], stroke[2], seated && seat_pose ? "upper" : null)
			sleep(stroke[1])
			if (run != me)
				return
			if (stroke.len > 3)
				work_hit(target, stroke[4])

/// Returns a pose with the arms' parts swapped, for a tool in the left hand.
/proc/limb_other_hand(list/P)
	. = P.Copy()
	for (var/k in list("arm", "elbow", "ashort", "aim", "angle"))
		.["r_[k]"] = P["l_[k]"]
		.["l_[k]"] = P["r_[k]"]

/// Shows a stroke landing: the thing worked on gives a little, and bits fly off it.
/obj/effect/dance_rig/proc/work_hit(atom/target, paint)
	if (!paint)
		return
	var/turf/there = target ? get_turf(target) : null
	var/dx = there ? (there.x - owner.x) * 20 - owner.step_x * 0.5 : 0
	var/dy = there ? (there.y - owner.y) * 20 - owner.step_y * 0.5 : 0
	if (!dx && !dy)
		dx = facing == EAST ? 14 : (facing == WEST ? -14 : 0)
		dy = facing == NORTH ? 10 : -8
	for (var/obj/effect/dance_rig/R in rigs())
		var/list/at = free_view_screen_offset(dx, dy, R.by)
		for (var/i = 1 to 3)
			R.dance_speck(paint, at[1] + rand(-3, 3), at[2] - 4, rand(-9, 9), rand(4, 11), 4)
	var/obj/thing = target
	if (istype(thing, /obj/structure) && !istype(thing, /obj/structure/vehicle) && !istype(thing, /obj/structure/vehicleparts))
		var/push = dx > 0 ? 1 : (dx < 0 ? -1 : 0)
		// Relative, so that it ends where it stood however many strike it at once.
		animate(thing, pixel_w = push, time = 0.5, flags = ANIMATION_RELATIVE | ANIMATION_PARALLEL)
		animate(pixel_w = -push, time = 1.5, flags = ANIMATION_RELATIVE)

/// Returns one round of a kind of work as a list of list(time, easing, pose, colour of the bits that fly when it lands).
/proc/limb_work_strokes(kind, facing)
	. = limb_work_motions(kind, facing)
	var/side = facing & (EAST | WEST)
	var/list/angles = limb_tool_angles(kind, facing)
	for (var/i = 1 to length(.))
		var/list/stroke = .[i]
		if (angles)
			// What is held up over the shoulder points down the back, which from behind is up the screen.
			limb_point(stroke[3], facing == NORTH && kind != "sweep" ? min(angles[i], 180 - angles[i]) : angles[i])
		if (!side)
			limb_knees_ahead(stroke[3])

/// Returns where a tool points in each stroke of a kind of work, as limb_point() counts it, or null for work that turns nothing about in the hand.
/proc/limb_tool_angles(kind, facing)
	var/side = facing & (EAST | WEST)
	switch (kind)
		if ("chop")
			return side ? list(150, 158, 12, 24) : list(125, 130, 0, 20)
		if ("mine")
			return side ? list(168, 174, -24, 6) : list(165, 172, 0, 24)
		if ("dig")
			return side ? list(-48, -22, 58, -28) : list(0, 20, 66, 20)
		if ("hammer")
			return side ? list(125, 0, 45) : list(120, 5, 55)
		if ("saw")
			return side ? list(-12, -12) : list(5, 5)
		if ("wrench")
			return side ? list(62, -36, 12) : list(70, -10, 35)
		if ("pry")
			return side ? list(-24, 48, 10) : list(0, 50, 25)
		if ("weld")
			return side ? list(-20, -28) : list(0, 6)
		if ("sweep")
			return side ? list(-50, -98) : (facing == NORTH ? list(155, 200) : list(24, -24))
		if ("till")
			return side ? list(125, -36, -58) : list(150, 0, 18)
		if ("reap")
			return side ? list(-95, -22, -60) : list(78, -38, 20)
		if ("butcher")
			return side ? list(-34, -20) : list(0, 15)
		if ("fish")
			return side ? list(32, 46) : list(135, 150)

/// Returns the motions limb_work_strokes() finishes.
/proc/limb_work_motions(kind, facing)
	var/side = facing & (EAST | WEST)
	var/f = facing == WEST ? -1 : 1
	// Down on one knee, or crouched when seen from the front or back.
	var/list/kneel = side ? list("r_leg" = 78, "r_knee" = -82, "l_leg" = -4, "l_knee" = -84) : list("r_leg" = 54, "r_knee" = -96, "l_leg" = 54, "l_knee" = -96)
	var/list/brace = side ? list("r_leg" = 22, "r_knee" = -14, "l_leg" = -20, "l_knee" = -8) : list("r_leg" = 14, "r_knee" = -14, "l_leg" = 14, "l_knee" = -14)
	switch (kind)
		if ("chop")
			// Round from the shoulder and in, both hands on the haft.
			if (side)
				return list(
					list(4, "ease", dance_pose(ra = 150, re = 34, la = 138, le = 40, lean = -9 * f) + brace),
					list(1, "line", dance_pose(ra = 154, re = 34, la = 142, le = 40, lean = -10 * f) + brace),
					list(1.6, "in", dance_pose(ra = 74, re = 8, la = 68, le = 14, lean = 13 * f) + brace, "#a87a48"),
					list(2.4, "out", dance_pose(ra = 66, re = 14, la = 60, le = 18, lean = 9 * f) + brace))
			return list(
				list(4, "ease", dance_pose(ra = 128, re = 34, la = 34, le = -140, lean = 9, hip = -1.5) + brace),
				list(1, "line", dance_pose(ra = 131, re = 34, la = 36, le = -142, lean = 10, hip = -1.5) + brace),
				list(1.6, "in", dance_pose(ra = 34, re = -92, la = 44, le = -66, lean = -9, hip = 1.5, nod = 1) + brace, "#a87a48"),
				list(2.4, "out", dance_pose(ra = 40, re = -80, la = 40, le = -66, lean = -4, hip = 1) + brace))
		if ("mine")
			// Straight up overhead, then down with the whole back.
			if (side)
				return list(
					list(4, "ease", dance_pose(ra = 172, re = 24, la = 164, le = 26, lean = -10 * f, head = -4 * f) + brace),
					list(1, "line", dance_pose(ra = 176, re = 26, la = 168, le = 28, lean = -11 * f, head = -4 * f) + brace),
					list(1.6, "in", dance_pose(ra = 52, re = 6, la = 46, le = 10, lean = 24 * f, head = 4 * f) + brace, "#a8a49c"),
					list(2.4, "out", dance_pose(ra = 60, re = 16, la = 54, le = 18, lean = 14 * f) + brace))
			return list(
				list(4, "ease", dance_pose(ra = 156, re = 24, la = 156, le = 24, nod = -1) + brace),
				list(1, "line", dance_pose(ra = 160, re = 22, la = 160, le = 22, nod = -1) + brace),
				list(1.6, "in", dance_pose(ra = 24, re = -58, la = 24, le = -58, nod = 3, squash = 0.05) + brace, "#a8a49c"),
				list(2.4, "out", dance_pose(ra = 34, re = -84, la = 34, le = -84, nod = 1) + brace))
		if ("dig")
			// Push the blade in, lever it, throw the earth over the shoulder.
			if (side)
				return list(
					list(2.5, "in", dance_pose(ra = 34, re = 6, la = 54, le = 6, lean = 22 * f) + brace, "#6b4c30"),
					list(2, "ease", dance_pose(ra = 24, re = 30, la = 50, le = 20, lean = 26 * f) + brace),
					list(3, "out", dance_pose(ra = 74, re = 40, la = 96, le = 30, lean = -10 * f) + brace),
					list(2.5, "ease", dance_pose(ra = 50, re = 10, la = 66, le = 10, lean = 6 * f) + brace))
			return list(
				list(2.5, "in", dance_pose(ra = 26, re = -52, la = 20, le = -40, nod = 3, squash = 0.05) + brace, "#6b4c30"),
				list(2, "ease", dance_pose(ra = 34, re = -86, la = 26, le = -50, nod = 3, lean = -4) + brace),
				list(3, "out", dance_pose(ra = 40, re = -118, la = 84, le = 24, lean = 9, hip = -2) + brace),
				list(2.5, "ease", dance_pose(ra = 34, re = -80, la = 40, le = -40, lean = 2) + brace))
		if ("hammer")
			if (side)
				return list(
					list(3, "ease", dance_pose(ra = 112, re = 62, la = 52, le = 18, lean = -3 * f) + brace),
					list(1.2, "in", dance_pose(ra = 52, re = 10, la = 50, le = 14, lean = 9 * f) + brace, "#ffcf70"),
					list(1.8, "out", dance_pose(ra = 60, re = 30, la = 50, le = 14, lean = 6 * f) + brace))
			return list(
				list(3, "ease", dance_pose(ra = 98, re = 74, la = 30, le = -74, lean = 3) + brace),
				list(1.2, "in", dance_pose(ra = 34, re = -80, la = 30, le = -74, lean = -4, nod = 1.5) + brace, "#ffcf70"),
				list(1.8, "out", dance_pose(ra = 48, re = -50, la = 30, le = -74, nod = 1) + brace))
		if ("chisel")
			return list(
				list(1.6, "ease", (side ? dance_pose(ra = 78, re = 56, la = 58, le = 14, lean = 8 * f) : dance_pose(ra = 74, re = 40, la = 32, le = -88, nod = 2)) + brace),
				list(0.9, "in", (side ? dance_pose(ra = 62, re = 26, la = 58, le = 14, lean = 10 * f) : dance_pose(ra = 40, re = -84, la = 32, le = -88, nod = 2)) + brace, "#c8c4bc"))
		if ("saw")
			if (side)
				return list(
					list(2.5, "ease", dance_pose(ra = 82, re = 2, la = 58, le = 10, lean = 18 * f) + brace),
					list(2.5, "ease", dance_pose(ra = -18, re = 92, la = 58, le = 10, lean = 10 * f) + brace, "#d8b888"))
			return list(
				list(2.5, "ease", dance_pose(ra = 30, re = -40, la = 34, le = -80, lean = -5, nod = 2) + brace),
				list(2.5, "ease", dance_pose(ra = 62, re = -84, la = 34, le = -80, lean = 4, nod = 1) + brace, "#d8b888"))
		if ("wrench")
			if (side)
				return list(
					list(3, "ease", dance_pose(ra = 96, re = 20, la = 62, le = 14, lean = 6 * f) + brace),
					list(3, "in", dance_pose(ra = 40, re = 26, la = 62, le = 14, lean = 15 * f) + brace),
					list(2, "out", dance_pose(ra = 66, re = 40, la = 62, le = 14, lean = 8 * f) + brace))
			return list(
				list(3, "ease", dance_pose(ra = 78, re = -20, la = 34, le = -84, lean = 5) + brace),
				list(3, "in", dance_pose(ra = 34, re = -56, la = 34, le = -84, lean = -5, nod = 1) + brace),
				list(2, "out", dance_pose(ra = 54, re = -60, la = 34, le = -84) + brace))
		if ("pry")
			return list(
				list(4, "ease", (side ? dance_pose(ra = 74, re = 4, la = 66, le = 6, lean = 16 * f) : dance_pose(ra = 26, re = -56, la = 26, le = -56, nod = 2)) + brace),
				list(5, "in", (side ? dance_pose(ra = 60, re = 40, la = 52, le = 44, lean = -14 * f) : dance_pose(ra = 40, re = -98, la = 40, le = -98, lean = 5, hip = -2)) + brace),
				list(1.5, "out", (side ? dance_pose(ra = 66, re = 30, la = 58, le = 32, lean = -4 * f) : dance_pose(ra = 34, re = -80, la = 34, le = -80)) + brace))
		if ("weld")
			return list(
				list(3, "ease", (side ? dance_pose(ra = 62, re = 20, la = 74, le = 50, lean = 12 * f, head = 8 * f) : dance_pose(ra = 34, re = -76, la = 64, le = 74, nod = 2, head = 5)) + kneel, "#9fe0ff"),
				list(3, "ease", (side ? dance_pose(ra = 56, re = 26, la = 74, le = 50, lean = 12 * f, head = 8 * f) : dance_pose(ra = 28, re = -84, la = 64, le = 74, nod = 2, head = 5)) + kneel, "#ffd27a"))
		if ("crank")
			. = list()
			for (var/i = 0 to 7)
				var/s = sin(i * 45)
				var/c = cos(i * 45)
				. += list(list(1.2, "line", (side ? dance_pose(ra = 62 + 24 * s, re = 30 - 30 * c, la = 62 + 24 * s, le = 34 - 30 * c, lean = (8 + 6 * c) * f) : dance_pose(ra = 40 + 16 * s, re = -80 + 22 * c, la = 40 - 16 * s, le = -80 - 22 * c, lean = 4 * s, nod = 1 + c)) + brace))
			return
		if ("grind", "stir")
			. = list()
			for (var/i = 0 to 7)
				var/s = sin(i * 45)
				var/c = cos(i * 45)
				. += list(list(1.4, "line", side ? dance_pose(ra = 50 + 10 * s, re = 26 + 14 * c, la = kind == "grind" ? 50 + 10 * s : 20, le = 26, lean = (kind == "grind" ? 12 + 4 * c : 5) * f) + brace : dance_pose(ra = 30 + 9 * s, re = -72 + 14 * c, la = 30 - (kind == "grind" ? 9 * s : 0), le = -76, nod = kind == "grind" ? 2 : 1, lean = 2 * s) + brace))
			return
		if ("churn")
			return list(
				list(3, "ease", (side ? dance_pose(ra = 92, re = 40, la = 86, le = 44, lean = -2 * f) : dance_pose(ra = 60, re = -128, la = 60, le = -128)) + brace),
				list(2.5, "in", (side ? dance_pose(ra = 42, re = 30, la = 38, le = 34, lean = 12 * f) : dance_pose(ra = 26, re = -60, la = 26, le = -60, nod = 2, squash = 0.04)) + brace))
		if ("haul")
			// Hand over hand, weight thrown back.
			var/list/A = side ? dance_pose(ra = 96, re = 0, la = 30, le = 84, lean = -10 * f) : dance_pose(ra = 40, re = -118, la = 28, le = -60, lean = 4, nod = 1)
			var/list/B = side ? dance_pose(ra = 30, re = 84, la = 96, le = 0, lean = -16 * f) : dance_pose(ra = 28, re = -60, la = 40, le = -118, lean = -4, nod = 1)
			return list(list(4, "ease", A + brace), list(4, "ease", B + brace))
		if ("climb")
			var/list/A = side ? dance_pose(ra = 158, re = 10, la = 96, le = 50, rl = 26, rk = -40, ll = 74, lk = -92) : dance_pose(ra = 156, re = 10, la = 84, le = 74, rl = 14, rk = -10, ll = 48, lk = -78)
			var/list/B = side ? dance_pose(ra = 96, re = 50, la = 158, le = 10, rl = 74, rk = -92, ll = 26, lk = -40) : dance_mirrored(A)
			A["steady"] = 2
			B["steady"] = 2
			return list(list(5, "ease", A), list(5, "ease", B))
		if ("scrub")
			return list(
				list(2, "ease", (side ? dance_pose(ra = 88, re = 4, la = 40, le = 20, lean = 14 * f) : dance_pose(ra = 40, re = -60, la = 30, le = -80, lean = -5, nod = 2)) + brace),
				list(2, "ease", (side ? dance_pose(ra = 50, re = 44, la = 40, le = 20, lean = 8 * f) : dance_pose(ra = 40, re = -112, la = 30, le = -80, lean = 5, nod = 2)) + brace))
		if ("sweep")
			return list(
				list(3.5, "ease", (side ? dance_pose(ra = 60, re = 4, la = 40, le = 34, lean = 12 * f) : dance_pose(ra = 44, re = -36, la = 30, le = -104, lean = 6, nod = 1)) + brace),
				list(3.5, "ease", (side ? dance_pose(ra = 14, re = 40, la = 8, le = 74, lean = 4 * f) : dance_pose(ra = 30, re = -104, la = 44, le = -36, lean = -6, nod = 1)) + brace))
		if ("till")
			return list(
				list(3.5, "ease", (side ? dance_pose(ra = 120, re = 20, la = 108, le = 26, lean = -4 * f) : dance_pose(ra = 134, re = 34, la = 120, le = 40)) + brace),
				list(2, "in", (side ? dance_pose(ra = 60, re = 2, la = 52, le = 6, lean = 22 * f) : dance_pose(ra = 26, re = -56, la = 26, le = -56, nod = 3)) + brace, "#6b4c30"),
				list(3.5, "ease", (side ? dance_pose(ra = 30, re = 44, la = 22, le = 48, lean = 12 * f) : dance_pose(ra = 34, re = -92, la = 34, le = -92, nod = 2)) + brace))
		if ("reap")
			return list(
				list(4, "ease", (side ? dance_pose(ra = 20, re = 20, la = 30, le = 50, lean = 6 * f) : dance_pose(ra = 74, re = -4, la = -30, le = -40, lean = -9, hip = -2)) + brace),
				list(2, "in", (side ? dance_pose(ra = 84, re = 4, la = 78, le = 10, lean = 15 * f) : dance_pose(ra = -30, re = -40, la = 74, le = -4, lean = 9, hip = 2)) + brace, "#8fb04a"),
				list(3, "ease", (side ? dance_pose(ra = 56, re = 14, la = 54, le = 30, lean = 10 * f) : dance_pose(ra = 20, re = -30, la = 34, le = -30)) + brace))
		if ("scoop")
			return list(
				list(3, "ease", (side ? dance_pose(ra = 40, re = 4, la = 36, le = 6, lean = 30 * f) : dance_pose(ra = 24, re = -50, la = 24, le = -50, nod = 3)) + kneel),
				list(2.5, "out", (side ? dance_pose(ra = 100, re = 20, la = 94, le = 22, lean = -6 * f) : dance_pose(ra = 40, re = -110, la = 96, le = 10, lean = 8)) + brace, "#7fb6d8"),
				list(2, "ease", (side ? dance_pose(ra = 60, re = 10, la = 56, le = 12, lean = 8 * f) : dance_pose(ra = 34, re = -80, la = 40, le = -60)) + brace))
		if ("sew")
			return list(
				list(3, "ease", side ? dance_pose(ra = 52, re = 50, la = 46, le = 54, lean = 7 * f, head = 8 * f) : dance_pose(ra = 34, re = -104, la = 32, le = -104, nod = 2)),
				list(3, "out", side ? dance_pose(ra = 84, re = 62, la = 46, le = 54, lean = 5 * f, head = 4 * f) : dance_pose(ra = 74, re = 50, la = 32, le = -104, nod = 1, head = -4)))
		if ("treat", "tinker", "low", "butcher", "milk", "gather", "search")
			var/list/stand = kind == "tinker" ? brace : kneel
			var/low = kind == "tinker" ? 0 : 1
			var/list/A = side ? dance_pose(ra = 60 - low * 12, re = 26, la = 50 - low * 8, le = 40, lean = (6 + low * 12) * f, head = 6 * f) : dance_pose(ra = 34, re = -76, la = 30, le = -92, nod = 2)
			var/list/B = side ? dance_pose(ra = 48 - low * 12, re = 50, la = 62 - low * 8, le = 18, lean = (8 + low * 12) * f, head = 8 * f) : dance_pose(ra = 30, re = -94, la = 34, le = -74, nod = 2, head = 3)
			switch (kind)
				if ("milk")
					// One hand down as the other comes up.
					return list(list(2, "ease", A + stand), list(2, "ease", B + stand))
				if ("gather")
					var/list/C = side ? dance_pose(ra = 30, re = 100, la = 40, le = 40, lean = 10 * f) : dance_pose(ra = 40, re = -126, la = 30, le = -90, nod = 1, lean = 3)
					var/list/D = side ? dance_pose(ra = 74, re = -8, la = 40, le = 40, lean = 26 * f) : dance_pose(ra = 40, re = -24, la = 30, le = -90, nod = 3, lean = -6)
					return list(list(3, "ease", D + stand), list(3, "ease", C + stand), list(1.5, "line", C + stand))
				if ("search")
					var/list/C = side ? dance_pose(ra = 82, re = 0, la = 30, le = 30, lean = 24 * f) : dance_pose(ra = 60, re = -30, la = 30, le = -70, nod = 2, lean = 5)
					var/list/D = side ? dance_pose(ra = 40, re = 20, la = 80, le = 0, lean = 24 * f, head = 8 * f) : dance_mirrored(C)
					return list(list(3, "ease", C + stand), list(3, "ease", D + stand))
				if ("butcher")
					var/list/C = side ? dance_pose(ra = 66, re = 0, la = 40, le = 20, lean = 24 * f) : dance_pose(ra = 40, re = -44, la = 30, le = -70, nod = 3)
					return list(list(3, "ease", C + stand), list(3, "ease", A + stand))
			return list(list(3.5, "ease", A + stand), list(1.5, "line", A + stand), list(3, "ease", B + stand), list(1, "line", B + stand))
		if ("press")
			// Straight arms, pushing from the shoulders, a hundred times a minute.
			return list(
				list(3, "in", (side ? dance_pose(ra = 38, la = 36, lean = 38 * f) : dance_pose(ra = 24, re = -46, la = 24, le = -46, nod = 3.5, squash = 0.05)) + kneel),
				list(3, "out", (side ? dance_pose(ra = 44, la = 42, lean = 28 * f) : dance_pose(ra = 26, re = -52, la = 26, le = -52, nod = 2)) + kneel))
		if ("load")
			return list(
				list(3, "ease", (side ? dance_pose(ra = 52, re = 40, la = 14, le = 30, lean = 3 * f, head = 6 * f) : dance_pose(ra = 34, re = -86, la = 24, le = 10, nod = 1.5, head = 4))),
				list(3, "out", (side ? dance_pose(ra = 52, re = 40, la = 60, le = 52, lean = 4 * f, head = 8 * f) : dance_pose(ra = 34, re = -86, la = 34, le = -108, nod = 2))),
				list(1, "in", (side ? dance_pose(ra = 56, re = 44, la = 64, le = 60, lean = 2 * f, head = 8 * f) : dance_pose(ra = 38, re = -92, la = 38, le = -120, nod = 2))))
		if ("drink", "eat")
			var/list/up = side ? dance_pose(ra = 58, re = 98, la = 6, lean = (kind == "drink" ? -5 : 2) * f, head = (kind == "drink" ? -12 : 0) * f) : dance_pose(ra = 34, re = -158, la = 6, nod = kind == "drink" ? -0.5 : 0.5)
			var/list/down = side ? dance_pose(ra = 44, re = 66, la = 6) : dance_pose(ra = 34, re = -122, la = 6)
			return list(list(3, "ease", up), list(kind == "drink" ? 7 : 3, "line", up), list(3, "ease", down), list(kind == "drink" ? 2 : 4, "line", down))
		if ("feed", "dress")
			return list(
				list(4, "ease", side ? dance_pose(ra = 88, re = 10, la = 80, le = 6, lean = 6 * f) : dance_pose(ra = 40, re = -100, la = 40, le = -84)),
				list(4, "ease", side ? dance_pose(ra = 66, re = 24, la = 90, le = 10, lean = 9 * f) : dance_pose(ra = 40, re = -84, la = 44, le = -112, nod = 1)))
		if ("pour")
			return list(
				list(4, "ease", side ? dance_pose(ra = 78, re = 24, la = 40, le = 30, lean = 5 * f) : dance_pose(ra = 60, re = -70, la = 28, le = -60, lean = -3, nod = 1)),
				list(8, "line", side ? dance_pose(ra = 92, re = -14, la = 40, le = 30, lean = 8 * f) : dance_pose(ra = 74, re = -104, la = 28, le = -60, lean = -5, nod = 2)))
		if ("read")
			var/list/held = side ? dance_pose(ra = 40, re = 68, la = 38, le = 70, head = 10 * f) : dance_pose(ra = 26, re = -100, la = 26, le = -100, nod = 1.5)
			var/list/leaf = side ? dance_pose(ra = 40, re = 68, la = 56, le = 80, head = 10 * f) : dance_pose(ra = 26, re = -100, la = 40, le = -134, nod = 1.5)
			return list(list(3, "ease", held), list(16, "line", held), list(3, "ease", leaf))
		if ("write")
			return list(
				list(1.6, "ease", side ? dance_pose(ra = 54, re = 36, la = 40, le = 40, lean = 7 * f, head = 10 * f) : dance_pose(ra = 34, re = -84, la = 28, le = -88, nod = 2)),
				list(1.6, "ease", side ? dance_pose(ra = 62, re = 30, la = 40, le = 40, lean = 7 * f, head = 10 * f) : dance_pose(ra = 32, re = -100, la = 28, le = -88, nod = 2)))
		if ("kindle")
			return list(
				list(1.4, "in", (side ? dance_pose(ra = 40, re = 30, la = 52, le = 26, lean = 20 * f, head = 8 * f) : dance_pose(ra = 30, re = -66, la = 30, le = -84, nod = 3)) + kneel, "#ffb347"),
				list(1.8, "ease", (side ? dance_pose(ra = 56, re = 46, la = 52, le = 26, lean = 18 * f, head = 8 * f) : dance_pose(ra = 38, re = -112, la = 30, le = -84, nod = 3)) + kneel))
		if ("fish")
			return list(
				list(8, "ease", side ? dance_pose(ra = 70, re = 10, la = 56, le = 26, lean = -2 * f) : dance_pose(ra = 34, re = -76, la = 30, le = -88)),
				list(6, "ease", side ? dance_pose(ra = 78, re = 14, la = 60, le = 30, lean = -5 * f) : dance_pose(ra = 40, re = -90, la = 32, le = -92, nod = -0.5)))
		if ("pray")
			var/list/still = (side ? dance_pose(ra = 58, re = 74, la = 58, le = 74, lean = 6 * f, head = 14 * f) : dance_pose(ra = 34, re = -130, la = 34, le = -130, nod = 2.5)) + kneel
			var/list/lower = (side ? dance_pose(ra = 64, re = 60, la = 64, le = 60, lean = 24 * f, head = 16 * f) : dance_pose(ra = 32, re = -120, la = 32, le = -120, nod = 4, squash = 0.05)) + kneel
			return list(list(6, "ease", still), list(8, "line", still), list(6, "ease", lower))
		if ("lift")
			return list(
				list(4, "ease", (side ? dance_pose(ra = 34, re = 6, la = 32, le = 8, lean = 34 * f) : dance_pose(ra = 20, re = -36, la = 20, le = -36, nod = 3)) + kneel),
				list(4.5, "out", (side ? dance_pose(ra = 74, re = 30, la = 70, le = 34, lean = -8 * f) : dance_pose(ra = 34, re = -88, la = 34, le = -88)) + brace),
				list(2, "line", (side ? dance_pose(ra = 74, re = 30, la = 70, le = 34, lean = -8 * f) : dance_pose(ra = 34, re = -88, la = 34, le = -88)) + brace))
		if ("push")
			return list(
				list(4, "ease", (side ? dance_pose(ra = 84, re = 6, la = 78, le = 10, lean = 22 * f) : dance_pose(ra = 40, re = -100, la = 40, le = -100, nod = 2)) + brace),
				list(3, "ease", (side ? dance_pose(ra = 80, re = 26, la = 74, le = 30, lean = 14 * f) : dance_pose(ra = 34, re = -118, la = 34, le = -118, nod = 1)) + brace))
		if ("struggle")
			return list(
				list(2, "ease", (side ? dance_pose(ra = -20, re = 40, la = -26, le = 44, lean = 10 * f, head = -8 * f) : dance_pose(ra = 30, re = -40, la = 14, le = -30, lean = 9, hip = -2, head = -8)) + brace),
				list(2, "ease", (side ? dance_pose(ra = -34, re = 20, la = -30, le = 24, lean = -8 * f, head = 10 * f) : dance_pose(ra = 14, re = -30, la = 30, le = -40, lean = -9, hip = 2, head = 8)) + brace))
	return limb_act_moves(kind, facing, FALSE) || limb_work_motions("tinker", facing) // limb_drills.dm

#undef WORK_SHORTEST
