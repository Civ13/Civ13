
//with ball, pressing C (previously Z)
/// Passes the football to a nearby teammate.
/mob/living/human/proc/football_pass()
	var/mob/living/human/NEAR = null
	for (var/mob/living/human/PNEAR in range(1,src))
		if (storey_out_of_reach(src, PNEAR))
			continue
		if (!NEAR && PNEAR != src && PNEAR.civilization == src.civilization)
			NEAR = PNEAR
			break
	if (!NEAR)
		for (var/mob/living/human/PNEAR in range(2,src))
			if (storey_out_of_reach(src, PNEAR))
				continue
			if (!NEAR && PNEAR != src && PNEAR.civilization == src.civilization)
				NEAR = PNEAR
				break
		if (!NEAR)
			for (var/mob/living/human/PNEAR in range(3,src))
				if (storey_out_of_reach(src, PNEAR))
					continue
				if (!NEAR && PNEAR != src && PNEAR.civilization == src.civilization)
					NEAR = PNEAR
					break
	if (NEAR)
		var/obj/item/football/FB = src.football
		src.do_attack_animation(src.football)
		SET_WEAK(football, null)
		SET_WEAK_ON(FB, owner, null)
		SET_WEAK_ON(FB, last_owner, src)
		FB.throw_at(NEAR, FB.throw_range, FB.throw_speed, src)
		src.do_attack_animation(get_step(src,src.dir))
		limb_act("kick")
		playsound(loc, 'sound/effects/football_kick.ogg', 100, 1)
		visible_message("[src] passes \the [FB] to [NEAR].")
		leisure_football(src, NEAR)
		return
//with ball, pressing Z (targeted at mouse position)
/// Kicks the held football, towards A if given, when wearing football shoes.
/mob/living/human/proc/football_shoot(atom/A = null)
	if (istype(shoes, /obj/item/clothing/shoes/football))
		if (football)
			var/obj/item/football/FB = football
			src.do_attack_animation(football)
			SET_WEAK_ON(FB, last_owner, src)
			if (A)
				FB.throw_at(A, FB.throw_range, FB.throw_speed, src)
			else
				football_shoot_target(FB)
			SET_WEAK_ON(FB, owner, null)
			SET_WEAK(football, null)
			do_attack_animation(get_step(src,src.dir))
			limb_act("kick")
			playsound(loc, 'sound/effects/football_kick.ogg', 100, 1)
			visible_message("[src] kicks \the [FB.name].")
			return
/// Kicks football FB towards the turf under the mouse cursor.
/mob/living/human/proc/football_shoot_target(obj/item/football/FB)
	if (!FB)
		return
	var/turf/tgt = null
	if (client && client.free_view && client.mouse_x)
		// Their view is turned or tilted: go by the tile the client has under the pointer.
		tgt = locate(client.mouse_x, client.mouse_y, z)
	else if(src.client && src.client.mouse_screen_x && src.client.mouse_screen_y)
		var/atom/eye = src.client.eye
		var/list/view_size = getviewsize(src.client.view)
		var/tgt_x = eye.x + (src.client.mouse_screen_x - (round(view_size[1] / 2) + 1))
		var/tgt_y = eye.y + (src.client.mouse_screen_y - (round(view_size[2] / 2) + 1))
		tgt = locate(tgt_x, tgt_y, eye.z)

	if (tgt && FB)
		FB.throw_at(tgt, FB.throw_range, FB.throw_speed, src)

//no ball, pressing Z
/// Tackles an opposing player in front, costing stamina, to win the ball.
/mob/living/human/proc/football_tackle()
	if (!football && shoes && istype(shoes, /obj/item/clothing/shoes/football) && src.stats["stamina"][1] >= 15) //proceed to tackle whoever is in front
		stats["stamina"][1] = max(stats["stamina"][1] - 15, 0)
		src.do_attack_animation(get_step(src,dir))
		Weaken(1)
		for (var/mob/living/human/HM in storey_contents(get_step(src, src.dir), src))
			if (HM.civilization != src.civilization) //no tackling on same team
				if (prob(60))
					visible_message("<font color='red'>[src] tackles [HM]!</font>")
					playsound(loc, 'sound/weapons/punch1.ogg', 50, 1)
					do_attack_animation(get_step(src,src.dir))
					HM.Weaken(1)
					if (HM.football)
						SET_WEAK_ON(HM.football, last_owner, HM)
						SET_WEAK_ON(HM.football, owner, null)
						HM.football.throw_at(get_step(HM.loc,HM.dir), 1, 1, HM)
						SET_WEAK_ON(HM, football, null)
					return
				else
					visible_message("<font color='yellow'>[src] tries to tackle [HM] but fails!</font>")
					playsound(loc, 'sound/weapons/punchmiss.ogg', 50, 1)
				return
//no ball, pressing C
/// Presses a nearby opposing player, or A, who holds the ball to try to win it.
/mob/living/human/proc/football_pressure(mob/living/human/A = null)
	if (!A)
		var/mob/living/human/NEAR = null
		for (var/mob/living/human/PNEAR in range(1,src))
			if (storey_out_of_reach(src, PNEAR))
				continue
			if (!NEAR && PNEAR != src && PNEAR.civilization != src.civilization)
				if (PNEAR.football)
					NEAR = PNEAR
					break
		if (NEAR)
			A = NEAR
		else
			return
	if (istype(shoes, /obj/item/clothing/shoes/football))
		if (!football && ishuman(A) && within_reach(src, A)) //if we dont have the ball, try to apply pressure and take the ball without tackling
			if (A.civilization != src.civilization && src.stats["stamina"][1] >= 7) //no pressure on same team
				src.setClickCooldown(10)
				src.stats["stamina"][1] = max(src.stats["stamina"][1] - 7, 0)
				src.do_attack_animation(A)
				var/obj/item/football/opponent_has_ball = null
				if (A.football)
					opponent_has_ball = A.football
				if (prob(35) && opponent_has_ball)
					src.visible_message("<font color='red'>[src] takes the ball from [A]!</font>")
					playsound(src.loc, 'sound/weapons/punch1.ogg', 50, 1)
					SET_WEAK_ON(A, football, null)
					SET_WEAK_ON(opponent_has_ball, last_owner, src)
					SET_WEAK_ON(opponent_has_ball, owner, src)
					SET_WEAK(football, opponent_has_ball)
					opponent_has_ball.forceMove(src.loc)
				else
					src.visible_message("<font color='yellow'>[src] pressures [A]!</font>")
					src.do_attack_animation(A)
					playsound(src.loc, 'sound/weapons/punchmiss.ogg', 50, 1)
				return

//no ball, goalkeeper, pressing Z
/// Lets a goalkeeper in their goal area pick up a nearby football.
/mob/living/human/proc/football_gk_pickup()
	if (!src.football && src.shoes && istype(src.shoes, /obj/item/clothing/shoes/football) && src.stats["stamina"][1] >= 15) //proceed
		var/area/A = get_area(src.loc)
		if (istype(A, /area/caribbean/football/blue/goalkeeper) || istype(A, /area/caribbean/football/red/goalkeeper))
			for(var/obj/item/football/FB in range(1,src))
				if (!storey_out_of_reach(src, FB) && (!FB.owner || FB.owner == src || src.football == FB) && isturf(FB.loc) && !FB.in_net)
					if (!src.put_in_active_hand(FB) || FB.loc != src)
						return // lying down or a full hand: no catch (#6292)
					FB.pickup(src)
					SET_WEAK(football, null)
					SET_WEAK_ON(FB, owner, null)
					visible_message("<font color='yellow'>[src] picks up the ball!</font>")
					return

//handle hit by ball
/// Handles a football FB hitting this human, which a goalkeeper in their area can catch.
/mob/living/human/proc/football_hitby(obj/item/football/FB)
	if (istype(FB, /obj/item/football) && !FB.in_net)
		if (!src.football)
			if (gloves && istype(gloves, /obj/item/clothing/gloves/goalkeeper))
				var/area/A = get_area(src.loc)
				if (istype(A, /area/caribbean/football/blue/goalkeeper) || istype(A, /area/caribbean/football/red/goalkeeper))
					if (!src.put_in_active_hand(FB) || FB.loc != src)
						return // lying down or a full hand: the ball is not caught (#6292)
					visible_message("<font color='yellow'>[src] blocks and picks up the ball!</font>")
					if (FB.owner)
						SET_WEAK_ON(FB.owner, football, null)
						SET_WEAK_ON(FB, owner, null)
					SET_WEAK_ON(FB, last_owner, src)
					FB.pickup(src)
					src.do_attack_animation(get_step(loc,src.dir))
					return
			else
				SET_WEAK(football, FB)
				SET_WEAK_ON(FB, owner, src)
				SET_WEAK_ON(FB, last_owner, src)
				FB.update_movement()

//bumping into people in football mode
/// Takes possession of a football AM that this human runs into.
/mob/living/human/proc/football_bump(atom/movable/AM)
	if (istype(AM, /obj/item/football))
		var/obj/item/football/FB = AM
		if (!FB.owner && !src.football && !FB.in_net)
			SET_WEAK_ON(FB, owner, src)
			SET_WEAK_ON(FB, last_owner, src)
			SET_WEAK(football, FB)
			FB.update_movement()
	else if (istype(AM, /mob/living/human))
		var/mob/living/human/HM = AM
		if (HM.civilization != src.civilization && (HM.dir == OPPOSITE_DIR(src.dir) || findtext(HM.original_job_title, "goalkeeper") || findtext(src.original_job_title, "goalkeeper")))
			if (src.football)
				SET_WEAK_ON(src.football, last_owner, src)
				SET_WEAK_ON(src.football, owner, null)
				SET_WEAK(football, null)
				visible_message("[src] bumps into [HM] and loses control of the ball!")
			else if (HM.football)
				SET_WEAK_ON(HM.football, last_owner, HM)
				SET_WEAK_ON(HM.football, owner, null)
				SET_WEAK_ON(HM, football, null)
				visible_message("[HM] bumps into [src] and loses control of the ball!")
