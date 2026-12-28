"""Research coverage is a runtime contract, not a label-based best guess."""
import re

NODE_SOURCE = 'code/modules/research_tree/research_node.dm'
GATE_SOURCE = 'code/modules/research_tree/recipe_gates.dm'


def research_contract(files, canon):
    source = files[NODE_SOURCE]
    nodes = set(re.findall(r'new /datum/research_node\("([^"\n]+)"', source))
    mappings = dict(re.findall(r'"(/obj/[^"\n]+)"\s*=\s*"([^"\n]+)"', source))
    basic_block = files[GATE_SOURCE].split('basic_crafting_recipes = list(', 1)[1].split(')', 1)[0]
    basics = set(re.findall(r'"(/obj/[^"\n]+)"', basic_block))
    bad = sorted(set(mappings.values()) - nodes)
    if bad:
        raise ValueError('Unknown research nodes in recipe map: ' + ', '.join(bad))
    canonical = {canon(path): node for path, node in mappings.items() if path not in basics}
    return nodes, mappings, basics, canonical, {canon(path) for path in basics}


def research_essentials(files):
    """Outputs that skip personal manuals: research structures and prototypes."""
    source = files[NODE_SOURCE]
    prototypes = set(re.findall(r'RESEARCH_MODE_PROTOTYPE,[^\n]*?(/obj/[\w/]+)\)\)', source))
    return prototypes | {'/obj/structure/research_bench', '/obj/structure/researchdesk'}


def is_research_essential(path, essentials):
    # Subtypes count, matching the research bench's istype() prototype check.
    return any(path == base or path.startswith(base + '/') for base in essentials)


def annotate_research(records, files, canon):
    nodes, mappings, basics, canonical, basic_ids = research_contract(files, canon)
    missing = []
    for recipe in records:
        kind, path = recipe['kind'], recipe['file']
        outputs = [x['id'] for x in recipe['outputs']]
        exclusion = None
        # Curated acquisition is normally ungated unless the reviewed route
        # declares an explicit gate enforced by its handler.
        if kind == 'Chemistry':
            exclusion = 'Generic chemistry reactions remain ungated; apparatus and explicit production are gated.'
        elif kind == 'Acquisition / processing' and 'acquisition_research_node' not in recipe:
            exclusion = 'Acquisition, gathering, mining and butchering remain ungated.'
        elif kind == 'Leather tanning' and path == 'code/modules/1713/animal_harvest.dm':
            exclusion = 'Corpse hide harvesting is acquisition, not tanning.'
        elif kind == 'Flintlock preparation' and outputs == ['/obj/item/weapon/flint']:
            exclusion = 'Gathering flint from a rock is acquisition.'
        elif recipe.get('interaction') and kind != 'Handloading' and not (outputs and all(value in canonical for value in outputs)):
            exclusion = 'Hand interaction with no research check of its own; tools and stations keep their own gates.'
        if exclusion:
            recipe.update(research_status='excluded', research_nodes=[], research_exclusion=exclusion)
            continue
        required = []
        basic = False
        if kind.startswith('Material /'):
            fields = recipe['raw'].split('RECIPE: ', 1)[1].split(',')
            result = fields[2].strip()
            basic = result in basics
            required = [mappings[result]] if not basic and result in mappings else []
        elif kind == 'Acquisition / processing':
            required = [recipe.pop('acquisition_research_node')]
            recipe['research_gate'] = 'node_known'
        elif kind == 'Factory fabricator':
            required = [recipe['raw'].split('|')[-1].strip()]
        elif kind == 'Foundry casting':
            required = (sorted({'machined_tools'} | {canonical[value] for value in outputs})
                        if outputs and all(value in canonical for value in outputs) else [])
        elif kind == 'Sand casting':
            required = ([canonical[value] for value in outputs]
                        if outputs and all(value in canonical for value in outputs) else [])
        elif kind == 'Armor assembly':
            match = re.search(r'"node" = "([^"\n]+)"', recipe['raw'])
            required = [match[1]] if match else []
        elif kind == 'Processor':
            if recipe.get('processor') == 'tablet_press':
                required = ['pharmacology']
            elif recipe.get('processor') == 'industrial_plastics':
                required = ['industrial_plastics']
            else:
                node = mappings.get(recipe.get('station'))
                required = [node] if node else []
        elif kind == 'Leather tanning':
            # In game every hide stage checks Basic Toolmaking (hide_research_allowed);
            # cutting a dry hide into parchment checks no knowledge at all.
            basic = path == 'code/modules/research_tree/book_pages.dm'
            required = [] if basic else ['basic_tools']
        elif kind == 'Manual woodworking':
            required = ['basic_tools']
        elif kind == 'Flintlock assembly':
            required = ['gunsmithing']
        elif kind == 'Handloading':
            required = [recipe['handload_node']] if recipe.get('handload_node') else []
            if required and recipe.get('handload_smokeless'):
                # Measuring smokeless powder needs Cartridge Firearms (smokeless_powder.dm).
                required = sorted(set(required) | {'cartridge_ammo'})
        else:
            basic = bool(outputs) and all(value in basic_ids for value in outputs)
            required = sorted({canonical[value] for value in outputs if value in canonical}) if not basic else []
        if not basic and (not required or any(node not in nodes for node in required)):
            missing.append(f"{recipe['id']}: {kind}: {recipe['name']} ({path}:{recipe['line']})")
        recipe.update(research_status='basic' if basic else 'gated', research_nodes=required)
    essentials = research_essentials(files)
    for recipe in records:
        outputs = [x['id'] for x in recipe['outputs']]
        if recipe.get('kind', '').startswith('Material /'):
            outputs = [recipe['raw'].split('RECIPE: ', 1)[1].split(',')[2].strip()]
        if recipe.get('research_status') == 'gated' and outputs and all(is_research_essential(value, essentials) for value in outputs):
            recipe['manual_free'] = True
    if missing:
        raise ValueError('Non-basic crafting recipes lack valid research nodes:\n' + '\n'.join(missing))
