"""Keep the agent skill index consistent.

Every skill in .agents/skills needs a row in AGENTS.md and a short pointer in
.claude/skills (Claude Code only discovers skills there). A pointer that is a
full copy goes stale, so pointers must link to the .agents copy instead.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[2]
AGENTS = ROOT / '.agents' / 'skills'
CLAUDE = ROOT / '.claude' / 'skills'
POINTER_MARK = 'The canonical copy of this skill is shared with other agents.'


def front_matter(path):
    text = path.read_text(encoding='utf-8')
    match = re.match(r'---\n(.*?)\n---\n', text, re.S)
    fields = {}
    if match:
        for line in match.group(1).splitlines():
            key, _, value = line.partition(':')
            fields[key.strip()] = value.strip()
    return fields, text


class SkillIndexTest(unittest.TestCase):
    def skills(self):
        return sorted(p.parent.name for p in AGENTS.glob('*/SKILL.md'))

    def test_agents_md_lists_every_skill_and_nothing_missing(self):
        index = (ROOT / 'AGENTS.md').read_text(encoding='utf-8')
        listed = set(re.findall(r'\.agents/skills/([a-z0-9-]+)/SKILL\.md', index))
        self.assertEqual(sorted(listed - set(self.skills())), [], 'AGENTS.md links skills that do not exist')
        self.assertEqual(sorted(set(self.skills()) - listed), [], 'skills missing from the AGENTS.md table')

    def test_every_skill_has_a_claude_pointer(self):
        for name in self.skills():
            with self.subTest(skill=name):
                pointer = CLAUDE / name / 'SKILL.md'
                self.assertTrue(pointer.is_file(), f'{pointer} is missing')
                fields, text = front_matter(pointer)
                canonical, _ = front_matter(AGENTS / name / 'SKILL.md')
                self.assertIn(POINTER_MARK, text, f'{pointer} is a copy, not a pointer')
                self.assertIn(f'.agents/skills/{name}/SKILL.md', text)
                self.assertEqual(fields.get('name'), name)
                self.assertEqual(fields.get('description'), canonical.get('description'),
                                 f'{pointer} description differs from the .agents copy')

    def test_no_orphan_claude_pointers(self):
        orphans = [p.parent.name for p in CLAUDE.glob('*/SKILL.md') if not (AGENTS / p.parent.name / 'SKILL.md').is_file()]
        self.assertEqual(orphans, [])


if __name__ == '__main__':
    unittest.main()
