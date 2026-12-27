// ============================================================
// Holy sites beyond altars (clergy rebuild, PR 9).
// ------------------------------------------------------------
// Worship is not tied to tables and altars. A holy site works like a faith
// altar: worship sessions, conversion and prayer, and the same standing that
// grows with use. Each kind opens with its land's era through the recipe that
// builds it, and older kinds stay allowed; no kind is stronger than another.
//
// Built sites are altars of their own shape: the menhir, the fire altar (it
// counts only while lit, so its fire must be fed), the household shrine
// (small private worship: at most 4 attendees, and it never holds a temple),
// the stupa (worshippers walk round it during the session instead of standing
// still) and the prayer wheel (turned in private prayer, never preached at).
// A torii gate of the faith marks the way into the site just behind it, which
// counts one standing step higher.
//
// Natural and existing sites (trees, springs and wells, caves, standing
// stones, totems, statues and crosses) are dedicated by clergy through Manage
// Faith > Dedicate a holy site here, which places a small marker carrying the
// faith: ribbons on a tree, hand prints in a cave, an offering niche
// elsewhere. Taking away what the marker stands on, or breaking the marker,
// undedicates the site. Each person keeps up to FAITH_SITES_EACH dedicated
// sites in a land, and no two of a faith's markers stand within 3 tiles, so a
// grove or a ring of stones counts as one site.
// ============================================================

#define FAITH_SITES_EACH 3
#define FAITH_SITE_SPACING 3
#define FAITH_SITE_DEDICATE_TIME 100
#define FAITH_SHRINE_ATTENDEES 4
#define FAITH_CULTIST_SHRINE_ATTENDEES 8
#define FAITH_STUPA_SAMPLE 20             // deciseconds between looks at who is where
#define FAITH_FIRE_PER_LOG 9000           // 15 minutes of fire per piece of wood
#define FAITH_FIRE_MAX 144000             // at most 4 hours of fire laid in
#define FAITH_WHEEL_TURN 50
#define FAITH_TORII_REACH 3

// Every holy site marker in this world, so a dedication need not walk the map.
// Null until the first marker exists.
var/global/list/faith_site_markers = null

// ---- What every faith altar answers ------------------------------------------

// The kind of site, as a god's requirement names it (faith_site_rules.dm).
/obj/structure/altar/proc/faith_site_kind()
	return "altars"

// Whether a worship session may start here now. Says why not.
/obj/structure/altar/proc/faith_site_ready(mob/user)
	return TRUE

// The session itself: the leader keeps still for the time.
/obj/structure/altar/proc/faith_site_hold(mob/living/human/leader, time, list/start)
	return do_after(leader, time, src)

// Whether one of those present at the start took part.
/obj/structure/altar/proc/faith_site_took_part(mob/living/human/M)
	return TRUE

// The attendees who count, from those who took part.
/obj/structure/altar/proc/faith_site_cap(list/attendees)
	return attendees

// Whether a repository here may become the faith's temple (faith_temples.dm).
/obj/structure/altar/proc/faith_site_temple_ok()
	return TRUE

// The faith's look on the altar once the registry can be read (religions.dm).
/obj/structure/altar/proc/faith_altar_dress(list/look)
	name = "[religion]'s altar"
	desc = "This is an altar dedicated to the [religion] religion."
	var/image/overc = image("icon" = icon, "icon_state" = "thin_banner_1")
	overc.color = look["color2"]
	overlays += overc
	var/image/overc1 = image("icon" = icon, "icon_state" = "thin_banner_2")
	overc1.color = look["color1"]
	overlays += overc1
	var/image/overs = image("icon" = icon, "icon_state" = "holybook_[look["symbol"]]")
	overs.color = look["color1"]
	overlays += overs

// A torii of the faith in front of the site raises its standing by a step.
/obj/structure/altar/arcane_altar_percent()
	var/standing = arcane_altar_standing()
	if (standing < 0)
		return 0
	if (faith_site_gated())
		standing = min(3, standing + 1)
	return arcane_altar_percents_get()[standing + 1]

/obj/structure/altar/proc/faith_site_gated()
	var/turf/here = get_turf(src)
	if (!here || !istext(religion) || religion == "none")
		return FALSE
	for (var/obj/structure/religious/torii/G in range(FAITH_TORII_REACH + 1, here))
		if (G.religion == religion && G.torii_leads_to(here))
			return TRUE
	return FALSE

// ---- The built sites -------------------------------------------------------------

/obj/structure/altar/holy_site
	name = "holy site"
	desc = "A place set apart for worship."
	icon = 'icons/obj/holy_sites.dmi'
	icon_state = "menhir"
	flammable = FALSE
	health = 160
	anchored = TRUE
	var/site_kind = "standing stones"

/obj/structure/altar/holy_site/faith_site_kind()
	return site_kind

/obj/structure/altar/holy_site/faith_altar_dress(list/look)
	name = "[religion]'s [initial(name)]"
	desc = "[initial(desc)] It is dedicated to the [religion] religion."

/obj/structure/altar/holy_site/menhir
	name = "menhir"
	desc = "A tall standing stone raised upright."
	icon_state = "menhir"
	density = TRUE
	site_kind = "standing stones"

// The fire altar: worship counts only while its fire burns.
/obj/structure/altar/holy_site/fire_altar
	name = "fire altar"
	desc = "A stone hearth where a sacred fire is kept. Feed it wood and light it."
	icon_state = "fire_altar"
	density = TRUE
	site_kind = "fire altars"
	var/fire_fuel = 0                 // saved: deciseconds of wood laid in but not burning
	var/fire_until = 0                // saved: world.realtime the fire burns until
	var/tmp/fire_timer = null

/obj/structure/altar/holy_site/fire_altar/proc/fire_lit()
	return fire_until > world.realtime

/obj/structure/altar/holy_site/fire_altar/is_open_flame()
	return fire_lit()

/obj/structure/altar/holy_site/fire_altar/after_load()
	..()
	fire_changed()

/obj/structure/altar/holy_site/fire_altar/proc/fire_changed()
	if (fire_timer)
		deltimer(fire_timer)
		fire_timer = null
	update_icon()
	if (fire_lit())
		set_light(3)
		fire_timer = addtimer(CALLBACK(src, PROC_REF(fire_changed)), max(10, fire_until - world.realtime + 10), TIMER_STOPPABLE)
	else
		set_light(0)

/obj/structure/altar/holy_site/fire_altar/update_icon()
	icon_state = fire_lit() ? "fire_altar_lit" : "fire_altar"

/obj/structure/altar/holy_site/fire_altar/Destroy()
	if (fire_timer)
		deltimer(fire_timer)
		fire_timer = null
	return ..()

/obj/structure/altar/holy_site/fire_altar/attackby(obj/item/W, mob/living/human/user)
	if (istype(W, /obj/item/stack/material/wood))
		var/obj/item/stack/material/wood/S = W
		var/laid = (fire_lit() ? fire_until - world.realtime : 0) + fire_fuel
		if (laid + FAITH_FIRE_PER_LOG > FAITH_FIRE_MAX)
			to_chat(user, SPAN_NOTICE("The fire altar holds all the wood it can."))
			return
		if (!S.use(1))
			return
		if (fire_lit())
			fire_until += FAITH_FIRE_PER_LOG
		else
			fire_fuel += FAITH_FIRE_PER_LOG
		to_chat(user, SPAN_NOTICE("You lay wood on \the [src]."))
		fire_changed()
		return
	if (isflamesource(W) && !fire_lit())
		if (fire_fuel <= 0)
			to_chat(user, SPAN_WARNING("There is no wood on \the [src] to light."))
			return
		fire_until = world.realtime + fire_fuel
		fire_fuel = 0
		user.visible_message(SPAN_NOTICE("[user] lights the fire on \the [src]."))
		fire_changed()
		return
	return ..()

/obj/structure/altar/holy_site/fire_altar/examine(mob/user, distance)
	. = ..()
	if (fire_lit())
		to_chat(user, SPAN_NOTICE("Its fire burns."))
	else
		to_chat(user, SPAN_NOTICE(fire_fuel > 0 ? "Wood is laid in it, unlit." : "Its fire is out and it holds no wood."))

/obj/structure/altar/holy_site/fire_altar/faith_site_ready(mob/user)
	if (fire_lit())
		return TRUE
	to_chat(user, SPAN_WARNING("The fire on \the [src] is out. Worship here needs it burning."))
	return FALSE

// The household shrine: small private worship, never a temple.
/obj/structure/altar/holy_site/shrine
	name = "household shrine"
	desc = "A small shrine fixed to the wall for worship at home."
	icon_state = "shrine_wall"
	density = FALSE
	flammable = TRUE
	health = 70
	layer = 3.2
	site_kind = "household shrines"

/obj/structure/altar/holy_site/shrine/icon
	name = "household icon shrine"
	desc = "A small shrine with a painted icon, fixed to the wall for worship at home."
	icon_state = "shrine_wall_icon"

/obj/structure/altar/holy_site/shrine/lamp
	name = "household lamp shrine"
	desc = "A small shrine with a little lamp, fixed to the wall for worship at home."
	icon_state = "shrine_wall_lamp"

/obj/structure/altar/holy_site/shrine/faith_site_cap(list/attendees)
	var/cap = faith_style(religion) == "Cultists" ? FAITH_CULTIST_SHRINE_ATTENDEES : FAITH_SHRINE_ATTENDEES
	if (attendees.len <= cap)
		return attendees
	return attendees.Copy(1, cap + 1)

/obj/structure/altar/holy_site/shrine/faith_site_temple_ok()
	return faith_style(religion) == "Cultists"

// The stupa: worshippers walk round it while the session is held.
/obj/structure/altar/holy_site/stupa
	name = "stupa"
	desc = "A domed shrine. Worship here is walking round it."
	icon = 'icons/obj/holy_sites_64.dmi'
	icon_state = "stupa"
	density = TRUE
	bound_width = 64
	bound_height = 64
	health = 300
	site_kind = "stupas"
	var/tmp/list/stupa_circled = null

// Which side of the stupa M stands on: "N", "S", "E" or "W".
/obj/structure/altar/holy_site/stupa/proc/stupa_side(mob/M)
	if (!M || M.z != z)
		return null
	var/dx = M.x - x - 0.5
	var/dy = M.y - y - 0.5
	if (abs(dx) > abs(dy))
		return dx > 0 ? "E" : "W"
	return dy > 0 ? "N" : "S"

/obj/structure/altar/holy_site/stupa/faith_site_hold(mob/living/human/leader, time, list/start)
	stupa_circled = list()
	var/list/sides = list()
	for (var/i in 1 to max(1, round(time / FAITH_STUPA_SAMPLE)))
		if (!do_after(leader, FAITH_STUPA_SAMPLE, src))
			return FALSE
		for (var/mob/living/human/M in start)
			var/side = stupa_side(M)
			if (!side || get_dist(M, src) > 4)
				continue
			if (!islist(sides[M]))
				sides[M] = list()
			sides[M] |= side
	for (var/mob/living/human/M in sides)
		if (length(sides[M]) >= 4)
			stupa_circled += M
	return TRUE

/obj/structure/altar/holy_site/stupa/faith_site_took_part(mob/living/human/M)
	return islist(stupa_circled) && (M in stupa_circled)

// The prayer wheel: turned in private prayer, never preached at.
/obj/structure/altar/holy_site/prayer_wheel
	name = "prayer wheel"
	desc = "A drum of written prayers on a spindle. Turning it is a prayer."
	icon_state = "prayer_wheel"
	density = TRUE
	flammable = TRUE
	health = 90
	site_kind = "prayer wheels"
	var/list/wheel_turned = null      // saved: ckey -> the real day they last turned it
	var/tmp/wheel_spinning = FALSE

/obj/structure/altar/holy_site/prayer_wheel/faith_site_ready(mob/user)
	to_chat(user, SPAN_WARNING("A prayer wheel is turned in private prayer, not preached at."))
	return FALSE

/obj/structure/altar/holy_site/prayer_wheel/attack_hand(mob/living/human/H)
	if (!istype(H) || H.a_intent != I_HELP)
		return ..()
	if (wheel_spinning)
		return
	wheel_spinning = TRUE
	icon_state = "prayer_wheel_spin"
	H.visible_message("[H] turns \the [src].")
	var/turned = do_after(H, FAITH_WHEEL_TURN, src)
	wheel_spinning = FALSE
	if (QDELETED(src))
		return
	icon_state = "prayer_wheel"
	if (!turned || H.religion != religion || !H.faith_may_worship())
		return
	H.faith_wheel_prayer(src)

// One prayer counted a day for each person.
/mob/living/human/proc/faith_wheel_prayer(obj/structure/altar/holy_site/prayer_wheel/W)
	if (!ckey || !istype(W))
		return FALSE
	var/today = round(world.realtime / 864000)
	var/list/kept = list()
	if (islist(W.wheel_turned))
		for (var/key in W.wheel_turned)
			if (W.wheel_turned[key] == today)
				kept[key] = today
	if (kept[ckey] == today)
		to_chat(src, SPAN_NOTICE("You have already said your prayer at \the [W] today."))
		W.wheel_turned = kept
		return FALSE
	kept[ckey] = today
	W.wheel_turned = kept
	W.arcane_altar_worship(src)
	if (world.time >= faith_private_pray_next)
		faith_private_pray_next = world.time + 18000
		need_note_prayer(200)
	if (world.time >= faith_wheel_mood_next)
		faith_wheel_mood_next = world.time + 72000
		adjust_mood(1, "turning a prayer wheel")
	to_chat(src, SPAN_NOTICE("The prayers on \the [W] go round with your own."))
	faith_wheel_turned(W) // faith_site_rules.dm (hidden)
	return TRUE

// ---- The torii -----------------------------------------------------------------

/obj/structure/religious/torii
	name = "torii gate"
	desc = "A gate marking the way into holy ground."
	icon = 'icons/obj/holy_sites_64.dmi'
	icon_state = "torii"
	density = FALSE
	anchored = TRUE
	flammable = TRUE
	bound_width = 64
	bound_height = 32
	layer = MOB_LAYER + 0.4
	var/religion = "none"

// Named for its faith when built (stack.dm) and when loaded.
/obj/structure/religious/torii/proc/torii_named()
	if (istext(religion) && religion != "none")
		name = "[religion]'s torii gate"
		desc = "[initial(desc)] It belongs to the [religion] religion."

/obj/structure/religious/torii/after_load()
	..()
	torii_named()

// The turfs just behind the gate, the way its builder faced.
/obj/structure/religious/torii/proc/torii_leads_to(turf/T)
	var/turf/start = get_turf(src)
	if (!start || !T || T.z != start.z)
		return FALSE
	var/way = (dir in cardinal) ? dir : NORTH
	for (var/turf/foot in list(start, get_step(start, EAST)))
		var/turf/step = foot
		for (var/i in 1 to FAITH_TORII_REACH)
			step = get_step(step, way)
			if (!step)
				break
			if (step == T)
				return TRUE
	return FALSE

// ---- Dedicated sites ---------------------------------------------------------------

/obj/structure/altar/holy_site/marker
	name = "offering niche"
	desc = "A small niche where offerings are left."
	icon_state = "offering_niche"
	density = FALSE
	health = 60
	layer = 4.1
	site_kind = null
	var/marker_kind = null            // saved: what the marker stands on, as a requirement names it
	var/marker_by = null              // saved: ckey of the clergy member who dedicated it

/obj/structure/altar/holy_site/marker/New()
	..()
	LAZYADD(faith_site_markers, src)

/obj/structure/altar/holy_site/marker/Destroy()
	LAZYREMOVE(faith_site_markers, src)
	return ..()

/obj/structure/altar/holy_site/marker/faith_site_kind()
	return marker_kind

/obj/structure/altar/holy_site/marker/faith_altar_dress(list/look)
	name = "[religion]'s [initial(name)]"
	desc = "[initial(desc)] It marks a holy site of the [religion] religion."

/obj/structure/altar/holy_site/marker/ribbons
	name = "prayer ribbons"
	desc = "Ribbons tied to a sacred tree."
	icon_state = "ribbons"
	flammable = TRUE
	health = 30

/obj/structure/altar/holy_site/marker/handprints
	name = "hand prints"
	desc = "Hand prints pressed in ochre on the rock."
	icon_state = "handprints"
	layer = 2.1

// Whether what the marker stands on is still there.
/obj/structure/altar/holy_site/marker/proc/faith_site_anchored()
	var/turf/T = loc
	if (!isturf(T))
		return FALSE
	if (faith_site_turf_kind(T) == marker_kind)
		return TRUE
	for (var/obj/O in storey_contents(T, src))
		if (O != src && faith_site_anchor_kind(O) == marker_kind)
			return TRUE
	return FALSE

/obj/structure/altar/holy_site/marker/arcane_altar_live()
	if (!faith_site_anchored())
		visible_message(SPAN_NOTICE("\The [src] falls away; nothing holy is left here."))
		qdel(src)
		return null
	return ..()

/obj/structure/altar/holy_site/marker/faith_site_ready(mob/user)
	if (faith_site_anchored())
		return TRUE
	to_chat(user, SPAN_WARNING("What made this place holy is gone."))
	qdel(src)
	return FALSE

// The kind of site an object makes, or null.
/proc/faith_site_anchor_kind(obj/O)
	if (istype(O, /obj/structure/wild/tree))
		return "groves"
	if (istype(O, /obj/structure/sink/well))
		return "springs and wells"
	if (istype(O, /obj/structure/religious/cairn) || istype(O, /obj/structure/religious/runestone) || istype(O, /obj/structure/religious/monument/megalith))
		return "standing stones"
	if (istype(O, /obj/structure/religious/totem) || istype(O, /obj/structure/religious/totem_pole) || istype(O, /obj/structure/religious/tiki_statue))
		return "totems and idols"
	if (istype(O, /obj/structure/religious/woodcross1) || istype(O, /obj/structure/religious/woodcross2) || istype(O, /obj/structure/religious/monument/crucero) || istype(O, /obj/structure/cross))
		return "wayside crosses"
	if (istype(O, /obj/structure/religious/statue) || istype(O, /obj/structure/religious/monument) || istype(O, /obj/structure/religious/aztec_statue) \
		|| istype(O, /obj/structure/religious/olmec_head) || istype(O, /obj/structure/religious/moai) || istype(O, /obj/structure/religious/angel) \
		|| istype(O, /obj/structure/religious/animal_statue) || istype(O, /obj/structure/religious/gargoyle))
		return "statues"
	return null

// The kind of site a place makes by itself: a fresh spring or a cave.
/proc/faith_site_turf_kind(turf/T)
	if (!isturf(T))
		return null
	if (is_liquid_water(T))
		var/turf/floor/beach/water/W = T
		return W.salty ? null : "springs and wells"
	if (!T.density && istype(get_area(T), /area/caribbean/void/caves))
		return "caves"
	return null

/proc/faith_site_marker_type(kind)
	switch (kind)
		if ("groves")
			return /obj/structure/altar/holy_site/marker/ribbons
		if ("caves")
			return /obj/structure/altar/holy_site/marker/handprints
	return /obj/structure/altar/holy_site/marker

// What clergy standing here could dedicate: label -> list(turf, kind, object or null).
/mob/living/human/proc/faith_site_candidates()
	. = list()
	var/turf/here = get_turf(src)
	if (!here)
		return
	var/kind = faith_site_turf_kind(here)
	if (kind == "caves")
		.["this cave"] = list(here, kind, null)
	for (var/turf/T in range(1, here))
		kind = faith_site_turf_kind(T)
		if (kind == "springs and wells")
			.["the water [T == here ? "here" : dir2text(get_dir(here, T))]"] = list(T, kind, null)
		for (var/obj/O in storey_contents(T, src))
			kind = faith_site_anchor_kind(O)
			if (kind)
				.["\the [O] [T == here ? "here" : dir2text(get_dir(here, T))]"] = list(T, kind, O)

// The markers this person keeps in this land.
/proc/faith_sites_of(ckey)
	. = 0
	for (var/obj/structure/altar/holy_site/marker/M in faith_site_markers)
		if (!QDELETED(M) && M.marker_by == ckey)
			.++

/mob/living/human/proc/faith_dedicate_site()
	if (!(faith_rank_now() in list("clergy", "head")) || !faith_may_worship())
		to_chat(src, SPAN_WARNING("Only the faith's clergy may dedicate a holy site."))
		return FALSE
	var/list/found = faith_site_candidates()
	if (!found.len)
		to_chat(src, SPAN_WARNING("Nothing here can be made a holy site: stand by a tree, a spring or well, a standing stone, a totem, a statue or a cross, or inside a cave."))
		return FALSE
	var/pick = found.len == 1 ? found[1] : WWinput(src, "Which place do you dedicate to the [religion] faith?", "Holy site", "Cancel", found + "Cancel")
	var/list/row = found[pick]
	if (!islist(row))
		return FALSE
	var/turf/T = row[1]
	var/kind = row[2]
	if (!faith_site_dedicate_ok(T))
		return FALSE
	visible_message("[src] begins to dedicate [pick] to the [religion] faith...")
	if (!do_after(src, FAITH_SITE_DEDICATE_TIME, T) || !faith_site_dedicate_ok(T))
		return FALSE
	var/obj/O = row[3]
	if (O && (QDELETED(O) || O.loc != T))
		return FALSE
	if (!O && faith_site_turf_kind(T) != kind)
		return FALSE
	var/path = faith_site_marker_type(kind)
	var/obj/structure/altar/holy_site/marker/M = new path(T)
	M.religion = religion
	M.marker_kind = kind
	M.marker_by = ckey
	var/list/F = faith_get(religion)
	if (F)
		M.symbol = F["symbol"]
		M.color1 = F["color1"]
		M.color2 = F["color2"]
	if (O && O.layer >= M.layer)
		M.layer = O.layer + 0.01
	visible_message(SPAN_NOTICE("[src] dedicates [pick] to the [religion] faith."))
	log_game("[key_name(src)] dedicated a holy site of [religion] ([kind]) at [T.x],[T.y],[T.z].")
	return TRUE

/mob/living/human/proc/faith_site_dedicate_ok(turf/T)
	if (!T || faith_interdicted(religion, T))
		to_chat(src, SPAN_WARNING("No holy site of the [religion] faith may be dedicated here."))
		return FALSE
	if (storey_locate(/obj/structure/altar, T, src))
		to_chat(src, SPAN_WARNING("An altar or holy site already stands there."))
		return FALSE
	if (faith_sites_of(ckey) >= FAITH_SITES_EACH)
		to_chat(src, SPAN_WARNING("You already keep [FAITH_SITES_EACH] holy sites in this land."))
		return FALSE
	for (var/obj/structure/altar/holy_site/marker/M in faith_site_markers)
		if (!QDELETED(M) && M.religion == religion && M.z == T.z && get_dist(M, T) <= FAITH_SITE_SPACING)
			to_chat(src, SPAN_WARNING("A holy site of the faith already stands within [FAITH_SITE_SPACING] tiles; a grove or a ring of stones is one site."))
			return FALSE
	return TRUE

#undef FAITH_SITES_EACH
#undef FAITH_SITE_SPACING
#undef FAITH_SITE_DEDICATE_TIME
#undef FAITH_SHRINE_ATTENDEES
#undef FAITH_CULTIST_SHRINE_ATTENDEES
#undef FAITH_STUPA_SAMPLE
#undef FAITH_FIRE_PER_LOG
#undef FAITH_FIRE_MAX
#undef FAITH_WHEEL_TURN
#undef FAITH_TORII_REACH
