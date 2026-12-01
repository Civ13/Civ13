/obj/item/projectile/arrow
	name = "arrow"
	icon_state = "arrow"
	damage = 40
	damage_type = BRUTE
	nodamage = FALSE
	check_armor = "arrow"
	embed = TRUE
	sharp = TRUE
	var/mob_passthrough_check = FALSE
	var/shield_recovery_casing = null

/// Lets the arrow or bolt be recovered, possibly dropping its casing, after hitting defender's shield.
/obj/item/projectile/arrow/proc/recover_from_shield(mob/defender)
	if (!shield_recovery_casing)
		return
	var/projectile_name = "arrow"
	if (istype(src, /obj/item/projectile/arrow/bolt))
		projectile_name = "bolt"
	if (prob(50))
		new shield_recovery_casing(get_turf(defender))
		defender.visible_message(SPAN_WARNING("The [projectile_name] falls to the ground!"))
	else
		defender.visible_message(SPAN_WARNING("The [projectile_name] shatters!"))

/obj/item/projectile/arrow/get_structure_damage()
	if (damage_type == BRUTE)
		return 0
	if (damage_type == BURN)
		return damage/25
	return FALSE

/obj/item/projectile/arrow/on_hit(var/atom/target, var/blocked = FALSE)
	if (..(target, blocked))
		var/mob/living/L = target
		shake_camera(L, 3, 2)

/obj/item/projectile/arrow/attack_mob(var/mob/living/target_mob)
	mob_passthrough_check = FALSE
	return ..()

/obj/item/projectile/arrow/can_embed()
	//prevent embedding if the projectile is passing through the mob
	if (mob_passthrough_check)
		return FALSE
	return ..()

/obj/item/projectile/arrow/check_penetrate(var/atom/A)
	if (!A || !A.density) return TRUE //if whatever it was got destroyed when we hit it, then I guess we can just keep going

	else if (ismob(A))
		if (!mob_passthrough_check)
			return FALSE
		if (ishuman(A))
			damage *= 0.7 //squishy mobs absorb KE
		return TRUE

	var/chance = 0
	if (istype(A, /turf/wall))
		// won't penetrate walls
		chance = 0

	else if (istype(A, /obj/structure))
		chance = round(damage/2) + 20

	if (prob(chance))
		return TRUE

	return FALSE
