"""Offline wiring and bounds for map copying, drawing and notes.

Not native gameplay evidence: it reads the production sources.
"""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tests/primitive_woodworking'))
from source_adapter import compile_body

CARTOGRAPHY = "code/game/objects/items/cartography.dm"
NOTES = "code/game/objects/items/cartography_notes.dm"


def read(path):
    return (ROOT / path).read_text(encoding="utf-8-sig")


def proc(text, path):
    m = re.search(r"^" + re.escape(path) + r"\([^\n]*\)\n(.*?)(?=^/|\Z)", text, re.M | re.S)
    assert m, path
    return m[1]


def define(text, name):
    m = re.search(r"^#define " + name + r" (\d+)", text, re.M)
    assert m, name
    return int(m[1])


class MapCopyContract(unittest.TestCase):
    def setUp(self):
        self.map = read(CARTOGRAPHY)
        self.notes = read(NOTES)

    def saved_vars(self):
        block = re.search(r"^/obj/item/weapon/cartography_map\n(.*?)(?=^\S)", self.map, re.M | re.S)[1]
        names = re.findall(r"^\tvar/(?:list/)?(chart\w*)", block, re.M)
        names += re.findall(r"^/obj/item/weapon/cartography_map/var/(?:list/)?(\w+)", self.notes, re.M)
        return names

    def test_copy_is_faithful(self):
        names = self.saved_vars()
        for expected in ("chart", "chart_land", "chart_label", "chart_cell", "chart_cols", "chart_rows", "chart_ink", "chart_notes"):
            self.assertIn(expected, names)
        body = proc(self.notes, "/obj/item/weapon/cartography_map/proc/copy_map_into")
        for name in names:
            self.assertRegex(body, r"\bM\." + name + r" = ", name + " is not copied")
        self.assertIn("M.name = name", body)

    def test_same_time_as_books(self):
        book = read("code/modules/1713/book.dm")
        monk = proc(book, "/obj/item/weapon/book/attackby")
        self.assertIn("do_after(user, %d, src)" % define(self.notes, "MAP_HAND_COPY_TIME"), monk)
        printing = read("code/modules/research_tree/book_printing.dm")
        self.assertEqual(define(self.notes, "MAP_PRESS_COPY_TIME"), define(printing, "PRESS_PRINT_TIME"))

    def test_hand_copy_uses_a_blank_map_and_rechecks(self):
        self.assertIn("hand_copy_into(I, user)", proc(self.map, "/obj/item/weapon/cartography_map/attackby"))
        body = proc(self.notes, "/obj/item/weapon/cartography_map/proc/hand_copy_into")
        before, after = body.split("do_after(user, MAP_HAND_COPY_TIME, src)")
        for check in ("map_has_content()", "blank.map_copy_blank()", "cartography_copy_light(user)"):
            self.assertIn(check, before)
            self.assertIn(check, after)
        self.assertIn("blank.loc != user", after)
        self.assertIn("copy_map_into(blank)", after.split("return FALSE")[-1])

    def test_blank_rules(self):
        blank = proc(self.notes, "/obj/item/weapon/cartography_map/proc/map_copy_blank")
        self.assertIn("!map_has_content()", blank)
        content = proc(self.notes, "/obj/item/weapon/cartography_map/proc/map_has_content")
        for part in ("has_known_cells()", "chart_ink", "length(chart_notes)"):
            self.assertIn(part, content)
        # A rebuilt chart drops drawing made on the old grid.
        start = proc(self.map, "/obj/item/weapon/cartography_map/proc/start_chart")
        self.assertIn('chart_ink = ""', start)
        self.assertIn("chart_notes = null", start)

    def test_press_routes_maps(self):
        source = read("code/modules/1713/production.dm")
        attack = proc(source, "/obj/structure/printingpress/attackby")
        self.assertIn("istype(W, /obj/item/weapon/cartography_map))", attack)
        self.assertIn("return insert_press_book_or_map(W, user)", attack)
        insert = proc(source, "/obj/structure/printingpress/proc/insert_press_book_or_map")
        self.assertIn("M.map_has_content()", insert)
        self.assertIn("M.map_copy_blank()", insert)
        hand = proc(source, "/obj/structure/printingpress/attack_hand")
        self.assertLess(hand.index("print_map(H)"), hand.index("var/spawntimer"))
        run = proc(self.notes, "/obj/structure/printingpress/proc/print_map")
        self.assertIn("if (!run_print_cycle(H, original, stock, MAP_PRESS_COPY_TIME))\n"
                      "\t\treturn FALSE\n\treturn finish_map_print(H)", run)
        self.assertLess(run.index("cartography_print_problem(original, stock)"),
                        run.index("run_print_cycle("))
        finish = proc(self.notes, "/obj/structure/printingpress/proc/finish_map_print")
        self.assertIn("cartography_print_problem(original, stock)", finish)
        self.assertIn("original.copy_map_into(stock)", finish)
        self.assertNotIn("qdel(", finish)

    def test_shared_press_cycle_rechecks_the_slots_after_waiting(self):
        printing = read("code/modules/research_tree/book_printing.dm")
        run = proc(printing, "/obj/structure/printingpress/proc/print_whole_book")
        self.assertIn("if (!run_print_cycle(H, original, stock, PRESS_PRINT_TIME))\n"
                      "\t\treturn FALSE\n\treturn finish_whole_book_print(H)", run)
        self.assertLess(run.index("whole_book_print_problem(original, stock)"),
                        run.index("run_print_cycle("))

        class Slot(dict):
            @property
            def len(self):
                return len(self)

        for outcome in ("ready", "interrupted", "distant", "empty",
                        "replaced original", "replaced stock", "destroyed"):
            with self.subTest(outcome=outcome):
                original, stock, user = object(), object(), object()
                press = SimpleNamespace(copying=False, icon_state="printingpress0",
                                        gcDestroyed=False, base=Slot({1: original}),
                                        copy=Slot({1: stock}))
                messages = []

                def wait(actor, duration, target):
                    self.assertEqual((actor, duration, target), (user, 72, press))
                    self.assertTrue(press.copying)
                    self.assertEqual(press.icon_state, "printingpress1")
                    self.assertEqual(len(messages), 1)
                    if outcome == "empty":
                        press.copy.clear()
                    if outcome == "replaced original":
                        press.base[1] = object()
                    if outcome == "replaced stock":
                        press.copy[1] = object()
                    press.gcDestroyed = outcome == "destroyed"
                    return outcome != "interrupted"

                cycle, _ = compile_body(
                    printing, "/obj/structure/printingpress/proc/run_print_cycle(",
                    "self, H, original, stock, duration",
                    dict(visible_message=messages.append, do_after=wait,
                         machine_work_time=lambda machine, duration: duration - 3,
                         Adjacent=lambda actor: actor is user and outcome != "distant"),
                    fields=("copying", "icon_state", "gcDestroyed", "base", "copy"),
                )
                self.assertIs(cycle(press, user, original, stock, 75), outcome == "ready")
                self.assertIs(press.copying, outcome == "destroyed")
                self.assertEqual(press.icon_state,
                                 "printingpress1" if outcome == "destroyed" else "printingpress0")

    def test_drawing_input_is_bounded(self):
        ink = proc(self.notes, "/proc/cartography_ink_clean")
        self.assertIn("length(packed) > MAP_INK_PACKED_MAX", ink)
        self.assertIn("painting_unpack(packed, count)", ink)
        self.assertIn('regex("\\[^0-4\\]")', ink)
        note = proc(self.notes, "/proc/cartography_note_valid")
        for part in ('N["x"] > cols', 'N["y"] > rows', 'N["x"] != round(N["x"])'):
            self.assertIn(part, note)
        self.assertIn("length(chart_notes) >= MAP_NOTES_MAX", proc(self.notes, "/obj/item/weapon/cartography_map/proc/add_note"))
        topic = proc(self.notes, "/obj/item/weapon/cartography_map/Topic")
        self.assertLess(topic.index("mark_problem(user)"), topic.index("set_ink("))
        self.assertIn("sanitize(player_input(", topic)
        self.assertIn("!mark_problem(user) && add_note(", topic)
        problem = proc(self.notes, "/obj/item/weapon/cartography_map/proc/mark_problem")
        for part in ("loc != user", "drawing_tool(user)", "cartography_copy_light(user)"):
            self.assertIn(part, problem)

    def test_notes_are_escaped_in_the_reader(self):
        html = proc(self.notes, "/obj/item/weapon/cartography_map/proc/map_notes_html")
        self.assertIn('html_encode(N["t"])', html)
        js = proc(self.notes, "/obj/item/weapon/cartography_map/proc/map_marks_js")
        self.assertNotIn('N["t"]', js)

    def test_ships_and_vehicles_are_not_drawn(self):
        # Ships, built hulls and moving hulls are drawn as the sea or ground
        # under them, before any cover or turf of theirs is read.
        terrain = proc(self.map, "/proc/cartography_terrain")
        self.assertLess(terrain.index("cartography_craft_ground(T)"), terrain.index("for (var/obj/covers/C in T)"))
        ground = proc(self.map, "/proc/cartography_craft_ground")
        self.assertIn("vessel_at(T)", ground)
        self.assertIn('L.originals["[T.x],[T.y]"]', ground)
        self.assertIn("/datum/craft_body/built", ground)
        self.assertIn("TB.open_turf", ground)
        self.assertIn("return T.type", ground)

    @unittest.skipUnless(shutil.which('node'), 'node not installed')
    def test_editor_pointer_uses_map_content_for_ink_erase_and_notes(self):
        codec = read('code/modules/paintings/painting_codec.dm')
        def raw_script(source, name):
            return proc(source, '/proc/' + name).split('return @{"', 1)[1].split('"}', 1)[0]
        stub = """
var w=5,h=4,k=4,P='',N=[],E=1,REF='map',px=0,py=0,s='g'.repeat(20);
var C={g:'#0f0'},IC={'1':'#000'},calls=[];
var context={fillRect:function(){},beginPath:function(){},arc:function(){},
  fill:function(){},stroke:function(){},fillText:function(){}};
var canvas={clientLeft:3,clientTop:3,getBoundingClientRect:function(){return {left:11,top:7};},
  getContext:function(){return context;}};
var document={getElementById:function(){return canvas;},getElementsByTagName:function(){return [];}};
var location={set href(url){calls.push(url);}};
"""
        trial = """
function point(x,y){return {clientX:14+x,clientY:10+y};}
function click(x,y){cv.onmousedown(point(x,y));document.onmouseup();}
tool('note');click(2,2);click(19,15);
click(-1,4);click(20,4);click(4,-1);click(4,16);
var noteOnly=calls.slice(),before=A.join('');
tool('ink','1');cv.onmousedown(point(2,2));cv.onmousemove(point(19,15));document.onmouseup();
var painted=A.join('');
tool('erase');cv.onmousedown(point(2,2));cv.onmousemove(point(-1,2));document.onmouseup();
click(20,11);click(3,16);click(3,-1);
var erased=A.join('');
tool('note');click(2,2);
var packed=calls[calls.length-1].split(';ink=')[1]||'';
console.log(JSON.stringify({noteOnly:noteOnly,before:before,painted:painted,
  erased:erased,decoded:unpackArt(packed,w*h),last:calls[calls.length-1]}));
"""
        result = subprocess.run(['node', '-e', stub + raw_script(codec, 'painting_draw_script') +
                                 raw_script(self.notes, 'cartography_marks_script') + trial],
                                capture_output=True, text=True, timeout=60)
        self.assertEqual(result.returncode, 0, result.stderr)
        trace = json.loads(result.stdout)
        self.assertEqual(trace['noteOnly'], ['byond://?src=map;note=1;x=1;y=4',
                                             'byond://?src=map;note=1;x=5;y=1'])
        self.assertEqual(trace['before'], '0' * 20)
        self.assertEqual([i for i, c in enumerate(trace['painted']) if c == '1'], [4, 15])
        self.assertEqual([i for i, c in enumerate(trace['erased']) if c == '1'], [4])
        self.assertIn(';note=1;x=1;y=4;ink=', trace['last'])
        self.assertEqual(trace['decoded'], trace['erased'])

    def test_included(self):
        dme = read("civ13.dme")
        self.assertLess(dme.index("items\\cartography.dm"), dme.index("items\\cartography_notes.dm"))


if __name__ == "__main__":
    unittest.main()
