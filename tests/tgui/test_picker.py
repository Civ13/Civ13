"""Source contracts for the icon picker that replaces input() lists. Not DM or
native execution; tests/tgui/picker_probe.dm runs the same code on the engine."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PICKER = (ROOT / 'code/modules/nano/modules/picker.dm').read_text()
RECIPES = (ROOT / 'code/modules/1713/processing_recipes.dm').read_text()


def section(source, start, end=None):
    body = source.split(start, 1)[1]
    return body.split(end, 1)[0] if end else body


class PickerContract(unittest.TestCase):
    def test_included_and_registered(self):
        dme = (ROOT / 'civ13.dme').read_text()
        self.assertIn('#include "code\\modules\\nano\\modules\\picker.dm"', dme)
        self.assertIn("'picker.tmpl': Picker,", (ROOT / 'tgui/src/interfaces/index.tsx').read_text())

    def test_answer_is_checked_by_index_and_disabled_rows_are_refused(self):
        choose = section(PICKER, '/datum/nano_module/prompt/picker/choose(index)', '/datum/nanoui/tgui/prompt/picker')
        for guard in ('finished', '!isnum(index)', 'index != round(index)', 'index < 0', 'index > length(options)', 'if (O["disabled"])'):
            self.assertLess(choose.index(guard), choose.index('finish(index)'))
        self.assertIn('/datum/nanoui/tgui/prompt/picker/allowed_actions()\n\treturn list("answer", "images", "detail")', PICKER)
        consume = section(PICKER, '/datum/nanoui/tgui/prompt/picker/consume_topic', '/proc/pick_option(')
        for guard in ('!prompt.finished', '!plain_page', 'frontend_acknowledged', 'status == STATUS_INTERACTIVE', 'usr == user'):
            self.assertLess(consume.index(guard), consume.index('update()'))

    def test_falls_back_to_the_classic_list(self):
        pick = section(PICKER, '/proc/pick_option(', '#undef')
        self.assertIn('if (C && !C.modern_ui_failed)', pick)
        self.assertIn('var/fell_back = picker.fell_back', pick)
        fallback = 'WWinput(user, isnull(classic_message) ? message : classic_message, title, default_name, names)'
        self.assertLess(pick.index('qdel(picker)'), pick.index(fallback))
        self.assertIn('new(user, message, title, options, default, details)', pick)
        # Options that cannot be picked never reach the classic list.
        classic = pick[pick.index('// The classic list'):]
        self.assertLess(classic.index('if (O["disabled"])\n\t\t\tcontinue'), classic.index('names += O["name"]'))
        # The picker keeps the prompt's own fallback and endings; it adds no page of its own.
        self.assertNotIn('show_plain_page()', PICKER)

    def test_asking_again_replaces_the_open_window(self):
        pick = section(PICKER, '/proc/pick_option(', '// The classic list')
        self.assertLess(pick.index('old.finish(null)'), pick.index('picker.open()'))
        self.assertIn('C.open_pickers -= title', pick)

    def test_pictures_are_budgeted_cached_per_client_and_text_is_escaped(self):
        image = section(PICKER, '/proc/picker_image(', '/proc/picker_is_layered(')
        self.assertLess(image.index('C.pick_icon_cache[key]'), image.index('browse_rsc('))
        self.assertLess(image.index('if (budget[1] <= 0)'), image.index('browse_rsc('))
        self.assertIn('"pick_[md5(key)].png"', image)
        self.assertIn('/client/var/tmp/list/pick_icon_cache', PICKER)
        data = section(PICKER, '/datum/nano_module/prompt/picker/prompt_data()', '/datum/nano_module/prompt/picker/open()')
        for field in ('O["name"]', 'picker_option_desc(O)', '"[detail]"', 'message'):
            self.assertIn(f'html_encode({field})', data)

    def test_defines_are_file_local(self):
        for name in ('PICKER_IMAGE_BATCH', 'PICKER_ROW_HEIGHT', 'PICKER_MAX_HEIGHT'):
            self.assertIn(f'#define {name} ', PICKER)
            self.assertIn(f'#undef {name}', PICKER)

    def test_side_pane_is_optional_checked_and_escaped(self):
        # A picker without a details source sends no pane and refuses the action.
        data = section(PICKER, '/datum/nano_module/prompt/picker/proc/detail_data(', '/datum/nano_module/prompt/picker/proc/show_detail(')
        self.assertIn('if (!details || shown_index < 1 || shown_index > length(options))\n\t\treturn null', data)
        for field in ('"[view["label"]]"', '"[note]"', '"[chip]"', '"[item["name"]]"', '"[group["title"]]"'):
            self.assertIn(f'html_encode({field})', data)
        self.assertIn('picker_facing_image(C, sprite[1], sprite[2], sprite[3], budget)', data)
        show = section(PICKER, '/datum/nano_module/prompt/picker/proc/show_detail(index)', '/datum/nano_module/prompt/picker/prompt_data()')
        for guard in ('finished', '!details', '!isnum(index)', 'index != round(index)', 'index < 1', 'index > length(options)'):
            self.assertLess(show.index(guard), show.index('shown_index = index'))
        # Showing a row never answers: only choose() finishes the prompt.
        self.assertNotIn('finish(', show)
        consume = section(PICKER, '/datum/nanoui/tgui/prompt/picker/consume_topic', '/proc/pick_option(')
        self.assertLess(consume.index('usr == user'), consume.index('picker.show_detail(text2num(href_list["detail"]))'))
        facing = section(PICKER, '/proc/picker_facing_image(', '/proc/picker_is_layered(')
        self.assertLess(facing.index('C.pick_icon_cache[key]'), facing.index('browse_rsc('))
        self.assertLess(facing.index('if (budget[1] <= 0)'), facing.index('browse_rsc('))

    def test_lobby_roles_use_the_side_pane_and_previews_cannot_change_the_round(self):
        helpers = (ROOT / 'code/game/mob/new_player/late_choices_helpers.dm').read_text()
        self.assertIn('pick_option(src, message, "Join round", late_join_rows(join_jobs), details = new /datum/picker_details/job_loadout(join_jobs))', helpers)
        # The picked title is still checked against the admitted roles after the window.
        window = section(helpers, 'var/selected_job = pick_option(', 'lobby_join_selected = selected_job')
        self.assertIn('!(selected_job in join_jobs) || !lobby_join_admission_current()', window)
        preview = (ROOT / 'code/game/jobs/job_preview.dm').read_text()
        self.assertIn('#include "code\\game\\jobs\\job_preview.dm"', (ROOT / 'civ13.dme').read_text())
        build = section(preview, '/datum/job/proc/build_loadout_preview(', '/datum/job/proc/loadout_preview_for(')
        self.assertIn('new(null)', build)
        self.assertLess(build.index('try'), build.index('equip(H)'))
        self.assertLess(build.index('equip(H)'), build.index('map.faction1_squad_leaders[squad] = held1'))
        self.assertLess(build.index('job_preview_sprites(H'), build.index('qdel(H)'))
        self.assertNotIn('getFlatIcon', build)
        self.assertNotIn('sleep(', preview)
        self.assertNotIn('spawn(', preview)
        cached = section(preview, '/datum/job/proc/loadout_preview_for(', '/datum/picker_details/job_loadout')
        self.assertLess(cached.index('if (!loadout_preview)\n\t\treturn null'), cached.index('build_loadout_preview(look)'))
        self.assertIn('JOB_PREVIEW_LOOKS', cached)
        # A role whose equip() writes to the map's own state must opt out or be guarded.
        for path, marker in (('code/game/objects/map_metadata/football.dm', 'loadout_preview = FALSE'),
                             ('code/game/objects/map_metadata/liminal_facility.dm', 'loadout_preview = FALSE'),
                             ('code/modules/1713/jobs/ides_of_march.dm', '!istype(H, /mob/living/human/dummy)')):
            self.assertIn(marker, (ROOT / path).read_text())
        writes = re.compile(r'^\t+(?:map|FM|GD|IM|MC|MR)\.[\w\[\]"]+ *(?:[-+|]?=|\.(?:Add|Cut|Remove)\()', re.M)
        known = {'faction1_squad_leaders[squad]', 'faction2_squad_leaders[squad]'}
        for path in sorted((ROOT / 'code').rglob('*.dm')):
            text = path.read_text(encoding='latin-1')
            for match in re.finditer(r'^(/datum/job/[\w/]+)/equip\(.*\n((?:[\t ].*\n|\n)*)', text, re.M):
                for write in writes.finditer(match.group(2)):
                    target = write.group(0).strip().split('.', 1)[1].split(' ')[0]
                    if target in known:
                        continue
                    owner = match.group(1)
                    opted_out = any(re.search(rf'^{re.escape(owner.rsplit("/", up)[0] if up else owner)}\n(?:\t.*\n)*?\tloadout_preview = FALSE', text, re.M)
                                    for up in range(0, 3))
                    self.assertTrue(opted_out, f'{owner}/equip writes {target} in {path.name}: set loadout_preview = FALSE or guard it')

    def test_knapping_uses_the_picker(self):
        for path, station in (('code/modules/1713/flint_mining.dm', 'flint knapping'),
                              ('code/modules/1713/obsidian.dm', 'obsidian knapping')):
            text = (ROOT / path).read_text()
            knap = text[text.index('/proc/knap('):].split('\n/', 1)[0]
            self.assertIn(f'processing_recipe_pick("{station}", H, options, ', knap)
            self.assertNotIn('WWinput(', knap)
        self.assertIn('return pick_option(H, message, title, processing_recipe_options(station, H, choices, plain_display))', RECIPES)
        options = section(RECIPES, '/proc/processing_recipe_options(', '/proc/processing_recipe_pick(')
        self.assertIn('R.output ? R.output : plain_display', options)


    def test_everyday_making_menus_use_the_picker(self):
        for path, start, question in (
                ('code/modules/1713/tools.dm', '/obj/item/weapon/material/shovel/attack_self(', '"What do you want to dig?", "Digging"'),
                ('code/modules/1713/hay.dm', '/obj/item/stack/hay/attack_self(', '"What do you want to make from the hay?", "Hay"'),
                ('code/modules/1713/primitive_woodworking.dm', '/obj/item/stack/material/wood_piece/attackby(', '"Whittle which tool?", "Whittling"'),
                ('code/modules/1713/clay_lime_fire.dm', '/obj/structure/workshop_machine/brick_bench/attackby(', '"What do you want to mould?", "Brick mould bench"'),
                ('code/modules/1713/clay_lime_fire.dm', '/obj/structure/workshop_machine/potters_wheel/attackby(', '"Potter\'s wheel", options'),
                ('code/modules/1713/glass_stone_machines.dm', '/obj/structure/workshop_machine/glass_bench/attackby(', '"Glassblowing bench", options'),
                ('code/game/objects/structures/blacksmithing/blacksmithing.dm', '/obj/structure/anvil/proc/forge_mold_recipe(', '"Anvil", newlist')):
            text = (ROOT / path).read_text(errors='replace')
            body = text[text.index(start):].split('\n/', 1)[0]
            call = body[body.index('pick_option('):].split('\n', 1)[0]
            self.assertIn(question, call, path)
            self.assertNotIn('WWinput(', body[:body.index('pick_option(')].split('picker_option(')[-1], path)
        # The digging rows carry the tile's own refusal.
        tools = (ROOT / 'code/modules/1713/tools.dm').read_text(errors='replace')
        for row in ('Grave', 'Irrigation Channel', 'Pit Latrine', 'Drain Ditch', 'Cesspit', 'Well'):
            self.assertIn(f'dig_refusal(user, TB, "{row}"))', tools)
        # A row the player cannot afford or has not learned is shown with its reason.
        bench = (ROOT / 'code/modules/1713/clay_lime_fire.dm').read_text()
        self.assertIn('batch_refusal(I, choices[label])))', bench)
        anvil = (ROOT / 'code/game/objects/structures/blacksmithing/blacksmithing.dm').read_text()
        self.assertIn('hint ? hint : (ML.capacity < mat ? "The mold holds [ML.capacity] [material]" : null)', anvil)


    def test_tailoring_menus_use_the_picker_and_cutting_stays_a_plain_confirmation(self):
        dress = (ROOT / 'code/modules/1713/dressmaking.dm').read_text(errors='replace')
        for call in ('"Garment", garments', '"Pieces", piece_rows', '"Pattern book", rows)', '"Pattern book", code_rows)', '"Pattern book", remove_rows)'):
            self.assertIn(call, dress)
        self.assertIn('WWinput(user, "Cut this design? You can no longer change the garment or colours afterward.", "Cut fabric", "Keep designing", list("Keep designing", "Cut fabric"))', dress)
        # One dye menu for clothes, bags and furniture.
        self.assertIn('return tailoring_pick_dye(user, ', (ROOT / 'code/modules/1713/furniture_fabric_dye.dm').read_text())
        self.assertIn('return tailoring_pick_dye(user, ', (ROOT / 'code/modules/1713/bag_styling.dm').read_text())
        self.assertEqual(dress.count('tailoring_pick_dye('), 2)
        # Dyed garments are stacked by the window: the server builds and uploads no icon for them.
        helper = dress[dress.index('/proc/tailoring_picker_icon('):].split('\n/', 1)[0]
        self.assertIn('picker_layers(stack)', helper)
        self.assertNotIn('.Blend(', PICKER)
        rows = section(PICKER, '/proc/picker_layer_rows(', '/datum/nano_module/prompt/picker\n')
        self.assertIn('picker_image(C, list(layer[1], layer[2]), budget)', rows)
        self.assertIn('picker_swatch_valid(tint)', rows)

    def test_garden_fabricator_well_and_stores_menus_use_the_picker(self):
        garden = (ROOT / 'code/modules/1713/garden_design.dm').read_text(errors='replace')
        self.assertIn('list(icon, "topiary_[key]")', garden)
        # Blooms are tinted by the window from the bed's own plain sprites.
        self.assertIn('list(icon, "flowerbed_bloom", colours[colour])', garden)
        self.assertIn('picker_layers(bloom_picture)', garden)
        self.assertNotIn('WWinput(', garden)
        # One searchable list replaces the group prompt and the recipe prompt.
        fab = (ROOT / 'code/modules/1713/factory_fabricators.dm').read_text(errors='replace')
        self.assertNotIn('player_input(', fab)
        self.assertNotIn('FACTORY_GROUP_THRESHOLD', fab)
        self.assertIn('factory_recipe_group(R))', section(fab, '/proc/fab_recipe_row(', '/obj/structure/factory_fabricator/attack_hand('))
        hand = section(fab, '/obj/structure/factory_fabricator/attack_hand(', '/obj/structure/factory_fabricator/attackby(')
        self.assertEqual(hand.count('pick_option('), 1)
        # The pick is still checked against tier, medium and knowledge.
        self.assertIn('!crafting_node_allowed(H, R.node)', hand[hand.index('pick_option('):])
        wells = (ROOT / 'code/modules/1713/dug_wells.dm').read_text(errors='replace')
        improve = section(wells, '/obj/structure/sink/well/verb/improve_well()', '// ---- municipal well trials')
        self.assertIn('pick_option(H, ', improve)
        for kind in ('rim', 'cover', 'drain'):
            self.assertIn(f'_option, "{kind}")', improve)
        # The row's reason is advice: the tool, material and outlet checks still run on the pick.
        after = improve[improve.index('pick_option(H, '):]
        self.assertIn('Hold the required tool and, for building, enough of the specified materials.', after)
        self.assertIn('!well_runoff_outlet(outlet_dir)', after)
        stores = (ROOT / 'code/modules/1713/practice_workshop.dm').read_text(errors='replace')
        self.assertIn('picker_option(label, practice_stores_note(label), stock[label], ', stores)
        stock = section(stores, '/proc/practice_stores_stock()', '/proc/practice_stores_note(')
        note = section(stores, '/proc/practice_stores_note(', '/obj/structure/practice_stores/proc/usable_by(')
        labels = re.findall(r'^\t\t"([^"]+)" = /obj', stock, re.M)
        self.assertGreater(len(labels), 25)
        for label in labels:
            self.assertIn(f'if ("{label}")', note)

    def test_bookcase_keychain_and_engine_menus_use_the_picker(self):
        # A row answers with the object itself, so same-named books and keys cannot be confused.
        shelf = (ROOT / 'code/game/objects/structures/bookcase.dm').read_text(errors='replace')
        self.assertIn('picker_option("[rows.len + 1]. [I.name]", null, I, details, null, I)', shelf)
        self.assertIn('if (istype(choice) && !QDELETED(choice) && choice.loc == src)', shelf)
        chain = (ROOT / 'code/game/objects/structures/key_doors/keychain.dm').read_text(errors='replace')
        self.assertIn('picker_option("[rows.len + 1]. [key.key_unlabelled_name()]", null, key, details, null, key)', chain)
        self.assertIn('if (!istype(which) || QDELETED(which) || !(which in choices) || which.loc != src)', chain)
        # The engine row's limits are the ones the size prompt clamps to.
        engines = (ROOT / 'code/modules/1713/machinery/engines/engines.dm').read_text(errors='replace')
        facts = section(engines, '/proc/enginemaker_facts(', '/proc/enginemaker_row(')
        maker = section(engines, '/obj/item/weapon/enginemaker/attack_self(', '/obj/structure/engine/proc/disconnect_cables()')
        pairs = re.findall(r'if \((/obj/structure/engine/internal[a-z/]*)\)\n\t\t\treturn list\((\d+), (\d+), "', facts)
        self.assertEqual(len(pairs), 11)
        for path, low, high in pairs:
            self.assertIn(f'" = {path}', maker)
            built = maker.index(f'new{path}(get_turf(H))')
            self.assertIn(f'enginesize = Clamp(enginesize, {low}, {high})', maker[:built].rsplit('else if (choice ==', 1)[1], path)
        self.assertIn('rows += list(enginemaker_row(label, offered[label], steelamt))', maker)
        self.assertNotIn('WWinput(', maker)

    def test_furniture_project_menus_use_the_picker_and_cutting_stays_a_plain_confirmation(self):
        furniture = (ROOT / 'code/modules/1713/modular_furniture.dm').read_text(errors='replace')
        for call in ('"Upholstery", furniture_slot_rows(', '"Furniture project", rows)', '"Frame", frames, design_shape)', '"Wood finish", finishes, design_finish)', '"Remove upholstery", furniture_slot_rows('):
            self.assertIn(call, furniture)
        self.assertIn('WWinput(H, "Cutting locks this design. Cut the parts?", "Cut parts", "Keep designing", list("Keep designing", "Cut parts")) == "Cut parts"', furniture)
        self.assertEqual(furniture.count('WWinput('), 1)
        # The preview is the finished item's own layers, stacked by the window.
        parts = (ROOT / 'code/modules/1713/furniture_upholstery.dm').read_text(errors='replace')
        picture = section(parts, '/proc/furniture_design_picture(', '/proc/furniture_slot_rows(')
        self.assertIn('furniture_design_layers(shape, finish, part_a, part_b)', picture)
        self.assertIn('return picker_layers(stack)', picture)
        self.assertNotIn('icon(', picture)

    def test_house_arms_and_national_flags_share_one_editor(self):
        arms = (ROOT / 'code/game/mob/groups/house_arms.dm').read_text(errors='replace')
        flag = (ROOT / 'code/game/mob/groups/nation_flag.dm').read_text(errors='replace')
        self.assertIn('var/list/new_arms = heraldry_edit(src, "House Arms", arms)', arms)
        self.assertIn('var/list/chosen = heraldry_edit(src, "National Flag", nation_flag_of(nid))', flag)
        editor = section(arms, '/proc/heraldry_edit(', '/mob/living/human/proc/house_arms_menu(')
        # Nothing is decided by closing the window, and the result is validated.
        self.assertIn('if ("Use this design")\n\t\t\t\treturn house_arms_valid(design) ? design : null', editor)
        self.assertIn('\t\t\telse\n\t\t\t\treturn null', editor)
        # The two tinctures can never be made equal.
        self.assertIn('tinctures[picked] != (for_field ? charge : field)', editor)
        # The preview and the banner draw the same charge sprite, "big cross" included.
        picture = section(arms, '/proc/heraldry_picture(', '/proc/heraldry_edit(')
        self.assertIn('"b_[replacetext(shape, " ", "_")]"', picture)
        self.assertIn('"b_[replacetext(symbol, " ", "_")]"', (ROOT / 'code/game/mob/groups/factions.dm').read_text(errors='replace'))

if __name__ == '__main__':
    unittest.main()
