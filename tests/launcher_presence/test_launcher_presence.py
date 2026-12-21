"""Offline source contracts for launcher Discord presence, game side. Gameplay is
covered by the native probe:
python3 tests/ecology_spawning/run_linux.py . tests/launcher_presence/probe.dm 300
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'code/modules/launcher_presence/launcher_presence.dm'


class LauncherPresenceSourceTests(unittest.TestCase):
    def setUp(self):
        self.source = SOURCE.read_text(encoding='utf-8')
        self.world = (ROOT / 'code/world.dm').read_text(encoding='utf-8')
        self.client = (ROOT / 'code/modules/client/client_procs.dm').read_text(encoding='utf-8')

    def test_included(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8').splitlines()
        self.assertIn('#include "code\\modules\\launcher_presence\\launcher_presence.dm"', dme)

    def test_topic_bypasses_the_cooldown_but_not_the_ban_list(self):
        topic = self.world[self.world.index('/world/Topic('):]
        ban = topic.index('if (bannedsourceaddrs[addr])')
        presence = topic.index('launcher_presence().handle_topic(')
        cooldown = topic.index('lasttimeaddr[addr] = world.time')
        self.assertLess(ban, presence)
        self.assertLess(presence, cooldown)

    def test_join_link_key_is_read_before_the_topic_is_dropped(self):
        new = self.client[self.client.index('/client/New(TopicData)'):]
        self.assertLess(new.index('presence_key_from_topic(TopicData)'), new.index('TopicData = null'))
        self.assertIn('launcher_presence().attach(src, presence_topic_key)', new)
        self.assertIn('launcher_presence().detach(src)', self.client[self.client.index('/client/Del()'):])

    def test_key_never_logged_or_saved(self):
        self.assertIn('/client/var/tmp/presence_key', self.source)
        for line in self.source.splitlines():
            if 'log_' in line or 'world.log' in line or 'message_admins' in line:
                self.fail('presence code must not log: ' + line.strip())

    def test_global_is_made_on_first_use(self):
        self.assertIn('var/global/datum/launcher_presence/launcher_presence = null', self.source)

    def test_every_region_link_carries_the_key(self):
        # Each world-to-world link a player follows keeps the launcher's key.
        for path in ('code/modules/persistence/region_relay.dm', 'code/modules/persistence/region_gateway.dm',
                     'code/game/mob/observer/ghost/spirit_wait.dm'):
            text = (ROOT / path).read_text(encoding='utf-8')
            for line in text.splitlines():
                if re.search(r'\bC << link\(', line):
                    self.assertIn('launcher_presence_link(', line, path + ': ' + line.strip())
        event = (ROOT / 'code/modules/persistence/region_event.dm').read_text(encoding='utf-8')
        self.assertIn('shard_group.open_player_link(C, url, id)', event)

    def test_peers_see_only_hashed_ids(self):
        group = (ROOT / 'code/modules/persistence/shard_group.dm').read_text(encoding='utf-8')
        self.assertIn('.["presence"] = launcher_presence.peer_ids()', group)
        self.assertIn('peer["presence"] = launcher_presence_clean_ids(reply["presence"])', group)
        self.assertIn('. += presence_peer_id(poll_id)', self.source)


if __name__ == '__main__':
    unittest.main()
