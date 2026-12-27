"""The Discord bot's rooms: the model fills in the planner's form, the planner in the checkout draws the room."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('discord_rooms_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

FORM = {'is_building': True, 'storeys': ['workshop', 'bedroom'], 'size': 'large', 'width': 0, 'depth': 0, 'door': 'east',
        'walls': 'stone', 'wooden_furniture_only': False, 'cannot': ['a moat']}
NODE = bridge.room_planner_node(ROOT, {})


class RoomTests(unittest.TestCase):
    def make(self, form=FORM, discord=True, game_root=ROOT, **config):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        sent = []
        settings = {'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 30,
                    'discord_tools': False}
        settings.update(config)

        def transport(_endpoint, payload, *_):
            sent.append(payload)
            return {'message': {'content': form if isinstance(form, str) else json.dumps(form)}}
        instance = bridge.Bridge(Path(temp.name) / 'spool', settings, [{'topic': 'x', 'text': 'x'}], transport, discord=discord, game_root=game_root)
        self.addCleanup(instance.close)
        return instance, sent

    def request(self, plan, ident='1-2-3', **extra):
        return dict({'id': ident, 'account': 'a' * 32, 'question': 'a big stone smithy with a bedroom above', 'room_plan': plan}, **extra)

    def test_without_the_planner_or_node_a_room_is_refused_and_health_says_nothing(self):
        for made in (self.make(discord=False), self.make(room_planner=False), self.make(node='/no/such/node')):
            self.assertEqual({'id': '1-2-3', 'status': 'unavailable'}, made[0].answer(self.request({'seed': '1'})))
            self.assertEqual([], made[1])
            made[0].heartbeat()
            self.assertNotIn('room_planner', json.loads((made[0].root / 'health.json').read_text()))

    def test_the_planner_is_the_bridges_own_and_a_region_behind_it_does_not_matter(self):
        with tempfile.TemporaryDirectory() as folder:
            old = Path(folder)
            self.assertEqual(ROOT, bridge.room_planner_root(old))
            self.assertEqual(ROOT, bridge.room_planner_root(None))
            self.assertIsNone(bridge.room_planner_root(old, own=old))
            self.assertEqual(ROOT, bridge.room_planner_root(ROOT, own=old))
            self.assertIsNone(bridge.room_planner_node(None, {}))
            instance, _ = self.make(game_root=old)
            self.assertEqual((ROOT, NODE), (instance.room_root, instance.room_node))

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_words_become_a_room_with_a_picture_of_each_storey(self):
        instance, sent = self.make()
        instance.heartbeat()
        self.assertEqual(1, json.loads((instance.root / 'health.json').read_text())['room_planner'])
        result = instance.answer(self.request({'seed': '4'}))
        self.assertEqual('ok', result['status'])
        room = result['room']
        self.assertEqual({'storeys': ['workshop', 'bedroom'], 'width': 10, 'height': 8, 'door': 'E', 'walls': 'stone', 'wooden': False}, room['room'])
        self.assertEqual(['a moat'], room['cannot'])
        self.assertTrue(room['code'].startswith('C13HOUSE/1/'))
        self.assertEqual(['3.room-1.png', '3.room-2.png'], [picture['file'] for picture in room['pictures']])
        for picture in room['pictures']:
            data = (instance.root / picture['file']).read_bytes()
            self.assertEqual(picture['bytes'], len(data))
            self.assertTrue(data.startswith(b'\x89PNG'))
        # The model sees the planner's prompt and the words, and must answer with the form.
        self.assertEqual(1, len(sent))
        self.assertIn('is_building', sent[0]['format']['properties'])
        self.assertEqual('Request: a big stone smithy with a bedroom above', sent[0]['messages'][-1]['content'])
        self.assertNotIn('Civ13 gameplay', json.dumps(sent[0]))
        bridge.prepare_bridge(instance)
        self.assertEqual([], list(instance.root.glob('*.png')))

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_a_picked_room_needs_no_model_and_another_seed_is_another_layout(self):
        instance, sent = self.make()
        instance.room_limiter.limits = dict(instance.room_limiter.limits, cooldown_seconds=1)
        clock = [0]
        instance.room_limiter.clock = lambda: clock[0]
        room = {'storeys': ['inn'], 'width': 9, 'height': 7, 'door': 'S', 'walls': 'timber', 'wooden': True}
        codes = set()
        for seed in ('1', '2'):
            clock[0] += 5
            codes.add(instance.answer(self.request({'seed': seed, 'room': room}))['room']['code'])
        self.assertEqual(2, len(codes))
        self.assertEqual([], sent)
        self.assertEqual({}, instance.limiter.accounts)

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_a_request_that_is_not_a_room_says_why(self):
        for form, plan, reason in ((dict(FORM, is_building=False), {'seed': '1'}, 'not-a-building'), ('no form', {'seed': '1'}, 'words'),
                                   (FORM, {'seed': '1', 'room': {'storeys': ['inn'], 'width': 99, 'height': 7}}, 'words')):
            instance, _ = self.make(form)
            result = instance.answer(self.request(plan))
            self.assertEqual(('ok', False, reason), (result['status'], result['room']['ok'], result['room']['reason']))
        instance, sent = self.make()
        self.assertEqual('unavailable', instance.answer(self.request({'seed': '1', 'root': '/etc'}))['status'])
        self.assertEqual('rate_limited', instance.answer(self.request({'seed': '1'}))['status'])
        self.assertEqual([], sent)

    def test_the_planner_is_whole(self):
        folder = ROOT / 'tools/room-planner'
        for script in folder.glob('*.js'):
            for name in bridge.re.findall(r"from '\./([\w-]+\.js)'", script.read_text(encoding='utf-8')):
                self.assertTrue((folder / name).is_file(), f'{script.name} needs {name}')

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_room_planner_encodes_sink_as_i_not_barrel_l(self):
        import subprocess
        script = (
            "import{housePlanFromSet}from'./house-plan.js';"
            "const set={houses:[{name:'test',box:[0,0,4,4],links:[],levels:[{windows:[],doors:[{x:2,y:4}],items:[{kind:'sink',x:2,y:2}]}]}]};"
            "const {code}=housePlanFromSet(set,{material:'timber',name:'test'});"
            "if(!code.includes('w-wi')||code.includes('w-wl'))throw new Error('Bad sink code: '+code);"
            "console.log(code);"
        )
        res = subprocess.run([NODE, '--input-type=module', '-e', script], cwd=ROOT / 'tools/room-planner',
                             capture_output=True, text=True, timeout=15)
        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertIn('w-wi', res.stdout)


if __name__ == '__main__':
    unittest.main()
