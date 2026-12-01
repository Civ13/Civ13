// Native bank probe, included by tests/ecology_spawning/run_linux.py,
// never by the game DME. It drives code/modules/1713/banking.dm.
/world
	hub = ""
	hub_password = ""
	maxx = 30
	maxy = 30
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/bank_probe/New()
	map = src
/mob/living/human/bank_probe
	var/obj/item/probe_hand = null
/mob/living/human/bank_probe/New()
	icon_update = FALSE
	return
/mob/living/human/bank_probe/get_active_hand()
	return probe_hand
/mob/living/human/bank_probe/get_inactive_hand()
	return null
/mob/living/human/bank_probe/restrained()
	return FALSE
/mob/living/human/bank_probe/put_in_hands(obj/item/W)
	return FALSE
var/bank_p_failures = 0
var/bank_p_runtime_error = FALSE
/proc/bank_p_check(condition, label)
	if (!condition)
		bank_p_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	bank_p_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		new /obj/map_metadata/bank_probe
		for (var/turf/T in block(locate(1, 1, 1), locate(30, 30, 1)))
			T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
		bank_p_checks()
	catch(var/exception/e)
		bank_p_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = bank_p_failures, "runtime_error" = bank_p_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/bank_p_person(name, ckey, x)
	var/mob/living/human/bank_probe/H = new(locate(x, 10, 1))
	H.real_name = name
	H.name = name
	H.stat = CONSCIOUS
	H.civilization = "none"
	H.persistence_owner_ckey = ckey
	human_mob_list |= H
	return H

/proc/bank_p_coins(type, amount, issuer, atom/where)
	var/obj/item/stack/money/M = new type(where, amount)
	M.apply_coin_mark(issuer, 1)
	return M

/proc/bank_p_worth(turf/T, issuer)
	var/worth = 0
	for (var/obj/item/stack/money/M in T)
		if (isnull(issuer) || M.issuer == issuer)
			worth += M.amount * M.value
	return round(worth, 0.1)

/proc/bank_p_checks()
	var/mob/living/human/bank_probe/K = bank_p_person("Ada Keeper", "adakeeper", 10)
	var/mob/living/human/bank_probe/C = bank_p_person("Bo Client", "boclient", 12)
	var/obj/structure/closet/crate/bank_counter/B = new(locate(11, 11, 1))
	B.owner_account = "adakeeper"
	B.owner_name = "Ada Keeper"
	B.locked = TRUE
	bank_p_check(B in bank_counters, "a counter is on the bank list")
	bank_p_check(length(B.bank_id) && bank_counter_by_id(B.bank_id) == B, "a counter has its own id")
	bank_p_check(B.is_keeper(K) && !B.is_keeper(C), "the keeper is known by account")
	bank_p_check(!B.can_open(), "a kept vault stays shut")

	// Deposits
	B.deposit_rate = 1
	var/obj/item/stack/money/D = bank_p_coins(/obj/item/stack/money/silvercoin, 20, "Eagles", get_turf(C))
	var/obj/item/bank_paper/note/N = B.take_deposit(D, C)
	bank_p_check(istype(N) && N.worth == 20 && (D in B) && B.vault_worth() == 20, "a deposit goes in the vault and writes a note for its worth")
	bank_p_check(B.note_value(N.serial) == 20, "a fresh note is worth its deposit")
	var/list/rec = B.notes[N.serial]
	rec["day"] = bank_today() - 10
	bank_p_check(B.note_value(N.serial) == 22, "a note earns its rate a day")
	rec["day"] = bank_today() - 1000
	bank_p_check(B.note_value(N.serial) == 38, "a note stops earning after the cap")
	bank_p_check(!B.redeem_note(N, C) && (N.serial in B.notes), "a vault short of the note keeps it on the books")
	rec["day"] = bank_today()
	var/turf/feet = get_turf(C)
	bank_p_check(B.redeem_note(N, C) && bank_p_worth(feet, null) == 20 && B.vault_worth() == 0 && !B.notes.len, "a note is paid from the vault and leaves the books")

	// Loans
	bank_p_coins(/obj/item/stack/money/silvercoin, 50, "Eagles", B)
	var/serial = B.lend(C, 30, 2, 5)
	bank_p_check(serial && B.vault_worth() == 20, "a loan is paid from the vault")
	bank_p_check(B.loan_owed(serial) == 30 && (serial in B.loans_of("boclient")), "a borrower owes the sum on their account")
	var/list/L = B.loans[serial]
	L["day"] = bank_today() - 10
	bank_p_check(B.loan_owed(serial) == 36, "a loan grows at its rate a day")
	L["day"] = bank_today() - 1000
	bank_p_check(B.loan_owed(serial) == 60, "interest stops at the sum lent")
	L["day"] = bank_today() - 10
	bank_p_check(!B.lend(C, 1000, 1, 5), "the vault never lends more than it holds")
	for (var/obj/item/stack/money/M in feet)
		qdel(M)
	var/obj/item/stack/money/R1 = bank_p_coins(/obj/item/stack/money/silvercoin, 16, "Wolves", feet)
	bank_p_check(B.repay(R1, C) == 16 && B.loan_owed(serial) == 20, "a payment comes off what is owed")
	var/obj/item/stack/money/R2 = bank_p_coins(/obj/item/stack/money/silvercoin, 25, "Wolves", feet)
	B.repay(R2, C)
	var/obj/item/bank_paper/note/Over = locate() in feet
	bank_p_check(!(serial in B.loans) && istype(Over) && Over.worth == 5, "paying off the loan clears it and an overpayment comes back as a note")
	bank_p_check(!findtext(B.books_text(), "overdue"), "no loan is overdue on clear books")

	// Marine insurance
	var/datum/craft/S = new
	S.name = "Gull"
	S.register = new
	S.register.party = "ckey:boclient"
	B.premium_rate = 2
	B.max_cover = 100
	bank_p_check(B.premium_for(100, 5) == 10, "the premium is the rate a day of the cover")
	var/obj/item/stack/money/P1 = bank_p_coins(/obj/item/stack/money/silvercoin, 12, "Wolves", feet)
	var/vault_before = B.vault_worth()
	bank_p_check(B.take_payment(P1, 10, C) == 12 && B.vault_worth() == vault_before + 10, "a premium is taken and change comes back")
	var/obj/item/bank_paper/policy/Pol = B.write_policy(S, 100, 5, C)
	bank_p_check(istype(Pol) && B.policy_in_force("Gull", "ckey:boclient") == Pol.serial, "a policy is on the books")
	bank_p_check(!B.settle_policy(Pol, C) && (Pol.serial in B.policies), "a policy in force pays nothing while she floats")
	bank_p_check(marine_insurance_loss(S) == 1, "her loss marks the policy")
	bank_p_check(marine_insurance_loss(S) == 0, "a loss is marked once")
	var/list/PR = B.policies[Pol.serial]
	bank_p_check(PR["lost"] && findtext(B.books_text(), "was lost"), "the books show the claim")
	bank_p_check(!B.settle_policy(Pol, C) && (Pol.serial in B.policies), "a vault short of the claim keeps it on the books")
	bank_p_coins(/obj/item/stack/money/goldcoin, 20, "Eagles", B)
	var/before = bank_p_worth(feet, null)
	bank_p_check(B.settle_policy(Pol, C) && bank_p_worth(feet, null) == before + 100 && !B.policies.len, "the claim is paid in full")
	var/datum/craft/S2 = new
	S2.name = "Tern"
	S2.register = new
	S2.register.party = "ckey:boclient"
	var/obj/item/bank_paper/policy/Old = B.write_policy(S2, 50, 1, C)
	var/list/OR = B.policies[Old.serial]
	OR["to"] = bank_today() - 1
	bank_p_check(marine_insurance_loss(S2) == 0, "a lapsed policy is not marked")
	bank_p_check(B.settle_policy(Old, C) && !B.policies.len, "a lapsed policy is torn up")
	qdel(B)
	bank_p_check(!(B in bank_counters), "a destroyed counter leaves the bank list")
