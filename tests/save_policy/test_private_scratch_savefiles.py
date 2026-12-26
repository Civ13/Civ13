"""Persistence scratch savefiles must not come from BYOND's shared cache.

An anonymous /savefile lives in the per-user BYOND cache that every Dream
Daemon on the host shares. Mars and Jungle started in the same second on
2026-11-13, picked the same cache file and Windows refused the second one
("file is in use"), so both worlds failed loading their saves. Persistence
code makes scratch files through new_scratch_savefile(), which gives each
world its own files on Windows and only deletes files nothing references.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
PERSISTENCE = ROOT / 'code/modules/persistence'
LEGACY_HELPER = PERSISTENCE / 'stream/save_stream.dm'
HELPER = ROOT / 'core/core/modules/persistence/save_stream.dm'
ANONYMOUS = re.compile(r'new\s*/savefile\s*(\(\s*\))?\s*$|savefile/\w+\s*=\s*new\s*(\(\s*\))?\s*$', re.M)


def helper_body(text):
    start = text.index('/proc/new_scratch_savefile()')
    end = text.index('\n/proc/', start + 1)
    return text[start:end]


class PrivateScratchSavefileTest(unittest.TestCase):
    def test_persistence_makes_no_anonymous_savefiles(self):
        found = []
        for path in sorted(PERSISTENCE.rglob('*.dm')) + [HELPER]:
            text = path.read_text(encoding='utf-8')
            if path in (HELPER, LEGACY_HELPER):
                text = text.replace(helper_body(text), '')
            for match in ANONYMOUS.finditer(text):
                line = text.count('\n', 0, match.start()) + 1
                found.append(f'{path.relative_to(ROOT)}:{line}')
        self.assertEqual(found, [], 'use new_scratch_savefile() for scratch savefiles')

    def test_windows_files_are_private_to_the_world(self):
        body = helper_body(HELPER.read_text(encoding='utf-8'))
        self.assertIn('if (world.system_type != MS_WINDOWS)\n\t\treturn new /savefile', body)
        self.assertIn('persistence_scratch_dir()', body)
        text = HELPER.read_text(encoding='utf-8')
        start = text.index('/proc/persistence_scratch_dir()')
        self.assertIn('world.port', text[start:text.index('\n/proc/', start + 1)])
        self.assertIn('data/scratch-saves/[persistence_scratch_run]/', body)

    def test_a_refused_name_is_skipped_instead_of_failing_the_load(self):
        # Gaia 2026-11-14 (00:36 and 09:07): "Cannot open ...\\95.sav: file is
        # in use" threw from new(path) and stopped the stream load.
        text = HELPER.read_text(encoding='utf-8')
        body = helper_body(text)
        self.assertIn('#define PERSISTENCE_SCRATCH_OPEN_ATTEMPTS 8', text)
        loop = body.index('for (var/attempt = 1, attempt <= PERSISTENCE_SCRATCH_OPEN_ATTEMPTS, attempt++)')
        self.assertLess(loop, body.index('[++persistence_scratch_serial].sav'))
        self.assertLess(body.index('try\n\t\t\tvar/savefile/S = new(path)'), body.index('catch (var/exception/error)'))
        self.assertLess(body.index('catch (var/exception/error)'), body.rindex('return new /savefile'))

    def test_sweep_only_deletes_unreferenced_files(self):
        text = HELPER.read_text(encoding='utf-8')
        start = text.index('/proc/sweep_released_scratch_savefiles()')
        body = text[start:text.index('\n/proc/', start + 1)]
        self.assertIn('refcount(F) <= unused', body)
        self.assertLess(body.index('del(F)'), body.index('fdel(path)'))

    def test_streams_sweep_their_files_when_they_close(self):
        # Gaia 2026-12-15: a load ends without making another scratch file, so
        # its last 142 files (689 MB) stayed on disk until the next save.
        text = HELPER.read_text(encoding='utf-8')
        start = text.index('/datum/save_stream/proc/close()')
        close = text[start:text.index('\n/', start + 1)]
        self.assertIn('sweep_released_scratch_savefiles_soon()', close)
        start = text.index('/proc/sweep_released_scratch_savefiles_soon()')
        soon = text[start:text.index('\n/proc/', start + 1)]
        self.assertIn('set waitfor = FALSE', soon)
        self.assertLess(soon.index('sleep('), soon.index('sweep_released_scratch_savefiles()'))
        self.assertIn('var/global/persistence_scratch_sweep_pending = FALSE\n', text)

    def test_a_finished_load_lets_go_of_its_reader(self):
        text = (PERSISTENCE / 'loading.dm').read_text(encoding='utf-8')
        end = text.index('log_startup_progress("Finished loading.")')
        self.assertLess(text.index('drop_segment_reader()', end), text.index('return TRUE', end))

    def test_value_files_stay_in_the_run_folder(self):
        text = HELPER.read_text(encoding='utf-8')
        for name in ('savestream_template_', 'savestream_value_'):
            for match in re.finditer('"([^"]*)' + name, text):
                self.assertEqual(match.group(1), '[persistence_scratch_dir()]')


if __name__ == '__main__':
    unittest.main()
