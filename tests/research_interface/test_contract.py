"""Offline wiring and bounds for the research bench screen and book window.

Source checks only: the native fixture (run.py) executes the procs.
"""
from pathlib import Path
import re
import unittest
ROOT = Path(__file__).resolve().parents[2]
def read(path):
    return (ROOT / path).read_text(encoding="utf-8-sig")
def proc(text, path):
    m = re.search(r"^" + re.escape(path) + r"\([^\n]*\)\n(.*?)(?=^/|^#|\Z)", text, re.M | re.S)
    assert m, path
    return m[1]
class ResearchInterfaceContract(unittest.TestCase):
    def setUp(self):
        self.interface = read("code/modules/research_tree/book_interface.dm")
        self.research = read("code/modules/research_tree/book_research.dm")
        self.pages = read("code/modules/research_tree/book_pages.dm")
        self.bench = read("code/modules/research_tree/research_bench.dm")
    def test_included_after_the_files_whose_defines_it_uses(self):
        dme = read("civ13.dme")
        order = [dme.index('research_tree\\%s.dm"' % name) for name in ("book_pages", "book_research", "book_interface")]
        self.assertEqual(order, sorted(order))
    def test_one_click_copy_keeps_every_cost_and_recheck(self):
        job = proc(self.research, "/obj/structure/research_bench/proc/book_copy_job")
        before, after = job.split("do_reading(H, time, src)")
        for guard in ("source.loc != src", "dest.loc != src", "source.has_research_chapter(node_id)", "dest.has_research_chapter(node_id)",
                      "H.held_writing_pen()", "blank_writing_sheet(sheet)", "BOOK_WRITE_STAMINA(N.era_tier)", "dest.page_busy"):
            self.assertIn(guard, before)
        for guard in ("source.loc != src", "dest.loc != src", "writing_sheet_held(H, sheet)", "recipe_held(H, pen)", "copy_chapter_commit(H, source, dest, node_id, sheet)"):
            self.assertIn(guard, after)
        self.assertLess(job.index("dest.page_busy = TRUE"), job.index("do_reading(H, time, src)"))
        self.assertLess(job.index("do_reading(H, time, src)"), job.index("dest.page_busy = FALSE"))
        commit = proc(self.research, "/obj/structure/research_bench/proc/copy_chapter_commit")
        for cost in ('H.stats["stamina"][1] -= cost', "spend_writing_sheet(H, sheet)"):
            self.assertIn(cost, commit)
        # The menu and the buttons share the one timed job.
        self.assertIn("return book_copy_job(H, job[1], job[2], job[3])", proc(self.research, "/obj/structure/research_bench/proc/book_copy_chapter"))
        self.assertIn("return book_copy_job(H, pair[1], pair[2], node_id)", proc(self.interface, "/obj/structure/research_bench/proc/book_copy_node"))
    def test_copy_all_stops_when_a_copy_fails_or_the_scribe_leaves(self):
        loop = proc(self.interface, "/obj/structure/research_bench/proc/book_copy_all")
        self.assertIn("source_index != 1 && source_index != 2", loop)
        for stop in ("source.loc != src || dest.loc != src || !in_range(src, H) || H.incapacitated()", "if (!book_copy_job(H, source, dest, node_id))\n\t\t\tbreak"):
            self.assertIn(stop, loop)
    def test_writing_a_chosen_chapter_still_needs_knowledge_pen_sheet_and_stamina(self):
        write = proc(self.pages, "/obj/item/weapon/book/proc/write_research_chapter")
        self.assertIn("!H.knows_recipe_node(node_id) || has_research_chapter(node_id) || page_busy", write)
        after = write.split("do_reading(H, time, anchor ? anchor : src)")[1]
        for guard in ("has_research_chapter(node_id)", "!H.knows_recipe_node(node_id)", "!recipe_held(H, P)", "!writing_sheet_held(H, sheet)", "!blank_writing_sheet(sheet)",
                      "loc != start_loc", "!H.Adjacent(anchor)", "commit_written_chapter(H, node_id, sheet)"):
            self.assertIn(guard, after)
        bench_write = proc(self.interface, "/obj/structure/research_bench/proc/book_write_node")
        self.assertIn("!H.knows_recipe_node(node_id)", bench_write)
        self.assertIn("dest.write_research_chapter(H, pen, node_id, src)", bench_write)
    def test_write_all_runs_the_one_chapter_job_until_it_must_stop(self):
        run = proc(self.pages, "/obj/item/weapon/book/proc/write_all_research_chapters")
        # Every chapter goes through the same timed, costed job as a single Write.
        self.assertIn("if (!write_research_chapter(H, P, node_id, anchor))\n\t\t\tbreak\n\t\twritten++", run)
        self.assertNotIn("add_research_chapter(", run)
        self.assertNotIn("commit_written_chapter(", run)
        self.assertNotIn("do_reading(", run)
        # It stops for the reasons a run can stop, and never silently loops on.
        for stop in ("loc != book_rest", "!H.Adjacent(rest)", "!recipe_held(H, P)", "!blank_writing_sheet(H.ready_blank_sheet())"):
            self.assertIn(stop, run)
        self.assertIn('stopped = "you ran out of blank sheets"', run)
        # A run under way cannot be started again from the window, and the
        # latch is a runtime var that a save cannot carry.
        self.assertIn("if (writing_all)\n\t\tto_chat(H, SPAN_WARNING(\"You are already writing into [src].\"))", run)
        self.assertLess(run.index("writing_all = TRUE"), run.index("for (var/index in 1 to todo.len)"))
        self.assertGreater(run.index("writing_all = FALSE"), run.index("refresh_research_window()"))
        self.assertIn("var/tmp/writing_all = FALSE", self.pages)
        self.assertIn('key == "page_busy" || key == "writing_all"', self.pages)
        # A stopped run says so even when no chapter was written.
        self.assertIn('else if (stopped)\n\t\tto_chat(H, SPAN_WARNING("You stop writing into [src], because [stopped]."))', run)
        # The window redraws between chapters, so finished ones leave the list.
        self.assertIn("refresh_research_window()", run)
        self.assertIn("GLOB.nanomanager.update_uis(src)", proc(self.pages, "/obj/item/weapon/book/proc/refresh_research_window"))
        # The book's own resting place is captured, not the turf the bench stands on.
        self.assertIn("var/atom/book_rest = loc", run)
        self.assertNotIn("loc != rest.loc", run)
        # The offering and the run list the same chapters in the same order.
        offer = proc(self.pages, "/obj/item/weapon/book/proc/chapters_to_write")
        self.assertIn("H.known_research_ids()", offer)
        self.assertIn("!N || has_research_chapter(node_id)", offer)
        # Two subjects can share a name, and neither may stand in for the other.
        self.assertNotIn("known[N.name] = node_id", offer)
        self.assertIn("by_name[N.name] += node_id", offer)
        self.assertIn("found += by_name[name]", offer)
        known = proc(read("code/modules/research_tree/character_knowledge.dm"), "/mob/living/human/proc/known_research_ids")
        self.assertIn("recipe_knowledge_exempt()", known)
        self.assertIn("N.mode != RESEARCH_MODE_BOOK", known)
        snapshot = proc(self.interface, "/obj/item/weapon/book/proc/research_book_ui_data")
        self.assertIn("for (var/node_id in chapters_to_write(H))", snapshot)
        self.assertNotIn("by_id[get_research_node(node_id).name]", snapshot)
        self.assertIn('write_all = list("count" = 0, "minutes" = 0, "stamina" = 0)', snapshot)
        self.assertIn('write_all["stamina"] += row_stamina', snapshot)
        self.assertIn('data["busy"] = (page_busy || writing_all) ? 1 : 0', snapshot)
    def test_write_all_is_reachable_from_the_window_and_checked(self):
        topic = proc(self.interface, "/obj/item/weapon/book/Topic")
        self.assertIn('href_list["write_all"]', topic)
        # It checks the hands like Write, and targets the book so moving it ends
        # the chapter under way instead of watching the floor it stood on.
        handler = topic.split('else if (href_list["write_all"])')[1].split('href_list["rip"]')[0]
        self.assertIn("H.held_writing_pen()", handler)
        self.assertIn("research_book_write_hands_problem(H)", handler)
        self.assertIn("write_all_research_chapters(H, pen, src)", handler)
        self.assertNotIn("get_turf(src)", handler)
        self.assertIn('"write_all"', proc(self.interface, "/obj/item/weapon/book/ui_actions"))
    def test_blank_sheet_helper_only_hands_over_blank_sheets_the_writer_carries(self):
        ready = proc(self.interface, "/mob/living/human/proc/ready_blank_sheet")
        self.assertEqual(ready.count("blank_writing_sheet(P)"), 1)
        self.assertLess(ready.index("held_blank_sheet()"), ready.index("if (l_hand && r_hand)"))
        held = proc(self.interface, "/mob/living/human/proc/held_blank_sheet")
        self.assertIn("in list(l_hand, r_hand)", held)
        self.assertIn("blank_writing_sheet(P)", held)
        self.assertNotIn("get_contents()", held)
        self.assertIn("if (l_hand && r_hand)\n\t\treturn held_bundle_sheet()", ready)
        self.assertIn("in get_contents()", ready)
        self.assertIn("recipe_held(src, P)", ready)
    def test_a_held_paper_bundle_supplies_writing_sheets(self):
        held = proc(self.interface, "/mob/living/human/proc/held_bundle_sheet")
        self.assertIn("for (var/obj/item/weapon/paper_bundle/B in list(l_hand, r_hand))", held)
        self.assertIn("bundle_blank_sheets(B)", held)
        check = proc(self.interface, "/proc/writing_sheet_held")
        self.assertIn("(sheet in B.pages) && recipe_held(H, B)", check)
        spend = proc(self.interface, "/proc/spend_writing_sheet")
        self.assertLess(spend.index("bundle_release_sheet(B, sheet)"), spend.index("qdel(sheet)"))
        self.assertIn("spend_writing_sheet(H, sheet)", proc(self.pages, "/obj/item/weapon/book/proc/commit_written_chapter"))
    def test_queue_is_bounded_and_never_interrupts_unfinished_work(self):
        self.assertIn("#define BOOK_QUEUE_MAX 12", self.interface)
        advance = proc(self.interface, "/obj/structure/research_bench/proc/book_advance_queue")
        self.assertLess(advance.index("!B.has_research_chapter(assigned_node)"), advance.index("assigned_node = started"))
        self.assertIn("book_can_assign_node(node_id)", advance)
        queue = proc(self.interface, "/obj/structure/research_bench/proc/book_queue_node")
        for guard in ("N.mode == RESEARCH_MODE_BOOK", "B.has_research_chapter(node_id)", "node_id == assigned_node", "node_id in q", "q.len >= BOOK_QUEUE_MAX"):
            self.assertIn(guard, queue)
        tick = proc(self.research, "/obj/structure/research_bench/proc/book_analysis_tick")
        self.assertLess(tick.index("book_advance_queue()"), tick.index("if (!B || !assigned_node)"))
    def test_faction_assignment_does_not_reset_active_sample_history(self):
        eligible = proc(self.bench, "/obj/structure/research_bench/proc/can_assign_node")
        self.assertLess(eligible.index("return book_can_assign_node(node_id)"), eligible.index("node_id == assigned_node"))
        self.assertLess(eligible.index("node_id == assigned_node"), eligible.index("map.node_status"))
        assign = proc(self.bench, "/obj/structure/research_bench/proc/try_assign_node")
        self.assertLess(assign.index("if (!can_assign_node(node_id))"), assign.index("studied_samples = null"))
        self.assertRegex(self.bench, r'"assignable"\s*=.*can_assign_node')

    def test_faction_tick_pushes_queue_only_changes_and_skips_idle_ui(self):
        tick = proc(self.bench, "/obj/structure/research_bench/proc/analysis_tick")
        for capture in ("queue_before = research_queue", "subject_before = assigned_node"):
            self.assertLess(tick.index(capture), tick.index("try_advance_queue()"))
        self.assertIn("if (faction_analysis_tick() || research_queue != queue_before || assigned_node != subject_before)\n\t\tGLOB.nanomanager.update_uis(src)", tick)
        self.assertEqual(tick.count("GLOB.nanomanager.update_uis(src)"), 1)
        study = proc(self.bench, "/obj/structure/research_bench/proc/faction_analysis_tick")
        self.assertLess(study.index("map.is_node_done"), study.index("map.add_research_ticks"))
        self.assertLess(study.index("map.add_research_ticks"), study.index("return TRUE"))
        self.assertNotIn("update_uis", study)

    def test_screen_data_is_read_only(self):
        for name in ("/obj/structure/research_bench/proc/book_node_ui", "/obj/structure/research_bench/proc/book_assigned_ui",
                     "/obj/structure/research_bench/proc/book_row_ui", "/proc/book_viewer_ui", "/obj/item/weapon/book/proc/research_book_ui_data"):
            body = proc(self.interface, name)
            for writer in ("learn_recipe_node", "add_research_", "gain_scholarship", "use_research_supply", "set_queue", "assigned_node =", "qdel(", "research_chapters ="):
                self.assertNotIn(writer, body, name)
        self.assertIn("bench_ui_data(user)", proc(self.bench, "/obj/structure/research_bench/ui_interact"))
    def test_book_window_is_limited_to_a_book_in_reach(self):
        state = proc(self.interface, "/datum/topic_state/research_book/can_use_topic")
        for guard in ("!map.book_research_enabled()", "!B.can_hold_research()", "user.shared_nano_interaction()", "B.loc == user || (isturf(B.loc) && user.Adjacent(B))"):
            self.assertIn(guard, state)
        topic = proc(self.interface, "/obj/item/weapon/book/Topic")
        self.assertLess(topic.index("research_book_state.can_use_topic(src, H) != STATUS_INTERACTIVE"), topic.index("if (href_list[\"read\"])"))
        self.assertIn("has_research_chapter(href_list[\"rip\"])", topic)
        opened = proc(self.interface, "/obj/item/weapon/book/ui_interact")
        self.assertIn('ui_key != "research_book"', opened)
        self.assertIn("data, ui, force_open, research_book_state, keep_interaction = TRUE)", opened)
        # Characters without a client keep the menu the agent prompts can answer.
        use = proc(self.research, "/obj/item/weapon/book/attack_self")
        self.assertLess(use.index("if (H.client && (chapters.len || recollected.len || length(research_progress_map())))"), use.index("player_input("))
    def test_reading_and_writing_need_light(self):
        progress = read("code/modules/research_tree/study_progress.dm")
        light = proc(progress, "/mob/living/human/proc/reading_light_problem")
        self.assertIn("T.storey_lumcount(src) < SCHOLAR_MIN_LIGHT", light)
        wait = proc(progress, "/proc/do_reading")
        # Refuses to start in the dark, and rechecks the light between short waits.
        self.assertLess(wait.index("H.too_dark_to_read()"), wait.index("do_after(H, wait, target, TRUE, FALSE)"))
        self.assertIn("H.reading_light_problem()", wait.split("do_after(H, wait, target, TRUE, FALSE)")[1])
        timed = proc(progress, "/mob/living/human/proc/timed_study")
        self.assertIn("do_reading(src, real, anchor, permission)", timed)
        self.assertLess(timed.index("permission.Invoke(TRUE)"), timed.index("note_study_progress"))
        # Farsighted reading is slower: interrupted study is credited at that pace and the estimate says so.
        self.assertIn("left / (real * farsight_reading_mult())", proc(progress, "/mob/living/human/proc/timed_study"))
        self.assertIn("study_minutes_estimate(left)", proc(progress, "/mob/living/human/proc/begin_study_message"))
        self.assertIn("round(left * farsight_reading_mult() / 600, 0.5)", proc(progress, "/mob/living/human/proc/study_minutes_estimate"))
        # Every read, copy and written page waits through it.
        for path, token in (("code/modules/research_tree/book_research.dm", "do_reading(H, time, src)"),
                            ("code/modules/research_tree/book_pages.dm", "do_reading(H, time, anchor ? anchor : src)"),
                            ("code/modules/research_tree/book_distribution.dm", "do_reading(src, RECIPE_COPY_TIME, paper)"),
                            ("code/modules/research_tree/book_distribution.dm", "do_reading(H, 600, src)"),
                            ("code/modules/research_tree/research_bench.dm", "do_reading(H, wtime, src)"),
                            ("code/modules/paperwork/study.dm", "do_reading(H, delay, P)"),
                            ("code/modules/1713/language_book.dm", "do_reading(user, 800, src)"),
                            ("code/modules/1713/language_book.dm", "do_reading(user, 1200, src)")):
            self.assertIn(token, read(path), path)
        # Study and the timed waits say it is too dark before announcing a start.
        study = proc(self.research, "/proc/study_research_source")
        self.assertLess(study.index("H.too_dark_to_read()"), study.index("H.begin_study_message("))
    def test_book_write_checks_live_hands_without_moving_paper_in_snapshot(self):
        hands = proc(self.interface, "/obj/item/weapon/book/proc/research_book_write_hands_problem")
        self.assertIn("if (!H.l_hand || !H.r_hand)\n\t\treturn null", hands)
        self.assertIn("if (loc == H)", hands)
        self.assertIn("if (!H.held_blank_sheet() && !H.held_bundle_sheet())", hands)
        self.assertNotIn("ready_blank_sheet()", hands)
        snapshot = proc(self.interface, "/obj/item/weapon/book/proc/research_book_ui_data")
        self.assertIn('viewer["write_hands_problem"] = research_book_write_hands_problem(H)', snapshot)
        self.assertNotIn("ready_blank_sheet()", snapshot)
        topic = proc(self.interface, "/obj/item/weapon/book/Topic")
        self.assertRegex(topic, r"var/hands_problem = research_book_write_hands_problem\(H\)[\s\S]+else if \(hands_problem\)\n\s+to_chat[^\n]+\n\s+else\n\s+write_research_chapter")

    def test_book_preview_only_estimates_readable_chapters_with_real_tutor(self):
        snapshot = proc(self.interface, "/obj/item/weapon/book/proc/research_book_ui_data")
        self.assertEqual(snapshot.count("chapter_language_map()"), 1)
        self.assertIn("cipher_blocks(H)", snapshot)
        self.assertIn("language_reading_problem(H, written_in, LANGUAGE_BROKEN)", snapshot)
        self.assertIn('if (state == "study" && read_problem)\n\t\t\t\tstate = "blocked"', snapshot)
        self.assertIn('if (state == "study")\n\t\t\tvar/mob/living/human/tutor = H.find_tutor(node_id)', snapshot)
        self.assertIn("research_chapter_study_time(H, N, written_in, tutor)", snapshot)
        self.assertIn('row["study_minutes"] = H.study_minutes_estimate(H.study_time_left(node_id, time))', snapshot)
        self.assertNotIn("SCHOLAR_TUTOR_RATE", snapshot)
        self.assertNotIn("timed_study(", snapshot)

class FieldResearchKit(unittest.TestCase):
    def setUp(self):
        self.source = read("code/modules/research_tree/field_research_kit.dm")

    def test_case_holds_books_and_plain_fields_so_it_can_travel(self):
        pack = proc(self.source, "/obj/item/weapon/storage/backpack/field_research_kit/proc/pack_from")
        unpack = proc(self.source, "/obj/item/weapon/storage/backpack/field_research_kit/proc/unpack_into")
        for field in ("assigned_node", "research_queue", "research_supplies", "tier", "era_floor", "faction", "rushed"):
            self.assertIn("%s = B.%s" % (field, field), pack)
            self.assertIn("B.%s = " % field, unpack)
        self.assertIn("I.forceMove(src)", pack)
        self.assertNotIn("B.forceMove(", self.source)

    def test_it_holds_only_what_a_bench_takes(self):
        fits = proc(self.source, "/obj/item/weapon/storage/backpack/field_research_kit/can_be_inserted")
        self.assertIn("research_bench_takes(W, assigned_node)", fits)
        self.assertIn("w_class = ITEM_SIZE_HUGE", self.source)

    def test_folding_moves_everything_out_before_deleting_the_bench(self):
        fold = proc(self.source, "/obj/structure/research_bench/proc/fold_up")
        self.assertLess(fold.index("F.pack_from(src)"), fold.index("qdel(src)"))
        self.assertEqual(fold.count("fold_problem(H)"), 2)
        setup = proc(self.source, "/obj/item/weapon/storage/backpack/field_research_kit/proc/set_up_bench")
        self.assertLess(setup.index("unpack_into(B)"), setup.index("qdel(src)"))

    def test_inspection_rechecks_after_the_wait(self):
        inspect = proc(self.source, "/obj/item/weapon/storage/backpack/field_research_kit/proc/inspect_with")
        after = inspect[inspect.index("research_inspection_wait("):]
        for check in ("QDELETED(src)", "H.item_is_in_hands(src)", "within_reach(H, target)", "packed_book() != B", "inspection_node() != node_id"):
            self.assertIn(check, after)


if __name__ == "__main__":
    unittest.main()
