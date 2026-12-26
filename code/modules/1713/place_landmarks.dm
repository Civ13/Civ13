// Named landmarks (docs/landmarks.md). Players give a spot a name and one line
// of text - the Old Sawmill, the Hanging Oak - so others can find it and so a
// note on a notice board can point there. Persistent worlds only.
//
// - Naming: Name This Place (IC tab) on the tile you stand on, indoors or out.
//   The landmark is one hidden marker object; it saves with the world.
// - Who: the room describer's rules (room_descriptions.dm). On a registered
//   plot, its deed holder in hand or the faction's registry or works office.
//   Elsewhere a character with a house, and after that only that house.
// - Limits: no two landmarks within PLACE_LANDMARK_SPACING tiles; a house keeps
//   at most PLACE_LANDMARK_HOUSE_MAX on unregistered land.
// - Reading: walking within PLACE_LANDMARK_REACH tiles shows its name and line
//   once, in the Flavor chat tab. Look Around lists the landmarks near you and
//   a faction's notice board lists the ones near it (room_descriptions_view.dm,
//   notice_board_sections_view.dm); each can be walked to with click-to-move
//   when it is close enough.
// The window and chat layout live in the view files; this file holds the data,
// the rules and the actions.

#define PLACE_LANDMARK_NAME_MAX 40
#define PLACE_LANDMARK_TEXT_MAX 200
#define PLACE_LANDMARK_SPACING 5
#define PLACE_LANDMARK_HOUSE_MAX 6
#define PLACE_LANDMARK_REACH 2
#define PLACE_LANDMARK_WALK_RANGE 32

// Lazy runtime indexes (never an eager global list, see civ13-global-init-limit).
/// Every landmark in the world.
var/global/list/place_landmarks = null
/// Tile and storey -> the landmark whose reach covers that position.
var/global/list/place_landmark_reach = null
/// The last notice this body saw during its current approach; never saved.
/mob/living/human/var/tmp/datum/weakref/place_landmark_last_seen

// Its name is set at creation, not declared, so the Crafting Atlas never offers it.
/obj/structure/place_landmark
	needs_world_init = TRUE
	desc = "The name of a place."
	icon = null
	icon_state = null
	invisibility = INVISIBILITY_MAXIMUM
	mouse_opacity = 0
	density = FALSE
	anchored = TRUE
	not_movable = TRUE
	not_disassemblable = TRUE
	var/place_name = ""
	var/place_text = ""
	/// The house of whoever named it; empty on a registered plot, where the plot decides.
	var/author_house = null
	var/author_name = null
	var/edited_at = 0
	/// The runtime reach keys indexed to this landmark.
	var/list/reach_tiles = null

/obj/structure/place_landmark/persistence_runtime_var(key)
	return key == "reach_tiles" || ..()

/obj/structure/place_landmark/storey_fitting_show()
	return

/obj/structure/place_landmark/New()
	..()
	name = "landmark"

/obj/structure/place_landmark/initialize()
	..()
	if (!restoring)
		place_landmark_index()

/obj/structure/place_landmark/after_load()
	..()
	place_landmark_index()

/obj/structure/place_landmark/Destroy()
	place_landmark_unindex()
	if (place_landmarks)
		place_landmarks -= src
	return ..()

// The marker is never hit, pushed, burned or pulled; it is a name, not a thing.
/obj/structure/place_landmark/ex_act(severity)
	return

/obj/structure/place_landmark/bullet_act(obj/item/projectile/P)
	return

/obj/structure/place_landmark/fire_act(temperature)
	return

/obj/structure/place_landmark/attackby(obj/item/W, mob/user)
	return

/obj/structure/place_landmark/attack_hand(mob/user)
	return

/obj/structure/place_landmark/Topic(href, href_list)
	if (href_list["landmark_walk"])
		place_landmark_walk(usr, src)
		return
	return ..()

/// Adds this landmark to the world list and its reach to the tile index.
/obj/structure/place_landmark/proc/place_landmark_index()
	place_landmark_unindex()
	if (QDELETED(src) || !isturf(loc))
		return
	LAZYINITLIST(place_landmarks)
	place_landmarks |= src
	LAZYINITLIST(place_landmark_reach)
	reach_tiles = list()
	for (var/turf/T in range(PLACE_LANDMARK_REACH, loc))
		var/key = place_landmark_reach_key(T, storey_fitting)
		if (!place_landmark_reach[key])
			place_landmark_reach[key] = src
			reach_tiles += key

/// Removes this landmark's reach from the tile index.
/obj/structure/place_landmark/proc/place_landmark_unindex()
	if (place_landmark_reach && islist(reach_tiles))
		for (var/key in reach_tiles)
			if (place_landmark_reach[key] == src)
				place_landmark_reach -= key
	reach_tiles = null

/// Marks the landmark as changed now.
/obj/structure/place_landmark/proc/touch()
	edited_at = world.realtime

// --- Finding landmarks -------------------------------------------------------------

/// Returns the indexed reach key for this turf and storey.
/proc/place_landmark_reach_key(turf/T, storey)
	return "\ref[T]:[storey]"

/// Returns the landmarks within range tiles of atom A on its physical level and storey, nearest first.
/proc/place_landmarks_near(atom/A, range, storey = null)
	. = list()
	var/turf/here = get_turf(A)
	if (!here || !length(place_landmarks))
		return
	if (isnull(storey))
		storey = storey_of(A)
	var/list/dist = list()
	for (var/obj/structure/place_landmark/L in place_landmarks)
		if (QDELETED(L) || L.z != here.z || L.storey_fitting != storey || !length(L.place_name))
			continue
		var/d = get_dist(here, L)
		if (d <= range)
			dist[L] = d
	while (dist.len)
		var/obj/structure/place_landmark/best = null
		for (var/obj/structure/place_landmark/L in dist)
			if (!best || dist[L] < dist[best])
				best = L
		. += best
		dist -= best

/// Returns the landmark standing on the requested storey of turf T, or null.
/proc/place_landmark_at(turf/T, storey = 0)
	if (!isturf(T))
		return null
	for (var/obj/structure/place_landmark/L in T) // any storey: the storey is checked below
		if (!QDELETED(L) && L.storey_fitting == storey)
			return L

/// Returns where landmark L lies from atom A in words, such as "12 paces northeast", or "here".
/proc/place_landmark_bearing(atom/A, obj/structure/place_landmark/L)
	var/turf/from = get_turf(A)
	if (!from || QDELETED(L) || from.z != L.z || storey_of(A) != L.storey_fitting)
		return ""
	var/d = get_dist(from, L)
	if (d < 1)
		return "here"
	return "[d] pace[d == 1 ? "" : "s"] [dir2text(get_dir(from, L))]"

/// Returns TRUE when H could ask click-to-move to walk to landmark L now.
/proc/place_landmark_walkable(mob/living/human/H, obj/structure/place_landmark/L)
	return istype(H) && !QDELETED(L) && isturf(H.loc) && L.z == H.z && storey_of(H) == L.storey_fitting && get_dist(H, L) <= PLACE_LANDMARK_WALK_RANGE

/// Starts click-to-move for H to landmark L. Returns TRUE when a route was asked for.
/proc/place_landmark_walk(mob/living/human/H, obj/structure/place_landmark/L)
	if (!istype(H) || QDELETED(L) || !room_description_can_look(H))
		return FALSE
	if (L.z != H.z || storey_of(H) != L.storey_fitting)
		to_chat(H, SPAN_WARNING("[L.place_name] is on another floor."))
		return FALSE
	if (!place_landmark_walkable(H, L))
		to_chat(H, SPAN_WARNING("[L.place_name] is too far to walk to in one go. Head [dir2text(get_dir(H, L))]."))
		return FALSE
	if (get_turf(L) == get_turf(H))
		return TRUE
	return H.click_route_to(L)

// --- Who may name a place ------------------------------------------------------

/// Returns the number of landmarks house keeps on unregistered land.
/proc/place_landmark_house_count(house)
	. = 0
	for (var/obj/structure/place_landmark/L in place_landmarks)
		if (!QDELETED(L) && length(L.author_house) && faction_house_same(L.author_house, house))
			.++

// Whether H may name or change the place at T, whose landmark (if any) is L.
/// Returns null when H may name the place at T, or text saying why not.
/proc/place_landmark_refusal(mob/living/human/H, turf/T, obj/structure/place_landmark/L)
	if (!map || !map.persistence)
		return "Places can only be named on persistent worlds."
	if (!room_description_can_look(H) || H.incapacitated() || !H.can_use_hands())
		return "You are in no state to do that."
	if (!isturf(T))
		return "Stand on the spot you want to name."
	var/storey = storey_of(H)
	if (storey == AIRCRAFT_SKY_STOREY || storey == SEA_DIVED_STOREY)
		return "Stand on land to name a place here."
	if (!L)
		for (var/obj/structure/place_landmark/other in place_landmarks_near(T, PLACE_LANDMARK_SPACING - 1, storey))
			return "[other.place_name] is only [get_dist(T, other)] pace[get_dist(T, other) == 1 ? "" : "s"] away. Name a spot at least [PLACE_LANDMARK_SPACING] paces from any other landmark."
	var/list/plot = map.land_plot_at(T)
	if (plot)
		if (room_description_holds_deed(H, plot))
			return null
		var/faction = plot[1]
		if (H.civilization == faction && (map.faction_power(H, faction, "registry") || map.faction_power(H, faction, "works")))
			return null
		return "This spot is on land registered with [faction]. Only the deed holder, or its registrar or works office, can name it."
	var/house = faction_house_key(H)
	if (!house)
		return "Only a character with a house can name a place here."
	if (L && length(L.author_house))
		if (faction_house_same(L.author_house, house))
			return null
		return "[L.author_name ? L.author_name : "Someone else"] named this place. Only their house can change it."
	if (!L && place_landmark_house_count(house) >= PLACE_LANDMARK_HOUSE_MAX)
		return "Your house has already named [PLACE_LANDMARK_HOUSE_MAX] places on unregistered land. Clear one first."
	return null

// --- Naming --------------------------------------------------------------------

/// Player verb: names the spot you are standing on, or changes or clears its name.
/mob/living/human/verb/name_this_place()
	set name = "Name This Place"
	set category = "IC"
	set desc = "Give the spot you are standing on a name and a line others read as they pass, so they can find it."
	place_landmark_name_here(src)

// Prompts H for a name and a line for the spot H stands on, then rechecks the
// spot and the right to name it, since H may move or lose the deed meanwhile.
/// Runs the naming prompts for H on H's tile. Returns TRUE when something changed.
/proc/place_landmark_name_here(mob/living/human/H)
	if (!istype(H) || !H.client && !agent_character_for(H))
		return FALSE
	var/turf/T = get_turf(H)
	var/storey = storey_of(H)
	var/obj/structure/place_landmark/L = place_landmark_at(T, storey)
	var/refusal = place_landmark_refusal(H, T, L)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	var/client/asker = H.client
	if (L)
		var/choice = player_alert(H, "This spot is [L.place_name].", "Name This Place", list("Rename", "Clear the name", "Cancel"))
		if (H.client != asker || !choice || choice == "Cancel")
			return FALSE
		if (choice == "Clear the name")
			if (!place_landmark_recheck(H, T, L, storey))
				return FALSE
			to_chat(H, SPAN_NOTICE("[L.place_name] is no longer a landmark."))
			qdel(L)
			return TRUE
	var/typed_name = player_input(H, "Name this place (up to [PLACE_LANDMARK_NAME_MAX] letters), such as the Old Sawmill or the Hanging Oak.", "Name This Place", L ? L.place_name : "", "text", null, TRUE)
	if (isnull(typed_name) || H.client != asker)
		return FALSE
	var/clean_name = room_description_clean(typed_name, PLACE_LANDMARK_NAME_MAX)
	if (!length(clean_name))
		to_chat(H, SPAN_WARNING("A place needs a name."))
		return FALSE
	var/typed_text = player_input(H, "What do passers-by notice here? One line (up to [PLACE_LANDMARK_TEXT_MAX] letters), or leave it empty.", "Name This Place", L ? L.place_text : "", "message", null, TRUE)
	if (isnull(typed_text) || H.client != asker)
		return FALSE
	var/clean_text = room_description_clean(typed_text, PLACE_LANDMARK_TEXT_MAX)
	if (isnull(clean_text))
		clean_text = ""
	if (!place_landmark_recheck(H, T, L, storey))
		return FALSE
	if (!L)
		L = place_landmark_create(H, T)
	L.place_name = clean_name
	L.place_text = clean_text
	L.touch()
	to_chat(H, SPAN_NOTICE("You name this place [clean_name]."))
	return TRUE

/// Returns TRUE when H may still change the spot T (whose landmark was L) after a prompt; tells H why not.
/proc/place_landmark_recheck(mob/living/human/H, turf/T, obj/structure/place_landmark/L, storey)
	if (get_turf(H) != T || storey_of(H) != storey || place_landmark_at(T, storey) != L || (L && QDELETED(L)))
		to_chat(H, SPAN_WARNING("You moved, or the place changed, so nothing was saved."))
		return FALSE
	var/refusal = place_landmark_refusal(H, T, L)
	if (refusal)
		to_chat(H, SPAN_WARNING(refusal))
		return FALSE
	if (persistence_admission_blocked())
		to_chat(H, SPAN_WARNING("The world is saving. Try again in a moment."))
		return FALSE
	return TRUE

/// Makes a new landmark at T named by H, owned by H's house off registered land. Returns it.
/proc/place_landmark_create(mob/living/human/H, turf/T)
	var/obj/structure/place_landmark/L = new(T)
	// The marker is invisible on every floor; do not apply the fitting sprite layer.
	L.storey_fitting = storey_of(H)
	if (!map.land_plot_at(T))
		L.author_house = faction_house_key(H)
	L.author_name = H.real_name
	L.place_landmark_index()
	return L

// --- Walking past ----------------------------------------------------------------

// Called from room_description_step() on every step. Shows a landmark's name
// and line once when its reader walks up to it.
/// Shows the landmark this human just walked up to, once per approach.
/mob/living/human/proc/place_landmark_step()
	if (!place_landmark_reach || !ckey || !client)
		return
	var/obj/structure/place_landmark/L = place_landmark_approach(place_landmark_reach[place_landmark_reach_key(get_turf(src), storey_of(src))])
	if (L)
		to_chat(src, place_landmark_chat_line(L)) // room_descriptions_view.dm

// Returns a landmark to announce once per approach, when the body can read it.
/mob/living/human/proc/place_landmark_approach(obj/structure/place_landmark/L)
	if (QDELETED(L))
		place_landmark_last_seen = null
		return null
	if (place_landmark_last_seen?.resolve() == L)
		return null
	// Someone who cannot see on the way past reads it on a later step instead.
	if (!room_description_can_look(src))
		return null
	place_landmark_last_seen = WEAKREF(L)
	return L

#undef PLACE_LANDMARK_NAME_MAX
#undef PLACE_LANDMARK_TEXT_MAX
#undef PLACE_LANDMARK_SPACING
#undef PLACE_LANDMARK_HOUSE_MAX
#undef PLACE_LANDMARK_REACH
#undef PLACE_LANDMARK_WALK_RANGE
