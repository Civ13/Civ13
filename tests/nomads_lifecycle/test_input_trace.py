"""Own-session input telemetry boundaries and negative controls, no BYOND launch."""
import hashlib
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
FIELDS = ('blackout_click_owner', 'blackout_click_client_ref', 'blackout_click_counts',
          'blackout_click_started', 'blackout_click_expires')


def audit(source, clicks, persistence):
    errors = []
    start = source.index('// BEGIN OWN CLICK TRACE:')
    trace = source[start:source.index('// END OWN CLICK TRACE', start)]
    for guard in ('!blackout_click_counts', 'world.time >= blackout_click_expires',
                  '!C', 'C.mob != src', 'C.ckey != blackout_click_owner',
                  'directory[blackout_click_owner] != C',
                  '"\\ref[C]:[C.blackout_click_session]" != blackout_click_client_ref',
                  '!C.holder', '!(C.holder.rights & R_HOST)'):
        if guard not in trace:
            errors.append('trace auth/window: '+guard)
    if not re.search(r'if\(!\(stage in list\("atom_entry".*?\)\)\)\n\t\treturn', trace):
        errors.append('fixed enum missing')
    if 'min((isnum(counts[stage]) ? counts[stage] : 0) + 1, 65535)' not in trace:
        errors.append('counter bound')
    if re.search(r'\b(?:params|target|A|address|key|name)\b', trace.replace('// BEGIN OWN CLICK TRACE: fixed codes only, no target or parameter retention.', '')):
        errors.append('private trace value')
    calls = re.findall(r'blackout_click_trace\(([^\n]*)\)', clicks)
    if not calls or any(not re.fullmatch('"[a-z_]+"', call) for call in calls):
        errors.append('nonconstant click code')
    for field in FIELDS:
        if '"'+field+'"' not in persistence:
            errors.append('runtime exclusion '+field)
    arm = source[source.index('\tvar/mob/M = C.mob'):source.index('\tvar/start_tick', source.index('\tvar/mob/M = C.mob'))]
    if 'M.blackout_click_expires = world.time + 3000' not in arm or 'M.blackout_click_client_ref != "\\ref[C]:[C.blackout_click_session]"' not in arm:
        errors.append('bounded first-session arming')
    if arm.index('if(M &&') > arm.index('M.blackout_click_expires ='):
        errors.append('unconditional rearm')
    if source.index('C.ckey != own_host') > source.index('\tvar/mob/M = C.mob'):
        errors.append('arm before own-host auth')
    return errors


class InputTrace(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT/'code/modules/persistence/blackout_diagnostics.dm').read_text()
        self.clicks = (ROOT/'code/_onclick/click.dm').read_text()
        self.persistence = (ROOT/'code/modules/persistence/functions.dm').read_text()

    def test_bounded_private_own_session_trace(self):
        self.assertEqual(audit(self.source, self.clicks, self.persistence), [])

    def test_offhost_expiry_raw_params_and_persistence_controls(self):
        for guard in ('C.ckey != blackout_click_owner', 'C.mob != src',
                      'world.time >= blackout_click_expires', '!(C.holder.rights & R_HOST)'):
            with self.subTest(guard=guard):
                self.assertTrue(audit(self.source.replace(guard, 'FALSE'), self.clicks, self.persistence))
        self.assertTrue(audit(self.source, self.clicks.replace('blackout_click_trace("entry")', 'blackout_click_trace(params)'), self.persistence))
        for field in FIELDS:
            self.assertTrue(audit(self.source, self.clicks, self.persistence.replace('"'+field+'"', '"omitted"')))

    def assert_disabled_trace_preserves_prior_source(self, clicks):
        # Immutable f907c70ee5409eb3c833ed78ad163537bcb4d3fc, normalized LF.
        # #3337 (10d264e5896221b34949ee4b67c0fd2b94bde249) deliberately
        # changed posture movement after telemetry was introduced. Require its
        # exact block in each named proc, then reverse only that reviewed delta
        # in this projection. Keep the original full-file hash and all gates.
        approved_posture = (
            '\tif (nloc == oloc)\n'
            '\t\tif (ishuman(src))\n'
            '\t\t\tvar/mob/living/human/subtile_human = src\n'
            '\t\t\tif (subtile_human.human_subtile_offset_owned && (step_x || step_y))\n'
            '\t\t\t\tsubtile_human.human_subtile_posture_move(F)\n'
            '\t\t\telse\n'
            '\t\t\t\tMove(F)\n'
            '\t\telse\n'
            '\t\t\tMove(F)\n'
            '\tscrambling = FALSE'
        )
        historical_posture = '\tif (nloc == oloc)\n\t\tMove(F)\n\tscrambling = FALSE'
        # The paid crawl change then admits the subtile crawl before each
        # posture wait and guards proning's turf argument. Reverse only those
        # exact reviewed blocks too.
        def crawl_block(delay, posture, message='', redraw=''):
            return ('\tif (ishuman(src))\n'
                    '\t\tvar/mob/living/human/crawling_human = src\n'
                    + redraw +
                    '\t\tcrawling_human.body_motion_crawl(' + delay + ')\n'  # body_motion.dm
                    '\t\ttry\n'
                    '\t\t\tif (crawling_human.human_subtile_crawl_move(F, ' + delay + ', "' + posture + '"))\n'
                    + message +
                    '\t\t\t\tscrambling = FALSE\n'
                    '\t\t\t\treturn\n'
                    '\t\tcatch (var/exception/crawl_error)\n'
                    '\t\t\tscrambling = FALSE\n'
                    '\t\t\tthrow crawl_error\n')
        crawl_deltas = {
            'scramble': [(crawl_block('9*slowness', 'scramble', "\t\t\t\tvisible_message(\"<span class = 'red'><b>[src]</b> crawls with difficulty!</span>\")\n")
                          + '\tsleep(9*slowness)\n', '\tsleep(9*slowness)\n')],
            'proning': [('(var/turf/floor/F)\n\tif (!isturf(F))\n\t\treturn FALSE\n', '(var/turf/floor/F)\n'),
                        # The head leads an east or west crawl and the body redraws
                        # belly down before the pull (update_icons.dm posture_display_sync).
                        ('\t// The head leads an east or west crawl; a crawl north or south keeps its side.\n'
                         '\tvar/crawl_dir = get_dir(src, F)\n'
                         '\tif (crawl_dir & WEST)\n\t\tdir = WEST\n'
                         '\telse if (crawl_dir & EAST)\n\t\tdir = EAST\n'
                         '\telse if (ishuman(src))\n'
                         '\t\tvar/mob/living/human/side_human = src\n'
                         '\t\tdir = side_human.posture_drawn_dir ? side_human.posture_side : prone_facing_dir(dir)\n'
                         '\telse\n\t\tdir = prone_facing_dir(dir)\n',
                         '\tif (dir == NORTH || dir == NORTHWEST || dir == NORTHEAST || dir == WEST)\n'
                         '\t\tdir = WEST\n\telse\n\t\tdir = EAST\n'),
                        ('\tvar/prone_delay = get_prone_delay()\n' + crawl_block('prone_delay', 'prone', redraw='\t\tcrawling_human.update_posture_transform()\n') + '\tsleep(prone_delay)\n',
                         '\tsleep(get_prone_delay())\n')],
        }
        prior = re.sub(r'^.*blackout_click_trace\("[a-z_]+"\)\n', '', clicks, flags=re.M)
        for proc in ('scramble', 'proning'):
            declaration = '/mob/proc/' + proc + '(var/turf/floor/F)\n'
            self.assertEqual(prior.count(declaration), 1, 'posture proc: ' + proc)
            start = prior.index(declaration)
            end = prior.index('\n/', start)
            body = prior[start:end]
            self.assertEqual(body.count(approved_posture), 1, 'approved posture block: ' + proc)
            body = body.replace(approved_posture, historical_posture)
            for approved, historical in crawl_deltas[proc]:
                self.assertEqual(body.count(approved), 1, 'approved crawl block: ' + proc)
                body = body.replace(approved, historical)
            prior = prior[:start] + body + prior[end:]
        # #4196 reads the ladder direction before clearing the view.
        approved_ladder = ('\t\t\tvar/ladder_direction = H.laddervision_direction()\n'
                           '\t\t\tH.update_laddervision(null)\n'
                           '\t\t\tH.visible_message("<span class = \'notice\'>[H] stops looking [ladder_direction] the ladder.</span>")\n')
        historical_ladder = ('\t\t\tH.update_laddervision(null)\n'
                             '\t\t\tH.visible_message("<span class = \'notice\'>[H] stops looking [H.laddervision_direction()] the ladder.</span>")\n')
        self.assertEqual(prior.count(approved_ladder), 1, 'approved ladder stop block')
        prior = prior.replace(approved_ladder, historical_ladder)
        # #4686 lets a knocked-down human grab or help themselves before the incapacitated return;
        # #5896 routes the grab through self_grab so a groin grab can hold it in.
        approved_self_help = ('\tif (weakened && A == src && ishuman(src) && !stat && !paralysis && !stunned && (a_intent == I_GRAB || a_intent == I_HELP))\n'
                              '\t\t// Knocked down: grab yourself to press on a wound, or help yourself up.\n'
                              '\t\tvar/mob/living/human/self_helper = src\n'
                              '\t\tif (canClick())\n'
                              '\t\t\tsetClickCooldown(10)\n'
                              '\t\t\tif (a_intent == I_GRAB)\n'
                              '\t\t\t\tself_helper.self_grab(self_helper.targeted_organ == "random" ? null : self_helper.targeted_organ)\n'
                              '\t\t\telse\n'
                              '\t\t\t\tself_helper.try_get_up()\n'
                              '\t\treturn\n')
        self.assertEqual(prior.count(approved_self_help), 1, 'approved self-help block')
        prior = prior.replace(approved_self_help, '')
        # #5079 keeps melee from reaching across a tree canopy (tree_climbing.dm):
        # an adjacent click on someone up a tree (or from one) fires a gun or
        # is refused, and kick/jump/bite are refused the same way.
        approved_tree_reach = ('\t\t\t// Up a tree, or at the foot of one: no melee across the canopy\n'
                               '\t\t\t// (tree_climbing.dm). A gun still fires; anything else is refused.\n'
                               '\t\t\tif (ismob(A) && tree_melee_blocked(src, A))\n'
                               '\t\t\t\tif (istype(W, /obj/item/weapon/gun))\n'
                               '\t\t\t\t\tW.afterattack(A, src, FALSE, params)\n'
                               '\t\t\t\telse\n'
                               '\t\t\t\t\ttree_melee_refused(src, A)\n'
                               '\t\t\t\treturn\n')
        self.assertEqual(prior.count(approved_tree_reach), 1, 'approved tree reach block')
        prior = prior.replace(approved_tree_reach, '')
        approved_tree_middle = ('\t\tif ((M.middle_click_intent == "kick" || M.middle_click_intent == "jump" || M.middle_click_intent == "bite") && ismob(src) && tree_melee_refused(M, src))\n'
                                '\t\t\treturn\n')
        self.assertEqual(prior.count(approved_tree_middle), 1, 'approved tree middle-click block')
        prior = prior.replace(approved_tree_middle, '')
        # #9096 lets the orbit map-turn prototype (orbit_map_turn.dm, off unless
        # a debug verb made it) see what a drag starts on.
        approved_map_turn = ('\t// PROTOTYPE, off unless a debug verb made it (orbit_map_turn.dm): what a\n'
                             '\t// drag starts on is what is drawn under the pointer on a turned map.\n'
                             '\tif (orbit_map_turn)\n'
                             '\t\torbit_map_turn.press(object, params)\n')
        self.assertEqual(prior.count(approved_map_turn), 1, 'approved orbit map turn block')
        prior = prior.replace(approved_map_turn, '')
        # Click-to-move (click_route.dm): Ctrl+click away from an adjacent
        # thing walks a route instead of the no-op CtrlClick.
        approved_click_route = ('\t// Ctrl+click on something next to you pulls it; anywhere else walks\n'
                                '\t// there along the quickest route (click_route.dm).\n'
                                '\tif (!(ismovable(A) && A.Adjacent(src)) && click_route_to(A))\n'
                                '\t\treturn\n')
        self.assertEqual(prior.count(approved_click_route), 1, 'approved click route block')
        prior = prior.replace(approved_click_route, '')
        # Touch and familiarity hooks run once per dispatched click and never
        # change where the click goes (repository.dm, familiarity.dm).
        approved_touch_hook = '\tmagic_touch_hook(src, A) // repository.dm: a readied tie catches this touch; the click goes on as usual\n'
        self.assertEqual(prior.count(approved_touch_hook), 1, 'approved touch hook')
        prior = prior.replace(approved_touch_hook, '')
        approved_familiar_click = '\tnote_familiar_click(src, W, A) // research familiarity (familiarity.dm)\n'
        self.assertEqual(prior.count(approved_familiar_click), 1, 'approved familiarity hook')
        prior = prior.replace(approved_familiar_click, '')
        # #6785/#6793 hold travellers still while they leave for another land
        # (travel_hold.dm): clicks, touches and the click cooldown wait out the trip.
        approved_travel_holds = (
            ('\t// Held still while they leave for another land (travel_hold.dm).\n'
             '\tif (travel_hold_input(src))\n'
             '\t\treturn\n', 'travel hold input'),
            ('\t// Travellers leaving, their things and their ship are not to be touched;\n'
             '\t// they can still be looked at (travel_hold.dm).\n'
             '\tif (travel_holds && !(modifiers["shift"] && !modifiers["ctrl"] && !modifiers["alt"] && !modifiers["middle"]) && travel_hold_refuses(src, A))\n'
             '\t\treturn\n', 'travel hold touch'),
            ('\t// Held still while they leave for another land (travel_hold.dm).\n'
             '\tif (travel_held())\n'
             '\t\treturn FALSE\n', 'travel hold cooldown'),
        )
        for approved, label in approved_travel_holds:
            self.assertEqual(prior.count(approved), 1, 'approved ' + label)
            prior = prior.replace(approved, '')
        # #7150 adds Shift+Alt as an explicit item-pile choice. Keep the
        # original click baseline and check this addition as an exact block.
        approved_item_pile_choice = (
            "\t// A deliberate pile selection resumes here as one ordinary click, keeping\n"
            "\t// the normal facing, hand, reach, cooldown and attack dispatch below.\n"
            "\tif (modifiers[\"shift\"] && modifiers[\"alt\"] && !modifiers[\"ctrl\"] && !modifiers[\"middle\"] && !modifiers[\"right\"] && ishuman(src))\n"
            "\t\tvar/mob/living/human/H = src\n"
            "\t\tvar/turf/site = isturf(A) ? A : A.loc\n"
            "\t\tif (isturf(site) && H.item_pile_can_choose(site))\n"
            "\t\t\tvar/list/options = item_pile_options(H, site)\n"
            "\t\t\tif (item_pile_has_choice(options))\n"
            "\t\t\t\tvar/obj/item/selected = H.item_pile_choose(site, options)\n"
            "\t\t\t\tif (!selected)\n"
            "\t\t\t\t\treturn\n"
            "\t\t\t\tA = selected\n"
            "\t\t\t\tparams = \"left=1\"\n"
            "\t\t\t\tmodifiers = params2list(params)\n"
        )
        self.assertEqual(prior.count(approved_item_pile_choice), 1, 'approved item pile choice block')
        prior = prior.replace(approved_item_pile_choice, '')
        # #7543 dispatches only an upstairs Throw click before ordinary item
        # actions. Undo precisely that intentional gameplay addition here.
        approved_upstairs_throw = ('\t\tif (H.window_lob_click(A, modifiers["right"]))\n'
                                   '\t\t\treturn\n')
        self.assertEqual(prior.count(approved_upstairs_throw), 1, 'upstairs Throw click guard')
        prior = prior.replace(approved_upstairs_throw, '', 1)
        # #10734 takes the clicks of somebody marking walls out (wall_marks.dm).
        # It returns FALSE at once for everybody else.
        approved_wall_marking = ('\t\tif (wall_marking_click(H, A)) // marking walls out (wall_marks.dm)\n'
                                 '\t\t\treturn\n')
        self.assertEqual(prior.count(approved_wall_marking), 1, 'wall marking click guard')
        prior = prior.replace(approved_wall_marking, '', 1)
        # #9149 keeps reach on one same-level storey (loft_storeys.dm).
        approved_loft_reach = (
            '\t\t\t// Up on a loft or under one: only the same storey is in reach\n'
            '\t\t\t// (loft_storeys.dm). A gun still fires.\n'
            '\t\t\tif (loft_reach_blocked(src, A))\n'
            '\t\t\t\tif (istype(W, /obj/item/weapon/gun))\n'
            '\t\t\t\t\tW.afterattack(A, src, FALSE, params)\n'
            '\t\t\t\telse\n'
            '\t\t\t\t\tloft_reach_refused(src, A)\n'
            '\t\t\t\treturn\n')
        self.assertEqual(prior.count(approved_loft_reach), 1, 'loft reach guard')
        prior = prior.replace(approved_loft_reach, '', 1)
        # Football pressure keeps to one storey (within_reach, #9251).
        approved_storey_reach = 'else if (ishuman(A) && within_reach(H, A)) //if we dont have the ball'
        self.assertEqual(prior.count(approved_storey_reach), 1, 'storey-aware football reach')
        prior = prior.replace(approved_storey_reach, 'else if (ishuman(A) && get_dist(H,A) <= 1) //if we dont have the ball', 1)
        # Mouse input takes back player control at the client boundary.
        # A scheduled repeat from an already-held button is game work.
        for callback in (
            '/client/MouseDown(object, location, control, params)',
            '/client/MouseUp(object, location, control, params)',
            '/client/MouseDrag(src_object,atom/over_object,src_location,over_location,src_control,over_control,params)',
        ):
            approved = callback + '\n\tagent_human_input()\n'
            self.assertEqual(prior.count(approved), 1, 'approved player takeover in ' + callback)
            prior = prior.replace(approved, callback + '\n', 1)
        approved_repeat = 'owner.Click(target, location, control, params, human_input = FALSE)'
        self.assertEqual(prior.count(approved_repeat), 1, 'approved automatic click origin')
        prior = prior.replace(approved_repeat, 'owner.Click(target, location, control, params)', 1)
        # #10214 lets go of the ball through the weak link macro: the same values
        # in the same order, and the link clears when its target is destroyed.
        for approved, plain, count in (
            ('SET_WEAK_ON(H, football, null)', 'H.football = null', 3),
            ('SET_WEAK_ON(FB, owner, null)', 'FB.owner = null', 2),
            ('SET_WEAK_ON(FB, last_owner, H)', 'FB.last_owner = H', 1),
            ('SET_WEAK_ON(H.football, owner, null)', 'H.football.owner = null', 1),
            ('SET_WEAK_ON(H.football, last_owner, H)', 'H.football.last_owner = H', 1),
        ):
            self.assertEqual(prior.count(approved), count, 'approved ball link: ' + approved)
            prior = prior.replace(approved, plain)
        # #10290 moves the limbs along: a kick names its motion, and using what is
        # in the hand plays that thing's own. Neither changes where the click goes.
        for approved, label in (
            ('\t\t\t\tH.limb_blow_next = "kick"\n', 'kick motion'),
            ('\t\tif (ishuman(src))\n'
             '\t\t\tvar/mob/living/human/user = src\n'
             '\t\t\tuser.limb_use(W)\n', 'use motion'),
        ):
            self.assertEqual(prior.count(approved), 1, 'approved ' + label)
            prior = prior.replace(approved, '')
        # #10433 faces furniture squarely (furniture_use.dm) and moves the arm that
        # puts a thing in or on it. What is hit, and when, is the same.
        for approved, plain, label in (
            ('\t\t\tvar/way = get_dir(src, A) || dir\n'
             '\t\t\tturn_to_use(A, way) // furniture_use.dm: furniture is faced squarely\n',
             '\t\t\tdir = get_dir(src, A)\n', 'furniture facing'),
            ('\t\t\t\t\tif (A != get_step(src, way))\n', '\t\t\t\t\tif (A != get_step(src, dir))\n', 'tile in front'),
            ('\t\t\t\tvar/began = world.time\n', '', 'put motion start'),
            ('\t\t\t\tif (began == world.time && isobj(A) && ishuman(src))\n'
             '\t\t\t\t\tvar/mob/living/human/user = src\n'
             '\t\t\t\t\tuser.limb_put(A, W) // furniture_use.dm\n', '', 'put motion'),
        ):
            self.assertEqual(prior.count(approved), 1, 'approved ' + label)
            prior = prior.replace(approved, plain)
        # Timers run on the shared core's scheduler; only a comment named the old one.
        approved_timer_note = '// click on a timer, one cycle per burst_delay'
        self.assertEqual(prior.count(approved_timer_note), 1, 'automatic fire timer note')
        prior = prior.replace(approved_timer_note, '// click on SStimer, one cycle per burst_delay', 1)
        # The storey lookup check wants a reason on whole-tile lookups (tools/storeys).
        approved_storey_note = " // any storey: a noose knows who hangs from it"
        self.assertEqual(prior.count(approved_storey_note), 1, 'storey lookup note')
        prior = prior.replace(approved_storey_note, '', 1)
        # #10903 lets a player on the browser page, who has no client, examine with Shift+click.
        approved_examine = ("\tif (user.client ? user.client.eye == user : discord_play_session(user))"
                            " // on the browser page there is no client\n")
        self.assertEqual(prior.count(approved_examine), 1, 'browser page examine')
        prior = prior.replace(approved_examine, '\tif (user.client && user.client.eye == user)\n', 1)
        self.assertEqual(hashlib.sha256(prior.rstrip('\n').encode()).hexdigest(),
                         'b90920f8c3ba661629fcb505c6f0476b585fb8ce1dc885f312e9f2a3dfcb8a90',
                         'entire prior click source')

    def test_disabled_trace_preserves_entire_prior_click_source(self):
        self.assert_disabled_trace_preserves_prior_source(self.clicks)

    def test_disabled_trace_rejects_changed_posture_guard(self):
        for proc in ('scramble', 'proning'):
            with self.subTest(proc=proc):
                start = self.clicks.index('/mob/proc/' + proc + '(var/turf/floor/F)\n')
                changed = self.clicks[:start] + self.clicks[start:].replace(
                    'subtile_human.human_subtile_offset_owned && (step_x || step_y)',
                    'FALSE', 1)
                self.assertNotEqual(changed, self.clicks)
                with self.assertRaisesRegex(AssertionError, 'approved posture block: ' + proc):
                    self.assert_disabled_trace_preserves_prior_source(changed)

    def test_disabled_trace_rejects_changed_crawl_block(self):
        for proc, old, new in (('scramble', '9*slowness, "scramble"', '9, "scramble"'),
                               ('proning', 'prone_delay, "prone"', 'prone_delay * 2, "prone"'),
                               ('proning', '\tif (!isturf(F))\n\t\treturn FALSE\n', '')):
            with self.subTest(proc=proc, old=old):
                start = self.clicks.index('/mob/proc/' + proc + '(var/turf/floor/F)\n')
                changed = self.clicks[:start] + self.clicks[start:].replace(old, new, 1)
                self.assertNotEqual(changed, self.clicks)
                with self.assertRaisesRegex(AssertionError, 'approved crawl block: ' + proc):
                    self.assert_disabled_trace_preserves_prior_source(changed)

    def test_disabled_trace_rejects_changed_posture_call(self):
        for proc in ('scramble', 'proning'):
            with self.subTest(proc=proc):
                start = self.clicks.index('/mob/proc/' + proc + '(var/turf/floor/F)\n')
                changed = self.clicks[:start] + self.clicks[start:].replace(
                    'subtile_human.human_subtile_posture_move(F)', 'Move(F)', 1)
                self.assertNotEqual(changed, self.clicks)
                with self.assertRaisesRegex(AssertionError, 'approved posture block: ' + proc):
                    self.assert_disabled_trace_preserves_prior_source(changed)

    def test_disabled_trace_rejects_missing_posture_block(self):
        start = self.clicks.index('/mob/proc/proning(var/turf/floor/F)\n')
        block_start = self.clicks.index('\tif (nloc == oloc)\n', start)
        block_end = self.clicks.index('\tscrambling = FALSE', block_start)
        changed = self.clicks[:block_start] + self.clicks[block_end:]
        with self.assertRaisesRegex(AssertionError, 'approved posture block: proning'):
            self.assert_disabled_trace_preserves_prior_source(changed)

    def test_disabled_trace_rejects_changed_item_pile_dispatch(self):
        changed = self.clicks.replace('H.item_pile_choose(site, options)', 'options[1]', 1)
        self.assertNotEqual(changed, self.clicks)
        with self.assertRaisesRegex(AssertionError, 'approved item pile choice block'):
            self.assert_disabled_trace_preserves_prior_source(changed)

    def test_disabled_trace_rejects_changed_click_gate(self):
        changed = self.clicks.replace('if (world.time <= next_click)', 'if (FALSE)', 1)
        self.assertNotEqual(changed, self.clicks)
        with self.assertRaisesRegex(AssertionError, 'entire prior click source'):
            self.assert_disabled_trace_preserves_prior_source(changed)

    def test_capture_never_changes_gameplay_clocks(self):
        self.assertNotRegex(self.source, r'\.(?:next_click|next_move|may_do_after|may_do_mob)\s*=(?!=)')
        saver=(ROOT/'code/modules/persistence/saving.dm').read_text()
        self.assertIn('if(!A || istype(A, /client))', saver)


if __name__ == '__main__':
    unittest.main()
