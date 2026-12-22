// Armed enemies and the contractor leader: guns that reload from carried
// magazines, guards who fight and stand together, and what the leader drops.
/proc/extraction_bosses_probe(obj/map_metadata/extraction_survival/M)
	var/turf/T = locate(48, 20, 1)
	var/mob/living/simple_animal/hostile/human/extraction/N = new(T)
	for (var/kind in extraction_enemy_guns())
		for (var/path in extraction_enemy_guns()[kind])
			var/list/spec = extraction_enemy_guns()[kind][path]
			var/obj/item/weapon/gun/projectile/G = new path(N)
			equipment_assert(M.codec.encode(G) && spec["weight"] > 0 && spec["burst"] >= 1, "[path] for a [kind] can be carried home")
			var/obj/item/projectile/P = G.consume_next_projectile()
			equipment_assert(P, "[path] for a [kind] comes loaded")
			qdel(P)
			qdel(G)
	var/list/old = M.npcs.Copy()
	M.npcs.Cut()
	// Reloading uses up the spare magazine and leaves the empty one behind.
	equipment_assert(N.arm(/obj/item/weapon/gun/projectile/pistol/makarov, 1) && istype(N.gun, /obj/item/weapon/gun/projectile/pistol/makarov) && !(locate(/obj/item/weapon/gun/projectile/pistol/m9beretta) in N), "a scavenger is armed with one gun")
	var/obj/item/ammo_magazine/first = N.gun.ammo_magazine
	first.stored_ammo.Cut()
	if (N.gun.chambered) N.gun.chambered = null
	N.gun.loaded.Cut()
	N.Shoot(N)
	equipment_assert(N.gun.ammo_magazine && N.gun.ammo_magazine != first && first.loc == T && N.shots > 0, "an empty gun is reloaded from a spare magazine")
	N.gun.ammo_magazine.stored_ammo.Cut()
	N.Shoot(N)
	equipment_assert(!N.shots, "without another spare the gun is empty for good")
	qdel(N)
	// The leader comes at most once a round.
	equipment_assert(extraction_boss_markers().len >= 1, "the map has a place for a leader")
	M.boss_chance = 0
	M.boss_round = null
	M.boss_tick()
	equipment_assert(!M.npcs.len && !M.boss_due, "no leader in a round without one")
	M.boss_chance = 100
	M.boss_round = null
	M.boss_tick()
	var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/boss/B = locate() in M.npcs
	equipment_assert(B && B.guards.len >= 2 && M.npcs.len == B.guards.len + 1 && B.enemy_kind() == "boss", "the leader comes with guards")
	M.boss_tick()
	equipment_assert(M.npcs.len == B.guards.len + 1, "and only once a round")
	for (var/obj/item/I in B.contents) equipment_assert(M.codec.encode(I) && I.extraction_found_in_raid, "[I] on the leader can be carried home")
	var/mob/living/simple_animal/hostile/human/extraction/contractor/squad/guard = B.guards[1]
	equipment_assert(guard.post() == get_turf(B) && B.post() == get_turf(B), "guards stay by their leader")
	var/mob/living/human/H = new(get_turf(B))
	guard.provoke(H)
	equipment_assert((H in B.hostile_entities) && B.aggressor == H && !B.last_hurt_by && guard.last_hurt_by == H, "attacking a guard brings the leader into the fight")
	var/pockets = B.contents.len
	B.death()
	equipment_assert(pockets >= 8 && !guard.post() && !guard.squad().len && !(B in M.npcs), "a dead leader is guarded no more")
	var/dropped = 0
	for (var/obj/item/I in get_turf(B))
		if (M.raid_items[I]) dropped++
	equipment_assert(dropped >= pockets - 1, "and drops everything")
	for (var/mob/living/simple_animal/hostile/human/extraction/E in M.npcs) qdel(E)
	for (var/obj/item/I in get_turf(B))
		M.raid_items -= I
		qdel(I)
	qdel(B)
	qdel(H)
	M.boss_chance = 0
	M.npcs = old
