// Titan Meter and Orbital Titanfall Call-in (modeled on orbit_artillery.dm warning + impact pattern).

#define TITANFALL_DOME_DELAY 50
#define TITANFALL_WARPFALL_DELAY 20
#define TITANFALL_CRUSH_DAMAGE 180

/mob/living/human
	/// Current Titan build progress (0..100). At 100, the Pilot may call down their Titan.
	var/tmp/titan_meter = 0
	/// Selected Titan chassis archetype: "stryder", "atlas", or "ogre".
	var/tmp/titan_chassis_pref = "atlas"
	/// When TRUE, calls Warpfall (2s drop, no dome shield) instead of standard Dome-Shield drop (5s).
	var/tmp/titan_drop_warpfall = FALSE
	/// Selected Pilot primary weapon id in the Titan Bay.
	var/tmp/pilot_primary_pref = "r201"
	/// Selected Pilot anti-Titan weapon id in the Titan Bay.
	var/tmp/pilot_antititan_pref = "charge_rifle"
	/// Selected Pilot ordnance id in the Titan Bay.
	var/tmp/pilot_ordnance_pref = "arc_grenade"
	/// Weak reference to the Pilot's currently deployed Titan, if any.
	var/tmp/obj/structure/titan/active_titan

/// Adds amount (0..100) to H's Titan build meter and notifies when Titanfall is ready.
/proc/pilot_charge_titan_meter(mob/living/human/H, amount, reason = null)
	if (!istype(H) || !isnum(amount) || amount <= 0)
		return 0
	var/before = H.titan_meter
	H.titan_meter = clamp(H.titan_meter + round(amount), 0, 100)
	if (before < 100 && H.titan_meter >= 100)
		to_chat(H, "<span class='notice'>Standby for Titanfall! Your Titan is ready for orbital drop.</span>")
	else if (reason && H.titan_meter > before)
		to_chat(H, "Titan meter +[H.titan_meter - before]% ([reason]). Total: [H.titan_meter]%.")
	return H.titan_meter

/obj/effect/titanfall_beacon
	name = "orbital Titanfall beacon"
	desc = "A pulsing orbital drop beacon. Clear the landing zone immediately."
	icon = 'icons/effects/frontier_ground.dmi'
	icon_state = "beacon"
	pixel_x = -32
	pixel_y = -32
	layer = TURF_LAYER + 0.45
	anchored = TRUE
	density = FALSE
	var/owner_ckey = ""
	var/chassis_kind = "atlas"
	var/warpfall = FALSE

/// Resolves the Titan chassis type path from a short preference key.
/proc/titan_chassis_path(kind)
	switch (kind)
		if ("stryder") return /obj/structure/titan/stryder
		if ("ogre") return /obj/structure/titan/ogre
	return /obj/structure/titan/atlas

/// Calls down H's Titan onto target_turf (or 2 tiles ahead of H). Returns TRUE when drop is initiated.
/proc/pilot_call_titanfall(mob/living/human/H, turf/target_turf = null)
	if (!istype(H) || H.stat != CONSCIOUS)
		return FALSE
	if (H.titan_meter < 100)
		to_chat(H, "Titan build meter is at [H.titan_meter]%. Reach 100% to call Titanfall.")
		return FALSE
	if (H.active_titan && !QDELETED(H.active_titan))
		to_chat(H, "Your [H.active_titan.name] is already deployed on the field.")
		return FALSE
	var/turf/drop_turf = target_turf
	if (!drop_turf)
		var/turf/step1 = get_step(H, H.dir)
		var/turf/step2 = step1 ? get_step(step1, H.dir) : null
		drop_turf = (step2 && !step2.density) ? step2 : ((step1 && !step1.density) ? step1 : get_turf(H))
	if (!drop_turf || drop_turf.density)
		to_chat(H, "Landing zone is blocked. Aim at clear ground.")
		return FALSE
	H.titan_meter = 0
	var/warp = !!H.titan_drop_warpfall
	var/delay = warp ? TITANFALL_WARPFALL_DELAY : TITANFALL_DOME_DELAY
	var/obj/effect/titanfall_beacon/B = new(drop_turf)
	B.owner_ckey = H.ckey ? H.ckey : "\ref[H]"
	B.chassis_kind = H.titan_chassis_pref
	B.warpfall = warp
	B.fall_in(delay)
	for (var/mob/living/M in range(10, drop_turf))
		to_chat(M, "<span class='warning'>Warning: Orbital Titanfall inbound ([delay / 10] seconds)! Clear the landing zone!</span>")
	addtimer(CALLBACK(GLOBAL_PROC, /proc/titanfall_complete_drop, B, H), delay)
	return TRUE

/// Completes the orbital Titanfall impact at beacon B for owner H.
/proc/titanfall_complete_drop(obj/effect/titanfall_beacon/B, mob/living/human/H)
	if (QDELETED(B))
		return
	var/turf/landing = get_turf(B)
	var/owner_key = B.owner_ckey
	var/kind = B.chassis_kind
	var/is_warp = B.warpfall
	qdel(B)
	if (!landing)
		return
	for (var/mob/living/victim in landing) // any storey
		if (victim == H)
			continue
		victim.adjustBruteLoss(TITANFALL_CRUSH_DAMAGE)
		victim.updatehealth()
		to_chat(victim, "<span class='danger'>Crushed by an orbital Titanfall!</span>")
	for (var/obj/structure/titan/other in landing) // any storey
		other.take_titan_damage(250, "orbital impact")
	var/path = titan_chassis_path(kind)
	var/obj/structure/titan/T = new path(landing)
	T.owner_ckey = owner_key
	SET_WEAK_ON(T, owner_mob, H)
	T.should_save = FALSE
	T.landing_drawn()
	if (!is_warp)
		T.activate_dome_shield(120)
	if (H && !QDELETED(H))
		SET_WEAK_ON(H, active_titan, T)
	for (var/mob/living/M in range(12, landing))
		to_chat(M, "<span class='warning'>A [T.name] slams down from orbit!</span>")

/mob/living/human/verb/call_titanfall()
	set name = "Call Titanfall"
	set category = "Pilot"
	pilot_call_titanfall(src)

#undef TITANFALL_DOME_DELAY
#undef TITANFALL_WARPFALL_DELAY
#undef TITANFALL_CRUSH_DAMAGE
