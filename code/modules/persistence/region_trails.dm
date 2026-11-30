// Trail markers (docs/ocean-regions.md, "Switch-on").
// Lands are reached by walking, riding, sailing or flying off a map edge, so
// players no longer build trail markers and admins no longer place or approve
// trails. Old markers left in a save become signposts (region_posts_retire.dm).
// The type stays: launch pads (space/lander.dm) are trail markers, and saves
// keep their path.

/obj/structure/region_gate/trail_marker
	name = "trail marker"
	desc = "A post marking out a new trail toward distant lands."
	icon = 'icons/obj/structures.dmi'
	icon_state = "propstall1"
	map_storage_saved_vars = "icon_state;dir;name;pixel_x;pixel_y;destination;approved;requested_destination;requester_ckey;approved_by"
	// An old trail an admin once approved; a launch pad once it is set.
	var/approved = FALSE
	var/requested_destination = null
	var/requester_ckey = null
	var/approved_by = null
	// TRUE for gates that leave this world (launch pads, space/lander.dm);
	// a plain trail only joins lands on the same world.
	var/crosses_worlds = FALSE

// The lands this gate may be set for. A plain trail marker leads nowhere new;
// a launch pad lists the worlds a rocket reaches.
/obj/structure/region_gate/trail_marker/proc/peer_choices()
	return list()

// Opens the gate toward region id. Returns TRUE when it did. Only a launch pad
// is still set by players.
/obj/structure/region_gate/trail_marker/proc/approve(id, by)
	return FALSE

// Which world region id lies on: "moon" for the Moon and its colonies
// (survey_region_lunar), "mars" for Mars (region "barren"), else "earth".
/proc/region_world_body(id)
	if(survey_region_lunar(id)) return "moon"
	if(id == "barren") return "mars"
	return "earth"

// TRUE when a trail from this land may lead to region id: both on one world.
/proc/region_trail_same_world(id)
	return istext(id) && region_world_body(id) == region_world_body(shard_group.region)

/obj/structure/region_gate/trail_marker/closed_reason()
	if(!approved)
		return pending_reason()
	return ..()

/obj/structure/region_gate/trail_marker/proc/pending_reason()
	return "No trail leads from here any more: walk, ride or sail off the edge of the land, and you come out where it leads."

/obj/structure/region_gate/trail_marker/travel_refusal(mob/living/human/H)
	if(!approved)
		return pending_reason()
	// A trail marked before this rule must not walk anyone off the world.
	if(!crosses_worlds && destination && !region_trail_same_world(destination))
		return "No trail leads off this world. [region_trail_name(destination)] is reached only by rocket."
	return ..()

/obj/structure/region_gate/trail_marker/ghost_passage_destination()
	return destination || requested_destination

// An unapproved marker anyone built must not catch arriving travellers.
/obj/structure/region_gate/trail_marker/accepts_arrivals()
	return approved

/proc/region_trail_name(id)
	var/list/peer = shard_group.enabled ? shard_group.peers[id] : null
	return peer ? peer["name"] : "[id]"
