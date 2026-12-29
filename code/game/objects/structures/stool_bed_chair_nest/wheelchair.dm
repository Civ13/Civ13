// Set only while the wheelchair moves its rider with the buckle link temporarily clear.
/mob/living/var/tmp/obj/structure/bed/chair/wheelchair/wheelchair_carrying

/obj/structure/bed/chair/wheelchair
	name = "wheelchair"
	desc = "You sit in this. Either by will or force."
	icon_state = "wheelchair"
	anchored = FALSE
	buckle_movable = TRUE

	var/driving = FALSE
	var/mob/living/pulling = null
	var/bloodiness
	var/next_sound = -1
	var/tmp/glaze_warn_at = 0
	var/tmp/next_glaze_step = 0

/obj/structure/bed/chair/wheelchair/persistence_runtime_var(key)
	return key == "glaze_warn_at" || key == "next_glaze_step" || ..()

/obj/structure/bed/chair/wheelchair/update_icon()
	overlays.Cut()
	var/image/frame = image(icon = icon, icon_state = "wheelchair_overlay", layer = MOB_LAYER + 1.0, dir = dir)
	overlays += frame

/obj/structure/bed/chair/wheelchair/set_dir()
	..()
	update_icon()

/obj/structure/bed/chair/wheelchair/after_load()
	. = ..()
	update_layer()
	update_icon()

/obj/structure/bed/chair/wheelchair/attackby(obj/item/weapon/W as obj, mob/user as mob)
	if (is_tool(W, TOOL_WRENCH) || istype(W,/obj/item/stack) || is_tool(W, TOOL_WIRECUTTER))
		return
	..()

/obj/structure/bed/chair/wheelchair/relaymove(mob/user, direction)

	if (!..(user, direction))
		return

	// Redundant check?
	if (user.stat || user.stunned || user.weakened || user.paralysis || user.lying || user.restrained())
		if (user==pulling)
			pulling = null
			user.pulledby = null
			to_chat(user, "<span class='warning'>You lost your grip!</span>")
		return
	if (buckled_mob && pulling && user == buckled_mob)
		if (pulling.stat || pulling.stunned || pulling.weakened || pulling.paralysis || pulling.lying || pulling.restrained())
			pulling.pulledby = null
			pulling = null
	if (user.pulling && (user == pulling))
		pulling = null
		user.pulledby = null
		return
	if (propelled)
		return
	if (pulling && (get_dist(src, pulling) > 1))
		pulling = null
		user.pulledby = null
		if (user==pulling)
			return
	if (pulling && (get_dir(loc, pulling.loc) == direction))
		to_chat(user, "<span class='warning'>You cannot go there.</span>")
		return
	if (pulling && buckled_mob && (buckled_mob == user))
		to_chat(user, "<span class='warning'>You cannot drive while being pushed.</span>")
		return
	if (world.time < next_glaze_step)
		return
	var/turf/glaze_target = get_step(loc, direction)
	if (glaze_target && vehicle_glaze_traction(glaze_target, FALSE) == "glaze")
		next_glaze_step = world.time + round(2 * vehicle_glaze_delay_mult(glaze_target, FALSE))
		if (world.time >= glaze_warn_at)
			glaze_warn_at = world.time + 80
			to_chat(user, SPAN_WARNING("The wheelchair's tyres slip on the black ice!"))

	// Let's roll
	driving = TRUE
	var/turf/T = null
	//--1---Move occupant---1--//
	if (buckled_mob)
		move_wheelchair_rider(buckled_mob, direction)
	//--2----Move driver----2--//
	if (pulling)
		T = pulling.loc
		if (get_dist(src, pulling) >= 1)
			step(pulling, get_dir(pulling.loc, loc))
	//--3--Move wheelchair--3--//
	step(src, direction)
	if (buckled_mob) // Make sure it stays beneath the occupant
		Move(buckled_mob.loc)
	set_dir(direction)
	if (pulling) // Driver
		if (pulling.loc == loc) // We moved onto the wheelchair? Revert!
			pulling.forceMove(T)
		else
			spawn(0)
			if (get_dist(src, pulling) > 1) // We are too far away? Losing control.
				pulling = null
				user.pulledby = null
			pulling.set_dir(get_dir(pulling, src)) // When everything is right, face the wheelchair
	if (bloodiness)
		create_track()
	driving = FALSE

/obj/structure/bed/chair/wheelchair/Move()
	var/oloc = loc
	..()
	if (oloc != loc)
		if (world.time > next_sound)
			playsound(get_turf(src), 'sound/effects/rollermove.ogg', 75, TRUE)
			next_sound = world.time + 10

	if (buckled_mob)
		var/mob/living/occupant = buckled_mob
		if (!driving)
			move_wheelchair_rider(occupant)
			if (occupant && (loc != occupant.loc))
				if (propelled)
					for (var/mob/O in storey_contents(loc, src))
						if (O != occupant)
							Bump(O)
				else
					unbuckle_mob()
			if (pulling && (get_dist(src, pulling) > 1))
				pulling.pulledby = null
				to_chat(pulling, "<span class='warning'>You lost your grip!</span>")
				pulling = null
		else
			if (occupant && (loc != occupant.loc))
				forceMove(occupant.loc) // Failsafe to make sure the wheelchair stays beneath the occupant after driving

/// Moves the seated occupant one step in direction while keeping them tied to the wheelchair. Returns the result of the step.
/obj/structure/bed/chair/wheelchair/proc/move_wheelchair_rider(mob/living/occupant, direction = 0)
	if (QDELETED(occupant) || occupant.buckled != src || occupant.wheelchair_carrying)
		return FALSE
	occupant.wheelchair_carrying = src
	SET_LAZY_ON(occupant, buckled, null)
	try
		if (direction)
			. = step(occupant, direction)
		else
			. = occupant.Move(loc)
	catch (var/exception/E)
		finish_wheelchair_rider_move(occupant)
		throw E
	finish_wheelchair_rider_move(occupant)

/// Restores the occupant's seat link after a wheelchair move finishes.
/obj/structure/bed/chair/wheelchair/proc/finish_wheelchair_rider_move(mob/living/occupant)
	if (QDELETED(occupant) || occupant.wheelchair_carrying != src)
		return
	occupant.wheelchair_carrying = null
	// Do not restore a seat that released its occupant or overwrite a transfer.
	if (!QDELETED(src) && buckled_mob == occupant && !occupant.buckled)
		SET_LAZY_ON(occupant, buckled, src)

/obj/structure/bed/chair/wheelchair/attack_hand(mob/living/user as mob)
	if (pulling)
		MouseDrop(usr)
	else
		user_unbuckle_mob(user)
	return

/obj/structure/bed/chair/wheelchair/Bump(atom/A)
	..()
	if (!buckled_mob)	return

	if (propelled || (pulling && (pulling.a_intent == I_HARM)))
		var/mob/living/occupant = unbuckle_mob()

		if (pulling && (pulling.a_intent == I_HARM))
			occupant.throw_at(A, 3, 3, pulling)
		else if (propelled)
			occupant.throw_at(A, 3, propelled)

		var/def_zone = ran_zone()
		var/blocked = occupant.run_armor_check(def_zone, HIT_BLUNT)
		occupant.throw_at(A, 3, propelled)
		occupant.apply_effect(6, STUN, blocked)
		occupant.apply_effect(6, WEAKEN, blocked)
		occupant.apply_effect(6, STUTTER, blocked)
		occupant.apply_damage(10, BRUTE, def_zone)
		playsound(loc, 'sound/weapons/punch1.ogg', 50, TRUE, -1)
		if (istype(A, /mob/living))
			var/mob/living/victim = A
			def_zone = ran_zone()
			blocked = victim.run_armor_check(def_zone, HIT_BLUNT)
			victim.apply_effect(6, STUN, blocked)
			victim.apply_effect(6, WEAKEN, blocked)
			victim.apply_effect(6, STUTTER, blocked)
			victim.apply_damage(10, BRUTE, def_zone)
		if (pulling)
			occupant.visible_message("<span class='danger'>[pulling] has thrusted \the [name] into \the [A], throwing \the [occupant] out of it!</span>")

			pulling.append_attack_log("\[[time_stamp()]\]<font color='red'> Crashed [occupant.name]'s ([occupant.ckey]) [name] into \a [A]</font>")
			occupant.append_attack_log("\[[time_stamp()]\]<font color='orange'> Thrusted into \a [A] by [pulling.name] ([pulling.ckey]) with \the [name]</font>")
			msg_admin_attack("[pulling.name] ([pulling.ckey]) has thrusted [occupant.name]'s ([occupant.ckey]) [name] into \a [A] (<A HREF='?_src_=holder;adminplayerobservecoodjump=1;X=[pulling.x];Y=[pulling.y];Z=[pulling.z]'>JMP</a>)", pulling.ckey, occupant.ckey)
		else
			occupant.visible_message("<span class='danger'>[occupant] crashed into \the [A]!</span>")

/// Leaves a blood track decal behind the wheelchair.
/obj/structure/bed/chair/wheelchair/proc/create_track()
	var/obj/effect/decal/cleanable/blood/tracks/B = new(loc)
	var/newdir = get_dir(get_step(loc, dir), loc)
	if (newdir == dir)
		B.set_dir(newdir)
	else
		newdir = newdir | dir
		if (newdir == 3)
			newdir = TRUE
		else if (newdir == 12)
			newdir = 4
		B.set_dir(newdir)
	bloodiness--

/obj/structure/bed/chair/wheelchair/buckle_mob(mob/M as mob, mob/user as mob)
	if (M == pulling)
		pulling = null
		usr.pulledby = null
	..()
