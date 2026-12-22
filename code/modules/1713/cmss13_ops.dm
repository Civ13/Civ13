// Ghillie camouflage, night-vision dazzle, the ghost respawn countdown and
// breaching charges. Ideas from CM-SS13 (cmss13-devs/cmss13, AGPL-3.0): the
// sniper ghillie's stillness camouflage, NVG flare dazzle, the observer
// respawn timer and breaching charges. (The brig cell timer was removed by the
// binding law plan: courts track lawful custody instead, faction_custody.dm.)
// Reimplemented for Civ13.

//////////////////////////////////////////////////////////////////////////////
// GHILLIE CAMOUFLAGE: lie still in a ghillie suit on natural ground and you
// fade out until you move, fire, get hit or get bumped.
//////////////////////////////////////////////////////////////////////////////

#define GHILLIE_STILL_TIME 30 // deciseconds lying still before you fade
#define GHILLIE_ALPHA 40

/mob/living/human/var/tmp/ghillie_hidden = FALSE
/mob/living/human/var/tmp/ghillie_moved_at = 0

/mob/living/human/persistence_runtime_var(key)
	return (key in list("ghillie_hidden", "ghillie_moved_at")) || ..()

// A save taken while hidden must not bring the body back faded.
/mob/living/human/after_load()
	..()
	if (alpha == GHILLIE_ALPHA)
		alpha = 255
	ghillie_hidden = FALSE

/// Returns TRUE when turf T suits a ghillie suit wearer to hide on, depending on the winter setting.
/proc/ghillie_ground_ok(turf/T, winter)
	if (!isturf(T))
		return FALSE
	if (winter)
		return istype(T, /turf/floor/winter)
	if (istype(T, /turf/floor/grass) || istype(T, /turf/floor/dirt))
		return TRUE
	return storey_locate_at(/obj/structure/wild, T, 0)

/// Returns the ghillie suit this mob is wearing, or null.
/mob/living/human/proc/ghillie_suit()
	var/obj/item/clothing/suit/storage/ghillie/G = wear_suit
	return istype(G) ? G : null

/// Returns TRUE when this mob is lying still enough in a ghillie suit to hide.
/mob/living/human/proc/ghillie_can_hide()
	var/obj/item/clothing/suit/storage/ghillie/G = ghillie_suit()
	if (!G || stat != CONSCIOUS || !lying || buckled)
		return FALSE
	if (world.time - ghillie_moved_at < GHILLIE_STILL_TIME)
		return FALSE
	return ghillie_ground_ok(loc, istype(G, /obj/item/clothing/suit/storage/ghillie/winter))

/// Hides the mob in their ghillie suit by fading them out. Returns FALSE when already hidden.
/mob/living/human/proc/ghillie_hide()
	if (ghillie_hidden)
		return FALSE
	ghillie_hidden = TRUE
	alpha = GHILLIE_ALPHA
	to_chat(src, "<span class='notice'>You lie still and blend into the ground.</span>")
	return TRUE

/// Reveals a hidden ghillie suit wearer and resets their stillness timer. Returns FALSE when they were not hidden.
/mob/living/human/proc/ghillie_reveal()
	ghillie_moved_at = world.time
	if (!ghillie_hidden)
		return FALSE
	ghillie_hidden = FALSE
	if (alpha == GHILLIE_ALPHA)
		alpha = 255
	to_chat(src, "<span class='warning'>You are no longer hidden.</span>")
	return TRUE

/mob/living/human/Move()
	. = ..()
	if (.)
		ghillie_reveal()

/mob/living/human/Bumped(atom/movable/AM)
	. = ..()
	if (ismob(AM))
		ghillie_reveal()

/mob/living/human/bullet_act(var/obj/item/projectile/P, var/def_zone)
	ghillie_reveal()
	return ..()

/obj/item/weapon/gun/handle_post_fire(mob/user, atom/target, var/pointblank=0, var/reflex=0)
	if (ishuman(user))
		var/mob/living/human/H = user
		H.ghillie_reveal()
	return ..()

/obj/item/clothing/suit/storage/ghillie/desc = "A camo ghillie suit. Lie still in it on grass, dirt or brush and you blend into the ground until you move or fire."

/obj/item/clothing/suit/storage/ghillie/winter/desc = "A camo winter ghillie suit. Lie still in it on snow and you blend into the ground until you move or fire."

/obj/item/clothing/suit/storage/ghillie/equipped(mob/user, slot)
	..()
	if (ishuman(user) && slot == slot_wear_suit)
		var/mob/living/human/H = user
		H.ghillie_moved_at = world.time
		processing_objects |= src

/obj/item/clothing/suit/storage/ghillie/dropped(mob/user)
	. = ..()
	if (ishuman(user))
		var/mob/living/human/H = user
		H.ghillie_reveal()

/obj/item/clothing/suit/storage/ghillie/after_load()
	..()
	if (ishuman(loc))
		var/mob/living/human/H = loc
		if (H.wear_suit == src)
			processing_objects |= src

/obj/item/clothing/suit/storage/ghillie/process_interval(configured_seconds)
	var/mob/living/human/H = loc
	if (!istype(H) || H.wear_suit != src || H.stat == DEAD)
		if (istype(H))
			H.ghillie_reveal()
		return PROCESS_KILL
	if (H.ghillie_hidden)
		if (!H.lying || H.stat != CONSCIOUS || H.buckled)
			H.ghillie_reveal()
	else if (H.ghillie_can_hide())
		H.ghillie_hide()
	return null

#undef GHILLIE_STILL_TIME

//////////////////////////////////////////////////////////////////////////////
// NIGHT-VISION DAZZLE: a bright light switched on in view of active goggles
// blurs the wearer's sight for a few seconds.
//////////////////////////////////////////////////////////////////////////////

/// Returns TRUE when this mob wears night vision goggles that are switched on.
/mob/living/human/proc/nvg_active()
	var/obj/item/clothing/glasses/G = eyes
	return istype(G) && G.active && G.overtype == "nvg"

/// Dazzles this mob when wearing active night vision goggles. Returns FALSE when they are not.
/mob/living/human/proc/nvg_dazzle()
	if (!nvg_active())
		return FALSE
	eye_blurry = max(eye_blurry, 5)
	to_chat(src, "<span class='warning'>The bright light floods your night-vision goggles!</span>")
	return TRUE

// Everyone with active goggles who can see the light.
/// Dazzles every night vision wearer within sight of source. Returns how many were affected.
/proc/nvg_dazzle_near(atom/source)
	var/n = 0
	if (!source)
		return n
	for (var/mob/living/human/H in viewers(7, get_turf(source)))
		if (H.nvg_dazzle())
			n++
	return n

/obj/item/flashlight/flare/turn_on()
	. = ..()
	if (. && !istype(src, /obj/item/flashlight/flare/glowstick))
		nvg_dazzle_near(src)

/obj/structure/searchlight/attack_hand(mob/user)
	..()
	if (on)
		nvg_dazzle_near(beam ? beam : src)

//////////////////////////////////////////////////////////////////////////////
// RESPAWN COUNTDOWN: ghosts see how long until they may respawn.
//////////////////////////////////////////////////////////////////////////////

// Seconds left, 0 when the player may respawn now.
/// Returns how many seconds client C must still wait before they can respawn.
/proc/respawn_wait_seconds(client/C)
	if (!C || config.no_respawn_delays || C.next_normal_respawn <= world.realtime)
		return 0
	return ceil((C.next_normal_respawn - world.realtime) / 10)

/// Returns a respawn wait of seconds as minutes and seconds text, or now.
/proc/respawn_wait_text(seconds)
	if (seconds <= 0)
		return "now"
	return "[round(seconds / 60)]:[add_zero("[seconds % 60]", 2)]"

/mob/observer/ghost/Stat()
	. = ..()
	if (. && client.shows_status_tab())
		client.add_stat("<b>Respawn in:</b>", respawn_wait_text(respawn_wait_seconds(client)))

//////////////////////////////////////////////////////////////////////////////
// BREACHING CHARGE: blows one door or window open after a short fuse and
// stuns the people right behind it, without the blast of a full charge.
//////////////////////////////////////////////////////////////////////////////

#define BREACH_FUSE 50

/obj/item/weapon/breaching_charge
	name = "breaching charge"
	desc = "A small shaped charge for blowing a door or window open. Fill it with nitroglycerin, then stick it on the door and step aside."
	icon = 'icons/obj/grenade.dmi'
	icon_state = "plastic-explosive0"
	item_state = "zippo"
	flags = NOBLUDGEON
	w_class = ITEM_SIZE_SMALL
	var/filled = FALSE
	var/tmp/obj/structure/target
	var/tmp/plant_dir = 0
	var/tmp/image/plant_overlay

/obj/item/weapon/breaching_charge/persistence_runtime_var(key)
	return (key in list("target", "plant_dir", "plant_overlay")) || ..()

/obj/item/weapon/breaching_charge/filled
	filled = TRUE

/obj/item/weapon/breaching_charge/examine(mob/user)
	..()
	to_chat(user, filled ? "It is filled and ready to plant." : "It is empty. Pour in nitroglycerin to fill it.")

/obj/item/weapon/breaching_charge/attackby(obj/item/W, mob/user)
	if (!filled && istype(W, /obj/item/weapon/reagent_containers))
		var/obj/item/weapon/reagent_containers/RG = W
		if (RG.reagents && RG.reagents.has_reagent("nitroglycerin", 3))
			RG.reagents.remove_reagent("nitroglycerin", 3)
			filled = TRUE
			to_chat(user, "<span class='notice'>You fill \the [src] with nitroglycerin.</span>")
		else
			to_chat(user, "<span class='warning'>You need 3 units of nitroglycerin to fill it.</span>")
		return
	return ..()

/// Returns TRUE when A is a door or window that can be breached.
/proc/breach_target_ok(atom/A)
	if (istype(A, /obj/structure/simple_door))
		return TRUE
	return istype(A, /obj/structure/window) && !istype(A, /obj/structure/window/barrier)

/obj/item/weapon/breaching_charge/afterattack(atom/A, mob/user, proximity)
	if (!proximity || !breach_target_ok(A))
		return
	if (!filled)
		to_chat(user, "<span class='warning'>\The [src] is empty.</span>")
		return
	if (persistence_save_active())
		to_chat(user, "<span class='warning'>Wait for the save to finish.</span>")
		return
	to_chat(user, "<span class='notice'>You start sticking \the [src] on [A]...</span>")
	if (!do_after(user, 30, A) || !in_range(user, A) || QDELETED(A))
		return
	plant(A, user)

// Hidden in nullspace like other planted charges; the door shows it.
/// Plants the charge on structure `A`, logs it and starts the fuse.
/obj/item/weapon/breaching_charge/proc/plant(obj/structure/A, mob/user)
	if (persistence_save_active())
		return FALSE
	SET_WEAK(target, A)
	plant_dir = user ? get_dir(A, user) : 0
	if (user)
		user.drop_from_inventory(src)
		user.visible_message("<span class='danger'>[user] plants a breaching charge on [A]!</span>", "<span class='danger'>You plant the charge. Five seconds!</span>")
		log_game("[key_name(user)] planted a breaching charge on [A] at ([A.x],[A.y],[A.z])")
	persistence_set_loc(null)
	plant_overlay = image(icon, "plastic-explosive2")
	A.overlays += plant_overlay
	playsound(get_turf(A), 'sound/weapons/armbomb.ogg', 60, TRUE)
	addtimer(CALLBACK(src, PROC_REF(detonate)), BREACH_FUSE)
	return TRUE

/// Blows the charge: breaks the target, stuns people right behind it and deafens others nearby.
/obj/item/weapon/breaching_charge/proc/detonate()
	var/obj/structure/A = target
	SET_WEAK(target, null)
	if (!A || QDELETED(A))
		qdel(src)
		return FALSE
	var/turf/T = get_turf(A)
	A.overlays -= plant_overlay
	playsound(T, "explosion", 80, TRUE)
	for (var/mob/living/human/H in range(2, T))
		// Whoever is right behind the door (not on the planter's side) is stunned;
		// everyone else nearby just has their ears ring.
		var/same_side = plant_dir && (get_dir(T, H) & plant_dir)
		if (same_side || !within_reach(T, H))
			H.ear_deaf = max(H.ear_deaf, 5)
			continue
		H.Weaken(3)
		H.ear_deaf = max(H.ear_deaf, 15)
		H.adjustBruteLoss(5)
		to_chat(H, "<span class='danger'>The blast throws you off your feet!</span>")
	if (istype(A, /obj/structure/window))
		var/obj/structure/window/W = A
		W.shatter()
		if (!QDELETED(W))
			qdel(W)
	else
		A.visible_message("<span class='danger'>[A] is blown off its hinges!</span>")
		qdel(A)
	qdel(src)
	return TRUE

#undef BREACH_FUSE
