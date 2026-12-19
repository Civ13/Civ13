# Civ13 wiki - Claude Code entry point

Claude Code reads this file, not AGENTS.md, so it imports the shared policy.

@AGENTS.md
@CONTRIBUTING.md

Repository skills live in `.agents/skills/<name>/SKILL.md`. Each matching
`.claude/skills/<name>/SKILL.md` is a pointer so Claude Code can discover it;
edit the `.agents` copy. A new skill needs both files.
