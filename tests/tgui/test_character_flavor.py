"""Static flavor reader source/lease contracts; no native DM acceptance."""
from pathlib import Path
import re,unittest
import reader_base
from types import SimpleNamespace as Obj
ROOT=Path(__file__).resolve().parents[2]
SOURCE=(ROOT/'code/game/mob/flavor_reader.dm').read_text(encoding='utf-8')
MOB=(ROOT/'code/game/mob/mob.dm').read_text(encoding='utf-8')
def proc(source,signature):
 match=re.search('^'+re.escape(signature)+r'\n((?:\t[^\n]*\n|\n)*)',source,re.M)
 assert match,'Missing proc '+signature
 return match[1]
class CharacterFlavorContract(unittest.TestCase):
 def test_exact_original_topic_and_visibility_gate_are_preserved(self):
  original=(ROOT/'tests/tgui/fixtures/flavor-legacy-topic.dm.txt').read_text(encoding='utf-8').rstrip('\n')
  current='/mob/Topic(href, href_list)\n'+proc(MOB,'/mob/Topic(href, href_list)')
  # #4308 routed classic windows through show_browse(); map it back to the frozen preimage.
  self.assertEqual(current.count('\n\t\tshow_browse(src, null, t1)'),0)
  self.assertEqual(current.count('\n\t\t\tshow_browse(src, null, t1)'),1)
  self.assertIn('\tif (href_list["mach_close"])\n\t\tif (usr == src)\n',current)
  self.assertIn('\tif (href_list["flavor_change"])\n\t\tif (usr == src)\n',current)
  current=current.replace('\tif (href_list["mach_close"])\n\t\tif (usr == src)\n\t\t\tvar/t1 = text("window=[href_list["mach_close"]]")\n\t\t\tunset_using_object()\n\t\t\tshow_browse(src, null, t1)','\tif (href_list["mach_close"])\n\t\tvar/t1 = text("window=[href_list["mach_close"]]")\n\t\tunset_using_object()\n\t\tsrc << browse(null, t1)')
  current=current.replace('\tif (href_list["flavor_change"])\n\t\tif (usr == src)\n\t\t\tupdate_flavor_text()','\tif (href_list["flavor_change"])\n\t\tupdate_flavor_text()')
  start=current.index('\t\t\tvar/legacy_snapshot = ');end=current.index('\n',current.index('\t\t\t\tonclose(usr, window_name)',start))
  old='\t\t\tusr << browse(text("<HTML><HEAD><TITLE>[]</TITLE></HEAD><BODY><TT>[]</TT></BODY></HTML>", name, replacetext(flavor_text, "\\n", "<BR>")), "window=[window_name];size=500x200")\n\t\t\tonclose(usr, window_name)'
  self.assertEqual((current[:start]+old+current[end:]).rstrip('\n'),original)
  self.assertLess(current.index('if (src in view(usr))'),current.index('var/legacy_snapshot'))
  self.assertIn('!hascall(src, "present_character_flavor_ui") || !call(src, "present_character_flavor_ui")(usr, legacy_snapshot)',current)
 def test_editor_cancel_and_preview_face_filter_are_not_reimplemented(self):
  editor=proc(MOB,'/mob/proc/update_flavor_text()')
  prompt=editor.index('var/response = player_input(usr,')
  cancel=editor.index('if (isnull(response))\n\t\treturn',prompt)
  clean=editor.index('sanitize(response, extra = FALSE)',cancel)
  self.assertIn('"message", null, TRUE)',editor[prompt:cancel])
  self.assertIn('flavor_text = msg',editor[clean:])
  self.assertNotIn('flavor_change',SOURCE);self.assertNotIn('flavor_text =',SOURCE)
  human=(ROOT/'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
  self.assertIn('if (C.body_parts_covered & FACE)',proc(human,'/mob/living/human/print_flavor_text(var/shrink = TRUE)'))
 def test_examine_normalizes_decoded_characters_and_reencodes_before_render(self):
  base=proc(MOB,'/mob/proc/print_flavor_text()')
  self.assertIn('var/shown = shown_flavor_text()',base)
  decoded=base.index('html_decode(shown)')
  self.assertLess(decoded,base.index('length_char(msg) <= 200'))
  self.assertIn('[html_encode(msg)]',base)
  self.assertIn('html_encode(copytext_char(msg, 1, 197))',base)
  self.assertIn('flavor_more=1',base)
  self.assertNotIn('copytext_preserve_html',base)
  human=(ROOT/'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
  preview=proc(human,'/mob/living/human/print_flavor_text(var/shrink = TRUE)')
  self.assertLess(preview.index('if (C.body_parts_covered & FACE)'),preview.index('return ..()'))
  self.assertNotIn('html_decode',preview)
  examine=(ROOT/'code/game/mob/living/carbon/human/examine.dm').read_text(encoding='utf-8')
  self.assertIn('if (print_flavor_text())',examine)
 def test_admission_precedes_capture_and_canonical_budget_fallback_is_complete(self):
  opened=proc(SOURCE,'/mob/proc/present_character_flavor_ui(mob/viewer, legacy_snapshot)')
  for marker in ('!nano_viewer_present(viewer) || !(src in view(viewer))','var/shown = shown_flavor_text()','length(shown) + length(encoded_name) <= 65536','html_encode(html_decode(shown)) == shown','lines.len > 2048','ui.legacy_snapshot = legacy_snapshot','if (!modern)','ui.plain_page = TRUE','ui.set_initial_data(list())','"name" = encoded_name, "text" = shown'):
   self.assertIn(marker,opened)
  self.assertLess(opened.index('!nano_viewer_present(viewer)'),opened.index('html_encode('))
  self.assertLess(opened.index('ui.legacy_snapshot = legacy_snapshot'),opened.index('ui.open()'))
  self.assertNotRegex(opened,r'copytext\(|strip_html|set_auto_update|spawn\(')
 def test_exact_reader_target_lease_allows_ghost_dead_and_disconnected_subject(self):
  # The shared guard is the whole rule: the flavor reader adds none of its own.
  self.assertIsNone(reader_base.rule(SOURCE,'character_flavor'))
  def allowed(subject,source,user,reader):return reader_base.allowed(subject,source,user,reader,connected=bool(user and user.client))
  target=Obj(client=None);reader=Obj(client=True,stat=2);other=Obj(client=True,stat=2)
  self.assertTrue(allowed(target,target,reader,reader))
  self.assertFalse(allowed(target,target,other,reader));self.assertFalse(allowed(target,other,reader,reader))
  reader.client=None;self.assertFalse(allowed(target,target,reader,reader))
  # Real transfer order: a new mob before and after client linkage cannot use
  # the old reader lease. Explicit More is required to make its own new lease.
  new_body=Obj(client=None);self.assertFalse(allowed(target,target,new_body,reader))
  new_body.client=True;self.assertFalse(allowed(target,target,new_body,reader));self.assertTrue(allowed(target,target,new_body,new_body))
  self.assertNotIn('view(',reader_base.STATE)
 def test_cached_html_owner_guard_no_polling_domain_actions_or_close_side_effect(self):
  self.assertIn('fixed_classic_page = TRUE',SOURCE.split('/datum/nanoui/tgui/snapshot/character_flavor\n',1)[1])
  html=reader_base.GET_HTML
  self.assertIn('state.can_use_topic(src_object, user) == STATUS_CLOSE',html)
  self.assertLess(html.index('can_use_topic'),html.index('return legacy_snapshot'))
  update=reader_base.UPDATE
  self.assertNotIn('flavor_text',update);self.assertNotIn('present_character_flavor_ui',update)
  for marker in ('ui.use_on_close_logic(FALSE)','if (reader_closed)\n\t\treturn','reader_closed = TRUE','legacy_snapshot = null','return ..()'):self.assertIn(marker,SOURCE+reader_base.BASE)
  self.assertNotRegex(SOURCE,r'using_object|set_auto_update|spawn\(|/Topic\(')
  self.assertNotIn('character_flavor.tmpl',(ROOT/'code/modules/nano/tgui.dm').read_text())
  self.assertIn('code/game/mob/flavor_reader.dm',(ROOT/'.github/workflows/tgui.yml').read_text())
 def test_human_topic_self_guards_and_examine_bounds(self):
  human=(ROOT/'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
  topic=proc(human,'/mob/living/human/Topic(href, href_list)')
  refresh=topic.split('if (href_list["refresh"])',1)[1].split('\n\tif (href_list["mach_close"])',1)[0]
  self.assertIn('usr == src && (ismob(using_object))',refresh)
  close=topic.split('if (href_list["mach_close"])',1)[1].split('\n\tif (href_list["item"])',1)[0]
  self.assertIn('if (usr == src)\n\t\t\tvar/t1 = text("window=[]", href_list["mach_close"])',close)
  item=topic.split('if (href_list["item"])',1)[1].split('\n\tif (href_list["lookitem"])',1)[0]
  self.assertNotIn('usr == src',item)
  self.assertIn('handle_strip(href_list["item"],usr)',item)
  lookitem=topic.split('if (href_list["lookitem"])',1)[1].split('\n\tif (href_list["lookmob"])',1)[0]
  self.assertIn('if (usr == src)',lookitem)
  self.assertIn('if (istype(I, /obj/item) && ((I in view(src)) || (I in GetAllContents())))',lookitem)
  lookmob=topic.split('if (href_list["lookmob"])',1)[1].split('\n\t..()',1)[0]
  self.assertIn('if (usr == src)',lookmob)
  self.assertIn('if (istype(M, /mob) && (M in view(src)))',lookmob)
 def test_limb_name_checks_in_blast_and_dismemberment(self):
  human=(ROOT/'code/game/mob/living/carbon/human/human.dm').read_text(encoding='utf-8')
  ex_act=proc(human,'/mob/living/human/ex_act(severity)')
  self.assertIn('switch(temp.limb_name)',ex_act)
  self.assertNotIn('switch(temp.name)',ex_act)
  for limb in ('head','chest','l_arm','r_arm','l_leg','r_leg','r_foot','l_foot','r_hand','l_hand'):
   self.assertEqual(ex_act.count(f'if ("{limb}")'),1,limb)
  defense=(ROOT/'code/game/mob/living/carbon/human/human_defense.dm').read_text(encoding='utf-8')
  self.assertIn('affecting.limb_name != "groin"',defense)
  self.assertNotIn('affecting.name != "groin"',defense)
if __name__=='__main__':unittest.main()
