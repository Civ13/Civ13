"""Offline source contracts for launcher voice chat, game side. Gameplay is
covered by the native probe:
python3 tests/ecology_spawning/run_linux.py . tests/voice_chat/probe.dm 300
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/voice/voice_chat.dm'
CORE = ROOT / 'core/core/modules/discord/discord_voice.dm'


class VoiceChatSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')
        self.core = CORE.read_text(encoding='utf-8')
        self.world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        self.client = (ROOT / 'code/modules/client/client_procs.dm').read_text(encoding='utf-8')

    def test_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8').splitlines()
        self.assertIn('#include "core\\core\\modules\\discord\\discord_voice.dm"', dme)
        self.assertIn('#include "code\\modules\\voice\\voice_chat.dm"', dme)
        self.assertIn('#include "code\\modules\\voice\\voice_panel.dm"', dme)
        hooks = (ROOT / 'code/datums/core_hooks_civ13.dm').read_text(encoding='utf-8')
        self.assertIn('discord_voice_type = /datum/discord_voice/civ13', hooks)

    def test_voice_topic_bypasses_the_flood_guard(self):
        topic = self.world[self.world.index('/world/Topic('):]
        self.assertLess(topic.index('discord_voice().handle_topic('), topic.index('world_topic_router().route('))

    def test_join_link_key_is_read_before_the_topic_is_dropped(self):
        new = self.client[self.client.index('/client/New(TopicData)'):]
        self.assertLess(new.index('discord_voice().key_from_topic(TopicData)'), new.index('TopicData = null'))
        self.assertIn('discord_voice().attach(src, voice_topic_key, voice_age)', new)
        self.assertIn('discord_voice().detach(src)', self.client[self.client.index('/client/Del()'):])

    def test_join_link_age_is_read_before_the_topic_is_dropped(self):
        new = self.client[self.client.index('/client/New(TopicData)'):]
        self.assertLess(new.index('voice_age = discord_voice().age_from_topic(TopicData)'), new.index('TopicData = null'))
        age = self.core[self.core.index('/datum/discord_voice/proc/age_from_topic(topic)'):]
        age = age[:age.index('\n\n')]
        self.assertIn('length(topic) > 2048', age)
        self.assertIn('params2list(topic)["civ13_age"]', age)
        self.assertIn('age == "1"', age)

    def test_roster_sends_age_only_from_the_confirmed_flag(self):
        roster = self.core[self.core.index('/datum/discord_voice/proc/roster()'):]
        roster = roster[:roster.index('\n/')]
        self.assertIn('if (of_age && of_age[key])\n\t\t\tmember["age"] = 1', roster)
        self.assertEqual(roster.count('"age"'), 1, 'age is set in one place, never sent as 0')
        self.assertNotIn('"age" = ', roster)

    def test_team_ooc_bot_notice_is_a_plain_team_line(self):
        team_ooc = (ROOT / 'code/modules/client/team_ooc.dm').read_text(encoding='utf-8')
        parse = team_ooc[team_ooc.index('/proc/team_ooc_from_discord(line)'):]
        notice_branch = parse.index('if (parts.len == 4 && parts[4] == "notice")')
        self.assertLess(notice_branch, parse.index('if (parts.len != 3)'), 'the 3-field path stays as it was')
        self.assertIn('return team_ooc_notice(parts[2], parts[3])', parse)
        notice = team_ooc[team_ooc.index('/proc/team_ooc_notice(team, message)'):]
        notice = notice[:notice.index('\n\n')]
        self.assertIn('sanitize(', notice)
        self.assertIn('if (!config.tooc_allowed)', notice)
        self.assertIn('/datum/client_preference/show_tooc', notice)
        self.assertIn('team_ooc_team(C.mob) != team', notice)
        self.assertIn("<span class='ooc'><span class='tooc'>TEAM: [text]</span></span>", notice)
        self.assertNotIn('directory[', notice, 'a notice never needs its ckey online')
        self.assertNotIn('ckey', notice, 'a notice is never attributed to a player')

    def test_voice_key_never_logged_or_saved(self):
        self.assertIn('var/tmp/list/clients_by_key', self.core)
        for line in (self.source + self.core).splitlines():
            if ('log_' in line or 'world.log' in line or 'message_admins' in line) and 'the roster request failed' not in line:
                self.fail('voice code must not log: ' + line.strip())

    def test_roster_posts_only_over_https_or_loopback(self):
        self.assertIn('roster_url = discord_link().endpoint_for(address, "voice_roster")', self.core)
        self.assertIn('return configure(discord_bot_address(), discord_bot_key(), config?.voice_token_url)', self.source)
        verify = (ROOT / 'code/modules/client/discord_verify.dm').read_text(encoding='utf-8')
        self.assertIn('if (!config || !config.webhook_can_fire)', verify)
        self.assertIn('return discord_bot_post(roster_url, body)', self.source)
        self.assertNotIn('webhook_send(', self.source)

    def test_guests_are_left_out(self):
        self.assertIn('!is_guest_account(C.ckey)', self.core)

    def test_radio_occlusion_speak_modes_and_matrix_contracts(self):
        panel = (ROOT / 'code/modules/voice/voice_panel.dm').read_text(encoding='utf-8')
        self.assertIn('/client/verb/voice_radio_down()', self.source)
        self.assertIn('hold_action("voice_radio", TRUE)', self.source)
        self.assertIn('/client/verb/voice_radio_up()', self.source)
        self.assertIn('hold_action("voice_radio", FALSE)', self.source)
        self.assertIn('/client/verb/voice_speak_range()', self.source)
        self.assertIn('if(action == "radio_talk")', self.source)
        self.assertIn('enable_voice_controls = TRUE', self.source)
        self.assertIn('enable_voice_matrix = TRUE', self.source)
        self.assertIn('DISCORD_VOICE_WHISPER_RANGE 3', self.core)
        self.assertIn('DISCORD_VOICE_NORMAL_RANGE 10', self.core)
        self.assertIn('DISCORD_VOICE_SHOUT_RANGE 18', self.core)
        self.assertIn('DISCORD_VOICE_OCCLUDED_RANGE 3', self.core)
        self.assertIn('DISCORD_VOICE_WALL_MUFFLE 65', self.core)
        self.assertIn('audible_detailed(mob/listener)', self.core)
        self.assertIn('wall_muffle(mob/listener, mob/speaker)', self.source)
        self.assertIn('radio_audible(mob/listener)', self.source)
        self.assertIn('radio_band_blocked(origin, dest)', self.source)
        self.assertIn('radio_jammed(origin)', self.source)
        self.assertIn('radio_state(mob/M, list/answer)', self.source)
        self.assertIn('answer["radio_freq"]', self.source)
        self.assertIn('voice_matrix()', self.core)
        self.assertIn('payload["matrix"] = islist(pre_matrix) ? pre_matrix : voice_matrix()', self.core)
        self.assertIn('var/content = roster_body(0, members, matrix)', self.core)
        self.assertIn('var/body = roster_body(roster_gen, members, matrix)', self.core)
        self.assertIn('answer["muffle"] = cached["muffle"]', self.core)
        self.assertIn('answer["radio_hear"] = cached["radio_hear"]', self.core)
        self.assertIn('answer["radio_talk"]', self.core)
        self.assertIn('answer["self_mute"]', self.core)
        self.assertIn('answer["self_deaf"]', self.core)
        self.assertIn('answer["in_game_volume"]', self.core)
        self.assertIn('if(!usr || usr.client != owner)', panel)
        self.assertIn('window=voice_panel;size=400x360', panel)
        self.assertIn('/client/verb/voice_panel()', panel)
        for line in panel.splitlines():
            if 'log_' in line or 'world.log' in line or 'message_admins' in line:
                self.fail('voice panel must not log: ' + line.strip())

    def test_virtual_web_client_voice_wiring(self):
        self.assertIn('/datum/discord_voice/civ13/attach_mob(mob/M, account_ckey, key, age_confirmed = FALSE)', self.source)
        attach_mob = self.source.split('/datum/discord_voice/civ13/attach_mob(', 1)[1]
        self.assertIn('read_config()', attach_mob)
        radio = self.source.split('/datum/discord_voice/civ13/radio_audible(', 1)[1].split('\n/datum/', 1)[0]
        self.assertIn('for(var/vkey in virtual_by_key)', radio)
        self.assertIn('virtual_voice_id(vkey)', radio)

    def test_voice_safety_persistence_and_read_only_radio_contracts(self):
        self.assertNotIn('check_power()', self.source, 'voice radio checks must be read-only and never mutate cable power')
        self.assertIn('S.on', self.source)
        self.assertIn('get_turf(M)', self.source)
        for gate in ('H.sleeping', 'H.inducedSSD', 'H.choked_by', 'H.silent', 'H.is_muzzled()', 'MUTE_IC', 'H.ear_deaf', 'DEAF'):
            self.assertIn(gate, self.source)
        self.assertIn('/datum/discord_voice/civ13/roster_world()', self.source)
        self.assertIn('shard_group.region', self.source)
        self.assertIn('/datum/discord_voice/civ13/can_hear_storey(', self.source)
        self.assertIn('storey_blocks(listener, speaker)', self.source)
        self.assertIn('/turf/wall/rockwall', self.source)
        self.assertIn('/proc/civ13_voice_link(client/C, url)', self.source)
        relay = (ROOT / 'code/modules/persistence/region_relay.dm').read_text(encoding='utf-8')
        gateway = (ROOT / 'code/modules/persistence/region_gateway.dm').read_text(encoding='utf-8')
        self.assertIn('civ13_voice_link(C, launcher_presence_link(', relay)
        self.assertIn('civ13_voice_link(C, launcher_presence_link(', gateway)


if __name__ == '__main__':
    unittest.main()
