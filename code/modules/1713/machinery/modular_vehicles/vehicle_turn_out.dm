// ============================================================
// Turning out: standing up in a turret's hatch
// ------------------------------------------------------------
// The commander or the gunner of a vehicle's turret can stand up in the
// hatch over their seat (Turn Out) and duck back in (Turn In) without leaving
// the seat. Turned out, only their upper body shows above the turret, the
// same way a gunner stands at a roof gun mount (vehicle_conversions.dm):
//
//   - they see over walls like someone on the roof (los_terrain.dm) and
//     their view widens a little (climb_view.dm, captain_view.dm);
//   - a shot aimed at them reaches them before the vehicle's armour
//     (projectile.dm), as it does a roof rider;
//   - they keep their seat's controls: the commander's periscope and the
//     gunner's turret controls;
//   - leaving the seat, passing out or driving under a roof ducks them in.
//
// Nothing here is saved: a restored crew member sits turned in.
// ============================================================

// Over the turret's roof picture (layer 13, turret.dm).
#define TURN_OUT_LAYER 13.2
// A turret hatch is narrower than a roof gun mount's ring: its rim hides the
// hands and hips too, so the hatch mask is applied again this many pixels higher.
#define TURN_OUT_MASK_RAISE 4

// The seat this human stands up in, while turned out.
/mob/living/human/var/tmp/obj/structure/bed/chair/turned_out_seat = null
/mob/living/human/var/tmp/turned_out_old_layer = null

/// Returns the turret whose commander or gunner seat this human sits in, or null.
/mob/living/human/proc/turn_out_turret()
	if (istype(buckled, /obj/structure/bed/chair/commander))
		var/obj/structure/bed/chair/commander/C = buckled
		return C.turret
	if (istype(buckled, /obj/structure/bed/chair/gunner))
		var/obj/structure/bed/chair/gunner/G = buckled
		return G.turret
	return null

/// Returns TRUE while this human stands turned out in a turret hatch.
/mob/living/human/proc/turned_out()
	return turned_out_seat && buckled == turned_out_seat && isturf(loc)

/// Returns TRUE when this human's upper body is up through a roof hatch: turned out of a turret, or at a roof gun mount.
/mob/living/human/proc/in_roof_hatch()
	return !isnull(gun_mount_old_layer) || turned_out()

// From apply_water_mask() (update_icons.dm), after the hatch mask itself.
/// Hides a turned out human from the chest down: the hatch mask again, a little higher.
/mob/living/human/proc/turn_out_raise_mask(icon/mask_icon)
	if (!turned_out())
		return
	var/raised = filter(type="alpha", icon=mask_icon, y=TURN_OUT_MASK_RAISE, flags=MASK_INVERSE)
	filters += raised
	if (creature_depth_hidden) // one group, cut as one (apply_water_mask())
		return
	for (var/image/img in overlays_standing)
		img.filters += raised

/// Returns TRUE when mob M stands up through a vehicle's roof hatch.
/proc/los_in_roof_hatch(mob/M)
	if (!ishuman(M))
		return FALSE
	var/mob/living/human/H = M
	return H.in_roof_hatch()

/// Returns text explaining why this human cannot turn out of a hatch now, or null if they can.
/mob/living/human/proc/turn_out_refusal()
	var/obj/structure/turret/T = turn_out_turret()
	if (!T)
		return "Only a turret's commander or gunner can turn out of its hatch."
	if (istype(T, /obj/structure/turret/built/gun_mount))
		return "You already stand up at the gun."
	var/obj/structure/vehicleparts/frame/F = locate() in loc
	if (!F || !F.axis || F.noroof)
		return "There is no hatch over you."
	if ((locate(/obj/roof) in loc) || vehicle_overhead_storey(loc, src))
		return "There is a roof right over the hatch."
	if (stat || paralysis || stunned || weakened || sleeping > 0 || restrained())
		return "You can't do that right now."
	return null

/// Stands this human up in the hatch over their turret seat at once. Returns FALSE if refused.
/mob/living/human/proc/turn_out_now()
	if (turned_out())
		return TRUE
	var/why = turn_out_refusal()
	if (why)
		to_chat(src, SPAN_WARNING(why))
		return FALSE
	turned_out_seat = buckled
	if (isnull(turned_out_old_layer))
		turned_out_old_layer = creature_depth_true_layer(src)
	draw_at_layer(TURN_OUT_LAYER)
	update_fire(1) // only the upper body shows above the hatch (water_mask_state, update_icons.dm)
	vehicle_deck_refresh_sight()
	visible_message(SPAN_NOTICE("[src] stands up in the hatch."), SPAN_NOTICE("You stand up in the hatch. You can see over walls, and anyone can shoot at you. Use Turn In to duck back down."))
	return TRUE

/// Ducks this human back down into their seat. why, if given, is what they are told.
/mob/living/human/proc/turn_in(why = null)
	if (!turned_out_seat && isnull(turned_out_old_layer))
		return
	turned_out_seat = null
	if (layer == TURN_OUT_LAYER)
		draw_at_layer(isnull(turned_out_old_layer) ? initial(layer) : turned_out_old_layer)
	turned_out_old_layer = null
	update_fire(1)
	vehicle_deck_refresh_sight()
	if (why)
		to_chat(src, why)

// From Life() (vehicle_decks.dm): ducks back in once the seat, the hatch or
// consciousness is gone.
/// Ducks this human back in when they can no longer stand turned out.
/mob/living/human/proc/turn_out_check()
	if (!turned_out_seat)
		return
	if (!turned_out() || !turn_out_turret())
		turn_in()
		return
	if (stat || paralysis || stunned || weakened || sleeping > 0)
		turn_in(SPAN_WARNING("You slump back down into the hatch."))
		return
	// A roof, or a building's upper floor over the road (vehicle_ground.dm).
	var/atom/overhead = (locate(/obj/roof) in loc) || vehicle_overhead_storey(loc, src)
	if (overhead)
		turn_in(SPAN_WARNING("You duck back in under \the [overhead]!"))
		return
	draw_at_layer(TURN_OUT_LAYER)

/mob/living/human/verb/turn_out_verb()
	set name = "Turn Out"
	set category = "IC"
	set desc = "Stand up in the hatch over your turret seat to see over walls. You can be shot while you are up."
	if (turned_out())
		to_chat(src, SPAN_WARNING("You are already standing in the hatch."))
		return
	turn_out_now()

/mob/living/human/verb/turn_in_verb()
	set name = "Turn In"
	set category = "IC"
	set desc = "Duck back down into your turret seat."
	if (!turned_out())
		to_chat(src, SPAN_WARNING("You are not standing in a hatch."))
		return
	turn_in(SPAN_NOTICE("You duck back down into the turret."))

#undef TURN_OUT_LAYER
#undef TURN_OUT_MASK_RAISE
