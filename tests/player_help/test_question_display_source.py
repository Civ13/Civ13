"""Offline contract checks; native fixture exercises the actual renderer separately."""
import json
import re
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/game/mob/player_help.dm'
CORE = ROOT / 'core/core/modules/help/player_help.dm'


def proc(text, name):
    """The body of one proc, up to the next column-zero top-level line."""
    return re.split(r'^(?=/|#(?!ifdef\b|ifndef\b|else\b|endif\b))', text.split(name, 1)[1], maxsplit=1, flags=re.M)[0]


class QuestionDisplaySourceTests(unittest.TestCase):
    def test_actual_poll_remembers_the_correlated_question_then_redraws(self):
        text = SOURCE.read_text(encoding='utf-8')
        core = CORE.read_text(encoding='utf-8')
        poll = proc(core, '/datum/player_help/proc/poll()')
        self.assertIn('var/question = entry["question"]', poll)
        # The conversation and body are checked before any answer is delivered.
        self.assertLess(poll.index('still_there(asker, entry)'), poll.index('answered(asker, question, answer'))
        still_there = proc(text, '/datum/player_help/civ13/still_there(')
        self.assertIn('C.player_help_generation == entry["generation"] && C.mob == entry["body"]', still_there)
        answered = proc(text, '/datum/player_help/civ13/answered(')
        self.assertLess(answered.index('remember(C, question, answer, answer_format == "plain-v1")'), answered.index('show_window(C)'))
        # Every outcome a connected player has reaches the window, never only the chat.
        self.assertEqual(poll.count('refused(asker, '), 5)
        refused = proc(text, '/datum/player_help/civ13/refused(')
        self.assertIn('refuse(C, notice, question)', refused)
        self.assertNotIn('C << ', answered + refused)

    def test_window_escapes_player_text_and_keeps_the_conversation_in_order(self):
        text = SOURCE.read_text(encoding='utf-8')
        renderer = text.split('/datum/player_help/civ13/proc/render_window(', 1)[1].split('// Bounded display subset', 1)[0]
        for escaped in ('html_encode(pair["question"])', 'html_encode(C.player_help_pending)', 'html_encode(C.player_help_notice)',
                        'html_encode(copytext(C.player_help_draft, 1, 2001))'):
            self.assertIn(escaped, renderer)
        # Model text reaches the page only through the bounded renderer.
        self.assertIn('answer_markup(pair["answer"], ', renderer)
        self.assertEqual(renderer.count('pair["answer"]'), 3)
        for field in ("name='action' value='ask'", "name='token' value='[token]'", "name='question' maxlength='500'"):
            self.assertIn(field, renderer)
        # Oldest exchange first, then the question box, then the reference links.
        self.assertLess(renderer.index("<div id='thread'>"), renderer.index("<form class='ask'"))
        self.assertLess(renderer.index("name='question'"), renderer.index('Crafting Atlas</a>'))
        self.assertIn('Do not enter personal information', renderer)
        markup = proc(CORE.read_text(encoding='utf-8'), '/datum/player_help/proc/answer_markup(')
        self.assertIn('"<pre>[html_encode(answer)]</pre>"', markup)
        self.assertIn('return markdown_to_html(answer)', markup)

    def test_window_questions_revalidate_and_a_chosen_exchange_is_the_only_context(self):
        text = SOURCE.read_text(encoding='utf-8')
        topic = text.split('/datum/player_help/civ13/proc/handle_action(', 1)[1].split('/datum/player_help/civ13/proc/valid_action', 1)[0]
        self.assertIn('"[turn]" != raw_turn', topic)
        # Every refusal is reported in the window; a stale window never fails silently.
        self.assertIn('That window was out of date', topic.split('if (href_list["action"] == "reset")', 1)[0])
        self.assertLess(topic.index('valid_action(C, href_list["token"])'), topic.index('submit(C, question, pair)'))
        self.assertIn('pair = C.player_help_turns[turn]', topic)
        self.assertNotIn('C << "', topic)
        # Only links to the game's own pages are opened for the player.
        self.assertIn('findtext(url, "https://civ13.github.io/") == 1', topic)
        verb = text.split('/client/verb/ask_player_help()', 1)[1].split('/datum/player_help/civ13\n', 1)[0]
        self.assertIn('player_help().open_window(src)', verb)
        self.assertNotIn('input(', verb)
        send = proc(text, '/datum/player_help/civ13/proc/send_question(')
        self.assertLess(send.index('!C.player_help_turns.Find(target_pair)'), send.index('return ask('))
        self.assertIn('target_pair ? list(target_pair) : C?.player_help_turns, target_pair ? TRUE : FALSE', send)

    def test_mood_projection_matches_visible_categories_without_raw_value(self):
        text = SOURCE.read_text(encoding='utf-8')
        needs = (SOURCE.parents[0] / 'living/carbon/human/human_needs.dm').read_text(encoding='utf-8')
        visible = needs.split('/mob/living/human/proc/print_mood()', 1)[1].split('/mob/living/human/proc/flash_sadness', 1)[0]
        category = text.split('/datum/player_help/civ13/proc/mood_category(value)', 1)[1].split('// Read public map metadata', 1)[0]
        # Both read the one shared scale, so they cannot disagree at a boundary.
        self.assertIn('capitalize(mood_tier_name(value))', category)
        self.assertIn('switch(mood_tier(mood))', visible)
        names = needs.split('/proc/mood_tier_name(value)', 1)[1].split('/proc/mood_stat_modifier', 1)[0]
        for name in ('Horrible', 'Bad', 'Neutral', 'Good', 'Excellent'):
            self.assertIn('if(MOOD_TIER_' + name.upper() + ')', visible)
            self.assertIn('Your mood is ' + name.lower(), visible)
            if name != 'Excellent':
                self.assertIn('if (tier == MOOD_TIER_' + name.upper() + ')\n\t\treturn "' + name.lower() + '"', names)
        self.assertIn('\treturn "excellent"', names)
        context = text.split('/datum/player_help/civ13/proc/game_context(', 1)[1].split('/datum/player_help/civ13/proc/submit', 1)[0]
        self.assertIn('condition["mood_category"] = mood_category(H.mood)', context)
        self.assertNotIn('condition["mood"]', context)

    def test_targeted_overflow_refuses_before_trimming_or_writing(self):
        text = CORE.read_text(encoding='utf-8')
        ask = proc(text, '/datum/player_help/proc/ask(')
        guard = 'if (keep_turns && request_size(request) > PLAYER_HELP_MAX_REQUEST)'
        self.assertIn(guard, ask)
        section = ask.split(guard, 1)[1].split('// Keep the newest complete exchanges', 1)[0]
        self.assertIn('clear_slot(slot)', section)
        self.assertIn("selected exchange and your character's details are too large", section)
        self.assertNotIn('.Cut', section)
        self.assertNotIn('send(', section)
        self.assertLess(ask.index(guard), ask.index('sent_turns.Cut(1, 2)'))
        self.assertLess(ask.index(guard), ask.index('send(slot, account, request'))

    def test_multibyte_budget_example_keeps_target_and_history_separate(self):
        name = '😀' * 20  # The game projects at most 80 UTF-8 bytes per item name.
        inventory = [{'name': name, 'quantity': 1, 'place': 'back'}] + [
            {'name': name, 'quantity': 1, 'place': name} for _ in range(23)]
        large = {'question': 'q' * 500, 'answer': '😀' * 750}
        small = {'question': 'short earlier', 'answer': '😀' * 100}
        history = [large, small]
        request = {'id': 'fixture-id', 'account': 'a' * 32, 'question': 'q' * 500,
                   'game_context': {'player': {'inventory': {'items': inventory, 'truncated': False}}},
                   'render_contract': {'version': 1, 'capabilities': ['markdown-basic-v1']},
                   'conversation': {'version': 1, 'turns': [large]}}
        size = lambda value: len(json.dumps(value, ensure_ascii=True, separators=(',', ':')))
        self.assertGreater(size(request), 16384)
        request['conversation']['turns'] = [small]
        self.assertGreater(size(request), 10000)
        self.assertLess(size(request), 16000)
        self.assertEqual(history, [large, small])


if __name__ == '__main__':
    unittest.main()
