/obj/structure/window
	name = "window"
	desc = "A window."
	icon = 'icons/obj/windows.dmi'
	density = TRUE
	w_class = ITEM_SIZE_NORMAL

	layer = 3.2//Just above doors
	anchored = 1.0
	flags = ON_BORDER
	maxhealth = 14.0
	var/maximal_heat = T0C + 100 		// Maximal heat before this window begins taking damage from fire
	var/damage_per_fire_tick = 2.0 		// Amount of damage per fire tick. Regular windows are not fireproof so they might as well break quickly.
	var/ini_dir = null
	var/state = 2
	var/reinf = FALSE
	var/basestate
	var/glasstype = null // Set this in subtypes. Null is assumed strange or otherwise impossible to dismantle, such as for shuttle glass.
	var/silicate = FALSE // number of units of silicate
	not_movable = FALSE
	not_disassemblable = FALSE
	var/glassed = FALSE
/obj/structure/window/examine(mob/user)
	. = ..(user)
	if (istype(src, /obj/structure/window/barrier))
		return
	if (health == maxhealth)
		to_chat(user, "<span class='notice'>It looks fully intact.</span>")
	else
		var/perc = health / maxhealth
		if (perc > 0.75)
			to_chat(user, "<span class='notice'>It has a few cracks.</span>")
		else if (perc > 0.5)
			to_chat(user, "<span class='warning'>It looks slightly damaged.</span>")
		else if (perc > 0.25)
			to_chat(user, "<span class='warning'>It looks moderately damaged.</span>")
		else
			to_chat(user, "<span class='danger'>It looks heavily damaged.</span>")
	if (silicate)
		if (silicate < 30)
			to_chat(user, "<span class='notice'>It has a thin layer of silicate.</span>")
		else if (silicate < 70)
			to_chat(user, "<span class='notice'>It is covered in silicate.</span>")
		else
			to_chat(user, "<span class='notice'>There is a thick layer of silicate covering it.</span>")

/// Reduces the window's health by damage, adjusted for silicate coating, shattering it at zero.
/obj/structure/window/proc/take_damage(var/damage = 0,  var/sound_effect = TRUE)
	var/initialhealth = health

	if (silicate)
		damage = damage * (1 - silicate / 200)

	health = max(0, health - damage)

	if (health <= 0)
		shatter()
	else
		if (sound_effect)
			playsound(loc, 'sound/effects/Glasshit.ogg', 100, TRUE)
		if (health < maxhealth / 4 && initialhealth >= maxhealth / 4)
			visible_message("[src] looks like it's about to shatter!" )
		else if (health < maxhealth / 2 && initialhealth >= maxhealth / 2)
			visible_message("[src] looks seriously damaged!" )
		else if (health < maxhealth * 3/4 && initialhealth >= maxhealth * 3/4)
			visible_message("Cracks begin to appear in [src]!" )
	return

/// Repairs the window or adds silicate reinforcement using amount.
/obj/structure/window/proc/apply_silicate(var/amount)
	if (health < maxhealth) // Mend the damage
		health = min(health + amount * 3, maxhealth)
		if (health == maxhealth)
			visible_message("[src] looks fully repaired." )
	else // Reinforce
		silicate = min(silicate + amount, 100)
		updateSilicate()

/// Updates the overlay showing the window's silicate coating.
/obj/structure/window/proc/updateSilicate()
	if (overlays)
		overlays.Cut()

	var/image/img = image(icon, icon_state)
	img.color = "#ffffff"
	img.alpha = silicate * 255 / 100
	overlays += img

/// Shatters the window, dropping shards, with a message if display_message is set.
/obj/structure/window/proc/shatter(var/display_message = TRUE)
	outbreak_breach(src)
	playsound(get_turf(src), "shatter", 70, TRUE)
	if (display_message)
		visible_message("<span class = 'warning'>[src] shatters!</span>")
		drop_shard()
	if (glassed)
		var/obj/structure/window_frame/frame = null
		if (istype(src, /obj/structure/window/classic/shoji))
			frame = new/obj/structure/window_frame/shoji(loc)
		else if (istype(src, /obj/structure/window/classic/metal))
			frame = new/obj/structure/window_frame/metal(loc)
			if (streamed_ground)
				frame.jagged = TRUE // outbreak/homes.dm
		else if (istype(src, /obj/structure/window/classic/portholefull))
			frame = new/obj/structure/window_frame/portholefull(loc)
		else if (istype(src, /obj/structure/window/classic/medieval))
			frame = new/obj/structure/window_frame/medieval(loc)
		else if (istype(src, /obj/structure/window/classic/oriental))
			frame = new/obj/structure/window_frame/oriental(loc)
		else if (istype(src, /obj/structure/window/classic/bamboo))
			frame = new/obj/structure/window_frame/bamboo(loc)
		else if (istype(src, /obj/structure/window/classic/clay))
			frame = new/obj/structure/window_frame/clay(loc)
		else if (istype(src, /obj/structure/window/classic/redearth))
			frame = new/obj/structure/window_frame/redearth(loc)
		else if (istype(src, /obj/structure/window/classic/villa))
			frame = new/obj/structure/window_frame/villa(loc)
		else if (istype(src, /obj/structure/window/classic/villafull))
			frame = new/obj/structure/window_frame/villafull(loc)
		else if (istype(src, /obj/structure/window/classic/brick))
			frame = new/obj/structure/window_frame/brick(loc)
		else if (istype(src, /obj/structure/window/classic/brickfull))
			frame = new/obj/structure/window_frame/brickfull(loc)
		else if (istype(src, /obj/structure/window/classic/stone))
			frame = new/obj/structure/window_frame/stone(loc)
		else if (istype(src, /obj/structure/window/classic/stonefull))
			frame = new/obj/structure/window_frame/stonefull(loc)
		else if (istype(src, /obj/structure/window/classic/marble))
			frame = new/obj/structure/window_frame/marble(loc)
		else if (istype(src, /obj/structure/window/classic/marblefull))
			frame = new/obj/structure/window_frame/marblefull(loc)
		else if (istype(src, /obj/structure/window/classic/sandstone))
			frame = new/obj/structure/window_frame/sandstone(loc)
		else if (istype(src, /obj/structure/window/classic/sandstonefull))
			frame = new/obj/structure/window_frame/sandstonefull(loc)
		else if (istype(src, /obj/structure/window/classic/redsandstone))
			frame = new/obj/structure/window_frame/redsandstone(loc)
		else if (istype(src, /obj/structure/window/classic/redsandstonefull))
			frame = new/obj/structure/window_frame/redsandstonefull(loc)
		else if (istype(src, /obj/structure/window/classic/sumerian))
			frame = new/obj/structure/window_frame/sumerian(loc)
		else if (istype(src, /obj/structure/window/classic/abashiri))
			frame = new/obj/structure/window_frame/abashiri(loc)
		else
			frame = new/obj/structure/window_frame(loc)
		leave_behind(frame)
	qdel(src)
	return

/// Drops a shard on the floor beside the window: in its own tile it would lie inside the wall.
/obj/structure/window/proc/drop_shard()
	var/list/beside = list()
	for (var/way in cardinal)
		var/turf/T = get_step(src, way)
		if (!T)
			continue
		var/obj/structure/loft/floor = storey_fitting ? loft_at(T, storey_fitting) : null
		if (storey_fitting ? !floor || floor.blocks : T.density)
			continue
		var/blocked = FALSE
		for (var/obj/O in storey_contents_at(T, storey_fitting))
			if ((O.density && !storey_fitting) || istype(O, /obj/structure/window) || istype(O, /obj/structure/window_frame))
				blocked = TRUE
				break
		if (!blocked)
			beside += T
	var/obj/item/weapon/material/shard/glass/G = new(beside.len ? pick(beside) : loc)
	leave_behind(G)

/// Puts O, left on the tile when this window broke, on the storey the window was built on.
/obj/structure/window/proc/leave_behind(obj/O)
	if (storey_fitting)
		storey_put_new(O, storey_fitting) // storey_world_queries.dm

/obj/structure/window/bullet_act(var/obj/item/projectile/Proj)

	var/proj_damage = Proj.get_structure_damage()
	if (!proj_damage) return

	..()
	take_damage(proj_damage)
	return


/obj/structure/window/ex_act(severity)
	switch(severity)
		if (1.0)
			qdel(src)
			return
		if (2.0)
			shatter(0)
			return
		if (3.0)
			if (prob(50))
				shatter(0)
				return

//TODO: Make full windows a separate type of window.
//Once a full window, it will always be a full window, so there's no point
//having the same type for both.
/// Returns TRUE when the window covers the whole tile.
/obj/structure/window/proc/is_full_window()
	return (dir == SOUTHWEST || dir == SOUTHEAST || dir == NORTHWEST || dir == NORTHEAST)

/obj/structure/window/fills_tile()
	return is_full_window() || ..()

/obj/structure/window/CanPass(atom/movable/mover, turf/target, height=0, air_group=0)
	if (istype(mover) && mover.checkpass(PASSGLASS))
		return TRUE
	if (is_full_window())
		return FALSE	//full tile window, you can't move into it!
	if (get_dir(loc, target) & dir)
		return !density
	else
		return TRUE

/obj/structure/window/CheckExit(atom/movable/O as mob|obj, target as turf, exit_direction = null)
	if (istype(O, /obj/structure/drone))
		var/obj/structure/drone/D = O
		if (D.flying)
			return TRUE
	for(var/obj/covers/repairedfloor/rope/R in loc)
		return TRUE
	if (istype(O) && O.checkpass(PASSGLASS))
		return TRUE
	if ((isnull(exit_direction) ? get_dir(O.loc, target) : exit_direction) == dir)
		return FALSE
	return TRUE

/obj/structure/window/hitby(AM as mob|obj)
	..()
	visible_message("<span class='danger'>[src] was hit by [AM].</span>")
	var/tforce = FALSE
	if (ismob(AM))
		tforce = 40
	else if (isobj(AM))
		var/obj/item/I = AM
		tforce = I.throwforce
	if (reinf) tforce *= 0.25
	if (health - tforce <= 7 && !reinf)
		set_anchored(FALSE)
		shove_step(src, get_dir(AM, src))
	take_damage(tforce)

/obj/structure/window/attack_hand(mob/user as mob)
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)

	if (usr.a_intent == I_HARM)

		playsound(loc, 'sound/effects/glassknock.ogg', 80, TRUE)
		user.do_attack_animation(src)
		user.visible_message("<span class='danger'>\The [usr] bangs against \the [src]!</span>",
							"<span class='danger'>You bang against \the [src]!</span>",
							"You hear a banging sound.")
	else
		if (ishuman(user))
			var/mob/living/human/H = user
			H.limb_act("knock")
		playsound(loc, 'sound/effects/glassknock.ogg', 80, TRUE)
		user.visible_message("[usr.name] knocks on \the [name].",
							"You knock on \the [name].",
							"You hear a knocking sound.")
	return

/obj/structure/window/attack_generic(var/mob/user, var/damage)
	if (istype(user))
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		user.do_attack_animation(src)
	if (!damage)
		return
	if (damage >= 10)
		user.visible_message("<span class='danger'>[user] smashes into \the [src]!</span>")
		take_damage(damage)
	else
		user.visible_message("<span class='notice'>\The [user] bonks \the [src] harmlessly.</span>")
	return TRUE


/obj/structure/window/kick_act(var/mob/living/human/user)
	if(!..())
		return
	user.stats["stamina"][1] = max(user.stats["stamina"][1] - rand(10,15), 0)
	visible_message("<span class='danger'>[user] kicks the [src]!</span>")
	take_damage(rand(5,10))

/obj/structure/window/attackby(obj/item/W as obj, mob/user as mob)
	if (!istype(W)) return//I really wish I did not need this
	if (board_up(src, W, user)) // boards.dm
		return
	if (istype(W, /obj/item/weapon/grab) && within_reach(src, user))
		var/obj/item/weapon/grab/G = W
		if (istype(G.affecting,/mob/living))
			var/mob/living/M = G.affecting
			var/state = G.state
			qdel(W)	//gotta delete it here because if window breaks, it won't get deleted
			switch (state)
				if (1)
					M.visible_message("<span class='warning'>[user] slams [M] against \the [src]!</span>")
					M.apply_damage(7)
					hit(10)
				if (2)
					M.visible_message("<span class='danger'>[user] bashes [M] against \the [src]!</span>")
					if (prob(50))
						M.Weaken(1)
					M.apply_damage(10)
					hit(25)
				if (3)
					M.visible_message("<span class='danger'><big>[user] crushes [M] against \the [src]!</big></span>")
					M.Weaken(5)
					M.apply_damage(20)
					hit(50)
			return

	if (W.flags & NOBLUDGEON) return

	if (is_tool(W, TOOL_WRENCH))
		if (reinf && state >= 1)
			state = 3 - state
			update_nearby_icons()
			playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
			to_chat(user, (state == TRUE ? "<span class='notice'>You have unfastened the window from the frame.</span>" : "<span class='notice'>You have fastened the window to the frame.</span>"))
		else if (reinf && state == FALSE)
			set_anchored(!anchored)
			playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
			to_chat(user, (anchored ? "<span class='notice'>You have fastened the frame to the floor.</span>" : "<span class='notice'>You have unfastened the frame from the floor.</span>"))
		else if (!reinf)
			set_anchored(!anchored)
			playsound(loc, 'sound/items/Screwdriver.ogg', 75, TRUE)
			to_chat(user, (anchored ? "<span class='notice'>You have fastened the window to the floor.</span>" : "<span class='notice'>You have unfastened the window.</span>"))
	else if (is_tool(W, TOOL_CROWBAR) && reinf && state <= 1)
		state = TRUE - state
		playsound(loc, 'sound/items/Crowbar.ogg', 75, TRUE)
		to_chat(user, (state ? "<span class='notice'>You have pried the window into the frame.</span>" : "<span class='notice'>You have pried the window out of the frame.</span>"))
	else if (is_tool(W, TOOL_HAMMER) && !anchored && (!state || !reinf))
		if (!glasstype)
			to_chat(user, "<span class='notice'>You're not sure how to dismantle \the [src] properly.</span>")
		else
			playsound(loc, 'sound/items/Ratchet.ogg', 75, TRUE)
			visible_message("<span class='notice'>[user] dismantles \the [src].</span>")
			if (dir == SOUTHWEST)
				var/obj/item/stack/material/mats = new glasstype(loc)
				mats.amount = is_fulltile() ? 4 : 2
			else
				new glasstype(loc)
			qdel(src)
	else
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		if (W.damtype == BRUTE || W.damtype == BURN)
			user.do_attack_animation(src)
			hit(W.force)
			if (health <= 7)
				set_anchored(FALSE)
				step(src, get_dir(user, src))
		else
			playsound(loc, 'sound/effects/Glasshit.ogg', 75, TRUE)
		..()
	return

/// Applies damage to the window, halved if reinforced.
/obj/structure/window/proc/hit(var/damage, var/sound_effect = TRUE)
	if (reinf) damage *= 0.5
	take_damage(damage)
	return


/// Verb that rotates the window 90 degrees clockwise.
/obj/structure/window/proc/rotate_right()
	set name = "Rotate Right"
	set category = null
	set src in oview(1)

	return rotate_window(usr, 90)

/// Verb that rotates the window 90 degrees counterclockwise.
/obj/structure/window/proc/rotate_left()
	set name = "Rotate Left"
	set category = null
	set src in oview(1)

	return rotate_window(usr, -90)

/// Rotates the window by angle for user if it is not anchored. Returns FALSE when it cannot.
/obj/structure/window/proc/rotate_window(mob/user, angle)
	if (user.incapacitated())
		return FALSE

	if (anchored)
		to_chat(user, "It is fastened to the floor therefore you can't rotate it!")
		return FALSE

	set_dir(turn(dir, angle))
	updateSilicate()
	return

/obj/structure/window/New(Loc, start_dir=null, constructed=0)
	..()

	//player-constructed windows
	if (constructed)
		set_anchored(FALSE)

	if (start_dir)
		set_dir(start_dir)

	health = maxhealth

	ini_dir = dir

	if (!ground_placing)
		update_nearby_icons()
		if (isturf(loc))
			free_views_window_changed(loc)
	else if (!is_fulltile() && basestate)
		icon_state = "[basestate]"

/obj/structure/window/Destroy()
	if (density)
		power_point_barrier_changed(get_turf(src))
	density = FALSE
	var/turf/stood = isturf(loc) ? loc : null
	loc = null
	..()
	free_views_window_changed(stood)


/obj/structure/window/Move()
	var/ini_dir = dir

	..()
	set_dir(ini_dir)


//checks if this window is a full-tile one
/// Returns TRUE when the window covers a full tile, judged by its direction.
/obj/structure/window/proc/is_fulltile()
	if (dir & (dir - 1))
		return TRUE
	return FALSE

/// Sets whether the window is anchored and refreshes its verbs and neighbours.
/obj/structure/window/proc/set_anchored(var/new_anchored)
	if (anchored == new_anchored)
		return
	anchored = new_anchored
	update_verbs()
	update_nearby_icons()

//This proc is used to update the icons of nearby windows.
/// Updates the icons of this window and nearby windows.
/obj/structure/window/proc/update_nearby_icons()
	update_icon()
	for (var/obj/structure/window/W in orange(src, TRUE))
		W.update_icon()

//Updates the availabiliy of the rotation verbs
/// Adds or removes the rotate verbs depending on whether the window is anchored.
/obj/structure/window/proc/update_verbs()
	if (anchored)
		verbs -= /obj/structure/window/proc/rotate_left
		verbs -= /obj/structure/window/proc/rotate_right
	else
		verbs += /obj/structure/window/proc/rotate_left
		verbs += /obj/structure/window/proc/rotate_right

//merges adjacent full-tile windows into one (blatant ripoff from game/smoothwall.dm)
/obj/structure/window/update_icon()
	//A little cludge here, since I don't know how it will work with slim windows. Most likely VERY wrong.
	//this way it will only update full-tile ones
	overlays.Cut()
	if (!is_fulltile())
		icon_state = "[basestate]"
		return
	var/list/dirs = list()
	if (anchored)
		for (var/obj/structure/window/W in orange(src,1))
			if (W.anchored && W.density && W.type == type && W.is_fulltile()) //Only counts anchored, not-destroyed fill-tile windows.
				dirs += get_dir(src, W)

/*	var/list/connections = dirs_to_corner_states(dirs)

	icon_state = ""
	for (var/i = TRUE to 4)
		var/image/I = image(icon, "[basestate][connections[i]]", dir = TRUE<<(i-1))
		overlays += I
*/
	return

/obj/structure/window/fire_act(temperature)
	if (prob((temperature/500) * 70))
		shatter()

/obj/structure/window_frame
	desc = "A window frame."
	icon_state = "windownew_frame"
	layer = MOB_LAYER + 0.01
	anchored = TRUE
	health = 20
	flammable = TRUE
	not_movable = FALSE
	not_disassemblable = FALSE
	var/stucco_window = TRUE
	icon = 'icons/obj/windows.dmi'
/obj/structure/window_frame/abashiri
	icon_state = "abashiri0"
	var/base_icon_state = "abashiri"
	var/adjusts = TRUE
	mergewith = list(/obj/structure/window/classic/abashiri,/obj/structure/window_frame/abashiri,/turf/wall/abashiri,/obj/covers/wood_wall/abashiri)
/obj/structure/window_frame/abashiri/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, src:adjusts, src:base_icon_state, update_self, update_others)
/obj/structure/window_frame/abashiri/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
/obj/structure/window_frame/abashiri/update_icon()
	..()
	check_relatives(1,1)
/obj/structure/window_frame/abashiri/New()
	..()
	check_relatives(1,1)

/obj/structure/window_frame/abashiri/Destroy()
	check_relatives(0,1)
	..()


/obj/structure/window_frame/medieval
	icon_state = "medieval0"
	var/base_icon_state = "medieval"
	var/adjusts = TRUE
	mergewith = list(/obj/structure/window/classic/medieval,/obj/structure/window_frame/medieval,/obj/covers/wood_wall/medieval)
/obj/structure/window_frame/medieval/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, src:adjusts, src:base_icon_state, update_self, update_others)
/obj/structure/window_frame/medieval/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
/obj/structure/window_frame/medieval/update_icon()
	..()
	check_relatives(1,1)
/obj/structure/window_frame/medieval/New()
	..()
	check_relatives(1,1)

/obj/structure/window_frame/medieval/Destroy()
	check_relatives(0,1)
	..()

/obj/structure/window_frame/shoji
	icon_state = "shoji_windownew_frame"
	name = "shoji window frame"
	desc = "A good old window frame, only japanese-style."
	stucco_window = FALSE

/obj/structure/window_frame/metal
	icon_state = "windowmetal_frame"
	health = 500
	flammable = FALSE
	stucco_window = FALSE

//obj/structure/window_frame/ruinedbars
//	icon_state = "ruinedbars"
//	health = 500
//	flammable = FALSE
//	stucco_window = FALSE

/obj/structure/window_frame/portholefull
	icon_state = "metal_porthole_fullframe"
	name = "full metal porthole frame"
	desc = "A large metal porthole with an empty space for glass."
	health = 500
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/medieval_old
	icon_state = "medieval_windownew_frame"
	name = "medieval window frame"
	desc = "A dark ages window, minus the window."
	stucco_window = FALSE

/obj/structure/window_frame/oriental
	icon_state = "oriental_windownew_frame"
	name = "oriental window frame"
	desc = "An east-oriental style window, minus the window."
	stucco_window = FALSE

/obj/structure/window_frame/bamboo
	icon_state = "bamboo_windownew_frame"
	name = "bamboo window frame"
	desc = "A frame for a window, made of bamboo."
	stucco_window = FALSE

/obj/structure/window_frame/clay
	icon_state = "clay_windownew_frame"
	name = "clay window frame"
	desc = "An empty hole within the clay wall with no glass."
	health = 80
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/redearth
	icon_state = "red_earthwindownew_frame"
	name = "red earthen window frame"
	desc = "An empty three panelled red earthen window frame with no glass."
	health = 120
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/villa
	icon_state = "villa_windownew_frame"
	name = "villa window frame"
	desc = "An elegant roman villa window frame."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/villafull
	icon_state = "villa_windownew_fullframe"
	name = "villa full window frame"
	desc = "An elegant large roman villa window frame."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/brick
	icon_state = "brick_windownew_frame"
	name = "brick window frame"
	desc = "A frame for a window, made of bricks."
	health = 200
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/brickfull
	icon_state = "brick_windownew_fullframe"
	name = "full brick window frame"
	desc = "A frame for a full window, made of bricks."
	health = 200
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/stone
	icon_state = "stone_windownew_frame"
	name = "stone window frame"
	desc = "Stone carved to support a few panes of glass."
	health = 250
	flammable = FALSE
	stucco_window = TRUE

/obj/structure/window_frame/stonefull
	icon_state = "stone_windownew_fullframe"
	name = "full stone window frame"
	desc = "Stone carved to support a large window's worth of glass."
	health = 250
	flammable = FALSE
	stucco_window = TRUE

/obj/structure/window_frame/marble
	icon_state = "marble_windownew_frame"
	name = "marble window frame"
	desc = "marble carved to support a few panes of glass."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/marblefull
	icon_state = "marble_windownew_fullframe"
	name = "full stone window frame"
	desc = "Marble carved to support a large window's worth of glass."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/sandstone
	icon_state = "sandstone_windownew_frame"
	name = "sandstone window frame"
	desc = "Sandstone carved to support some glass.."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/sandstonefull
	icon_state = "sandstone_windownew_fullframe"
	name = "sandstone window frame"
	desc = "Sandstone carved to support a large window's worth of glass.."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/redsandstone
	icon_state = "redsandstonewindow_small"
	name = "red sandstone window frame"
	desc = "Red sandstone carved to support some glass.."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/redsandstonefull
	icon_state = "redsandstone_windownew_fullframe"
	name = "red sandstone window frame"
	desc = "Red sandstone carved to support a large window's worth of glass.."
	health = 250
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/sumerian
	icon_state = "sumerian_windownew_frame"
	name = "sumerian window frame"
	desc = "A sumerian window made of clay, can hold glass."
	health = 150
	flammable = FALSE
	stucco_window = FALSE

/obj/structure/window_frame/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/canvas/stained_glass)) // stained_glass.dm
		stained_glass_fit(W, src, user)
		return
	if (istype(W, /obj/item/weapon/hammer) && !not_disassemblable && user.a_intent != I_HARM)
		return ..()
	if (board_up(src, W, user) || clear_glass(W, user)) // boards.dm, outbreak/homes.dm
		return
	if (istype(W, /obj/item/weapon/stucco/generic) && (stucco_window))
		if (!istype(src, /obj/structure/window_frame/stonefull) && !istype(src, /obj/structure/window_frame/stone))
			to_chat(user, "You start adding stucco to the wood window frame...")
			if (do_after(user, 20, src))
				to_chat(user, "You finish adding stucco to the wood window frame, rendering over it.")
				new /obj/structure/window_frame/redearth(loc)
				qdel(W)
				qdel(src)
	if (istype(W, /obj/item/weapon/stucco/roman) && (stucco_window))
		if (istype(src, /obj/structure/window_frame/stone))
			to_chat(user, "You start adding roman stucco to the stone window...")
			if (do_after(user, 20, src))
				to_chat(user, "You finish adding roman stucco to the stone window, rendering over it.")
				new /obj/structure/window_frame/villa(loc)
				qdel(W)
				qdel(src)
		if (istype(src, /obj/structure/window_frame/stonefull))
			to_chat(user, "You start adding roman stucco to the full stone window...")
			if (do_after(user, 20, src))
				to_chat(user, "You finish adding roman stucco to the full stone window, rendering over it.")
				new /obj/structure/window_frame/villafull(loc)
				qdel(W)
				qdel(src)
	if (istype(W, /obj/item/stack/material/glass) && (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, loc, src)))
		to_chat(user, SPAN_WARNING("The frame already holds a casement. Take it down before fitting a fixed pane."))
		return
	if (istype(W, /obj/item/stack/material/glass))
		var/obj/item/stack/S = W
		if (S.amount >= 3)
			visible_message("<span class = 'notice'>[user] starts to add glass to the window frame...</span>")
			if (do_after(user, 50, src))
				if (QDELETED(src) || QDELETED(S) || S.loc != user)
					return
				if ((storey_locate(/obj/structure/window, loc, src)) || (storey_locate(/obj/structure/simple_door/key_door/anyone/casement, loc, src)))
					to_chat(user, SPAN_WARNING("The frame is no longer empty. You keep the glass."))
					return
				if (!S.use(3))
					return
				if (istype(src, /obj/structure/window_frame/shoji))
					new/obj/structure/window/classic/shoji(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/metal))
					new/obj/structure/window/classic/metal(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/portholefull))
					new/obj/structure/window/classic/portholefull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/medieval))
					new/obj/structure/window/classic/medieval(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/oriental))
					new/obj/structure/window/classic/oriental(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/bamboo))
					new/obj/structure/window/classic/bamboo(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/clay))
					new/obj/structure/window/classic/clay(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/redearth))
					new/obj/structure/window/classic/redearth(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/villa))
					new/obj/structure/window/classic/villa(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/villafull))
					new/obj/structure/window/classic/villafull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/brick))
					new/obj/structure/window/classic/brick(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/brickfull))
					new/obj/structure/window/classic/brickfull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/stone))
					new/obj/structure/window/classic/stone(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/stonefull))
					new/obj/structure/window/classic/stonefull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/marble))
					new/obj/structure/window/classic/marble(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/marblefull))
					new/obj/structure/window/classic/marblefull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/sandstone))
					new/obj/structure/window/classic/sandstone(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/sandstonefull))
					new/obj/structure/window/classic/sandstonefull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/redsandstone))
					new/obj/structure/window/classic/redsandstone(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/redsandstonefull))
					new/obj/structure/window/classic/redsandstonefull(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/sumerian))
					new/obj/structure/window/classic/sumerian(get_turf(src))
				else if (istype(src, /obj/structure/window_frame/abashiri))
					new/obj/structure/window/classic/abashiri(get_turf(src))
				else
					new/obj/structure/window/classic(get_turf(src))
				visible_message("<span class = 'notice'>[user] adds glass to the window frame.</span>")
				qdel(src)
		else
			to_chat(user, "<span class = 'warning'>You need at least 3 sheets of glass.</span>")
	else
		user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
		if (W.damtype == BRUTE || W.damtype == BURN)
			user.do_attack_animation(src)
			health -= (W.force * 0.2)
	if (health <= 0)
		visible_message("<span class = 'notice'>The window is broken by [user]!</span>")
		qdel(src)
		return
/obj/structure/window/classic
	desc = "A good old window."
	icon_state = "windownew"
	basestate = "windownew"
	glasstype = /obj/item/stack/material/glass
	maximal_heat = T0C + 100
	damage_per_fire_tick = 5.0
	maxhealth = 20.0
	layer = MOB_LAYER + 0.02
	density = FALSE // so we can touch curtains from any direction
	flammable = TRUE
	glassed = TRUE

/obj/structure/window/clean
	desc = "A good old window."
	icon_state = "window_clear"
	basestate = "window_clear"
	glasstype = /obj/item/stack/material/glass
	maximal_heat = T0C + 100
	damage_per_fire_tick = 5.0
	maxhealth = 20.0
	layer = MOB_LAYER + 0.02
	density = FALSE // so we can touch curtains from any direction
	flammable = TRUE
	glassed = TRUE


/obj/structure/window/clean/reinforced
	flammable = FALSE
	reinf = TRUE
	maxhealth = 200.0
	not_movable = TRUE
	not_disassemblable = TRUE
	density = TRUE
/obj/structure/window/clean/reinforced/metal
	icon_state = "windowmetal"
	basestate = "windowmetal"


/obj/structure/window/clean/reinforced/metal/indestructible
	name = "indestructible glass"
	icon_state = "windowmetal"
	maxhealth = 6000

/obj/structure/window/clean/reinforced/bank_glass
	name = "reinforced glass"
	icon = 'icons/obj/structures.dmi'
	icon_state = "bank_glass"
	basestate = "bank_glass"
	maxhealth = 1000
	density = TRUE
	flammable = FALSE

/obj/structure/window/classic/shoji
	icon_state = "shoji_windownew"
	basestate = "shoji_windownew"
	name = "shoji window"
	desc = "A good old window, only japanese-style."

/obj/structure/window/classic/metal
	icon_state = "windowmetal"
	basestate = "windowmetal"
	flammable = FALSE
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	maxhealth = 300.0

/obj/structure/window/classic/portholefull
	icon_state = "metal_porthole_full"
	name = "full metal porthole"
	desc = "A large metal porthole, with a large stretched sheet of glass."
	flammable = FALSE
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	maxhealth = 300.0

/obj/structure/window/classic/medieval_old
	icon_state = "medieval_windownew"
	basestate = "medieval_windownew"
	name = "medieval window"
	desc = "A dark ages window."

/obj/structure/window/classic/oriental
	icon_state = "oriental_windownew"
	basestate = "oriental_windownew"
	name = "oriental window"
	desc = "An east-oriental style window."

/obj/structure/window/classic/bamboo
	icon_state = "bamboo_windownew"
	basestate = "bamboo_windownew"
	name = "bamboo window"
	desc = "A bamboo window, made of bamboo."

/obj/structure/window/classic/clay
	icon_state = "clay_windownew"
	icon_state = "clay_windownew"
	name = "clay window"
	desc = "A crude empty hole within the clay wall with glass."
	flammable = FALSE
	maximal_heat = T0C + 1400
	damage_per_fire_tick = 1.5
	maxhealth = 150.0

/obj/structure/window/classic/redearth
	icon_state = "red_earthwindownew"
	basestate = "red_earthwindownew"
	name = "red earthen window"
	desc = "A three panelled red earthen window."
	flammable = FALSE
	maximal_heat = T0C + 1400
	damage_per_fire_tick = 1.0
	maxhealth = 200.0

/obj/structure/window/classic/villa
	icon_state = "villa_windownew"
	basestate = "villa_windownew"
	name = "villa window"
	desc = "An elegant roman villa window."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE

/obj/structure/window/classic/villafull
	icon_state = "villa_windownew_full"
	basestate = "villa_windownew_full"
	name = "full villa window"
	desc = "An elegant large roman villa full-window."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE

/obj/structure/window/classic/brick
	icon_state = "brick_windownew"
	name = "brick window"
	desc = "A brick window, made of bricks."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE

/obj/structure/window/classic/brickfull
	icon_state = "brick_windownew_full"
	name = "full brick window"
	desc = "A full brick window, made of bricks."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE

/obj/structure/window/classic/stone
	icon_state = "stone_windownew"
	name = "stone window"
	desc = "A stone window with glass-covered holes."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/stonefull
	icon_state = "stone_windownew_full"
	name = "full stone window"
	desc = "A stone window with large glass-covered holes."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/marble
	icon_state = "marble_windownew"
	name = "marble window"
	desc = "A marble window with glass-covered holes."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/marblefull
	icon_state = "marble_windownew_full"
	name = "full marble window"
	desc = "A marble window with large glass-covered holes."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/sandstone
	icon_state = "sandstone_windownew"
	name = "sandstone window"
	desc = "Sandstone with glass windows."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/sandstonefull
	icon_state = "sandstone_windownew_full"
	name = "full sandstone window"
	desc = "Sandstone with large glass windows."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/redsandstone
	icon_state = "redsandstonewindow_small_full"
	name = "redsandstone window"
	desc = "Red sandstone with glass windows."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/redsandstonefull
	icon_state = "redsandstone_windownew_full"
	name = "full red sandstone window"
	desc = "Red sandstone with large glass windows."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 250
	flammable = FALSE

/obj/structure/window/classic/sumerian
	icon_state = "sumerian_windownew"
	name = "sumerian window"
	desc = "Sumerian clay wall with some glass in it."
	flammable = FALSE
	maximal_heat = T0C + 1400
	damage_per_fire_tick = 1.0
	maxhealth = 200.0

/obj/structure/window/classic/abashiri
	icon_state = "abashiri0"
	name = "window"
	desc = "A window set inside a wall."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE
	var/base_icon_state = "abashiri"
	var/adjusts = TRUE
	mergewith = list(/obj/structure/window/classic/abashiri,/obj/structure/window_frame/abashiri,/turf/wall/abashiri,/obj/covers/wood_wall/abashiri)
/obj/structure/window/classic/abashiri/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, src:adjusts, src:base_icon_state, update_self, update_others)

/obj/structure/window/classic/abashiri/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
	return FALSE
/obj/structure/window/classic/abashiri/update_icon()
	..()
	check_relatives(1,1)
/obj/structure/window/classic/abashiri/New()
	..()
	check_relatives(1,1)

/obj/structure/window/classic/abashiri/Destroy()
	check_relatives(0,1)
	..()
/obj/structure/window/classic/reinforced
	reinf = TRUE

/obj/structure/window/classic/is_full_window()
	return TRUE

/obj/structure/window/classic/take_damage(damage)
	if (damage > 12 || (damage > 5 && prob(damage * 5)))
		if (!reinf || (reinf && prob(20)))
			shatter()
	else return

/obj/structure/window/classic/hitby(AM as mob|obj)
	..()
	visible_message("<span class='danger'>[src] was hit by [AM].</span>")
	var/tforce = FALSE
	if (ismob(AM))
		tforce = 40
	else if (isobj(AM))
		var/obj/item/I = AM
		tforce = I.throwforce
	if (reinf) tforce *= 0.25
	take_damage(tforce)

/obj/structure/window/classic/bullet_act(var/obj/item/projectile/P)
	if (!P || !P.nodamage)
		shatter()
		return PROJECTILE_CONTINUE


/obj/structure/window/classic/update_icon()
	return

/obj/structure/window/classic/update_nearby_icons()
	return

/obj/structure/window/classic/metal/shatter(var/display_message = TRUE)
	if (!glassed)
		var/myturf = get_turf(src)
		spawn (1)
			new/obj/structure/window_frame/metal(myturf)
	..(display_message)

/obj/structure/window/New(Loc, constructed=0)
	..()

	//player-constructed windows
	if (constructed)
		state = FALSE


/obj/structure/window/classic/medieval
	icon_state = "medieval_glass0"
	name = "window"
	desc = "A window set inside a wall."
	maximal_heat = T0C + 1600
	damage_per_fire_tick = 1.0
	health = 200
	flammable = FALSE
	var/base_icon_state = "medieval_glass"
	var/adjusts = TRUE
	mergewith = list(/obj/structure/window/classic/medieval,/obj/structure/window_frame/medieval,/obj/covers/wood_wall/medieval)
/obj/structure/window/classic/medieval/check_relatives(var/update_self = FALSE, var/update_others = FALSE)
	join_neighbours(src, src:adjusts, src:base_icon_state, update_self, update_others)

/obj/structure/window/classic/medieval/can_join_with(var/atom/W)
	if (istype(W,src))
		return TRUE
	for (var/i in mergewith)
		if (istype(W,i))
			return TRUE
	return FALSE
/obj/structure/window/classic/medieval/update_icon()
	..()
	check_relatives(1,1)
/obj/structure/window/classic/medieval/New()
	..()
	check_relatives(1,1)

/obj/structure/window/classic/medieval/Destroy()
	check_relatives(0,1)
	..()
