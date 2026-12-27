"""Source-derived reference metadata. Era tiers are not map availability promises."""
import re

ERA_NAMES = ['Stone Age', 'Bronze Age', 'Middle Ages', 'Imperial Age',
             'Industrial Age', 'Early Modern Age', 'WW2', 'Cold War', 'Modern Age', 'Digital Age']


def add_tablet_press(files, add, records):
    path = 'code/modules/reagents/tablet_press.dm'
    if path not in files:
        return
    source = files[path]
    contract = 'new(src, user, reagents, product.reagents, list("calcium_carbonate" = 1, "aspirin" = 4), product)'
    if contract not in source or 'year > 1843' not in source:
        raise ValueError('Tablet press source contract changed; review quantities and date')
    line = source[:source.index(contract)].count('\n') + 1
    add('Press aspirin tablet', 'Processor', [('calcium_carbonate', 1), ('aspirin', 4)],
        [('/obj/item/weapon/reagent_containers/pill', 1)], path, line,
        'Anchored tablet press; Pharmacology. Outside Persistence: year after 1843. Internal buffer only: '
        '1 carbonate + 4 aspirin -> one 5-unit tablet. Whole selected stocks; unrelated '
        'contents retained. No new aspirin supply or medical effect.')
    records[-1].update(processor='tablet_press', processor_name='Tablet press',
                      station='/obj/structure/chem_master/tablet_press/constructed')


def annotate_eras(records, nodes, splitargs):
    tiers = {}
    for match in re.finditer(r'new /datum/research_node\(', nodes):
        end, depth, quoted = match.end(), 1, False
        while end < len(nodes) and depth:
            char = nodes[end]
            if char == '"' and nodes[end-1] != '\\':
                quoted = not quoted
            if not quoted:
                depth += (char == '(') - (char == ')')
            end += 1
        args = splitargs(nodes[match.end():end-1])
        if len(args) >= 8 and args[7].isdigit():
            tiers[args[0].strip('"')] = int(args[7])
    gates = dict(re.findall(r'"(/obj/[^"\n]+)"\s*=\s*"([^"\n]+)"', nodes))
    for recipe in records:
        eras, evidence = set(), []
        maximum = re.search(r'maximum era ordinal (\d+)', recipe['conditions'])
        if maximum:
            recipe['maximum_era'] = int(maximum[1])
        if recipe['kind'].startswith('Material /') or recipe.get('processor'):
            targets = ([recipe['station']] if recipe.get('processor') else
                       [x['id'] for x in recipe['outputs']])
            unknown = []
            for target in targets:
                node = gates.get(target)
                if node in tiers:
                    eras.add(tiers[node])
                    evidence.append(('Station construction research: ' if recipe.get('processor') else 'Research node: ') + node)
                else:
                    unknown.append(target)
            if unknown:
                eras.clear()
                evidence.append('Combined unlock unknown; unmapped: ' + ', '.join(unknown))
        bounds = re.search(r'Era ordinals (\d+) through (\d+)', recipe['conditions'])
        if bounds and recipe['kind'] == 'Anvil':
            eras.add(int(bounds[1]))
            recipe['maximum_era'] = int(bounds[2])
            evidence.append('Anvil minimum era')
        if recipe['kind'] == 'Flintlock assembly':
            eras.add(3)
            recipe['maximum_era'] = 4
            evidence.append('Assembly minimum era')
        minimum = re.search(r'Minimum era (?:Modern|1903|1969) \(ordinal (\d+)\)', recipe['conditions'])
        if minimum:
            eras = {max(int(minimum[1]), max(eras, default=0))}
            evidence.append('Construction minimum era')
        if recipe.get('research_status') == 'gated':
            # Every node in this route is required. Keep explicit minimum eras;
            # a maximum expiry is never evidence of a minimum unlock.
            required_tiers = [tiers[node] for node in recipe['research_nodes']]
            eras = {max([*eras, *required_tiers])}
            evidence.append('Required research: ' + ', '.join(recipe['research_nodes']))
        elif recipe.get('research_status') == 'basic':
            eras = {0}
            evidence = ['Explicit basic recipe; existing map/mode and maximum-era gates remain.']
        recipe['unlock_eras'] = sorted(eras)
        recipe['era_sort'] = min(eras, default=99)
        recipe['era_status'] = 'multiple' if len(eras) > 1 else 'known' if eras else 'unknown'
        recipe['era_label'] = (' / '.join(f'{n}: {ERA_NAMES[n]}' for n in sorted(eras))
                               if eras else 'Unknown / context dependent')
        recipe['era_basis'] = '; '.join(evidence) or 'No explicit minimum era or mapped unlock research tier extracted; maximum era is not an unlock.'
    records.sort(key=lambda r: (r['era_sort'], r['name'].casefold(), r['id']))


def add_processors(files, add, records):
    path = 'code/modules/1713/production.dm'
    source = files[path]

    def body(proc):
        start = source.index(proc)
        end = source.find('\n/obj/', start + len(proc))
        return source[start:end if end != -1 else len(source)], source[:start].count('\n') + 1

    saw, saw_line = body('/obj/structure/sawmill/proc/produce(')
    primitive, primitive_line = body('/obj/structure/sawmill/proc/cut_primitive_log(')
    finish, _ = body('/obj/structure/sawmill/proc/finish_work(')
    attack, _ = body('/obj/structure/sawmill/attackby(')
    yields = re.findall(r'current_work = new P\(null, W.amount \* (\d+), FALSE\)', saw)
    finish_contract = (
        'give_exp',
        'var/half = ceil(plank_amount / 2)',
        'clamp(half + rand(1, half), half, plank_amount)',
        'plank_amount = reduced_amount',
        'new current_work.type(output_site, min(remaining, stack_limit), FALSE)',
    )
    if yields != ['10', '12', '4'] or not all(part in finish for part in finish_contract) or '/obj/item/stack/material/woodplank' not in attack:
        raise ValueError('Sawmill source contract changed; review atlas quantities and conditions')
    if 'new(site, 1, FALSE)' not in primitive or 'flint_blade_uses--' not in primitive or 'cut_primitive_logs(W, H)' not in attack:
        raise ValueError('Primitive sawmill source contract changed; review atlas quantities and conditions')
    bark_outputs = re.findall(r'new /obj/item/stack/bark\(site, (\d+)\)', primitive)
    if bark_outputs != ['1']:
        raise ValueError('Primitive sawmill bark yield changed; review atlas quantities')
    for required in ('!H.in_mood()', '!anchored', 'istype(src, /obj/structure/sawmill/powered) && powered == FALSE', 'if (current_work)', 'if (do_after(H, work_time_amount, src.loc))'):
        if required not in saw:
            raise ValueError('Sawmill source contract changed; review atlas conditions')
    for suffix, name, amount in [('', 'Primitive sawmill', '1'), ('/large', 'Large sawmill', yields[0]), ('/powered', 'Powered sawmill', yields[1])]:
        station = '/obj/structure/sawmill' + suffix
        conditions = 'Anchored, idle sawmill; actor in mood; complete the action. Nominal yield per log; skill failure can reduce output. Interrupting can lose inputs. Time depends on stack size, crafting and dexterity.'
        if not suffix:
            conditions = 'Anchored, idle primitive mill; held ordinary log and installed sharpened flint blade required. One log yields one plank and one bark in 20 deciseconds at strength coefficient 1. Each blade cuts 20 logs. Keeps cutting the held stack one log at a time until it runs out, the blade breaks or the worker stops. Interruption or saving cancels work without consuming a log or blade use.'
        if suffix == '/powered':
            conditions += ' Requires cable power (powerneeded = 1).'
        outputs = [('/obj/item/stack/material/woodplank', amount + (' nominal' if suffix else ''))]
        if not suffix:
            outputs.append(('/obj/item/stack/bark', bark_outputs[0]))
        add(name + ': logs to planks', 'Processor', [('/obj/item/stack/material/wood', 1)], outputs, path, primitive_line if not suffix else saw_line, conditions)
        records[-1].update(processor='sawmill', processor_name='Sawmills', station=station)
    mill, line = body('/obj/structure/mill/attackby(')
    mill_finish, _ = body('/obj/structure/mill/proc/finish_work(')
    mill_work, _ = body('/obj/structure/mill/proc/produce(')
    pairs = re.findall(r'istype\(W,\s*(/obj/[^)]+)\)\)\s*\n\s*produce\(W, H, (/obj/[^)]+)\)', mill)
    if len(pairs) != 4 or 'new current_work.type(src.loc)' not in mill_finish or 'current_work = new P(null)' not in mill_work:
        raise ValueError('Grain mill source contract changed; review atlas conversions')
    for required in ('!anchored', 'H.stats["stamina"][2]*0.1', '!H.in_mood()', 'while (complete_percent<100)', 'schedule_large_mill_finish(batch_id)'):
        if required not in mill_work:
            raise ValueError('Grain mill source contract changed; review atlas conditions')
    mill_schedule, _ = body('/obj/structure/mill/proc/schedule_large_mill_finish(')
    if 'spawn(30+rand(1,30))' not in mill_schedule:
        raise ValueError('Large grain mill timing changed; review atlas conditions')
    for feed, product in pairs:
        for suffix, name in [('', 'Manual grain mill'), ('/large', 'Large grain mill')]:
            conditions = 'Anchored mill; one whole grain item becomes one fresh product item (not equal reagent volume). '
            conditions += ('Automatic 31-60 tick wait; idle mill.' if suffix else 'Manual work to 100%; actor mood and at least 10% stamina; interrupted progress can be resumed or helped.')
            add(name + ': ' + feed.rsplit('/', 1)[1], 'Processor', [(feed, 1)], [(product, 1)], path, line, conditions)
            records[-1].update(processor='grain_mill', processor_name='Grain mills', station='/obj/structure/mill' + suffix)


def add_intestine_casings(files, add, records):
    path = 'code/modules/1713/animal_harvest.dm'
    anchor = '/obj/item/weapon/reagent_containers/food/snacks/meat/offal/intestines/attackby('
    source = files.get(path, '')
    if anchor not in source:
        return
    block = source[source.index(anchor):source.index('// One bounded stack per carcass.')]
    for contract in ('user.a_intent != I_GRAB', 'map.ordinal_age < 1',
                     'qdel(src)', 'new /obj/item/stack/sausagecasing(site, 1)',
                     'can_cut_preserved_meat()', 'R.id != "protein"'):
        if contract not in block:
            raise ValueError('Intestine casing contract changed: ' + contract)
    add('Prepare intestine casing', 'Hand crafting',
        [('/obj/item/weapon/reagent_containers/food/snacks/meat/offal/intestines', 1)],
        [('/obj/item/stack/sausagecasing', 1)], path,
        source[:source.index(anchor)].count('\n') + 1,
        'Held knife, grab intent, Bronze Age onward; whole fresh uncooked intestines '
        'held or on your tile. Refuses bitten, spoiled, irradiated, above-ambient germ-contaminated '
        'or chemically modified food. One portion is consumed per casing; no transplant use.')
    records[-1].update(min_era=1, interaction=True)


def add_organ_uses(files, add, records):
    """Specimen preservation and catgut from code/modules/organs/organ_uses.dm (issue 5126)."""
    path = 'code/modules/organs/organ_uses.dm'
    source = files.get(path, '')
    preserve = '/obj/structure/table/wood/anatomy/proc/preserve_specimen('
    catgut = '/obj/item/stack/sausagecasing/attack_self('
    if preserve not in source or catgut not in source:
        return
    for contract in ('qdel(organ_item)\n\tqdel(J)', '#define SPECIMEN_FLUID 10', 'new(get_turf(user), 2, FALSE)'):
        if contract not in source:
            raise ValueError('Organ use contract changed: ' + contract)
    line = source[:source.index(preserve)].count('\n') + 1
    for organ in ('heart', 'liver', 'kidneys', 'lungs', 'brain', 'intestines'):
        add('Preserve animal ' + organ + ' specimen', 'Processor',
            [('/obj/item/weapon/reagent_containers/food/snacks/meat/offal/' + organ, 1),
             ('/obj/item/weapon/reagent_containers/glass/preserve_jar', 1)],
            [('/obj/item/organ_specimen', 1)], path, line,
            'At an anatomy table: the whole raw organ in hand, an open preserve jar holding at least '
            '10 units of spirits or vinegar in the other hand; 10 second wait. Rotten, cooked or bitten '
            'organs are refused. The specimen is no longer food and can be recorded three times as a '
            'Medicine find while it sits on an anatomy table.')
        records[-1].update(processor='anatomy_table', processor_name='Anatomy table',
                           station='/obj/structure/table/wood/anatomy')
    add('Twist catgut', 'Hand crafting', [('/obj/item/stack/sausagecasing', 1)],
        [('/obj/item/stack/catgut', 2)], path,
        source[:source.index(catgut)].count('\n') + 1,
        'Use a sausage casing in hand. Catgut clamps bleeders and mends torn veins in surgery.')
    records[-1].update(interaction=True)


def add_plastics(files, add, records):
    # Minimal detached catalog fixtures do not contain the plastics module.
    if 'code/modules/1713/plastic_molding.dm' not in files:
        return
    bakelizer = 'code/modules/1713/modern_items.dm'
    settings = 'code/modules/1713/resin_laminate.dm'
    synthetic = 'code/modules/1713/synthetic_rubber.dm'
    lab = 'code/modules/reagents/laboratory.dm'
    pellets = '/obj/item/stack/polymer_pellets'
    bulk = 'volume -= bakelizer_petroleum_cost()'
    lab_source = files[lab]
    table = lab_source.partition('/obj/structure/reaction_bench/proc/laboratory_product_recipes()')[2].partition('\n/')[0]
    finish = lab_source.partition('/obj/structure/reaction_bench/proc/finish_laboratory_product(product)')[2].partition('\n/')[0]
    pellet_payment = (
        'var/is_pellets = product == "polyethylene_pellets" || product == "polypropylene_pellets"\n'
        '\tfor(var/id in inputs)\n'
        '\t\tvar/removed = holder.remove_reagent(id, inputs[id], is_pellets)\n'
        '\t\tif(is_pellets && !removed)\n\t\t\treturn FALSE'
    )
    start = files[bakelizer].index('/obj/structure/bakelizer/proc/bakelizer_refine_batch()')
    batch = files[bakelizer][start:].split('/obj/structure/bakelizer/proc/queue_refine(', 1)[0]
    petrol_cost = 'return (setting == "synthetic_rubber" && early_rubber) ? 10 : 5'
    if (bulk not in batch or petrol_cost not in files[synthetic]
            or 'polymer_pellets += 1' not in files[settings]
            or pellet_payment not in finish or 'var/list/inputs = recipe[3]' not in finish
            or 'var/path = recipe[2]\n\tif(ispath(path, /obj/item/stack))\n\t\tnew path(loc, 1)' not in finish):
        raise ValueError('Industrial plastics source contract changed; review pellet costs and yields')
    add('Bakelizer: polymerize petroleum into thermoplastic pellets', 'Processor',
        [('petroleum', 5)], [(pellets, 1)], bakelizer,
        files[bakelizer][:files[bakelizer].index(bulk, start)].count('\n') + 1,
        'Cable power; choose thermoplastic pellets after learning Industrial Plastics (WW2). Each batch takes 60 seconds. Use Remove Plastic to collect the pellets.')
    records[-1].update(processor='industrial_plastics', processor_name='Bakelizer',
                      station='/obj/structure/bakelizer')
    for reagent in ('polyethylene', 'polypropylene'):
        row = re.search(rf'^\t+"{reagent}_pellets" = list\("[^"\n]+", {pellets}, list\("{reagent}" = 4\)\),?$',
                        table, re.M)
        if not row:
            raise ValueError(f'Industrial plastics source contract changed; review {reagent} pellet recipe')
        add(f'Reaction bench: granulate {reagent}', 'Processor',
            [(reagent, 4)], [(pellets, 1)], lab,
            lab_source[:lab_source.index(row[0])].count('\n') + 1,
            'In a secured bench beaker; learn Industrial Plastics (WW2). Only the selected purified polymer is spent.')
        records[-1].update(processor='industrial_plastics', processor_name='Laboratory reaction bench',
                          station='/obj/structure/reaction_bench')


def add_kerosene(files, add, records):
    path = 'code/modules/1713/modern_items.dm'
    source = files.get(path, '')
    anchor = '/obj/structure/refinery/proc/refine_petroleum_batch('
    if anchor not in source:
        return
    batch = source.split(anchor, 1)[1].split('/obj/structure/refinery/proc/refine()', 1)[0]
    if ('if (product == "gasoline" || product == "kerosene")\n\t\trate = 0.8' not in batch
            or 'min(10, volume) * rate' not in batch):
        raise ValueError('Kerosene refinery source contract changed; review quantities')
    add('Refine crude petroleum into kerosene', 'Processor', [('petroleum', 10)],
        [('kerosene', 8)], path, source[:source.index(anchor)].count('\n') + 1,
        'Cable power and a petroleum refinery (Combustion Engine). Fit a collection barrel, '
        'feed crude petroleum, and select Kerosene under Set Output. Each full 60-second batch '
        'converts 10 units into 8; the feed spent is limited by the room in the barrel. '
        'Use a container of kerosene on a wick lantern to refuel it.')
    records[-1].update(processor='petroleum_refinery', processor_name='Petroleum refinery',
                      station='/obj/structure/refinery')
