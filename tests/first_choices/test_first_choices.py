#!/usr/bin/env python3
"""Offline source contracts for the first-join choices and bottom hover text."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]


def read(path):
    return (ROOT / path).read_text(encoding='utf-8', errors='replace').replace('\r\n', '\n')


CHOICES = read('code/modules/client/first_choices.dm')
HOVER = read('code/_onclick/hud/hover_name_bottom.dm')
LAYOUT = read('code/_onclick/hud/hud_layout.dm')
SAVING = read('code/modules/client/preferencesSQLite/preferences_saving&loading&del.dm')


class FirstChoices(unittest.TestCase):
    def test_the_file_is_compiled_into_the_game(self):
        self.assertEqual(read('civ13.dme').count('client\\first_choices.dm"'), 1)

    def test_the_choices_come_before_the_tutorial(self):
        tutorial = read('code/modules/client/player_tutorial.dm')
        login = tutorial[tutorial.index('/mob/living/human/Login()'):tutorial.index('/client/proc/tutorial_login')]
        self.assertIn('client.first_choices_login(src)', login)
        self.assertNotIn('client.tutorial_login(src)', login)
        body = CHOICES[CHOICES.index('/client/proc/first_choices_login'):CHOICES.index('/client/proc/ask_first_choices')]
        self.assertLess(body.index('ask_first_choices(H, owner)'), body.index('tutorial_login(mob)'))
        self.assertIn('set waitfor = FALSE', body)

    def test_asked_once_per_account_and_never_in_practice(self):
        self.assertIn('"first_choices_done"', SAVING)
        self.assertIn('"hover_text_bottom"', SAVING)
        self.assertIn('!prefs.first_choices_done', CHOICES)
        self.assertIn('/mob/living/human/practice', CHOICES)
        self.assertIn('owner.first_choices_done = TRUE', CHOICES)

    def test_every_question_uses_the_shared_cancellable_picker(self):
        picker = CHOICES[CHOICES.index('/proc/pick_preference_choice('):CHOICES.index('// Asks the three questions')]
        self.assertIn('var/marked = first_choice_current(choices, current)', picker)
        self.assertIn('return pick_option(user, message, title, rows, marked)', picker)
        ask = CHOICES[CHOICES.index('/client/proc/ask_first_choices'):]
        self.assertEqual(ask.count('pick_preference_choice('), 3)
        for option in ('movement', 'hover', 'hud'):
            self.assertIn(f'if ((pick in first_choice_{option})', ask)
        self.assertNotIn('player_input(', ask)

    def test_each_answer_rechecks_session_and_current_setting(self):
        ask = CHOICES[CHOICES.index('/client/proc/ask_first_choices'):]
        for prompt, setter, setting in (
            ('"Movement"', 'set_tap_step(', 'movement == (owner.tap_step ? TRUE : FALSE)'),
            ('"Hover text"', 'set_hover_text_mode(', 'hover == hover_text_mode()'),
            ('"HUD style"', 'set_ui_style(', 'style == owner.UI_style'),
        ):
            after = ask[ask.index(prompt):ask.index(setter)]
            self.assertIn('mob != H || H?.client != src || prefs != owner', after)
            self.assertIn(setting, after)
        login = CHOICES[CHOICES.index('/client/proc/first_choices_login'):CHOICES.index('/client/proc/ask_first_choices')]
        self.assertIn('if (completed && prefs == owner && mob == H && H?.client == src)', login)

    def test_bottom_hover_text_is_a_saved_option(self):
        self.assertEqual(read('civ13.dme').count('hud\\hover_name_bottom.dm"'), 1)
        follow = HOVER[HOVER.index('/obj/screen/hover_name/follow_pointer()'):]
        self.assertIn('!C.prefs.hover_text_bottom', follow)
        self.assertIn('return ..()', follow)
        self.assertIn('hover_name_bottom_loc(size[1] * 32, hover_text_width, pad[1], pad[2])', follow)
        self.assertIn('set name = "Hover Text Position"', LAYOUT)
        setup = read('code/modules/client/preferencesSQLite/character_setup_ui.dm')
        self.assertIn('settings["hover_text"] = hover_text_enabled ? (hover_text_bottom ? 2 : 1) : 0', setup)
        self.assertIn("[2, 'Bottom of screen']", read('tgui/src/interfaces/CharacterSetup.tsx'))


if __name__ == '__main__':
    unittest.main()
