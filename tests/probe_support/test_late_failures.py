"""Native probes must not let a failed check escape the verdict.

On the pinned engine a probe's catch holds across sleeps in its own run, but a
check that throws in a spawn() block, a `set waitfor = FALSE` proc or a game
callback that has slept never reaches that catch (engine_probe.dm pins this).
A spawn() written inside a try block is worse: its throw lands in the catch on
the spawned thread, which then runs the rest of the proc a second time.

This scan flags, in tests/**/*.dm:
- a spawn() block or no-wait proc that can reach a throw (directly or through
  procs in the same file), has no catch of its own and does not itself end the
  run or write its result;
- a spawn() written inside a try block whose spawned code can throw.
A file whose world/Error override records the error is safe from the first
kind: the lost throw still fails the run there.

Fix a hit by recording the failure (probe_guard.dm's probe_guard_check or
probe_guard_fail, or a catch that stores it where the verdict reads it).
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
TESTS = ROOT / 'tests'
# Copies of game sources kept as fixtures, not probes.
NOT_PROBES = {
    'tests/egg_box_count/original_fancy.dm',
    'tests/human_subtile/scheduler_core_draft.dm',
}
NOT_PROBE_DIRS = ('tests/snowfall_ground/fixtures/',)
# Lossy on purpose: it pins the engine behaviour the scan guards against.
ENGINE_PROBE = 'tests/probe_support/engine_probe.dm'
PROC_HEAD = re.compile(r'^(/?[\w/]+)\((.*)\)\s*(//.*)?$')
THROW = re.compile(r'\bthrow\b(?!_)')
SPAWN = re.compile(r'\bspawn\s*\(')
TRY = re.compile(r'^\s*try\s*(//.*)?$')
NOWAIT = re.compile(r'set\s+waitfor\s*=\s*(0|FALSE)\b')
WORLD_ERROR = re.compile(r'^/?world/Error\(')
# Writing the result or ending the world; plain world.log output is not an ending.
ENDS_RUN = re.compile(r'\btext2file\s*\(|\bdel\s*\(\s*world\s*\)|\bshutdown\s*\(')
CATCH = re.compile(r'^\s*catch\b')
ASSIGN = re.compile(r'^\s*([A-Za-z_][\w.]*)\s*(\+\+|--|\+=|-=|\|=|=(?!=))', re.M)


def indent(line):
    return len(line) - len(line.lstrip(' \t'))


def code(text):
    return re.sub(r'//.*', '', text)


def strip_handled(text):
    """Drop the bodies of try blocks that a catch at the same depth handles."""
    lines = text.split('\n')
    out, i = [], 0
    while i < len(lines):
        line = lines[i]
        if TRY.match(line):
            block = block_after(lines, i)
            nxt = i + len(block)
            while nxt < len(lines) and not lines[nxt].strip():
                nxt += 1
            if nxt < len(lines) and CATCH.match(lines[nxt]) and indent(lines[nxt]) == indent(line):
                i = nxt + 1  # keep the catch body: a throw there still escapes
                continue
        out.append(line)
        i += 1
    return '\n'.join(out)


def block_after(lines, i):
    """The indented block that belongs to line i (the rest of line i included)."""
    base = indent(lines[i])
    out = [lines[i]]
    j = i + 1
    while j < len(lines) and (not lines[j].strip() or lines[j].startswith('#') or indent(lines[j]) > base):
        out.append(lines[j])
        j += 1
    return out


class ProbeFile:
    def __init__(self, path):
        self.lines = [code(line) for line in path.read_text(encoding='utf-8', errors='replace').splitlines()]
        heads = [i for i, line in enumerate(self.lines) if PROC_HEAD.match(line)]
        self.procs = {}
        self.ranges = []
        for k, start in enumerate(heads):
            end = heads[k + 1] if k + 1 < len(heads) else len(self.lines)
            head = self.lines[start]
            self.ranges.append((start, end))
            if head.startswith('/proc/') or '/proc/' in head:
                name = re.sub(r'\(.*', '', head).rstrip('/').split('/')[-1]
                self.procs.setdefault(name, []).append('\n'.join(self.lines[start:end]))

    def calls(self, text):
        return {n for n in self.procs if re.search(r'(?<![\w/:.])' + re.escape(n) + r'\(', text)}

    def closure(self, text):
        seen, todo = set(), list(self.calls(text))
        while todo:
            name = todo.pop()
            if name not in seen:
                seen.add(name)
                todo.extend(self.calls('\n'.join(self.procs[name])))
        return seen

    def can_throw(self, text, seen=None):
        """A throw reachable from text that no catch on the way stops."""
        text = strip_handled(text)
        if THROW.search(text):
            return True
        seen = set() if seen is None else seen
        for name in self.calls(text) - seen:
            seen.add(name)
            if any(self.can_throw(body, seen) for body in self.procs[name]):
                return True
        return False

    def ends_run(self, text):
        return bool(ENDS_RUN.search(text)) or any(
            ENDS_RUN.search(body) for name in self.closure(text) for body in self.procs[name])

    def records_runtime_errors(self):
        """A world/Error override that fails the run on a lost throw: it calls
        probe_guard_fail, or stores into a variable the rest of the file reads."""
        for start, end in self.ranges:
            if WORLD_ERROR.match(self.lines[start]):
                body = '\n'.join(self.lines[start + 1:end])
                if 'probe_guard_fail(' in body:
                    return True
                # Reads only: a bare declaration does not reach the verdict.
                rest = '\n'.join(line for line in self.lines[:start] + self.lines[end:]
                                  if not re.match(r'\s*(/?[\w/]*/)?var/', line))
                for target in {m.group(1) for m in ASSIGN.finditer(body)}:
                    name = target.split('.')[-1]
                    if '.' not in target and re.search(r'\bvar/[\w/]*\b' + re.escape(name) + r'\b', body):
                        continue
                    if re.search(r'(?<![\w])' + re.escape(name) + r'\b', rest):
                        return True
        return False

    def hits(self):
        found = []
        recorded = self.records_runtime_errors()
        for i, line in enumerate(self.lines):
            if not SPAWN.search(line):
                continue
            body = '\n'.join(block_after(self.lines, i))
            body = body[SPAWN.search(body).end():]
            if self.inside_try(i):
                if self.can_throw(body):
                    found.append((i + 1, 'spawn inside try'))
            elif not recorded and self.can_throw(body) and not self.ends_run(body):
                found.append((i + 1, 'spawn'))
        for start, end in self.ranges:
            text = '\n'.join(self.lines[start:end])
            if NOWAIT.search(text):
                body = '\n'.join(self.lines[start + 1:end])
                if not recorded and self.can_throw(body) and not self.ends_run(body):
                    found.append((start + 1, 'no-wait proc'))
        return found

    def inside_try(self, i):
        """Line i sits in the body of a try in the same proc."""
        level = indent(self.lines[i])
        for j in range(i - 1, -1, -1):
            line = self.lines[j]
            if not line.strip():
                continue
            if PROC_HEAD.match(line) and indent(line) == 0:
                return False
            if indent(line) < level:
                if TRY.match(line):
                    return True
                level = indent(line)
        return False


def scan():
    hits = []
    for path in sorted(TESTS.rglob('*.dm')):
        rel = path.relative_to(ROOT).as_posix()
        if rel in NOT_PROBES or rel == ENGINE_PROBE or rel.startswith(NOT_PROBE_DIRS):
            continue
        for line, kind in ProbeFile(path).hits():
            hits.append(f'{rel}:{line}: {kind}')
    return hits


class LateFailureTests(unittest.TestCase):
    def test_no_probe_loses_a_failed_check(self):
        self.assertEqual(scan(), [])

    def test_scan_flags_the_lossy_shapes(self):
        sample = TESTS / 'probe_support' / '_scan_sample.dm'
        sample.write_text('\n'.join([
            '/proc/sample_assert(ok, label)',
            '\tif (!ok) throw EXCEPTION(label)',
            '/proc/sample_beat()',
            '\tset waitfor = FALSE',
            '\tsleep(1)',
            '\tsample_assert(FALSE, "beat")',
            '/proc/sample_run()',
            '\tspawn(0)',
            '\t\tsample_assert(FALSE, "spawned")',
            '\ttry',
            '\t\tspawn(0)',
            '\t\t\tsample_assert(FALSE, "in try")',
            '\tcatch (var/exception/E)',
            '\t\treturn',
            '\tspawn(0)',
            '\t\ttry',
            '\t\t\tsample_assert(FALSE, "kept")',
            '\t\tcatch (var/exception/E2)',
            '\t\t\treturn',
            '\tspawn(0)',
            '\t\tsample_assert(FALSE, "own result")',
            '\t\ttext2file("PASS", "result.txt")',
            '']), encoding='utf-8')
        try:
            hits = ProbeFile(sample).hits()
        finally:
            sample.unlink()
        self.assertEqual(sorted(hits), [(3, 'no-wait proc'), (8, 'spawn'), (11, 'spawn inside try')])

    def sample_hits(self, lines):
        sample = TESTS / 'probe_support' / '_scan_sample.dm'
        sample.write_text('\n'.join(lines + ['']), encoding='utf-8')
        try:
            return ProbeFile(sample).hits()
        finally:
            sample.unlink()

    def test_scan_handles_review_shapes(self):
        assert_proc = ['/proc/sample_assert(ok, label)', '\tif (!ok) throw EXCEPTION(label)']
        # Space indentation still puts the throw inside the spawned block.
        self.assertEqual(self.sample_hits(assert_proc + [
            '/proc/sample_run()', '    spawn(0)', '        sample_assert(FALSE, "spaces")']), [(4, 'spawn')])
        # Logging a line is not ending the run.
        self.assertEqual(self.sample_hits(assert_proc + [
            '/proc/sample_run()', '\tspawn(0)', '\t\tworld.log << "checking"', '\t\tsample_assert(FALSE, "logged")']),
            [(4, 'spawn')])
        # A handled try earlier in the block, or "catch" in a label, does not cover a later check.
        self.assertEqual(self.sample_hits(assert_proc + [
            '/proc/sample_run()', '\tspawn(0)', '\t\ttry', '\t\t\tsleep(1)', '\t\tcatch (var/exception/E)',
            '\t\t\treturn', '\t\tsample_assert(FALSE, "after the catch")',
            '\tspawn(0)', '\t\tsample_assert(FALSE, "catch label")']), [(4, 'spawn'), (10, 'spawn')])
        # A spawn inside a try whose body handles its own throw is safe.
        self.assertEqual(self.sample_hits(assert_proc + [
            '/proc/sample_run()', '\ttry', '\t\tspawn(0)', '\t\t\ttry', '\t\t\t\tsample_assert(FALSE, "kept")',
            '\t\t\tcatch (var/exception/E2)', '\t\t\t\treturn', '\tcatch (var/exception/E)', '\t\treturn']), [])
        # A world/Error that only sets a local does not record the failure; one the verdict reads does.
        lossy = assert_proc + ['/proc/sample_run()', '\tspawn(0)', '\t\tsample_assert(FALSE, "lost")']
        self.assertEqual(self.sample_hits(lossy + [
            '/world/Error(exception/E)', '\tvar/message = E.name', '\treturn ..()']), [(4, 'spawn')])
        self.assertEqual(self.sample_hits(lossy + [
            'var/global/sample_errors = 0', '/world/Error(exception/E)', '\tsample_errors++', '\treturn ..()',
            '/proc/sample_verdict()', '\treturn sample_errors ? "FAIL" : "PASS"']), [])

    def test_guard_and_engine_probe_agree(self):
        guard = (TESTS / 'probe_support/probe_guard.dm').read_text(encoding='utf-8')
        engine = (TESTS / 'probe_support/engine_probe.dm').read_text(encoding='utf-8')
        for name in ('probe_guard_check', 'probe_guard_fail', 'probe_guard_finish', 'probe_guard_verdict'):
            self.assertIn(f'/proc/{name}(', guard)
        for row in ('catch_holds_across_sleep', 'nowait_check_escapes_catch', 'spawn_check_escapes_catch',
                    'spawn_in_try_reenters_catch', 'guard_keeps_spawn_failure', 'guard_fails_unfinished_run'):
            self.assertIn(f'"{row}"', engine)
        # Constant initialisers only: the guard adds nothing to the global initialiser.
        for line in guard.splitlines():
            if line.startswith('var/global/'):
                self.assertRegex(line, r'= (0|null|FALSE)$')


if __name__ == '__main__':
    print('\n'.join(scan()))
    unittest.main()
