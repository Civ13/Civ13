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
			"crank" = "crank", "winding" = "crank", "winch" = "crank", "turning the" = "crank", "grind" = "grind", "milling" = "grind", "churn" = "churn", "pump" = "pump handle", "bellows" = "pump handle", "pestle" = "grind", "knead" = "grind",
			"running up" = "haul", "works the levers" = "crank", "flashing" = "tinker", "hauls" = "haul", "haul" = "haul", "hoist" = "haul", "pulling" = "haul", "pull " = "haul", "drag" = "haul", "lowering" = "haul", "reel" = "haul", "rigging" = "haul", "break free" = "struggle", "resist" = "struggle", "struggl" = "struggle", "squirm" = "struggle",
			"climb" = "climb", "scal" = "climb", "clamber" = "climb",
			"scrub" = "scrub", "washing" = "scrub", "wash" = "scrub", "clean" = "scrub", "wipe" = "scrub", "wiping" = "scrub", "polish" = "scrub", "paint" = "scrub", "coating" = "scrub", "mopping" = "sweep", "sweep" = "sweep", "raking" = "sweep", "rake" = "sweep", "hoeing" = "till", "tilling" = "till", "plough" = "till",
			"reap" = "reap", "harvest" = "gather", "scyth" = "reap", "mow" = "reap",
			"stitch" = "sew", "sewing" = "sew", "suture" = "sew", "mending" = "sew", "darn" = "sew", "weav" = "weave", "knit" = "sew", "spin" = "spin thread",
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

/// Returns the kind of work a timed action looks like: what was named, said, held, or is done at that thing.
/mob/living/human/proc/limb_work_kind(atom/target, obj/item/tool)
	if (limb_work_named && limb_work_named_time == world.time)
		. = limb_work_named
		limb_work_named = null
		return
	if (limb_work_text && limb_work_text_time == world.time)
		var/said = lowertext(limb_work_text)
		if (name)
			said = replacetext(said, lowertext(name), "")
		if (real_name)
			said = replacetext(said, lowertext(real_name), "")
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
	if (istype(target, /obj/structure/cannon))
		// A shell into the breech, a bomb down the tube, or the piece turned by hand.
		return tool ? (istype(target, /obj/structure/cannon/mortar) ? "drop shell" : "shell") : "crank"
	if (istype(target, /obj/structure/catapult))
		return tool ? "lift" : "haul"
	if (isturf(target))
		return "gather"
	var/obj/O = target
	return istype(O) && O.work_act && O.way_to_use(src) ? O.work_act : "tinker" // furniture_use.dm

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
	if (!limb_ground_work(kind))
		rise_from_ground(TRUE)
	if (limb_floor_work(kind) && (dir & (NORTH | SOUTH)))
		set_dir(pick(EAST, WEST))
	var/obj/effect/dance_rig/R = limbs()
	if (!R)
		return 0
	ground_rest_first(R)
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
	if (dancer && seat_pose && dancer.limb_sits())
		mode = LIMBS_SEAT
		arms_free()
	else
		lowered = world.time + 2
		rest(2)

/// Works away until something else moves the limbs. Returns the run number.
/obj/effect/dance_rig/proc/work(kind, atom/target, left_handed)
	if (mode == LIMBS_SEAT && !acting && !holding)
		keep_seat()
	work_over = FALSE
	dance = kind
	. = start(LIMBS_WORK)
	face_all(limb_facing(dancer.dir))
	work_on(., kind, target, left_handed)

/obj/effect/dance_rig/proc/work_on(me, kind, atom/target, left_handed)
	set waitfor = FALSE
	while (run == me)
		var/seated = dancer.buckled || low // asked each round: the legs join in once they get up
		var/way = facing
		var/list/strokes = limb_work_strokes(kind, way)
		if (!length(strokes))
			rest(2)
			return
		for (var/i = 1 to strokes.len)
			var/list/stroke = strokes[i]
			if (!dancer || !dancer.limbs_can())
				qdel(src)
				return
			// Somebody turned them: the strokes are drawn for one way only.
			if (limb_facing(dancer.dir) != way)
				face_all(limb_facing(dancer.dir))
				break
			for (var/obj/effect/dance_rig/R in rigs())
				var/list/seen = R == src ? strokes : limb_work_strokes(kind, R.facing)
				seen = seen[i]
				var/list/P = seen[3]
				if (left_handed)
					// Side on only the arms change places; from the front the whole body does.
					P = (R.facing & (EAST | WEST)) ? limb_pose_other_hand(P) : limb_pose_mirrored(P)
				if (seated)
					if (!left_handed)
						P = P.Copy()
					for (var/k in list("r_leg", "r_knee", "l_leg", "l_knee", "hop"))
						P[k] = 0
				R.strike(P, stroke[1], stroke[2], seated && seat_pose ? "upper" : null)
			sleep(max(world.tick_lag, stroke[1]))
			if (run != me)
				return
			if (stroke.len > 3)
				work_hit(target, stroke[4])

/// Shows a stroke landing: the thing worked on gives a little, and bits fly off it.
/obj/effect/dance_rig/proc/work_hit(atom/target, paint)
	if (!paint || !dancer)
		return
	var/turf/there = target ? get_turf(target) : null
	var/dx = there ? (there.x - dancer.x) * 20 - dancer.step_x * 0.5 : 0
	var/dy = there ? (there.y - dancer.y) * 20 - dancer.step_y * 0.5 : 0
	if (!dx && !dy)
		dx = facing == EAST ? 14 : (facing == WEST ? -14 : 0)
		dy = facing == NORTH ? 10 : -8
	for (var/obj/effect/dance_rig/R in rigs())
		var/list/at = free_view_screen_offset(dx, dy, R.by)
		for (var/i = 1 to 3)
			R.dance_speck(paint, at[1] + rand(-3, 3), at[2] - 4, rand(-9, 9), rand(4, 11), 4)
	var/obj/thing = target
	if (!QDELETED(thing) && work_gives(thing))
		var/push = dx > 0 ? 1 : (dx < 0 ? -1 : 0)
		// Relative, so that it ends where it stood however many strike it at once.
		animate(thing, pixel_w = push, time = 0.5, flags = ANIMATION_RELATIVE | ANIMATION_PARALLEL)
		animate(pixel_w = -push, time = 1.5, flags = ANIMATION_RELATIVE)

/// Returns whether thing gives a little when it is struck in work. What is set in a wall stays put: in the 2.5D view the whole wall hangs on it and would jump along.
/proc/work_gives(obj/thing)
	if (!istype(thing, /obj/structure))
		return FALSE
	for (var/fixed in list(/obj/structure/vehicle, /obj/structure/vehicleparts, /obj/structure/window, /obj/structure/window_frame, /obj/structure/simple_door))
		if (istype(thing, fixed))
			return FALSE
	return TRUE

#undef WORK_SHORTEST
