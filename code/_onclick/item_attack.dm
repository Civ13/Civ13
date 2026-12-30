/*
=== Item Click Call Sequences ===
These are the default click code call sequences used when clicking on stuff with an item.

Atoms:

mob/ClickOn() calls the item's resolve_attackby() proc.
item/resolve_attackby() calls the target atom's attackby() proc.

Mobs:

mob/living/attackby() after checking for surgery, calls the item's attack() proc.
item/attack() generates attack logs, sets click cooldown and calls the mob's attacked_with_item() proc. If you override this, consider whether you need to set a click cooldown, play attack animations, and generate logs yourself.
mob/attacked_with_item() should then do mob-type specific stuff (like determining hit/miss, handling shields, etc) and then possibly call the item's apply_hit_effect() proc to actually apply the effects of being hit.

Item Hit Effects:

item/apply_hit_effect() can be overridden to do whatever you want. However "standard" physical damage based weapons should make use of the target mob's hit_with_weapon() proc to
avoid code duplication. This includes items that may sometimes act as a standard weapon in addition to having other effects (e.g. stunbatons on harm intent).
*/

/// Hands attacking with this to attack_obj.
/atom/proc/resolve_attack_obj(atom/A, mob/user, icon_x, icon_y)
	return src.attack_obj(A, user, icon_x, icon_y)

/// Hands attacking with this to attack_turf.
/atom/proc/resolve_attack_turf(atom/A, mob/user, icon_x, icon_y)
	return src.attack_turf(A, user, icon_x, icon_y)

/// Resolves an attack on A with this item by user, trying tool work and turf attacks first. Returns TRUE when resolved.
/obj/item/proc/resolve_attackby(atom/A, mob/user, icon_x, icon_y) //resolving attack of atom A by src item in active hand of user
	var/resolved = FALSE
	add_fingerprint(user)
	// A tool softer than what it cuts is slow and wears (tool_wear.dm).
	if (tool_meets_work(src, A, user))
		return TRUE
	// A crowbar, shovel or hammer hides a cable or pipe, or opens hidden ones (hidden_runs.dm).
	if (hidden_runs_attackby(src, A, user))
		return TRUE
	if (isturf(A))
		resolved = src.resolve_attack_turf(A, user, icon_x, icon_y)
		if (resolved)
			return TRUE
	// A hard tool struck against powder or fuel can spark (tool_materials.dm).
	if (A.struck_by_tool(src, user))
		return TRUE
	silver_poison_test(src, A, user) // poison_food.dm: shows only, never takes the click
	// A machine part fits whatever was built with that kind of part, and fat or
	// oil greases its moving parts (machine_slots.dm).
	if (machine_click_maintain(src, A, user))
		return TRUE
	// A plug-in adapter fits an appliance that runs on one current only (power_strips.dm).
	if (power_adapter_attackby(src, A, user))
		return TRUE
	// Sewing and salvage in an Outbreak world (outbreak/workshop.dm).
	if (outbreak_work_on(src, A, user))
		return TRUE
	resolved = A.attackby(src, user, icon_x, icon_y)
	if (resolved)
		return TRUE
	if (isobj(A))
		resolved = src.resolve_attack_obj(A, user, icon_x, icon_y)
		if (resolved)
			return TRUE
	return FALSE

/// Called when the item is used in hand by user. Returns FALSE by default.
/obj/item/proc/attack_self(mob/user, icon_x, icon_y) // called when the item is in the active hand, and clicked; alternately, there is an 'activate held object' verb or you can hit Z.
	return FALSE //procedure prototype; if not defined in the child object, it returns FALSE, as it does not resolve the action to complete

/// user uses item W on this atom. Returns TRUE when it handled the action.
/atom/proc/attackby(obj/item/W, mob/user, icon_x, icon_y) 
	return FALSE //procedure prototype; if not defined in the child object, it returns FALSE, as it does not resolve the action to complete

/// user attacks turf attacked with this. Returns TRUE when handled.
/atom/proc/attack_turf(turf/attacked, mob/user, icon_x, icon_y) 
	return FALSE //procedure prototype; if not defined in the child object, it returns FALSE, as it does not resolve the action to complete

/// user attacks object attacked with this. Returns TRUE when handled.
/atom/proc/attack_obj(obj/attacked, mob/user, icon_x, icon_y) 
	return FALSE //procedure prototype; if not defined in the child object, it returns FALSE, as it does not resolve the action to complete

/atom/movable/attackby(obj/item/W, mob/user, icon_x, icon_y)
	if (!(W.flags & NOBLUDGEON) && !(istype(W, /obj/item/weapon/covers)))
		user.visible_message("<span class='danger'>[src] has been hit by [user] with \the [W].</span>", "<span class = 'notice'>You hit the [src] with \the [W].</span>")
	return

/mob/living/attackby(obj/item/I, mob/user, icon_x, icon_y)
	if (!ismob(user))
		return FALSE
	if (offline_sleep_refuses(user))
		return TRUE
	if (tree_melee_refused(user, src))
		return TRUE
	if (can_operate(src) && do_surgery(src,user,I)) //Surgery
		if (I.can_do_surgery(src,user))
			return TRUE
		else 
			return FALSE
	// The zone doll, the random toggle or the combat stance (combat_stance.dm).
	var/tgt = user.resolve_attack_zone(src, I, COMBAT_ATTACK_WEAPON)
	if (I.force && !(I.flags & NOBLUDGEON) && user != src && (user.a_intent != I_HELP || !ishuman(user) || !ishuman(src))) // help holds back
		note_struck_by(user, tgt, user.attacking_arm())
	return I.attack(src, user, tgt)

/// Proximity_flag is TRUE if this afterattack was called on something adjacent, in your square, or on your person.
/// Click parameters is the params string from byond Click() code, see that documentation.
/obj/item/proc/afterattack(atom/target, mob/user, proximity_flag, params)
	if (istype(target, /obj/structure/table))
		if(!proximity_flag) return // if this afterattack was not called on something adjacent/in reach, to prevent the item from turning invisible (wrenches/hammers).
		var/list/click_params = params2list(params)
		//Center the icon where the user clicked.
		pixel_x = (text2num(click_params["icon-x"]) - 16)
		pixel_y = (text2num(click_params["icon-y"]) - 16)
		layer = creature_depth_true_layer(user) + 0.1
		if (!isnum(click_params))
			return
	return

///I would prefer to rename this attack_as_weapon(), but that would involve touching hundreds of files.
/obj/item/proc/on_weapon_contact(mob/living/target, mob/living/user, hit_zone = null)
	return

/// Performs a melee attack on M by user with this item, spending stamina. Returns TRUE when the attack was made.
/obj/item/proc/attack(mob/living/M, mob/living/user, var/target_zone)
	if (!force || (flags & NOBLUDGEON))
		return FALSE
	if (M == user && user.a_intent != I_HARM)
		return FALSE
	if (user.holds_back_weapon(M, src)) // intent_body.dm
		return FALSE
	if (outbreak_truce(user, M))
		return FALSE
	if (user.pacifist)
		to_chat(src, "<font color='yellow'><big><b>I don't want to fight!</b></big></font>")
		return FALSE
	var/effort = 1
	if (ishuman(user))
		var/mob/living/human/H = user
		H.pilot_break_cloak()
		var/activity = H.in_combat_reaction ? null : "Power"
		var/cost = H.combat_weapon_swing_stamina(src)
		effort = H.exert_stamina(activity, cost)
		if (!effort && activity && H.stamina_weight(activity) == "Push")
			effort = H.exert_stamina(null, cost)
		if (!effort)
			to_chat(H, "<span class='warning'>You need to catch your breath!</span>")
			return
	user.lastattacked = M
	M.lastattacker = user
	if (round_facts)
		round_facts.record_hit(M, user, name)
	if (!no_attack_log)
		user.append_attack_log("\[[time_stamp()]\]<font color='red'> Attacked [M.name] ([M.ckey])([M.stat]) with [name] (INTENT: [uppertext(user.a_intent)]) (DAMTYE: [uppertext(damtype)])</font>")
		M.append_attack_log("\[[time_stamp()]\]<font color='orange'> Attacked by [user.name] ([user.ckey]) with [name] (INTENT: [uppertext(user.a_intent)]) (DAMTYE: [uppertext(damtype)])</font>")
		msg_admin_attack("[key_name(user)] attacked [key_name(M)] with [name] (INTENT: [uppertext(user.a_intent)]) (DAMTYE: [uppertext(damtype)])", key_name(user), key_name(M))
	// Only a funded Push shortens this swing's cooldown, never an automatic reaction.
	user.setClickCooldown(effort > 1 && cooldownw > 0 ? max(1, round(cooldownw * 0.8)) : cooldownw)
	user.do_attack_animation(M)
	if (ishuman(user))
		var/mob/living/human/swinger = user
		swinger.outbreak_swing(src)
	var/hit_zone = M.resolve_item_attack(src, user, target_zone)
	if (hit_zone)
		apply_hit_effect(M, user, hit_zone, effort)
	return TRUE

/// Applies the result of a successful melee hit on target by user, including sound and damage.
/obj/item/proc/apply_hit_effect(mob/living/target, mob/living/user, var/hit_zone, effort = 1) //Called when a weapon is used to make a successful melee attack on a mob. Returns the blocked result
	if (hitsound)
		playsound(loc, hitsound, 50, TRUE, -1)
	var/power = force * effort
	// A weapon school's practice and damage (martial_weapons.dm).
	power *= martial_weapon_hit(user, src, target)
	return target.hit_with_weapon(src, user, power, hit_zone)
