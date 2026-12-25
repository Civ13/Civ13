// Full-source probe: loft storeys prototype (loft_storeys.dm), a second
// storey on the same level. Up and down the stairs, walking the loft, walls
// and edges, who sees whom, reach between storeys, things put down up there,
// the loft going away under someone, and the real-level stairs camera ease.
/world
	hub = ""
	visibility = 0
	maxx = 30
	maxy = 30
	maxz = 1
	fps = 20
	turf = /turf/floor/plating/loft_storeys_probe
	area = /area

/world/OpenPort(port)
	if (port == "none")
		return ..("none")
	return FALSE

/world/Topic()
	return null

/client/New()
	del(src)

/obj/map_metadata/loft_storeys_probe/New()
	map = src

/turf/floor/plating/loft_storeys_probe

/mob/living/human/loft_storeys_probe/human_subtile_authority(client/owner)
	return TRUE

var/loft_storeys_probe_checks = 0

/proc/lee_placeholder_ground()
	var/mob/living/human/loft_storeys_probe/ground = loft_storeys_probe_actor(21, 21, "Mo")
	return ground
var/list/loft_storeys_probe_hits = list()
var/loft_storeys_probe_hit_damage = 0

// A shot that always hits whoever it is tested against, so the boards decide.
/obj/item/projectile/loft_storeys_probe_shot
	damage = 40

/obj/item/projectile/loft_storeys_probe_shot/attack_mob(mob/living/target_mob, distance, miss_modifier = 0)
	loft_storeys_probe_hits += target_mob
	loft_storeys_probe_hit_damage = damage
	return TRUE

/obj/item/projectile/loft_storeys_probe_shot/on_impact(atom/A, play_sound = TRUE)
	return

/proc/loft_storeys_probe_assert(ok, label)
	loft_storeys_probe_checks++
	if (!ok)
		throw EXCEPTION(label)

/proc/loft_storeys_probe_actor(tx, ty, char_name)
	var/mob/living/human/loft_storeys_probe/H = new(locate(tx, ty, 1))
	H.canmove = TRUE
	H.stat = CONSCIOUS
	H.lastarea = get_area(H)
	H.real_name = char_name
	H.name = char_name
	return H

/proc/loft_storeys_probe_run()
	config = new
	config.webhook_can_fire = FALSE
	makeDatumRefLists()
	GLOB.all_observable_events = list()
	GLOB.global_listen_count = list()
	GLOB.event_sources_count = list()
	GLOB.event_listen_count = list()
	GLOB.moved_event = new
	GLOB.dir_set_event = new
	GLOB.destroyed_event = new
	GLOB.stat_set_event = new
	GLOB.name_set_event = new
	movementMachine = new
	map = new /obj/map_metadata/loft_storeys_probe
	loft_storeys_probe_assert(world.byond_version == 516 && world.byond_build == 1694, "pinned_native_engine")

	// Stairs at 10,10 climbing north; loft floor 8..12 x 11..13, a wall at 12,12.
	var/obj/structure/loft_stairs/S = new(locate(10, 10, 1))
	S.dir = NORTH
	for (var/x = 8 to 12)
		for (var/y = 11 to 13)
			new /obj/structure/loft(locate(x, y, 1))
	new /obj/structure/loft/wall(locate(12, 12, 1))
	loft_storeys_probe_assert(world.maxz == 1, "no_level_added")
	// Storey levels: no cap in the core but BYOND's own levels; the first ones keep the levels saves already hold.
	var/list/storey_levels_seen = list()
	var/storey_levels_ok = TRUE
	for (var/n in -33 to 36)
		if (!n)
			continue
		var/lv = storey_hide_level(n)
		if (!lv || lv < 30 || lv > 99 || lv == 60 || storey_levels_seen["[lv]"] || storey_from_hide_level(lv) != n)
			storey_levels_ok = FALSE
		storey_levels_seen["[lv]"] = TRUE
	loft_storeys_probe_assert(storey_levels_ok && storey_levels_seen.len == 69, "storeys_33_down_to_36_up_each_their_own_level")
	loft_storeys_probe_assert(storey_hide_level(1) == 30 && storey_hide_level(2) == 31 && storey_hide_level(3) == 32 && storey_hide_level(-1) == 35 && storey_hide_level(-2) == 36, "first_storeys_keep_their_saved_levels")
	loft_storeys_probe_assert(!storey_hide_level(37) && !storey_hide_level(-34) && !storey_hide_level(0) && !storey_hide_level(1.5) && !storey_from_hide_level(60) && !storey_from_hide_level(100) && !storey_from_hide_level(25), "past_the_last_level_is_no_storey")
	loft_storeys_probe_assert(S.top_turf() == locate(10, 11, 1) && loft_walkable(S.top_turf()), "stairs_lead_to_the_loft")
	loft_storeys_probe_assert(!loft_walkable(locate(12, 12, 1)) && loft_at(locate(12, 12, 1)), "wall_not_walkable")
	loft_storeys_probe_assert(!loft_walkable(locate(10, 15, 1)), "no_loft_no_floor")

	var/mob/living/human/loft_storeys_probe/ann = loft_storeys_probe_actor(10, 10, "Ann")
	var/mob/living/human/loft_storeys_probe/bob = loft_storeys_probe_actor(10, 12, "Bob")
	loft_storeys_probe_assert(bob.see_invisible < 30, "ground_sight")
	var/obj/structure/loft/L = loft_at(locate(10, 12, 1))
	loft_storeys_probe_assert(L.invisibility > bob.see_invisible, "loft_hidden_from_the_room_below")

	// The room below sees a faint picture of each loft piece overhead.
	var/pieces = 0
	for (var/obj/structure/loft/piece in world)
		pieces++
		var/obj/effect/loft_ghost/G = piece.ghost
		loft_storeys_probe_assert(istype(G) && G.piece == piece && G.loc == piece.loc, "ghost_per_piece")
		loft_storeys_probe_assert(G.invisibility <= bob.see_invisible, "ghost_seen_from_the_room_below")
		loft_storeys_probe_assert(G.alpha > 0 && G.alpha < 128 && G.color && (G.appearance_flags & KEEP_TOGETHER), "ghost_see_through_as_one_picture")
		loft_storeys_probe_assert(!G.mouse_opacity && !G.should_save && !G.density && !G.opacity && !G.vis_contents.len && !length(G.verbs), "ghost_unclickable_unsaved")
		loft_storeys_probe_assert(G.icon == piece.icon && G.icon_state == piece.icon_state && G.name == "the floor above", "ghost_looks_like_the_piece")
		loft_storeys_probe_assert(G.layer > bob.layer && G.layer < 8.8 && G.layer < piece.layer, "ghost_over_the_room_under_the_figure_and_boards")
		loft_storeys_probe_assert(!is_on_loft(G) && !loft_reach_blocked(bob, G), "ghost_is_not_a_loft_piece")
	var/ghosts = 0
	for (var/obj/effect/loft_ghost/G in world)
		ghosts++
	loft_storeys_probe_assert(pieces == 16 && ghosts == pieces, "one_ghost_each")
	loft_storeys_probe_assert(L.persistence_runtime_var("ghost"), "ghost_not_saved_with_the_piece")
	// A rail added to a gallery tile shows on its picture, kept at the picture's layer.
	var/obj/structure/loft/railed = loft_at(locate(8, 11, 1))
	railed.overlays += image('icons/obj/railing.dmi', "railing0", dir = SOUTH, layer = 9.6)
	var/obj/effect/loft_ghost/rail_ghost = railed.ghost
	railed.loft_ghost_show()
	loft_storeys_probe_assert(railed.ghost == rail_ghost && rail_ghost.overlays.len == 1 && rail_ghost.layer < 8.8 && rail_ghost.alpha < 128 && !rail_ghost.mouse_opacity && !rail_ghost.invisibility, "rail_on_the_ghost")
	// A piece with no tile has no picture.
	var/obj/structure/loft/nowhere_piece = new
	loft_storeys_probe_assert(!nowhere_piece.ghost, "no_ghost_off_the_map")
	qdel(nowhere_piece)

	// Up.
	loft_storeys_probe_assert(isnull(ann.loft_climb_refusal(S)), "may_climb")
	loft_storeys_probe_assert(ann.loft_climb(S), "climbed")
	loft_storeys_probe_assert(ann.loc == locate(10, 11, 1) && ann.z == 1 && ann.loft_floor, "on_the_loft_same_level")
	loft_storeys_probe_assert(ann.see_invisible >= L.invisibility, "sees_the_loft")
	loft_storeys_probe_assert(ann.invisibility <= bob.see_invisible, "seen_going_up_the_stairs")
	ann.loft_moved_at -= 10
	ann.loft_check()
	loft_storeys_probe_assert(ann.invisibility > bob.see_invisible, "hidden_from_the_room_below")
	loft_storeys_probe_assert(ann.layer > L.layer && L.layer > bob.layer, "drawn_over_the_room_below")
	loft_storeys_probe_assert(findtext(ann.loft_climb_refusal(S), "already"), "one_storey_at_a_time")
	ann.update_sight()
	loft_storeys_probe_assert(ann.see_invisible >= L.invisibility, "sight_survives_update")

	// The room below gets a sign that someone is overhead; Ann gets a label.
	var/obj/effect/loft_tread/tread = ann.loft_tread
	loft_storeys_probe_assert(istype(tread) && tread.loc == ann.loc && tread.walker == ann, "shadow_overhead_made")
	loft_storeys_probe_assert(tread.invisibility <= bob.see_invisible, "shadow_seen_from_the_room_below")
	loft_storeys_probe_assert(!tread.mouse_opacity && !tread.should_save && !tread.density, "shadow_unclickable_unsaved")
	loft_storeys_probe_assert(tread.name == "someone overhead" && !findtext(tread.desc, "Ann") && !tread.vis_contents.len && !length(tread.verbs), "figure_names_nobody")
	loft_storeys_probe_assert(tread.alpha > 0 && tread.alpha < 128 && tread.color && (tread.appearance_flags & KEEP_TOGETHER), "figure_see_through_as_one_picture")
	loft_storeys_probe_assert(tread.icon == ann.icon && tread.icon_state == ann.icon_state && tread.dir == ann.dir && tread.overlays.len == ann.overlays.len, "figure_looks_like_the_walker")
	loft_storeys_probe_assert(!tread.maptext && !tread.opacity && tread.plane == initial(tread.plane), "figure_is_only_a_picture")
	loft_storeys_probe_assert(!tread.refresh(), "figure_not_redrawn_when_nothing_changed")
	// Clothes and held things keep their own layers: drawn with the body while up.
	loft_storeys_probe_assert((ann.appearance_flags & KEEP_TOGETHER) && ann.loft_kept_together, "walker_drawn_with_their_clothes")
	ann.appearance_flags &= ~KEEP_TOGETHER
	ann.loft_check()
	loft_storeys_probe_assert(ann.appearance_flags & KEEP_TOGETHER, "drawn_together_put_right")
	loft_storeys_probe_assert(ann.persistence_runtime_var("loft_kept_together"), "drawing_state_not_saved")
	// Turning on the spot shows on the figure at the next tick; nothing else of it changes.
	ann.dir = (ann.dir == WEST) ? EAST : WEST
	ann.loft_check()
	loft_storeys_probe_assert(tread.dir == ann.dir, "figure_turns_with_the_walker")
	loft_storeys_probe_assert(tread.name == "someone overhead" && !tread.mouse_opacity && tread.layer < L.layer && tread.alpha < 128, "figure_stays_a_figure_when_redrawn")
	loft_storeys_probe_assert(tread.invisibility <= bob.see_invisible && ann.invisibility > bob.see_invisible, "figure_seen_walker_hidden")
	loft_storeys_probe_assert(tread.layer > bob.layer && tread.layer < L.layer && tread.layer < 10.1, "shadow_over_the_room_under_the_boards_and_roof")
	loft_storeys_probe_assert(tread.layer > L.ghost.layer && tread.alpha > L.ghost.alpha, "figure_reads_over_the_ghost_floor")
	loft_storeys_probe_assert(istype(ann.loft_label) && !ann.loft_label.mouse_opacity && !ann.loft_label.should_save && findtext(ann.loft_label.maptext, "On the loft"), "loft_label_made")
	loft_storeys_probe_assert(ann.persistence_runtime_var("loft_tread") && ann.persistence_runtime_var("loft_label"), "cues_not_saved_with_the_person")

	// Reach and melee between storeys: Bob stands under the loft.
	loft_storeys_probe_assert(loft_reach_blocked(ann, bob) && loft_reach_blocked(bob, ann), "no_reach_between_storeys")
	loft_storeys_probe_assert(tree_melee_blocked(ann, bob) && tree_melee_blocked(bob, ann), "no_melee_between_storeys")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, L) && loft_reach_blocked(bob, L), "loft_floor_reach")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, S) && !loft_reach_blocked(bob, S), "stairs_reachable_from_both")
	loft_storeys_probe_assert(loft_reach_blocked(ann, get_turf(bob)), "no_reaching_the_floor_below")

	// Walking the loft: across, into the wall, off the edge.
	loft_storeys_probe_assert(ann.loft_step(EAST) && ann.loc == locate(11, 11, 1) && ann.loft_floor == loft_at(ann.loc), "walk_across")
	loft_storeys_probe_assert(ann.loft_tread == tread && tread.loc == ann.loc && tread.dir == EAST, "shadow_follows_the_walker")
	// Drawn through a depth image, the walker has a render target, and nothing else may have one of that name.
	ann.creature_depth_hide()
	tread.refresh(TRUE)
	loft_storeys_probe_assert(ann.render_target && copytext(tread.render_target, 1, 2) == "*" && tread.render_target != ann.render_target, "figure_is_not_the_source_of_the_walker")
	ann.creature_depth_show()
	tread.refresh(TRUE)
	loft_storeys_probe_assert(!tread.render_target, "figure_draws_itself_again")
	loft_storeys_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 12, 1), "walk_north")
	loft_storeys_probe_assert(tread.loc == locate(11, 12, 1), "shadow_follows_again")
	loft_storeys_probe_assert(!ann.loft_step(EAST) && ann.loc == locate(11, 12, 1), "wall_blocks")
	loft_storeys_probe_assert(ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1), "walk_north_again")
	loft_storeys_probe_assert(!ann.loft_step(NORTH) && ann.loc == locate(11, 13, 1) && ann.loft_floor, "edge_stops")

	// Line of sight: Bob is under the loft and never sees anyone up on it.
	// Cy, out in the open room south of the gallery, sees Ann only at the edge.
	var/mob/living/human/loft_storeys_probe/eve = loft_storeys_probe_actor(10, 8, "Eve")
	loft_storeys_probe_assert(!tread.seen_by(bob), "under_the_loft_sees_nobody_up_there")
	loft_storeys_probe_assert(tread.at_edge && tread.seen_by(eve), "back_edge_seen_from_the_room")
	ann.loft_step(SOUTH)
	ann.loft_step(WEST)
	loft_storeys_probe_assert(ann.loc == locate(10, 12, 1) && !tread.at_edge && !tread.seen_by(eve), "deep_on_the_loft_out_of_sight")
	ann.loft_step(SOUTH)
	loft_storeys_probe_assert(ann.loc == locate(10, 11, 1) && tread.at_edge && tread.seen_by(eve) && !tread.seen_by(bob), "at_the_rail_seen_from_the_room")
	loft_storeys_probe_assert(loft_treads && (tread in loft_treads), "figure_listed_for_sight_checks")
	loft_storeys_probe_assert(!loft_near_open_edge(locate(10, 12, 1)) && loft_near_open_edge(locate(8, 12, 1)), "open_edge_found")
	// A viewer 13 tiles off who pans the camera 3 tiles that way sees the figure's tile on screen.
	loft_storeys_probe_assert(!loft_view_covers(locate(10, 11, 1), "21x15", 0, 0, locate(23, 11, 1)) && loft_view_covers(locate(10, 11, 1), "21x15", 3 * world.icon_size, 0, locate(23, 11, 1)), "panned_camera_counts_for_figure_sight")
	loft_storeys_probe_assert(!loft_view_covers(locate(10, 11, 1), "21x15", -3 * world.icon_size, 0, locate(23, 11, 1)), "pan_away_not_counted")
	var/image/blank = loft_sight_blank(ann)
	loft_storeys_probe_assert(blank.loc == ann && blank.override && !blank.mouse_opacity && !blank.icon, "hidden_walker_blank_draws_nothing_and_is_out_of_the_menu")
	qdel(eve)
	ann.loft_step(EAST)
	ann.loft_step(NORTH)
	ann.loft_step(NORTH)
	loft_storeys_probe_assert(ann.loc == locate(11, 13, 1), "back_where_she_was")

	// Storeys do not collide; things she holds are on her storey; loft steps keep the walking pace.
	loft_storeys_probe_assert(ann.CanPass(bob, ann.loc, 1, 0) && bob.CanPass(ann, bob.loc, 1, 0), "storeys_do_not_collide")
	var/obj/item/held_thing = new /obj/item(ann)
	loft_storeys_probe_assert(is_on_loft(held_thing) && !loft_reach_blocked(ann, held_thing) && loft_reach_blocked(bob, held_thing), "held_things_on_the_holders_storey")
	qdel(held_thing)
	var/old_intent = ann.m_intent
	ann.m_intent = "walk"
	loft_storeys_probe_assert(ann.loft_step_delay() == ann.movement_delay() + ann.get_walk_delay(), "loft_step_paced_like_the_ground")
	ann.m_intent = old_intent
	// A body restored at ground level with the loft walker's layer gets its own back.
	var/mob/living/human/loft_storeys_probe/dee = loft_storeys_probe_actor(14, 8, "Dee")
	var/dee_layer = dee.layer
	dee.layer = 9.5
	dee.loft_check()
	loft_storeys_probe_assert(dee.layer == dee_layer, "stray_loft_layer_cleared")
	qdel(dee)
	// A loose thing on a loft tile falls to the room below when the last floor there goes.
	var/obj/structure/loft/spare = new(locate(15, 15, 1))
	var/obj/item/dropped_up = new /obj/item(locate(15, 15, 1))
	dropped_up.loft_item = TRUE
	dropped_up.invisibility = 30
	qdel(spare)
	loft_storeys_probe_assert(!dropped_up.loft_item && dropped_up.invisibility <= bob.see_invisible, "loose_things_fall_when_the_floor_goes")
	qdel(dropped_up)

	// Two on the loft meet; then one stands in the way.
	var/mob/living/human/loft_storeys_probe/cy = loft_storeys_probe_actor(10, 10, "Cy")
	loft_storeys_probe_assert(cy.loft_climb(S), "second_climber")
	loft_storeys_probe_assert(!loft_reach_blocked(ann, cy) && !tree_melee_blocked(ann, cy), "same_storey_reach")
	loft_storeys_probe_assert(ann.loft_step(WEST) && ann.loft_step(SOUTH) && ann.loc == locate(10, 12, 1), "back_to_the_middle")
	loft_storeys_probe_assert(!cy.loft_step(NORTH) && cy.loc == locate(10, 11, 1), "people_block_on_the_loft")
	var/obj/effect/loft_tread/cy_tread = cy.loft_tread
	loft_storeys_probe_assert(cy_tread && cy_tread != tread && cy_tread.loc == cy.loc && tread.loc == ann.loc, "one_shadow_each")
	// A shadow lost or left behind is put right on the next tick.
	tread.loc = locate(20, 20, 1)
	ann.loft_check()
	loft_storeys_probe_assert(tread.loc == ann.loc, "stray_shadow_brought_back")
	loft_storeys_probe_assert(bob.loc == locate(10, 12, 1) && !bob.loft_floor, "room_below_unaffected")

	// Put something down up there.
	var/obj/item/weapon/paper/P = new(ann)
	ann.put_in_active_hand(P)
	ann.drop_from_inventory(P)
	loft_storeys_probe_assert(P.loc == ann.loc && P.loft_item && is_on_loft(P), "dropped_on_the_loft")
	loft_storeys_probe_assert(P.invisibility > bob.see_invisible && loft_reach_blocked(bob, P) && !loft_reach_blocked(ann, P), "loft_item_only_upstairs")
	ann.put_in_active_hand(P)
	loft_storeys_probe_assert(!P.loft_item && !P.invisibility, "picked_up_normal_again")
	// Something taken in hand up there is drawn on the figure too.
	ann.update_inv_r_hand(0)
	ann.update_inv_l_hand(0)
	ann.update_icons()
	ann.loft_check()
	loft_storeys_probe_assert(ann.overlays.len && tread.overlays.len == ann.overlays.len && tread.name == "someone overhead", "figure_shows_what_they_hold")
	var/held_up_there = 0
	for (var/image/held in ann.overlays_standing)
		if (held.layer >= L.layer)
			held_up_there++
	loft_storeys_probe_assert(held_up_there, "held_thing_drawn_at_the_loft_layer")

	// Loft walls hide what is behind them from people up there.
	var/list/hidden_by_walls = cy.loft_walls_hidden_turfs(7, 7)
	loft_storeys_probe_assert(hidden_by_walls.Find(locate(13, 12, 1)) && !hidden_by_walls.Find(locate(12, 12, 1)) && !hidden_by_walls.Find(locate(9, 12, 1)) && !hidden_by_walls.Find(locate(10, 10, 1)), "loft_wall_hides_what_is_behind_it")
	var/obj/structure/loft/wall/far_wall = new(locate(14, 12, 1))
	hidden_by_walls = cy.loft_walls_hidden_turfs(7, 7)
	loft_storeys_probe_assert(hidden_by_walls.Find(locate(14, 12, 1)) && !hidden_by_walls.Find(locate(12, 12, 1)), "wall_behind_a_wall_is_hidden")
	qdel(far_wall)
	// Down the stairs from the top step.
	loft_storeys_probe_assert(cy.loft_step(SOUTH) && cy.loc == locate(10, 10, 1) && !cy.loft_floor, "down_the_stairs")
	loft_storeys_probe_assert(cy.invisibility == initial(cy.invisibility) && cy.layer < L.layer, "back_on_the_ground")
	loft_storeys_probe_assert(!cy.loft_tread && !cy.loft_label && QDELETED(cy_tread), "cues_gone_down_the_stairs")
	loft_storeys_probe_assert(!(cy.appearance_flags & KEEP_TOGETHER) && !cy.loft_kept_together, "drawn_as_before_on_the_ground")
	cy.update_sight()
	loft_storeys_probe_assert(cy.see_invisible < L.invisibility, "loft_hidden_again")

	// The loft floor goes from under someone: they drop to the room below.
	var/obj/effect/loft_ghost/gone_ghost = L.ghost
	loft_storeys_probe_assert(L == loft_at(locate(10, 12, 1)) && gone_ghost && !QDELETED(gone_ghost), "ghost_before_the_floor_goes")
	qdel(L)
	loft_storeys_probe_assert(QDELETED(gone_ghost) && !L.ghost && !(locate(/obj/effect/loft_ghost) in locate(10, 12, 1)), "ghost_gone_with_its_piece")
	ann.loft_check()
	loft_storeys_probe_assert(!ann.loft_floor && ann.loc == locate(10, 12, 1) && !ann.invisibility, "falls_when_the_floor_goes")
	loft_storeys_probe_assert(!ann.loft_tread && !ann.loft_label && QDELETED(tread), "cues_gone_when_the_floor_goes")
	loft_storeys_probe_assert(!(ann.appearance_flags & KEEP_TOGETHER), "drawn_as_before_after_the_fall")
	for (var/image/worn in ann.overlays_standing)
		loft_storeys_probe_assert(worn.layer < 9, "nothing_left_drawn_at_the_loft_layer")
	var/shadows_left = 0
	for (var/obj/effect/loft_tread/stray in world)
		if (!QDELETED(stray))
			shadows_left++
	loft_storeys_probe_assert(!shadows_left, "no_shadow_left_behind")

	// A person moved off the loft some other way stops being up there.
	var/mob/living/human/loft_storeys_probe/di = loft_storeys_probe_actor(10, 10, "Di")
	loft_storeys_probe_assert(di.loft_climb(S), "third_climber")
	di.forceMove(locate(20, 20, 1))
	di.loft_check()
	loft_storeys_probe_assert(!di.loft_floor && !di.invisibility, "moved_off_quietly")
	loft_storeys_probe_assert(!di.loft_tread && !di.loft_label && !(di.appearance_flags & KEEP_TOGETHER), "cues_gone_when_moved_off")

	// A person deleted while up there takes their shadow with them.
	di.forceMove(locate(10, 10, 1))
	di.loft_moved_at = 0
	loft_storeys_probe_assert(di.loft_climb(S), "climbs_again")
	var/obj/effect/loft_tread/di_tread = di.loft_tread
	loft_storeys_probe_assert(di_tread && !QDELETED(di_tread), "shadow_before_delete")
	qdel(di)
	loft_storeys_probe_assert(QDELETED(di_tread), "shadow_gone_with_a_deleted_person")

	// Stairs with no loft at the top.
	var/obj/structure/loft_stairs/nowhere = new(locate(20, 5, 1))
	nowhere.dir = NORTH
	var/mob/living/human/loft_storeys_probe/ed = loft_storeys_probe_actor(20, 5, "Ed")
	loft_storeys_probe_assert(findtext(ed.loft_climb_refusal(nowhere), "nothing") && !ed.loft_climb(nowhere), "stairs_to_nowhere")

	// The label fits on one line and no longer says the room below sees nothing.
	var/obj/screen/loft_label/label = new
	loft_storeys_probe_assert(findtext(label.maptext, "On the loft - take the stairs to go down") && !findtext(label.maptext, "can't see you") && label.maptext_height >= 32 && label.maptext_width == 352, "label_short_in_a_tall_box")
	qdel(label)

	// The demo's removal takes the pieces, and their pictures with them.
	var/removed = loft_demo_remove(locate(10, 12, 1))
	loft_storeys_probe_assert(removed == 16, "demo_removal_counts_pieces_not_ghosts")
	var/left = 0
	for (var/obj/structure/loft/piece in world)
		if (!QDELETED(piece))
			left++
	for (var/obj/effect/loft_ghost/G in world)
		if (!QDELETED(G))
			left++
	loft_storeys_probe_assert(!left, "demo_removal_clears_ghosts")

	// Under the floorboards: a crawlspace 22..24 x 22..24, a hatch at 23,21 opening north.
	var/obj/structure/loft_stairs/hatch/hatch = new(locate(23, 21, 1))
	hatch.dir = NORTH
	for (var/x = 22 to 24)
		for (var/y = 22 to 24)
			new /obj/structure/loft/crawlspace(locate(x, y, 1))
	var/obj/structure/loft/crawlspace/crawl = loft_at(locate(23, 22, 1))
	loft_storeys_probe_assert(crawl && crawl.storey == -1 && !crawl.ghost && crawl.invisibility > 30, "crawlspace_hidden_from_room_and_loft")
	var/mob/living/human/loft_storeys_probe/gil = loft_storeys_probe_actor(23, 21, "Gil")
	loft_storeys_probe_assert(gil.loft_climb(hatch) && gil.loft_floor == crawl && storey_of(gil) == -1, "down_the_hatch")
	gil.loft_hide_from_below()
	gil.update_sight()
	loft_storeys_probe_assert(gil.invisibility == crawl.hide_level && gil.see_invisible >= crawl.hide_level, "crawler_hidden_and_sees_the_room")
	loft_storeys_probe_assert(!gil.loft_tread && gil.loft_label && findtext(gil.loft_label.maptext, "floorboards"), "crawler_leaves_no_figure")
	var/mob/living/human/loft_storeys_probe/fay = loft_storeys_probe_actor(23, 26, "Fay")
	fay.update_sight()
	loft_storeys_probe_assert(fay.see_invisible < gil.invisibility, "room_cannot_see_the_crawler")
	gil.loft_moved_at = 0
	var/crawl_delay = gil.loft_step_delay()
	loft_storeys_probe_assert(gil.loft_step(NORTH) && gil.loc == locate(23, 23, 1), "crawls_along")
	loft_storeys_probe_assert(crawl_delay >= gil.movement_delay() + crawl.step_slowdown, "crawling_is_slow")
	loft_storeys_probe_assert(loft_reach_blocked(fay, gil) && loft_reach_blocked(gil, fay) && tree_melee_blocked(fay, gil), "no_reach_through_the_floor")
	loft_storeys_probe_assert(gil.loft_step(NORTH) && gil.loc == locate(23, 24, 1), "crawl_step_two")
	loft_storeys_probe_assert(!gil.loft_step(NORTH) && gil.loc == locate(23, 24, 1), "crawlspace_ends")
	gil.forceMove(locate(23, 23, 1))
	gil.loft_floor = loft_at(locate(23, 23, 1))

	// Walking over the hatch does not drop anyone in.
	loft_storeys_probe_assert(!hatch.walk_on_climbs, "hatch_needs_a_click")

	// Shots between storeys.
	var/obj/item/projectile/loft_storeys_probe_shot/shot = new(locate(23, 26, 1))
	shot.firer = fay
	shot.starting = locate(23, 26, 1)
	loft_storeys_probe_assert(!shot.loft_shot_plan(fay, locate(23, 23, 1), locate(23, 23, 1)) && shot.loft_aim_storey == 0, "bare_floor_is_the_room_without_aiming_into_it")
	fay.aim_into_floor = -1
	loft_storeys_probe_assert(shot.loft_shot_plan(fay, locate(23, 23, 1), locate(23, 23, 1)) && shot.loft_aim_storey == -1 && shot.loft_cross_turf == locate(23, 23, 1), "aim_into_the_floor")
	loft_storeys_probe_assert(shot.loft_shot_passes(gil.loft_floor) && !shot.loft_shot_passes(hatch), "room_shot_passes_crawlspace_pieces")
	// Not wood: the boards stop it.
	var/obj/structure/loft/crawlspace/under_gil = gil.loft_floor
	under_gil.wooden = FALSE
	shot.loft_shot_cross(locate(23, 23, 1))
	loft_storeys_probe_assert(QDELETED(shot) && !(gil in loft_storeys_probe_hits), "stone_floor_stops_the_shot")
	under_gil.wooden = TRUE
	var/through = 0
	var/full = 0
	for (var/i in 1 to 40)
		var/obj/item/projectile/loft_storeys_probe_shot/again = new(locate(23, 26, 1))
		full = again.damage
		again.firer = fay
		again.starting = locate(23, 26, 1)
		again.loft_shot_plan(fay, locate(23, 23, 1), locate(23, 23, 1))
		loft_storeys_probe_hits.Cut()
		again.loft_shot_cross(locate(23, 23, 1))
		if (gil in loft_storeys_probe_hits)
			through++
	// A storey floor is a z-level floor: wood stops every shot too.
	loft_storeys_probe_assert(full && !through, "wood_floor_stops_every_shot")
	fay.aim_into_floor = 0

	// From under the floor: a person seen through the cracks.
	fay.forceMove(locate(23, 23, 1))
	var/obj/item/projectile/loft_storeys_probe_shot/up = new(locate(23, 23, 1))
	up.firer = gil
	loft_storeys_probe_assert(up.loft_shot_plan(gil, fay, locate(23, 23, 1)) && up.loft_storey == -1 && up.loft_aim_storey == 0, "crawler_aims_at_the_room")
	// Along the crawlspace: a crawl shot leaving it buries itself.
	var/obj/item/projectile/loft_storeys_probe_shot/along = new(locate(23, 23, 1))
	along.firer = gil
	along.starting = locate(23, 23, 1)
	loft_storeys_probe_assert(!along.loft_shot_plan(gil, locate(23, 28, 1), locate(23, 28, 1)) && along.loft_storey == -1, "crawler_fires_along")
	loft_storeys_probe_assert(!along.loft_shot_enter(locate(23, 24, 1)) && along.loft_storey == -1, "still_under_the_floor")
	loft_storeys_probe_assert(along.loft_shot_enter(locate(23, 25, 1)) && QDELETED(along), "into_the_earth")
	qdel(up)

	// Under the floor the room shows only through the slats over and beside you.
	var/turf/crawl_at = get_turf(gil)
	var/list/crawl_dark = gil.loft_walls_hidden_turfs(3, 3)
	loft_storeys_probe_assert(!(crawl_at in crawl_dark) && !(get_step(crawl_at, NORTH) in crawl_dark) && crawl_dark.Find(locate(crawl_at.x, crawl_at.y + 2, 1)) && crawl_dark.Find(locate(crawl_at.x + 3, crawl_at.y, 1)), "crawler_sees_only_the_room_through_the_slats_nearby")

	// Blood lands on the storey of whoever bleeds.
	var/obj/effect/decal/cleanable/blood/under_blood = blood_splatter(gil, null)
	var/obj/effect/decal/cleanable/blood/room_blood = blood_splatter(fay, null)
	loft_storeys_probe_assert(under_blood && room_blood && under_blood != room_blood && decal_storey(under_blood) == -1 && under_blood.invisibility > fay.see_invisible && decal_storey(room_blood) == 0 && !room_blood.invisibility, "blood_stays_on_the_bleeders_storey")

	// Aimed into the floor, a click on whatever lies there (a laid floor, a paper) marks the spot.
	var/obj/item/weapon/paper/rug = new(crawl_at)
	fay.aim_into_floor = -1
	var/obj/item/projectile/loft_storeys_probe_shot/down_on = new(crawl_at)
	down_on.firer = fay
	loft_storeys_probe_assert(down_on.loft_shot_plan(fay, rug, crawl_at) && down_on.loft_aim_storey == -1, "aim_into_the_floor_through_whatever_lies_on_it")
	fay.aim_into_floor = 0
	qdel(down_on)
	qdel(rug)

	// Folding stairs at 5,25 up to a loft floor at 5,26.
	new /obj/structure/loft(locate(5, 26, 1))
	var/obj/structure/loft_stairs/folding/fold = new(locate(5, 25, 1))
	fold.dir = NORTH
	var/mob/living/human/loft_storeys_probe/hal = loft_storeys_probe_actor(5, 24, "Hal")
	loft_storeys_probe_assert(fold.set_folded(TRUE, hal) && fold.folded && fold.icon_state == "folding_stairs_folded", "folds_into_the_ceiling")
	hal.forceMove(locate(5, 25, 1))
	loft_storeys_probe_assert(findtext(hal.loft_climb_refusal(fold), "folded") && !hal.loft_climb(fold), "folded_stairs_cannot_be_climbed")
	loft_storeys_probe_assert(fold.set_folded(FALSE, hal) && !fold.folded, "pulled_down")
	loft_storeys_probe_assert(!fold.set_folded(TRUE, hal) && !fold.folded, "not_folded_with_someone_on_them")
	hal.loft_moved_at = 0
	loft_storeys_probe_assert(hal.loft_climb(fold) && hal.loft_floor, "up_the_folding_stairs")
	loft_storeys_probe_assert(fold.set_folded(TRUE, hal) && fold.folded, "pulled_up_behind")
	hal.loft_moved_at = 0
	loft_storeys_probe_assert(!hal.loft_step(SOUTH) && hal.loft_floor, "cannot_go_down_folded_stairs")
	fold.set_folded(FALSE, hal)
	loft_storeys_probe_assert(hal.loft_step(SOUTH) && !hal.loft_floor && hal.loc == locate(5, 25, 1), "down_once_let_down")

	// From the loft: a bare spot of the room below is the room.
	var/obj/item/projectile/loft_storeys_probe_shot/down = new(locate(10, 12, 1))
	var/mob/living/human/loft_storeys_probe/ivy = loft_storeys_probe_actor(5, 25, "Ivy")
	ivy.loft_moved_at = 0
	hal.forceMove(locate(5, 20, 1))
	loft_storeys_probe_assert(ivy.loft_climb(fold), "ivy_up")
	down.firer = ivy
	loft_storeys_probe_assert(down.loft_shot_plan(ivy, locate(5, 22, 1), locate(5, 22, 1)) && down.loft_aim_storey == 0, "loft_aims_at_the_room_below")
	loft_storeys_probe_assert(!down.loft_shot_plan(ivy, loft_at(locate(5, 26, 1)), locate(5, 26, 1)) && down.loft_aim_storey == 1, "loft_boards_are_the_loft")
	ivy.aim_into_floor = -1
	loft_storeys_probe_assert(down.loft_shot_plan(ivy, loft_at(locate(5, 26, 1)), locate(5, 26, 1)) && down.loft_aim_storey == 0, "loft_aims_into_its_floor")
	qdel(down)

	// A loft and a crawlspace on the same tiles: 26..27 x 5, stairs up at 25,5 (east), a hatch down at 28,5 (west).
	for (var/x = 26 to 27)
		new /obj/structure/loft(locate(x, 5, 1))
		new /obj/structure/loft/crawlspace(locate(x, 5, 1))
	var/obj/structure/loft_stairs/up_stairs = new(locate(25, 5, 1))
	up_stairs.dir = EAST
	var/obj/structure/loft_stairs/hatch/down_hatch = new(locate(28, 5, 1))
	down_hatch.dir = WEST
	var/turf/both = locate(26, 5, 1)
	loft_storeys_probe_assert(loft_at(both, 1) && loft_at(both, -1) && loft_at(both, 1) != loft_at(both, -1), "both_storeys_on_one_tile")
	var/mob/living/human/loft_storeys_probe/jo = loft_storeys_probe_actor(25, 5, "Jo")
	var/mob/living/human/loft_storeys_probe/kim = loft_storeys_probe_actor(28, 5, "Kim")
	// Stairs up to nothing (a lower step, or a loft since taken down) don't light the up button.
	var/obj/structure/loft_stairs/to_nothing = new(locate(25, 8, 1))
	to_nothing.dir = EAST
	var/mob/living/human/loft_storeys_probe/nate = loft_storeys_probe_actor(25, 8, "Nate")
	loft_storeys_probe_assert(!nate.updown_loft_offer(UP) && !nate.updown_loft_stairs(UP), "stairs_up_to_nothing_offer_no_climb")
	qdel(nate)
	qdel(to_nothing)
	// The HUD's up and down buttons take the stairs and the hatch.
	loft_storeys_probe_assert(jo.updown_loft_offer(UP) && !jo.updown_loft_offer(DOWN) && kim.updown_loft_offer(DOWN) && !kim.updown_loft_offer(UP), "buttons_offer_stairs_and_hatch")
	loft_storeys_probe_assert(jo.updown_loft_press(UP) && storey_of(jo) == 1 && jo.loc == locate(26, 5, 1), "up_onto_the_loft_over_the_crawlspace")
	loft_storeys_probe_assert(kim.updown_loft_press(DOWN) && storey_of(kim) == -1 && kim.loc == locate(27, 5, 1), "down_under_the_floor_under_the_loft")
	loft_storeys_probe_assert(jo.updown_loft_offer(DOWN) && !jo.updown_loft_offer(UP) && kim.updown_loft_offer(UP) && !kim.updown_loft_offer(DOWN), "buttons_offer_the_way_back")
	jo.canmove = FALSE
	loft_storeys_probe_assert(jo.updown_loft_press(DOWN) && storey_of(jo) == 1, "stunned_cannot_take_the_stairs_down")
	jo.canmove = TRUE
	var/obj/item/projectile/loft_storeys_probe_shot/end_shot = new(locate(20, 20, 1))
	loft_storeys_probe_assert(!end_shot.loft_shot_reaches(kim) && !end_shot.loft_shot_reaches(jo) && end_shot.loft_shot_reaches(lee_placeholder_ground()), "spent_room_shot_spares_other_storeys")
	end_shot.damage = 0
	loft_storeys_probe_assert(end_shot.loft_shot_boards(both, loft_at(both, 1)) ? end_shot.damage == 0 : TRUE, "no_damage_stays_no_damage")
	qdel(end_shot)
	kim.loft_moved_at = 0
	loft_storeys_probe_assert(kim.loft_step(WEST) && kim.loc == both && storey_of(kim) == -1, "crawler_under_the_loft_walker")
	loft_storeys_probe_assert(loft_walkable(both, null, 1) == null && loft_walkable(both, kim, -1) == kim.loft_floor, "crowding_counts_per_storey")
	loft_storeys_probe_assert(loft_reach_blocked(jo, kim) && loft_reach_blocked(kim, jo), "loft_and_crawlspace_out_of_reach")
	kim.update_sight()
	jo.update_sight()
	loft_storeys_probe_assert(jo.see_invisible < loft_at(both, -1).invisibility, "loft_walker_cannot_see_the_crawlspace")
	// From the loft at the crawler: through the loft's boards, the room, then the room's boards.
	jo.aim_into_floor = 0
	var/obj/item/projectile/loft_storeys_probe_shot/deep = new(both)
	deep.firer = jo
	deep.starting = both
	loft_storeys_probe_assert(deep.loft_shot_plan(jo, kim, both) && deep.loft_aim_storey == -1, "aimed_two_floors_down")
	var/obj/structure/loft/top_boards = loft_at(both, 1)
	var/obj/structure/loft/low_boards = loft_at(both, -1)
	top_boards.wooden = FALSE
	loft_storeys_probe_hits.Cut()
	deep.loft_shot_cross(both)
	loft_storeys_probe_assert(QDELETED(deep) && !loft_storeys_probe_hits.len, "stone_loft_floor_stops_it_first")
	top_boards.wooden = TRUE
	var/mob/living/human/loft_storeys_probe/lee = loft_storeys_probe_actor(26, 5, "Lee")
	var/room_first = FALSE
	var/kim_hit = FALSE
	for (var/i in 1 to 40)
		var/obj/item/projectile/loft_storeys_probe_shot/again2 = new(both)
		again2.firer = jo
		again2.starting = both
		again2.loft_shot_plan(jo, kim, both)
		loft_storeys_probe_hits.Cut()
		again2.loft_shot_cross(both)
		if (kim in loft_storeys_probe_hits)
			kim_hit = TRUE
		if (lee in loft_storeys_probe_hits)
			room_first = TRUE
	loft_storeys_probe_assert(!room_first && !kim_hit, "loft_boards_stop_it_before_the_room")
	lee.forceMove(locate(20, 20, 1))
	for (var/i in 1 to 60)
		var/obj/item/projectile/loft_storeys_probe_shot/again3 = new(both)
		again3.firer = jo
		again3.starting = both
		again3.loft_shot_plan(jo, kim, both)
		loft_storeys_probe_hits.Cut()
		again3.loft_shot_cross(both)
		if (kim in loft_storeys_probe_hits)
			kim_hit = TRUE
	loft_storeys_probe_assert(!kim_hit, "not_through_two_floors")
	low_boards.wooden = TRUE
	// Aim Into Floor up and down from the room.
	var/obj/item/projectile/loft_storeys_probe_shot/blind = new(locate(26, 4, 1))
	lee.forceMove(locate(26, 4, 1))
	lee.aim_into_floor = 1
	loft_storeys_probe_assert(blind.loft_shot_plan(lee, both, both) && blind.loft_aim_storey == 1, "blind_up_into_the_loft")
	lee.aim_into_floor = -1
	loft_storeys_probe_assert(blind.loft_shot_plan(lee, both, both) && blind.loft_aim_storey == -1, "blind_down_into_the_crawlspace")
	loft_storeys_probe_assert(!blind.loft_shot_plan(lee, locate(26, 3, 1), locate(26, 3, 1)) && blind.loft_aim_storey == 0, "blind_at_nothing_stays_level")
	qdel(blind)
	// Shift+Up and Shift+Down with a gun in hand.
	lee.aim_into_floor = 0
	lee.aim_floor_key(1)
	loft_storeys_probe_assert(lee.aim_into_floor == 0, "aim_keys_need_a_gun")
	var/obj/item/weapon/gun/projectile/pistol/aim_gun = new(lee.loc)
	lee.put_in_active_hand(aim_gun)
	loft_storeys_probe_assert(lee.get_active_hand() == aim_gun, "gun_in_hand")
	if (lee.get_active_hand() == aim_gun)
		lee.aim_floor_key(1)
		loft_storeys_probe_assert(lee.aim_into_floor == 1, "shift_up_aims_up")
		lee.aim_floor_key(-1)
		loft_storeys_probe_assert(lee.aim_into_floor == -1, "shift_down_aims_down")
		lee.aim_floor_key(-1)
		loft_storeys_probe_assert(lee.aim_into_floor == 0, "same_key_levels_the_aim")
		// The HUD's up and down buttons, with no way up or down here.
		loft_storeys_probe_assert(lee.updown_aim_offer(UP) == "Aim up into the ceiling", "up_button_offers_to_aim")
		loft_storeys_probe_assert(lee.updown_aim(DOWN) && lee.aim_into_floor == -1 && lee.updown_aim_offer(DOWN) == "Aim level again", "down_button_aims_down")
		loft_storeys_probe_assert(lee.updown_aim(DOWN) && lee.aim_into_floor == 0, "down_button_again_levels")

/world/New()
	OpenPort("none")
	var/error = null
	try
		loft_storeys_probe_run()
	catch (var/exception/probe_error)
		error = "[probe_error.name] ([probe_error.file]:[probe_error.line])"
	text2file(error ? "FAIL [error]" : "PASS", "result.txt")
	text2file(json_encode(list("checks" = loft_storeys_probe_checks, "error" = error, "byond_build" = byond_build)), "receipt.json")
	del(world)
