"""restore_plain_cell() leaves out two per-entry procs that do nothing for turfs."""

from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]


class PlainCellTests(unittest.TestCase):
    def test_no_turf_answers_the_procs_left_out(self):
        pattern = re.compile(r"^(/turf[\w/]*|/atom)/(?:proc/)?(persistence_import_fields|persistence_reset_omitted_fields)\(", re.M)
        found = []
        for path in sorted((ROOT / "code").rglob("*.dm")):
            for match in pattern.finditer(path.read_text(encoding="utf-8", errors="replace")):
                found.append(match.group(0))
        # The one on /atom returns at once for a type saved by its allowlist, as turfs are.
        self.assertEqual(found, ["/atom/persistence_reset_omitted_fields("])

    def test_turfs_are_saved_by_their_allowlist(self):
        text = (ROOT / "code/modules/persistence/functions.dm").read_text(encoding="utf-8")
        body = text.split("/datum/proc/persistence_uses_field_allowlist()\n", 1)[1].split("\n\n", 1)[0]
        self.assertTrue(body.startswith("\tif (istype(src, /turf))\n\t\treturn TRUE\n"), body)


if __name__ == "__main__":
    unittest.main()
