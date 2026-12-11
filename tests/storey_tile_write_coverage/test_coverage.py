"""Inventory direct backing-turf replacements throughout production DM."""
from collections import Counter
import json
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
LEDGER = Path(__file__).with_name("direct-turf-writes.json")
# Escape, ordinary character, and nonclosing quote never match the same start.
IGNORED = re.compile(r'/\*.*?\*/|//[^\n]*|\{"(?:\\.|"(?!\})|[^"\\])*"\}|"(?:(?:\\.)|[^"\\\n])*"|\'(?:(?:\\.)|[^\'\\\n])*\'', re.S)
DIRECT_WRITE = re.compile(r'(?<![\w/])ChangeTurf\s*\(')
DECLARATION = re.compile(r'^(?:/[^\s(]+/)?ChangeTurf\s*\(')
CLASSES = {"legacy-unreviewed", "physical-terrain", "world-initialization",
           "save-reconstruction", "mapped-storey-operation", "intentional-native-z"}


def calls(text):
    """Keep line numbers; ignore comments, string literals and proc declarations."""
    clean = IGNORED.sub(lambda m: re.sub(r'[^\n]', ' ', m.group()), text)
    scope = "<file scope>"
    for line_no, line in enumerate(clean.splitlines(), 1):
        if line.startswith("/"):
            scope = " ".join(line.split("(", 1)[0].split())
        # The path or class declaration is not a call. Inherited unqualified
        # calls normally live in an indented method body.
        body = line.strip()
        if DECLARATION.match(body) and (line.startswith("/") or
                                         re.search(r'\b(var/|as | = )', body)):
            continue
        for _ in DIRECT_WRITE.finditer(body):
            yield (scope, " ".join(body.split())), line_no


def inventory(root):
    sites = {}
    for path in sorted((root / "code").rglob("*.dm")):
        relative = path.relative_to(root).as_posix()
        for (scope, source), line in calls(path.read_text(encoding="utf-8", errors="replace")):
            sites.setdefault((relative, scope, source), []).append(line)
    return sites


def differences(sites, records):
    expected = Counter({(r["path"], r["scope"], r["source"]): r["count"] for r in records})
    actual = Counter({key: len(lines) for key, lines in sites.items()})
    rows = []
    for key, count in sorted((actual - expected).items()):
        path, scope, source = key
        rows.append(f"Unclassified direct turf write: {path}:{sites[key][-count]} {scope}: {source}")
    for (path, scope, source), count in sorted((expected - actual).items()):
        rows.append(f"Stale ledger entry ({count}): {path} {scope}: {source}")
    return rows


class StoreyTileWriteCoverage(unittest.TestCase):
    def test_all_direct_turf_writes_have_a_current_record(self):
        data = json.loads(LEDGER.read_text(encoding="utf-8"))
        self.assertEqual(data["version"], 1)
        keys = set()
        for record in data["sites"]:
            key = (record["path"], record["scope"], record["source"])
            self.assertNotIn(key, keys)
            keys.add(key)
            self.assertIn(record["class"], CLASSES)
            self.assertTrue(record["why"])
            self.assertIs(type(record["count"]), int)
            self.assertGreater(record["count"], 0)
        missing = differences(inventory(ROOT), data["sites"])
        self.assertFalse(missing, "\n" + "\n".join(missing))

    def test_lexical_scan_and_duplicate_count(self):
        source = '''/turf/proc/ChangeTurf(path)
	return
/proc/example(turf/T)
	// T.ChangeTurf(ignore)
	. = "ChangeTurf(ignore)" // another
	/* T.ChangeTurf(ignore) */
	T . ChangeTurf ( /turf/floor )
	T . ChangeTurf ( /turf/floor )
	ChangeTurf(path)
'''
        matches = list(calls(source))
        self.assertEqual([line for _, line in matches], [7, 8, 9])
        sites = {("code/example.dm", *matches[0][0]): [7, 8]}
        records = [dict(path="code/example.dm", scope=matches[0][0][0],
                        source=matches[0][0][1], count=1)]
        self.assertIn("Unclassified direct turf write", differences(sites, records)[0])
        records[0]["count"] = 2
        self.assertEqual(differences(sites, records), [])
        self.assertIn("Stale ledger entry", differences({}, records)[0])


if __name__ == "__main__":
    unittest.main()
