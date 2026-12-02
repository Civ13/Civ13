// Isolated native smoke test for holy sites (clergy rebuild PR 9).
// Run: python3 tests/ecology_spawning/run_linux.py . tests/divine_approval/holy_sites_probe.dm 300
/world
	hub = ""
	hub_password = ""
	maxx = 12
	maxy = 12
	maxz = 1
	turf = /turf/floor/dirt
	area = /area
	visibility = 0
/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE
/obj/map_metadata/holy_sites_probe/New()
	return
var/holy_sites_failures = 0
var/holy_sites_runtime_error = FALSE
/proc/holy_sites_check(condition, label)
	if (!condition)
		holy_sites_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"
/world/Error(exception/e)
	holy_sites_runtime_error = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"
/world/New()
	OpenPort("none")
	sleep(1)
	try
		config = new
		config.webhook_can_fire = FALSE
		makeDatumRefLists()
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		GLOB.stat_set_event = new
		GLOB.name_set_event = new
		movementMachine = new
		map = new /obj/map_metadata/holy_sites_probe
		Master.start_timer_loop()
		holy_sites_checks()
	catch(var/exception/e)
		holy_sites_check(FALSE, "exception [e] [e.file]:[e.line] [e.desc]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = holy_sites_failures, "runtime_error" = holy_sites_runtime_error, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)

/proc/holy_sites_human(ckey, name, x, y = 5)
	var/mob/living/human/H = new(locate(x, y, 1))
	H.ckey = ckey
	H.real_name = name
	return H

/proc/holy_sites_checks()
	map.persistence = FALSE
	map.tribes = TRUE // religions are allowed
	var/god = divine_book_key("Sun Below")
	var/list/catalogue = faith_god_catalogue()
	holy_sites_check(catalogue["site_types"] && length(faith_site_kinds()) == 12, "the god's catalogue offers the kinds of holy site")
	holy_sites_check(god_rule_weight("site_types", list("groves")) == 1, "naming the kinds of site weighs towards strictness")

	var/mob/living/human/H = holy_sites_human("siteshead", "Ida Vale", 2)
	H.complete_religion_founding("Site Faith", null, "Shamans", "Sun", "#000000", "#FFFFFF")
	H.divine_patron = "Sun Below"
	var/obj/structure/altar/stone/A = new(locate(10, 10, 1))
	A.religion = "Site Faith"
	holy_sites_check(A.faith_site_kind() == "altars" && A.faith_site_temple_ok() && A.faith_site_took_part(H), "a plain altar is an ordinary site")
	faith_god_rules_cache = list()
	faith_god_rules_cache[god] = faith_god_clean(list("rules" = list("site_types" = list("groves")), "published" = 1))
	holy_sites_check(faith_god_take_up(god, "Site Faith"), "the god takes up the faith")

	// The menhir and the torii in front of it.
	var/obj/structure/altar/holy_site/menhir/S = new(locate(5, 6, 1))
	S.religion = "Site Faith"
	holy_sites_check(S.faith_site_kind() == "standing stones" && S.arcane_altar_live() == god, "a menhir of the faith is dedicated to its god")
	var/before = S.arcane_altar_percent()
	var/obj/structure/religious/torii/G = new(locate(5, 4, 1))
	G.religion = "Site Faith"
	G.dir = NORTH
	holy_sites_check(G.torii_leads_to(get_turf(S)) && G.torii_leads_to(locate(6, 5, 1)) && !G.torii_leads_to(locate(5, 3, 1)) && !G.torii_leads_to(locate(5, 8, 1)), "the torii leads to the two columns just behind it")
	holy_sites_check(S.faith_site_gated() && S.arcane_altar_percent() == before + 25, "a torii of the faith raises the site a step ([before] to [S.arcane_altar_percent()])")
	G.religion = "Other Faith"
	holy_sites_check(!S.faith_site_gated(), "another faith's torii does nothing")
	H.faith_site_rule_note(S)
	var/list/D = H.faith_day()
	holy_sites_check(islist(D["broke"]) && ("site_types" in D["broke"]), "worship at a kind of site the god has not named breaks the rule")

	// The fire altar counts only while lit.
	var/obj/structure/altar/holy_site/fire_altar/FA = new(locate(9, 2, 1))
	FA.religion = "Site Faith"
	holy_sites_check(!FA.faith_site_ready(H) && !FA.is_open_flame(), "an unlit fire altar holds no worship")
	var/obj/item/stack/material/wood/W = new(locate(9, 3, 1), 2)
	FA.attackby(W, H)
	holy_sites_check(FA.fire_fuel == 9000 && W.amount == 1 && !FA.fire_lit(), "wood is laid in, unlit ([FA.fire_fuel])")
	FA.fire_until = world.realtime + 36000
	FA.fire_changed()
	holy_sites_check(FA.fire_lit() && FA.faith_site_ready(H) && FA.is_open_flame() && FA.icon_state == "fire_altar_lit", "a burning fire altar holds worship")
	FA.attackby(W, H)
	holy_sites_check(FA.fire_until > world.realtime + 36000 + 8000, "wood laid on a burning fire keeps it burning longer")

	// The household shrine: four attendees, never a temple.
	var/obj/structure/altar/holy_site/shrine/lamp/SH = new(locate(11, 2, 1))
	var/list/six = list(1, 2, 3, 4, 5, 6)
	holy_sites_check(SH.faith_site_cap(six).len == 4 && SH.faith_site_cap(list(1, 2)).len == 2 && !SH.faith_site_temple_ok() && SH.faith_site_kind() == "household shrines", "a household shrine counts four and holds no temple")

	// The stupa is walked round.
	var/obj/structure/altar/holy_site/stupa/ST = new(locate(8, 8, 1))
	var/mob/living/human/N = holy_sites_human("sitesnorth", "Ann Moor", 9, 10)
	holy_sites_check(ST.stupa_side(N) == "N", "sides of the stupa: north")
	N.loc = locate(10, 8, 1)
	holy_sites_check(ST.stupa_side(N) == "E", "east")
	N.loc = locate(8, 7, 1)
	holy_sites_check(ST.stupa_side(N) == "S", "south")
	N.loc = locate(7, 9, 1)
	holy_sites_check(ST.stupa_side(N) == "W", "west")
	ST.stupa_circled = list(N)
	holy_sites_check(ST.faith_site_took_part(N) && !ST.faith_site_took_part(H), "only those who walked round take part")

	// The prayer wheel: once a day each.
	var/obj/structure/altar/holy_site/prayer_wheel/PW = new(locate(3, 10, 1))
	PW.religion = "Site Faith"
	holy_sites_check(!PW.faith_site_ready(H), "no session is held at a prayer wheel")
	holy_sites_check(H.faith_wheel_prayer(PW) && !H.faith_wheel_prayer(PW) && PW.wheel_turned[H.ckey], "a prayer at the wheel counts once a day")

	// Dedicated sites.
	var/obj/structure/wild/tree/T = new(locate(2, 2, 1))
	H.loc = locate(2, 3, 1)
	H.faith_set_rank("head")
	var/list/found = H.faith_site_candidates()
	var/has_tree = FALSE
	for (var/label in found)
		var/list/row = found[label]
		if (row[3] == T && row[2] == "groves")
			has_tree = TRUE
	holy_sites_check(has_tree, "a tree beside clergy can be dedicated")
	holy_sites_check(H.faith_site_dedicate_ok(get_turf(T)), "the first site may be dedicated")
	var/obj/structure/altar/holy_site/marker/ribbons/R = new(get_turf(T))
	R.religion = "Site Faith"
	R.marker_kind = "groves"
	R.marker_by = H.ckey
	holy_sites_check(R.faith_site_anchored() && R.faith_site_kind() == "groves" && (R in faith_site_markers), "ribbons on a tree make a grove")
	H.faith_day()["broke"] = list()
	holy_sites_check(!H.faith_site_rule_note(R), "worship at a named kind keeps the rule")
	holy_sites_check(!H.faith_site_dedicate_ok(locate(4, 2, 1)), "no second site of the faith within 3 tiles")
	var/obj/structure/altar/holy_site/marker/M2 = new(locate(2, 8, 1))
	M2.marker_by = H.ckey
	var/obj/structure/altar/holy_site/marker/M3 = new(locate(11, 11, 1))
	M3.marker_by = H.ckey
	holy_sites_check(faith_sites_of(H.ckey) == 3 && !H.faith_site_dedicate_ok(locate(11, 6, 1)), "each person keeps at most three sites")
	qdel(T)
	holy_sites_check(!R.arcane_altar_live() && QDELETED(R) && !(R in faith_site_markers), "cutting the tree undedicates the grove")
	holy_sites_check(faith_site_anchor_kind(new /obj/structure/religious/cairn(locate(1, 1, 1))) == "standing stones" && faith_site_anchor_kind(new /obj/structure/religious/totem_pole(locate(1, 1, 1))) == "totems and idols" && faith_site_anchor_kind(new /obj/structure/religious/woodcross1(locate(1, 1, 1))) == "wayside crosses", "stones, totems and crosses can be dedicated")
	holy_sites_check(faith_site_marker_type("caves") == /obj/structure/altar/holy_site/marker/handprints && faith_site_marker_type("statues") == /obj/structure/altar/holy_site/marker, "caves take hand prints, the rest an offering niche")
	var/turf/water = new /turf/floor/beach/water(locate(12, 12, 1))
	holy_sites_check(faith_site_turf_kind(water) == "springs and wells", "fresh water is a spring")
	holy_sites_check(!faith_site_turf_kind(locate(12, 1, 1)), "dry ground is no site by itself")
