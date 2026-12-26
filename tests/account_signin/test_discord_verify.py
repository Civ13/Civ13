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
        self.assertIn('var/bot_key = discord_bot_key()', send)
        self.assertIn('"X-Webhook-Key" = bot_key', send)

    def test_every_address_goes_through_the_loopback_or_https_check(self):
        helper = proc(GAME, '/proc/discord_bot_endpoint(')
        self.assertIn('discord_link().endpoint_for(address, path)', helper)
        self.assertIn('endpoint = discord_bot_endpoint()', GAME)
        self.assertIn('return discord_bot_post(endpoint, body)', GAME)
        for name, route in (('agent_discord_link', 'discord_link'), ('agent_discord_entry', 'discord_entry')):
            source = (ROOT / f'code/modules/agent_control/{name}.dm').read_text(encoding='utf-8')
            self.assertIn(f'discord_bot_endpoint("{route}")', source)

    def test_non_front_door_bot_query_fallback_respects_webhook_can_fire(self):
        for name, field in (('/proc/discord_bot_address(', 'config.discord_bot_address'), ('/proc/discord_bot_key(', 'config.discord_bot_key')):
            body = proc(GAME, name)
            self.assertIn('!config.webhook_can_fire', body)
            self.assertIn('if (webhook_enabled())', body)
            self.assertIn(field, body)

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
