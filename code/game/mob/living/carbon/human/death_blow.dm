// The last blow somebody took: which way it went, how hard, with what and where.
//
// Kept for a few seconds so that whoever goes down falls the way they were struck (death_falls.dm). It has nothing to do
// with damage or with who gets the kill (round_facts.dm). Shots, weapons and thrown things are noted in apply_damage(),
// which is told what did the harm, and shots and throws also before they floor somebody; fists, kicks, vehicles, drops
// and blasts say so themselves just before it.

/// Tenths of a second a blow counts for.
#define DEATH_BLOW_LASTS 30

/mob/living/human
	/// The last blow as list("kind" =, "way" = degrees clockwise from north or null, "force" =, "part" =), and when it was.
	var/tmp/list/death_blow = null
	var/tmp/death_blow_at = -1000

/// Returns the part of the body a fall goes by for a zone or an organ: "head", "chest", "belly", or an arm or a leg.
/proc/death_blow_part(zone)
	if (isorgan(zone))
		var/obj/item/organ/O = zone
		zone = istype(O, /obj/item/organ/external) ? O:limb_name : O.parent_organ
	switch (zone)
		if ("head", "eyes", "mouth")
			return "head"
		if ("chest", "belly", "r_arm", "l_arm", "r_leg", "l_leg")
			return zone
		if ("groin")
			return "belly"
		if ("r_hand", "l_hand")
			return "[copytext(zone, 1, 2)]_arm"
		if ("r_foot", "l_foot")
			return "[copytext(zone, 1, 2)]_leg"
	return null

/// Returns the degrees clockwise from north from one place to another.
/proc/death_blow_way(atom/start, atom/goal)
	return arctan(goal.y - start.y, goal.x - start.x)

/// Notes a blow. way is where it drives the body, in degrees clockwise from north, or null for none. force is 1 for one that floors somebody and 3 for one that throws them.
/mob/living/human/proc/note_blow(kind, way, force, zone)
	// Of two things that strike in the same moment the harder one decides, such as a blast and its fragments.
	if (death_blow && death_blow_at == world.time && death_blow["force"] > force)
		return
	death_blow = list("kind" = kind, "way" = way, "force" = force, "part" = death_blow_part(zone))
	death_blow_at = world.time

/// Notes a blow by somebody next to this person.
/mob/living/human/proc/note_blow_by(atom/from, kind, force, zone)
	var/direction = from && from != src ? get_dir(from, src) : 0
	note_blow(kind, direction ? dir2angle(direction) : null, force, zone)

/// Notes what did damage, as apply_damage() is told it. Damage without a thing that struck, such as poison or bleeding, is no blow.
/mob/living/human/proc/note_harm(damage, zone, obj/used_weapon, sharp, edge)
	if (!isobj(used_weapon) || damage <= 0)
		return
	if (istype(used_weapon, /obj/item/projectile))
		var/obj/item/projectile/P = used_weapon
		// Its angle counts anticlockwise from east.
		var/turned = P.get_angle()
		note_blow("shot", isnum(turned) ? 90 - turned : null, clamp(damage / 40, 0.5, 2.4), zone)
		return
	// Held first: a thing somebody caught still says where it was thrown from.
	if (ismob(used_weapon.loc))
		var/cuts = sharp || edge
		if (used_weapon.loc != src)
			note_blow_by(used_weapon.loc, cuts ? "cut" : "blunt", clamp(damage / (cuts ? 32 : 20), 0.3, 2.4), zone)
		return
	if (used_weapon.throwing || used_weapon.throw_source)
		var/turf/start = used_weapon.throw_source
		note_blow("thrown", start && start != loc ? death_blow_way(start, src) : null, clamp(damage / 25, 0.3, 2), zone)

/// Notes a blast that went off at epicenter, of severity 1 (worst) to 3. Whoever stands on it is thrown any way.
/mob/living/human/proc/note_blast(turf/epicenter, severity)
	var/turf/here = get_turf(src)
	if (!here || !epicenter)
		return
	note_blow("blast", here == epicenter ? rand(0, 359) : death_blow_way(epicenter, here), 4 - severity, null)

/// Notes a blast of a severity for whatever it is about to strike: a person, or whoever is in a locker it throws them out of (/obj/structure/closet/ex_act()).
/proc/note_blast_on(atom/movable/struck, turf/epicenter, severity)
	if (ishuman(struck))
		var/mob/living/human/H = struck
		H.note_blast(epicenter, severity)
	else if (istype(struck, /obj/structure/closet))
		for (var/mob/living/human/H in struck)
			H.note_blast(epicenter, min(severity + 1, 3))

/// Returns the last blow if it was only just now, or null.
/mob/living/human/proc/fresh_blow()
	return death_blow && world.time <= death_blow_at + DEATH_BLOW_LASTS ? death_blow : null

#undef DEATH_BLOW_LASTS
