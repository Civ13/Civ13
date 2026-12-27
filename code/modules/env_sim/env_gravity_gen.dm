// ============================================================
// Environmental simulation - Compact Artificial Gravity Generator
// ------------------------------------------------------------
// 1-tile gravity generator supporting ENV_GRAV_SCOPE_ZONE (local sealed zone)
// and ENV_GRAV_SCOPE_Z (whole z-level). Updates or clears overrides cleanly
// via env_gravity_set_zone() / env_gravity_set_z() on power toggle,
// enable/disable, scope/target change, or Destroy().
// Zero per-tick polling loops; zero CanPass/CheckExit overrides.
// ============================================================

/obj/machinery/env_gravity_generator
	name = "gravity generator"
	desc = "Projects artificial gravity across a sealed room or an entire deck."
	icon = 'icons/obj/modern_structures.dmi'
	icon_state = "uranium_refinery"
	anchored = TRUE
	density = TRUE
	flammable = FALSE
	powerneeded = 20
	powered = TRUE
	/// Operator switch (TRUE = running when powered and anchored).
	var/enabled = TRUE
	/// When TRUE, requires a linked powered cable grid; when FALSE, runs unless powered is FALSE or a dead cable is attached.
	var/requires_cable = FALSE
	/// Override scope: ENV_GRAV_SCOPE_ZONE or ENV_GRAV_SCOPE_Z.
	var/scope = ENV_GRAV_SCOPE_ZONE
	/// Gravity output in Earth-G units (0..ENV_GRAVITY_MAX).
	var/target_gravity = ENV_GRAVITY_EARTH
	/// Runtime tracking of the active override so clears never leak stale targets.
	var/tmp/applied_active = FALSE
	var/tmp/applied_scope = null
	var/tmp/applied_z = 0
	var/tmp/datum/env_zone/applied_zone = null

/obj/machinery/env_gravity_generator/persistence_runtime_var(key)
	return (key in list("applied_active", "applied_scope", "applied_z", "applied_zone")) || ..()

/obj/machinery/env_gravity_generator/New()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		apply_gravity()
	else
		update_icon()

/obj/machinery/env_gravity_generator/after_load()
	..()
	if (isturf(loc) && core_hooks().env_sim_enabled(z))
		apply_gravity()
	else
		update_icon()

/obj/machinery/env_gravity_generator/Destroy()
	clear_gravity()
	return ..()

/// Returns TRUE when this generator has electrical power.
/obj/machinery/env_gravity_generator/proc/has_power()
	if (!powered)
		return FALSE
	if (powersource)
		return draw_cable_power()
	return !requires_cable

/// Returns TRUE when enabled, anchored, and powered.
/obj/machinery/env_gravity_generator/proc/is_operational()
	return enabled && anchored && has_power()

/// Clears any gravity override previously applied by this generator.
/obj/machinery/env_gravity_generator/proc/clear_gravity()
	var/cleared = FALSE
	if (applied_active)
		cleared = TRUE
		if (applied_scope == ENV_GRAV_SCOPE_ZONE)
			if (istype(applied_zone) && !QDELETED(applied_zone))
				env_gravity_set_zone(applied_zone, null)
				if (islist(applied_zone.devices))
					applied_zone.devices -= src
			// Fallback when applied_zone was replaced/QDELETED by a topology rebuild.
			var/turf/T = get_turf(src)
			if (isturf(T))
				var/datum/env_zone/cur = env_zone_at(T, storey_of(src), FALSE)
				if (istype(cur) && !QDELETED(cur))
					if (cur != applied_zone)
						env_gravity_set_zone(cur, null)
					if (islist(cur.devices))
						cur.devices -= src
		else if (applied_scope == ENV_GRAV_SCOPE_Z)
			if (applied_z)
				env_gravity_set_z(applied_z, null)
	else if (istype(applied_zone) && !QDELETED(applied_zone) && islist(applied_zone.devices))
		applied_zone.devices -= src
	applied_active = FALSE
	applied_scope = null
	applied_z = 0
	applied_zone = null
	update_icon()
	return cleared

/// Applies the configured gravity override when operational, or clears it otherwise.
/obj/machinery/env_gravity_generator/proc/apply_gravity(datum/env_zone/explicit_zone = null)
	clear_gravity()
	if (!is_operational())
		update_icon()
		return FALSE
	var/turf/T = get_turf(src)
	if (!isturf(T))
		update_icon()
		return FALSE
	var/g = clamp(isnum(target_gravity) ? target_gravity : ENV_GRAVITY_EARTH, 0, ENV_GRAVITY_MAX)
	if (scope == ENV_GRAV_SCOPE_ZONE)
		var/datum/env_zone/Z = explicit_zone ? explicit_zone : env_zone_at(T, storey_of(src), TRUE)
		if (!istype(Z) || QDELETED(Z))
			update_icon()
			return FALSE
		env_gravity_set_zone(Z, g)
		if (!islist(Z.devices))
			Z.devices = list()
		Z.devices |= src
		applied_zone = Z
		applied_scope = ENV_GRAV_SCOPE_ZONE
		applied_active = TRUE
	else if (scope == ENV_GRAV_SCOPE_Z)
		env_gravity_set_z(T.z, g)
		applied_z = T.z
		applied_scope = ENV_GRAV_SCOPE_Z
		applied_active = TRUE
	update_icon()
	return applied_active

/// Passive zone-device hook: refreshes zone gravity after topology splits/merges,
/// returning FALSE so converged rooms return immediately to O(0) sleep.
/obj/machinery/env_gravity_generator/proc/env_step(dt = 1)
	if (scope != ENV_GRAV_SCOPE_ZONE)
		return FALSE
	if (!is_operational())
		clear_gravity()
		return FALSE
	var/turf/T = get_turf(src)
	if (!isturf(T))
		return FALSE
	var/datum/env_zone/Z = env_zone_at(T, storey_of(src), FALSE)
	if (!istype(Z) || QDELETED(Z))
		return FALSE
	var/g = clamp(isnum(target_gravity) ? target_gravity : ENV_GRAVITY_EARTH, 0, ENV_GRAVITY_MAX)
	if (applied_zone != Z || !applied_active || Z.gravity_override != g)
		if (istype(applied_zone) && !QDELETED(applied_zone) && applied_zone != Z)
			if (islist(applied_zone.devices))
				applied_zone.devices -= src
		env_gravity_set_zone(Z, g)
		if (!islist(Z.devices))
			Z.devices = list()
		Z.devices |= src
		applied_zone = Z
		applied_scope = ENV_GRAV_SCOPE_ZONE
		applied_active = TRUE
		update_icon()
	return FALSE

/// Enables or disables the gravity generator and updates the gravity override immediately.
/obj/machinery/env_gravity_generator/proc/set_enabled(state)
	enabled = state ? TRUE : FALSE
	if (is_operational())
		apply_gravity()
	else
		clear_gravity()
	return applied_active

/// Alias for set_enabled(state) to activate or deactivate the gravity field.
/obj/machinery/env_gravity_generator/proc/set_active(state)
	return set_enabled(state)

/// Sets power availability on the generator and updates the gravity override immediately.
/obj/machinery/env_gravity_generator/proc/set_powered(state)
	powered = state ? TRUE : FALSE
	if (is_operational())
		apply_gravity()
	else
		clear_gravity()
	return applied_active

/// Updates target gravity output (in Earth G) and refreshes any active field.
/obj/machinery/env_gravity_generator/proc/set_target_gravity(g)
	if (!isnum(g))
		return target_gravity
	target_gravity = clamp(g, 0, ENV_GRAVITY_MAX)
	if (applied_active || is_operational())
		apply_gravity()
	return target_gravity

/// Switches between ENV_GRAV_SCOPE_ZONE and ENV_GRAV_SCOPE_Z cleanly.
/obj/machinery/env_gravity_generator/proc/set_scope(new_scope)
	if (new_scope != ENV_GRAV_SCOPE_ZONE && new_scope != ENV_GRAV_SCOPE_Z)
		return scope
	clear_gravity()
	scope = new_scope
	if (is_operational())
		apply_gravity()
	return scope

/obj/machinery/env_gravity_generator/update_icon()
	icon_state = applied_active ? "uranium_refinery_on" : "uranium_refinery"

/obj/machinery/env_gravity_generator/attackby(obj/item/W as obj, mob/user as mob)
	if (istype(W, /obj/item/stack/cable_coil))
		if (powersource)
			to_chat(user, SPAN_WARNING("The gravity generator is already cabled."))
			return
		var/obj/item/stack/cable_coil/CC = W
		var/obj/structure/cable/CB = CC.place_turf(get_turf(src), user, turn(get_dir(user, src), 180))
		if (!CB)
			return
		SET_LAZY(powersource, CB)
		CB.connections |= src
		for (var/obj/structure/cable/N in range(1, CB))
			if (N != CB && N.cable_color == CB.cable_color && N.tiledir == CB.tiledir && ((CB.tiledir == "horizontal" && N.y == CB.y) || (CB.tiledir == "vertical" && N.x == CB.x)))
				CB.connections |= N
				N.connections |= CB
		CB.rebuild_supply()
		to_chat(user, SPAN_NOTICE("You cable \the [src]."))
		apply_gravity()
		return
	return ..()

/obj/machinery/env_gravity_generator/attack_hand(mob/user)
	if (!can_physically_interact(user))
		return
	set_enabled(!enabled)
	to_chat(user, SPAN_NOTICE("You switch \the [src] [enabled ? "on" : "off"]."))

/obj/machinery/env_gravity_generator/examine(mob/user, distance = -1)
	..(user, distance)
	var/scope_name = (scope == ENV_GRAV_SCOPE_Z) ? "deck" : "room"
	to_chat(user, SPAN_NOTICE("Status: [applied_active ? "active" : (enabled ? "standby" : "off")]. Power: [has_power() ? "online" : "offline"]. Scope: [scope_name]. Target gravity: [round(target_gravity, 0.01)] G."))
