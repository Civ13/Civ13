// Dancing (experimental prototype).
//
// A dancing person is drawn once, dressed as they are, onto a hidden picture (a
// render target), and shown through masks (icons/effects/dance_masks.dmi) as
// separate pieces: trunk, head, two-part arms and two-part legs. Each piece only
// has its transform animated, so any body, clothes, hair or held thing dances
// with no new sprites. Hats and hair go with the head, held things with the hand.
//
// The person's own body stops drawing itself while they dance (render_target
// starting with "*", as in creature_depth.dm) and comes back when they stop.
// Moving, falling, being hit or anything else that ends a quiet stand ends it.
//
// A pose is a list of numbers, all 0 when standing still; see DANCE_POSE below.
// The steps of each dance are in dance_steps.dm.

/// Screen pixels from the middle of the tile, for a person facing south.
#define DANCE_WAIST_Y -4
#define DANCE_NECK_Y 6.5
#define DANCE_SHOULDER_Y 3.5
#define DANCE_ELBOW_Y -0.5
#define DANCE_HIP_Y -5
#define DANCE_KNEE_Y -10
#define DANCE_FOOT_Y -16
/// Most degrees a piece turns in one straight tween; longer turns are split so joints stay together.
#define DANCE_TWEEN_DEGREES 30

/mob/living/human
	/// The pieces this person is drawn with while they dance, or null.
	var/tmp/obj/effect/dance_rig/dance_rig = null

/// One moving piece of a dancer.
/obj/effect/dance_piece
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	vis_flags = VIS_INHERIT_ID | VIS_INHERIT_PLANE
	appearance_flags = KEEP_TOGETHER
	/// Which joint moves it: a mask name, or "gear" and "held" pieces that share one.
	var/joint = null
	/// Its masks, without the skirt cut: a state of dance_masks.dmi, or null for a piece with its own pictures.
	var/mask = null

/// The hidden picture the pieces are cut from.
/obj/effect/dance_source
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	mouse_opacity = 0
	// Without this the clothes, which carry layers of their own, are drawn beside the picture instead of into it.
	appearance_flags = KEEP_TOGETHER

/obj/effect/dance_rig
	name = "dancer"
	anchored = TRUE
	density = FALSE
	simulated = FALSE
	appearance_flags = KEEP_TOGETHER
	var/mob/living/human/owner = null
	var/obj/effect/dance_source/source = null
	/// A second picture without the garment, for the forearms of someone whose skirt covers their hands.
	var/obj/effect/dance_source/bare_source = null
	/// Piece name = /obj/effect/dance_piece
	var/list/pieces = list()
	var/dance = null
	var/facing = SOUTH
	/// The dancer's own layer; of a couple, whoever stands nearer the viewer is drawn a little above it.
	var/base_layer = MOB_LAYER
	/// The last pose sent to the players.
	var/list/pose = list()
	/// First icon row (from the top) under the hem of a skirt or long coat, or 0 for trousers.
	var/hem = 0
	/// Whether the skirt is so wide that it covers the hands.
	var/wide = FALSE
	/// The other half of a couple, and whether this one leads.
	var/obj/effect/dance_rig/partner = null
	var/leads = TRUE
	/// Whether the dancer's own body already had KEEP_TOGETHER.
	var/was_together = 0
	/// Raised to end the running loop when a new dance starts.
	var/run = 0

/obj/effect/dance_rig/New(turf/T, mob/living/human/H, dance_name)
	..(T)
	owner = H
	dance = dance_name
	name = H.name
	facing = H.dir & (H.dir - 1) ? SOUTH : H.dir
	base_layer = creature_depth_true_layer(H)
	layer = base_layer
	plane = H.plane
	invisibility = H.invisibility
	pixel_x = H.pixel_x
	pixel_y = H.pixel_y
	step_x = H.step_x
	step_y = H.step_y
	source = new(T)
	source.render_target = "*dance-\ref[src]"
	source.plane = H.plane
	source.invisibility = H.invisibility
	bare_source = new(T)
	bare_source.render_target = "*dance-bare-\ref[src]"
	bare_source.plane = H.plane
	bare_source.invisibility = H.invisibility
	for (var/part in list("fill", "torso", "skirt", "head", "gear", "r_upper", "r_fore", "r_held", "l_upper", "l_fore", "l_held", "r_thigh", "r_shin", "l_thigh", "l_shin"))
		var/obj/effect/dance_piece/P = new(null)
		P.joint = part
		switch (part)
			if ("gear")
				P.joint = "head"
			if ("r_held")
				P.joint = "r_fore"
			if ("l_held")
				P.joint = "l_fore"
			if ("skirt")
				P.mask = "lower"
			else
				P.mask = part
		if (P.mask)
			P.render_source = source.render_target
		pieces[part] = P
		vis_contents += P
	dress()
	face(facing)
	H.creature_depth_show()
	H.dance_rig = src
	H.render_target = "*dancer-\ref[H]"
	was_together = H.appearance_flags & KEEP_TOGETHER
	H.appearance_flags |= KEEP_TOGETHER
	GLOB.moved_event.register(H, src, PROC_REF(owner_moved))

/obj/effect/dance_rig/Destroy()
	run++
	if (partner)
		partner.partner = null
		partner = null
	if (owner)
		GLOB.moved_event.unregister(owner, src, PROC_REF(owner_moved))
		if (owner.dance_rig == src)
			owner.dance_rig = null
			owner.render_target = null
			if (!was_together)
				owner.appearance_flags &= ~KEEP_TOGETHER
			owner.set_dir(facing)
		owner = null
	vis_contents.Cut()
	for (var/part in pieces)
		qdel(pieces[part])
	pieces = null
	qdel(source)
	qdel(bare_source)
	source = null
	bare_source = null
	return ..()

// A click on any piece is a click on the dancer.
/obj/effect/dance_rig/Click(location, control, params)
	if (owner)
		return owner.Click(location, control, params)

/obj/effect/dance_rig/DblClick(location, control, params)
	if (owner)
		return owner.DblClick(location, control, params)

/// Ends the dance when the dancer leaves their spot.
/obj/effect/dance_rig/proc/owner_moved()
	qdel(src)

/// Draws the hidden picture and the hat, hair and held pieces again from what the dancer wears now.
/obj/effect/dance_rig/proc/dress()
	if (!owner || !source)
		return
	var/list/worn = list("body" = list(), "head" = list(), "l_fore" = list(), "r_fore" = list())
	for (var/n = 1 to owner.overlays_standing.len)
		var/image/I = owner.overlays_standing[n]
		if (I)
			worn[dance_overlay_part(n)] += I
	source.icon = owner.stand_icon
	source.overlays = worn["body"]
	source.color = owner.color
	var/obj/effect/dance_piece/P = pieces["gear"]
	P.overlays = worn["head"]
	P = pieces["l_held"]
	P.overlays = worn["l_fore"]
	P = pieces["r_held"]
	P.overlays = worn["r_fore"]
	var/list/garments = owner.dance_skirt_overlays()
	var/new_hem = dance_hem(garments)
	var/list/over_hands = dance_over_hands(garments)
	bare_source.icon = over_hands.len ? source.icon : null
	bare_source.overlays = over_hands.len ? worn["body"] - over_hands : null
	bare_source.color = source.color
	if (new_hem != hem || wide != !!over_hands.len)
		hem = new_hem
		wide = !!over_hands.len
		cut()

/// Icon and state = the row its hem ends at, or 0 when it leaves a gap between the legs.
var/global/list/dance_hem_cache = null

// Trousers show a gap between the legs, a skirt, robe or long coat does not. The
// rows between the knees are read from the garment's own south picture, so no
// list of garments is needed.
/// Returns the first icon row from the top under the longest skirt among these overlays, or 0 for none.
/proc/dance_hem(list/garments)
	. = 0
	for (var/image/I in garments)
		if (!I.icon)
			continue
		var/key = "\ref[I.icon]-[I.icon_state]"
		LAZYINITLIST(dance_hem_cache)
		if (isnull(dance_hem_cache[key]))
			var/icon/garment = icon(I.icon, I.icon_state, SOUTH, 1)
			var/found = 0
			for (var/row = 23 to 31)
				if (!garment.GetPixel(15, 32 - row) || !garment.GetPixel(16, 32 - row))
					break
				found = row + 1
			dance_hem_cache[key] = found
		. = max(., dance_hem_cache[key])

/// Returns those of these overlays that cover both hands of someone standing, which only a wide skirt does.
/proc/dance_over_hands(list/garments)
	. = list()
	for (var/image/I in garments)
		if (!I.icon)
			continue
		var/key = "hands-\ref[I.icon]-[I.icon_state]"
		LAZYINITLIST(dance_hem_cache)
		if (isnull(dance_hem_cache[key]))
			var/icon/garment = icon(I.icon, I.icon_state, SOUTH, 1)
			dance_hem_cache[key] = garment.GetPixel(9, 12) && garment.GetPixel(23, 12) ? TRUE : FALSE
		if (dance_hem_cache[key])
			. += I

/// Sets every piece's masks for the way the dancer faces.
/obj/effect/dance_rig/proc/cut()
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		if (!P.mask)
			continue
		var/side = facing & (EAST | WEST)
		// The near arm's gap in the trunk is filled from the clothes just in front of it.
		var/shift = part == "fill" && side ? (facing == EAST ? 4 : -4) : 0
		var/state = part == "skirt" && wide ? "lower_wide" : P.mask
		var/list/cuts = list(filter(type = "alpha", icon = icon('icons/effects/dance_masks.dmi', state, facing), x = shift))
		if (part == "r_fore" || part == "l_fore")
			P.render_source = wide ? bare_source.render_target : source.render_target
		P.pixel_x = -shift
		// Legs show under the hem, the skirt over it.
		if (hem && (part == "r_thigh" || part == "l_thigh" || part == "r_shin" || part == "l_shin"))
			cuts += filter(type = "alpha", icon = icon('icons/effects/dance_masks.dmi', "solid", SOUTH), y = -hem)
		else if (part == "skirt")
			cuts += filter(type = "alpha", icon = icon('icons/effects/dance_masks.dmi', "solid", SOUTH), y = 32 - hem)
			P.alpha = hem ? 255 : 0
		else if (part == "torso" && wide)
			// The skirt piece has everything from the hands down.
			cuts += filter(type = "alpha", icon = icon('icons/effects/dance_masks.dmi', "solid", SOUTH), y = 11)
		P.filters = cuts

/// Turns the dancer: picks the masks, the pictures and which pieces lie in front.
/obj/effect/dance_rig/proc/face(new_dir)
	facing = new_dir
	source.dir = new_dir
	bare_source.dir = new_dir
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		P.dir = new_dir
	var/list/order
	switch (new_dir)
		if (NORTH)
			order = list("r_held", "l_held", "r_fore", "l_fore", "r_upper", "l_upper", "r_thigh", "l_thigh", "r_shin", "l_shin", "fill", "torso", "skirt", "head", "gear")
		if (EAST)
			order = list("l_thigh", "l_shin", "l_held", "l_upper", "l_fore", "r_thigh", "r_shin", "fill", "torso", "skirt", "head", "gear", "r_upper", "r_fore", "r_held")
		if (WEST)
			order = list("r_thigh", "r_shin", "r_held", "r_upper", "r_fore", "l_thigh", "l_shin", "fill", "torso", "skirt", "head", "gear", "l_upper", "l_fore", "l_held")
		else
			order = list("r_thigh", "l_thigh", "r_shin", "l_shin", "fill", "torso", "skirt", "head", "gear", "r_upper", "l_upper", "r_fore", "l_fore", "r_held", "l_held")
	for (var/i = 1 to order.len)
		var/obj/effect/dance_piece/P = pieces[order[i]]
		P.layer = base_layer + i * 0.0001
		// Side on, the far arm and leg are copies of the near ones, a little darker.
		P.color = (new_dir & (EAST | WEST)) && i <= 5 && P.mask ? "#c4c4c4" : null
	cut()

/// Turns point x, y clockwise by degrees about 0, 0 and returns list(x, y).
/proc/dance_turned(x, y, degrees)
	return list(x * cos(degrees) + y * sin(degrees), y * cos(degrees) - x * sin(degrees))

/// Returns a transform that takes the joint at x, y to the point target, turned by degrees.
/proc/dance_joint_matrix(x, y, list/target, degrees, scale_x = 1)
	var/matrix/M = matrix()
	M.Translate(-x, -y)
	if (scale_x != 1)
		M.Scale(scale_x, 1)
	M.Turn(degrees)
	M.Translate(target[1], target[2])
	return M

// DANCE_POSE. Every number is 0 at rest.
//   hip     pixels the hips swing to the right of the screen, feet planted
//   lean    degrees the trunk leans clockwise from the hips
//   head    degrees the head tilts clockwise; nod: pixels it drops
//   r_arm, l_arm      degrees an arm is raised away from the body (forward, side on); 180 is straight up
//   r_elbow, l_elbow  degrees the forearm bends further the same way
//   r_leg, l_leg      degrees a thigh is raised, the same way
//   r_knee, l_knee    degrees the shin bends further; minus folds it back under
//   hop     pixels off the ground; flare: how far a skirt spreads, 0 to 1
//   x, y    pixels the whole dancer stands from their spot
// The body drops by itself when both legs bend, so the lowest foot stays on the ground.
/// Returns joint name = transform for a pose, for the way the dancer faces.
/obj/effect/dance_rig/proc/pose_matrices(list/P)
	var/side = facing & (EAST | WEST)
	var/mirror = (facing == NORTH || facing == WEST) ? -1 : 1
	var/mid = side ? 0 : -0.5
	// Clockwise raises the limb on the left of the screen, and a limb pointing west.
	var/list/sign = side ? list("r" = -mirror, "l" = -mirror) : list("r" = mirror, "l" = -mirror)
	var/list/out = list()
	var/sway = P["hip"]
	var/sway_turn = arcsin(max(-0.9, min(0.9, sway / 11)))
	var/list/legs = list()
	var/low = 1000
	var/spread = 0
	for (var/s in list("r", "l"))
		var/hip_x = side ? -0.5 * mirror : mid + (s == "r" ? -2.5 : 2.5) * mirror
		var/thigh = sign[s] * P["[s]_leg"] + sway_turn
		var/shin = thigh + sign[s] * P["[s]_knee"]
		var/list/knee = dance_turned(0, DANCE_KNEE_Y - DANCE_HIP_Y, thigh)
		knee[1] += hip_x + sway
		knee[2] += DANCE_HIP_Y
		var/list/foot = dance_turned(0, DANCE_FOOT_Y - DANCE_KNEE_Y, shin)
		low = min(low, knee[2] + foot[2])
		spread += thigh * sign[s]
		legs[s] = list(hip_x, thigh, shin, knee)
	var/drop = DANCE_FOOT_Y - low + P["hop"]
	for (var/s in legs)
		var/list/L = legs[s]
		var/list/knee = L[4]
		out["[s]_thigh"] = dance_joint_matrix(L[1], DANCE_HIP_Y, list(L[1] + sway, DANCE_HIP_Y + drop), L[2])
		out["[s]_shin"] = dance_joint_matrix(L[1], DANCE_KNEE_Y, list(knee[1], knee[2] + drop), L[3])
	var/list/waist = list(mid + sway, DANCE_WAIST_Y + drop)
	var/lean = P["lean"]
	out["torso"] = dance_joint_matrix(mid, DANCE_WAIST_Y, waist, lean)
	out["fill"] = out["torso"]
	out["skirt"] = dance_joint_matrix(mid, DANCE_WAIST_Y, waist, sway_turn + lean * 0.3, 1 + max(P["flare"] * 0.35, min(0.3, abs(spread) * 0.003)))
	var/list/neck = dance_turned(0, DANCE_NECK_Y - DANCE_WAIST_Y, lean)
	out["head"] = dance_joint_matrix(mid, DANCE_NECK_Y, list(neck[1] + waist[1], neck[2] + waist[2] - P["nod"]), lean + P["head"])
	for (var/s in list("r", "l"))
		var/shoulder_x = side ? -3 * mirror : mid + (s == "r" ? -6 : 6) * mirror
		var/elbow_x = side ? shoulder_x : mid + (s == "r" ? -6.5 : 6.5) * mirror
		var/upper = lean + sign[s] * P["[s]_arm"]
		var/fore = upper + sign[s] * P["[s]_elbow"]
		var/list/shoulder = dance_turned(shoulder_x - mid, DANCE_SHOULDER_Y - DANCE_WAIST_Y, lean)
		shoulder[1] += waist[1]
		shoulder[2] += waist[2]
		out["[s]_upper"] = dance_joint_matrix(shoulder_x, DANCE_SHOULDER_Y, shoulder, upper)
		var/list/elbow = dance_turned(elbow_x - shoulder_x, DANCE_ELBOW_Y - DANCE_SHOULDER_Y, upper)
		out["[s]_fore"] = dance_joint_matrix(elbow_x, DANCE_ELBOW_Y, list(elbow[1] + shoulder[1], elbow[2] + shoulder[2]), fore)
	return out

/// Returns how far along a move is, 0 to 1, for an even share of its time.
/proc/dance_ease(t, kind)
	switch (kind)
		if ("in")
			return t * t
		if ("out")
			return 1 - (1 - t) * (1 - t)
		if ("line")
			return t
	return (1 - cos(t * 180)) / 2

/// Moves every piece from the last pose to a new one over time.
/obj/effect/dance_rig/proc/strike(list/target, time, kind)
	var/list/keys = list("hip", "lean", "head", "nod", "r_arm", "r_elbow", "l_arm", "l_elbow", "r_leg", "r_knee", "l_leg", "l_knee", "hop", "flare", "x", "y")
	var/list/from = pose
	var/widest = 0
	for (var/s in list("r", "l"))
		widest = max(widest, abs(target["[s]_arm"] - from["[s]_arm"]), abs(target["[s]_arm"] + target["[s]_elbow"] - from["[s]_arm"] - from["[s]_elbow"]))
		widest = max(widest, abs(target["[s]_leg"] - from["[s]_leg"]), abs(target["[s]_leg"] + target["[s]_knee"] - from["[s]_leg"] - from["[s]_knee"]))
	var/steps = max(kind == "line" ? 1 : 4, round(widest / DANCE_TWEEN_DEGREES) + 1)
	var/list/tracks = list()
	for (var/i = 1 to steps)
		var/t = dance_ease(i / steps, kind)
		var/list/between = list()
		for (var/k in keys)
			between[k] = from[k] + (target[k] - from[k]) * t
		tracks += list(pose_matrices(between))
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		for (var/i = 1 to steps)
			var/list/at = tracks[i]
			if (i == 1)
				animate(P, transform = at[P.joint], time = time / steps)
			else
				animate(transform = at[P.joint], time = time / steps)
	if (from["x"] != target["x"] || from["y"] != target["y"])
		animate(src, pixel_w = target["x"], pixel_z = target["y"], time = time)
	layer = partner ? base_layer - (target["y"] - partner_middle()) * 0.0001 : base_layer
	pose = target

/// Returns how many pixels above this dancer's spot the middle of the couple is.
/obj/effect/dance_rig/proc/partner_middle()
	return partner ? (partner.y - y) * 16 : 0

/// Puts every piece at the last pose at once, after a turn.
/obj/effect/dance_rig/proc/settle()
	var/list/at = pose_matrices(pose)
	for (var/part in pieces)
		var/obj/effect/dance_piece/P = pieces[part]
		animate(P)
		P.transform = at[P.joint]

/// Returns TRUE while the dancer can go on.
/obj/effect/dance_rig/proc/can_go_on()
	return !QDELETED(src) && owner && owner.loc == loc && owner.dance_can(TRUE) && owner.step_x == step_x && owner.step_y == step_y

/// Dances until something stops it.
/obj/effect/dance_rig/proc/perform()
	set waitfor = FALSE
	var/me = ++run
	while (run == me)
		var/list/steps = dance_steps(dance, src)
		for (var/list/move in steps)
			if (run != me)
				return
			if (!can_go_on())
				qdel(src)
				return
			if (move[3] && move[3] != facing)
				face(move[3])
				settle()
			strike(move[4], move[1], move[2])
			sleep(move[1])

/// Returns TRUE when this person can dance here and now.
/mob/living/human/proc/dance_can(going = FALSE)
	if (stat || lying || prone || buckled || resting || handcuffed || legcuffed || weakened || stunned || paralysis || !isturf(loc) || riding || pulledby || pulling)
		return FALSE
	if (free_diving || drowning || water_overlay)
		return FALSE
	return going || (body_motion_level() >= BODY_MOTION_FULL && !render_target || creature_depth_hidden)

/// Starts a dance by name, or stops the one going on when dance_name is null. Returns TRUE when a dance started.
/mob/living/human/proc/start_dance(dance_name)
	if (dance_rig)
		qdel(dance_rig)
	if (!dance_name || !(dance_name in dance_names()) || !dance_can())
		return FALSE
	var/obj/effect/dance_rig/R = new(loc, src, dance_name)
	if (dance_name == "waltz")
		for (var/mob/living/human/H in range(1, src))
			if (H != src && H.dance_rig && H.dance_rig.dance == "waltz" && !H.dance_rig.partner)
				R.pair_with(H.dance_rig)
				break
	R.perform()
	return TRUE

/// Makes a couple of two people dancing the waltz beside each other: the first one leads, and both start again together.
/obj/effect/dance_rig/proc/pair_with(obj/effect/dance_rig/other)
	partner = other
	other.partner = src
	other.leads = TRUE
	leads = FALSE
	other.pose = list()
	other.perform()

#undef DANCE_WAIST_Y
#undef DANCE_NECK_Y
#undef DANCE_SHOULDER_Y
#undef DANCE_ELBOW_Y
#undef DANCE_HIP_Y
#undef DANCE_KNEE_Y
#undef DANCE_FOOT_Y
#undef DANCE_TWEEN_DEGREES
