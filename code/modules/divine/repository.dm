// ============================================================
// Magic repositories (Val, 2026-11-19/21). Hidden mechanic: keep it out of
// changelog lines, the wiki, the Crafting Atlas and anything an ordinary
// player sees.
// ------------------------------------------------------------
// A god teaches a whitelisted follower the "repository" grant (Divine Patron >
// Teach an invocation). With it, the follower beseeches to turn one small thing
// of their own into a personal repository: the god approves the start like any
// invocation, then the maker finishes it at one of their god's altars (Tend an
// Altar > Work on a repository): a material they gathered with its virtue in
// it, a short piece of work laying it out, and a closing rite of a minute or
// two (repository_tiers.dm), paid with hunger, thirst and energy, or with
// charge already stored in another repository they keep. Nothing runs in the
// background and nobody sits still for long.
//
// A repository is an ordinary object with a few saved fields; nothing changes
// its name, sprite or examine text for anyone but its keepers. It holds
// charge up to a capacity set by its tier ceiling, its size and its maker's
// skill. Followers of its god tie themselves to it by readying a tie and
// touching it (Ready a tie, click.dm hook), and then feed it from altars.
//
// Interface for the other magic plans:
//   ward_charge(repo)                     charge held, or 0
//   ward_refill(repo, amount, source, by) adds charge under the daily caps,
//                                          returns what was added
//   ward_drain(repo, amount, attacker)    takes charge, returns what is left,
//                                          or FALSE once it is empty
//   magic_repo_find(id), H.magic_registered_repositories()
// ============================================================

#define MAGIC_REPO_BODY_SHARE 6          // making one from the body costs the calories of 1/6 of a full stomach and 1/6 of full water
#define MAGIC_REPO_SKILL_FLOOR 5         // the grant lifts a follower's magic to at least this
#define MAGIC_REPO_DAY 864000            // deciseconds of real time in a day

// id -> repository object in this world. Rebuilt as repositories load.
var/global/list/magic_repo_index = null

// Daily refill caps per source. A number is a flat cap per repository per real
// day; "capacity" sources take a fraction of the repository's capacity.
var/global/list/magic_repo_source_caps = magic_repo_source_caps_table()
/proc/magic_repo_source_caps_table()
	return list(
	"offering" = list("capacity" = 0.05),
	"devotion" = list("flat" = 150),
	"rite" = list("flat" = 400),
	"worship" = list("flat" = 200), // faith_altars.dm: worship sessions at faith altars
	"vigil" = list("flat" = 0),     // 0: no cap of its own (bounded by the rest slot)
	"residents" = list("flat" = 0),
	"favour" = list("flat" = 0),
)
var/global/list/magic_repo_follower_caps = null

/proc/magic_repo_follower_caps_get()
	if (!islist(magic_repo_follower_caps))
		magic_repo_follower_caps = list("devotion" = 30, "worship" = 40)
	return magic_repo_follower_caps

/obj
	var/magic_repo_id = null             // saved: set once this object is (being made into) a repository
	var/magic_repo_deity = null          // saved: the god it belongs to (divine_book_key form)
	var/magic_repo_tier = 0              // saved: 0 while still being made, then 1 to 5
	var/magic_repo_charge = 0            // saved
	var/magic_repo_capacity = 0          // saved
	var/magic_repo_maker = null          // saved: maker's ckey
	var/magic_repo_skill = 0             // saved: maker's magic skill when it was made
	var/magic_repo_withdrawn = FALSE     // saved: the god took the grant back from its maker
	var/list/magic_repo_keepers = null   // saved: ckeys that may draw on it and see its charge
	var/list/magic_repo_registrants = null // saved: ckeys tied to it (may feed it)
	var/list/magic_repo_barred = null    // saved: ckeys a keeper has turned away
	var/magic_repo_day = 0               // saved: the real day the counters below belong to
	var/list/magic_repo_today = null     // saved: source (or "source:ckey") -> charge added today

/mob/living/human
	var/list/magic_kept_repos = null       // saved: ids of repositories this character keeps or is making
	var/list/magic_registered_repos = null // saved: ids this character is tied to
	var/list/magic_repo_lands = null       // saved: kept id -> region id it was last seen in, or "carried" (shard groups only)
	var/tmp/magic_tie_ready = FALSE        // the next touch ties this character to the repository touched
	var/tmp/magic_repo_working = FALSE     // busy with altar work on a repository

/obj/after_load()
	. = ..()
	if (magic_repo_id)
		LAZYINITLIST(magic_repo_index)
		magic_repo_index[magic_repo_id] = src
	if (magic_tie_id)
		LAZYINITLIST(magic_tie_index)
		magic_tie_index[magic_tie_id] = src // repository_ties.dm
	arcane_ward_loaded() // arcane_ward.dm

/proc/magic_repo_find(id)
	if (!istext(id))
		return null
	var/obj/O = islist(magic_repo_index) ? magic_repo_index[id] : null
	if (!O || QDELETED(O) || O.magic_repo_id != id)
		if (islist(magic_repo_index))
			magic_repo_index -= id
		return null
	return O

/proc/magic_repo_new_id()
	var/id
	do
		id = "[world.realtime]-[rand(100000, 999999)]"
	while (islist(magic_repo_index) && magic_repo_index[id])
	return id

// ---------- state ----------

/obj/proc/magic_repo_finished()
	return magic_repo_id && magic_repo_tier >= 1

// A dormant repository has no effects and takes no charge.
/obj/proc/magic_repo_dormant()
	if (!magic_repo_finished() || magic_repo_withdrawn || magic_repo_captured || magic_repo_astray)
		return TRUE
	if (magic_repo_short_dormant()) // repository_upkeep.dm
		return TRUE
	if (!magic_access_applies())
		return FALSE
	for (var/key in magic_repo_keepers)
		if (magic_key_allowed(key))
			return FALSE
	return TRUE

/obj/proc/magic_repo_is_keeper(mob/living/human/H)
	return istype(H) && islist(magic_repo_keepers) && (H.magic_key() in magic_repo_keepers)

/obj/proc/magic_repo_roll_day()
	var/day = round(world.realtime / MAGIC_REPO_DAY)
	if (day != magic_repo_day || !islist(magic_repo_today))
		magic_repo_day = day
		magic_repo_today = list()

/proc/ward_charge(obj/repo)
	if (!istype(repo) || !repo.magic_repo_finished())
		return 0
	repo.magic_repo_tick() // repository_tiers.dm
	return repo.magic_repo_charge

// Adds up to amount, within the source's daily caps. Returns what was added.
/proc/ward_refill(obj/repo, amount, source, mob/living/human/by = null)
	if (!istype(repo) || QDELETED(repo) || !isnum(amount) || amount <= 0 || !istext(source))
		return 0
	if (istype(by))
		amount *= by.taboo_feed_mult() // taboo_stain.dm: half for the stained
	if (god_might_feeds(source)) // god_might.dm: a god's gift grows with its might
		amount = round(amount * magic_god_might(repo.magic_repo_deity), 1)
	repo.magic_repo_tick() // repository_tiers.dm
	if (repo.magic_repo_dormant())
		return 0
	repo.magic_repo_roll_day()
	var/room = repo.magic_repo_capacity - repo.magic_repo_charge
	var/list/cap = magic_repo_source_caps[source]
	if (islist(cap))
		var/limit = cap["capacity"] ? round(repo.magic_repo_capacity * cap["capacity"], 1) : cap["flat"]
		if (limit)
			room = min(room, limit - (repo.magic_repo_today[source] || 0))
	var/follower_cap = magic_repo_follower_caps_get()[source]
	var/follower_slot = null
	if (follower_cap && istype(by))
		follower_slot = "[source]:[by.magic_key()]"
		room = min(room, follower_cap - (repo.magic_repo_today[follower_slot] || 0))
	var/added = max(0, min(amount, room))
	if (!added)
		return 0
	repo.magic_repo_charge += added
	repo.magic_repo_today[source] = (repo.magic_repo_today[source] || 0) + added
	if (follower_slot)
		repo.magic_repo_today[follower_slot] = (repo.magic_repo_today[follower_slot] || 0) + added
	repo.magic_repo_tick()
	divine_reserve_from_temple(repo, added) // divine_favour.dm: the god's share of temple feeds
	return added

// Takes amount. Returns the charge left, or FALSE once it is empty.
/proc/ward_drain(obj/repo, amount, attacker = null)
	if (!istype(repo) || QDELETED(repo) || !repo.magic_repo_finished() || repo.magic_repo_dormant())
		return FALSE
	var/before = repo.magic_repo_charge
	if (isnum(amount) && amount > 0)
		repo.magic_repo_charge = max(0, repo.magic_repo_charge - amount)
		repo.magic_repo_stolen_scale(before) // repository_theft.dm
		ward_low_warning(repo, before) // repository_wards.dm
	repo.magic_repo_tick() // repository_tiers.dm
	if (!repo.magic_repo_finished())
		return FALSE
	return repo.magic_repo_charge > 0 ? repo.magic_repo_charge : FALSE

// ---------- the maker's side ----------

/mob/living/human/proc/magic_skill()
	ensure_late_stats()
	var/list/S = stats["magic"]
	return islist(S) ? S[1] : 0

/mob/living/human/proc/magic_skill_floor(value)
	ensure_late_stats()
	var/list/S = stats["magic"]
	if (islist(S) && S[1] < value)
		stats["magic"] = list(value, max(S[2], value))

// Divine Patron: the god has just taught the repository grant.
/mob/living/human/proc/magic_grant_received()
	magic_skill_floor(MAGIC_REPO_SKILL_FLOOR)
	magic_repo_restore_all()
	divine_refresh_verbs()

/mob/living/human/proc/magic_has_grant()
	return islist(divine_known) && ("repository" in divine_known) && magic_allowed()

// How many repositories this character may keep: one, and one more per 25 magic, up to 5.
/mob/living/human/proc/magic_repo_allowance()
	return min(5, 1 + round(magic_skill() / 25))

// The region this world stands for in a shard group, or null for a lone world.
/proc/magic_region_here()
	return shard_group && shard_group.enabled && istext(shard_group.region) && length(shard_group.region) ? shard_group.region : null

/mob/living/human/proc/magic_repos_kept()
	. = list()
	var/restored = !map || !map.persistence || persistence_player_restore_ready
	var/here = magic_region_here()
	for (var/id in magic_kept_repos)
		var/obj/O = magic_repo_find(id)
		if (O)
			. += O
			if (here)
				if (!islist(magic_repo_lands))
					magic_repo_lands = list()
				magic_repo_lands[id] = here
		else if (restored && !magic_repo_kept_away(id))
			// Gone from this world after a full load: it no longer counts.
			magic_kept_repos -= id
			if (islist(magic_repo_lands))
				magic_repo_lands -= id

// TRUE when kept repository id was last seen in another land, or is on its way
// with this character (region_travel_faith.dm), rather than lost from this one.
/mob/living/human/proc/magic_repo_kept_away(id)
	var/here = magic_region_here()
	var/land = islist(magic_repo_lands) ? magic_repo_lands[id] : null
	return here && istext(land) && land != here

// Kept repositories standing in other lands; they still count against the allowance.
/mob/living/human/proc/magic_kept_elsewhere()
	. = 0
	for (var/id in magic_kept_repos)
		if (!magic_repo_find(id) && magic_repo_kept_away(id))
			.++

/mob/living/human/proc/magic_registered_repositories()
	. = list()
	for (var/id in magic_registered_repos)
		var/obj/O = magic_repo_find(id)
		if (O && !O.magic_repo_dormant() && islist(O.magic_repo_registrants) && (magic_key() in O.magic_repo_registrants))
			. += O

// Small things a personal repository can be made from: worn or carried trinkets.
/proc/magic_repo_personal_form(obj/item/I)
	if (!istype(I) || QDELETED(I) || I.magic_repo_id)
		return FALSE
	if (I.w_class > ITEM_SIZE_SMALL)
		return FALSE
	if (istype(I, /obj/item/weapon/branch) || istype(I, /obj/item/stack) || istype(I, /obj/item/weapon/storage) || istype(I, /obj/item/weapon/reagent_containers) || istype(I, /obj/item/weapon/book))
		return FALSE
	return TRUE

// Size factor within the form (config/magic_law_balance.json "sizes"); among
// trinkets, things made to be worn hold more.
/proc/magic_repo_size_factor(obj/O)
	var/factor = magic_balance_path_value("sizes", O) // repository_tiers.dm
	if (isnum(factor))
		return clamp(factor, 0.1, 1)
	if (istype(O, /obj/item/clothing/accessory) || istype(O, /obj/item/clothing/mask/necklace))
		return 1
	return 0.75

// The small thing held in the hand that is not the stick.
/mob/living/human/proc/magic_repo_held_form()
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (!istype(I, /obj/item/weapon/branch) && magic_repo_personal_form(I))
			return I
	return null

// Why this follower can't ask to make a repository now, or null.
/mob/living/human/proc/magic_repo_begin_problem()
	if (!magic_has_grant())
		return "You don't know that prayer."
	if (!magic_repo_held_form())
		return "Hold something small of your own in your other hand."
	if (magic_repos_kept().len + magic_kept_elsewhere() >= magic_repo_allowance()) // region_travel_faith.dm
		return "You can't keep another one yet."
	return null

// Called from divine_dispatch() once the god grants the start.
/mob/living/human/proc/magic_repo_begin()
	var/obj/item/I = magic_repo_held_form()
	if (!I)
		return FALSE
	I.magic_repo_id = magic_repo_new_id()
	I.magic_repo_deity = divine_book_key(divine_patron)
	I.magic_repo_tier = 0
	I.magic_repo_maker = magic_key()
	LAZYINITLIST(magic_repo_index)
	magic_repo_index[I.magic_repo_id] = I
	if (!islist(magic_kept_repos))
		magic_kept_repos = list()
	magic_kept_repos |= I.magic_repo_id
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("\The [I] feels warm in your hand. Finish it at an altar of your god, with something you gathered that still holds its virtue.")))
	log_game("[key_name(src)] began a repository ([I.type], [I.magic_repo_id]) for [I.magic_repo_deity].")
	return TRUE

/mob/living/human/proc/magic_repo_unfinished_held()
	for (var/obj/item/I in list(get_active_hand(), get_inactive_hand()))
		if (I.magic_repo_id && !I.magic_repo_tier && I.magic_repo_maker == magic_key())
			return I
	return null

// A kept, finished repository on this character or beside them that can pay
// seed charge in place of the body.
/mob/living/human/proc/magic_repo_seed_source(obj/except, amount)
	for (var/obj/O in magic_repos_kept())
		if (O == except || O.magic_repo_dormant() || ward_spendable(O, "upkeep") < amount) // repository_theft.dm
			continue
		if (O in GetAllContents(4))
			return O
		if (get_turf(O) && within_reach(O, src))
			return O
	return null

// An attuned material for the making: in the other hand, or laid on the altar.
/mob/living/human/proc/magic_repo_making_material(obj/item/I, obj/altar)
	var/list/near = list(get_active_hand(), get_inactive_hand())
	var/turf/T = get_turf(altar)
	if (T)
		near += T.contents
	for (var/obj/item/M in near)
		if (M != I && !QDELETED(M) && M.arcane_virtue())
			return M
	return null

// Tend an Altar > Work on a repository: finishes the thing this character
// began. A short piece of work laying it out with the material, then the
// closing rite; nothing is used up until the rite is done, so an interrupted
// making simply starts over.
/mob/living/human/proc/magic_repo_make_at(obj/altar, obj/item/I)
	var/god = divine_book_key(divine_patron)
	if (!I || QDELETED(I) || I.magic_repo_tier || I.magic_repo_maker != magic_key())
		return FALSE
	var/obj/item/M = magic_repo_making_material(I, altar)
	if (!M)
		to_chat(src, SPAN_WARNING("It needs something you gathered that still holds its virtue, in your other hand or on the altar."))
		return FALSE
	magic_repo_working = TRUE
	visible_message("<span class='notice'>[src] sets out [M] and [I] on [altar].</span>", "<span class='notice'>You set out [M] and [I] on [altar] and arrange them with care.</span>")
	var/done = FALSE
	if (do_after(src, magic_balance_num("making_work_seconds", 30) * 10, altar))
		if (magic_repo_make_ready(altar, I, M, god))
			to_chat(src, SPAN_NOTICE("You begin the rite."))
			if (do_after(src, magic_tier_value(1, "closing_seconds", 90) * 10, altar))
				done = magic_repo_make_ready(altar, I, M, god) && magic_repo_make_pay(I)
	magic_repo_working = FALSE
	if (!done)
		to_chat(src, SPAN_NOTICE("You stop. You will have to begin the work again."))
		return FALSE
	var/obj/item/stack/S = M
	if (istype(S) && S.amount > 1)
		S.use(1)
	else
		qdel(M)
	altar.arcane_altar_worship(src)
	adaptStat("magic", 2, "repository_work")
	magic_repo_finish(I)
	return TRUE

/mob/living/human/proc/magic_repo_make_ready(obj/altar, obj/item/I, obj/item/M, god)
	if (QDELETED(altar) || QDELETED(I) || QDELETED(M) || !altar.Adjacent(src) || altar.arcane_altar_live() != god)
		return FALSE
	if (!magic_has_grant() || I.magic_repo_tier || !(I in list(get_active_hand(), get_inactive_hand())))
		return FALSE
	return magic_repo_making_material(I, altar) == M

// Pays for the making: the tier's seed from a repository this character
// keeps, or their own body.
/mob/living/human/proc/magic_repo_make_pay(obj/item/I)
	var/seed = magic_tier_value(1, "seed", 10)
	var/obj/source = magic_repo_seed_source(I, seed)
	if (source && ward_spend(source, seed, "upkeep")) // repository_theft.dm
		return TRUE
	if (calories < CALORIE_LEAN || water < max_water * 0.25)
		to_chat(src, SPAN_WARNING("You are too hungry and thirsty to finish it."))
		return FALSE
	burn_food(max_nutrition / MAGIC_REPO_BODY_SHARE)
	water = max(0, water - max_water / MAGIC_REPO_BODY_SHARE)
	divine_drain(src, 0.3)
	return TRUE

/mob/living/human/proc/magic_repo_finish(obj/item/I)
	I.magic_repo_tier = 1
	I.magic_repo_skill = magic_skill()
	I.magic_repo_capacity = magic_repo_capacity_for(I, 1, I.magic_repo_skill) // repository_tiers.dm
	I.magic_repo_charge = 0
	I.magic_repo_keepers = list(magic_key())
	I.magic_repo_registrants = list(magic_key())
	if (!islist(magic_registered_repos))
		magic_registered_repos = list()
	magic_registered_repos |= I.magic_repo_id
	adaptStat("magic", 5, "repository_made")
	to_chat(src, CHAT_TYPED(CHAT_PRAYER, SPAN_NOTICE("\The [I] settles in your hand, quiet and full of waiting. It is yours to fill.")))
	log_game("[key_name(src)] finished a repository ([I.type], [I.magic_repo_id], capacity [I.magic_repo_capacity]).")

// ---------- ties ----------

/mob/living/human/proc/magic_ready_tie()
	set name = "Ready a tie"
	set category = "IC"
	set desc = "Tie yourself to the next thing you touch, or loosen a tie."
	if (usr != src || !client || client.mob != src)
		return
	if (!magic_allowed() || !istext(divine_patron))
		return
	var/list/options = list()
	if (magic_tie_ready)
		options += "Stop readying a tie"
	else
		options += "Tie myself to the next thing I touch"
		if (magic_registered_repositories().len)
			options += "Tie the next thing I touch to..."
	var/obj/here = magic_repo_at_hand()
	if (here)
		options += "Look over the threads here"
		options += "Move a thread I made from here"
		if (here.magic_repo_is_keeper(src))
			options += "Tend the keepers here"
	var/list/held = list()
	for (var/id in magic_registered_repos)
		var/obj/O = magic_repo_find(id)
		held["[O ? O.name : "something far away"] ([id])"] = id
	if (held.len)
		options += "Loosen a tie"
	options += magic_draw_options() // repository_theft.dm
	var/pick = player_input(src, "What do you do?", "Ties", null, "anything", options, TRUE)
	if (magic_draw_choice(pick))
		return
	switch (pick)
		if ("Tie myself to the next thing I touch")
			magic_tie_ready = TRUE
			magic_tie_mode = "self"
			to_chat(src, SPAN_NOTICE("You ready yourself. The next thing you touch, you will hold onto."))
		if ("Tie the next thing I touch to...")
			var/list/repos = list()
			for (var/obj/O in magic_registered_repositories())
				if (O.magic_repo_deity == divine_book_key(divine_patron))
					repos["[O.name] ([O.magic_repo_id])"] = O.magic_repo_id
			var/id = repos[player_input(src, "Tie it to which?", "Ties", null, "anything", repos, TRUE)]
			if (!id)
				return
			magic_tie_ready = TRUE
			magic_tie_mode = "target"
			magic_tie_repo = id
			to_chat(src, SPAN_NOTICE("You ready a thread. The next thing you touch, you will bind."))
		if ("Stop readying a tie")
			magic_tie_ready = FALSE
			magic_tie_mode = null
			magic_tie_repo = null
			to_chat(src, SPAN_NOTICE("You let the thought go."))
		if ("Look over the threads here")
			if (here && !QDELETED(here))
				magic_tie_review(here) // repository_ties.dm
		if ("Move a thread I made from here")
			if (here && !QDELETED(here))
				magic_tie_move(here) // repository_ties.dm
		if ("Tend the keepers here")
			if (here && !QDELETED(here))
				magic_repo_keeper_menu(here) // repository_tiers.dm
		if ("Loosen a tie")
			var/which = player_input(src, "Loosen which tie?", "Ties", null, "anything", held, TRUE)
			var/id = held[which]
			if (!id || !(id in magic_registered_repos))
				return
			magic_registered_repos -= id
			var/obj/O = magic_repo_find(id)
			if (O && islist(O.magic_repo_registrants))
				O.magic_repo_registrants -= magic_key()
			to_chat(src, SPAN_NOTICE("You let that tie go."))

// A repository of this character's god in hand or beside them that they are tied to.
/mob/living/human/proc/magic_repo_at_hand()
	for (var/obj/O in magic_registered_repositories())
		if ((O in GetAllContents(4)) || O.Adjacent(src))
			return O
	return null

// click.dm: a readied tie catches the next touch, whatever its intent, and the
// touch still does what it would have done.
/proc/magic_touch_hook(mob/user, atom/A)
	var/mob/living/human/H = user
	if (!istype(H) || !H.magic_tie_ready || !A)
		return
	if (!A.Adjacent(H) && !(A in H.GetAllContents(4)))
		return
	if (H.magic_tie_mode == "target")
		H.magic_tie_ready = FALSE
		H.magic_tie_mode = null
		H.magic_tie_target(A) // repository_ties.dm
		return
	var/obj/O = A
	if (!istype(O) || !O.magic_repo_id)
		return
	H.magic_tie_ready = FALSE
	H.magic_tie_mode = null
	H.magic_tie_to(O)

/mob/living/human/proc/magic_tie_to(obj/O)
	var/key = magic_key()
	if (!magic_allowed() || !O.magic_repo_finished() || divine_book_key(divine_patron) != O.magic_repo_deity || (islist(O.magic_repo_barred) && (key in O.magic_repo_barred)) || (taboo_shunned() && !(key in O.magic_repo_registrants)))
		to_chat(src, SPAN_NOTICE("Nothing takes hold."))
		return FALSE
	if (!islist(O.magic_repo_registrants))
		O.magic_repo_registrants = list()
	O.magic_repo_registrants |= key
	if (!islist(magic_registered_repos))
		magic_registered_repos = list()
	magic_registered_repos |= O.magic_repo_id
	to_chat(src, SPAN_NOTICE("You feel a faint thread between you and \the [O]."))
	log_game("[key_name(src)] tied themself to repository [O.magic_repo_id].")
	return TRUE

// ---------- what keepers see ----------

// objs.dm /obj/examine(): only a keeper learns anything.
/obj/proc/magic_repo_examine(mob/living/human/user)
	if (!magic_repo_id || !istype(user) || !user.magic_allowed())
		return
	if (!magic_repo_tier)
		if (magic_repo_maker == user.magic_key())
			to_chat(user, SPAN_NOTICE("It waits to be finished at an altar of your god, with something you gathered that still holds its virtue."))
		return
	if (!magic_repo_is_keeper(user))
		return
	magic_repo_tick() // repository_tiers.dm
	if (!magic_repo_id)
		return
	if (magic_repo_captured)
		to_chat(user, SPAN_NOTICE("It feels cold and still, as if it has lost its place."))
		return
	if (magic_repo_dormant())
		to_chat(user, SPAN_NOTICE(magic_repo_still_text())) // repository_upkeep.dm
		return
	to_chat(user, SPAN_NOTICE("You sense it holds about [round(magic_repo_charge)] of [magic_repo_capacity]. [length(magic_repo_registrants)] [length(magic_repo_registrants) == 1 ? "thread runs" : "threads run"] to it."))
	magic_repo_tier_examine(user) // repository_tiers.dm

// The god took the grant back: everything this character keeps goes still.
/mob/living/human/proc/magic_repo_withdraw_all()
	for (var/obj/O in magic_repos_kept())
		if (O.magic_repo_maker == magic_key())
			O.magic_repo_withdrawn = TRUE

/mob/living/human/proc/magic_repo_restore_all()
	for (var/obj/O in magic_repos_kept())
		if (O.magic_repo_maker == magic_key())
			O.magic_repo_withdrawn = FALSE

// Verbs only magic users ever see (called from divine_refresh_verbs()).
/mob/living/human/proc/magic_repo_refresh_verbs()
	if (magic_allowed() && istext(divine_patron) && length(divine_patron))
		verbs |= /mob/living/human/proc/magic_ready_tie
	else
		verbs -= /mob/living/human/proc/magic_ready_tie
		magic_tie_ready = FALSE
		magic_tie_mode = null
		magic_tie_repo = null

#undef MAGIC_REPO_BODY_SHARE
#undef MAGIC_REPO_SKILL_FLOOR
#undef MAGIC_REPO_DAY
