"""Source contracts for the shared vehicle display frame and the train's pages. Never launches BYOND."""
from pathlib import Path
import re
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from tests.train_platforms.mfd_bundle import mfd_assembled_html, mfd_shell_html, MFD_DIR, MFD_JS_FILES

FRAME = '\n'.join((ROOT / path).read_text(encoding='utf-8') for path in (
    'core/core/modules/mfd/mfd.dm', 'code/modules/mfd/mfd.dm'))
PAGE = (ROOT / 'code/modules/mfd/mfd_page.dm').read_text(encoding='utf-8')
TRAIN = (ROOT / 'code/modules/1713/train_mfd.dm').read_text(encoding='utf-8')
HULL = (ROOT / 'code/modules/naval/hull_mfd.dm').read_text(encoding='utf-8')
HUD = (ROOT / 'code/_onclick/hud/hud_trains.dm').read_text(encoding='utf-8')
VEHICLE = (ROOT / 'code/modules/1713/machinery/modular_vehicles/vehicle_mfd.dm').read_text(encoding='utf-8')
TANK_HUD = (ROOT / 'code/_onclick/hud/hud_tanks.dm').read_text(encoding='utf-8')
AIRSHIP = (ROOT / 'code/modules/naval/air_hull_mfd.dm').read_text(encoding='utf-8')
DIVING = (ROOT / 'code/modules/naval/hull_diving.dm').read_text(encoding='utf-8')
SUBMERSIBLE = (ROOT / 'code/modules/naval/personal_submersible.dm').read_text(encoding='utf-8')
SUBMERSIBLE_MFD = (ROOT / 'code/modules/naval/submersible_mfd.dm').read_text(encoding='utf-8')
SONAR = (ROOT / 'code/modules/naval/hull_sonar.dm').read_text(encoding='utf-8')
REACTOR_DESK = (ROOT / 'code/modules/naval/hull_reactor_desk.dm').read_text(encoding='utf-8')
REACTOR_CREWED = (ROOT / 'code/modules/1713/machinery/reactor_crewed.dm').read_text(encoding='utf-8')


def page_html():
    return mfd_assembled_html()


class VehicleMfdSources(unittest.TestCase):
    def test_files_are_compiled(self):
        dme = (ROOT / 'civ13.dme').read_text(encoding='utf-8')
        for path in ('core\\core\\modules\\mfd\\mfd.dm', 'code\\modules\\mfd\\mfd.dm', 'code\\modules\\mfd\\mfd_page.dm', 'code\\modules\\1713\\train_mfd.dm'):
            self.assertIn('#include "%s"' % path, dme)

    def test_page_is_one_raw_string_the_server_can_fill(self):
        self.assertEqual(PAGE.count('"}'), 1)
        shell = mfd_shell_html()
        self.assertLess(len(shell.encode('utf-8')), 2048)
        self.assertEqual(shell.count('@@DATA@@'), 1)
        self.assertIn('/datum/asset/simple/civ13_mfd', PAGE)
        self.assertIn('/datum/mfd_frame/civ13/show_window(mob/M, html, window)\n\tmfd_send_assets(M)\n\tshow_browse(M, html, "window=[window];size=[size]")', FRAME)
        register_body = PAGE[PAGE.index('/datum/asset/simple/civ13_mfd/register()'):PAGE.index('/// Returns the compact HTML shell')]
        self.assertNotIn('register_asset(', register_body)
        self.assertIn('mfdBoot()', shell)
        self.assertIn('mfd-core.css', PAGE)
        for name in MFD_JS_FILES:
            self.assertIn(name, PAGE)
            self.assertTrue((MFD_DIR / name).is_file(), name)
        html = page_html()
        for fn in ('function mfdData(', 'function mfdSay(', 'function mfdBoot('):
            self.assertIn(fn, html)
        self.assertIn("mfd=mfd_ready", html)
        self.assertIn('@@DATA@@', FRAME)
        self.assertIn('"mfdData"', FRAME)
        self.assertIn('"mfdSay"', FRAME)

    def test_page_is_plain_es5(self):
        script = page_html()
        self.assertIsNone(re.search(r'(^|[^\w.])(let|const|class)\s', script))
        self.assertNotIn('=>', script)
        self.assertNotIn('`', script)
        self.assertNotRegex(script, r'(src|href)=["\']https?:')

    def test_first_reading_cannot_close_the_script_block(self):
        self.assertIn('mfd_escape_embedded_json(json_encode(data))', FRAME)
        self.assertIn('replacetext(json, "<", "\\\\u003c")', FRAME)
        self.assertIn('\\\\u2028', FRAME)
        self.assertIn('\\\\u2029', FRAME)

    def test_page_sends_the_orders_the_frame_and_train_take(self):
        html = page_html()
        self.assertIn("byond://?src=", html)
        self.assertIn(';mfd=', html)
        self.assertIn(';p=', html)
        for order in ('page', 'other', 'control', 'range', 'target'):
            self.assertRegex(html, r"go\(\\*'%s\\*'" % order)
        for order in ('if ("page")', 'if ("other")'):
            self.assertIn(order, FRAME)
        for order in ('if ("control")', 'if ("range")', 'if ("target")'):
            self.assertIn(order, TRAIN)

    def test_every_train_page_has_a_layout(self):
        html = page_html()
        pages = re.search(r'return list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', TRAIN).group(1)
        self.assertIn('mfd_kind()\n\treturn "train"', TRAIN)
        for page in re.findall(r'"([A-Z]+)"', pages):
            self.assertIn("id='p_train_%s'" % page, html)
            self.assertIn("'train/%s':" % page, html)

    def test_every_hull_page_has_a_layout(self):
        html = page_html()
        # The tiller's own pages, and DIVE, which it adds for a hull built to dive.
        pages = re.search(r'\. = list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', HULL).group(1)
        self.assertIn('mfd_kind()\n\treturn "hull"', HULL)
        self.assertIn('. += "DIVE"', HULL)
        offered = re.findall(r'"([A-Z]+)"', pages) + ['DIVE']
        self.assertEqual(offered, ['HELM', 'HULL', 'WATCH', 'CHART', 'DIVE'])
        for page in offered:
            self.assertIn("id='p_hull_%s'" % page, html)
            self.assertIn("'hull/%s':" % page, html)

    def test_helm_and_chart_read_what_the_hull_sends(self):
        html = page_html()
        helm = html[html.index('// ---- HELM\nfunction rose(d)'):html.index('// ---- HULL\n')]
        for key in ('course', 'pace', 'pace_best', 'rudder_at', 'swing', 'wind_off', 'ring', 'luffing', 'line'):
            self.assertRegex(helm, r'\bd\.%s\b' % key)
            self.assertIn('R["%s"] =' % key, HULL)
        chart = html[html.index('// ---- CHART\nfunction sym('):html.index("// ---- the aircraft's pages")]
        for key in ('draft', 'legs', 'tiles', 'seconds', 'anchor', 'doubt', 'by_eye', 'length', 'beam'):
            self.assertIn('"%s" =' % key, HULL)
        for key in ('draft', 'legs', 'tiles', 'seconds', 'anchor', 'doubt', 'by_eye', 'length', 'beam'):
            self.assertRegex(chart, r'\bln\.%s\b' % key)
        # A press on the plot sends the order the tiller takes, and only on a chart that takes lines.
        self.assertIn("go(d.line&&(ADDING||e.shiftKey)?'add':'lay',", chart)
        self.assertIn("R.page!='CHART'||!d.lays)return;", chart)
        self.assertIn('(order == "lay" || order == "add")', HULL)

    def test_a_page_is_drawn_and_worked_only_under_its_own_kind(self):
        html = page_html()
        # The renderer is found by kind and page, never by the page's name alone.
        self.assertIn("var key=(R.kind||'')+'/'+R.page", html)
        self.assertIn("PAGES.hasOwnProperty(key)?key:'GEN'", html)
        self.assertNotRegex(html, r"PAGES\[R\.page\]")
        # Train keys, controls and stop targets ask for the train; helm orders for a hull.
        self.assertIn("if(R.kind=='train'&&(R.page=='DRIVE'||R.page=='STOP')&&i>=0", html)
        self.assertIn("if(R.kind=='train'&&R.page=='STOP'&&i>=0", html)
        self.assertIn("else if(R.kind=='train'&&(SHOWN=='train/DRIVE'||SHOWN=='train/STOP'))", html)
        self.assertIn("if(R.kind=='hull'&&(R.page=='HELM'||R.page=='CHART')&&i>=0", html)
        self.assertIn("else if(R.kind=='hull'&&SHOWN=='hull/HELM')", html)

    def test_controls_go_through_the_menu(self):
        body = TRAIN[TRAIN.index('/obj/structure/trains/locomotive/mfd_order('):]
        self.assertIn('E.cab_control_named(value)', body)
        self.assertIn('E.station_controls(cab_station(H))', body)
        self.assertNotIn('E.cab_station(', body)
        self.assertIn('E.work_control(choice, H)', body)

    def test_esc_escapes_double_quotes_and_guards_stale_timeouts(self):
        html = page_html()
        esc_line = next(l for l in html.splitlines() if l.startswith('function esc('))
        self.assertIn('.replace(/"/g,\'&quot;\')', esc_line)
        self.assertIn('esc(borderWord(d.border))', html)
        self.assertIn("setTimeout(function(){if(SHOWN=='travel/TRAVEL')tvPlaces();},3050)", html)
        self.assertIn("setTimeout(function(){if(SHOWN=='travel/TRAVEL')tvAsk();},3050)", html)

    def test_train_stop_tiles_does_not_mutate_braking_and_reuses_stop_data(self):
        stop_tiles = TRAIN[TRAIN.index('proc/mfd_stop_tiles()'):TRAIN.index('// LINE')]
        self.assertNotIn('braking =', stop_tiles)
        self.assertIn('train_brake_decel(consist_braked + consist_own, consist_weight)', stop_tiles)
        stop_body = TRAIN[TRAIN.index('proc/mfd_stop('):TRAIN.index('proc/mfd_first_car(')]
        self.assertIn('var/stop = L["stop"]', stop_body)
        self.assertNotIn('mfd_stop_tiles()', stop_body)
        self.assertIn('block_car.len ? block_car[1]', stop_body)

    def test_hull_and_airship_align_lying_and_hand_guards(self):
        hull_order = HULL[HULL.index('/obj/structure/hull_tiller/mfd_order('):HULL.index('proc/mfd_helm_away()')]
        self.assertIn('H.lying || H.incapacitated() || !H.can_use_hands()', hull_order)
        dive_order = HULL[HULL.index('/obj/structure/hull_dive_station/mfd_order('):]
        self.assertIn('H.lying || H.incapacitated() || !H.can_use_hands()', dive_order)
        air_usable = AIRSHIP[AIRSHIP.index('/obj/structure/airship_helm/mfd_usable('):AIRSHIP.index('/obj/structure/airship_helm/mfd_title(')]
        self.assertIn('within_reach(H, src)', air_usable)
        air_order = AIRSHIP[AIRSHIP.index('/obj/structure/airship_helm/mfd_order('):AIRSHIP.index('proc/mfd_helm_controls()')]
        self.assertIn('H.lying || H.incapacitated() || !H.can_use_hands()', air_order)

    def test_channel_orders_avoid_60_byte_truncation(self):
        html = page_html()
        wheel = (ROOT / 'code/modules/naval/wheel_mfd.dm').read_text(encoding='utf-8')
        self.assertIn('/proc/sea_mfd_short_key(name)', HULL)
        self.assertIn('order == "channel"', HULL)
        self.assertIn('order == "channel"', wheel)
        self.assertIn("go('channel',ch[j].key)", html)

    def test_submersible_dive_surface_busy_and_qdeleted_guards(self):
        order = SUBMERSIBLE_MFD[SUBMERSIBLE_MFD.index('/obj/structure/submersible/mfd_order('):]
        self.assertNotIn('spawn(0)', order)
        self.assertIn('return begin_dive(user)', order)
        self.assertIn('return begin_surface(user)', order)
        for proc in ('proc/dive(', 'proc/surface(', 'proc/finish_dive(', 'proc/finish_surface('):
            start = SUBMERSIBLE.index(proc)
            body = SUBMERSIBLE[start:start + 600]
            self.assertIn('if (QDELETED(src))', body, proc)
        for proc in ('proc/begin_dive(', 'proc/begin_surface('):
            start = SUBMERSIBLE.index(proc)
            body = SUBMERSIBLE[start:start + 450]
            self.assertIn('if (busy)', body, proc)
            self.assertIn('busy = TRUE', body, proc)

    def test_lifecycle_close_all_logout_and_wheel_context_hook(self):
        civ_frame = (ROOT / 'code/modules/mfd/mfd.dm').read_text(encoding='utf-8')
        logout = (ROOT / 'code/game/mob/logout.dm').read_text(encoding='utf-8')
        wheels = (ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/wheels.dm').read_text(encoding='utf-8')
        self.assertIn('/datum/mfd_frame/civ13/close_all(', civ_frame)
        self.assertIn('mfd_context_of(M)', civ_frame)
        self.assertIn('/datum/mfd_frame/civ13/proc/on_display_closing(datum/mfd/D, force)\n\tSIGNAL_HANDLER\n', civ_frame)
        self.assertIn('vehicle_mfd_close_all(src)', logout)
        self.assertIn('mfd_context_station_used(', wheels)

    def test_vehicle_mfd_reuses_same_tick_readings_in_warnings(self):
        drive = VEHICLE[VEHICLE.index('proc/mfd_drive(station)'):VEHICLE.index('proc/mfd_warnings(')]
        hull = VEHICLE[VEHICLE.index('proc/mfd_hull()'):VEHICLE.index('// GUN')]
        crew = VEHICLE[VEHICLE.index('proc/mfd_crew('):VEHICLE.index('// Opening')]
        self.assertIn('mfd_warnings(engine_state, null, null, fuel, null, TRUE)', drive)
        self.assertIn('mfd_warnings(engine_state, sides, null, null, leaking)', hull)
        self.assertIn('mfd_warnings(R["engine"], R["hull"], R["gear"], R["fuel"], null, TRUE)', crew)

    def test_cab_panel_has_the_display_button(self):
        self.assertIn('/obj/screen/train/display', HUD)
        self.assertIn('vehicle_mfd_open(parentmob, L)', HUD)

    def test_civ13_window_is_set_on_the_core_frame(self):
        hooks = (ROOT / 'code/datums/core_hooks_civ13.dm').read_text(encoding='utf-8')
        self.assertIn('mfd_frame_type = /datum/mfd_frame/civ13', hooks)
        self.assertIn('/datum/mfd_frame/civ13/page_html()\n\treturn vehicle_mfd_page()', FRAME)


class CrewDisplayPages(unittest.TestCase):
    """The crew displays of cars, trucks, APCs and tanks (kind "vehicle")."""

    PAGES = ('DRIVE', 'HULL', 'GUN', 'CREW', 'STORES')

    def test_every_vehicle_page_has_a_layout(self):
        html = page_html()
        self.assertIn('mfd_kind()\n\treturn "vehicle"', VEHICLE)
        offered = set(re.findall(r'"([A-Z]+)"', ' '.join(re.findall(r'return list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', VEHICLE))))
        self.assertEqual(offered, set(self.PAGES))
        renderers = {'DRIVE': 'vDrive', 'HULL': 'vHull', 'GUN': 'vGun', 'CREW': 'vCrew', 'STORES': 'vStores'}
        for page in self.PAGES:
            self.assertEqual(html.count("id='p_vehicle_%s'" % page), 1)
            self.assertIn("'vehicle/%s':%s" % (page, renderers[page]), html)
            self.assertEqual(html.count('function %s(d){' % renderers[page]), 1)
            self.assertIn("key=='vehicle/%s'" % page, html)

    def test_vehicle_script_keeps_to_its_own_names(self):
        # The page is one script: the vehicle's functions and tables carry a v or V
        # prefix so they cannot replace another kind's, and none is written twice.
        script = page_html().split('<script>')[1]
        mine = (MFD_DIR / 'mfd-vehicles.js').read_text(encoding='utf-8')
        names = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', script)
        added = [n for n in re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', mine) if re.match(r'v[A-Z]', n)]
        self.assertGreaterEqual(len(added), 10)
        for name in added:
            self.assertEqual(names.count(name), 1, name)
        # Tables are the top-level names in capitals (W, H and the like are locals).
        tables = re.findall(r'(?m)^var ([A-Z_]{3,})=', mine)
        self.assertGreaterEqual(len(tables), 5)
        for name in tables:
            self.assertTrue(name.startswith('V'), name)
            self.assertEqual(len(re.findall(r'(?m)^var %s=|[,;]%s=[\[{]' % (name, name), script)), 1, name)

    def test_vehicle_keys_send_the_controls_the_vehicle_takes(self):
        html = page_html()
        # Keys ask for the vehicle and only on the pages that take orders.
        self.assertIn("if(R.kind=='vehicle'&&(R.page=='DRIVE'||R.page=='GUN')&&i>=0&&i<cs.length)go('control',cs[i]);", html)
        order = VEHICLE[VEHICLE.index('/obj/structure/vehicleparts/axis/mfd_order('):VEHICLE.index('// DRIVE')]
        self.assertIn('if (order != "control")', order)
        self.assertIn('if ("DRIVE")', order)
        self.assertIn('if ("GUN")', order)
        # The page styles these keys by name: the vehicle must still offer them.
        for control in ('Fire', 'Stop the engine', 'Shift to forward', 'Shift to reverse'):
            self.assertIn('"%s"' % control, VEHICLE)
        for used in ("cs[n-1]=='Fire'", 'Stop the engine|Shift to '):
            self.assertIn(used, html)

    def test_vehicle_pages_read_what_the_vehicle_sends(self):
        html = page_html()
        drive = VEHICLE[VEHICLE.index('proc/mfd_drive(station)'):VEHICLE.index('proc/mfd_warnings(')]
        for key in ('engine', 'engine_name', 'steam', 'gear', 'top', 'reverse', 'moving', 'fuel', 'fuel_left',
                    'fuel_max', 'range', 'kmh', 'top_kmh', 'warn', 'controls', 'lines'):
            self.assertIn('"%s"' % key, drive)
            self.assertRegex(html, r'\bd\.%s\b' % key)
        hull = VEHICLE[VEHICLE.index('proc/mfd_hull()'):VEHICLE.index('// GUN')]
        for key in ('sides', 'engine', 'heading', 'wheels', 'frames', 'leaking', 'warn'):
            self.assertIn('"%s"' % key, hull)
            self.assertRegex(html, r'\bd\.%s\b' % key)
        for key in ('name', 'side', 'along', 'condition', 'band'):
            self.assertIn('"%s" =' % key, hull)
            self.assertRegex(html, r'\bw\.%s\b' % key)
        gun = VEHICLE[VEHICLE.index('proc/mfd_gun(station'):VEHICLE.index('// CREW')]
        for key in ('turret', 'azimuth', 'hull_heading', 'firing', 'controls'):
            self.assertIn('R["%s"]' % key, gun)
            self.assertRegex(html, r'\bd\.%s\b' % key)
        crew = VEHICLE[VEHICLE.index('proc/mfd_crew('):VEHICLE.index('// Opening')]
        for key in ('crew', 'warn', 'range_left'):
            self.assertIn('R["%s"]' % key, crew)
            self.assertRegex(html, r'\bd\.%s\b' % key)
        # DM sends FALSE as 0: a seat without a turret must not be tested with ===false.
        self.assertIn('"turret" = FALSE', gun)
        self.assertNotRegex(html, r'turret\s*[!=]==\s*false')

    def test_vehicle_pages_take_no_keyboard(self):
        keys = page_html().split('document.onkeydown=')[1].split('window.onresize')[0]
        self.assertNotIn('vehicle', keys)

    def test_tank_panel_has_the_display_button_at_every_station(self):
        self.assertIn('/obj/screen/tank/display\n', TANK_HUD)
        click = TANK_HUD[TANK_HUD.index('/obj/screen/tank/display/Click()'):]
        click = click[:click.index('\n/obj/')]
        self.assertIn('usr != parentmob', click)
        self.assertIn('vehicle_crew_mfd_open(parentmob)', click)
        self.assertIn('/proc/vehicle_crew_mfd_open(mob/living/human/H)', VEHICLE)
        layout = TANK_HUD[TANK_HUD.index('/proc/tank_hud_layout(station)'):TANK_HUD.index('// Putting the panel up')]
        for station in ('DRIVER', 'GUNNER', 'LOADER', 'COMMANDER'):
            block = layout.split('if (TANK_STATION_%s)' % station)[1].split('if (TANK_STATION_')[0]
            self.assertEqual(block.count('/obj/screen/tank/display = "'), 1, station)
            spots = re.findall(r'= "(\d+,\d+)"', block)
            self.assertEqual(len(spots), len(set(spots)), station)



class AirshipDisplayPages(unittest.TestCase):
    """The helm displays of a player-built airship (kind "airship")."""

    PAGES = ('HELM', 'GAS')

    def script(self):
        script = page_html().split('<script>')[1]
        return script, script[script.index('// ---- an airship (kind airship)'):script.index('// ---- a car, truck, APC or tank')]

    def test_every_airship_page_has_a_layout(self):
        html = page_html()
        self.assertIn('mfd_kind()\n\treturn "airship"', AIRSHIP)
        offered = re.search(r'return list\(("[A-Z]+"(?:, "[A-Z]+")*)\)', AIRSHIP).group(1)
        self.assertEqual(tuple(re.findall(r'"([A-Z]+)"', offered)), self.PAGES)
        renderers = {'HELM': 'asHelm', 'GAS': 'asGas'}
        for page in self.PAGES:
            self.assertEqual(html.count("id='p_airship_%s'" % page), 1)
            self.assertIn("'airship/%s':%s" % (page, renderers[page]), html)
            self.assertEqual(html.count('function %s(d){' % renderers[page]), 1)
            self.assertIn("key=='airship/%s'" % page, html)

    def test_airship_script_keeps_to_its_own_names(self):
        # One script for every kind: the airship's functions carry the as prefix,
        # none is written twice and it adds no table of its own.
        script, mine = self.script()
        names = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', script)
        added = [n for n in re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', mine) if re.match(r'as[A-Z]', n)]
        self.assertGreaterEqual(len(added), 10)
        for name in added:
            self.assertEqual(names.count(name), 1, name)
        self.assertEqual(re.findall(r'(?m)^var ([A-Z_]{3,})=', mine), [])
        # Its ids keep clear of every other page's.
        html = page_html()
        for ident in set(re.findall(r"id='(as[hg]_\w+)'", html)):
            self.assertEqual(html.count("id='%s'" % ident), 1, ident)

    def test_airship_keys_send_the_orders_the_helm_takes(self):
        html = page_html()
        # Keys ask for an airship, only on HELM, and only send what the reading offers.
        self.assertIn("if(R.kind=='airship'&&R.page=='HELM'&&i>=0&&i<cs.length)go('control',cs[i]);", html)
        order = AIRSHIP[AIRSHIP.index('/obj/structure/airship_helm/mfd_order('):AIRSHIP.index('proc/mfd_helm_controls()')]
        self.assertIn('if (order != "control")', order)
        self.assertIn('if (page != "HELM")', order)
        self.assertIn('value in mfd_helm_controls()', order)
        self.assertIn('helm_choice(H, value)', order)
        # The page finds these keys by their menu words: the helm must still offer them.
        controls = AIRSHIP[AIRSHIP.index('proc/mfd_helm_controls()'):AIRSHIP.index('proc/mfd_helm()')]
        for control in ('Full ahead', 'Half ahead', 'Slow ahead', 'All stop', 'Head north', 'Head east', 'Head south',
                        'Head west', 'Cast off', 'Hold position', 'Lift off', 'Land'):
            self.assertIn('"%s"' % control, controls)
        for used in ("hasCtl('Lift off')", "hasCtl('Land')", "hasCtl('Hold position')", 'Cast off|Hold position|Lift off|Land',
                     'Head (north|east|south|west)', "TEL=['All stop','Slow ahead','Half ahead','Full ahead']"):
            self.assertIn(used, html)

    def test_airship_keyboard_gives_only_orders_to_hand(self):
        keys = page_html().split('document.onkeydown=')[1].split('window.onresize')[0]
        branch = keys[keys.index("else if(R.kind=='airship'&&SHOWN=='airship/HELM')"):]
        branch = branch[:branch.index('\n')]
        # The telegraph and the turns only, and nothing the reading's controls do not hold.
        self.assertIn('var ao=asKey(k);', branch)
        self.assertIn("var ai=ao?hasCtl(ao):-1;if(ai>=0&&!e.repeat){go('control',ao);", branch)
        self.assertEqual(branch.count('go('), 1)
        self.assertIn('function asKey(k){return k==65?null:helmOrder(k);}', page_html())
        # GAS takes no keyboard.
        self.assertNotIn('airship/GAS', keys)

    def test_airship_pages_read_what_the_helm_sends(self):
        script, mine = self.script()
        helm = AIRSHIP[AIRSHIP.index('proc/mfd_helm()'):AIRSHIP.index('proc/mfd_gas()')]
        for key in ('telegraph', 'best', 'heading', 'turning', 'holding', 'landed', 'changing_level', 'voyage', 'refusal'):
            self.assertIn('"%s" =' % key, helm)
            self.assertRegex(mine + script[script.index('function helmOrder('):script.index('function helmKeyOf(')], r'\bd\.%s\b' % key)
        for key in ('wind_from', 'wind', 'wind_word', 'drives', 'lift', 'load', 'controls'):
            self.assertIn('R["%s"]' % key, helm)
            self.assertRegex(mine, r'\bd\.%s\b' % key)
        self.assertIn('R["summary"]', helm)
        self.assertIn("else if(key=='airship/HELM')t=d.summary||'';", script)
        for key in ('name', 'kind', 'ready', 'push', 'fuel'):
            self.assertIn('"%s" =' % key, helm)
            self.assertRegex(mine, r'\bD\.%s\b' % key)
        gas = AIRSHIP[AIRSHIP.index('proc/mfd_gas()'):]
        for key in ('lift', 'load', 'tiles', 'landed', 'sinking', 'falling', 'cells', 'hydrogen'):
            self.assertRegex(gas, r'R\["%s"\]|"%s" =' % (key, key))
            self.assertRegex(mine, r'\bd\.%s\b' % key)
        for key in ('name', 'gas', 'fill', 'holes', 'burnt', 'lift', 'max_lift', 'across', 'along'):
            self.assertIn('"%s" =' % key, gas)
            self.assertRegex(mine, r'\bc\.%s\b' % key)
        # The page tells the two gases apart by these words.
        self.assertIn("c.gas=='hydrogen'", mine)
        self.assertIn("c.gas=='helium'", mine)
        # DM sends FALSE as 0: a flag must not be tested with ===false or ===true.
        self.assertNotRegex(mine, r'[!=]==\s*(false|true)')

    def test_airship_lift_is_marked_against_her_load(self):
        html = page_html()
        script, mine = self.script()
        # One bar for both pages: red under her load, flashing when she falls as the helm reckons it.
        self.assertEqual(mine.count('asLift('), 3)
        self.assertIn('low=lift<load,fall=!landed&&lift*2<load', mine)
        self.assertIn('sink=!landed&&lift<load,fall=!landed&&lift*2<load', mine)
        self.assertIn('R["sinking"] = !B.landed() && lift < load', AIRSHIP)
        self.assertIn('R["falling"] = !B.landed() && lift * 2 < load', AIRSHIP)
        self.assertIn('.aslb.low i{background:#ff5d4a}', html)
        self.assertIn('@keyframes asfall', html)
        self.assertIn('.aslb.fall i', html)

class DivingDisplayPages(unittest.TestCase):
    """DIVE: the diving board of a diving hull (kind "hull") and the personal submersible's cockpit (kind "submersible")."""

    def script(self):
        script = page_html().split('<script>')[1]
        naval = (MFD_DIR / 'mfd-naval.js').read_text(encoding='utf-8')
        mine = naval[naval.index('// ---- diving: the board of a diving hull'):naval.index('// ---- the crew stations of a submarine')]
        return script, mine, mine[mine.index('// ---- DIVE (hull)'):mine.index('// ---- DIVE (submersible)')], mine[mine.index('// ---- DIVE (submersible)'):]

    def test_both_dive_pages_have_a_layout(self):
        html = page_html()
        self.assertIn('/obj/structure/hull_dive_station/mfd_kind()\n\treturn "hull"', HULL)
        self.assertIn('/obj/structure/hull_dive_station/mfd_pages(mob/user)\n\treturn ledger() ? list("DIVE") : null', HULL)
        self.assertIn('. += "DIVE"', HULL)
        self.assertIn('/obj/structure/submersible/mfd_kind()\n\treturn "submersible"', SUBMERSIBLE_MFD)
        self.assertIn('/obj/structure/submersible/mfd_pages(mob/user)\n\treturn list("DIVE")', SUBMERSIBLE_MFD)
        for kind, renderer in (('hull', 'dvHull'), ('submersible', 'sbDive')):
            self.assertEqual(html.count("id='p_%s_DIVE'" % kind), 1)
            self.assertIn("'%s/DIVE':%s" % (kind, renderer), html)
            self.assertEqual(html.count('function %s(d){' % renderer), 1)
            self.assertIn("key=='%s/DIVE'" % kind, html)

    def test_diving_script_keeps_to_its_own_names(self):
        # One script for every kind: the diving pages' functions carry the dv and sb
        # prefixes and none is written twice; they add one table.
        script, mine, hull, sub = self.script()
        names = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', script)
        added = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', mine)
        own = [n for n in added if re.match(r'(dv|sb)[A-Z]', n)]
        self.assertGreaterEqual(len(own), 10)
        for name in own:
            self.assertEqual(names.count(name), 1, name)
        # Whatever else starts a line as a function is nested in one of them, named as in the other pages.
        self.assertLessEqual(set(added) - set(own), {'put', 'Y', 'tag', 'pt', 'seg', 'wedge', 'beside'})
        # Tables are the top-level names in capitals (W, H and the like are locals).
        self.assertEqual(re.findall(r'(?m)^var ([A-Z_]{3,})=', mine), ['DVZ'])
        self.assertEqual(len(re.findall(r'(?m)^var DVZ=', script)), 1)
        # Its ids keep clear of every other page's (sb0, sb1... are the train's stop keys).
        html = page_html()
        ids = set(re.findall(r"id='((?:dv|sbm)_\w+)'", html))
        self.assertGreaterEqual(len(ids), 30)
        for ident in ids:
            self.assertEqual(html.count("id='%s'" % ident), 1, ident)
        self.assertNotRegex(mine, r'id="sb\'\+')
        self.assertIn('id="sbmk\'+i+\'"', sub)
        self.assertIn('id="dvk\'+i+\'"', hull)

    def test_dive_keys_send_the_controls_the_reading_offers(self):
        script, mine, hull, sub = self.script()
        # A key asks for its own kind and page, and only sends what the reading's controls hold.
        self.assertIn("function dvOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}", mine)
        self.assertIn("function sbOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='submersible'&&R.page=='DIVE'&&i>=0&&i<cs.length)go('control',cs[i]);}", mine)
        self.assertEqual(mine.count('go('), 2)
        self.assertIn('onclick="dvOrd(\'+i+\')"', hull)
        self.assertIn('onclick="sbOrd(\'+i+\')"', sub)
        # The diving station takes the keys its ledger offers (Dive or Surface, and Deeper and Rise down the water storeys); the tiller offers no key and the page says where the keys are.
        station = HULL[HULL.index('/obj/structure/hull_dive_station/mfd_reading('):]
        self.assertIn('R["controls"] = L.dive_controls()', station)
        self.assertIn('if (order != "control")', station)
        self.assertIn('if (!(value in L.dive_controls()))', station)
        tiller = HULL[HULL.index('if ("DIVE")'):HULL.index('/obj/structure/hull_tiller/mfd_order(')]
        self.assertIn('R["controls"] = list()', tiller)
        self.assertIn('dive and surface her at the diving station', hull)
        for word in ("c=='Dive'", "c=='Surface'"):
            self.assertIn(word, hull)
        # The submersible's keys, worded as its controls proc words them.
        controls = SUBMERSIBLE_MFD[SUBMERSIBLE_MFD.index('proc/mfd_dive_controls('):SUBMERSIBLE_MFD.index('/obj/structure/submersible/mfd_order(')]
        order = SUBMERSIBLE_MFD[SUBMERSIBLE_MFD.index('/obj/structure/submersible/mfd_order('):]
        self.assertIn('if (order != "control")', order)
        self.assertIn('value in mfd_dive_controls(user)', order)
        for control in ('Dive', 'Surface', 'Dock', 'Launch', 'Lamps on', 'Lamps off', 'Sonar ping'):
            self.assertIn('"%s"' % control, controls)
            self.assertIn('"%s"' % control, order)
        self.assertIn('/^(Dive|Surface|Dock|Launch)$/', sub)
        self.assertIn("c=='Lamps off'", sub)

    def test_dive_pages_take_no_keyboard(self):
        keys = page_html().split('document.onkeydown=')[1].split('window.onresize')[0]
        self.assertNotIn('DIVE', keys)
        self.assertNotIn('submersible', keys)
        self.assertNotRegex(keys, r'\b(dv|sb)[A-Z]\w*\(')

    def test_hull_dive_page_reads_what_the_ledger_sends(self):
        script, mine, hull, sub = self.script()
        reading = DIVING[DIVING.index('proc/dive_reading()'):DIVING.index('// ---------------------------------------------------------------- fittings')]
        for key in ('dived', 'station', 'powered', 'ballast', 'tiles', 'rating', 'deep_rated', 'plates', 'plates_needed',
                    'air_bank', 'air_max', 'blow_cost', 'fill', 'dive_fill', 'founder_fill', 'holes', 'lost_trim',
                    'zone', 'too_deep', 'rooms', 'room_max', 'unsealed', 'refusal'):
            self.assertRegex(reading, r'R\["%s"\]|"%s" =' % (key, key))
            self.assertRegex(hull, r'\bd\.%s\b' % key)
        self.assertRegex(hull, r'\bd\.controls\b')
        # The three states, large.
        for word in ("al='SURFACED'", "al='DIVED'", "al='LOST TRIM'"):
            self.assertIn(word, hull)
        # The zones are told apart by the names the ledger sends.
        for zone in ('the shelf', 'open water', 'the deep', 'the abyss'):
            self.assertIn('return "%s"' % zone, (ROOT / 'code/modules/1713/machinery/modular_vehicles/ships/seabed.dm').read_text(encoding='utf-8'))
        self.assertIn("var DVZ=['the shelf','open water','the deep','the abyss'];", mine)
        # The bank is red when it will not bring her up; trimmed means tanks for every tile.
        self.assertIn('lowAir=bank<cost&&(dived||amax<cost)', hull)
        self.assertIn('trimmed=tiles>0&&bal>=tiles', hull)
        self.assertIn('return dive_station() && ballast() >= tiles', DIVING)
        self.assertIn('wet=df>0&&fill>=df,heavy=ff>0&&fill>=ff', hull)
        self.assertIn('if (fill() >= HULL_DIVE_MAX_FILL)', DIVING)
        self.assertIn('"founder_fill" = HULL_DIVE_FOUNDER_FILL', DIVING)
        self.assertIn('if (fill() >= HULL_DIVE_FOUNDER_FILL_SEA)', (ROOT / 'code/modules/naval/hull_sea_storeys.dm').read_text(encoding='utf-8'))
        # The refusal has a box of its own, and its words are the ledger's.
        self.assertIn('class="dvref', hull)
        self.assertIn("'CANNOT SURFACE':'CANNOT DIVE'", hull)
        self.assertIn('esc(why)', hull)
        # DM sends FALSE as 0: a flag must not be tested with ===false or ===true.
        self.assertNotRegex(mine, r'[!=]==\s*(false|true)')

    def test_submersible_page_reads_what_the_submersible_sends(self):
        script, mine, hull, sub = self.script()
        gauges = SUBMERSIBLE[SUBMERSIBLE.index('proc/dive_gauges()'):SUBMERSIBLE.index('// ---- The charger ----')]
        for key in ('state', 'busy', 'docked_in', 'bay_near', 'zone', 'rating', 'too_deep', 'hull', 'battery', 'lamps', 'flask',
                    'oxygen', 'oxygen_fresh', 'co2', 'cabin_temp', 'breathable', 'crew', 'seats', 'sonar', 'sonar_range',
                    'dive_refusal'):
            self.assertIn('"%s" =' % key, gauges)
            self.assertRegex(sub, r'\bd\.%s\b' % key)
        self.assertIn('R["controls"] = mfd_dive_controls(user)', SUBMERSIBLE_MFD)
        self.assertRegex(sub, r'\bd\.controls\b')
        for key in ('name', 'pilot', 'awake'):
            self.assertIn('"%s" =' % key, gauges)
            self.assertRegex(sub, r'\bm\.%s\b' % key)
        # The three states by the words the submersible sends.
        self.assertIn('"state" = docked ? "docked" : (submerged() ? "submerged" : "surface")', gauges)
        self.assertIn("under=st=='submerged',dock=st=='docked'", sub)
        # The echoes are read by the game's own words for the four ways. Open water is 0, so a
        # ping that met open water all round still arrives keyed by direction.
        self.assertIn('last_sonar[dir2text(d)] = run >= SUBMERSIBLE_SONAR_RANGE ? 0 : run + 1', SUBMERSIBLE)
        self.assertIn('known(v)&&Number(v)>0?Number(v):0', sub)
        self.assertIn("var CARD=['north','east','south','west'];", script)
        self.assertIn('v=s[CARD[i]]', sub)
        self.assertIn('if(s instanceof Array){if(!s.length)return null;return [0,0,0,0];}', sub)
        # The marks on the gauges are the game's: the battery warns under a fifth, the hull loses a zone under half.
        self.assertIn('battery < SUBMERSIBLE_BATTERY_MAX / 5', SUBMERSIBLE)
        self.assertIn('return health < hull_max / 2 ? SEA_ZONE_SHELF : SEA_ZONE_OPEN', SUBMERSIBLE)
        self.assertIn("bar('BATTERY',bat,pct(bat)+' <small>%</small>',[[0.2,0]],0.2)", sub)
        self.assertIn("bar('HULL',hl,pct(hl)+' <small>%</small>',[[0.5,0]],0.5)", sub)

    def test_five_page_keys_close_up_when_the_bar_is_narrow(self):
        html = page_html()
        self.assertIn("kb.className='';kb.innerHTML=h;if(kb.scrollWidth>kb.clientWidth)kb.className='tight';", html)
        self.assertIn("+'#'+kb.clientWidth;", html)
        self.assertIn('#keys.tight .sk{min-width:0;', html)


class CrewStationPages(unittest.TestCase):
    """SONAR at a built hull's sonar station (kind "hull") and REACTOR at a reactor desk (kind "reactor")."""

    def script(self):
        script = page_html().split('<script>')[1]
        naval = (MFD_DIR / 'mfd-naval.js').read_text(encoding='utf-8')
        return script, naval[naval.index('// ---- the crew stations of a submarine'):naval.index('mfdMountHtml(')]

    def test_both_pages_have_a_layout(self):
        html = page_html()
        self.assertIn('/obj/structure/hull_sonar_station/mfd_kind()\n\treturn "hull"', SONAR)
        self.assertIn('return ledger() ? list("SONAR") : null', SONAR)
        self.assertIn('/obj/structure/reactor_desk/mfd_kind()\n\treturn "reactor"', REACTOR_DESK)
        self.assertIn('return list("REACTOR")', REACTOR_DESK)
        for key, renderer in (('hull/SONAR', 'snSonar'), ('reactor/REACTOR', 'rpReactor')):
            self.assertEqual(html.count("id='p_%s'" % key.replace('/', '_')), 1)
            self.assertIn("'%s':%s" % (key, renderer), html)
            self.assertEqual(html.count('function %s(d){' % renderer), 1)
            self.assertIn("key=='%s'" % key, html)

    def test_script_keeps_to_its_own_names(self):
        script, mine = self.script()
        names = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', script)
        added = re.findall(r'(?m)^function ([A-Za-z_$][\w$]*)\(', mine)
        own = [n for n in added if re.match(r'(sn|rp)[A-Z]', n)]
        self.assertGreaterEqual(len(own), 10)
        for name in own:
            self.assertEqual(names.count(name), 1, name)
        self.assertLessEqual(set(added) - set(own), {'pt', 'seg', 'wedge', 'tag'})
        self.assertEqual(re.findall(r'(?m)^var ([A-Z_]{3,})=', mine), ['SND', 'RPB'])
        html = page_html()
        ids = set(re.findall(r"id='((?:sn|rp)_\w+)'", html))
        self.assertGreaterEqual(len(ids), 20)
        for ident in ids:
            self.assertEqual(html.count("id='%s'" % ident), 1, ident)

    def test_keys_send_only_the_controls_the_reading_offers(self):
        script, mine = self.script()
        self.assertIn("function snOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='hull'&&R.page=='SONAR'&&i>=0&&i<cs.length)go('control',cs[i]);}", mine)
        self.assertIn("function rpOrd(i){var cs=(R.d&&R.d.controls)||[];if(R.kind=='reactor'&&R.page=='REACTOR'&&i>=0&&i<cs.length)go('control',cs[i]);}", mine)
        self.assertEqual(len(re.findall(r'\bgo\(', mine)), 2)
        order = SONAR[SONAR.index('/obj/structure/hull_sonar_station/mfd_order('):]
        self.assertIn('if (order != "control" || page != "SONAR")', order)
        for control in ('Listen', 'Ping', 'Reset the breaker'):
            self.assertIn('if ("%s")' % control, order)
        self.assertIn('if (order != "control" || page != "REACTOR")', REACTOR_DESK)
        keys = page_html().split('document.onkeydown=')[1].split('window.onresize')[0]
        self.assertNotIn('SONAR', keys)
        self.assertNotIn('REACTOR', keys)

    def test_pages_read_what_the_stations_send(self):
        script, mine = self.script()
        reading = SONAR[SONAR.index('/obj/structure/hull_sonar_station/mfd_reading('):SONAR.index('/obj/structure/hull_sonar_station/mfd_order(')]
        for key in ('refusal', 'storey', 'listen_range', 'ping_range', 'ping_ready', 'breaker', 'mode', 'age', 'contacts', 'echoes', 'controls'):
            self.assertIn('R["%s"]' % key, reading)
            self.assertIn('d.%s' % key, mine)
        contact = SONAR[SONAR.index('/proc/sonar_contact('):SONAR.index('/proc/sonar_contacts(')]
        for key in ('what', 'kind', 'bearing', 'tiles', 'level', 'dx', 'dy'):
            self.assertIn('"%s" = ' % key, contact)
            self.assertIn('c.%s' % key, mine)
        # The echoes come keyed by dir2text's eight words.
        for word in ('north', 'northeast', 'east', 'southeast', 'south', 'southwest', 'west', 'northwest'):
            self.assertIn("'%s'" % word, mine)
        desk = REACTOR_DESK[REACTOR_DESK.index('/obj/structure/reactor_desk/mfd_reading('):REACTOR_DESK.index('/obj/structure/reactor_desk/mfd_order(')]
        for key in ('refusal', 'breaker', 'reactor', 'state', 'gauges', 'controls'):
            self.assertIn('D["%s"]' % key, desk)
            self.assertIn('d.%s' % key, mine)
        gauge = REACTOR_CREWED[REACTOR_CREWED.index('/proc/crewed_gauge('):REACTOR_CREWED.index('// ---- The shared fission core')]
        for key in ('name', 'value', 'unit', 'warn', 'max', 'bands'):
            self.assertIn('"%s"' % key, gauge)
            self.assertIn('g.%s' % key, mine)
        # The states the page colours and the bands it marks are the ones the reactors use.
        for state in ('running', 'shut down', 'scrammed', 'ruined'):
            self.assertIn('"%s"' % state, REACTOR_CREWED)
            self.assertIn("st=='%s'" % state, mine)
        # Each reactor sends its own marks with its core temperature; the page falls back to the plant's.
        for name, mark in (('PLANT_TEMP_FULL', 30), ('PLANT_ALARM_TEMP', 45), ('PLANT_SCRAM_TEMP', 60), ('PLANT_BURN_TEMP', 80)):
            self.assertRegex(REACTOR_CREWED, r'#define %s %d\b' % (name, mark))
        self.assertIn('list(PLANT_TEMP_FULL, PLANT_ALARM_TEMP, PLANT_SCRAM_TEMP, PLANT_BURN_TEMP)', REACTOR_CREWED)
        self.assertIn('list(null, round(scram_temp() * 0.75), scram_temp(), 100)', REACTOR_CREWED)
        self.assertIn('dflt=[30,45,60,80]', mine)
        self.assertIn('rpBand(v,M)', mine)


if __name__ == '__main__':
    unittest.main()
