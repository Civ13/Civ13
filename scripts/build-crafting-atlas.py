"""Generate current-source recipes and genuine isolated BYOND icon previews."""
from pathlib import Path
import subprocess, re, json, hashlib, argparse, sys
from atlas.catalog_metadata import add_kerosene, add_plastics, add_processors, add_tablet_press, annotate_eras, add_intestine_casings, add_organ_uses
from atlas.tanning import add_tanning
from atlas.rope_making import add_rope_making
from atlas.dressmaking import add_dressmaking
from atlas.woodworking import add_woodworking, reviewed_source_revision
from atlas.variants import consolidate_variants, game_recipes
from atlas.families import annotate_families
from atlas.research_coverage import annotate_research
from atlas.titles import display_titles
from atlas.facts import resource_facts
from atlas.entities import entity_resources
from atlas.admin_only import admin_only_types, check_magic, check_public, covers, hidden_reactions, hidden_reagent_ids, without_mentions
from atlas.interactions import add_interactions


def catalog_text(game):
    """Compact JSON with one acquisition, recipe or resource entry per line.

    The game reads it with json_decode, so the layout is free; one entry per line
    lets git merge PRs that add recipes in different places instead of
    conflicting on a single 4 MB line. Line ends must reach the compiler as LF
    (.gitattributes): the game takes seconds to read this file with CRLF."""
    def compact(value):
        return json.dumps(value,separators=(',',':'),ensure_ascii=True)
    parts=[]
    for key,value in game.items():
        if isinstance(value,dict) and value:
            body=',\n'.join(compact(k)+':'+compact(v) for k,v in value.items())
            parts.append(compact(key)+':{\n'+body+'\n}')
        elif isinstance(value,list) and value:
            parts.append(compact(key)+':[\n'+',\n'.join(compact(v) for v in value)+'\n]')
        else:
            parts.append(compact(key)+':'+compact(value))
    return '{\n'+',\n'.join(parts)+'}\n'

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path, default=ROOT/'data/atlas-preview')
parser.add_argument('--byond-bin', type=Path)
parser.add_argument('--byond-archive', type=Path)
parser.add_argument('--legacy-fixture-5161681', action='store_true')
parser.add_argument('--catalog-only', action='store_true')
parser.add_argument('--game-catalog', type=Path)
parser.add_argument('--check-game-catalog', type=Path)
options=parser.parse_args()
OUT=options.output.resolve()
def git(*args):
    return subprocess.check_output(['git','-C',str(ROOT),*args])
SHA=git('rev-parse','HEAD').decode().strip()
paths=git('ls-files','-z').decode().split('\0')
files={p:(ROOT/p).read_text(encoding='utf-8',errors='replace') for p in paths if p and (p.endswith('.dm') or p.startswith('config/crafting/') or p=='civ13.dme')}
casting_path='code/game/objects/structures/blacksmithing/sand_casting.dm'
sand_castings={m[1]:(m[2],m[3],m[4],int(m[5]),int(m[6]),int(m[7]),m[8] or 'null',files[casting_path][:m.start()].count('\n')+1,int(m[9] or 1)) for m in re.finditer(
    r'"([^"]+)" = list\("pattern" = "([^"]+)", "result" = (/\w[\w/]+), "metal" = "([\w ]+)", "units" = (\d+), "sand" = (\d+), "cool" = (\d+), "recipe" = (?:null|"(\w+)")(?:, "count" = (\d+))?\)',files.get(casting_path,''))}
def uncomment(s):
    s=re.sub(r'/\*.*?\*/',lambda m:'\n'*m[0].count('\n'),s,flags=re.S)
    return '\n'.join(re.sub(r'//.*','',x) for x in s.splitlines())
def label(s):
    if s.startswith('/obj/item/weapon/clay/mold/') and s.endswith('/fired/sandstone'):
        shape=s.removeprefix('/obj/item/weapon/clay/mold/').split('/')[0]
        return 'sandstone '+('ingot' if shape=='fired' else shape)+' mold'
    if s.rstrip('/') == '/obj/structure/oven/fireplace':
        return 'campfire'
    if s.rstrip('/') == '/obj/structure/furnace/kiln/stone/campfire':
        return 'campfire-built stone kiln'
    if s.rstrip('/') == '/obj/structure/grinder/constructed':
        return 'wood grinder'
    if s.rstrip('/') == '/obj/structure/chem_master/tablet_press/constructed':
        return 'tablet press'
    if s.rstrip('/') in ('/material/wood/soft', '/material/woodplank', '/obj/item/stack/material/woodplank'):
        return 'finished planks'
    if s.rstrip('/') == '/obj/structure/bed/chair/modular':
        return 'crafted chair'
    if s.rstrip('/') == '/obj/structure/bed/wood/modular':
        return 'crafted bed'
    if s.rstrip('/') == '/obj/structure/filingcabinet/chestdrawer/wood':
        return 'wooden document drawers'
    if s.rstrip('/') in ('/obj/item/weapon/bedroll/cloth', '/obj/structure/bed/bedroll/cloth'):
        return 'cloth bedroll'
    if s.startswith('/obj/item/weapon/casting_pattern/'):
        return s.rstrip('/').split('/')[-1].replace('_',' ')+' pattern'
    if s.rstrip('/') == '/obj/structure/anvil/cast':
        return 'cast iron anvil'
    if s.rstrip('/') == '/obj/structure/oven/woodstove/cast':
        return 'cast iron stove'
    if s.rstrip('/') == '/obj/item/stack/pipe_lengths':
        return 'cast iron pipes'
    if s.rstrip('/') == '/obj/structure/steel_works/cupola':
        return 'cupola furnace'
    # This item type's DM name is sand; the similarly named glass material is distinct.
    if s.rstrip('/') == '/obj/item/stack/ore/glass':return 'sand'
    if s == 'category:hard_material':return 'any hard material'
    return s.rstrip('/').split('/')[-1].replace('_',' ')
material_stacks={}
material_aliases={}
processing_materials={}
material_source=uncomment(files.get('code/modules/materials/materials.dm',''))
for match in re.finditer(r'^(/material/[^\s(]+)\s*\n((?:\t[^\n]*\n|\n)*)',material_source,re.M):
    typepath,body=match.groups()
    stack=re.search(r'\bstack_type\s*=\s*(/[^\s]+)',body)
    name=re.search(r'\bname\s*=\s*"([^"]+)"',body)
    processing=re.search(r'\bprocessing_only\s*=\s*(TRUE|FALSE)',body)
    if processing:processing_materials[typepath]=processing[1]=='TRUE'
    if stack:
        material_stacks[typepath]=stack[1]
        material_aliases[stack[1]]=typepath
        if name:material_aliases['/material/'+name[1]]=typepath
def material_stack(typepath):
    parent=typepath
    while parent.startswith('/material/'):
        if parent in material_stacks:return material_stacks[parent]
        parent=parent.rsplit('/',1)[0]
    return '/obj/item/stack/material/'+typepath.removeprefix('/material/')
def canon(s):
    if s.startswith('material:'):s='/material/'+s.split(':',1)[1]
    s=s.strip().strip('"').rstrip('/')
    if s.startswith('reagent:'):return s.removeprefix('reagent:')
    if s.startswith('material:'):s='/material/'+s.removeprefix('material:')
    if s in material_aliases:return material_aliases[s]
    if s.startswith('/obj/item/stack/material/'):
        return '/material/'+s.split('/obj/item/stack/material/')[1]
    return s

def processing_only_material(typepath):
    typepath=canon(typepath)
    while typepath.startswith('/material/'):
        if typepath in processing_materials:return processing_materials[typepath]
        typepath=typepath.rsplit('/',1)[0]
    return False
joinery=json.loads((ROOT/"config/crafting/furniture_joinery.json").read_text())
craft_needs=json.loads((ROOT/"config/craft_needs.json").read_text())
# Hafted tools also use up a wood handle; the title lists live in craft_needs.dm.
_handle_src=(ROOT/"code/game/objects/items/stacks/craft_needs.dm").read_text()
def _handle_list(name):
    m=re.search(r'^var/global/list/'+name+r' = list\(([^\n]*)\)$',_handle_src,re.M)
    if not m:raise ValueError('Crafting handle list missing: '+name)
    return re.findall(r'"([^"]+)"',m[1])
handle_words,handle_titles,handle_exclusions=(_handle_list(n) for n in ('crafting_handle_title_words','crafting_handle_titles','crafting_handle_title_exclusions'))
def needs_handle(title):
    if any(w in title for w in handle_exclusions):return False
    return title in handle_titles or any(w in title for w in handle_words)
records=[]; issues=[]; occurrence=[]
def add(name,kind,inputs,outputs,path,line,conditions='',raw='',wool_substitute=True):
    for typepath,_ in outputs:
        if typepath.startswith(('/obj/item/weapon/lifting_weight', '/obj/structure/treadwheel', '/obj/item/weapon/skipping_rope')):
            modern=typepath in ('/obj/item/weapon/lifting_weight/barbell', '/obj/structure/treadwheel/treadmill')
            skill=105 if modern else 0 if typepath in ('/obj/item/weapon/lifting_weight', '/obj/item/weapon/skipping_rope') else 30
            if skill:conditions+=f' Crafting skill {skill}.'
            if modern:conditions+=' Minimum era Modern (ordinal 8).'
        if typepath.startswith(('/obj/structure/telecom', '/obj/item/tv_camera')) or typepath == '/obj/item/weapon/telephone/landline':
            skill=100 if typepath.endswith('/landline') else 160 if typepath.startswith('/obj/item/tv_camera') or typepath in ('/obj/structure/telecom/tv','/obj/structure/telecom/station/tv','/obj/structure/telecom/terminal') else 105
            era='1903 (ordinal 5)' if typepath in ('/obj/structure/telecom','/obj/structure/telecom/station','/obj/structure/telecom/antenna') else '1969 (ordinal 7)' if typepath.startswith('/obj/item/tv_camera') or typepath in ('/obj/structure/telecom/tv','/obj/structure/telecom/station/tv') else 'Modern (ordinal 8)'
            conditions+=f' Minimum era {era}; native crafting skill {skill}; completed research node required at construction.'
    inputs=[{'id':canon(a),'name':label(a),'quantity':str(b)} for a,b in inputs]
    if wool_substitute and any(i['id'] == '/material/cloth' for i in inputs):
        conditions += ' Woolcloth sheets also accepted.'
    outputs=[{'id':canon(a),'name':label(a),'quantity':str(b)} for a,b in outputs]
    records.append(dict(id='r'+str(len(records)),name=name,kind=kind,inputs=inputs,outputs=outputs,file=path,line=line,conditions=conditions,raw=raw))
# Where a reaction runs: most happen in any container; the reaction bench offers
# a chosen list, and a few react only on the bench (some only while heated).
reaction_sites={path:'bench' for path in re.findall(r'/datum/chemical_reaction/\w+',(re.search(r'^/proc/controlled_reaction_paths\(\)\n\treturn list\(([^\n]+)\)',files.get('code/modules/reagents/laboratory.dm',''),re.M) or ['',''])[1])}
for s in files.values():
    for m in re.finditer(r'^(/datum/chemical_reaction/\w+)/can_happen\([^\n]*\n((?:[\t ][^\n]*\n|\n)*)',s,re.M):
        gate=re.search(r'controlled_reaction_site\(holder(, TRUE)?\)',m[2])
        if gate:reaction_sites[m[1]]='bench_heated' if gate[1] else 'bench_only'
for p,s in files.items():
    if p.startswith('config/crafting/'):
        for ln,row in enumerate(s.splitlines(),1):
            if row.startswith('FACTORY: '):
                cols=[c.strip() for c in row[len('FACTORY: '):].split('|')]
                if len(cols)!=7: issues.append(dict(file=p,line=ln,reason='Expected 7 factory fields',raw=row));continue
                n,b,c,ins,t,tier,node=cols
                ingredients=[tuple(e.split('=',1)) for e in ins.split(';') if '=' in e]
                molding = any(item == '/obj/item/stack/polymer_pellets' for item, _ in ingredients)
                if molding:
                    conditions = f'Plastics molding machine only; research node {node}; {int(t)/10:g} s per powered cycle.'
                else:
                    conditions = f'Fabricator tier {tier} or higher; research node {node}; {int(t)/10:g} s per cycle at tier 1, needs cable power.'
                if any(item.startswith('reagent:') for item, _ in ingredients):
                    conditions += ' Liquids fill its tank from a pumped pipe network or poured by hand.'
                add(n,'Factory fabricator',ingredients,[(b,c)],p,ln,conditions,row)
                continue
            if 'RECIPE: ' not in row or '//' in row: continue
            cols=row.split('RECIPE: ',1)[1].strip().split(',')
            if len(cols)!=13: issues.append(dict(file=p,line=ln,reason='Expected 13 fields',raw=row));continue
            a,n,b,c,t,one,floor,category,ind,mil,med,age,mat=cols
            if processing_only_material(a):continue
            ingredients=[(a,c)]
            joint=joinery.get(n)
            tool_notes=''
            if b.endswith('/fired/sandstone') and b.startswith('/obj/item/weapon/clay/mold/'):
                tool_notes+=' Chisel + hammer/mallet equipped/at feet; reused/rechecked. Ready without firing. From fired clay blacksmith pot/jug to anvil.'
            if b == '/obj/structure/grinder/constructed':
                tool_notes += ' Scaled base time; circuits: crafting coefficient >= 2.2, nominal copper+iron. Need full listed amount. No dismantling/refund.'
            if b == '/obj/structure/chem_master/tablet_press/constructed':
                tool_notes += ' Outside Persistence: year after 1843. Scaled base time. Full 20 required; Production debit 18. Buffer-only carbonate+aspirin; no salvage.'
            if b == '/obj/item/stack/wooden_dowels' or n.startswith('joinery: '):
                if not joint or joint['result_type']!=b or joint['stock_cost']!=int(c) or material_stack(canon(a))!=joint['stock_type']:
                    raise ValueError('Joinery recipe contract drift: '+n)
                if joint['component_type']:
                    ingredients.append((joint['component_type'],joint['component_cost']))
                if joint.get('base_type'):
                    ingredients.append((joint['base_type'],1))
                roles={'chisel':'chisel','hammer':'hammer/mallet','shaping':'sharpened flint or sharp knife harder than plank; knife wear 0.25'}
                tool_notes=' Tools equipped or at your feet: '+' and '.join(roles[role] for role in joint['tools'])+'.'
                if joint['component_type']:tool_notes+=' Hold dowels in the other hand.'
                tool_notes+=' Tools reused; checked at end.'
            if needs_handle(n):
                ingredients.append(('/obj/item/weapon/material/handle',1))
                tool_notes+=' Uses up one wood handle held or worn; its wood sets durability and speed.'
            if b == '/obj/item/weapon/material/handle':
                tool_notes+={'wood handle':' Tools built on it: the usual durability and speed.','plank handle':' Tools built on it last 35% longer and work 35% faster.','reinforced handle':' Tools built on it last 50% longer at the usual speed.','plastic handle':' Tools built on it last 40% longer and work 40% faster.'}.get(n,'')
            if any(row[1] == b and row[6] == mat for row in sand_castings.values()):
                tool_notes += ' Outside Persistence only: there it has to be cast in sand.'
            need=craft_needs.get(canon(b))
            if need:
                ingredients+=[(stack,amount) for stack,amount in need['inputs'].items()]
                if need['tools']:tool_notes+=' Tools in reach, reused: '+' and '.join(need['tools'])+'.'
                if need['inputs']:
                    where = 'held in your hands (one stack per material)' if need.get('hold_inputs') else 'in reach'
                    tool_notes += f' Second materials {where}, paid on completion.'
                if need.get('water'):tool_notes+=f" Takes {need['water']} water from an open container in reach, or none beside running water."
                if need.get('lacing'):tool_notes+=f" Laced with {need['lacing']} sinew, rope or twine."
            add(n,'Material / '+Path(p).stem.replace('material_recipes_',''),ingredients,[(b,1)],p,ln,f'Legacy research I/M/M: {ind}/{mil}/{med}; maximum era ordinal {age}; time {t} deciseconds; category {category}; one per turf {one}; floor {floor}; supplied material {mat}. Research-node and map gates also apply.'+tool_notes,row)
            if need and need.get('metal_parts'):
                # Power tools take metal parts only, so a drive belt is a chain.
                for i in records[-1]['inputs']:
                    if i['id'].startswith('/obj/item/machine_part/'):
                        i['name']='metal drive chain' if i['id'].startswith('/obj/item/machine_part/belt') else 'metal '+i['name']

def splitargs(s):
    out=[];start=0;depth=0;quoted=False
    for i,c in enumerate(s):
        if c=='"' and (i==0 or s[i-1]!='\\'): quoted=not quoted
        if not quoted:
            if c=='(':depth+=1
            elif c==')':depth-=1
            elif c==',' and depth==0:out.append(s[start:i].strip());start=i+1
    out.append(s[start:].strip());return out
def lists(s,key):
    m=re.search(r'\b'+key+r'\s*=\s*list\(',s)
    if not m:return []
    i=m.end();j=i;depth=1;quote=False
    while j<len(s) and depth:
        c=s[j]
        if c=='"' and s[j-1]!='\\':quote=not quote
        if not quote:
            if c=='(':depth+=1
            elif c==')':depth-=1
        j+=1
    pairs=[]
    for arg in splitargs(s[i:j-1]):
        m=re.match(r'("[^"]+"|/[\w/]+)\s*(?:=\s*(.*))?$',arg,re.S)
        if m:pairs.append((m[1].strip('"'),m[2] or '1'))
    return pairs
for p,raw in files.items():
    if not p.endswith('.dm'):continue
    s=uncomment(raw)
    for m in re.finditer(r'^\s*"([^"]+)"\s*=\s*list\(([^\n]+)\)',s,re.M):
        args=splitargs(m[2])
        if p.endswith('blacksmithing_recipes.dm') and len(args)==9 and args[-1].startswith('/obj/'):
            # These are alternative feedstock costs, not a cumulative bill of materials.
            for material,cost in zip(['steel','iron','bronze','kevlar'],args[4:8]):
                if cost!='0':
                    # blackpowder_part_machine_parts(): the lock's mainspring, from what the smith has within reach.
                    spring=args[-1]=='/obj/item/blackpowder_part/mechanism'
                    add(m[1]+' ['+material+']','Anvil', [('/material/'+material,cost)]+([('/obj/item/machine_part/spring',1)] if spring else []),[(args[-1],1)],p,s[:m.start()].count('\n')+1,f'Era ordinals {args[2]} through {args[3]}; category {args[1]}; alternative {material} route, not all feedstocks together; anvil material/category/job gates apply. Mold alloy substitutions have separate runtime multipliers.'+(' Also uses up one metal spring held, worn or at your feet.' if spring else ''),m[0])
                    if spring:
                        for i in records[-1]['inputs']:
                            if i['id'].startswith('/obj/item/machine_part/'):i['name']='metal '+i['name']
    declarations=list(re.finditer(r'^(/datum/chemical_reaction[^\s(]*)\s*$',s,re.M))
    for ix,m in enumerate(declarations):
        end=declarations[ix+1].start() if ix+1<len(declarations) else len(s)
        body=s[m.end():end]
        # Restrict assignments to declaration body before the next top-level proc/type.
        body=re.split(r'^\S',body,maxsplit=1,flags=re.M)[0]
        inp=lists(body,'required_reagents')
        result=re.search(r'^\s*result\s*=\s*"([^"]+)"',body,re.M)
        resultpath=re.search(r'^\s*result\s*=\s*(/[^\s]+)',body,re.M)
        if not inp:continue
        output=result[1] if result else resultpath[1] if resultpath else None
        if output in ('','null') or not output:
            issues.append(dict(file=p,line=s[:m.start()].count('\n')+1,reason='Reaction has custom/inherited products; inspect callback',raw=m[1]));continue
        name=re.search(r'^\s*name\s*=\s*"([^"]+)"',body,re.M)
        qty=re.search(r'^\s*result_amount\s*=\s*([^\n]+)',body,re.M)
        catalysts=lists(body,'catalysts'); inhibitors=lists(body,'inhibitors')
        conditions=f'Catalysts: {catalysts}; inhibitors: {inhibitors}; additional can_happen/process callbacks may apply.'
        add(name[1] if name else label(m[1]),'Chemistry',inp,[(output,qty[1] if qty else 'inherited')],p,s[:m.start()].count('\n')+1,conditions,body.strip())
        if m[1] in reaction_sites:records[-1]['site']=reaction_sites[m[1]]
    # Direct static stack recipes outside configuration lists.
    for m in re.finditer(r'new\s*/datum/stack_recipe\s*\(',s):
        start=m.end();i=start;depth=1;quote=False
        while i<len(s) and depth:
            c=s[i]
            if c=='"' and s[i-1]!='\\':quote=not quote
            if not quote:
                if c=='(':depth+=1
                elif c==')':depth-=1
            i+=1
        args=splitargs(s[start:i-1])
        if len(args)>=3 and args[0].startswith('"') and args[1].startswith('/'):
            prior=s[:m.start()];decls=re.findall(r'^(/[^\s(]+)',prior,re.M);owner=decls[-1] if decls else 'runtime material'
            # A receiver proc is not a material type. Keep polymorphic input
            # requirements symbolic instead of exporting an invalid DM typepath.
            if owner == '/material/proc/generate_recipes_civs':
                owner = 'category:hard_material'
            elif '/proc/' in owner or '/verb/' in owner:
                raise ValueError(f'Dynamic stack receiver requires explicit input mapping: {p}: {owner}')
            # "[display_name] fork": any sufficiently hard material, named by the material at runtime.
            add(re.sub(r'^\[display_name\] ','',args[0].strip('"')),'Native stack',[(owner,'1' if args[2]=='TRUE' else args[2])],[(args[1],1)],p,prior.count('\n')+1,'Receiver/context dependent; named constructor arguments retained in source.',s[m.start():i])
    for m in re.finditer(r'(/obj/[\w/]+)\s*=\s*(/obj/[\w/]+)',s):
        if p.endswith('/pot.dm'):
            add('Boil '+label(m[1]),'Cooking',[(m[1],1)],[ (m[2],1)],p,s[:m.start()].count('\n')+1,'Boiling water and pot/stove conditions apply.',m[0])
    # Every lexical production site stays searchable, not an asserted recipe edge.
    for ln,row in enumerate(s.splitlines(),1):
        if re.search(r'\bnew\s*/obj/|\bnew\s+/obj/|\.add_reagent\(|\bnew\s+(?:result|resultpath|path|product)',row):
            occurrence.append(dict(file=p,line=ln,text=row.strip()))

nodes=files.get('code/modules/research_tree/research_node.dm','')
sprite_variants={}
sprite_variants['/obj/item/stack/wooden_dowels']=dict(type='/obj/item/stack/wooden_dowels',name='wooden dowel set')
sprite_variants['/obj/item/weapon/stool/wood']=dict(type='/obj/item/weapon/stool/wood',name='wooden stool')
sprite_variants['/obj/structure/table/rack/shelf/wooden']=dict(type='/obj/structure/table/rack/shelf/wooden',name='wooden shelf')
assembly_path='code/modules/1713/gunsmithing/blackpowder_assembly.dm'
assembly=uncomment(files.get(assembly_path,''))
if assembly:
    contracts=json.loads((ROOT/'scripts/atlas/procedural-contracts.json').read_text())
    for path,digest in contracts.items():
        current=hashlib.sha256((ROOT/path).read_bytes().replace(b'\r\n',b'\n')).hexdigest()
        if current!=digest:
            raise SystemExit('Procedural source changed: review atlas assembly/preparation extraction and update scripts/atlas/procedural-contracts.json: '+path)
    mechanism='/obj/item/blackpowder_part/mechanism'
    for match in re.finditer(r'^(/obj/item/blackpowder_part/[^\s(]+)\s*\n((?:\t[^\n]*\n|\n)*)',assembly,re.M):
        item,body=match.groups()
        name=re.search(r'\bname\s*=\s*"([^"]+)"',body)
        if name:
            sprite_variants[item]=dict(type=item,name=name[1])
    loaded=mechanism+'#flint_loaded'
    sprite_variants[loaded]=dict(type=mechanism,state='flintlock_mechanism',name='flint-loaded mechanism')
    # Preserve stateful prerequisites as separate graph nodes. Loading flint does
    # not change the mechanism sprite in production, but does change eligibility.
    if 'has_flint = TRUE' in assembly and 'if (!F.sharpened)' in assembly:
        add('Load sharpened flint into mechanism','Flintlock assembly',[(mechanism,1),('/obj/item/weapon/flint/sharpened',1)],[(loaded,1)],assembly_path,assembly[:assembly.index('/obj/item/blackpowder_part/mechanism/assemble')].count('\n')+1,'Sharpened flint required; gunsmithing research; era 3-4 (later eras too on persistent worlds); 20 ticks; held active input, nearby/held target, action rechecks.', 'has_flint = TRUE after consuming sharpened flint')
    else:
        issues.append(dict(file=assembly_path,line=1,reason='Flint-loading source contract changed; inspect assembly callback',raw='mechanism assembly'))
    for match in re.finditer(r'^(/obj/item/blackpowder_part/stock/[^\s(]+)\s*\n((?:\t[^\n]*\n|\n)*)',assembly,re.M):
        stock,body=match.groups()
        barrel=re.search(r'\bbarrel_type\s*=\s*(/[^\s]+)',body)
        gun=re.search(r'\bgun_type\s*=\s*(/[^\s]+)',body)
        state=re.search(r'\bbarreled_icon\s*=\s*"([^"]+)"',body)
        if not (barrel and gun and state):continue
        partial=stock+'#barrel_attached'
        sprite_variants[partial]=dict(type=stock,state=state[1],name=label(stock)+' stock with barrel')
        line=assembly[:match.start()].count('\n')+1
        gate='Gunsmithing research; era 3-4 (later eras too on persistent worlds); held active input and nearby/held target; matching barrel and loaded mechanism required; production action rechecks; pistol 20 ticks, musket 30 ticks per attachment.'
        add('Attach '+label(stock)+' barrel','Flintlock assembly',[(stock,1),(barrel[1],1)],[(partial,1)],assembly_path,line,gate,body)
        # patterns(): the finished guns a stock can be made into, chosen when the mechanism goes on.
        pat=re.search(r'^'+re.escape(stock)+r'/patterns\(\)\s*\n((?:\t[^\n]*\n|\n)*)',assembly,re.M)
        guns=re.findall(r'"([^"]+)"\s*=\s*(/obj/[^\s,)]+)',pat[1]) if pat else []
        if not guns:
            guns=[(label(stock),gun[1])]
        for pattern,gun_path in guns:
            title='Finish Flintlock '+label(stock)+' assembly' if gun_path==gun[1] else 'Finish Flintlock '+label(stock)+' assembly as '+pattern
            add(title,'Flintlock assembly',[(partial,1),(loaded,1)],[(gun_path,1)],assembly_path,line,gate+' Optional component route; legacy direct anvil route remains separate. The smith picks the pattern when fitting the mechanism.',body)
    rock_path='code/game/objects/structures/rocks.dm'
    rock=uncomment(files.get(rock_path,''))
    if 'var/obj/item/weapon/flint/newflint = new/obj/item/weapon/flint' in rock:
        add('Gather flint from rocks','Flintlock preparation',[],[('/obj/item/weapon/flint',1)],rock_path,rock[:rock.index('/obj/structure/wild/rock/attack_hand')].count('\n')+1,'Grab intent; rock flint stock above 0 (five, one back every 30 minutes); 50-tick action. Rock is a source, not consumed.', 'rock attack_hand finite stocked flint')
        records[-1]['inputs']=[dict(id='/obj/structure/wild/rock',name='stocked rock source (not consumed)',quantity='source')]
    if '/obj/item/weapon/flint/proc/sharpen()' in rock and 'icon_state = "sharpened_flint"' in rock:
        add('Sharpen flint against a rock','Flintlock preparation',[('/obj/item/weapon/flint',1)],[('/obj/item/weapon/flint/sharpened',1)],rock_path,rock[:rock.index('/obj/item/weapon/flint/proc/sharpen()')].count('\n')+1,'Use unsharpened flint against a rock; 20% chance per strike; rock is not consumed. State change retains the original flint object; output node denotes sharpened state.', 'flint sharpen() state transition')
bench_path='code/game/objects/structures/blacksmithing/component_workbench.dm'
bench=uncomment(files.get(bench_path,''))
if bench:
    # Finished tool -> head part, from tool_heads.dm's work_tool_head_parts().
    head_parts=dict(re.findall(r'^\t\t\t(/obj/item/[\w/]+) = (/obj/item/weapon/material/part/[\w/]+)',uncomment(files.get('code/game/objects/structures/blacksmithing/tool_heads.dm','')),re.M))
    base_recipes=re.search(r'^/obj/structure/component_workbench/proc/tool_recipes\(\)\n\treturn list\((.*)\)$',bench,re.M)
    for name,result in re.findall(r'"(\w+)"\s*=\s*(/obj/item/[\w/]+)',base_recipes[1] if base_recipes else ''):
        if result not in head_parts:
            issues.append(dict(file=bench_path,line=1,reason='Tool bench recipe has no head part in tool_heads.dm; inspect atlas extraction',raw=name))
            continue
        add('Workbench '+name,'Tool assembly',[(head_parts[result],1),('/obj/item/weapon/material/handle',1)],[(result,1)],bench_path,1,'Tool assembly workbench; usable matching head and handle acquired through native gates; 100 ticks; nearby conscious actor; cancellation retains inputs. Preserves component material, quality and wear. A finished tool of the selected kind can be taken apart on the bench to fit a new handle; the head keeps its metal, quality and wear and the old handle is spent. Hand assembly also works. Stone or bone heads use 1 carried sinew, rope or crude twine.', 'tool_recipes staged guarded finish_assembly')
    # Stone-age heads make their own tool (tool_heads.dm primitive_tool_type) and are lashed on.
    heads_source=uncomment(files.get('code/game/objects/structures/blacksmithing/tool_heads.dm',''))
    for tool_name,head_name,part,tool in (('stone pickaxe','stone or sandstone pickaxe head','/obj/item/weapon/material/part/pickaxe','/obj/item/weapon/material/pickaxe/stone'),('stone hatchet','stone or sandstone hatchet head','/obj/item/weapon/material/part/axehead/hatchet','/obj/item/weapon/material/hatchet/tribal'),('bone pickaxe','bone pickaxe head','/obj/item/weapon/material/part/pickaxe','/obj/item/weapon/material/pickaxe/bone'),('bone shovel','bone shovel head','/obj/item/weapon/material/part/shovel','/obj/item/weapon/material/shovel/bone'),('bone hatchet','bone hatchet head','/obj/item/weapon/material/part/axehead/hatchet','/obj/item/weapon/material/hatchet/tribal/bone')):
        if 'return '+tool+'\n' not in heads_source:
            issues.append(dict(file='code/game/objects/structures/blacksmithing/tool_heads.dm',line=1,reason='Stone-age tool head mapping changed; inspect atlas extraction',raw=tool))
            continue
        add('Lash '+tool_name,'Tool assembly',[(part,1),('/obj/item/weapon/material/handle',1),('/obj/item/stack/material/rope',1)],[(tool,1)],'code/game/objects/structures/blacksmithing/tool_heads.dm',1,'Fit a '+head_name+' to a held handle by hand or at a tool assembly workbench, carrying 1 sinew, rope or crude twine (or standing on it). Crude twine halves the tool\'s durability.','primitive_tool_type lashed head')
dedicated_path='code/game/objects/structures/blacksmithing/dedicated_workbenches.dm'
dedicated=uncomment(files.get(dedicated_path,''))
weapon_recipes=re.search(r'^/obj/structure/component_workbench/weapon/tool_recipes\(\)\n\treturn list\((.*)\)$',dedicated,re.M)
if weapon_recipes:
    heads={'/obj/item/weapon/material/spear':'spearhead','/obj/item/weapon/material/hatchet/battleaxe':'axehead/battleaxe','/obj/item/weapon/material/thrown/throwing_axe':'axehead/throwing'}
    for name,result in re.findall(r'"([^"]+)" = (/obj/item/weapon/material/[\w/]+)',weapon_recipes[1]):
        if result not in heads:
            issues.append(dict(file=dedicated_path,line=1,reason='Weapon bench recipe has no reviewed head mapping',raw=name))
            continue
        add('Workbench '+name,'Weapon assembly',[(f'/obj/item/weapon/material/part/{heads[result]}',1),('/obj/item/weapon/material/handle',1)],[(result,1)],dedicated_path,dedicated[:weapon_recipes.start()].count('\n')+1,'Weapon assembly workbench; matching anvil head and usable handle; 100 ticks; nearby conscious actor; cancellation retains inputs. Preserves head material, quality and wear. Hand assembly remains available.', 'weapon tool_recipes accepts_head')
elif dedicated:
    issues.append(dict(file=dedicated_path,line=1,reason='Weapon bench recipe list changed; inspect atlas extraction',raw='weapon tool_recipes'))
heads_match=re.search(r'var/list/heads = list\((.*)\)$',dedicated,re.M)
if heads_match and 'text2path("[shaft_type]/[suffix]")' in dedicated:
    fletch_line=dedicated[:heads_match.start()].count('\n')+1
    for shaft,label_name in (('/obj/item/ammo_casing/arrow','arrows'),('/obj/item/ammo_casing/bolt','crossbow bolts')):
        for head,suffix in re.findall(r'(/obj/item/stack/arrowhead/\w+) = "(\w+)"',heads_match[1])+[('/obj/item/weapon/flint/sharpened','flint')]:
            add(f'Fletch {suffix} {label_name}','Fletching',[(shaft,1),(head,1)],[(f'{shaft}/{suffix}',1)],dedicated_path,fletch_line,"Fletcher's bench; up to 20 bare shafts and one kind of head per load; 5 ticks per shaft in one action; output beside the bench. Hand fletching remains available.", 'fletched_type')
elif dedicated:
    issues.append(dict(file=dedicated_path,line=1,reason='Fletching head map changed; inspect atlas extraction',raw='fletched_type'))
toolsmith_line=dedicated.find('/obj/structure/component_workbench/toolsmith/proc/toolsmith_recipes()')
toolsmith_rows=re.findall(r'^\t\t"([^"]+)" = list\("result" = (/obj/item/weapon/material/[\w/]+), "metal" = (\d+), "max_age" = (\d+)\)',dedicated,re.M)
metals=re.search(r'proc/metal_types\(\)\n\treturn list\((.*)\)$',dedicated,re.M)
if toolsmith_line>=0 and toolsmith_rows and metals:
    for name,result,metal,max_age in toolsmith_rows:
        for sheet,metal_name in re.findall(r'(/obj/item/stack/material/\w+) = "(\w+)"',metals[1]):
            add(f'Toolsmith {metal_name} {name.lower()}','Toolsmith',[(sheet,int(metal)),('/obj/item/stack/material/wood',1)],[(result,1)],dedicated_path,dedicated[:toolsmith_line].count('\n')+1,f"Toolsmith's bench beside an anchored anvil that accepts {metal_name}; smelted sheets only; Crafting coefficient 1.20x and the anvil's job rules; maximum era ordinal {max_age}; {100+15*int(metal)} ticks per tool, up to 5 per action; output beside the bench.", 'toolsmith_recipes')
elif dedicated:
    issues.append(dict(file=dedicated_path,line=1,reason='Toolsmith recipe table changed; inspect atlas extraction',raw='toolsmith_recipes'))
bowyer_path='code/game/objects/structures/blacksmithing/bowyer.dm'
bowyer=uncomment(files.get(bowyer_path,''))
bowyer_rows=re.findall(r'^\t\t"([^"]+)" = list\("result" = (/obj/item/weapon/gun/projectile/bow[\w/]*), "stave" = (\d+), "bone" = (\d+), "sinew" = (\d+)\)',bowyer,re.M)
if bowyer_rows:
    bowyer_line=bowyer[:bowyer.find('proc/bowyer_recipes()')].count('\n')+1
    for name,result,stave,bone,sinew in bowyer_rows:
        inputs=[('/obj/item/stack/material/wood',int(stave)),('/obj/item/stack/sinew',1+int(sinew))]
        if int(bone):
            inputs.append(('/obj/item/stack/material/bone',int(bone)))
        add('Bowyer '+name.lower(),'Bowyer',inputs,[(result,1)],bowyer_path,bowyer_line,f"Bowyer's bench; {stave} stave units of logs, hardwood, bamboo or sawn planks and one bowstring of sinew, catgut, flax or hemp yarn"+(f", plus {bone} bone and {sinew} sinew for the backing" if int(bone) else '')+f"; {100+15*int(stave)} ticks; output beside the bench. The stave, string and backing set the draw: a harder draw adds arrow damage and draws slower. Hand recipes remain available.", 'bowyer_recipes commit_bow')
elif bowyer:
    issues.append(dict(file=bowyer_path,line=1,reason="Bowyer's bench recipe table changed; inspect atlas extraction",raw='bowyer_recipes'))
joiner_path='code/game/objects/structures/blacksmithing/joiner.dm'
joiner=uncomment(files.get(joiner_path,''))
joiner_base=re.search(r'#define JOINER_BASE_TICKS (\d+)',joiner)
joiner_per=re.search(r'#define JOINER_TICKS_PER_STOCK (\d+)',joiner)
if joiner_base and joiner_per and 'proc/joiner_titles()' in joiner:
    joiner_line=joiner[:joiner.find('proc/joiner_titles()')].count('\n')+1
    for title,spec in joinery.items():
        if not title.startswith('joinery: ') or not spec.get('component_type'):
            continue
        piece=title[len('joinery: '):]
        stock_name='wood planks' if spec['stock_type']=='/obj/item/stack/material/woodplank' else 'wood logs'
        ticks=int(joiner_base[1])+int(joiner_per[1])*int(spec['stock_cost'])
        bench_inputs=[(spec['stock_type'],int(spec['stock_cost'])),(spec['component_type'],int(spec['component_cost']))]+([(spec['base_type'],1)] if spec.get('base_type') else [])
        add("Joiner's bench "+piece.lower(),"Joiner's bench",bench_inputs,[(spec['result_type'],1)],joiner_path,joiner_line,f"Joiner's bench; {spec['stock_cost']} {stock_name} and {spec['component_cost']} wooden dowel set(s) loaded"+("; the unpadded base piece loaded and built in" if spec.get('base_type') else '')+f"; chisel and hammer or mallet equipped or at your feet; {ticks} ticks; built on the joiner's tile. Hand joinery remains available.",'joiner_titles commit_piece')
elif joiner:
    issues.append(dict(file=joiner_path,line=1,reason="Joiner's bench changed; inspect atlas extraction",raw='joiner_titles'))
foundry_line=dedicated.find('/obj/structure/component_workbench/toolsmith/foundry')
foundry_age=re.search(r'#define FOUNDRY_MIN_AGE (\d+)',dedicated)
if foundry_line>=0 and foundry_age and toolsmith_rows and metals and 'crafting_node_allowed(H, "machined_tools")' in dedicated:
    for name,result,metal,max_age in toolsmith_rows:
        if int(max_age)<int(foundry_age[1]):continue
        for sheet,metal_name in re.findall(r'(/obj/item/stack/material/\w+) = "(\w+)"',metals[1]):
            molten='/obj/item/weapon/clay/mold/claypot/fired#molten_'+metal_name
            sprite_variants[molten]=dict(type='/obj/item/weapon/clay/mold/claypot/fired',name=f'molten {metal_name} (kiln pot or jug)')
            add(f'Cast {metal_name} {name.lower()}','Foundry casting',[(molten,int(metal)),('/obj/item/stack/material/wood',1)],[(result,1)],dedicated_path,dedicated[:foundry_line].count('\n')+1,f"Casting foundry; molten metal units from a fired blacksmith pot or jug; Machined Tools; era ordinal {foundry_age[1]} and later outside Persistence; no anvil or smithing skill; {30+15*int(metal)} ticks per tool, up to 10 per action; output beside the foundry.", 'foundry commit_tool')
    foundry_path='code/game/objects/structures/blacksmithing/casting_foundry.dm'
    foundry_text=files.get(foundry_path,'')
    iron_rows=list(re.finditer(r'"([^"]+)" = list\("result" = (/obj/item/[\w/]+), "metal" = (\d+), "count" = (\d+), "max_age" = \d+, "iron" = TRUE\)',foundry_text))
    for m in iron_rows:
        add(m[1],'Foundry casting',[('/obj/item/stack/ore/iron_pig',int(m[3]))],[(m[2],int(m[4]))],foundry_path,foundry_text[:m.start()].count('\n')+1,f"Casting foundry; molten iron from a foundry ladle or a cupola right beside it; Machined Tools; era ordinal {foundry_age[1]} and later outside Persistence; {30+15*int(m[3])} ticks per pour, up to 10 per action; output beside the foundry.",'foundry iron_castings')
    if foundry_text and not iron_rows:
        issues.append(dict(file=foundry_path,line=1,reason='Foundry iron castings changed; inspect atlas extraction',raw='iron_castings'))
elif dedicated:
    issues.append(dict(file=dedicated_path,line=1,reason='Foundry casting contract changed; inspect atlas extraction',raw='foundry'))
if casting_path in files and not sand_castings:
    issues.append(dict(file=casting_path,line=1,reason='Sand casting table changed; inspect atlas extraction',raw='sand_castings'))
for key,(pattern,result,metal,units,sand,cool,recipe,line,count) in sand_castings.items():
    if metal=='pig iron':
        molten='/obj/item/stack/ore/iron_pig'
        source='molten iron from a cupola, carried in a foundry ladle, or pig iron that a blast furnace right beside the box runs into it when its firing ends'
    else:
        molten='/obj/item/weapon/clay/mold/claypot/fired#molten_'+metal
        sprite_variants[molten]=dict(type='/obj/item/weapon/clay/mold/claypot/fired',name=f'molten {metal} (kiln pot or jug)')
        source='molten metal units from fired blacksmith pots or jugs, with no more than a minute between pours'
    add('Cast '+(key if metal=='pig iron' else f'{metal} {key}'),'Sand casting',[(molten,units)],[(result,count)],casting_path,line,f"Molding box; {pattern} pattern and {sand} sand, both used again; {source}; cools for {cool/10:g} s; a hammer breaks it out. A mold can spoil the casting, which then gives its metal back as broken pieces.",'sand_castings')
mill_path='code/modules/1713/rolling_mill.dm'
mill_text=files.get(mill_path,'')
mill_rows=list(re.finditer(r'"([^"]+)" = list\((/obj/item/stack/material/\w+), (\d+), (/obj/item/[\w/]+), (\d+), (\d+)\)',mill_text))
for m in mill_rows:
    add('Roll '+m[1],'Rolling mill',[(m[2],int(m[3]))],[(m[4],int(m[5]))],mill_path,mill_text[:m.start()].count('\n')+1,f"Rolling mill, fastened next to a turning engine, wheel, gin or windmill; {m[6]} ticks at hand speed, less when driven faster; repeats while the stock lasts; output on the mill's tile. The product's own research is needed.",'rolling_mill_products')
if mill_text and not mill_rows:
    issues.append(dict(file=mill_path,line=1,reason='Rolling mill table changed; inspect atlas extraction',raw='rolling_mill_products'))
armor_path='code/game/objects/structures/blacksmithing/armor_workbench.dm'
armor=uncomment(files.get(armor_path,''))
for match in re.finditer(r'^\s*"([^"]+)" = list\("node" = "([^"]+)", "era" = (\d+), "result" = (/\w[\w/]+), "inputs" = list\((.*)$',armor,re.M):
    name,node,era,result,inputs=match.groups()
    ingredients=[(p,int(cost)) for p,cost in re.findall(r'(/\w[\w/]+) = list\((\d+)',inputs)]
    add(name,'Armor assembly',ingredients,[(result,1)],armor_path,armor[:match.start()].count('\n')+1,
        f'Armor assembly workbench; {node} research; era {era} and later outside Persistence; 100 ticks per stage. Stage complete held inputs; exact costs, no bulk discount. Cancellation retains inputs; excess stock returned on retrieval.'+(' Any steel grade pays the steel; nickel and maraging steel make the armour stronger against bullets and arrows.' if any(p=='/obj/item/stack/material/steel' for p,_ in ingredients) else ''),match[0])

tanning_routes=add_tanning(files, add, records, sprite_variants)
rope_routes=add_rope_making(files, add, records)
dressmaking_routes=add_dressmaking(files, add, records)
furniture_project_path = 'code/modules/1713/modular_furniture.dm'
furniture_project_source = files.get(furniture_project_path, '')
if furniture_project_source:
    for shape, output in (('Chair', '/obj/structure/bed/chair/modular'),
                          ('Bed', '/obj/structure/bed/wood/modular'),
                          ('Stool', '/obj/item/weapon/stool/wood/modular')):
        marker = f'if ("{shape}") return {output}'
        line = furniture_project_source[:furniture_project_source.index(marker)].count('\n') + 1
        project = [('/obj/item/furniture_project', 1)]
        steps = 'Requires Basic Furniture knowledge. Use the held project to select the frame and wood finish. Preview, cut, then assemble on clear solid ground.'
        add(f'Design a wooden {shape.lower()}', 'Furniture', project, [(output, 1)],
            furniture_project_path, line, steps)
        slot_note = 'The stool has one seat slot.' if shape == 'Stool' else 'This frame has two independent parts that can use different materials.'
        for display_material, material in (('cloth', 'cloth'), ('woolcloth', 'woolcloth'), ('leather', 'leather')):
            add(f'Design a {display_material}-upholstered {shape.lower()}', 'Furniture',
                project + [(f'/obj/item/stack/material/{material}', 1)], [(output, 1)],
                furniture_project_path, line, steps + ' Each fitted part costs one sheet. ' + slot_note + ' Woven fabrics accept dyes you know; leather retains its natural color. Refit a part after assembly without changing the frame.', wool_substitute=False)

light_path='code/modules/1713/light_fuel.dm'
light=uncomment(files.get(light_path,''))
if light:
    handle_line=light[:light.index('/obj/item/weapon/material/handle/attackby')].count('\n')+1 if '/obj/item/weapon/material/handle/attackby' in light else 1
    oils=re.search(r'var/list/accepted = list\(([^)]*)\)',light)
    new_fuel=re.search(r'#define TORCH_NEW_FUEL (\d+)',light)
    if 'make_torch(user, round(lard * accepted["lard"]), W)' in light and oils and new_fuel and 'torch.handle_material = material.name' in light:
        add('Torch from handle and animal fat','Light making',[('/obj/item/weapon/material/handle',1),('/obj/item/weapon/reagent_containers/food/snacks/animalfat',1)],[('/obj/item/flashlight/torch',1)],light_path,handle_line,'Use animal fat on a usable tool handle; the piece is consumed and the torch keeps the handle material. A whole piece burns ten minutes. A burnt-out torch leaves its handle.','handle attackby animalfat make_torch')
        if 'istype(W, /obj/item/flashlight/lantern/fat_lamp)' in light and 'FAT_LAMP_BURN_RATIO' in light:
            add('Torch from handle and stone fat lamp','Light making',[('/obj/item/weapon/material/handle',1),('/obj/item/flashlight/lantern/fat_lamp',1)],[('/obj/item/flashlight/torch',1)],light_path,handle_line,'Use a stone fat lamp holding at least a whole piece of fat (about ten minutes of torch for half an hour of lamp light, 10 units of lard) on a usable tool handle; that fat is taken from the lamp, which is kept. A burnt-out torch leaves its handle.','handle attackby fat lamp make_torch')
        for reagent,rate in re.findall(r'"(\w+)" = (\d+)',oils[1]):
            units=int(new_fuel[1])//int(rate)
            add('Torch from handle and '+reagent.replace('_',' '),'Light making',[('/obj/item/weapon/material/handle',1),('reagent:'+reagent,units)],[('/obj/item/flashlight/torch',1)],light_path,handle_line,f'Use a container holding at least {units} units on a usable tool handle; {units} units are consumed. A burnt-out torch leaves its handle.','handle attackby reagent make_torch')
    else:
        issues.append(dict(file=light_path,line=1,reason='Handle torch source contract changed; inspect light_fuel.dm',raw='make_torch'))
woodwork_path='code/modules/1713/primitive_woodworking.dm'
woodwork_contract=json.loads((ROOT/'scripts/atlas/woodworking-contract.json').read_text(encoding='utf-8'))
woodwork_revision=reviewed_source_revision(files[woodwork_path],woodwork_contract)
woodworking_routes=add_woodworking(files, add, records, sprite_variants, woodwork_revision)
for route in woodworking_routes:
    for field in ('inputs','outputs'):
        route[field]=[canon(resource) for resource in route[field]]
for resource in ('/obj/item/stack/material/wood_piece','/obj/item/stack/material/crude_plank'):
    sprite_variants[canon(resource)]=sprite_variants[resource]
for recipe in records:
    for resource in recipe['inputs']+recipe['outputs']:
        if resource['id'] in sprite_variants:
            resource['name']=sprite_variants[resource['id']]['name']
gate_map=dict(re.findall(r'"(/obj/[^"\n]+)"\s*=\s*"([^"\n]+)"',uncomment(nodes)))
for r in records:
    for o in r['outputs']:
        if o['id'] in gate_map:r['conditions']+=' Explicit research node: '+gate_map[o['id']]+'.'
data=dict(sha=SHA,recipes=records,issues=issues,production_sites=occurrence,files=len(files),sources=[],limitations=[
    'All loader-selected material catalog rows are included, including map/faction alternatives; they are not all simultaneously unlocked.',
    'Chemistry, anvil and native stack recipes are statically extracted. Inheritance, custom callbacks, runtime type choices and procedural crafting require source inspection.',
    'Every lexical object/reagent production site is indexed separately. These sites include loot, admin/test setup and effects; they are NOT all player acquisition paths.',
    'Finite terrain, seasonal plants, map stock, research, skill, tools, heat, power, fuel and RNG can restrict routes. This atlas does not prove map-level reachability.',
    'Catalog uses the checked-out source. Compiled inherited defaults supply genuine sprite previews without constructing game objects. Custom overlays and material recoloring remain dynamic.'
])
source_path=ROOT/'scripts/atlas/resource-sources.json'
if source_path.exists():
    data['sources']=json.loads(source_path.read_text(encoding='utf-8-sig'))
    data['sources']['audit_commit']=data['sources'].pop('source_commit')
    data['limitations'].append('Acquisition annotations were audited at '+data['sources']['audit_commit']+'; current recipes and sprites regenerate, procedural annotations require review when behavior changes.')
    for x in data['sources'].get('mechanisms',[]):
        for field in ('inputs','outputs'):
            x[field]=[canon(value) for value in x.get(field,[]) if isinstance(value,str)]
        outputs=[(o,'conditional yield') for o in x.get('outputs',[]) if isinstance(o,str)]
        inputs=[(i,'conditional') for i in x.get('inputs',[]) if isinstance(i,str)]
        if outputs and not x.get('guidance_only'):
            add(x['name'],'Acquisition / processing', inputs or [('source:'+x['name'],'see source inputs')],outputs,x['file'],x.get('line',1),x.get('conditions',x.get('gate','')))
            if 'research_node' in x:
                records[-1]['acquisition_research_node']=x['research_node']
# Curated player acquisition routes, separate from raw production occurrences.
acquisition={}
for route in data['sources'].get('mechanisms',[]) if isinstance(data['sources'],dict) else []:
    entry={k:v for k,v in route.items() if k in ('name','file','line','conditions','status','tools','steps','step_reference','map_notes','era','inputs','outputs')}
    if route.get('guidance_only'):
        entry.pop('outputs', None)
        entry['guidance_only'] = True
    entry['audit_commit']=route.get('source_commit',data['sources'].get('audit_commit',''))
    if isinstance(entry.get('tools'),list):entry['tools']=[label(tool) if isinstance(tool,str) and tool.startswith('/') else tool for tool in entry['tools']]
    related=route.get('related_resources',[])
    if not isinstance(related,list) or any(not isinstance(x,str) or canon(x) not in route.get('inputs',[]) for x in related):
        raise ValueError('Acquisition related resource must be a reviewed input')
    for output in dict.fromkeys(route.get('outputs',[])+related):
        if not isinstance(output,str):continue
        key='/material/'+output.split(':',1)[1] if output.startswith('material:') else output
        key=canon(key)
        acquisition.setdefault(key,[]).append(entry)
data['acquisition']=acquisition
# Lamellar takes any metal lames (armour_parts.dm): the parent type is paid by its three forged kinds.
acquisition.setdefault('/obj/item/armor_part/lames/metal',[]).append({'name':'Forge bronze, iron or steel lames','file':'code/game/objects/structures/blacksmithing/armour_parts.dm','line':1,'guidance_only':True,'conditions':'Any set of bronze, iron or steel lames from the anvil (armour parts) pays. A laced piece takes the tier of the weakest lames in it.','audit_commit':'current source (regenerated on every build)'})
# Mail takes any rings and any rivets (armour_parts.dm), riveted by hand with a hammer.
acquisition.setdefault('/obj/item/armor_part/rings',[]).append({'name':'Forge iron or steel mail rings','file':'code/game/objects/structures/blacksmithing/armour_parts.dm','line':1,'guidance_only':True,'conditions':'Any bundle of iron or steel mail rings from the anvil (armour parts) pays. A mail piece takes the tier of the weakest rings in it.','audit_commit':'current source (regenerated on every build)'})
acquisition.setdefault('/obj/item/armor_part/rivets',[]).append({'name':'Forge bronze, iron or steel rivets','file':'code/game/objects/structures/blacksmithing/armour_parts.dm','line':1,'guidance_only':True,'conditions':'Any set of bronze, iron or steel rivets from the anvil (armour parts) pays.','audit_commit':'current source (regenerated on every build)'})
# Salvaging firearm components with a single iron or steel input yields metal scrap nuggets (firearm_components.dm).
acquisition.setdefault('/obj/item/stack/metal_scrap',[]).append({'name':'Salvage firearm components','file':'code/modules/1713/gunsmithing/firearm_components.dm','line':3699,'guidance_only':True,'conditions':'Salvage a firearm component made from 1 steel or iron input to recover a metal scrap nugget. Reclaim 4 scrap into 1 steel sheet on an assembly line.','audit_commit':'current source (regenerated on every build)'})
for route in tanning_routes + rope_routes + woodworking_routes + dressmaking_routes:
    for resource in route['outputs']:
        acquisition.setdefault(canon(resource),[]).append(route)
# Hand-interaction routes generated from source (drying, steeping, grinding, knapping, crops).
for route in add_interactions(files, add, records, set(acquisition)):
    for resource in route['outputs']:
        acquisition.setdefault(canon(resource),[]).append(route)
add_processors(files, add, records)
add_plastics(files, add, records)
add_tablet_press(files, add, records)
add_intestine_casings(files, add, records)
add_organ_uses(files, add, records)
add_kerosene(files, add, records)
annotate_research(records, files, canon)
annotate_eras(records, uncomment(nodes), splitargs)
# Admin-only reactions (e.g. map-locked magic chemistry) never enter the public catalog.
admin_only=admin_only_types(files)
admin_reactions=hidden_reactions(files,admin_only)
admin_reagents=hidden_reagent_ids(files,admin_only)
records=[r for r in records if (r['file'],r['line']) not in admin_reactions]
records=consolidate_variants(records)
annotate_families(records, files)
data['recipes']=records
data['limitations'].append('Unlock eras use explicit minimum gates or mapped research tiers; processor eras describe station construction research. Research can be ahead of the map era. Unknown entries are not assigned an era from their maximum expiry. No filter guarantees current faction availability.')
resource_ids=sorted({x['id'] for r in records for x in r['inputs']+r['outputs']})
resource_names={x['id']:x['name'] for r in records for x in r['inputs']+r['outputs']}
resource_titles=display_titles(files,{x:(material_stack(x) if x.startswith('/material/') else x) for x in resource_ids if x not in sprite_variants},resource_names)
# Which materials each material tool is actually made from, for its damage rows.
tool_materials={}
for r in records:
    made=[m[1] for i in r['inputs'] for m in [re.match(r'^(?:/material/|.*#molten_)(\w+)$',i['id'])] if m][:1]
    for o in r['outputs']:
        if made and o['id'].startswith('/obj/item/weapon/material') and made[0] not in tool_materials.setdefault(o['id'],[]):tool_materials[o['id']].append(made[0])
resource_details=resource_facts(files,{x:(sprite_variants[x].get('type',x) if x in sprite_variants else material_stack(x) if x.startswith('/material/') else x) for x in resource_ids},tool_materials)
def game_resource(x):
    if x.startswith('category:'):
        return dict(name=resource_names[x],type='',label='Abstract input category; not a spawnable item',category=True)
    entry=dict(name=resource_names[x],type=(material_stack(x) if x.startswith('/material/') else x),label='Initial sprite; runtime appearance may differ')|sprite_variants.get(x,{})
    if x in resource_titles:entry['title']=resource_titles[x]
    return entry|resource_details[x]
def game_catalog():
    """Recipe resources first, then a reference entry for every other named player-facing type."""
    resources={x:game_resource(x) for x in resource_ids}
    # Admin-only types get no reference page; the game shows them to admins from the type itself.
    references={k:v for k,v in entity_resources(files,resources).items() if not covers(admin_only,k)}
    return dict(acquisition=acquisition,recipes=game_recipes(records),resources=resources|references)
def check_admin_only(text,where):
    check_public(admin_only,text,where,admin_reagents)
    check_magic(files,text,where)
if options.catalog_only:
    game=game_catalog()
    game_text=catalog_text(game)
    check_admin_only(game_text,'the game atlas')
    if options.game_catalog:
        options.game_catalog.parent.mkdir(parents=True,exist_ok=True)
        with options.game_catalog.open('w',encoding='utf-8',newline='\n') as stream:
            stream.write(game_text)
    if options.check_game_catalog and options.check_game_catalog.read_text(encoding='utf-8')!=game_text:
        raise SystemExit('Stale game atlas')
    print('Generated '+str(len(records))+' current recipe records without starting gameplay')
    raise SystemExit(0)
if not options.byond_bin:
    parser.error('--byond-bin is required for compiled website sprites')
OUT.mkdir(parents=True,exist_ok=True)
assets=OUT/'sprites';assets.mkdir(exist_ok=True)
representatives={x:(sprite_variants[x]['type']+'#'+sprite_variants[x]['state'] if x in sprite_variants and 'state' in sprite_variants[x] else sprite_variants[x]['type'] if x in sprite_variants else material_stack(x) if x.startswith('/material/') else x) for x in resource_ids}
fallback='/obj/item/weapon/paper'
(assets/'requests.json').write_text(json.dumps(sorted(set(representatives.values())|{fallback})),encoding='utf-8')
runtime_args = (['--byond-archive', str(options.byond_archive)] if options.byond_archive else [])
if options.legacy_fixture_5161681:
    runtime_args.append('--legacy-fixture-5161681')
subprocess.run([sys.executable,str(ROOT/'tests/sprites/run.py'),'--byond-bin',str(options.byond_bin),'--output',str(OUT/'compiled-sprites.json'),'--atlas-assets',str(assets),*runtime_args],check=True,cwd=ROOT)
data['sprite_evidence'] = json.loads((OUT/'compiled-sprites.evidence.json').read_text())
if data['sprite_evidence']['head_sha'] != SHA:
    raise RuntimeError('Sprite evidence and atlas source revision differ')
rows={r['type']:r for r in json.loads((OUT/'compiled-sprites.json').read_text())}
exports=json.loads((assets/'exports.json').read_text())
from PIL import Image
exports={typepath:filename for typepath,filename in exports.items() if Image.open(assets/filename).convert('RGBA').getbbox() is not None}
assert fallback in exports, 'Missing genuine abstract-resource legend sprite'
data['resources']={}
for resource in resource_ids:
    candidate=representatives[resource]
    direct=candidate in exports
    typepath=candidate if direct else fallback
    row=rows[typepath.split('#')[0]]
    mode='source symbol; abstract or dynamic appearance unresolved' if not direct else 'reviewed state; runtime overlays may differ' if '#' in resource else 'material exemplar; runtime recoloring may differ' if resource.startswith('/material/') else 'compiled default'
    data['resources'][resource]=dict(type=typepath.split('#')[0],icon=row['icon'],state=typepath.split('#')[1] if '#' in typepath else row['state'],dir=row['dir'],image='sprites/'+exports[typepath],label=mode,source_symbol=not direct)
# Spawning sites of admin-only things (loot, event setup, magic) stay out of the public index.
data['production_sites']=without_mentions(admin_only,data['production_sites'],admin_reagents)
data['issues']=without_mentions(admin_only,data['issues'],admin_reagents)
# The reviewed source audit is published too; drop its rows about admin-only things.
if isinstance(data['sources'],dict):
    data['sources']={k:(without_mentions(admin_only,v,admin_reagents) if isinstance(v,list) else v) for k,v in data['sources'].items()}
game=game_catalog()
game_text=catalog_text(game)
check_admin_only(game_text,'the game atlas')
check_admin_only(json.dumps(data),'the published web atlas')
if options.game_catalog:
    options.game_catalog.parent.mkdir(parents=True,exist_ok=True)
    with options.game_catalog.open('w',encoding='utf-8',newline='\n') as stream:
        stream.write(game_text)
if options.check_game_catalog:
    if options.check_game_catalog.read_text(encoding='utf-8')!=game_text:
        raise SystemExit('Stale game atlas: regenerate with --game-catalog '+str(options.check_game_catalog))
(OUT/'crafting-data.json').write_text(json.dumps(data,indent=2),encoding='utf-8')

def esc(s):return s.replace('\\','\\\\').replace('"','\\"').replace('\n',' ')
uml=['@startuml','left to right direction','skinparam classAttributeIconSize 0']
ids={}
for r in records:
    for x in r['inputs']+r['outputs']:
        if x['id'] not in ids:
            a='n'+str(len(ids));ids[x['id']]=a;uml.append(f'class "{esc(x["id"])}" as {a} <<resource>>')
    uml.append(f'class "{esc(r["name"])}" as {r["id"]} <<transformation>>')
    for x in r['inputs']:uml.append(f'{ids[x["id"]]} --> {r["id"]} : {esc(x["quantity"])} input')
    for x in r['outputs']:uml.append(f'{r["id"]} --> {ids[x["id"]]} : {esc(x["quantity"])} output')
uml.append('@enduml');(OUT/'all-recipes.puml').write_text('\n'.join(uml),encoding='utf-8')
template=Path(__file__).with_name('crafting-atlas-template.html').read_text(encoding='utf-8')
(OUT/'index.html').write_text(template.replace('/*DATA*/',json.dumps(data).replace('<','\\u003c')),encoding='utf-8')
print(json.dumps(dict(sha=SHA,recipes=len(records),resources=len(ids),production_sites=len(occurrence),unresolved=len(issues),output=str(OUT))))
