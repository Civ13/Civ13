// ============================================================
// Far-off asteroids in the orbit sky (orbit_sky.dm)
// ------------------------------------------------------------
// A few distant rocks drift across each player's orbit sky, every one
// slowly turning at its own speed. They are part of that player's sky and
// nothing else: screen objects that only exist while the sky does, so they
// come with the sky in orbit and go when the player leaves or turns the sky
// off. Nothing is on the map and nothing is saved.
//
// How it is drawn: one holder on the sky's plane (PARALLAX_PLANE), so the
// sky's mask cuts it to open vacuum like the stars, carries the rocks in its
// vis_contents and turns against the heading with the rest of the sky. It
// keeps them together (KEEP_TOGETHER), so its turn reaches the rocks. Each
// rock crosses the view on one animate() from one side to the other,
// starting and ending out of sight, and carries a body that spins on its own
// looping animate().
// The client plays both by itself: the server sends nothing per frame. Once
// a second the sky check (orbit_sky_step) looks for rocks whose crossing has
// ended and starts each on a fresh path, at a fresh speed, after a pause.
//
// Art: the old boulder sprites in icons/obj/mining.dmi, scaled and greyed.
// ============================================================

#define ORBIT_SKY_ROCKS_MIN 3
#define ORBIT_SKY_ROCKS_MAX 6
#define ORBIT_SKY_ROCK_CROSS_MIN 150   // Deciseconds a rock takes to cross the view, at the fastest...
#define ORBIT_SKY_ROCK_CROSS_MAX 600   // ...and at the slowest.
#define ORBIT_SKY_ROCK_SPIN_MIN 80     // Deciseconds for one turn, at the fastest...
#define ORBIT_SKY_ROCK_SPIN_MAX 600    // ...and at the slowest.
#define ORBIT_SKY_ROCK_PAUSE_MAX 300   // Longest wait out of sight before the next crossing.
#define ORBIT_SKY_ROCK_SCALE_MIN 12    // Tenths of the sprite's size, at the smallest...
#define ORBIT_SKY_ROCK_SCALE_MAX 30    // ...and at the largest.
#define ORBIT_SKY_ROCK_MARGIN 64       // Pixels past the corner of the view where a crossing starts and ends.

/obj/screen/orbit_sky/rocks
	icon = null
	icon_state = null
	screen_loc = "CENTER"
	// Over the stars and the world below, under nothing else of the sky.
	layer = 3.5
	// Drawn as one picture with the rocks it carries, so its turn carries
	// their paths round the middle of the view with the stars. Without it the
	// client drew the rocks square to the screen while the sky turned under
	// them, and in a pod they seemed to turn with the pod.
	appearance_flags = PIXEL_SCALE | KEEP_TOGETHER
	// The rocks it carries.
	var/list/bodies = list()
	// The size of the view the rocks cross, in pixels.
	var/view_w = 0
	var/view_h = 0

/obj/screen/orbit_sky/rocks/New()
	..()
	for (var/i = rand(ORBIT_SKY_ROCKS_MIN, ORBIT_SKY_ROCKS_MAX), i > 0, i--)
		var/obj/screen/orbit_sky_rock/R = new
		bodies += R
		vis_contents += R

/obj/screen/orbit_sky/rocks/Destroy()
	vis_contents.Cut()
	for (var/obj/screen/orbit_sky_rock/R in bodies)
		qdel(R)
	bodies.Cut()
	return ..()

// Starts every rock whose crossing has ended on a new one. A new view lays
// them all out again. Returns how many were started.
/// Starts a new crossing for each rock that has finished its last one, or for all of them when the view size changed. Returns how many were started.
/obj/screen/orbit_sky/rocks/proc/drift_on(new_w, new_h)
	. = 0
	if (new_w <= 0 || new_h <= 0)
		return
	var/again = (new_w != view_w || new_h != view_h)
	view_w = new_w
	view_h = new_h
	for (var/obj/screen/orbit_sky_rock/R in bodies)
		if (again)
			R.cross(view_w, view_h, TRUE)
			.++
		else if (world.time >= R.next_cross)
			R.cross(view_w, view_h)
			.++

/// Returns the rock holder's transform: turned against heading with the stars, unscaled.
/proc/orbit_sky_rocks_matrix(heading)
	var/matrix/M = matrix()
	if (heading)
		M.Turn(-heading)
	return M

// ---------------------------------------------------------------- one rock

// A rock is two screen objects: the mover crosses the sky and carries the
// body in its vis_contents, and the body spins. Each runs its own animate()
// on its own object, so the spin loop never touches the crossing's offsets.
/obj/screen/orbit_sky_rock
	name = ""
	icon = null
	icon_state = null
	// On the sky's plane, so its master cuts it to open vacuum like the stars:
	// a vis_contents child at FLOAT_PLANE is not on its holder's plane.
	plane = PARALLAX_PLANE
	layer = 3.5
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
	mouse_opacity = 0
	// The spinning sprite it carries.
	var/obj/screen/orbit_sky_rock_body/body // owned
	// When its crossing (and the pause after it) is over.
	var/next_cross = 0

/obj/screen/orbit_sky_rock/New()
	..()
	body = new
	vis_contents += body

/obj/screen/orbit_sky_rock/Destroy()
	vis_contents.Cut()
	QDEL_NULL(body)
	return ..()

// One crossing of a view view_w by view_h pixels, from out of sight on one
// side to out of sight on the other, at a fresh speed. With midway set it
// starts partway along, so a new sky is not empty at first. The jump to the
// start is the first step of the same animation, so the client never slides
// there from wherever the rock was.
/// Sends the rock across the view on a fresh path and sets when it is done. Returns the crossing's length in deciseconds.
/obj/screen/orbit_sky_rock/proc/cross(view_w, view_h, midway = FALSE)
	var/reach = round(sqrt(view_w * view_w + view_h * view_h) / 2) + ORBIT_SKY_ROCK_MARGIN
	var/from = rand(0, 359)
	var/onto = from + 180 + rand(-40, 40)
	var/sx = round(reach * cos(from))
	var/sy = round(reach * sin(from))
	var/ex = round(reach * cos(onto))
	var/ey = round(reach * sin(onto))
	var/time = rand(ORBIT_SKY_ROCK_CROSS_MIN, ORBIT_SKY_ROCK_CROSS_MAX)
	if (midway)
		var/part = rand(10, 90) / 100
		sx = round(sx + (ex - sx) * part)
		sy = round(sy + (ey - sy) * part)
		time = max(10, round(time * (1 - part)))
	animate(src, pixel_x = sx, pixel_y = sy, time = 0)
	animate(pixel_x = ex, pixel_y = ey, time = time)
	next_cross = world.time + time + rand(0, ORBIT_SKY_ROCK_PAUSE_MAX)
	return time

/obj/screen/orbit_sky_rock_body
	name = ""
	icon = 'icons/obj/mining.dmi'
	icon_state = "boulder1"
	// On the sky's plane, so its master cuts it to open vacuum like the stars:
	// a vis_contents child at FLOAT_PLANE is not on its holder's plane.
	plane = PARALLAX_PLANE
	layer = 3.5
	vis_flags = VIS_INHERIT_PLANE | VIS_INHERIT_LAYER
	mouse_opacity = 0
	// The size it is drawn at.
	var/scale = 1
	// Deciseconds for one turn, and which way (1 or -1).
	var/spin_time = 600
	var/spin_way = 1

/obj/screen/orbit_sky_rock_body/New()
	..()
	icon_state = "boulder[rand(1, 4)]"
	scale = rand(ORBIT_SKY_ROCK_SCALE_MIN, ORBIT_SKY_ROCK_SCALE_MAX) / 10
	alpha = rand(210, 255)
	var/grey = rand(170, 230)
	color = rgb(grey, grey, grey)
	spin_time = rand(ORBIT_SKY_ROCK_SPIN_MIN, ORBIT_SKY_ROCK_SPIN_MAX)
	spin_way = prob(50) ? 1 : -1
	spin()

/// Returns the body's transform at a turn of angle degrees.
/obj/screen/orbit_sky_rock_body/proc/spin_matrix(angle)
	var/matrix/M = matrix()
	M.Scale(scale)
	if (angle)
		M.Turn(angle)
	return M

// Turns for ever, a third of a turn at a time so the client never takes a
// step for a flip.
/// Starts the body's endless spin on the client.
/obj/screen/orbit_sky_rock_body/proc/spin()
	transform = spin_matrix(0)
	var/step = spin_time / 3
	animate(src, transform = spin_matrix(120 * spin_way), time = step, loop = -1)
	animate(transform = spin_matrix(240 * spin_way), time = step)
	animate(transform = spin_matrix(0), time = step)

#undef ORBIT_SKY_ROCKS_MIN
#undef ORBIT_SKY_ROCKS_MAX
#undef ORBIT_SKY_ROCK_CROSS_MIN
#undef ORBIT_SKY_ROCK_CROSS_MAX
#undef ORBIT_SKY_ROCK_SPIN_MIN
#undef ORBIT_SKY_ROCK_SPIN_MAX
#undef ORBIT_SKY_ROCK_PAUSE_MAX
#undef ORBIT_SKY_ROCK_SCALE_MIN
#undef ORBIT_SKY_ROCK_SCALE_MAX
#undef ORBIT_SKY_ROCK_MARGIN
