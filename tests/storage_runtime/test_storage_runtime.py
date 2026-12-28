"""Storage-session and legacy-import projections; no BYOND or live state."""
import importlib.util
from math import ceil
from pathlib import Path
import re
import unittest
from types import SimpleNamespace
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('storage_source_adapter', ROOT/'tests/save_movement/source_adapter.py')
A = importlib.util.module_from_spec(spec)
spec.loader.exec_module(A)
A.FIELDS += ('boxes','storage_start','storage_continue','storage_end','closer','contents',
             'ground_stock','is_seeing','storage_slots','use_sound','loc','hide_from','show_to','orient2hud','s_active',
             'stored_start','stored_continue','stored_end','ensure_storage_controls','storage_contents_accessible')
STORAGE = (ROOT/'code/game/objects/items/weapons/storage/storage.dm').read_text(encoding='utf8')
PERSISTENCE = (ROOT/'code/modules/persistence/functions.dm').read_text(encoding='utf8')
SAVING = (ROOT/'code/modules/persistence/saving.dm').read_text(encoding='utf8')
LOADING = (ROOT/'code/modules/persistence/loading.dm').read_text(encoding='utf8')
SLEEP = (ROOT/'code/game/mob/living/carbon/human/human_helpers.dm').read_text(encoding='utf8')
BED = (ROOT/'code/modules/persistence/bed_return.dm').read_text(encoding='utf8')
LOGIN = (ROOT/'code/game/mob/login.dm').read_text(encoding='utf8')
RUNTIME_CONTROLS = ('is_seeing','boxes','storage_start','storage_continue','storage_end',
                    'stored_start','stored_continue','stored_end','closer')

def body(source, declaration):
    return A.extract(source, declaration)

def storage_filter(source=STORAGE, parent=lambda key: False):
    actual=body(source,'/obj/item/weapon/storage/persistence_runtime_var')
    assert actual.count('return ..()') == 1
    projected='/fixture(key)\n'+actual.replace('return ..()', 'return parent_runtime(key)')+'\n'
    return A.project(projected,'/fixture','key',{'list':lambda *values: values,'parent_runtime':parent})

class DMList(set):
    def __bool__(self):return True  # BYOND empty lists remain non-null datums.
    def Copy(self):return DMList(self)
    def __isub__(self, item):
        if isinstance(item,(list,set,tuple)):self.difference_update(item)
        else:self.discard(item)
        return self
    def __ior__(self, item):
        if isinstance(item,(list,set,tuple)):self.update(item)
        else:self.add(item)
        return self
    def __iadd__(self, item):
        return self.__ior__(item)

class Control:
    def __init__(self):self.icon=None
class Item:
    def on_found(self,user):return False
class FakeBag:
    def __init__(self):
        for name in RUNTIME_CONTROLS[1:]:setattr(self,name,Control())
        self.ground_stock=None;self.is_seeing=DMList();self.contents=[Item()];self.storage_slots=1
        self.use_sound=None;self.loc=None
    def __iter__(self):return iter(self.contents)
    def orient2hud(self,user):
        # Inert boundary retains the actual layout code's closer dereference.
        self.closer.screen_loc='fixture'
class Actor:
    def __init__(self):
        self.s_active=None;self.client=SimpleNamespace(screen=DMList(),prefs=SimpleNamespace(UI_file='ui'))

def install_storage(source=STORAGE):
    # The storage window hands bags to its own screen only for real players; these fixtures keep the strip.
    env={'window_viewer':lambda viewer:viewer is not None and viewer.client is not None,'discord_play_session':lambda viewer:None,'typed_iter':lambda xs,kind: xs,'playsound':lambda *args:None,'storage_window_open':lambda *args:False,'ishuman':lambda *args:False,'storage_strip_hint':lambda *args:None,'storage_strip_apply':lambda *args:None,'storage_strip_closed':lambda *args:None,
         'new_screen':Control,'new_obj':Control,'list':DMList}
    source=source.replace('new /obj/screen/storage(  )','new_screen()')
    source=source.replace('new /obj/screen/close(  )','new_screen()')
    source=source.replace('new /obj //','new_obj() //').replace('new /obj\n','new_obj()\n')
    FakeBag.storage_contents_accessible = A.project(source,'/obj/item/weapon/storage/proc/storage_contents_accessible','src',env,method=True)
    for name in ('hide_from','close','show_to','ensure_storage_controls','open'):
        fn=A.project(source,'/obj/item/weapon/storage/proc/'+name,'src' if name=='ensure_storage_controls' else 'src,user',env,method=True)
        setattr(FakeBag,name,fn)

class StorageRuntime(unittest.TestCase):
    def test_booze_bible_accepts_its_removed_beer_without_bypassing_storage_limits(self):
        bible = (ROOT/'code/game/objects/items/weapons/storage/bible.dm').read_text(encoding='utf8')
        bottle = (ROOT/'code/modules/reagents/reagent_containers/food/drinks/bottle.dm').read_text(encoding='utf8')
        sizes = (ROOT/'code/__defines/inventory_sizes.dm').read_text(encoding='utf8')
        constants = {name: int(value) for name,value in re.findall(
            r'(?m)^#define (ITEM_SIZE_\w+)\s+(\d+)\s*$', sizes)}

        def inherited(source, paths, field, initial=None):
            value = initial
            for path in paths:
                match = re.search(r'(?m)^'+re.escape(path)+r'\s*\n((?:\t[^\n]*\n|\s*\n)*)', source)
                self.assertIsNotNone(match, path)
                assignment = re.search(r'(?m)^\t(?:var/)?'+field+r'\s*=\s*(\w+)', match[1])
                if assignment:
                    token = assignment[1]
                    value = constants[token] if token in constants else int(token)
            return value

        bible_type = '/obj/item/weapon/storage/bible'
        beer_type = '/obj/item/weapon/reagent_containers/food/drinks/bottle'
        beer_size = inherited(bottle, (beer_type, beer_type+'/small', beer_type+'/small/beer'), 'w_class')
        bible_size = inherited(bible, (bible_type,), 'w_class')
        normal_limit = inherited(bible, (bible_type,), 'max_w_class')
        booze_limit = inherited(bible, (bible_type, bible_type+'/booze'), 'max_w_class')
        capacity = inherited(STORAGE, ('/obj/item/weapon/storage',), 'max_storage_space')
        created = body(bible, bible_type+'/booze/New').count('new '+beer_type+'/small/beer(src)')
        self.assertEqual(created, 2)

        class Contents(list):
            @property
            def len(self): return len(self)
        class StoredItem:
            def __init__(self, size):
                self.w_class=size; self.storage_cost=None; self.anchored=False
            type = 'item'
        class StorageType: pass
        A.FIELDS += ('storage_cost','w_class','max_w_class','max_storage_space','can_hold','cant_hold')
        StoredItem.get_storage_cost = A.project(STORAGE, '/obj/item/proc/get_storage_cost', 'src',
                                                dict(constants), method=True)
        class Bag:
            storage_contents_accessible = A.project(STORAGE, '/obj/item/weapon/storage/proc/storage_contents_accessible', 'src', {}, method=True)
            def __init__(self, limit, items):
                self.loc=None; self.storage_slots=None; self.contents=Contents(items)
                self.can_hold=Contents(); self.cant_hold=Contents()
                self.max_w_class=limit; self.max_storage_space=capacity; self.w_class=bible_size

        # Project the complete real admission proc; the fake engine supplies only type checks
        # and messages. The path literal is an engine type, represented by StorageType here.
        admission = body(STORAGE, '/obj/item/weapon/storage/proc/can_be_inserted')
        admission = admission.replace('/obj/item/weapon/storage)', 'StorageType)')
        source = '/fixture(W, stop_messages)\n'+admission+'\n'
        env = {'usr':None, 'StorageType':StorageType, 'typed_iter':lambda xs,kind:xs,
               'istype':lambda item,kind=StoredItem:isinstance(item,kind),
               'to_chat':lambda *args:None, 'storage_stack_fits':lambda *args:False}
        accept = A.project(source, '/fixture', 'src,W,stop_messages', env, method=True)
        removed, remaining = StoredItem(beer_size), StoredItem(beer_size)
        booze = Bag(booze_limit, [remaining])
        self.assertTrue(accept(booze, removed, True))
        prior, changed = re.subn(r'(?m)(^/obj/item/weapon/storage/bible/booze\n(?:\t[^\n]*\n)*?)\tmax_w_class\s*=\s*ITEM_SIZE_NORMAL\s*\n', r'\1', bible, count=1)
        self.assertEqual(changed, 1)
        prior_limit = inherited(prior, (bible_type, bible_type+'/booze'), 'max_w_class')
        self.assertFalse(accept(Bag(prior_limit, [remaining]), removed, True))
        self.assertFalse(accept(Bag(normal_limit, []), removed, True))
        self.assertTrue(accept(Bag(normal_limit, []), StoredItem(constants['ITEM_SIZE_SMALL']), True))
        self.assertFalse(accept(booze, StoredItem(constants['ITEM_SIZE_LARGE']), True))
        booze.contents.append(removed)
        self.assertFalse(accept(booze, StoredItem(constants['ITEM_SIZE_SMALL']), True))

    def test_legacy_null_control_breaks_reopen_but_guard_preserves_constructor(self):
        self.assertIn('if (src.vars[key] != initial(src.vars[key])',PERSISTENCE)
        self.assertRegex(PERSISTENCE,r'/obj/screen\s+should_save = FALSE')
        for name in ('boxes','storage_start','storage_continue','storage_end','closer'):
            self.assertRegex(STORAGE,r'(?m)^\s*'+name+r' = new /obj/screen')
        for proc in ('/obj/item/weapon/storage/proc/slot_orient_objs','/obj/item/weapon/storage/proc/space_orient_objs'):
            self.assertIn('closer.screen_loc =',body(STORAGE,proc))
        prior=STORAGE.replace('var/rebuilt_controls = ensure_storage_controls()', 'var/rebuilt_controls = FALSE')
        install_storage(prior);user=Actor();broken=FakeBag();broken.closer=None
        with self.assertRaises(AttributeError):broken.open(user)
        install_storage();repaired=FakeBag();original=repaired.closer
        if not storage_filter()('closer'):repaired.closer=None
        repaired.open(user)
        self.assertIs(repaired.closer,original);self.assertIs(user.s_active,repaired)

    def test_all_null_controls_recover_and_reopen_without_replacing_items(self):
        install_storage();user=Actor();bag=FakeBag();items=list(bag.contents)
        for key in RUNTIME_CONTROLS:setattr(bag,key,None)
        bag.open(user)
        self.assertIs(user.s_active,bag);self.assertEqual(bag.contents,items)
        self.assertTrue(all(getattr(bag,key) is not None for key in RUNTIME_CONTROLS))
        self.assertIs(bag.boxes.master,bag);self.assertIs(bag.closer.master,bag)
        self.assertIn(items[0],user.client.screen)
        first={key:getattr(bag,key) for key in RUNTIME_CONTROLS}
        bag.open(user)
        for key in RUNTIME_CONTROLS:self.assertIs(getattr(bag,key),first[key],key)
        self.assertEqual(bag.contents,items);self.assertIs(user.s_active,bag)

    def test_partial_recovery_preserves_valid_control_identity(self):
        install_storage();user=Actor();bag=FakeBag()
        before={key:getattr(bag,key) for key in RUNTIME_CONTROLS}
        for key in ('storage_start','stored_continue','closer'):setattr(bag,key,None)
        bag.open(user)
        for key in RUNTIME_CONTROLS:
            if key in ('storage_start','stored_continue','closer'):
                self.assertIsNotNone(getattr(bag,key));self.assertIsNot(getattr(bag,key),before[key])
            else:self.assertIs(getattr(bag,key),before[key],key)
        self.assertIs(bag.storage_start.master,bag);self.assertIs(bag.closer.master,bag)

    def test_recovery_refreshes_active_viewer_without_disturbing_other_bag(self):
        install_storage(); first=Actor();opener=Actor();stale=Actor();bag=FakeBag();other=FakeBag()
        bag.open(first);old_box=bag.boxes;old_item=bag.contents[0]
        other.open(stale);other_screen=set(stale.client.screen);bag.is_seeing.add(stale)
        bag.closer=None;bag.open(opener)
        self.assertIs(first.s_active,bag);self.assertIn(first,bag.is_seeing)
        self.assertIs(bag.boxes,old_box);self.assertIn(old_box,first.client.screen)
        self.assertIn(bag.closer,first.client.screen);self.assertIn(old_item,first.client.screen)
        self.assertIs(stale.s_active,other);self.assertEqual(stale.client.screen,other_screen)
        self.assertNotIn(stale,bag.is_seeing);self.assertIs(opener.s_active,bag)

    def test_recovery_rejects_disconnected_stale_viewer_without_clearing_other_view(self):
        install_storage();gone=Actor();opener=Actor();bag=FakeBag();other=FakeBag()
        other.open(gone);gone.client=None;bag.is_seeing.add(gone)
        bag.storage_end=None;bag.open(opener)
        self.assertIs(gone.s_active,other);self.assertNotIn(gone,bag.is_seeing)
        self.assertIs(opener.s_active,bag)

    def test_control_references_round_trip_and_historical_nulls(self):
        policy=storage_filter(); bag=FakeBag(); original={n:getattr(bag,n) for n in RUNTIME_CONTROLS}
        # The actual saver encodes non-saveable screen objects as entry/ref=0,
        # and the actual loader decodes that entry as null before assignment.
        self.assertIn('if(!A.should_save)\n\t\treturn 0',SAVING)
        self.assertIn('if(!value["ref"])\n\t\t\t\treturn null',LOADING)
        self.assertIn('if(persistence_runtime_field(object, v))',LOADING)
        for key in RUNTIME_CONTROLS:
            historical=None
            if not policy(key):setattr(bag,key,historical)
        for key in RUNTIME_CONTROLS:self.assertIs(getattr(bag,key),original[key],key)
        self.assertEqual(len(bag.contents),1)
        self.assertFalse(policy('contents'));self.assertFalse(policy('max_storage_space'))
        self.assertTrue(storage_filter(parent=lambda key:key=='inherited')('inherited'))

    def test_each_omitted_guard_recreates_the_lost_runtime_field(self):
        policy=storage_filter()
        match=re.search(r'if \(key in list\(([^\n]+)\)\)',STORAGE)
        self.assertIsNotNone(match)
        for missing in RUNTIME_CONTROLS:
            bag=FakeBag(); original=getattr(bag,missing)
            names=[key for key in RUNTIME_CONTROLS if key!=missing]
            mutated=STORAGE[:match.start(1)]+', '.join('"'+key+'"' for key in names)+STORAGE[match.end(1):]
            mutant=storage_filter(mutated)
            self.assertTrue(policy(missing));self.assertFalse(mutant(missing))
            if not mutant(missing):setattr(bag,missing,None)
            with self.subTest(missing=missing):self.assertIsNot(getattr(bag,missing),original)

    def test_mob_active_storage_is_runtime_only_without_losing_other_vars(self):
        mob=body(PERSISTENCE,'/mob/persistence_runtime_var')
        switch=mob.split('\n\tswitch(key)\n',1)[1].split('\n\treturn ..()',1)[0]
        keys=re.findall(r'"([^"\n]+)"',switch)
        self.assertIn('s_active',keys)
        self.assertNotIn('back',keys);self.assertNotIn('contents',keys)
        restored={'s_active':None,'back':'backpack','contents':['tool']}
        saved={'s_active':'legacy-view','back':'backpack','contents':['tool']}
        for key,value in saved.items():
            if key not in keys:restored[key]=value
        self.assertEqual(restored,{'s_active':None,'back':'backpack','contents':['tool']})
        self.assertEqual({**restored,'s_active':saved['s_active']}['s_active'],'legacy-view')

    def test_reconnect_closes_stale_view_and_reopening_restores_controls(self):
        install_storage(); user=Actor(); bag=FakeBag(); bag.loc=user
        bag.open(user); self.assertIs(user.s_active,bag); self.assertIn(bag.boxes,user.client.screen)
        user.client=None;bag.close(user)
        self.assertIsNone(user.s_active);self.assertNotIn(user,bag.is_seeing)
        user.client=Actor().client;bag.open(user)
        self.assertIs(user.s_active,bag);self.assertIn(user,bag.is_seeing)
        self.assertIn(bag.boxes,user.client.screen);self.assertIn(bag.closer,user.client.screen)
        self.assertIn(bag.contents[0],user.client.screen)

    def test_stale_close_does_not_clear_another_active_storage(self):
        install_storage();user=Actor();old=FakeBag();current=FakeBag()
        old.open(user);current.open(user);self.assertIs(user.s_active,current)
        old.close(user)
        self.assertIs(user.s_active,current);self.assertIn(current.boxes,user.client.screen)
        self.assertIn(current.contents[0],user.client.screen)

    def test_pre_fix_disconnect_and_stale_close_reproduce_lost_ownership(self):
        old=(Path(__file__).parent/'legacy-storage-procs.dm.txt').read_text(encoding='utf8')
        def replace_proc(src,name):
            token='/obj/item/weapon/storage/proc/'+name+'(mob/user as mob)\n'
            current=token+body(src,'/obj/item/weapon/storage/proc/'+name).rstrip()+'\n'
            legacy=token+body(old,'/obj/item/weapon/storage/proc/'+name).rstrip()+'\n'
            assert src.count(current)==1
            return src.replace(current,legacy,1)
        legacy=replace_proc(replace_proc(STORAGE,'hide_from'),'close')
        install_storage(legacy)
        try:
            user=Actor();bag=FakeBag();bag.open(user)
            user.client=None;bag.close(user)
            self.assertIsNone(user.s_active);self.assertIn(user,bag.is_seeing)
            user=Actor();oldbag=FakeBag();newbag=FakeBag();oldbag.open(user);newbag.open(user)
            oldbag.close(user);self.assertIsNone(user.s_active)
        finally:
            install_storage()

    def test_offline_suite_is_registered_without_native_execution(self):
        ci=(ROOT/'scripts/ci_baseline.py').read_text(encoding='utf8')
        block=ci.split("'storage_runtime':",1)[1].split("# Stdlib-only native fixture",1)[0]
        self.assertIn("'tests/storage_runtime/test_storage_runtime.py'",block)
        self.assertIn("'tests/save_movement/source_adapter.py'",block)
        self.assertNotIn('test_native',block)

    def test_offline_selector_exempts_only_the_reviewed_test(self):
        from unittest.mock import patch
        spec = importlib.util.spec_from_file_location('storage_ci_selector', ROOT/'scripts/select-ci.py')
        selector = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(selector)
        paths = b'tests/storage_runtime/test_storage_runtime.py\0tests/storage_runtime/test_native.py\0'
        with patch.object(selector.subprocess, 'check_output', return_value=paths):
            self.assertEqual(selector.introduced_tests('a'*40, 'b'*40, 'pull_request'),
                             ['tests/storage_runtime'])
        with patch.object(selector.subprocess, 'check_output', return_value=paths.split(b'\0')[0]+b'\0'):
            self.assertEqual(selector.introduced_tests('a'*40, 'b'*40, 'pull_request'), [])
    def test_bed_sleep_closes_storage_and_stays_in_place(self):
        install_storage()
        turf=SimpleNamespace(x=4,y=5,z=6)
        class Sleeper(Actor):
            def __init__(self):
                super().__init__();self.loc=turf;self.stat=0
                self.inducedSSD=False;self.buckled=None;self.sleeping=0;self.updated=0
            def sleep_update(self):self.updated+=1
        blocked=[False]
        env={'persistence_sleep_transfer_blocked':lambda:blocked[0],'DEAD':2}
        enter=A.project(SLEEP,'/mob/living/human/proc/enter_bed_sleep','src',env,method=True)
        actor=Sleeper();bag=FakeBag();bag.open(actor)
        self.assertTrue(enter(actor));self.assertIsNone(actor.s_active)
        self.assertNotIn(actor,bag.is_seeing);self.assertEqual(actor.updated,1)
        self.assertIs(actor.loc,turf);self.assertEqual((actor.sleeping,actor.inducedSSD),(66,True))
        blocked[0]=True;actor=Sleeper();bag=FakeBag();bag.open(actor);before=set(actor.client.screen)
        self.assertFalse(enter(actor));self.assertIs(actor.s_active,bag)
        self.assertIn(actor,bag.is_seeing);self.assertEqual(actor.client.screen,before)
        self.assertEqual((actor.sleeping,actor.inducedSSD),(0,False))

    def test_sleep_and_login_cleanup_are_at_success_boundaries(self):
        plain=body(SLEEP,'/mob/living/human/proc/enter_bed_sleep')
        self.assertLess(plain.index('inducedSSD = TRUE'),plain.index('s_active.close(src)'))
        self.assertLess(plain.index('s_active.close(src)'),plain.index('sleep_update()'))
        self.assertEqual(plain.count('s_active.close(src)'),1)
        self.assertNotIn('forceMove',plain)
        self.assertIn('apply_saved_bed_sleep(bed, owner)',body(BED,'/mob/living/human/proc/enter_saved_bed_sleep'))
        saved=body(BED,'/mob/living/human/proc/apply_saved_bed_sleep')
        self.assertLess(saved.index('inducedSSD = TRUE'),saved.index('s_active.close(src)'))
        self.assertLess(saved.index('s_active.close(src)'),saved.index('sleep_update()'))
        self.assertLess(LOGIN.index('s_active.close(src)'),LOGIN.index('client.screen = null'))

class ClosetOpening(unittest.TestCase):
    def test_opening_releases_contents_before_sound_and_preserves_cooler_density(self):
        root = ROOT / 'code/game/objects/structures/crates_lockers'
        closets = (root / 'closets.dm').read_text(encoding='utf8')
        fridges = (root / 'closets/fridge.dm').read_text(encoding='utf8')
        events = []

        def record(closet, action, *sound_args):
            events.append((action, closet.opened, closet.icon_state, closet.density, *sound_args))

        with patch.object(A, 'FIELDS', A.FIELDS + (
            'try_open_lid', 'opened', 'can_open', 'keep_items', 'dump_contents',
            'icon_opened', 'open_sound', 'density', 'ground_stock',
        )):
            open_lid = A.project(closets, '/obj/structure/closet/proc/try_open_lid', 'src', {
                'closet_release_all_but_items': lambda closet: record(closet, 'release occupants'),
                'playsound': lambda closet, *args: record(closet, 'sound', *args),
            }, method=True)
            open_closet = A.project(closets, '/obj/structure/closet/proc/open', 'src', {}, method=True)
            open_cooler = A.project(fridges, '/obj/structure/closet/fridge/icecreamcooler/open', 'src', {}, method=True)

        for open_container, remains_dense in ((open_closet, False), (open_cooler, True)):
            for initially_open, can_open, keep_items in (
                (True, True, False), (False, False, True),
                (False, True, False), (False, True, True),
            ):
                with self.subTest(cooler=remains_dense, opened=initially_open,
                                  can_open=can_open, keep_items=keep_items):
                    events.clear()
                    initial_icon = 'open' if initially_open else 'closed'
                    closet = SimpleNamespace(
                        opened=initially_open, density=True, icon_state=initial_icon,
                        icon_opened='open', open_sound='lid', keep_items=keep_items,
                        can_open=lambda: can_open, ground_stock=None,
                    )
                    closet.loc = closet
                    closet.dump_contents = lambda: record(closet, 'dump contents')
                    closet.try_open_lid = lambda: open_lid(closet)

                    if initially_open or not can_open:
                        self.assertFalse(open_container(closet))
                        self.assertEqual(events, [])
                        self.assertEqual((closet.opened, closet.icon_state, closet.density),
                                         (initially_open, initial_icon, True))
                    else:
                        self.assertTrue(open_container(closet))
                        release = 'release occupants' if keep_items else 'dump contents'
                        self.assertEqual(events, [
                            (release, False, 'closed', True),
                            ('sound', True, 'open', True, 'lid', 100, True, -3),
                        ])
                        self.assertEqual((closet.opened, closet.icon_state, closet.density),
                                         (True, 'open', remains_dense))


class ClosetItemCapacity(unittest.TestCase):
    def test_weighted_closet_capacity_keeps_anchored_items_and_crates_keep_slot_counts(self):
        closets = (ROOT/'code/game/objects/structures/crates_lockers/closets.dm').read_text(encoding='utf8')
        storage = (ROOT/'code/modules/storage_window/closet_storage.dm').read_text(encoding='utf8')

        class StoredItem(SimpleNamespace):
            pass

        class Grab(StoredItem):
            pass

        class Closet(SimpleNamespace):
            occupied_item_units = A.project(
                closets, '/obj/structure/closet/proc/occupied_item_units', 'src,include_anchored=True',
                {'ceil': ceil, 'typed_iter': lambda entries, _: [i for i in entries if isinstance(i, StoredItem)]},
                method=True,
            )

        class Crate(Closet):
            pass

        room = A.extract(storage, '/proc/closet_has_room')
        room = room.replace('istype(I)', 'isinstance(I, StoredItem)')
        room = room.replace('istype(I, /obj/item/weapon/grab)', 'isinstance(I, Grab)')
        room = room.replace('istype(C, /obj/structure/closet/crate)', 'isinstance(C, Crate)')
        has_room = A.project('/fixture()\n'+room+'\n', '/fixture', 'C,I,user,quiet=True', {
            'ceil': ceil, 'StoredItem': StoredItem, 'Grab': Grab, 'Crate': Crate,
            'typed_iter': lambda entries, _: [i for i in entries if isinstance(i, StoredItem)],
        })
        loose = StoredItem(w_class=3, anchored=False)
        anchored = StoredItem(w_class=1, anchored=True)
        contents = [loose, anchored, object()]
        incoming = StoredItem(w_class=3, anchored=False)
        self.assertEqual(Closet(contents=[]).occupied_item_units(), 0)
        self.assertEqual(Closet(contents=contents).occupied_item_units(), 3)
        self.assertEqual(Closet(contents=contents).occupied_item_units(include_anchored=False), 2)
        self.assertTrue(has_room(Closet(contents=contents, storage_capacity=5), incoming, None))
        self.assertFalse(has_room(Closet(contents=contents, storage_capacity=4), incoming, None))
        self.assertTrue(has_room(Crate(contents=contents, storagecap=3), incoming, None))
        self.assertFalse(has_room(Crate(contents=contents, storagecap=2), incoming, None))


class ClassicCrateClose(unittest.TestCase):
    def test_close_only_sweeps_remaining_cargo(self):
        path = ROOT/'code/game/objects/structures/crates_lockers/crates.dm'
        source = path.read_text(encoding='utf8')
        room = (ROOT/'code/modules/storage_window/closet_storage.dm').read_text(encoding='utf8')
        cart_body = source.split('/obj/structure/closet/crate/cart/wooden\n', 1)[1].split('\n/obj/', 1)[0]
        capacity = int(re.search(r'\bstoragecap\s*=\s*(\d+)', cart_body)[1])

        class Item:
            density = anchored = False
            def __init__(self, origin):
                self.loc = origin
                origin.contents.append(self)
            def forceMove(self, destination):
                self.loc.contents.remove(self)
                destination.contents.append(self)
                self.loc = destination

        class Structure(Item):
            pass

        A.FIELDS += ('opened', 'can_close', 'keep_items', 'icon_closed', 'storagecap')
        count_decl = '/proc/closet_item_count'
        # Express DM's implicit result as an explicit return for the adapter.
        counter = A.extract(room, count_decl).replace('.++', 'result++')
        closet_item_count = A.project(
            '/fixture(C)\n'+counter+'\n\treturn result\n', '/fixture', 'C',
            {'typed_iter': lambda items, _: [i for i in items if not isinstance(i, Structure)]},
        )
        close_decl = '/obj/structure/closet/crate/close'
        close_body = A.extract(source, close_decl).replace('/obj/structure)', 'Structure)')
        lifted = '/fixture()\n'+close_body+'\n'
        close = A.project(lifted, '/fixture', 'src', {
            'playsound': lambda *args: None, 'get_turf': lambda crate: crate.loc.contents[:],
            'typed_iter': lambda values, kind: values, 'Structure': Structure,
            'istype': isinstance, 'closet_item_count': closet_item_count,
            'storey_of': lambda *args: 0, 'storey_fitting': 0,
        }, method=True)

        for packed, loose, keep_items, moved in (
            (capacity, 2, False, 0),
            (capacity - 1, 3, False, 1),
            (capacity + 1, 2, False, 0),
            (1, 3, True, 0),
            (0, 3, False, 3),
        ):
            with self.subTest(packed=packed, keep_items=keep_items):
                turf = SimpleNamespace(contents=[])
                crate = SimpleNamespace(loc=turf, contents=[], can_close=lambda: True,
                                        opened=True, icon_closed='closed', storagecap=capacity,
                                        keep_items=keep_items)
                existing = [Item(crate) for _ in range(packed)]
                special = Structure(crate)
                blocked_structure = Structure(turf)
                loose_items = [Item(turf) for _ in range(loose)]
                self.assertTrue(close(crate))
                self.assertFalse(crate.opened)
                self.assertEqual(crate.icon_state, 'closed')
                self.assertEqual(crate.contents, existing + [special] + loose_items[:moved])
                self.assertEqual(turf.contents, [blocked_structure] + loose_items[moved:])

        large = A.extract(source, '/obj/structure/closet/crate/large/close')
        self.assertIn('for (var/obj/structure/S in storey_contents(loc, src))', large)
        self.assertIn('S.forceMove(src)', large)


if __name__=='__main__':unittest.main()
