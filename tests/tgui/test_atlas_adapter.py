"""Atlas adapter contracts/projections only; no DM/client/native execution."""
from pathlib import Path
import hashlib,json,re,unittest
import reader_base
ROOT=Path(__file__).resolve().parents[2]
CORE=(ROOT/'code/game/mob/crafting_atlas.dm').read_text()
ADAPTER=(ROOT/'code/game/mob/crafting_atlas_tgui.dm').read_text()
OPEN=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/open(',1)[1].split('/datum/nanoui/tgui/snapshot/crafting_atlas\n',1)[0]
NAV=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/navigate(',1)[1].split('/client\n\tvar/list/atlas_icon_cache',1)[0]
STATE=ADAPTER.split('/datum/topic_state/reader/crafting_atlas\n',1)[1].split('/datum/crafting_atlas_presenter/tgui/navigate',1)[0]
MODEL=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/proc/model(',1)[1]
def part(name,until):
 return ADAPTER.split('/datum/crafting_atlas_presenter/tgui/proc/'+name+'(',1)[1].split('/datum/crafting_atlas_presenter/tgui/proc/'+until+'(',1)[0]
def proc(content,name):
 marker='/datum/crafting_atlas_reference/proc/'+name+'('
 body=content[content.index(marker):];end=re.search(r'\n/[^\n]+',body)
 return (body[:end.start()] if end else body).rstrip()+'\n'

class AtlasAdapterContract(unittest.TestCase):
 def test_personal_manuals_are_per_reader_route_metadata_not_output_inference(self):
  hint=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/manual_hint(',1)[1]
  self.assertIn('recipe["research_status"] != "gated"',hint)
  self.assertIn('recipe["research_nodes"]',hint)
  self.assertNotIn('outputs',hint)
  self.assertNotRegex(hint,r'recipe\[[^\]\n]+\]\s*(?:=(?!=)|[+*/%-]=|\+\+|--)')
  helper=ADAPTER.split('/proc/crafting_node_manual_hint(',1)[1].split('/proc/crafting_recipe_manual_hint',1)[0]
  for guard in ('map.recipe_knowledge_enabled()', '!ishuman(viewer)', 'H.knows_recipe_node(node_id)', 'get_research_node(node_id)'):
   self.assertIn(guard,helper)
  self.assertIn('html_encode(manual_hint(viewer, recipe))',ADAPTER)
  self.assertIn('manual_hint_html(viewer, recipe)',proc(CORE,'page_html'))
  self.assertIn('manual_hint_html(viewer, selected)',proc(CORE,'graph_html'))

 def test_book_research_hint_names_the_chapter_and_admitted_routes_stay_unlocked(self):
  helper=ADAPTER.split('/proc/crafting_node_manual_hint(',1)[1].split('/proc/crafting_node_chapter_hint',1)[0]
  self.assertLess(helper.index('map.book_research_enabled()'),helper.index('"Needs the [N.name] manual"'))
  chapter=ADAPTER.split('/proc/crafting_node_chapter_hint(',1)[1].split('/proc/crafting_recipe_manual_hint',1)[0]
  for marker in ('N.prereqs', 'H.carried_chapter_book(N.id)', '"Read the [N.name] chapter in [B.name]', '"Read the [N.name] chapter to learn it"'):
   self.assertIn(marker,chapter)
  self.assertNotIn('manual',chapter)
  recipe=ADAPTER.split('/proc/crafting_recipe_manual_hint(',1)[1].split('/mob/living/human/proc/refresh_recipe_knowledge_menus',1)[0]
  self.assertIn('if (hint && crafting_recipe_allowed(viewer, "[result_path]"))',recipe)
  carried=(ROOT/'code/modules/research_tree/subject_prototypes.dm').read_text().split('/mob/living/human/proc/carried_chapter_book(',1)[1].split('\n/',1)[0]
  self.assertIn('B.has_research_chapter(node_id)',carried)
  self.assertIn('/obj/item/weapon/book/research/tree_book',carried)

 def test_learning_refreshes_only_current_reader_and_retains_atlas_route(self):
  refresh=ADAPTER.split('/mob/living/human/proc/refresh_recipe_knowledge_menus()',1)[1].split('/datum/crafting_atlas_presenter/tgui/manual_hint',1)[0]
  for marker in ('ui.user == src', 'ui.render_arguments', 'ui.push_data(', 'stack.loc == src', 'item_is_in_hands(stack)'):
   self.assertIn(marker,refresh)
  self.assertNotIn('for (',refresh)
  self.assertNotIn('show(src)',refresh)
  learning=(ROOT/'code/modules/research_tree/character_knowledge.dm').read_text().split('/mob/living/human/proc/learn_recipe_node(',1)[1].split('/mob/living/human/proc/initialize_recipe_knowledge',1)[0]
  self.assertIn('refresh_recipe_knowledge_menus()',learning)

 def test_unknown_stack_recipe_has_no_single_or_batch_craft_link(self):
  stack=(ROOT/'code/game/objects/items/stacks/stack.dm').read_text()
  menu=stack.split('/obj/item/stack/proc/list_recipes(',1)[1].split('// Custom qdel',1)[0]
  lock=menu.index('if (manual_hint)')
  locked=menu[lock:menu.index('else if (max_multiplier < 1)',lock)]
  self.assertIn('html_encode(manual_hint)',locked)
  self.assertNotIn('href',locked)
  self.assertNotIn('[action]',locked)
  self.assertLess(lock,menu.index("<a href='[action];multiplier=1'>"))

 def test_station_labels_preserve_canonical_choices_and_explicit_foundry_gate(self):
  anvil=(ROOT/'code/game/objects/structures/blacksmithing/blacksmithing.dm').read_text()
  labels=[line for line in anvil.splitlines() if 'newlist += "[anvil_recipes[i][1]] - ' in line]
  # The sheet-metal fallback list keeps its label; the mold picker shows the same hint as the row's reason.
  self.assertEqual(len(labels),1)
  self.assertIn('var/hint = crafting_recipe_manual_hint(H, "[anvil_recipes[i][9]]")',anvil)
  self.assertTrue(all('crafting_recipe_manual_suffix(H, "[anvil_recipes[i][9]]")' in line for line in labels))
  workbench=(ROOT/'code/game/objects/structures/blacksmithing/component_workbench.dm').read_text()
  for marker in ('choices[label] = recipe_name', 'choices[selected_label]', 'select_recipe(H, choice)'):
   self.assertIn(marker,workbench)
  dedicated=(ROOT/'code/game/objects/structures/blacksmithing/dedicated_workbenches.dm').read_text()
  self.assertIn('crafting_node_manual_hint(H, "machined_tools")',dedicated)
  factory=(ROOT/'code/modules/1713/factory_fabricators.dm').read_text()
  # The picker row keeps the canonical recipe name as its answer; the hint is the row's reason.
  for marker in ('crafting_node_manual_hint(user, R.node)', 'picker_option(R.name, ', 'hint ? hint : null)', 'factory_get_recipes()[choice]'):
   self.assertIn(marker,factory)

 def test_existing_catalog_matching_and_real_classic_renderers_remain_unchanged(self):
  fixture=json.loads((ROOT/'tests/tgui/fixtures/atlas-legacy-contract.json').read_text())
  for name,digest in fixture['procs'].items():
   self.assertEqual(hashlib.sha256(proc(CORE,name).encode()).hexdigest(),digest,name)
  self.assertIn('plain_page',ADAPTER)
  self.assertIn('var/list/arguments = list(user) + render_arguments',ADAPTER)
  self.assertIn('return reference.render_html(arglist(arguments))',ADAPTER)

 def test_original_entrypoints_throttle_load_and_cancellation_are_preserved(self):
  show=proc(CORE,'show')
  for marker in ('!nano_viewer_present(viewer)','world.time < viewer.client.atlas_last_request + 10','viewer.client.atlas_last_request = world.time','!load_catalog()','crafting_atlas_presenter.open','show_browse(viewer'):
   self.assertIn(marker,show)
  self.assertLess(show.index('atlas_last_request = world.time'),show.index('!load_catalog()'))
  self.assertLess(show.index('!load_catalog()'),show.index('crafting_atlas_presenter.open'))
  topic=CORE.split('/datum/crafting_atlas_reference/Topic',1)[1]
  self.assertIn('if (!isnull(query))\n\t\t\tshow(viewer, query)',topic)
  for marker in ('show(src)','processor = "sawmill"','processor = "grain_mill"','processor = "tanning_rack"'):
   self.assertIn(marker,CORE)

 def test_owner_projection_preserves_observers_dead_readers_and_rejects_other_bodies(self):
  # The shared guard is the whole rule; the Atlas only raises the granted status.
  self.assertIsNone(reader_base.rule(ADAPTER,'crafting_atlas'))
  def allowed(owner,user,source,reference,connected=True):
   return reader_base.allowed(reference,source,user,owner,connected)
  for kind in ('human','observer','dead','incapacitated'):
   owner=object();reference=object()
   self.assertTrue(allowed(owner,owner,reference,reference),kind)
   self.assertFalse(allowed(owner,object(),reference,reference),kind)
   self.assertFalse(allowed(owner,owner,object(),reference),kind)
   self.assertFalse(allowed(owner,owner,reference,reference,False),kind)
  self.assertIn('granted_status = STATUS_INTERACTIVE',STATE)
  self.assertNotRegex(STATE,r'ishuman|isliving|shared_nano_interaction|\bstat\b|civilization')

 def test_typed_navigation_accepts_only_its_current_ui_state_after_transport_ack(self):
  for marker in ('!istype(ui)','ui.user != viewer','ui.src_object != reference','ui.state != state','STATUS_INTERACTIVE','ui.plain_page','!ui.frontend_ready','!ui.frontend_acknowledged','length(payload) > 1024','params.len > 6','!istext(params["route"])'):
   self.assertIn(marker,NAV)
   self.assertLess(NAV.index(marker),NAV.index('var/route = params["route"]'))
  self.assertIn('return list("atlas_navigate", "atlas_craft")',ADAPTER)
  shared=(ROOT/'code/modules/nano/tgui.dm').read_text()
  self.assertNotIn('atlas_navigate',shared)
  topic=CORE.split('/datum/crafting_atlas_reference/Topic(href, list/href_list, state)',1)[1]
  self.assertIn('navigate(src, viewer, href_list["atlas_navigate"], state)',topic)

 def test_projected_action_keys_reject_arbitrary_forwarding_and_nested_payloads(self):
  switch=NAV.split('switch (route)',1)[1].split('for (var/key in params)',1)[0]
  keys={name:set(re.findall(r'"([^"]+)"',body)) for name,body in re.findall(r'if \("(\w+)"\)\n\t\t\tkeys = list\(([^)]+)\)',switch)}
  self.assertEqual(set(keys),{'open','page','resource','reset'})
  def valid(payload):
   if not isinstance(payload,dict) or len(payload)>6 or payload.get('route') not in keys:return False
   return all(key in keys[payload['route']] and isinstance(value,(str,int,float)) for key,value in payload.items())
  for payload in ({'route':'open','query':'wood','era':'multiple','processor':'sawmill','recipe':'r2','scope':'all'},{'route':'page','page':10000,'query':''},{'route':'resource','resource':'/material/wood','recipe':'r2','scope':''},{'route':'reset'}):
   self.assertTrue(valid(payload))
  for payload in ({'route':'craft'},{'route':'reset','href':'?admin=1'},{'route':'resource','resource':{}},{'route':'open','query':[]},{'route':'resource','query':'carry filters'}):
   self.assertFalse(valid(payload))
  self.assertIn('!(key in keys)',NAV)
  self.assertIn('!istext(params[key]) && !isnum(params[key])',NAV)

 def test_resource_route_resets_filters_and_every_navigation_uses_existing_show(self):
  resource=NAV.split('if (route == "resource")',1)[1].split('else if (route == "reset")',1)[0]
  self.assertIn('reference.resource_exists(resource_id)',resource)
  self.assertIn('reference.show(viewer, resource_id, 1, resource_id, recipe_id = copytext("[params["recipe"]]", 1, 32))',resource)
  self.assertNotIn('era =',resource)
  self.assertNotIn('params["query"]',resource)
  self.assertIn('legacy = TRUE',NAV)
  self.assertIn('return FALSE',NAV)
  self.assertNotIn('update_uis',NAV)
  self.assertNotRegex(NAV,r'\binput\(|\bnew\s+/obj|\.Topic\(|\bcall\(')

 def test_server_model_keeps_bounds_selection_recipe_filters_and_resource_independence(self):
  for marker in ('copytext("[query]", 1, 65)','max(1, min(10000, round(page)))','shown >= 12','matched > first + 11','resource_rows.len >= 150','index.len >= 150 && family != selected_family','reference.matching_variants','reference.variant_record','processor && recipe["processor"] != processor','!era_allows(recipe, era)','choice["id"] == recipe_id'):
   self.assertIn(marker,MODEL)
  eras=part('era_allows','resource_model')
  for marker in ('era == "unknown"','era == "multiple"','!(text2num(era) in eras)'):
   self.assertIn(marker,eras)
  self.assertLess(MODEL.index('search_resources(reference, words)'),MODEL.index('processor && recipe["processor"] != processor'))
  guidance=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/proc/guidance_data',1)[1].split('/datum/crafting_atlas_presenter/tgui/proc/model',1)[0]
  self.assertIn('entries.len >= 12',guidance)
  self.assertIn('findtext("[resource_id]", "/turf/") == 1',guidance)
  self.assertIn('"Can provide (conditional)"',guidance)
  recipe=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/proc/recipe_data',1)[1].split('/datum/crafting_atlas_presenter/tgui/proc/guidance_data',1)[0]
  self.assertNotIn('"raw"',recipe)
  self.assertIn('for (var/list/variant in matches)',recipe)

 def test_resource_preview_uses_initial_metadata_and_retains_existing_names_and_fallback(self):
  info=proc(CORE,'resource_info')
  for marker in ('initial(prototype.icon)','initial(prototype.icon_state)','image_data["state"]','/obj/item/weapon/paper','initial(prototype.dir)','atlas_[md5("[id]")].png','viewer << browse_rsc(preview, filename)'):
   self.assertIn(marker,info)
  self.assertNotRegex(info,r'new\s+/obj|new\s+typepath|\.New\(')
  self.assertIn('"image" = image_file',info)
  self.assertIn('"preview" = preview_label',info)

 def test_close_polling_and_standalone_fixture_boundaries(self):
  self.assertIn('ui.use_on_close_logic(FALSE)',OPEN)
  self.assertLess(OPEN.index('ui.use_on_close_logic(FALSE)'),OPEN.index('ui.open()'))
  self.assertIn('if (!ui.plain_page)',OPEN)
  update=reader_base.UPDATE
  self.assertIn('fixed_classic_page = TRUE',ADAPTER.split('/datum/nanoui/tgui/snapshot/crafting_atlas\n',1)[1].split('/datum/nanoui/tgui/snapshot/crafting_atlas/allowed_actions',1)[0])
  self.assertNotRegex(update,r'\bmodel\(|resource_info|reference\.show|load_catalog|set_auto_update|spawn\(')
  self.assertIn('update_status(FALSE)',update)
  self.assertNotRegex(ADAPTER,r'set_using_object|unset_using_object|set_auto_update|spawn\(')
  self.assertNotRegex(CORE,r'\bnanoui\b|\bGLOB\b|\bSTATUS_')
  self.assertIn('#include "code\\game\\mob\\crafting_atlas_tgui.dm"',(ROOT/'civ13.dme').read_text())
  workflow=(ROOT/'.github/workflows/tgui.yml').read_text()
  self.assertIn("'code/game/mob/crafting_atlas.dm'",workflow)
  self.assertIn("'code/game/mob/crafting_atlas_tgui.dm'",workflow)

class AtlasFamilyContract(unittest.TestCase):
 def test_family_metadata_is_presentation_only_and_old_catalogs_remain_separate(self):
  self.assertIn('recipe["family_id"] ? recipe["family_id"] : "recipe_[recipe["id"]]"',MODEL)
  self.assertNotIn('family_id',NAV)
  self.assertNotIn('family_id',CORE)
  self.assertNotRegex(ADAPTER,r'new /obj|new typepath|text2path|parent_type')

 def test_grouping_is_after_each_recipe_filter_and_before_family_bound(self):
  self.assertLess(MODEL.index('search_variants(reference, recipe, words)'),MODEL.index('var/family = recipe["family_id"]'))
  for guard in ('processor && recipe["processor"] != processor','!era_allows(recipe, era)','matches = catalog_matches(matches, catalog, scope)'):
   self.assertLess(MODEL.index(guard),MODEL.index('var/family = recipe["family_id"]'))
  self.assertIn('if (!islist(members))\n\t\t\tmatched++',MODEL)
  self.assertIn('if (index.len >= 150 && family != selected_family)\n\t\t\tcontinue',MODEL)
  self.assertIn('data["recipe_count"] = recipe_matches',MODEL)
  self.assertIn('data["family_count"] = matched',MODEL)
  self.assertIn('members += list(list("group" = recipe, "matches" = matches))',MODEL)
  self.assertIn('row["id"] = choice["id"]',MODEL)
  self.assertIn('family_members[selected_family]',MODEL)
  self.assertIn('recipe_data(reference, viewer, selected_group, selected_matches, selected, catalog, known)',MODEL)

 def test_family_selector_retains_canonical_choices_and_selected_detail(self):
  options=ADAPTER.split('/datum/crafting_atlas_presenter/tgui/proc/family_variants(',1)[1].split('/datum/crafting_atlas_presenter/tgui/proc/model(',1)[0]
  for marker in ('var/list/matches = member["matches"]','variant["id"] == recipe_id','chosen = variant','amounts(reference, group["outputs"])','amounts(reference, group["inputs"])','chosen["kind"]','group["era_label"]','chosen["line"]','"id" = chosen["id"]','html_encode(label)'):
   self.assertIn(marker,options)
  self.assertNotIn('family_',NAV)
  self.assertIn('members.len > 1',MODEL)
  amounts=part('amounts','row_data')
  for marker in ('resource["quantity"]','display_name(reference, resource["id"], resource["name"])'):
   self.assertIn(marker,amounts)
  # Core IDs, classic HTML, search and action admission remain unchanged, covered above.

class AtlasReaderViewContract(unittest.TestCase):
 def test_scope_is_a_two_value_window_setting_and_reset_clears_it(self):
  self.assertIn('ui.scope = params["scope"] == "all" ? "all" : ""',NAV)
  self.assertLess(NAV.index('!(key in keys)'),NAV.index('ui.scope = params["scope"]'))
  self.assertIn('ui.scope = ""\n\t\treference.show(viewer)',NAV)
  self.assertIn('model(arglist(arguments + ui.scope))',ADAPTER)
  self.assertNotRegex(NAV,r'show\([^\n]*scope')

 def test_atlas_and_crafting_share_one_catalog_key(self):
  recipes=(ROOT/'code/game/objects/items/stacks/civ_recipes.dm').read_text()
  key=recipes.split('/proc/crafting_catalog_key(',1)[1].split('\n/',1)[0]
  for marker in ('faction_text','pygmy','map.override_global_recipes'):
   self.assertIn(marker,key)
  crafting=recipes.split('/material/proc/get_recipes_civs(',1)[1].split('\n/',1)[0]
  self.assertIn('crafting_catalog_key(',crafting)
  self.assertNotIn('override_global_recipes',crafting)
  self.assertIn('var/catalog = crafting_catalog_key(viewer)',MODEL)

 def test_other_map_catalogs_are_hidden_until_requested_and_counted(self):
  scope=part('catalog_matches','has_local')
  for marker in ('findtext(kind, "Material / ") != 1','kind == "Material / [catalog]"','if (scope == "all")\n\t\treturn local + other','return local'):
   self.assertIn(marker,scope)
  self.assertIn('hidden++',MODEL)
  self.assertIn('data["hidden_count"] = hidden',MODEL)
  self.assertLess(MODEL.index('hidden++'),MODEL.index('recipe_matches++'))

 def test_word_search_is_bounded_and_every_word_must_match_one_variant(self):
  words=part('search_words','search_variants')
  self.assertIn('words.len < 6',words)
  self.assertIn('reference.search_text(query)',words)
  variants=part('search_variants','all_words')
  self.assertIn('reference.matching_variants(recipe, words.len ? words[1] : "")',variants)
  self.assertIn('if (variant in also)',variants)
  resources=part('search_resources','amounts')
  self.assertIn('if (!words.len)\n\t\treturn exact',resources)
  self.assertIn('return exact + other',resources)
  self.assertIn('var/list/order = exact + named + other',MODEL)

 def test_resource_page_lists_exact_makers_and_users_within_bounds(self):
  page=part('resource_model','model')
  for marker in ('product["id"] == resource_id','ingredient["id"] == resource_id','recipe_id) && ++made <= 60','recipe_id) && ++used <= 60','data["query"] = ""','guidance["made_by_count"] = made','guidance["used_in_count"] = used'):
   self.assertIn(marker,page)
  self.assertNotIn('search_',page)
  self.assertIn('return resource_model(reference, viewer, data, resource_id, recipe_id, catalog, scope, known)',MODEL)

 def test_research_status_is_display_only_and_reuses_crafting_admission(self):
  research=part('research_data','research_state')
  for marker in ('recipe["research_status"] != "gated"','crafting_node_allowed(H, node_id)','crafting_node_world_allowed(H.civilization, node_id)','map.book_research_enabled()','known[key] = state','get_research_node(node_id)'):
   self.assertIn(marker,research)
  self.assertNotRegex(research,r'learn_|\.research|civilization\s*=')
  self.assertIn('recipe_age_allowed(recipe["maximum_era"])',part('retired','catalog_matches'))

 def test_previews_are_sent_once_per_reader(self):
  view=part('resource_view','research_data')
  for marker in ('reader.atlas_icon_cache[id]','if (!islist(cached))','reference.resource_info(viewer, resource)','reader.atlas_icon_cache[id] = cached'):
   self.assertIn(marker,view)
  self.assertLess(view.index('if (!islist(cached))'),view.index('reference.resource_info(viewer, resource)'))

class AtlasEntityReferenceContract(unittest.TestCase):
 def test_storage_pit_acquisition_is_guidance_only(self):
  atlas=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
  pit='/obj/structure/storage_container/storage_pit'
  lining='/obj/item/weapon/storage_pit_lining'
  self.assertTrue(atlas['resources'][pit]['entity'])
  self.assertIn('storage pit',atlas['resources'][lining]['desc'])
  route=atlas['acquisition'][pit][0]
  self.assertIs(route['guidance_only'],True)
  self.assertEqual(route['inputs'],[lining])
  self.assertEqual(route['step_reference'],{'label':'pit lining','id':lining})
  self.assertIn('shovel or digging stick',route['steps'][0])
  self.assertIn('adjacent bare grass, dirt, sand or snow',route['steps'][1])
  self.assertFalse(any(out['id']==pit for recipe in atlas['recipes'] for out in recipe['outputs']))

 def test_reference_entries_are_named_public_types_outside_the_recipe_graph(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.entities import entity_resources
  files={'civ13.dme':'#include "code/a.dm"\n','code/off.dm':'/obj/item/unbuilt\n\tname = "unbuilt thing"\n',
   'code/a.dm':'/obj/item/hat\n\tname = "hat"\n\tdesc = "A plain hat."\n/obj/item/hat/red\n\ticon_state = "red"\n/obj/item/known\n\tname = "known"\n'
   '/obj/item/admin_tool\n\tname = "wand"\n/obj/structure/spawner_cave\n\tname = "cave"\n/obj/item/projectile/shot\n\tname = "shot"\n/obj/item/weapon/gun/projectile/rifle\n\tname = "rifle"\n'
   '/obj/item/odd\n\tname = "[x] thing"\n/obj/item/stash\n\tname = "box"\n\tdesc = "A secret stash."\n/obj/effect/smoke\n\tname = "smoke"\n/datum/thing\n\tname = "thing"\n'
   '/mob/living/simple_animal/goat\n\tname = "goat"\n\tmaxHealth = 40\n\tmelee_damage_lower = 2\n\tmelee_damage_upper = 5\n\therbivore = 1\n/turf/floor/moss\n\tname = "moss"\n'}
  entries=entity_resources(files,{'/obj/item/known':{'type':'/obj/item/known'}})
  self.assertEqual(sorted(entries),['/mob/living/simple_animal/goat','/obj/item/hat','/obj/item/weapon/gun/projectile/rifle','/turf/floor/moss'])
  self.assertEqual(entries['/obj/item/hat'],{'name':'hat','type':'/obj/item/hat','label':'Initial sprite; runtime appearance may differ','entity':True,'kind':'Item','desc':'A plain hat.'})
  goat=entries['/mob/living/simple_animal/goat']
  self.assertEqual(goat['kind'],'Animal')
  self.assertEqual(goat['stats'][:2],[['Health','40'],['Attack','2 to 5']])

 def test_generated_reference_stays_separate_from_recipe_gaps(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.coverage import report
  from atlas.entities import GUARDED,INTERNAL
  catalog=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
  resources=catalog['resources']
  entities={key:value for key,value in resources.items() if value.get('entity')}
  used={entry['id'] for recipe in catalog['recipes'] for field in ('inputs','outputs') for entry in recipe[field]}
  self.assertGreater(len(entities),4000)
  for key,value in entities.items():
   self.assertEqual(value['type'],key)
   self.assertNotIn(key,used)
   for route in catalog['acquisition'].get(key,[]):
    self.assertIs(route.get('guidance_only'),True,key)
    self.assertNotIn('outputs',route,key)
   self.assertIsNone(INTERNAL.search(key),key)
   self.assertIsNone(GUARDED.search(value['name']+' '+value.get('desc','')),key)
   self.assertNotRegex(value['name'],r'[\[\]<>]',key)
  for key in ('/mob/living/simple_animal/hostile/alligator','/turf/floor/beach/sand'):
   self.assertIn(key,resources)
  result=report(catalog)
  self.assertEqual(result['reference']['reference_only_entries'],len(entities))
  self.assertEqual(result['resources'],len(resources)-len(entities))
  self.assertFalse(set(result['resources_without_producer_or_acquisition_annotation'])&set(entities))
  self.assertGreater(result['reference']['pages_with_description'],result['reference']['pages']*0.85)

class AtlasItemPageContract(unittest.TestCase):
 def test_item_page_carries_bounded_encoded_facts_and_opens_on_its_recipe(self):
  facts=part('facts_data','display_name')
  for marker in ('html_encode("[resource["kind"]]")','html_encode("[resource["desc"]]")','stat.len == 2 && rows.len < 16','html_encode("[stat[1]]")','html_encode("[stat[2]]")'):
   self.assertIn(marker,facts)
  self.assertIn('+ facts_data(reference, resource_id)',part('guidance_data','family_variants'))
  # Reference entries are flagged from the catalog; nothing about a live object is read.
  self.assertIn('facts["entity"] = resource["entity"] ? TRUE : FALSE',facts)
  page=part('resource_model','model')
  for marker in ('if (makes && !first)','if (!selected && first)\n\t\tselected = first','recipe_id) && ++hosted <= 60','guidance["made_here_count"] = hosted'):
   self.assertIn(marker,page)

 def test_workstation_links_are_presentation_only_and_need_a_real_resource(self):
  station=part('station_of','facts_data')
  self.assertIn('var/station = recipe["station"]',station)
  self.assertIn('kind_stations["[recipe["kind"]]"]',station)
  self.assertIn('reference.resource_exists(station) ? station : ""',station)
  catalog=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
  table=ADAPTER.split('var/static/list/kind_stations = list(',1)[1].split(')\n',1)[0]
  pairs=re.findall(r'"([^"]+)" = "([^"]+)"',table)
  self.assertEqual(len(pairs),8)
  kinds={recipe['kind'] for recipe in catalog['recipes']}
  for kind,station in pairs:
   self.assertIn(kind,kinds)
   self.assertIn(station,catalog['resources'],station)
  self.assertNotRegex(ADAPTER,r'recipe\["station"\]\s*=[^=]')

class AtlasFactsContract(unittest.TestCase):
 def test_facts_read_literals_inherit_and_never_guess_runtime_values(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.facts import resource_facts
  files={'a.dm':'/obj/item/clothing/suit/coat\n\tname = "coat"\n\tdesc = "A warm coat." // note\n\tw_class = ITEM_SIZE_NORMAL\n\tslot_flags = SLOT_OCLOTHING\n\tbody_parts_covered = UPPER_TORSO|ARMS\n\tarmor = list(melee = 10, arrow = 0, gun = FALSE)\n\tforce = 7\n'
   '/obj/item/clothing/suit/coat/fur\n\tdesc = "A fur coat. It has 0 holes in it."\n/obj/item/clothing/suit/coat/odd\n\tdesc = "Made of [material]."\n\tw_class = max(1, 2)\n'
   '/obj/item/weapon/club\n\tdesc = "A \\"big\\" club // not a comment."\n\tforce = 12\n\tthrowforce = 0\n\tsharp = TRUE\n\tproc/unused()\n\t\tforce = 99\n'
   '/obj/item/weapon/club/proc/swing()\n\tforce = 50\n/obj/item/weapon/material/sword\n\tforce = 30\n\tedge = TRUE\n'
   '/datum/reagent/water\n\tid = "water"\n\tdescription = "Wet."\n\ttaste_description = "water"\n/mob/living/simple_animal/goat\n\tmaxHealth = 40\n'}
  types={'/coat':'/obj/item/clothing/suit/coat','/fur':'/obj/item/clothing/suit/coat/fur','/odd':'/obj/item/clothing/suit/coat/odd','/club':'/obj/item/weapon/club','/sword':'/obj/item/weapon/material/sword','water':'water','mystery':'mystery','/goat':'/mob/living/simple_animal/goat'}
  facts=resource_facts(files,types)
  self.assertEqual(facts['/coat'],{'kind':'Clothing','desc':'A warm coat.','stats':[['Size','Normal'],['Worn on','over clothing'],['Covers','chest, arms'],['Armor','melee 10']]})
  self.assertEqual(facts['/fur']['desc'],'A fur coat.')
  self.assertEqual(facts['/fur']['stats'],facts['/coat']['stats'])
  self.assertNotIn('desc',facts['/odd'])
  self.assertNotIn('Size',dict(facts['/odd']['stats']))
  self.assertEqual(facts['/club'],{'kind':'Item','desc':'A "big" club // not a comment.','stats':[['Melee damage','12'],['Blade','sharp']]})
  self.assertEqual(facts['/sword'],{'kind':'Tool or weapon','stats':[['Blade','edged']]})
  self.assertEqual(facts['water'],{'kind':'Chemical','desc':'Wet.','stats':[['Taste','water']]})
  self.assertEqual(facts['mystery'],{'kind':'Chemical'})
  self.assertEqual(facts['/goat'],{'kind':'Animal','stats':[['Health','40']]})

 def test_generated_catalog_describes_most_resources(self):
  resources=json.loads((ROOT/'UI/crafting-atlas.json').read_text())['resources']
  self.assertTrue(all(value.get('kind') for value in resources.values() if not value.get('category')))
  self.assertGreater(sum('desc' in value for value in resources.values()),len(resources)*0.85)
  for key,value in resources.items():
   self.assertNotRegex(value.get('desc',''),r'[\[\]<>\\]',key)
   self.assertLessEqual(len(value.get('stats',[])),16,key)
   for row in value.get('stats',[]):
    self.assertTrue(len(row)==2 and all(isinstance(cell,str) and cell for cell in row),key)

 def test_material_tools_list_damage_for_each_material_they_are_made_from(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.facts import resource_facts
  files={'a.dm':'/material\n\tvar/name\n// a commented line does not end the block\n\tvar/hardness = 60 // edge\n\tvar/weight = 20\n/material/steel\n\tname = "steel"\n/material/iron\n\tname = "iron"\n\thardness = 55\n\tweight = 22\n'
   '/obj/item/weapon/material\n\tvar/force_divisor = 0.5\n\tvar/thrown_force_divisor = 0.5\n\tvar/default_material = "steel"\n'
   '/obj/item/weapon/material/sword\n\tsharp = TRUE\n\tforce_divisor = 0.7\n/obj/item/weapon/material/club\n\tthrown_force_divisor = TRUE\n/obj/item/weapon/material/spoon\n\tforce_divisor = 0\n\tthrown_force_divisor = 0\n'
   '/obj/item/weapon/material/odd\n\tforce_divisor = BASE * 2\n/obj/item/weapon/material/twohanded\n\tvar/unwielded_force_divisor = 0.25\n/obj/item/weapon/material/twohanded/axe\n\tedge = TRUE\n\tforce_divisor = 0.8\n'}
  types={key:'/obj/item/weapon/material/'+key for key in ('sword','club','spoon','odd','twohanded/axe')}
  facts=resource_facts(files,types,{'sword':['iron','steel','iron','unknown']})
  # Blades use hardness, blunt tools use weight, and DM's one-argument round() rounds down: 55 * 0.7 = 38.5 -> 38.
  self.assertEqual(facts['sword']['stats'],[['Melee damage','iron 38; steel 42'],['Thrown damage','iron 11; steel 10'],['Quality','well-made pieces hit harder, up to double'],['Blade','sharp']])
  self.assertEqual(facts['club']['stats'],[['Melee damage','steel 10'],['Thrown damage','steel 20'],['Quality','well-made pieces hit harder, up to double']])
  self.assertNotIn('stats',facts['spoon'])
  self.assertNotIn('stats',facts['odd'])
  self.assertEqual(facts['twohanded/axe']['stats'],[['Melee damage','steel 12 in one hand, 48 in two'],['Thrown damage','steel 6'],['Blade','edged']])

 def test_liquids_list_the_items_that_already_hold_them(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.facts import resource_facts
  files={'a.dm':'/obj/item/comb\n\tname = "honeycomb"\n\tNew()\n\t\t..()\n\t\treagents.add_reagent("honey", 5)\n\tproc/eat()\n\t\treagents.add_reagent("wax", 1)\n'
   '/obj/item/jar\n\tname = "jar"\n/obj/item/jar/New()\n\t..()\n\treagents.add_reagent("honey", 10)\n/obj/item/jar/attackby(obj/item/W)\n\treagents.add_reagent("mead", 10)\n'
   '/obj/item/odd\n\tname = "[x] pot"\n\tlist_reagents = list("honey" = 3)\n/obj/item/sack\n\tname = "sack"\n\tstarting_reagents = list("flour" = 30)\n/mob/bee/New()\n\treagents.add_reagent("honey", 1)\n'}
  facts=resource_facts(files,{'honey':'honey','flour':'flour','wax':'wax','mead':'mead','/obj/item/jar':'/obj/item/jar'})
  self.assertEqual(facts['honey']['found_in'],[['/obj/item/jar','jar'],['/obj/item/comb','honeycomb']])
  self.assertEqual(facts['flour']['found_in'],[['/obj/item/sack','sack']])
  self.assertNotIn('found_in',facts['wax'])
  self.assertNotIn('found_in',facts['mead'])

 def test_generated_catalog_fills_the_three_item_page_gaps(self):
  catalog=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
  resources=catalog['resources']; routes=catalog['acquisition']
  # Where raw materials come from.
  for key in ('/material/copper','/material/tin','/material/clay','/material/marble','/material/bearpelt/brown','grapejuice','ethanol','/material/leaf'):
   self.assertTrue(routes.get(key),key)
  self.assertEqual(resources['honey']['found_in'],[['/obj/item/weapon/reagent_containers/food/snacks/brood_comb','brood comb'],['/obj/item/weapon/reagent_containers/food/snacks/honeycomb','honeycomb']])
  self.assertEqual(resources['/obj/structure/wild/tree']['kind'],'Natural feature')
  made={product['id'] for recipe in catalog['recipes'] for product in recipe['outputs']}
  craftable=[key for key,value in resources.items() if value['type'].startswith('/obj/item') and key not in made and key not in routes and not value.get('entity')]
  self.assertLessEqual(len(craftable),6,craftable)
  # Damage on material tools.
  hatchet=dict(resources['/obj/item/weapon/material/hatchet']['stats'])
  self.assertEqual(hatchet['Melee damage'],'bronze 23; copper 21; iron 27; steel 30')
  self.assertEqual(hatchet['Thrown damage'],'bronze 12; copper 10; iron 16; steel 15')
  tools=[value for value in resources.values() if value['type'].startswith('/obj/item/weapon/material')]
  self.assertGreater(sum('Melee damage' in dict(value.get('stats',[])) for value in tools),len(tools)*0.9)
  # Where reactions run. The catalog station field keeps its research meaning.
  chemistry=[recipe for recipe in catalog['recipes'] if recipe['kind']=='Chemistry']
  sites={recipe['name']:recipe.get('site') for recipe in chemistry}
  self.assertEqual({name for name,site in sites.items() if site=='bench_only'},{'Gelatin foam','Lyocell fibre','Rayon fibre','Bromine (salt brine, chlorine)','Iodine (salt brine, chlorine, sulphuric acid)','Antivenom (snake venom, blood)','Vitamin K (benzene, carbon, ethanol)','Bordeaux Mixture','Glyphosate'})
  self.assertEqual({name for name,site in sites.items() if site=='bench_heated'},{'Polypropylene','Prontosil (sulfa)','Procaine (local anaesthetic)','Phosphorus (bone ash, sulphuric acid, carbon)','Sugar of lead (lead, vinegar)','Rat poison (benzene, sugar, lye)','Potassium (saltpeter, heated)'})
  self.assertGreater(sum(site=='bench' for site in sites.values()),25)
  self.assertGreater(sum(site is None for site in sites.values()),100)
  self.assertFalse([recipe['name'] for recipe in chemistry if recipe.get('station')])
  self.assertFalse([recipe['name'] for recipe in catalog['recipes'] if recipe.get('site') and recipe['kind']!='Chemistry'])
  self.assertIn('/obj/structure/reaction_bench',resources)

 def test_adapter_links_reactions_and_liquid_holders(self):
  source=(ROOT/'code/game/mob/crafting_atlas_tgui.dm').read_text()
  self.assertIn('if (!station && recipe["site"])\n\t\tstation = "/obj/structure/reaction_bench"',source)
  self.assertIn('"site" = html_encode("[group["site"]]")',source)
  self.assertIn('if (reference.resource_exists(holder[1]))',source)
  self.assertIn('return list("found_in" = found_in, "id" = resource_id',source)
  screen=(ROOT/'tgui/src/interfaces/CraftingAtlas.tsx').read_text()
  for text in ("optional ? 'Also at: ' : 'Made at: '",'bench_heated:','Found in:',"'Natural feature':"):
   self.assertIn(text,screen)

 def test_item_pages_merge_the_same_recipe_in_other_materials(self):
  source=(ROOT/'code/game/mob/crafting_atlas_tgui.dm').read_text()
  # One row per kind, era and product; the materials become that row's versions.
  self.assertIn('var/list/shape = list("[recipe["kind"]]", "[recipe["era_label"]]")',source)
  for tag in ('made','used','here'):
   self.assertIn(f'merge_row(merged, "{tag}|[key]", recipe, matches, choice, recipe_id) && ++',source)
  self.assertIn('row["variant_count"] = members.len',source)
  self.assertIn('detail["family_variants"] = family_variants(reference, viewer, siblings, selected["id"], catalog, known)',source)
  self.assertIn('common &= splittext(name, " ")',source)
  self.assertIn("' versions: ' + str(row.ways)",(ROOT/'tgui/src/interfaces/CraftingAtlas.tsx').read_text())
  # The catalog really has such repeats: the hatchet is made nine ways but in three distinct manners.
  recipes=[recipe for recipe in json.loads((ROOT/'UI/crafting-atlas.json').read_text())['recipes'] if any(product['id']=='/obj/item/weapon/material/hatchet' for product in recipe['outputs'])]
  shapes={(recipe['kind'],recipe['era_label'],tuple(product['id'] for product in recipe['outputs'])) for recipe in recipes}
  self.assertEqual((len(recipes),len(shapes)),(9,3))

class AtlasTitleContract(unittest.TestCase):
 def test_titles_use_declared_names_and_never_replace_reviewed_names(self):
  import sys
  sys.path.insert(0,str(ROOT/'scripts'))
  from atlas.titles import display_titles
  files={'a.dm':'/obj/item/pelt\n\tname = "animal pelt"\n/obj/item/pelt/bear/brown\n\tname = "brown bear pelt"\n/obj/item/pelt/bear/black\n\ticon_state = "black"\n/obj/item/stack/material/wood\n\tname = "wooden plank"\n/obj/item/fork\n\tname = "[display_name] fork"\n','b.txt':'/obj/item/ignored\n\tname = "ignored"\n'}
  types={'/obj/item/pelt/bear/brown':'/obj/item/pelt/bear/brown','/obj/item/pelt/bear/black':'/obj/item/pelt/bear/black','/material/wood':'/obj/item/stack/material/wood','/obj/item/fork':'/obj/item/fork','water':'water','/obj/item/pelt':'/obj/item/pelt','/obj/item/ignored':'/obj/item/ignored'}
  names={'/obj/item/pelt/bear/brown':'brown','/obj/item/pelt/bear/black':'black','/material/wood':'wood','/obj/item/fork':'fork','water':'water','/obj/item/pelt':'reviewed pelt','/obj/item/ignored':'ignored'}
  self.assertEqual(display_titles(files,types,names),{'/obj/item/pelt/bear/brown':'brown bear pelt','/obj/item/pelt/bear/black':'animal pelt (black)'})

 def test_generated_catalog_titles_are_presentation_only(self):
  catalog=json.loads((ROOT/'UI/crafting-atlas.json').read_text())
  resources=catalog['resources']
  titled={key:value for key,value in resources.items() if 'title' in value}
  self.assertGreater(len(titled),1000)
  self.assertEqual(resources['/obj/item/clothing/suit/storage/coat/fur']['title'],'fur coat')
  self.assertNotIn('title',resources['/material/wood'])
  for key,value in titled.items():
   self.assertTrue(value['name'] and value['title'] and '[' not in value['title'],key)
  for recipe in catalog['recipes']:
   for item in recipe['inputs']+recipe['outputs']:
    self.assertNotIn('title',item)
    self.assertNotIn('[',item['name'],recipe['name'])
    self.assertNotEqual(item['name'],'generate recipes civs',recipe['name'])

if __name__=='__main__':unittest.main()
