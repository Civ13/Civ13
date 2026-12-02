"""Offline production-source projection and compatibility tests; not native DM."""
import copy,importlib.util,json,re,unittest
from pathlib import Path
spec=importlib.util.spec_from_file_location('paper_document_projection',Path(__file__).with_name('projection.py'))
projection=importlib.util.module_from_spec(spec);spec.loader.exec_module(projection)
for name in ('ROOT','SOURCE','LANG','IDS','MAXIMUM','Actor','Pen','Paper','Ref','TypePath','body','environment','project'):
 globals()[name]=getattr(projection,name)
LEGACY=json.loads((Path(__file__).parent/'fixtures/legacy.json').read_text(encoding='utf-8'))
EN='civ13:english:v1';RU='civ13:russian:v1'

class Documents(unittest.TestCase):
 def setUp(self):
  self.env,self.Service,self.languages=environment();self.actor=Actor();self.actor.languages=[self.languages[EN]];self.pen=Pen(self.actor);self.paper=Paper(self.actor,LEGACY);self.service=self.Service(self.paper,self.actor)
 def initialize(self):
  self.assertTrue(self.service.initialize(self.actor,self.pen));return self.paper.document_record
 def append(self,language=EN,kind='body',text='PRIVATE_CANARY',**changes):
  record=self.paper.document_record
  args=dict(actor=self.actor,pen=self.pen,document_id=record['document_id'],revision=record['revision'],language_id=language,kind=kind,value=text);args.update(changes)
  return self.service.append(**args)
 def test_envelope_state_controls_both_storage_clients(self):
  root=Path(ROOT)
  storage=(root/'code/game/objects/items/weapons/storage/storage.dm').read_text(encoding='utf-8')
  mail=(root/'code/game/objects/structures/mail.dm').read_text(encoding='utf-8')
  window=(root/'code/modules/storage_window/storage_window.dm').read_text(encoding='utf-8')
  strip=(root/'code/modules/storage_window/storage_strip.dm').read_text(encoding='utf-8')
  self.assertIn('return TRUE',body(storage,'/obj/item/weapon/storage/proc/storage_contents_accessible'))
  self.assertIn('return opened',body(mail,'/obj/item/weapon/storage/envelope/storage_contents_accessible'))
  self.assertIn('opened = FALSE\n\t\t\tclose_all()',body(mail,'/obj/item/weapon/storage/envelope/attack_self'))
  for name in ('proc/show_to','proc/open','proc/can_be_inserted','verb/quick_empty'):
   self.assertIn('if (!storage_contents_accessible())',body(storage,'/obj/item/weapon/storage/'+name))
  self.assertIn('!S.storage_contents_accessible()',body(window,'/proc/storage_window_access'))
  self.assertIn('storage_window_access(H, A)',body(window,'/datum/storage_window/proc/reachable'))
  self.assertIn('return I.loc == S && S.storage_contents_accessible()',body(strip,'/proc/storage_strip_take_wait'))
 def test_legacy_import_is_opaque_and_preserves_original_fields(self):
  before=copy.deepcopy(self.paper.__dict__);record=self.initialize()
  self.assertEqual(record['legacy'],{k:v for k,v in LEGACY.items() if k!='info_links'});self.assertEqual(record['legacy_policy'],'legacy_unclassified');self.assertEqual(record['sections'],[])
  for key in LEGACY:self.assertEqual(getattr(self.paper,key),before[key])
  self.assertNotIn('language_id',record['legacy']);self.assertNotIn('author',record)
  self.assertFalse(self.service.initialize(self.actor,self.pen))
 def test_explicit_language_ids_are_type_mapped_and_unknown_ids_close(self):
  self.assertEqual(len(IDS),62)
  for value in [None,1,True,[],{},'English',':e','[0x123]','civ13:unknown:v1']:
   self.assertIsNone(self.env['paper_written_language'](value))
  self.assertIs(self.env['paper_written_language'](EN),self.languages[EN])
  self.assertFalse(any(x in IDS.values() for x in ['/datum/language/ant','/datum/language/ape','/datum/language/droid','/datum/language/blackspeech']))
 def test_registry_ids_match_real_definitions_and_reject_speech_only_flags(self):
  source=(ROOT/'code/game/mob/language/earth.dm').read_text(encoding='utf-8')
  for id,path in IDS.items():
   section=re.search('^'+re.escape(path)+r'\n(.*?)(?=^/datum/language|\Z)',source,re.M|re.S)[1]
   self.assertRegex(section,r'flags\s*=\s*RESTRICTED\s*\|\s*COMMON_VERBS')
  for flag in (4,8,16,64):
   self.languages[EN].flags=flag;self.assertIsNone(self.env['paper_written_language'](EN))
 def test_mute_keeps_knowledge_universal_and_dead_do_not_grant_membership(self):
  self.actor.muted=True;self.assertTrue(self.env['paper_knows_written_language'](self.actor,EN))
  self.actor.universal_speak=True;self.actor.stat=2
  self.assertFalse(self.env['paper_knows_written_language'](self.actor,RU))
  self.actor.kind='ghost';self.assertFalse(self.env['paper_knows_written_language'](self.actor,RU))
 def test_new_typing_is_language_tagged_and_signature_comes_from_actual_pen(self):
  self.initialize();self.assertTrue(self.append());self.assertTrue(self.append(kind='signature',text='CLIENT_FORGED_VALUE'))
  sections=self.paper.document_record['sections'];self.assertEqual(sections[0]['language_id'],EN);self.assertEqual(sections[0]['text'],'PRIVATE_CANARY')
  self.assertEqual(sections[1]['text'],'Forged fixture');self.assertEqual(sections[1]['ink'],'#ffffff')
  self.assertNotEqual(sections[0]['lineage'],sections[1]['lineage']);self.assertEqual(sections[0]['version'],1)
 def test_default_changes_do_not_rewrite_sections_or_create_knowledge(self):
  self.actor.default_language=self.languages[RU]
  self.assertIsNone(self.env['paper_written_default_language'](self.actor))
  self.initialize();self.assertTrue(self.append());self.actor.languages.append(self.languages[RU])
  self.assertEqual(self.env['paper_written_default_language'](self.actor),RU)
  self.assertEqual(self.paper.document_record['sections'][0]['language_id'],EN)
  self.assertEqual({r['id'] for r in self.env['paper_written_language_choices'](self.actor)},{EN,RU})
 def test_language_knowledge_rebinds_to_actual_member_after_identity_roundtrip(self):
  clone=copy.copy(self.languages[EN]);self.assertIsNot(clone,self.languages[EN]);self.actor.languages=[clone]
  self.assertTrue(self.env['paper_knows_written_language'](self.actor,EN))
  self.initialize();self.assertTrue(self.append())
 def test_every_text_kind_is_projected_without_unknown_originals(self):
  record=self.initialize()
  for index,kind in enumerate(['body','title','field_label','field_answer','signature']):
   record['sections'].append(dict(id=str(index),lineage=str(index)*32,version=1,kind=kind,language_id=RU,text='PRIVATE_CANARY_'+kind,ink='#ffffff',tool='pen',**(dict(target='2') if kind=='field_answer' else {})))
  visible=self.service.project(self.actor);encoded=json.dumps(visible)
  self.assertNotIn('PRIVATE_CANARY',encoded);self.assertEqual(len(visible['sections']),5)
  self.assertTrue(all(s['text']=='[Unintelligible writing]' for s in visible['sections']))
  self.assertTrue(all(s['ink']=='#ffffff' for s in visible['sections']))
  self.assertEqual(visible,self.service.project(self.actor))
  self.actor.languages.append(self.languages[RU]);self.assertIn('PRIVATE_CANARY',json.dumps(self.service.project(self.actor)))
  self.actor.languages.remove(self.languages[RU]);self.assertNotIn('PRIVATE_CANARY',json.dumps(self.service.project(self.actor)))
 def test_stale_revision_document_and_legacy_drift_reject_without_changes(self):
  record=self.initialize();docid=record['document_id'];rev=record['revision'];self.assertTrue(self.append(text='First'))
  before=copy.deepcopy(self.paper.document_record);space=self.paper.free_space
  self.assertFalse(self.append(revision=rev));self.assertFalse(self.append(document_id='wrong'))
  self.paper.info+=' legacy edit';self.assertFalse(self.append())
  self.assertEqual(self.paper.document_record,before);self.assertEqual(self.paper.free_space,space)
  self.assertEqual(self.service.project(self.actor),dict(error='Legacy document changed'))
  self.assertIsNone(self.service.canonical_copy(self.actor))
 def test_runtime_href_cache_is_not_canonical_content_or_a_rebase(self):
  self.initialize();self.paper.info_links='runtime hrefs regenerated for a different native reference'
  self.assertTrue(self.append());self.assertNotIn('info_links',self.service.canonical_copy(self.actor)['legacy'])
  self.assertNotIn('runtime hrefs',json.dumps(self.service.project(self.actor)))
 def test_legacy_read_body_interpolates_authorized_snapshot_and_stamps(self):
  self.initialize();self.assertEqual(self.service.project(self.actor)['legacy_body_html'],LEGACY['info']+LEGACY['stamps'])
  self.actor.kind='ghost';self.assertEqual(self.service.project(self.actor)['legacy_body_html'],LEGACY['info']+LEGACY['stamps'])
  # stars is an inert engine seam here, not a native RNG/comprehension proof.
  self.assertEqual(self.service.project(self.actor,True)['legacy_body_html'],'*'*len(LEGACY['info'])+LEGACY['stamps'])
 def test_known_language_keeps_nonhuman_and_forced_ghost_literacy_restrictions(self):
  self.initialize();self.assertTrue(self.append(text='KNOWN_LANGUAGE_PRIVATE_CANARY'))
  self.assertTrue(self.env['paper_knows_written_language'](self.actor,EN))
  self.actor.kind='animal'
  self.assertTrue(self.service.has_access(self.actor))
  self.assertEqual(self.service.project(self.actor)['sections'][0]['text'],'[Unintelligible writing]')
  self.assertNotIn('KNOWN_LANGUAGE_PRIVATE_CANARY',json.dumps(self.service.project(self.actor)))
  self.actor.kind='ghost'
  self.assertEqual(self.service.project(self.actor)['sections'][0]['text'],'KNOWN_LANGUAGE_PRIVATE_CANARY')
  self.assertEqual(self.service.project(self.actor,True)['sections'][0]['text'],'[Unintelligible writing]')
  self.assertNotIn('KNOWN_LANGUAGE_PRIVATE_CANARY',json.dumps(self.service.project(self.actor,True)))
 def test_last_guard_rechecks_state_after_signature_callback(self):
  for change in ('language','pen','legacy'):
   with self.subTest(change=change):
    self.setUp();record=self.initialize();before=copy.deepcopy(record);space=self.paper.free_space
    def signature(actor):
     if change=='language':actor.languages=[]
     elif change=='pen':actor.active=None
     else:self.paper.info+=' external edit'
     return 'Callback fixture'
    self.pen.get_signature=signature
    self.assertFalse(self.append(kind='signature'))
    self.assertEqual(self.paper.document_record,before);self.assertEqual(self.paper.free_space,space)
 def test_actor_pen_language_capacity_and_field_mutation_guards(self):
  self.initialize();before=copy.deepcopy(self.paper.document_record)
  for change in [dict(language=RU),dict(kind='field_answer'),dict(text='x'*3073)]:self.assertFalse(self.append(**change))
  self.actor.stat=1;self.assertFalse(self.append());self.actor.stat=0
  self.actor.bound=True;self.assertFalse(self.append());self.actor.bound=False
  self.actor.active=None;self.assertFalse(self.append());self.actor.active=self.pen
  self.pen.loc=object();self.assertFalse(self.append());self.pen.loc=self.actor
  self.assertEqual(before,self.paper.document_record)
 def test_logout_transfer_deleted_item_and_closed_container_reject(self):
  self.initialize();other=Actor();self.actor.client.mob=other;self.assertFalse(self.append());self.assertIsNone(self.service.project(self.actor));self.actor.client.mob=self.actor
  self.paper.gc_destroyed=True;self.assertFalse(self.append());self.paper.gc_destroyed=False
  holder=Ref();holder.kind='envelope';holder.loc=self.actor;holder.opened=False;holder.gc_destroyed=False;self.paper.loc=holder
  self.assertFalse(self.append());self.assertIsNone(self.service.project(self.actor))
  holder.kind='folder';self.assertIsNotNone(self.service.project(self.actor));holder.loc=other;self.assertIsNone(self.service.project(self.actor))
  holder.loc=self.actor;holder.gc_destroyed=True;self.assertIsNone(self.service.project(self.actor))
 def test_reconnected_client_cannot_reuse_old_request_context(self):
  self.initialize();old_client=self.actor.client;self.actor.client=Ref();self.actor.client.mob=self.actor
  self.assertFalse(self.append());self.assertIsNone(self.service.project(self.actor));self.assertIsNone(self.service.canonical_copy(self.actor))
  self.actor.client=old_client;self.assertIsNotNone(self.service.canonical_copy(self.actor))
 def test_malformed_records_fail_closed_without_repair_or_prefix(self):
  record=self.initialize()
  for mutate in [lambda r:r.update(schema_version=2),lambda r:r.update(unknown='x'),lambda r:r.update(sections=['not a section']),lambda r:r.update(legacy_policy='english')]:
   bad=copy.deepcopy(record);mutate(bad);self.paper.document_record=bad
   self.assertEqual(self.service.project(self.actor),dict(error='Unsupported document format'))
   self.assertEqual(self.paper.document_record,bad)
  self.paper.document_record=record;self.assertTrue(self.append());bad=copy.deepcopy(self.paper.document_record);bad['sections'][0]['language_id']='unknown';self.paper.document_record=bad
  self.assertNotIn('PRIVATE_CANARY',json.dumps(self.service.project(self.actor)))
 def test_bounded_deep_copy_keeps_bytes_types_and_does_not_alias(self):
  budget=self.env['new_budget']();source=dict(text=LEGACY['info'],paths=[TypePath('/obj/item/weapon/stamp')],nested=[dict(x='日本語 🚢')])
  result=self.env['paper_document_copy'](source,budget);self.assertTrue(budget.valid);self.assertEqual(source,result)
  result['nested'][0]['x']='changed';self.assertEqual(source['nested'][0]['x'],'日本語 🚢');self.assertIsInstance(result['paths'][0],TypePath)
  for invalid in [Ref(),'x'*131073]:
   budget=self.env['new_budget']();self.assertIsNone(self.env['paper_document_copy'](invalid,budget));self.assertFalse(budget.valid)
  cyclic=[];cyclic.append(cyclic);budget=self.env['new_budget']();self.assertIsNone(self.env['paper_document_copy'](cyclic,budget));self.assertFalse(budget.valid)
 def test_canonical_copy_retains_language_lineage_and_has_no_character_progress(self):
  self.initialize();self.assertTrue(self.append());canonical=self.service.canonical_copy(self.actor);visible=self.service.project(Actor())
  self.assertIsNone(visible);self.assertEqual(canonical,self.paper.document_record);self.assertIsNot(canonical,self.paper.document_record)
  self.assertNotIn('study',canonical);self.assertNotIn('ckey',json.dumps(canonical))
  for _ in range(5):canonical=json.loads(json.dumps(canonical,ensure_ascii=False));self.assertTrue(self.env['paper_document_record_valid'](canonical))
  self.assertEqual(canonical['sections'][0]['lineage'],self.paper.document_record['sections'][0]['lineage'])
 def test_all_128_sections_append_validate_project_and_copy_then_129_is_atomic(self):
  for legacy_nodes in (0,990,1005):
   with self.subTest(legacy_nodes=legacy_nodes):
    self.setUp();self.check_section_capacity(legacy_nodes)
 def check_section_capacity(self,legacy_nodes):
  # Cover ordinary, nearly full and exactly full legacy snapshot budgets.
  self.paper.ico=[0]*legacy_nodes
  self.initialize();start_space=self.paper.free_space
  if legacy_nodes==1005:
   budget=self.env['new_budget']();self.env['paper_document_copy'](self.paper.document_record['legacy'],budget)
   self.assertTrue(budget.valid);self.assertEqual(budget.nodes_left,0)
  for index in range(128):
   with self.subTest(section=index+1):
    self.assertTrue(self.append(text='x'))
    self.assertTrue(self.env['paper_document_record_valid'](self.paper.document_record))
    visible=self.service.project(self.actor)
    self.assertEqual(len(visible['sections']),index+1)
    self.assertEqual(visible['sections'][-1]['text'],'x')
    canonical=self.service.canonical_copy(self.actor)
    self.assertEqual(canonical,self.paper.document_record)
    self.assertIsNot(canonical,self.paper.document_record)
  self.assertEqual(self.paper.free_space,start_space-128)
  before=copy.deepcopy(self.paper.document_record);space=self.paper.free_space
  self.assertFalse(self.append(text='x'))
  self.assertEqual(self.paper.document_record,before);self.assertEqual(self.paper.free_space,space)
  self.assertEqual(self.paper.document_record['revision'],129)
 def test_legacy_budget_stays_1024_and_record_budget_is_separately_bounded(self):
  self.assertEqual(self.env['new_budget']().nodes_left,1024)
  self.assertEqual(self.env['new_record_budget']().nodes_left,4096)
  self.assertEqual(self.env['new_record_budget']().units_left,131072)
  self.paper.ico=[0]*1024
  self.assertIsNone(self.env['paper_document_legacy_snapshot'](self.paper))
  self.assertFalse(self.service.initialize(self.actor,self.pen))
  self.assertIsNone(self.paper.document_record)
  for factory,limit in [('new_budget',1024),('new_record_budget',4096)]:
   budget=self.env[factory]();self.assertIsNone(self.env['paper_document_copy']([0]*limit,budget));self.assertFalse(budget.valid)
 def test_record_copy_rejects_deep_cyclic_runtime_and_oversized_values(self):
  deep='leaf'
  for _ in range(17):deep=[deep]
  cyclic=[];cyclic.append(cyclic)
  for invalid in [deep,cyclic,Ref(),'x'*131073]:
   with self.subTest(kind=type(invalid).__name__):
    budget=self.env['new_record_budget']()
    self.assertIsNone(self.env['paper_document_copy'](invalid,budget));self.assertFalse(budget.valid)
  self.initialize();before=copy.deepcopy(self.paper.document_record)
  for invalid in [deep,cyclic,Ref(),'x'*131073]:
   bad=copy.deepcopy(before);bad['legacy']['ico']=invalid;self.paper.document_record=bad
   self.assertFalse(self.env['paper_document_record_valid'](bad))
   self.assertEqual(self.service.project(self.actor),dict(error='Unsupported document format'))
   self.assertIsNone(self.service.canonical_copy(self.actor))
  self.paper.document_record=before
 def test_larger_record_budget_keeps_text_and_capacity_guards(self):
  self.paper.free_space=MAXIMUM
  self.initialize();self.assertTrue(self.append(text='x'*(MAXIMUM-1)))
  before=copy.deepcopy(self.paper.document_record);space=self.paper.free_space
  self.assertFalse(self.append(text='xx'))
  self.assertEqual(self.paper.document_record,before);self.assertEqual(self.paper.free_space,space)
  self.assertTrue(self.append(text='x'))
  self.assertFalse(self.append(text='x'))
 def test_character_and_utf8_length_adapters_do_not_change_stored_unicode(self):
  for bytes_mode in (False,True):
   env,Service,langs=environment(bytes_mode);actor=Actor();actor.languages=[langs[EN]];pen=Pen(actor);paper=Paper(actor,LEGACY);service=Service(paper,actor)
   self.assertTrue(service.initialize(actor,pen));r=paper.document_record
   self.assertTrue(service.append(actor,pen,r['document_id'],r['revision'],EN,'body','日本語 🚢'))
   self.assertEqual(paper.document_record['sections'][0]['text'],'日本語 🚢')
 def test_runtime_service_never_persists_and_typed_authoring_stays_unwired(self):
  self.assertIn('should_save = FALSE',SOURCE.split('/datum/paper_document_service',1)[1])
  self.assertIn('return (key in list("paper", "controller", "control_client")) || ..()',SOURCE)
  self.assertIn('var/list/document_record = null',SOURCE)
  saving=(ROOT/'code/modules/persistence/functions.dm').read_text()
  self.assertIn('src.vars[key] != initial(src.vars[key])',saving)
  self.assertNotIn('/obj/item/weapon/paper/get_saved_vars',SOURCE)
  for forbidden in ['hear_say(','.scramble(','partial_languages','add_language(','do_after(','Topic(','browse(','receiveUpdateData','sleep(']:self.assertNotIn(forbidden,SOURCE)
  includes=(ROOT/'civ13.dme').read_text();self.assertIn('paperwork\\document.dm',includes)
 def test_projection_rejects_unknown_effect_boundary(self):
  bad=SOURCE.replace('return has_access(actor, TRUE)','sleep(1)\n\treturn has_access(actor, TRUE)')
  with self.assertRaises(AssertionError):project(bad,'/datum/paper_document_service/proc/can_mutate','self,actor,pen',self.env,True)

class EnvelopeAppearance(unittest.TestCase):
 def test_insertion_and_removal_preserve_icon_rules(self):
  from types import SimpleNamespace
  adapter_spec=importlib.util.spec_from_file_location('envelope_source_adapter',ROOT/'tests/primitive_woodworking/source_adapter.py')
  adapter=importlib.util.module_from_spec(adapter_spec);adapter_spec.loader.exec_module(adapter)
  source=(ROOT/'code/game/objects/structures/mail.dm').read_text(encoding='utf-8')
  source=re.sub(r'\bif\(', 'if (', source)
  base='/obj/item/weapon/storage/envelope'
  helper,_=adapter.compile_body(source,base+'/proc/refresh_envelope_contents_icon(',
   'self,clear_when_empty=False',dict(locate=lambda path:path),('knifed','icon_state','contents'))
  paper='/obj/item/weapon/paper';photo='/obj/item/weapon/photo'
  for removal in (False,True):
   declaration=base+('/remove_from_storage(' if removal else '/handle_item_insertion(')
   for knifed in (False,True):
    for has_paper in (False,True):
     for has_photo in (False,True):
      for initial in ('envelope_closed','sentinel'):
       with self.subTest(removal=removal,knifed=knifed,paper=has_paper,photo=has_photo,initial=initial):
        envelope=SimpleNamespace(knifed=knifed,icon_state=initial,
                                 contents={path for path,present in ((paper,has_paper),(photo,has_photo)) if present})
        parent_calls=[]
        env=dict(parent_new=lambda:parent_calls.append(envelope.icon_state),
                 refresh_envelope_contents_icon=lambda clear=False:helper(envelope,clear))
        action,_=adapter.compile_body(source,declaration,'self,W,prevent_warning',env)
        self.assertTrue(action(envelope,None,False));self.assertEqual(parent_calls,[initial])
        expected=('envelope_knifed' if knifed else 'envelope_letter_photo' if has_paper and has_photo
                  else 'envelope_letter' if has_paper else 'envelope_photo' if has_photo
                  else 'envelope_empty' if removal else initial)
        self.assertEqual(envelope.icon_state,expected)

 def test_seal_application_and_load_preserve_colour_and_state(self):
  from types import SimpleNamespace
  adapter_spec=importlib.util.spec_from_file_location('wax_seal_source_adapter',ROOT/'tests/primitive_woodworking/source_adapter.py')
  adapter=importlib.util.module_from_spec(adapter_spec);adapter_spec.loader.exec_module(adapter)
  envelope_type='/obj/item/weapon/storage/envelope'
  mail=(ROOT/'code/game/objects/structures/mail.dm').read_text(encoding='utf-8')
  wax=(ROOT/'code/modules/1713/sealing_wax.dm').read_text(encoding='utf-8')
  # Translate only these DM image arguments and text interpolations for the projection.
  mail=mail.replace('"icon" = ', 'icon=').replace('"icon_state" = ', 'icon_state=')
  mail=re.sub(r'"([^"\n]*\[wax\][^"\n]*)"',lambda literal:'f"'+literal[1].replace('[wax]','{wax}')+'"',mail)
  colours,_=adapter.compile_body(wax,'/proc/sealing_wax_colours(','',dict(list=lambda *args:list(args)))
  palette=('red','black','blue','green','pink','white')
  self.assertEqual(tuple(colours()),palette)
  def image(icon,icon_state):
   return [(icon,icon_state)]
  seal_image,_=adapter.compile_body(mail,envelope_type+'/proc/wax_seal_image(','self,wax',dict(image=image))
  parent_calls=[]
  env=dict(sealing_wax_colours=colours,wax_seal_image=lambda colour:seal_image(None,colour),
           parent_new=lambda:parent_calls.append('after_load'))
  fields=('overlays','desc','sealed','wax_colour')
  apply_seal,_=adapter.compile_body(mail,envelope_type+'/proc/apply_wax_seal(','self,wax',env,fields)
  after_load,_=adapter.compile_body(mail,envelope_type+'/after_load(','self',env,fields)
  for colour in palette:
   with self.subTest(operation='apply',colour=colour):
    envelope=SimpleNamespace(overlays=['contents'],desc='Original',sealed=False,wax_colour=None)
    apply_seal(envelope,colour)
    self.assertTrue(envelope.sealed)
    self.assertEqual(envelope.wax_colour,colour)
    self.assertEqual(envelope.desc,f'Original<br>This envelope has been sealed with {colour} wax.')
    self.assertEqual(envelope.overlays,['contents',('icons/obj/mail.dmi',f'wax_seal_{colour}')])
  for colour in (*palette,None,'cancel','old-colour'):
   for sealed in (False,True):
    with self.subTest(operation='load',colour=colour,sealed=sealed):
     envelope=SimpleNamespace(overlays=['contents'],desc='Saved description',sealed=sealed,wax_colour=colour)
     parent_calls.clear()
     after_load(envelope)
     expected=['contents']
     if sealed and colour in palette:
      expected.append(('icons/obj/mail.dmi',f'wax_seal_{colour}'))
     self.assertEqual(envelope.overlays,expected)
     self.assertEqual((envelope.desc,envelope.sealed,envelope.wax_colour),('Saved description',sealed,colour))
     self.assertEqual(parent_calls,['after_load'])

if __name__=='__main__':unittest.main()
