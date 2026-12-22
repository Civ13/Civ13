// ============================================================
// The spellbook (Station Crew Wizard)
// ------------------------------------------------------------
// A wizard has points to spend on spells and goods. The book lists every
// /datum/wizard_spell and /datum/wizard_good by chapter; a spell learnt again
// rests less. Points come back for what is given up, but only in the den.
// Only its owner can read it: anyone else finds blank pages.
// The points and spells belong to the role (/datum/antagonist/wizard), not
// to the book, so a stolen book is worth nothing.
// ============================================================

#define SPELLBOOK_WINDOW "wizard_spellbook"

// Things the book sells besides spells.
/datum/wizard_good
	var/id = null
	var/name = "good"
	var/desc = ""
	var/cost = 1
	var/icon_state = "scroll"
	var/list/paths = null

/datum/wizard_good/scroll
	id = "scroll"
	name = "Scroll of passage"
	desc = "Read it to go to a department of your choice, twice. It needs no robe and no rest."
	icon_state = "scroll"
	paths = list(/obj/item/weapon/wizard_scroll)

/datum/wizard_good/draught
	id = "draught"
	name = "Mending draught"
	desc = "One drink closes your wounds and stops bleeding."
	icon_state = "draught"
	paths = list(/obj/item/weapon/wizard_draught)

/datum/wizard_good/clothes
	id = "clothes"
	name = "Spare robe and hat"
	desc = "For when someone takes the ones you wear."
	icon_state = "hat"
	paths = list(/obj/item/clothing/suit/wizard_robe, /obj/item/clothing/head/wizard_hat)

/datum/wizard_good/warded_robe
	id = "warded_robe"
	name = "Warded robe"
	desc = "A robe with steel wire in its weave. It takes a third off blows and shots, and serves for casting like any other."
	cost = 2
	icon_state = "robe"
	paths = list(/obj/item/clothing/suit/wizard_robe/warded)

/// Every spell the book teaches by id, one of each to read from, made on first use.
/proc/wizard_spell_catalogue()
	var/static/list/catalogue = null
	if (!catalogue)
		catalogue = list()
		for (var/path in subtypesof(/datum/wizard_spell))
			var/datum/wizard_spell/S = new path
			if (S.id)
				catalogue[S.id] = S
	return catalogue

/// Every good the book sells by id, made on first use.
/proc/wizard_good_catalogue()
	var/static/list/catalogue = null
	if (!catalogue)
		catalogue = list()
		for (var/path in subtypesof(/datum/wizard_good))
			var/datum/wizard_good/G = new path
			if (G.id)
				catalogue[G.id] = G
	return catalogue

// ---------------------------------------------------------------- learning

/datum/antagonist/wizard
	var/points = WIZARD_START_POINTS
	// Spells learnt: id = /datum/wizard_spell.
	var/list/spells = list()
	// Names of goods bought, for the round-end report.
	var/list/goods = list()

/// TRUE when what the wizard learnt can still be given up for its points: in the den, before they leave.
/datum/antagonist/wizard/proc/can_refund()
	return den && owner?.current && den.holds(owner.current)

/// Learns the spell id, or learns it once more. Returns a line saying what came of it.
/datum/antagonist/wizard/proc/learn(id)
	var/datum/wizard_spell/plan = wizard_spell_catalogue()[id]
	if (!plan)
		return "There is no such page."
	var/datum/wizard_spell/S = spells[id]
	if (S && !S.can_learn_more())
		return "You know all there is to know of [S.name]."
	if (plan.cost > points)
		return "[plan.name] takes [plan.cost] point\s. You have [points]."
	points -= plan.cost
	if (S)
		S.level++
		return "You study [S.name] further. It now rests [S.rest_time() / 10] seconds."
	S = new plan.type
	S.wizard = src
	spells[id] = S
	S.button = new /datum/action/wizard_spell(S)
	if (isliving(owner?.current))
		S.button.Grant(owner.current)
	return "You learn [S.name]. Its button is at the top of your screen."

/// Gives up spell id whole and takes its points back, in the den. Returns a line saying what came of it.
/datum/antagonist/wizard/proc/unlearn(id)
	var/datum/wizard_spell/S = spells[id]
	if (!S)
		return "You do not know that spell."
	if (!can_refund())
		return "You can only give up a spell in the den."
	points += S.cost * S.level
	spells -= id
	. = "You forget [S.name]. You have [points] point\s."
	qdel(S)

/// Buys the good id for H. Returns a line saying what came of it.
/datum/antagonist/wizard/proc/buy_good(id, mob/living/human/H)
	var/datum/wizard_good/G = wizard_good_catalogue()[id]
	if (!G || !istype(H))
		return "There is no such page."
	if (G.cost > points)
		return "[G.name] takes [G.cost] point\s. You have [points]."
	points -= G.cost
	goods += G.name
	for (var/path in G.paths)
		var/obj/item/I = new path(get_turf(H))
		if (!H.put_in_hands(I))
			I.loft_item_settle(H)
	return "[G.name]: yours. It lies in your hands or at your feet."

/// Takes a good bought in the den back out of H's hands for its points. Returns a line saying what came of it.
/datum/antagonist/wizard/proc/return_good(id, mob/living/human/H)
	var/datum/wizard_good/G = wizard_good_catalogue()[id]
	if (!G || !(G.name in goods))
		return "You have not bought that."
	if (!can_refund())
		return "You can only give something back in the den."
	var/list/given = list()
	for (var/path in G.paths)
		var/obj/item/I = locate(path) in list(H.l_hand, H.r_hand)
		if (!I || I.type != path || !good_as_new(I))
			return "Hold it in your hands, unused, to give it back."
		given += I
	for (var/obj/item/I in given)
		H.drop_from_inventory(I)
		qdel(I)
	points += G.cost
	goods -= G.name
	return "You give back the [lowertext(G.name)]. You have [points] point\s."

/// TRUE when I has not been used.
/datum/antagonist/wizard/proc/good_as_new(obj/item/I)
	var/obj/item/weapon/wizard_scroll/S = I
	return !istype(S) || S.uses == initial(S.uses)

// ---------------------------------------------------------------- the book

/obj/item/weapon/wizard_spellbook
	name = "spellbook"
	desc = "A thick book bound in dark blue leather, with silver corners and a silver star on its cover."
	icon = 'icons/obj/wizard.dmi'
	icon_state = "book"
	item_state = "book"
	item_icons = list(
		slot_l_hand_str = 'icons/mob/items/lefthand_wizard.dmi',
		slot_r_hand_str = 'icons/mob/items/righthand_wizard.dmi',
		)
	w_class = ITEM_SIZE_NORMAL
	force = 4
	flammable = FALSE
	should_save = FALSE
	// The page open now: a spell or good id, or null for the title page.
	var/tmp/page = null
	// What came of the last thing done, shown at the foot of the page.
	var/tmp/note = null

/obj/item/weapon/wizard_spellbook/attack_self(mob/user)
	var/datum/antagonist/wizard/W = wizard_role(user)
	if (!W)
		to_chat(user, SPAN_NOTICE("You leaf through \the [src]. Every page is blank."))
		return TRUE
	playsound(get_turf(src), pick('sound/effects/pageturn1.ogg', 'sound/effects/pageturn2.ogg', 'sound/effects/pageturn3.ogg'), 40, TRUE)
	show_pages(user, W)
	return TRUE

/obj/item/weapon/wizard_spellbook/Topic(href, list/href_list)
	var/mob/living/human/H = usr
	var/datum/antagonist/wizard/W = wizard_role(H)
	if (!W || !istype(H) || H.incapacitated() || !within_reach(H, src))
		return
	turn_to(H, W, href_list)
	show_pages(H, W)

/// Does what a link in the book asks for.
/obj/item/weapon/wizard_spellbook/proc/turn_to(mob/living/human/H, datum/antagonist/wizard/W, list/href_list)
	note = null
	if (href_list["page"])
		page = href_list["page"] == "title" ? null : href_list["page"]
		playsound(get_turf(src), 'sound/effects/pageturn2.ogg', 30, TRUE)
	else if (href_list["learn"])
		page = href_list["learn"]
		note = W.learn(page)
	else if (href_list["unlearn"])
		page = href_list["unlearn"]
		note = W.unlearn(page)
	else if (href_list["buy"])
		page = href_list["buy"]
		note = W.buy_good(page, H)
	else if (href_list["give"])
		page = href_list["give"]
		note = W.return_good(page, H)

/// Opens the book for user.
/obj/item/weapon/wizard_spellbook/proc/show_pages(mob/user, datum/antagonist/wizard/W)
	if (!user.client)
		return
	send_rsc(user, 'UI/images/wizard_book.png', "wizard_book.png")
	show_browse(user, book_html(W), "window=[SPELLBOOK_WINDOW];size=860x700;can_resize=1")

/// The whole book as a page: the contents on the left leaf, the open entry on the right.
/obj/item/weapon/wizard_spellbook/proc/book_html(datum/antagonist/wizard/W)
	return "<!DOCTYPE html><html><head><meta charset='utf-8'><title>Spellbook</title><style>[book_style()]</style></head><body><div class='book'><div class='leaf left'>[contents_html(W)]</div><div class='leaf right'>[entry_html(W)]</div></div></body></html>"

/// The contents: each chapter with its entries, what they cost and what is known already.
/obj/item/weapon/wizard_spellbook/proc/contents_html(datum/antagonist/wizard/W)
	var/list/html = list("<div class='points'><b>[W.points]</b> point\s left</div>")
	for (var/chapter in list(WIZARD_CHAPTER_ATTACK, WIZARD_CHAPTER_TRAVEL, WIZARD_CHAPTER_HELP))
		html += "<h2>[chapter]</h2>"
		var/list/entries = wizard_spell_catalogue()
		for (var/id in entries)
			var/datum/wizard_spell/S = entries[id]
			if (S.chapter != chapter)
				continue
			var/datum/wizard_spell/known = W.spells[id]
			html += entry_line(id, S.name, S.cost, W.points, S.icon_state, known ? "known [roman_numeral(known.level)]" : null)
	html += "<h2>[WIZARD_CHAPTER_ITEMS]</h2>"
	var/list/shelf = wizard_good_catalogue()
	for (var/id in shelf)
		var/datum/wizard_good/G = shelf[id]
		html += entry_line(id, G.name, G.cost, W.points, G.icon_state, (G.name in W.goods) ? "bought" : null)
	return html.Join()

/// One line of the contents.
/obj/item/weapon/wizard_spellbook/proc/entry_line(id, title, cost, points, state, mark)
	return "<a class='line[page == id ? " open" : ""][mark ? " known" : ""][cost > points && !mark ? " dear" : ""]' href='?src=\ref[src];page=[id]'>[picture(state, FALSE)]<span class='name'>[title]</span>[mark ? "<span class='mark'>[mark]</span>" : ""]<span class='cost'>[cost]</span></a>"

/// The picture of a spell or good: a cell of the sheet tests/sprites/create_station_wizard.py draws from the button icons.
/obj/item/weapon/wizard_spellbook/proc/picture(state, large)
	var/list/order = list("fireball", "stars", "repulse", "blink", "teleport", "jaunt", "knock", "disable", "smoke", "forcewall", "giant", "recall", "scroll", "draught", "hat", "robe")
	var/n = max(1, order.Find(state)) - 1
	return "<i class='pic[large ? " big" : ""]' style='background-position:-[n * (large ? 64 : 24)]px 0'></i>"

/// The open entry, or the title page.
/obj/item/weapon/wizard_spellbook/proc/entry_html(datum/antagonist/wizard/W)
	var/list/html = list()
	var/datum/wizard_spell/S = wizard_spell_catalogue()[page]
	var/datum/wizard_good/G = wizard_good_catalogue()[page]
	if (S)
		var/datum/wizard_spell/known = W.spells[page]
		var/datum/wizard_spell/now = known || S
		html += "[picture(S.icon_state, TRUE)]<h1>[S.name]</h1><p>[S.desc]</p><table>"
		html += "<tr><th>Cost</th><td>[S.cost] point\s</td></tr>"
		html += "<tr><th>Rest</th><td>[now.rest_time() / 10] seconds</td></tr>"
		html += "<tr><th>Needs</th><td>[S.needs_robe ? "robe and hat, free hands" : "free hands"]</td></tr>"
		if (S.words)
			html += "<tr><th>Words</th><td><i>[S.words]</i></td></tr>"
		if (known)
			html += "<tr><th>Known</th><td>level [roman_numeral(known.level)]</td></tr>"
		html += "</table>"
		if (!known)
			html += action_link("learn", "Learn it", S.cost <= W.points)
		else if (known.can_learn_more())
			html += action_link("learn", "Study it further: [known.rest_time(known.level + 1) / 10] seconds of rest", S.cost <= W.points)
		if (known && W.can_refund())
			html += action_link("unlearn", "Forget it: [known.cost * known.level] point\s back", TRUE)
	else if (G)
		html += "[picture(G.icon_state, TRUE)]<h1>[G.name]</h1><p>[G.desc]</p><table><tr><th>Cost</th><td>[G.cost] point\s</td></tr></table>"
		html += action_link("buy", "Take one", G.cost <= W.points)
		if ((G.name in W.goods) && W.can_refund())
			html += action_link("give", "Give one back", TRUE)
	else
		html += "<h1>The Book</h1><p>Choose a page on the left to read it.</p>"
		html += "<p>Most spells need your robe and hat on, your hands free and your voice. Each one rests after you cast it.</p>"
		html += "<p>[W.can_refund() ? "While you are in the den you can give up a spell and take its points back." : "You have left the den, so you cannot give a spell up any more."]</p>"
	if (note)
		html += "<div class='note'>[note]</div>"
	return html.Join()

/// A button on the page; dull when it cannot be used.
/obj/item/weapon/wizard_spellbook/proc/action_link(what, words, usable)
	return usable ? "<a class='act' href='?src=\ref[src];[what]=[page]'>[words]</a>" : "<span class='act dull'>[words]</span>"

/// The look of the book.
/obj/item/weapon/wizard_spellbook/proc/book_style()
	return {"
*{box-sizing:border-box}
html,body{height:100%;margin:0}
body{background:#10131f;font:15px/1.4 Georgia,'Times New Roman',serif;color:#33241a;padding:14px}
.book{display:flex;height:100%;background:#26305a;border:3px solid #141a36;border-radius:10px;padding:10px;box-shadow:inset 0 0 0 2px #b9c3dc}
.leaf{flex:1 1 50%;height:100%;overflow-y:auto;scrollbar-width:thin;scrollbar-color:#a58d5c transparent;background:#efe2c2;padding:12px 20px}
.left{border-radius:6px 0 0 6px;box-shadow:inset -18px 0 22px -14px #7a6238}
.right{border-radius:0 6px 6px 0;box-shadow:inset 18px 0 22px -14px #7a6238;padding-left:28px}
h1{font-size:25px;margin:2px 0 8px;color:#26305a;font-weight:normal}
h2{font-size:15px;margin:9px 0 2px;color:#7b2d26;border-bottom:1px solid #b89f6c;font-weight:normal;letter-spacing:1px}
p{margin:0 0 10px}
.points{font-size:16px;color:#26305a}
.points b{font-size:24px}
a.line{display:flex;align-items:center;color:#33241a;text-decoration:none;padding:1px 4px;border-radius:3px}
a.line:hover,a.line.open{background:#dcc794}
a.line.dear{color:#8d7a5a}
.name{flex:1;margin-left:8px}
.mark{font-size:12px;color:#2f6b3a;margin-right:10px}
.cost{min-width:18px;text-align:right;color:#26305a}
.pic{display:inline-block;width:24px;height:24px;background:url(wizard_book.png) no-repeat;background-size:auto 100%;flex:none}
.pic.big{width:64px;height:64px;image-rendering:pixelated;float:right;margin:0 0 8px 12px}
table{border-collapse:collapse;margin:4px 0 14px}
th{text-align:left;font-weight:normal;color:#7b2d26;padding:2px 16px 2px 0;vertical-align:top}
td{padding:2px 0}
.act{display:block;text-align:center;background:#26305a;color:#f3ead2;text-decoration:none;border-radius:4px;padding:8px;margin:6px 0}
a.act:hover{background:#3a4785}
.act.dull{background:#b9a985;color:#efe2c2}
.note{margin-top:12px;border-top:1px solid #b89f6c;padding-top:8px;color:#2f6b3a}
"}

/// The level as the book writes it: I, II or III.
/proc/roman_numeral(n)
	return n > 0 && n <= 3 ? list("I", "II", "III")[n] : "[n]"

#undef SPELLBOOK_WINDOW
