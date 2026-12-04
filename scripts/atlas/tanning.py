"""Reviewed procedural tanning routes, with source drift checks before export.

These actions are callbacks, not declarative recipes. Quantities below are an
explicit source audit; changing an audited source requires reviewing this file.
"""
import hashlib
import json
from pathlib import Path
import re

LEATHER = 'code/game/objects/items/stacks/sheets/leather.dm'
HARVEST = 'code/modules/1713/animal_harvest.dm'
LOGS = 'code/modules/materials/material_sheets.dm'
RACK = 'code/game/objects/structures/converters.dm'
PAGES = 'code/modules/research_tree/book_pages.dm'
STACK = '/obj/item/stack/material/'
BARK = '/obj/item/stack/bark'
STATION = '/obj/structure/converter/tanning'
PARCHMENT = '/obj/item/weapon/paper/parchment'


def pelt_label(source, files):
    """Player-facing hide name from the stack definition: 'black bear pelt', never a bare 'black'."""
    for path in (LOGS, LEATHER):
        block = re.search(r'^' + re.escape(source) + r'\s*\n((?:[ \t]+[^\n]*\n?)*)', files.get(path, ''), re.M)
        if block:
            name = re.search(r'^\s*name\s*=\s*"([^"]+)"', block[1], re.M)
            if name:
                return name[1].strip()
    # Fall back to the type path: pelt/bearpelt/white -> white bear pelt.
    parts = source.removeprefix(STACK).split('/')
    parts = [part.replace('pelt', '').replace('_', ' ').strip() for part in reversed(parts)]
    return ' '.join(part for part in parts if part) + ' pelt'


def add_tanning(files, add, records, variants):
    audit = json.loads(Path(__file__).with_name('tanning-contracts.json').read_text())
    for path, expected in audit['sources'].items():
        actual = hashlib.sha256(files[path].replace('\r\n', '\n').encode()).hexdigest()
        if actual != expected:
            raise ValueError('Tanning source changed: review atlas routes and tanning-contracts.json: ' + path)
    # Busy files pin only the audited block, from its start marker up to its end marker.
    for path, block in audit.get('source_blocks', {}).items():
        text = files[path].replace('\r\n', '\n')
        start, end = text.find(block['start']), text.find(block['end'])
        if start < 0 or end < start or hashlib.sha256(text[start:end].encode()).hexdigest() != block['sha256']:
            raise ValueError('Tanning source changed: review atlas routes and tanning-contracts.json: ' + path)
    routes = []

    def route(name, inputs, outputs, path, marker, steps, tools=(), processor=False, step_reference=None):
        line = files[path][:files[path].index(marker)].count('\n') + 1
        conditions = ' '.join(steps)
        add(name, 'Leather tanning', inputs, outputs, path, line, conditions)
        record = records[-1]
        if processor:
            record.update(processor='tanning_rack', processor_name='Tanning racks', station=STATION)
        entry = dict(name=name, file=path, line=line,
                     audit_commit=audit['reviewed_commit'],
                     inputs=[x['id'] for x in record['inputs']],
                     outputs=[x['id'] for x in record['outputs']],
                     steps=list(steps), tools=list(tools), conditions=conditions,
                     era='Processing adds no era gate; rack construction retains Basic Toolmaking research and map/faction gates.',
                     map_notes='Animals, logs, water, vessels and construction depend on the selected map.',
                     status='source-reviewed route; native gameplay and graphical acceptance pending')
        if step_reference:
            label, resource_id = step_reference
            entry['step_reference'] = dict(label=label, id=resource_id)
        routes.append(entry)

    route('Butcher mammals for raw hides', [('/mob/living/simple_animal', 'eligible corpse; consumed')],
          [(STACK+'rawhide', 'half the hide, species dependent')], HARVEST, '/mob/living/simple_animal/proc/harvest_skin_yield()',
          ('Use a held sharp tool on a dead eligible mammal on harm intent and complete harvesting nearby.',
           'Quick butchering keeps half the hide as raw hide (at least one piece); meat and other corpse products are separate.',
           'Grab-intent skinning takes longer and keeps the whole hide: a species fur pelt where defined, otherwise raw hide.',
           'Hide pieces follow the animal: about 60 cm square each, from 1 for a fox or rabbit to 11 for a cow and 16 for a bison bull.',
           'The corpse can be claimed only once.'), ['Held sharp tool'])
    for sex in ('f', 'm'):
        route('Harvest adult turkey '+('hen' if sex == 'f' else 'tom')+' skin',
              [('/mob/living/simple_animal/turkey_'+sex, 'dead corpse; consumed')], [(STACK+'rawhide', 1)],
              HARVEST, '/mob/living/simple_animal/proc/harvest_skin_yield()',
              ('Use a held sharp tool on harm or grab intent and finish harvesting adjacent to the corpse.',
               'One adult turkey gives one raw hide and its normal meat; chicks give no hide.',
               'Turkeys also yield bone and sinew, but no mammalian organs or fat. One claim per corpse.'), ['Held sharp tool'])
    pelts = sorted(set(re.findall(r'new (/obj/item/stack/material/pelt[^\s(]*)\(site,', files[HARVEST])))
    for source in [STACK+'rawhide', STACK+'pelt', *pelts]:
        name = pelt_label(source, files)
        route('Scrape '+name+' into a prepared hide', [(source, 1)], [(STACK+'hairlesshide', 1)], LEATHER,
              '/obj/item/stack/material/proc/prepare_hide(',
              ('Apply a held sharp tool to a nearby raw hide or fur pelt; complete 50 ticks of scraping per piece; scraping carries on through the stack until it is done or interrupted.',
               'One piece becomes one prepared hairless hide; cancellation retains the input.',
               'Scraping a pelt sacrifices that piece for leather; unprocessed fur remains usable in pelt recipes.'), ['Held sharp tool'])
    route('Wash a prepared hide', [(STACK+'hairlesshide', 1), ('water', 5)], [(STACK+'wethide', 1)],
          LEATHER, '/obj/item/stack/material/hairlesshide/attackby(',
          ('Apply a held open liquid container containing at least 5 units of water to a nearby prepared hide.',
           'Or hold the hide and click a nearby open container or unlocked barrel. Each use consumes one hide and 5 water; saved hairless hides enter here.'), ['Accessible liquid container'])
    route('Wash a stack of prepared hides in open water',
          [(STACK+'hairlesshide', 'n pieces'), ('/turf/floor/beach/water', 'river, lake, shallows or puddle; not consumed')],
          [(STACK+'wethide', 'n pieces')], LEATHER, '/obj/item/stack/material/hairlesshide/proc/wash_in_water(',
          ('Hold a stack of prepared hides and click a nearby river, lake, sea shallows, flooded trench, open ice hole or puddle.',
           'Each piece takes 30 ticks, normally 3 seconds, and washing carries on through the stack until it is done or you stop.',
           'Washed hides gather in your free hand, or drop at your feet when that hand is full. Open water is never used up; a puddle loses 5 water per hide. On ice, cut a hole first.'),
          ['Open water or a puddle'])
    route('Wash a stack of prepared hides at a fitted well',
          [(STACK+'hairlesshide', 'n pieces'), ('water', '5 per hide'), ('/obj/structure/sink/well', 'with fitting; not consumed')],
          [(STACK+'wethide', 'n pieces')],
          LEATHER, '/obj/item/stack/material/hairlesshide/proc/wash_in_water(',
          ('Hold the prepared hides and click a nearby well with a windlass or pump.',
           'Each hide takes 30 ticks and consumes 5 units of well water. Work stops if the water runs low, the cover closes, the fitting is removed, or you stop.',
           'Washed hides gather in your free hand or drop at your feet.'), ['Well with a windlass or pump'])
    route('Rack-dry washed hides', [(STACK+'wethide', 'n pieces'), (STATION, 'station; not consumed')],
          [(STACK+'dryhide', 'n pieces')], RACK, '/obj/structure/converter/tanning\n',
          ('Learn Basic Toolmaking, then put a held wet-hide stack on an empty nearby tanning rack. Drying takes 300 ticks, normally 30 seconds.',
           'Retrieve the contents with an empty hand; early removal cancels the batch without consuming hides.',
           'Retrieve dry hides before loading another stack. Prepared hides and lead are not valid inputs.',
           'A restored wet batch restarts its full delay. One input piece remains one output piece.'), processor=True,
          step_reference=('tanning rack', STATION))
    route('Tan a dry hide into leather', [(STACK+'dryhide', 1), ('tannin', 5)], [(STACK+'leather', 1)],
          LEATHER, '/obj/item/stack/material/dryhide/attackby(',
          ('Learn Basic Toolmaking, then apply a held open liquid container containing at least 5 units of tannin to a nearby dry hide.',
           'Or hold the hide and click a nearby open container or unlocked barrel. Each use consumes one dry hide and 5 units of solution, producing one ordinary leather sheet for existing recipes.'),
          ['Accessible liquid container'], step_reference=('tannin', 'tannin'))
    route('Cut a dry hide into parchment', [(STACK+'dryhide', 1)], [(PARCHMENT, 4)],
          PAGES, '/obj/item/stack/material/dryhide/proc/cut_parchment(',
          ('Use a held sharp tool that holds no liquid on a nearby dry hide; cutting takes 50 ticks, normally 5 seconds.',
           'One dry hide becomes four sheets of parchment at your feet. Interrupted cutting consumes nothing.',
           'Parchment is blank writing material: it works like paper for notes, books and research.'), ['Held sharp tool'])
    route('Extract bark tannin', [(BARK, 1), ('water', 10)], [('tannin', 10)],
          LEATHER, '/obj/item/stack/bark/attackby(',
          ('Learn Basic Toolmaking, then apply a held open liquid container with at least 10 water to a nearby piece of tree bark.',
           'One bark and 10 water become 10 tannin in that vessel; a full vessel works because liquid volume is unchanged.',
           'Or hold the bark and click a nearby open container or unlocked barrel. Wood mugs and other open liquid containers work; sealed or inaccessible holders do not. This is an explicit paid interaction, not a splash.'),
          ['Accessible liquid container'], step_reference=('tree bark', BARK))
    for tool, cost, planks in [('hatchet', 2, 1), ('saw', 1, 4)]:
        route('Cut logs with a '+tool+' for bark', [(STACK+'wood', cost)],
              [(STACK+'woodplank', planks), (BARK, cost)], LOGS, '/obj/item/stack/material/wood/proc/cut_logs(',
              (f'Use a held {tool} on nearby logs and finish cutting; {cost} log units yield {planks} plank units and {cost} bark pieces.',
               'Interrupted work consumes nothing; actor, held tool, log location and remaining stock are rechecked.'), ['Held '+tool])
    for stage, name in [('rawhide', 'raw hide'), ('hairlesshide', 'prepared hairless hide'),
                        ('wethide', 'wet hide'), ('dryhide', 'dry hide'), ('leather', 'leather')]:
        variants['/material/'+stage] = dict(type=STACK+stage, name=name)
    variants[BARK] = dict(type=BARK, name='tree bark')
    variants[PARCHMENT] = dict(type=PARCHMENT, name='parchment')
    variants[STATION] = dict(type=STATION, name='tanning rack')
    # Tannin is a reagent, not an atom. Keep the atlas's explicit source symbol.
    variants['tannin'] = dict(type='tannin', name='tannin (bark tanning solution)')
    return routes
