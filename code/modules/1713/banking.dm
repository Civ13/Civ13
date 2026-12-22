// Banks (docs/banking.md). A player builds a bank counter and takes it as
// their own, then stocks its vault with coin. The bank does three things, all
// with coin that players put in:
//
// - Deposits. Anyone hands the counter coin and gets a bank note for its
//   weighed worth. A note is a bearer paper: whoever brings it back is paid
//   its worth, plus the interest the bank promised when it wrote the note.
// - Loans. The keeper lends coin from the vault to someone standing at the
//   counter who accepts the terms. The loan is on the bank's books under the
//   borrower's name; they repay at the counter, and anyone can read the books
//   to see who is overdue. Nothing collects a debt but the keeper.
// - Marine insurance. A bank that writes policies insures a ship registered
//   to the buyer's party for a sum and a number of days, for a premium paid
//   up front. If she goes down on deep water while the policy is in force,
//   the policy is good for its full sum at the counter.
//
// It can also change one money for another, coin or printed notes, at rates
// the keeper posts: bank_exchange.dm.
//
// A bank pays only from its vault. When the vault cannot meet a note or a
// claim, the paper stays good and on the books until it can: a run on the
// bank is a real risk for its keeper. No coin is made here.
//
// Days are real days (world.realtime), so terms run across restarts.

#define BANK_DEPOSIT_RATE_MAX 2      // percent a day
#define BANK_DEPOSIT_INTEREST_DAYS 90 // a note stops earning after this
#define BANK_LOAN_RATE_MAX 10        // percent a day
#define BANK_LOAN_DAYS_MAX 60
#define BANK_LOAN_INTEREST_CAP 100   // percent of the sum lent
#define BANK_PREMIUM_RATE_MAX 20     // percent of the cover a day
#define BANK_POLICY_DAYS_MAX 30
#define BANK_BOOKS_MAX 200           // notes, loans and policies each

var/global/list/bank_counters // every bank counter in the world; lazy

// Today as a real day number with two decimals.
/// Returns the current real-world time expressed in days.
/proc/bank_today()
	return round(world.realtime / 864000, 0.01)

/// Returns days as readable text, such as 1 day or 2.5 days.
/proc/bank_days_text(days)
	days = round(days, 0.1)
	return "[days] day[days == 1 ? "" : "s"]"

// A paper a bank wrote: a bank note or a marine policy.
/obj/item/bank_paper
	name = "bank paper"
	icon = 'icons/obj/bureaucracy.dmi'
	icon_state = "paper_words"
	w_class = ITEM_SIZE_TINY
	flammable = TRUE
	var/bank_id = ""
	var/bank_name = ""
	var/serial = ""

/obj/item/bank_paper/note
	name = "bank note"
	desc = "A note promising its bearer coin from the bank that wrote it. Bring it to that bank's counter to be paid."
	var/worth = 0

/obj/item/bank_paper/policy
	name = "marine insurance policy"
	desc = "A policy insuring a ship for a sum while it is in force. If she goes down on deep water in that time, bring it to the bank's counter to claim."
	var/ship = ""
	var/cover = 0

/obj/item/bank_paper/examine(mob/user, distance = -1)
	..()
	if (!within_reach(user, src))
		return
	var/obj/structure/closet/crate/bank_counter/B = bank_counter_by_id(bank_id)
	to_chat(user, SPAN_NOTICE(B ? B.paper_text(src) : "It is written on [length(bank_name) ? bank_name : "a bank"], No. [serial]."))

/// Returns the bank counter with the given id, or null if there is none.
/proc/bank_counter_by_id(id)
	if (!length(id))
		return null
	for (var/obj/structure/closet/crate/bank_counter/B in bank_counters)
		if (B.bank_id == id)
			return B
	return null

// A ship went down on deep water: every bank marks its policies on her.
/// Returns the insured loss amount for craft C, summed over the bank counters holding its party's policies.
/proc/marine_insurance_loss(datum/craft/C)
	if (!C || !C.register || !length(C.register.party))
		return 0
	. = 0
	for (var/obj/structure/closet/crate/bank_counter/B in bank_counters)
		. += B.note_loss(C.name, C.register.party)

/obj/structure/closet/crate/bank_counter
	name = "bank counter"
	desc = "A banker's desk with a locked vault under it. Its keeper takes deposits, lends coin and may insure ships."
	icon = 'icons/obj/structures.dmi'
	icon_state = "good_desk"
	icon_opened = "good_desk"
	icon_closed = "good_desk"
	anchored = TRUE
	health = 2000
	storage_capacity = 5 * MOB_MEDIUM
	item_window = FALSE
	var/owner_account = ""
	var/owner_name = ""
	var/bank_id = ""
	var/bank_name = ""
	var/next_serial = 1
	var/deposit_rate = 0        // percent a day on new notes
	var/premium_rate = 0        // percent of the cover a day; 0 writes no policies
	var/max_cover = 0
	var/list/notes = list()     // serial -> list("worth", "day", "rate")
	var/list/loans = list()     // serial -> list("account", "name", "principal", "rate", "day", "due", "repaid")
	var/list/policies = list()  // serial -> list("ship", "party", "cover", "from", "to", "lost")

/obj/structure/closet/crate/bank_counter/on_runtime_spawn()
	..()
	bank_id = "[rand(100000, 999999)][rand(100000, 999999)]"

/obj/structure/closet/crate/bank_counter/New()
	..()
	LAZYDISTINCTADD(bank_counters, src)

/obj/structure/closet/crate/bank_counter/Destroy()
	LAZYREMOVE(bank_counters, src)
	return ..()

/obj/structure/closet/crate/bank_counter/after_load()
	..()
	LAZYDISTINCTADD(bank_counters, src)
	if (!length(bank_id))
		bank_id = "[rand(100000, 999999)][rand(100000, 999999)]"
	if (!islist(notes))
		notes = list()
	if (!islist(loans))
		loans = list()
	if (!islist(policies))
		policies = list()
	deposit_rate = isnum(deposit_rate) ? clamp(deposit_rate, 0, BANK_DEPOSIT_RATE_MAX) : 0
	premium_rate = isnum(premium_rate) ? clamp(premium_rate, 0, BANK_PREMIUM_RATE_MAX) : 0
	max_cover = isnum(max_cover) ? max(0, max_cover) : 0
	clean_exchange()
	locked = length(owner_account) ? TRUE : FALSE

/obj/structure/closet/crate/bank_counter/can_open()
	return !locked

/// Returns the bank's name, or a default if it has none.
/obj/structure/closet/crate/bank_counter/proc/bank_title()
	return length(bank_name) ? bank_name : "the bank"

/// Returns TRUE when H is the account holder who keeps this bank.
/obj/structure/closet/crate/bank_counter/proc/is_keeper(mob/living/human/H)
	return istype(H) && length(owner_account) && faction_roster_account(H) == owner_account

/// Returns the list of metal coin stacks held in the bank's vault.
/obj/structure/closet/crate/bank_counter/proc/stock()
	var/list/stacks = list()
	var/atom/holder = opened ? loc : src
	for (var/obj/item/stack/money/M in holder)
		if (M.is_metal_coin() && M.amount > 0 && M.value > 0)
			stacks += M
	return stacks

/// Returns the total worth of the coins in the vault.
/obj/structure/closet/crate/bank_counter/proc/vault_worth()
	var/worth = 0
	for (var/obj/item/stack/money/M in stock())
		worth += M.amount * M.value
	return round(worth, 0.1)

// TRUE when the vault can pay worth exactly enough in whole coins.
/// Returns TRUE when the vault can pay out worth.
/obj/structure/closet/crate/bank_counter/proc/can_pay(worth)
	return worth <= 0 || coin_pay_from(stock(), worth, null, TRUE) >= worth - 0.05

/// Returns the next unused serial number and advances the counter.
/obj/structure/closet/crate/bank_counter/proc/new_serial()
	. = "[next_serial]"
	next_serial++

// ---- Deposits ----

/// Returns what the deposit note with the given serial is currently worth, with interest.
/obj/structure/closet/crate/bank_counter/proc/note_value(serial)
	var/list/N = notes[serial]
	if (!islist(N))
		return 0
	var/days = clamp(bank_today() - N["day"], 0, BANK_DEPOSIT_INTEREST_DAYS)
	return round(N["worth"] * (1 + N["rate"] / 100 * days), 0.1)

// Writes a note for worth at rate and hands it to user. Returns the note.
/// Writes a deposit note of worth at rate for user. Returns the note paper, or null.
/obj/structure/closet/crate/bank_counter/proc/write_note(worth, rate, mob/living/human/user)
	if (worth < 0.1 || notes.len >= BANK_BOOKS_MAX)
		return null
	var/serial = new_serial()
	notes[serial] = list("worth" = round(worth, 0.1), "day" = bank_today(), "rate" = rate)
	var/obj/item/bank_paper/note/P = new(get_turf(user || src))
	P.bank_id = bank_id
	P.bank_name = bank_title()
	P.serial = serial
	P.worth = round(worth, 0.1)
	P.name = "bank note ([weighed_silver_text(P.worth)])"
	if (user)
		user.put_in_hands(P)
	return P

// The coin goes in the vault and the depositor gets a note for its worth.
/// Takes the coins M from user as a deposit and returns the note written, or null.
/obj/structure/closet/crate/bank_counter/proc/take_deposit(obj/item/stack/money/M, mob/living/human/user)
	if (!istype(M) || !M.is_metal_coin() || notes.len >= BANK_BOOKS_MAX)
		return null
	var/worth = round(M.amount * M.value, 0.1)
	if (worth < 0.1)
		return null
	if (user)
		user.drop_from_inventory(M)
	M.forceMove(src)
	var/obj/item/bank_paper/note/P = write_note(worth, deposit_rate, user)
	log_game("[key_name(user)] deposited [worth] silver at [bank_title()] kept by [owner_name] ([x],[y],[z]).")
	return P

// Pays the note's bearer. TRUE when the note was paid and torn up.
/// Redeems note P for user, paying out its worth. Returns TRUE on success.
/obj/structure/closet/crate/bank_counter/proc/redeem_note(obj/item/bank_paper/note/P, mob/living/human/user)
	if (!istype(P) || P.bank_id != bank_id || !islist(notes[P.serial]))
		return FALSE
	var/owed = note_value(P.serial)
	if (!can_pay(owed))
		return FALSE
	notes -= P.serial
	var/paid = coin_pay_from(stock(), owed, user)
	log_game("[key_name(user)] redeemed note [P.serial] of [bank_title()] for [paid] silver ([x],[y],[z]).")
	qdel(P)
	return TRUE

// Takes a held coin stack for a payment of due. Change the vault can make
// goes back in coin; anything it can't is written as a note. Returns the
// worth taken in, or 0 when the coin falls short.
/// Takes coins M from user as payment of due. Returns the amount taken, or 0.
/obj/structure/closet/crate/bank_counter/proc/take_payment(obj/item/stack/money/M, due, mob/living/human/user)
	if (!istype(M) || !M.is_metal_coin())
		return 0
	var/worth = round(M.amount * M.value, 0.1)
	if (worth < due - 0.05)
		return 0
	if (user)
		user.drop_from_inventory(M)
	M.forceMove(src)
	var/change = round(worth - due, 0.1)
	if (change >= 0.1)
		var/given = coin_pay_from(stock(), change, user)
		var/rest = round(change - given, 0.1)
		if (rest >= 0.1)
			write_note(rest, 0, user)
	return worth

// ---- Loans ----

/// Returns how much is still owed on the loan with the given serial, including interest.
/obj/structure/closet/crate/bank_counter/proc/loan_owed(serial)
	var/list/L = loans[serial]
	if (!islist(L))
		return 0
	var/days = max(0, bank_today() - L["day"])
	var/interest = min(L["principal"] * L["rate"] / 100 * days, L["principal"] * BANK_LOAN_INTEREST_CAP / 100)
	return max(0, round(L["principal"] + interest - L["repaid"], 0.1))

/// Returns the serials of loans held by account.
/obj/structure/closet/crate/bank_counter/proc/loans_of(account)
	var/list/found = list()
	for (var/serial in loans)
		var/list/L = loans[serial]
		if (islist(L) && L["account"] == account)
			found += serial
	return found

// Lends worth from the vault to borrower at rate for days. Returns the
// loan's serial, or null when the vault can't pay it.
/// Lends worth to borrower at rate for days. Returns the loan record, or null when refused.
/obj/structure/closet/crate/bank_counter/proc/lend(mob/living/human/borrower, worth, rate, days)
	var/account = faction_roster_account(borrower)
	if (!account || worth < 0.1 || loans.len >= BANK_BOOKS_MAX || !can_pay(worth))
		return null
	var/paid = coin_pay_from(stock(), worth, borrower)
	var/serial = new_serial()
	var/today = bank_today()
	loans[serial] = list("account" = account, "name" = borrower.real_name, "principal" = paid, "rate" = clamp(rate, 0, BANK_LOAN_RATE_MAX), "day" = today, "due" = today + clamp(days, 1, BANK_LOAN_DAYS_MAX), "repaid" = 0)
	log_game("[bank_title()] kept by [owner_name] lent [paid] silver to [key_name(borrower)] at [rate]% a day for [days] days ([x],[y],[z]).")
	return serial

// Coin in hand goes to the borrower's loans, oldest first. A payment over
// what they owe comes back as a note. Returns the worth taken.
/// Repays the user's loans using coins M. Returns the amount accepted.
/obj/structure/closet/crate/bank_counter/proc/repay(obj/item/stack/money/M, mob/living/human/user)
	var/account = faction_roster_account(user)
	var/list/mine = loans_of(account)
	if (!istype(M) || !M.is_metal_coin() || !mine.len)
		return 0
	var/worth = round(M.amount * M.value, 0.1)
	user.drop_from_inventory(M)
	M.forceMove(src)
	var/left = worth
	for (var/serial in mine)
		var/owed = loan_owed(serial)
		var/part = min(owed, left)
		var/list/L = loans[serial]
		L["repaid"] += part
		left = round(left - part, 0.1)
		if (loan_owed(serial) < 0.1)
			loans -= serial
			to_chat(user, SPAN_NOTICE("Your loan No. [serial] is paid off."))
		if (left < 0.1)
			break
	if (left >= 0.1)
		write_note(left, 0, user)
	log_game("[key_name(user)] repaid [worth - left] silver to [bank_title()] kept by [owner_name] ([x],[y],[z]).")
	return worth

// ---- Marine insurance ----

/// Returns the premium for insuring cover for days.
/obj/structure/closet/crate/bank_counter/proc/premium_for(cover, days)
	return max(0.1, round(cover * premium_rate / 100 * days, 0.1))

/// Returns the serial of a policy in force for ship and party, or null.
/obj/structure/closet/crate/bank_counter/proc/policy_in_force(ship, party)
	var/today = bank_today()
	for (var/serial in policies)
		var/list/P = policies[serial]
		if (islist(P) && P["ship"] == ship && P["party"] == party && !P["lost"] && P["to"] >= today)
			return serial
	return null

// Writes a policy for user on craft C. The premium was taken already.
/// Writes an insurance policy for craft C with cover for days, for user. Returns the policy, or null.
/obj/structure/closet/crate/bank_counter/proc/write_policy(datum/craft/C, cover, days, mob/living/human/user)
	if (!C || !C.register || !length(C.register.party) || policies.len >= BANK_BOOKS_MAX)
		return null
	var/serial = new_serial()
	var/today = bank_today()
	policies[serial] = list("ship" = C.name, "party" = C.register.party, "cover" = round(cover, 0.1), "from" = today, "to" = today + clamp(days, 1, BANK_POLICY_DAYS_MAX), "lost" = 0)
	var/obj/item/bank_paper/policy/P = new(get_turf(user || src))
	P.bank_id = bank_id
	P.bank_name = bank_title()
	P.serial = serial
	P.ship = C.name
	P.cover = round(cover, 0.1)
	P.name = "marine insurance policy (the [C.name])"
	if (user)
		user.put_in_hands(P)
	log_game("[bank_title()] kept by [owner_name] insured [C.name] of [C.register.party] for [cover] silver, [days] days, for [key_name(user)] ([x],[y],[z]).")
	return P

/// Marks any policies in force for ship and party as lost. Returns how many were marked.
/obj/structure/closet/crate/bank_counter/proc/note_loss(ship, party)
	. = 0
	var/today = bank_today()
	for (var/serial in policies)
		var/list/P = policies[serial]
		if (islist(P) && P["ship"] == ship && P["party"] == party && !P["lost"] && P["from"] <= today && P["to"] >= today)
			P["lost"] = today
			.++

// Pays a claim on a lost ship, or tears up a lapsed policy. TRUE when the
// policy left the books.
/// Settles insurance policy P for user. Returns TRUE on success.
/obj/structure/closet/crate/bank_counter/proc/settle_policy(obj/item/bank_paper/policy/P, mob/living/human/user)
	if (!istype(P) || P.bank_id != bank_id)
		return FALSE
	var/list/R = policies[P.serial]
	if (!islist(R))
		return FALSE
	if (R["lost"])
		if (!can_pay(R["cover"]))
			return FALSE
		policies -= P.serial
		var/paid = coin_pay_from(stock(), R["cover"], user)
		log_game("[bank_title()] kept by [owner_name] paid [paid] silver to [key_name(user)] on the loss of [R["ship"]] ([x],[y],[z]).")
		qdel(P)
		return TRUE
	if (R["to"] < bank_today())
		policies -= P.serial
		qdel(P)
		return TRUE
	return FALSE

// ---- Reading ----

/// Returns the description text for bank paper P.
/obj/structure/closet/crate/bank_counter/proc/paper_text(obj/item/bank_paper/P)
	if (istype(P, /obj/item/bank_paper/note))
		if (!islist(notes[P.serial]))
			return "A note of [bank_title()], No. [P.serial]. It is no longer on the bank's books."
		var/list/N = notes[P.serial]
		return "A note of [bank_title()], No. [P.serial], for [weighed_silver_text(N["worth"])] at [N["rate"]]% a day. Worth [weighed_silver_text(note_value(P.serial))] today."
	var/list/R = policies[P.serial]
	if (!islist(R))
		return "A policy of [bank_title()], No. [P.serial]. It is no longer on the bank's books."
	var/today = bank_today()
	var/state = R["lost"] ? "She was lost: the claim is good for [weighed_silver_text(R["cover"])]." : (R["to"] < today ? "It has lapsed." : "In force for [bank_days_text(R["to"] - today)] more.")
	return "A policy of [bank_title()], No. [P.serial], on the [R["ship"]] for [weighed_silver_text(R["cover"])]. [state]"

/// Returns the text of the bank's books: vault, notes, loans and policies.
/obj/structure/closet/crate/bank_counter/proc/books_text()
	var/today = bank_today()
	var/list/lines = list("<b>[bank_title()]</b>[length(owner_name) ? ", kept by [owner_name]" : ""]")
	lines += "The vault holds [weighed_silver_text(vault_worth())]."
	var/owed_notes = 0
	for (var/serial in notes)
		owed_notes += note_value(serial)
	lines += "Deposits pay [deposit_rate]% a day. Notes out: [notes.len], worth [weighed_silver_text(owed_notes)] today."
	if (premium_rate > 0 && max_cover > 0)
		lines += "It insures ships up to [weighed_silver_text(max_cover)] at [premium_rate]% of the cover a day."
	else
		lines += "It writes no marine policies."
	for (var/serial in loans)
		var/list/L = loans[serial]
		if (!islist(L))
			continue
		var/due = L["due"] - today
		lines += "Loan No. [serial]: [L["name"]] owes [weighed_silver_text(loan_owed(serial))], [due >= 0 ? "due in [bank_days_text(due)]" : "<b>overdue by [bank_days_text(-due)]</b>"]."
	var/in_force = 0
	for (var/serial in policies)
		var/list/P = policies[serial]
		if (!islist(P))
			continue
		if (P["lost"])
			lines += "Policy No. [serial]: the [P["ship"]] was lost; [weighed_silver_text(P["cover"])] is owed on the claim."
		else if (P["to"] >= today)
			in_force++
	lines += "Policies in force: [in_force]."
	if (exchange.len)
		lines += "<b>Exchange</b>"
		lines += exchange_lines()
	else
		lines += "It changes no money."
	return jointext(lines, "<br>")

/obj/structure/closet/crate/bank_counter/examine(mob/user, distance = -1)
	..()
	if (within_reach(user, src, 2))
		to_chat(user, SPAN_NOTICE(books_text()))

// ---- Hands ----

/obj/structure/closet/crate/bank_counter/attack_hand(mob/living/human/user)
	if (!istype(user))
		return ..()
	add_fingerprint(user)
	if (!length(owner_account))
		var/account = faction_roster_account(user)
		if (!account)
			return ..()
		if (WWinput(user, "Keep this counter as your bank? It locks, and only you can open its vault or set its terms.", "Bank", "Cancel", list("Keep it", "Cancel")) != "Keep it" || length(owner_account) || !user.Adjacent(src))
			return
		owner_account = account
		owner_name = user.real_name
		if (opened)
			close()
		locked = TRUE
		to_chat(user, SPAN_NOTICE("The bank is yours. Stock its vault with coin and set its terms."))
		return
	if (is_keeper(user))
		keeper_menu(user)
		return
	var/list/choices = list("Read the books")
	if (premium_rate > 0 && max_cover > 0)
		choices += "Insure a ship"
	if (bank_telegraph())
		choices += "Read other banks' rates by wire"
	choices += "Cancel"
	var/choice = WWinput(user, "Hand coin to the counter to deposit it or repay a loan, or a note or policy to be paid. Hand it coin or printed money to change it for another.", bank_title(), "Read the books", choices)
	if (choice == "Read the books")
		to_chat(user, SPAN_NOTICE(books_text()))
	else if (choice == "Insure a ship")
		insure_menu(user)
	else if (choice == "Read other banks' rates by wire" && user.Adjacent(src))
		read_wire_rates(user)

/// Shows the keeper's menu to user.
/obj/structure/closet/crate/bank_counter/proc/keeper_menu(mob/living/human/user)
	var/list/choices = list(opened ? "Close and lock the vault" : "Open the vault", "Name the bank", "Set deposit interest", "Set marine insurance", "Set exchange rates", "Lend coin", "Read the books", "Give up the bank", "Cancel")
	if (bank_telegraph())
		choices.Insert(choices.len - 1, "Read other banks' rates by wire")
	var/choice = WWinput(user, "Your vault holds [weighed_silver_text(vault_worth())].", bank_title(), "Read the books", choices)
	if (!choice || choice == "Cancel" || !user.Adjacent(src) || !is_keeper(user))
		return
	switch (choice)
		if ("Open the vault")
			locked = FALSE
			open()
		if ("Close and lock the vault")
			close()
			locked = TRUE
		if ("Read the books")
			to_chat(user, SPAN_NOTICE(books_text()))
		if ("Name the bank")
			var/new_name = sanitize(player_input(user, "Name the bank (its notes and policies carry the name they were written with).", "Bank", bank_name, "text", null, TRUE), 40)
			if (length(new_name) && is_keeper(user))
				bank_name = new_name
				name = "[new_name] counter"
		if ("Set deposit interest")
			var/rate = player_input(user, "Pay what interest on new deposits, in percent a day (0 to [BANK_DEPOSIT_RATE_MAX])? Notes already written keep their rate; a note stops earning after [BANK_DEPOSIT_INTEREST_DAYS] days.", "Deposit interest", deposit_rate, "num", null, TRUE)
			if (isnum(rate) && is_keeper(user))
				deposit_rate = clamp(round(rate, 0.1), 0, BANK_DEPOSIT_RATE_MAX)
				to_chat(user, SPAN_NOTICE("New deposits earn [deposit_rate]% a day."))
		if ("Set marine insurance")
			var/rate = player_input(user, "Charge what premium, in percent of the cover a day (0 writes no policies, up to [BANK_PREMIUM_RATE_MAX])?", "Marine insurance", premium_rate, "num", null, TRUE)
			if (!isnum(rate) || !is_keeper(user))
				return
			var/cover = player_input(user, "Insure a ship for at most how much, in silver?", "Marine insurance", max_cover, "num", null, TRUE)
			if (!isnum(cover) || !is_keeper(user))
				return
			premium_rate = clamp(round(rate, 0.1), 0, BANK_PREMIUM_RATE_MAX)
			max_cover = max(0, round(cover))
			to_chat(user, SPAN_NOTICE(premium_rate > 0 && max_cover > 0 ? "The bank insures ships up to [weighed_silver_text(max_cover)] at [premium_rate]% a day." : "The bank writes no policies."))
		if ("Set exchange rates")
			exchange_keeper_menu(user)
		if ("Read other banks' rates by wire")
			read_wire_rates(user)
		if ("Lend coin")
			lend_menu(user)
		if ("Give up the bank")
			if (notes.len || loans.len || policies.len)
				to_chat(user, SPAN_WARNING("The bank still has notes, loans or policies on its books."))
				return
			if (WWinput(user, "Give up the bank? Its coin stays in the vault, and the next to claim it gets it.", "Bank", "Cancel", list("Give it up", "Cancel")) != "Give it up" || !is_keeper(user))
				return
			owner_account = ""
			owner_name = ""
			deposit_rate = 0
			premium_rate = 0
			max_cover = 0
			exchange = list()
			exchange_reserve = 0
			exchange_trades = list()
			exchange_offers = list()
			locked = FALSE

/// Shows the lending menu so user can lend to a borrower at the counter.
/obj/structure/closet/crate/bank_counter/proc/lend_menu(mob/living/human/user)
	var/list/people = list()
	for (var/mob/living/human/H in range(1, src))
		if (storey_out_of_reach(src, H))
			continue
		if (H != user && H.stat == CONSCIOUS && faction_roster_account(H))
			people[H.real_name] = H
	if (!people.len)
		to_chat(user, SPAN_WARNING("The borrower must stand at the counter."))
		return
	var/pick = WWinput(user, "Lend to whom?", "Lend coin", "Cancel", people + "Cancel")
	if (!pick || !(pick in people))
		return
	var/mob/living/human/B = people[pick]
	var/worth = player_input(user, "Lend how much, in silver? The vault holds [weighed_silver_text(vault_worth())].", "Lend coin", 10, "num", null, TRUE)
	if (!isnum(worth) || worth < 0.1)
		return
	var/rate = player_input(user, "At what interest, in percent a day (0 to [BANK_LOAN_RATE_MAX])? Interest never comes to more than the sum lent.", "Lend coin", 1, "num", null, TRUE)
	if (!isnum(rate))
		return
	var/days = player_input(user, "Due in how many days (1 to [BANK_LOAN_DAYS_MAX])?", "Lend coin", 7, "num", null, TRUE)
	if (!isnum(days))
		return
	worth = round(worth, 0.1)
	rate = clamp(round(rate, 0.1), 0, BANK_LOAN_RATE_MAX)
	days = clamp(round(days), 1, BANK_LOAN_DAYS_MAX)
	if (!can_pay(worth))
		to_chat(user, SPAN_WARNING("The vault can't pay out [weighed_silver_text(worth)] in coin."))
		return
	to_chat(user, SPAN_NOTICE("You offer [B] the loan."))
	if (WWinput(B, "[user] offers you a loan of [weighed_silver_text(worth)] from [bank_title()] at [rate]% a day, due in [bank_days_text(days)]. Your name goes on the bank's books, where anyone can read it.", "A loan", "Refuse", list("Accept", "Refuse")) != "Accept")
		to_chat(user, SPAN_NOTICE("[B] refuses the loan."))
		return
	// Both still at the counter, the keeper still keeps it, the vault still holds it.
	if (QDELETED(src) || !is_keeper(user) || !user.Adjacent(src) || !B.Adjacent(src) || B.stat != CONSCIOUS || !can_pay(worth))
		return
	var/serial = lend(B, worth, rate, days)
	if (serial)
		visible_message(SPAN_NOTICE("[user] lends [B] [weighed_silver_text(worth)] from [bank_title()]."))

/// Shows the insurance menu so user can insure one of their party's ships.
/obj/structure/closet/crate/bank_counter/proc/insure_menu(mob/living/human/user)
	var/party = party_train_party_of(user)
	var/list/ships = list()
	for (var/datum/craft/C in crafts)
		if (C.register && party && C.register.party == party && C.ledger)
			ships["the [C.name]"] = C
	if (!ships.len)
		to_chat(user, SPAN_WARNING("No ship afloat is registered to you or your faction."))
		return
	var/pick = WWinput(user, "Insure which ship?", "Marine insurance", "Cancel", ships + "Cancel")
	if (!pick || !(pick in ships))
		return
	var/datum/craft/C = ships[pick]
	if (policy_in_force(C.name, party))
		to_chat(user, SPAN_WARNING("[bank_title()] already insures the [C.name]."))
		return
	var/cover = player_input(user, "Insure her for how much, in silver (up to [weighed_silver_text(max_cover)])?", "Marine insurance", max_cover, "num", null, TRUE)
	if (!isnum(cover) || cover < 1)
		return
	var/days = player_input(user, "For how many days (1 to [BANK_POLICY_DAYS_MAX])?", "Marine insurance", 7, "num", null, TRUE)
	if (!isnum(days))
		return
	cover = min(round(cover), max_cover)
	days = clamp(round(days), 1, BANK_POLICY_DAYS_MAX)
	var/premium = premium_for(cover, days)
	var/obj/item/stack/money/M = user.get_active_hand()
	if (!istype(M) || !M.is_metal_coin())
		to_chat(user, SPAN_WARNING("The premium is [weighed_silver_text(premium)]. Hold the coin for it and ask again."))
		return
	if (WWinput(user, "Insure the [C.name] for [weighed_silver_text(cover)] for [bank_days_text(days)]? The premium is [weighed_silver_text(premium)], paid now from the coin in your hand.", "Marine insurance", "Cancel", list("Pay the premium", "Cancel")) != "Pay the premium")
		return
	// The terms, the ship and the coin are checked again after the prompt.
	if (QDELETED(src) || QDELETED(M) || M != user.get_active_hand() || !user.Adjacent(src) || premium_rate <= 0 || cover > max_cover || premium != premium_for(cover, days) || policy_in_force(C.name, party) || !(C in crafts))
		return
	if (!take_payment(M, premium, user))
		to_chat(user, SPAN_WARNING("That coin doesn't make up [weighed_silver_text(premium)]."))
		return
	write_policy(C, cover, days, user)
	to_chat(user, SPAN_NOTICE("[bank_title()] insures the [C.name] for [weighed_silver_text(cover)]."))

/obj/structure/closet/crate/bank_counter/attackby(obj/item/W, mob/living/human/user)
	if (!istype(user) || !length(owner_account))
		return ..()
	if (istype(W, /obj/item/bank_paper))
		var/obj/item/bank_paper/P = W
		if (P.bank_id != bank_id)
			to_chat(user, SPAN_WARNING("That paper is not on this bank's books."))
			return TRUE
		if (istype(P, /obj/item/bank_paper/note))
			if (!islist(notes[P.serial]))
				to_chat(user, SPAN_WARNING("That note is no longer on the books."))
			else if (!redeem_note(P, user))
				to_chat(user, SPAN_WARNING("The vault can't pay [weighed_silver_text(note_value(P.serial))] in coin. The note stays good."))
			else
				visible_message(SPAN_NOTICE("[user] is paid on a note at [bank_title()]."))
			return TRUE
		if (istype(P, /obj/item/bank_paper/policy))
			var/list/R = policies[P.serial]
			if (!islist(R))
				to_chat(user, SPAN_WARNING("That policy is no longer on the books."))
			else if (settle_policy(P, user))
				to_chat(user, SPAN_NOTICE(R["lost"] ? "[bank_title()] pays the claim on the [R["ship"]]." : "The lapsed policy is torn up."))
			else if (R["lost"])
				to_chat(user, SPAN_WARNING("The vault can't meet the claim of [weighed_silver_text(R["cover"])]. It stays on the books."))
			else
				to_chat(user, SPAN_NOTICE(paper_text(P)))
			return TRUE
	if (!istype(W, /obj/item/stack/money))
		return ..()
	var/obj/item/stack/money/M = W
	if (!exchange_key(M))
		to_chat(user, SPAN_WARNING("The bank takes struck metal coin and printed currency only."))
		return TRUE
	if (is_keeper(user))
		if (opened)
			return ..()
		user.drop_from_inventory(M)
		M.forceMove(src)
		to_chat(user, SPAN_NOTICE("You put [M.amount] [M.name] in the vault."))
		return TRUE
	if (!M.is_metal_coin())
		exchange_menu(M, user)
		return TRUE
	var/amount = M.amount
	var/list/choices = list("Deposit")
	if (exchange_rate(exchange_key(M), "buy") > 0)
		choices += "Change it for other money"
	var/list/mine = loans_of(faction_roster_account(user))
	if (mine.len)
		choices.Insert(1, "Repay my loan")
	choices += "Cancel"
	var/choice = WWinput(user, "Your [amount] [M.name] weigh in at [weighed_silver_text(amount * M.value)].[deposit_rate ? " Deposits earn [deposit_rate]% a day." : ""]", bank_title(), "Cancel", choices)
	if (!choice || choice == "Cancel" || QDELETED(M) || M.amount != amount || !user.Adjacent(src) || !(M in list(user.get_active_hand(), user.get_inactive_hand())))
		return TRUE
	if (choice == "Change it for other money")
		exchange_menu(M, user)
	else if (choice == "Repay my loan")
		repay(M, user)
		to_chat(user, SPAN_NOTICE("[bank_title()] takes your payment."))
	else if (take_deposit(M, user))
		to_chat(user, SPAN_NOTICE("[bank_title()] writes you a note for your coin."))
	else
		to_chat(user, SPAN_WARNING("[bank_title()] can't take more deposits."))
	return TRUE

#undef BANK_DEPOSIT_RATE_MAX
#undef BANK_DEPOSIT_INTEREST_DAYS
#undef BANK_LOAN_RATE_MAX
#undef BANK_LOAN_DAYS_MAX
#undef BANK_LOAN_INTEREST_CAP
#undef BANK_PREMIUM_RATE_MAX
#undef BANK_POLICY_DAYS_MAX
#undef BANK_BOOKS_MAX
