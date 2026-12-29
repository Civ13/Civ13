"""Contracts for persistence load, preflight, stream reader, and scratch dir optimizations."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
LOADING = (ROOT / 'code/modules/persistence/loading.dm').read_text(encoding='utf-8')
LEVEL_STREAM = (ROOT / 'code/modules/persistence/stream/level_stream.dm').read_text(encoding='utf-8')
SAVE_STREAM = (ROOT / 'core/core/modules/persistence/save_stream.dm').read_text(encoding='utf-8')
CORE_HOOKS = (ROOT / 'code/datums/core_hooks_civ13.dm').read_text(encoding='utf-8')
CONFIG = (ROOT / 'code/datums/configuration.dm').read_text(encoding='utf-8')
CONFIG_TXT = (ROOT / 'config/config.txt').read_text(encoding='utf-8')


def proc_body(text, signature):
    start = text.index(signature)
    following = re.search(r'\n/', text[start + len(signature):])
    end = start + len(signature) + following.start() if following else len(text)
    return text[start:end]


class LoadPreflightOptimizationsTest(unittest.TestCase):
    def test_large_load_and_preflight_tables_use_alist(self):
        validate = proc_body(LOADING, '/map_storage/proc/validate_world_save()')
        for var in ('validated_lists', 'turf_refs', 'entry_set', 'pending_refs', 'tracked', 'parent_of'):
            self.assertIn(f'var/list/{var} = alist()', validate, f'{var} should be alist()')
        # Positional queues stay plain lists.
        for var in ('pending_children', 'pending_parents'):
            self.assertIn(f'var/list/{var} = list()', validate, f'{var} must remain plain list()')
        load_contents = proc_body(LOADING, '/map_storage/proc/load_world_contents(')
        self.assertIn('loaded_lists = alist()', load_contents)
        self.assertNotIn('loaded_lists = list()', load_contents)
        self.assertIn('saved_turfs = alist()', load_contents)
        self.assertNotIn('saved_turfs = list()', load_contents)

    def test_warm_segment_reader_retained_only_for_active_load_and_rebound_safely(self):
        validate = proc_body(LOADING, '/map_storage/proc/validate_world_save()')
        self.assertIn('persistence_active_operation.current(src, "load")', validate)
        self.assertIn('segment_reader.base_path == first_segmented_path', validate)
        self.assertIn('segment_reader.index = null', validate)
        catch_part = validate.split('catch(var/exception/e)', 1)[1]
        self.assertIn('drop_segment_reader()', catch_part)

        segments = proc_body(LOADING, '/map_storage/proc/level_segments(savefile/F)')
        self.assertIn('segment_reader.base_path == "[F.name]"', segments)
        self.assertIn('segment_reader.generation == F["/generation"]', segments)
        self.assertIn('segment_reader.format_version == version', segments)
        self.assertIn('segment_reader.index = F', segments)
        self.assertNotIn('/datum/level_segment_reader/stream', LOADING)

        load_contents = proc_body(LOADING, '/map_storage/proc/load_world_contents(')
        end = load_contents.index('log_startup_progress("Finished loading.")')
        self.assertLess(load_contents.index('drop_segment_reader()', end), load_contents.index('return TRUE', end))

    def test_load_entry_fields_copies_dir_once_and_preserves_runtime_cache_contracts(self):
        body = proc_body(LOADING, '/map_storage/proc/load_entry_fields(')
        self.assertEqual(body.count('savefile.dir.Copy()'), 1)
        self.assertIn('var/list/saved_fields = savefile.dir.Copy()', body)
        self.assertIn('for(var/v in saved_fields)', body)
        self.assertIn('if(lazy_field_saved_raw(object, v, saved_fields))', body)
        self.assertIn('var/raw_value = savefile[v]', body)
        self.assertIn('if(islist(raw_value))\n\t\t\t\t\tsavefile.cd = entry_dir', body)
        self.assertIn('if(persistence_runtime_field(object, v))\n#ifdef', body)
        # What both ways of restoring fields end with resets the defaults.
        finish = proc_body(LOADING, '/map_storage/proc/finish_entry_fields(')
        self.assertIn('restore_omitted_defaults(object, saved_fields)', finish)
        defaults = proc_body(LOADING, '/map_storage/proc/restore_omitted_defaults(')
        self.assertIn('if(!persistence_type_vars(object)[v]) continue', defaults)
        self.assertIn('!(v in saved_fields) && !persistence_runtime_field(object, v))', defaults)

    def test_same_type_turf_skips_changeturf_and_double_activation(self):
        load_entry = proc_body(LOADING, '/map_storage/proc/Load_Entry(')
        self.assertIn('if(old_turf.type != type)', load_entry)
        self.assertIn('restored_floor.irrigation_prepare_load()', load_entry)
        self.assertIn('restored_turf.snowfall_ground_icon()', load_entry)
        load_contents = proc_body(LOADING, '/map_storage/proc/load_world_contents(')
        self.assertIn('if(T.type != saved_type)', load_contents)
        self.assertIn('if(T.type != type)', load_contents)

    def test_post_load_lighting_collects_turfs_and_luminous_atoms_after_hooks(self):
        load_contents = proc_body(LOADING, '/map_storage/proc/load_world_contents(')
        hook_pos = load_contents.index('ob.persistence_restore_finished()')
        collect_pos = load_contents.index('loaded_light_atoms += light_candidate')
        self.assertLess(hook_pos, collect_pos)
        self.assertIn('light_candidate.vars["light_range"] && light_candidate.vars["light_power"]', load_contents)
        self.assertIn('|| light_candidate.vars["light"]', load_contents)
        self.assertIn('for(var/turf/light_turf in loaded_turfs)', load_contents)
        self.assertIn('for(var/atom/light_owner in loaded_light_atoms)', load_contents)

    def test_stream_reader_avoids_redundant_lru_churn_and_caches_last_entry_shard(self):
        self.assertIn('open_order[open_order.len] != key', LEVEL_STREAM)
        self.assertIn('last_entry_shard', LEVEL_STREAM)
        self.assertIn('last_entry_file = null', LEVEL_STREAM)

    def test_persistence_scratch_dir_config_and_validation(self):
        self.assertIn('var/persistence_scratch_dir = null', CONFIG)
        self.assertIn('if ("persistence_scratch_dir")', CONFIG)
        self.assertIn('PERSISTENCE_SCRATCH_DIR', CONFIG_TXT)
        hooks_scratch = proc_body(CORE_HOOKS, '/datum/core_hooks/civ13/persistence_scratch_dir()')
        self.assertIn('return config ? config.persistence_scratch_dir : null', hooks_scratch)
        norm = proc_body(SAVE_STREAM, '/proc/persistence_normalize_scratch_dir(raw)')
        self.assertIn('findtext(path, "..")', norm)
        self.assertIn('if (!drive && !posix)\n\t\treturn null', norm)
        self.assertIn('text2ascii(path, i) < 32', norm)
        root = proc_body(SAVE_STREAM, '/proc/persistence_scratch_root()')
        self.assertIn('var/default_root = "data/scratch-saves/"', root)
        self.assertIn('core_hooks().persistence_scratch_dir()', root)
        self.assertIn('persistence_normalize_scratch_dir(configured)', root)
        self.assertIn('text2file("ok", probe_path)', root)
        self.assertIn('fdel(probe_path)', root)

    def test_decode_value_file_retries_sharing_locks_and_cleans_up(self):
        body = proc_body(SAVE_STREAM, '/datum/save_stream/proc/decode_value_file(file_name)')
        self.assertIn('var/list/known\n', body)
        self.assertEqual(body.count('var/list/known'), 1)
        self.assertIn('for (var/attempt = 1, attempt <= 10, attempt++)', body)
        self.assertIn('for (var/attempt = 1, attempt <= 20, attempt++)', body)
        self.assertEqual(body.count('known = decoded_values[key]'), 2)
        self.assertEqual(body.count('del(value_file)'), 1)
        self.assertIn('key = md5(file(file_name))', body)
        self.assertIn('if (attempt <= 3 || (attempt % 4) == 0)', body)
        self.assertIn('value_file = new(file_name)', body)
        self.assertIn('fcopy(file_name, copy_name)', body)
        self.assertIn('active_copy = copy_name', body)
        self.assertIn('if (!active_copy && fexists(copy_name))\n\t\t\t\tfdel(copy_name)', body)
        self.assertIn('sleep(attempt <= 3 ? 2 : (attempt <= 10 ? 5 : 15))', body)
        self.assertIn('decode_value_file failed for [file_name] after 20 attempts', body)
        after_catch = body.split('catch (var/exception/err)', 1)[1]
        self.assertLess(after_catch.index('del(value_file)'), after_catch.index('if (read_error)\n\t\tthrow read_error'))
        self.assertLess(after_catch.index('fdel(file_name)'), after_catch.index('if (read_error)\n\t\tthrow read_error'))
        self.assertLess(after_catch.index('if (active_copy)\n\t\tfdel(active_copy)'), after_catch.index('if (read_error)\n\t\tthrow read_error'))

    def test_new_scratch_savefile_sleeps_on_open_failure(self):
        body = proc_body(SAVE_STREAM, '/proc/new_scratch_savefile()')
        catch_part = body.split('catch (var/exception/error)', 1)[1].split('return new /savefile', 1)[0]
        self.assertIn('sleep(2)', catch_part)

    def test_stream_helper_preflight_and_blob_seed_have_fallback(self):
        self.assertIn('helper_can_preflight()', SAVE_STREAM)
        self.assertIn('savestream_preflight', SAVE_STREAM)
        self.assertIn('call_ext savestream_preflight failed', SAVE_STREAM)
        self.assertIn('preflight_supported = FALSE', SAVE_STREAM)
        self.assertIn('helper_can_seed_blobs()', SAVE_STREAM)
        self.assertIn('savestream_seed_blobs', SAVE_STREAM)
        self.assertIn('call_ext savestream_seed_blobs failed', SAVE_STREAM)
        self.assertIn('blob_seed_supported = FALSE', SAVE_STREAM)
        self.assertIn('/map_storage/stream_level_preflight(', LEVEL_STREAM)
        self.assertIn('backup_stream = "map_backups/[level_stream_name(path)]"', LEVEL_STREAM)
        self.assertIn('stream.seed_blobs(backup_stream)', LEVEL_STREAM)
        validate = proc_body(LOADING, '/map_storage/proc/validate_world_save()')
        self.assertIn('stream_level_preflight(F, round_state["generation"])', validate)
        self.assertIn('/map_storage/proc/stream_level_preflight(', LOADING)




if __name__ == '__main__':
    unittest.main()
