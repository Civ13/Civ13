"""Source contracts for Verify Discord (code/modules/client/discord_verify.dm). The code and address
checks and the bot's answer are the shared core's (discord_link.dm), run by civ13-core's smoke test;
the bot side is tested in Civilizationbot."""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = (ROOT / 'code/modules/client/discord_verify.dm').read_text(encoding='utf-8-sig')
CORE = (ROOT / 'core/core/modules/discord/discord_link.dm').read_text(encoding='utf-8-sig')


def proc(text, name):
    start = text.index('\n' + name) + 1
    end = text.find('\n/', start)
    return text[start:] if end < 0 else text[start:end]


class DiscordVerify(unittest.TestCase):
    def test_civ13_link_is_chosen_and_compiled(self):
        self.assertIn('#include "core\\core\\modules\\discord\\discord_link.dm"', (ROOT / 'civ13.dme').read_text(encoding='utf-8'))
        self.assertIn('discord_link_type = /datum/discord_link/civ13', (ROOT / 'code/datums/core_hooks_civ13.dm').read_text(encoding='utf-8'))

    def test_key_and_code_travel_in_header_and_body_not_url(self):
        send = proc(GAME, '/proc/discord_bot_post(')
        self.assertNotIn('?key=', send)
        self.assertNotIn('world.Export', send)
        self.assertIn('RUSTG_HTTP_METHOD_POST', send)
        self.assertIn('"X-Webhook-Key" = config.webhook_key', send)

    def test_every_address_goes_through_the_loopback_or_https_check(self):
        self.assertIn('endpoint = webhook_enabled() ? endpoint_for(config.webhook_address) : null', GAME)
        self.assertIn('return discord_bot_post(endpoint, body)', GAME)
        for name in ('agent_discord_link', 'agent_discord_entry'):
            source = (ROOT / f'code/modules/agent_control/{name}.dm').read_text(encoding='utf-8')
            self.assertIn('discord_link().endpoint_for(config.webhook_address, "', source)

    def test_no_type_shadows_the_link_service(self):
        # Inside a type that has its own discord_link(), a bare discord_link() calls that one.
        for path in (ROOT / 'code').rglob('*.dm'):
            self.assertNotIn('/proc/discord_link(', path.read_text(encoding='utf-8', errors='replace'), path)

    def test_verb_refuses_before_asking_and_escapes_the_answer(self):
        verb = proc(GAME, '/client/verb/verify_discord(')
        ask = verb.index('input(src')
        for check in ('IsGuestKey(key)', 'discord_link().linked_id(ckey)', '!discord_link().enabled()'):
            self.assertLess(verb.index(check), ask)
        self.assertLess(ask, verb.index('discord_link().verify(ckey, code)'))
        self.assertIn('html_encode(answer["message"])', verb)
        self.assertIn('linked_id(account)', proc(CORE, '/datum/discord_link/proc/verify('))


if __name__ == '__main__':
    unittest.main()
