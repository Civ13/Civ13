// Boards nailed over a door, a window or an empty window frame
// (docs/outbreak.md, "A home"): up to four, of wood or metal, from either
// side. They keep people and beasts out, give one at a time, and from the
// third on nobody sees past them. Nailing takes a hammer and a sheet for each;
// a crowbar or the hammer takes them off again.

#define BOARDS_MOST 4
#define BOARD_TIME 20
#define BOARD_WOOD_HEALTH 60
#define BOARD_METAL_HEALTH 150

/obj/structure/boards
	name = "boards"
	desc = "Boards nailed across the opening. A crowbar takes them off."
	icon = 'icons/obj/structures.dmi'
	icon_state = "board-1"
	anchored = TRUE
	density = TRUE
	layer = MOB_LAYER + 0.05
	flammable = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	health = BOARD_WOOD_HEALTH
	/// How many there are.
	var/count = 1
	/// The sheet each was made of: "wood", "iron" or "steel".
	var/of = "wood"

/obj/structure/boards/New(newloc, how_many = 1, kind = "wood")
	..(newloc)
	count = clamp(how_many, 1, BOARDS_MOST)
	of = kind
	health = board_health()
	draw()
	free_view_put_down(src)

/obj/structure/boards/after_load()
	. = ..()
	draw()

/obj/structure/boards/Destroy()
	if (opacity)
		set_opacity(FALSE)
	return ..()

/// Returns what one of these boards takes.
/obj/structure/boards/proc/board_health()
	return of == "wood" ? BOARD_WOOD_HEALTH : BOARD_METAL_HEALTH

/// Draws as many boards as there are, and shuts out sight behind the third.
/obj/structure/boards/proc/draw()
	icon_state = count >= BOARDS_MOST ? "woodbarricade_horizontal" : "board-[count]"
	name = of == "wood" ? "boards" : "metal bars"
	desc = of == "wood" ? "Boards nailed across the opening. A crowbar takes them off." : "Metal bars fixed across the opening. A crowbar takes them off."
	color = of == "wood" ? null : "#9aa3ab"
	flammable = of == "wood"
	var/shut = count >= 3 && !storey_of(src)
	if (opacity != shut)
		los_invalidate(src, TRUE)
		set_opacity(shut)

/obj/structure/boards/examine(mob/user)
	..()
	to_chat(user, "There [count == 1 ? "is one" : "are [count]"], and room for [count < BOARDS_MOST ? BOARDS_MOST - count : "no"] more.")

/// Hurts the board nearest to giving way, and takes it off when it breaks.
/obj/structure/boards/proc/batter(damage)
	health -= damage
	if (health > 0)
		return
	count--
	playsound(src, 'sound/effects/wooddoorhit.ogg', 100, TRUE)
	if (count <= 0)
		visible_message(SPAN_DANGER("The last of \the [src] breaks!"))
		qdel(src)
		return
	visible_message(SPAN_DANGER("One of \the [src] breaks!"))
	health = board_health()
	draw()

/obj/structure/boards/CanPass(atom/movable/mover, turf/target, height = 0, air_group = 0)
	if (air_group)
		return TRUE
	if (istype(mover, /obj/item/projectile))
		return !prob(count * 22)
	return FALSE

/obj/structure/boards/bullet_act(obj/item/projectile/P)
	batter(P.damage * 0.3)

/obj/structure/boards/ex_act(severity)
	batter(severity == 1 ? 1000 : (severity == 2 ? 250 : 80))
	if (severity == 1 && !QDELETED(src))
		qdel(src)

/obj/structure/boards/attackby(obj/item/W, mob/living/human/user)
	if (board_up(src, W, user))
		return
	if (user.a_intent != I_HARM && (is_tool(W, TOOL_CROWBAR) || is_tool(W, TOOL_HAMMER)))
		pry_off(W, user)
		return
	if (!istype(W) || (W.flags & NOBLUDGEON))
		return ..()
	user.setClickCooldown(DEFAULT_ATTACK_COOLDOWN)
	user.do_attack_animation(src)
	playsound(src, 'sound/effects/wooddoorhit.ogg', 80, TRUE)
	visible_message(SPAN_WARNING("[user] hits \the [src] with \the [W]!"))
	batter(W.force * (is_tool(W, TOOL_HATCHET) ? 2 : 1))

/// user takes one board off with W and keeps what is left of it.
/obj/structure/boards/proc/pry_off(obj/item/W, mob/living/human/user)
	user.visible_message(SPAN_NOTICE("[user] starts prying at \the [src]."), SPAN_NOTICE("You start prying off one of \the [src]."))
	playsound(src, 'sound/items/Crowbar.ogg', 60, TRUE)
	if (!do_after(user, is_tool(W, TOOL_CROWBAR) ? BOARD_TIME : BOARD_TIME * 2, src) || QDELETED(src))
		return
	var/path = board_sheet(of)
	if (prob(75))
		var/obj/item/I = new path(user.loc)
		if (storey_of(user))
			storey_put_new(I, storey_of(user))
	count--
	if (count <= 0)
		qdel(src)
		return
	health = board_health()
	draw()

/// Returns the type of sheet a board of this kind is made of.
/proc/board_sheet(kind)
	switch (kind)
		if ("iron")
			return /obj/item/stack/material/iron
		if ("steel")
			return /obj/item/stack/material/steel
	return /obj/item/stack/material/wood

/// Returns the boards over what stands on T at storey, or null.
/proc/boards_over(turf/T, storey = 0)
	for (var/obj/structure/boards/B in storey_contents_at(T, storey))
		if (!QDELETED(B))
			return B
	return null

/// Nails a board over host, a door or window, when user holds W and between both hands a hammer and a sheet. Returns TRUE when it was for that.
/proc/board_up(atom/host, obj/item/W, mob/living/human/user)
	if (!istype(user) || user.a_intent == I_HARM || !isturf(host.loc))
		return FALSE
	var/obj/item/other = user.get_inactive_hand()
	var/obj/item/stack/material/sheet = istype(W, /obj/item/stack/material) ? W : other
	var/obj/item/hammer = sheet == W ? other : W
	if (!istype(sheet) || !istype(hammer) || !is_tool(hammer, TOOL_HAMMER))
		return FALSE
	var/kind = null
	for (var/name in list("wood", "iron", "steel"))
		if (istype(sheet, board_sheet(name)))
			kind = name
	if (!kind)
		return FALSE
	var/turf/T = host.loc
	var/storey = storey_of(host)
	var/obj/structure/boards/B = boards_over(T, storey)
	if (B && B.count >= BOARDS_MOST)
		to_chat(user, SPAN_WARNING("There is no room for more boards."))
		return TRUE
	if (B && B.of != kind)
		to_chat(user, SPAN_WARNING("Those are of [B.of]. Take them off first, or use more of the same."))
		return TRUE
	if (istype(host, /obj/structure/simple_door))
		var/obj/structure/simple_door/D = host
		if (D.state)
			to_chat(user, SPAN_WARNING("Shut \the [D] first."))
			return TRUE
	if (user.loc == T)
		to_chat(user, SPAN_WARNING("Step out of the way first."))
		return TRUE
	user.visible_message(SPAN_NOTICE("[user] starts nailing a board over \the [host]."), SPAN_NOTICE("You start nailing a board over \the [host]."))
	playsound(T, 'sound/effects/wooddoorhit.ogg', 60, TRUE)
	if (!do_after(user, BOARD_TIME * (1 - 0.05 * user.outbreak_level("carpentry")), host) || QDELETED(host) || QDELETED(sheet) || user.get_active_hand() != W || user.get_inactive_hand() != other)
		return TRUE
	B = boards_over(T, storey)
	if ((B && (B.count >= BOARDS_MOST || B.of != kind)) || !sheet.use(1))
		return TRUE
	playsound(T, 'sound/effects/wooddoorhit.ogg', 60, TRUE)
	if (B)
		B.count++
		B.draw()
	else
		B = new(T, 1, kind)
		if (storey)
			storey_put_new(B, storey)
	// The nearest board is as good as whoever nailed it (outbreak/survivor.dm).
	B.health = B.board_health() * (1 + 0.08 * user.outbreak_level("carpentry"))
	user.outbreak_practise("carpentry", 1)
	return TRUE

#undef BOARDS_MOST
#undef BOARD_TIME
#undef BOARD_WOOD_HEALTH
#undef BOARD_METAL_HEALTH
