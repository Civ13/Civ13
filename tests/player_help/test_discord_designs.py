"""The Discord bot's designs of every kind: the model fills in forms, tools/design-planner finds a checked design."""
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('discord_designs_bridge', ROOT / 'scripts/player_help_bridge.py')
bridge = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bridge)

FOLDER = ROOT / 'tools/design-planner'
NODE = bridge.room_planner_node(ROOT, {})
TRUCK = {'role': 'truck', 'size': 'unsaid', 'power': 'diesel', 'made': 'unsaid', 'people': 0, 'cargo': 100, 'cannot': ['painted red', 'wings']}
HOUSE = {'is_building': True, 'storeys': ['workshop', 'bedroom'], 'size': 'large', 'width': 0, 'depth': 0, 'door': 'east',
         'walls': 'stone', 'wooden_furniture_only': False, 'cannot': ['a moat']}


class DesignTests(unittest.TestCase):
    def make(self, *forms, **config):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        sent, answers = [], list(forms)
        settings = {'enabled': True, 'model': 'test', 'endpoint': 'http://localhost/api/chat', 'workers': 1, 'timeout_seconds': 30, 'discord_tools': False}
        settings.update(config)

        def transport(_endpoint, payload, *_):
            sent.append(payload)
            form = answers.pop(0)
            return {'message': {'content': form if isinstance(form, str) else json.dumps(form)}}
        instance = bridge.Bridge(Path(temp.name) / 'spool', settings, [{'topic': 'x', 'text': 'x'}], transport, discord=True, game_root=ROOT)
        self.addCleanup(instance.close)
        clock = [0]
        instance.room_limiter.clock = lambda: clock.__setitem__(0, clock[0] + 5) or clock[0]
        return instance, sent

    def ask(self, instance, words, **plan):
        return instance.answer({'id': '1-2-3', 'account': 'a' * 32, 'question': words, 'design_plan': {'seed': '1', **plan}})

    def test_without_the_planner_a_design_is_refused_and_health_says_nothing(self):
        instance, sent = self.make(room_planner=False)
        self.assertEqual({'id': '1-2-3', 'status': 'unavailable'}, self.ask(instance, 'a truck'))
        instance.heartbeat()
        self.assertNotIn('design_planner', json.loads((instance.root / 'health.json').read_text()))
        self.assertEqual([], sent)

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_words_that_name_the_kind_take_one_form(self):
        instance, sent = self.make(TRUCK)
        instance.heartbeat()
        self.assertEqual(1, json.loads((instance.root / 'health.json').read_text())['design_planner'])
        design = self.ask(instance, 'a diesel truck for 100 crates, painted red')['design']
        self.assertEqual(('car', True), (design['designer'], design['more']))
        self.assertTrue(design['code'].startswith('C13CAR/1/truck/'))
        self.assertIn('/diesel/', design['code'])
        self.assertIn('Holds 120 items.', design['facts'])
        # Something the words never said is not reported as left out.
        self.assertEqual(['painted red'], design['left'])
        self.assertEqual(['3.room-1.png'], [picture['file'] for picture in design['pictures']])
        self.assertTrue((instance.root / '3.room-1.png').read_bytes().startswith(b'\x89PNG'))
        self.assertEqual(1, len(sent))
        self.assertIn('truck', sent[0]['format']['properties']['role']['enum'])
        # The next one keeps the wishes, looks different and needs no model.
        again = self.ask(instance, 'a diesel truck', picked=design['picked'], seed='2')['design']
        self.assertNotEqual(design['code'], again['code'])
        self.assertIn('/diesel/', again['code'])
        self.assertEqual((['painted red'], 1), (again['left'], len(sent)))

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_other_words_ask_which_kind_first_and_a_chosen_one_is_not_asked(self):
        coal = {'role': 'coal train', 'size': 'unsaid', 'power': 'unsaid', 'cannot': []}
        instance, sent = self.make({'designer': 'train'}, coal)
        self.assertEqual('train', self.ask(instance, 'something to haul coal')['design']['designer'])
        self.assertEqual(['designer'], list(sent[0]['format']['properties']))
        self.assertEqual(2, len(sent))
        instance, sent = self.make(coal)
        self.assertEqual('train', self.ask(instance, 'something to haul coal', designer='train')['design']['designer'])
        self.assertEqual(1, len(sent))

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_a_train_has_the_seats_asked_for(self):
        troops = {'role': 'troop train', 'size': 'unsaid', 'power': 'unsaid', 'people': 50, 'cannot': []}
        instance, sent = self.make(troops)
        design = self.ask(instance, 'A train capable of transporting 50 soldiers and their equipment.')['design']
        self.assertIn('people', sent[0]['format']['properties'])
        self.assertIn('Room: 60 seats.', design['facts'])
        self.assertEqual([], design['left'])
        self.assertEqual(['', 'On the cab display'], [picture['caption'] for picture in design['pictures']])
        # A train too short for them says so.
        instance, _ = self.make(dict(troops, role='armoured train'))
        design = self.ask(instance, 'an armoured train for 50 soldiers')['design']
        self.assertEqual(['you asked for room for 50, this one takes 0'], design['left'])

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_a_house_is_laid_out_by_the_room_planner(self):
        instance, sent = self.make(HOUSE)
        design = self.ask(instance, 'a big stone smithy with a bedroom above')['design']
        self.assertEqual(('house', 'Workshop, bedroom'), (design['designer'], design['title']))
        self.assertTrue(design['code'].startswith('C13HOUSE/1/'))
        self.assertEqual(['Ground floor: workshop', 'Second floor: bedroom'], [picture['caption'] for picture in design['pictures']])
        again = self.ask(instance, 'x', picked=design['picked'], seed='2')['design']
        self.assertNotEqual(design['code'], again['code'])
        self.assertEqual((design['left'], 1), (again['left'], len(sent)))
        # A building the planner has no kind for is the nearest one, and says so.
        instance, _ = self.make(dict(HOUSE, storeys=[], cannot=[]))
        barn = self.ask(instance, 'a barn for my cows')['design']
        self.assertEqual(('Store', ['there is no plan for a barn, this is a store']), (barn['title'], barn['left']))
        # A smithy is a first-class purpose and formats with title 'Smithy', not 'Undefined'.
        instance, _ = self.make(dict(HOUSE, storeys=['smithy'], cannot=[]))
        smithy = self.ask(instance, 'a stone smithy')['design']
        self.assertEqual(('house', 'Smithy'), (smithy['designer'], smithy['title']))
        self.assertEqual(['smithy'], smithy['pictures'][0]['caption'].lower().split(': ')[-1:])

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_what_is_no_design_says_why_and_a_broken_request_makes_nothing(self):
        for forms, words, plan, reason in ((({'designer': 'none'},), 'what is the best car?', {}, 'not-a-design'), (('no form',), 'a truck', {}, 'words'),
                                           ((dict(HOUSE, is_building=False),), 'a house', {}, 'not-a-building'), ((), 'x', {'designer': '__proto__'}, 'words'),
                                           ((), 'x', {'picked': {'designer': 'car', 'wish': {'role': 'spoon'}}}, 'words')):
            instance, _ = self.make(*forms)
            self.assertEqual({'ok': False, 'reason': reason}, self.ask(instance, words, **plan)['design'])
        instance, sent = self.make()
        self.assertEqual('unavailable', self.ask(instance, 'a truck', root='/etc')['status'])
        self.assertEqual([], sent)

    def test_every_design_is_whole(self):
        designs = json.loads((FOLDER / 'designs.json').read_text(encoding='utf-8'))
        used = {file for design in designs for _, file in design['pictures'] + design.get('screen', [])}
        self.assertEqual(used, {path.name for path in (FOLDER / 'pictures').iterdir()})
        self.assertEqual(len(designs), len({design['code'] for design in designs}))
        words = (FOLDER / 'words.js').read_text(encoding='utf-8')
        listed = set(re.findall(r"^  '?([a-z ]+?)'?: \[/", words[:words.index('const NOT_WANTED')], re.M))
        self.assertEqual(listed - {'house'}, {design['planner'] for design in designs})
        kinds = set(re.findall(r'^\t\t"([A-Z]+)" = list\("name"', (ROOT / 'code/modules/naval/draught_kinds.dm').read_text(encoding='utf-8'), re.M))
        self.assertEqual(kinds - {'HOUSE'}, {re.match('C13([A-Z]+)/', design['code'])[1] for design in designs})
        for design in designs:
            self.assertTrue(design['pictures'] and (design['facts'] or design['parts']) and design['role'] and design['size'] in ('small', 'medium', 'large'), design['name'])

    @unittest.skipUnless(NODE, 'needs Node 22.2 or newer')
    def test_every_design_fits_an_answer(self):
        script = ("import{plan}from'./design-planner.js';import{readFileSync}from'node:fs';let most=0;"
                  "for(const d of JSON.parse(readFileSync('designs.json','utf8'))){const wish={role:d.role,size:d.size,power:d.power??null,made:d.made??null,people:null,cargo:null,cannot:[]};"
                  "const r=plan({picked:{designer:d.planner,wish},seed:'1'});if(!r.ok||r.left.length)throw Error(d.code+r.left);most=Math.max(most,JSON.stringify({...r,pictures:[]}).length,...r.pictures.map(p=>p.png.length/20))}console.log(most)")
        done = subprocess.run([NODE, '--input-type=module', '-e', script], cwd=FOLDER, capture_output=True, text=True, timeout=60, check=True)
        self.assertLess(float(done.stdout), bridge.DISCORD_RESPONSE_BYTES - 2000)


if __name__ == '__main__':
    unittest.main()
