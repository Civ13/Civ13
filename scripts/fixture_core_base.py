"""Stage the shared core's base (the `core` submodule) inside a test fixture."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / 'core/core_base.dme'
HOOKS = ROOT / 'code/datums/core_hooks_civ13.dm'
INCLUDE = '#include "core\\core_base.dme"'


def core_includes(prefix='core/'):
    """core_base.dme's own include lines, with paths that start at prefix."""
    files = re.findall(r'^#include "([^"]+)"', BASE.read_text(encoding='utf-8'), re.M)
    if not files:
        raise RuntimeError('core_base.dme includes nothing; is the core submodule checked out?')
    return [f'#include "{prefix}{name}"'.replace('\\', '/') for name in files]


def expand_core_base(dme):
    """civ13.dme's text with the core's files listed one by one, so a control can swap one of them."""
    if dme.count(INCLUDE) != 1:
        raise RuntimeError('civ13.dme no longer includes core_base.dme once')
    return dme.replace(INCLUDE, '\n'.join(core_includes('core/')).replace('/', '\\'))


def civ13_hooks(*names):
    """Civ13's production answers to the named core hooks, set before the world starts."""
    source = HOOKS.read_text(encoding='utf-8')
    parts = [source[source.index('/datum/core_hooks/civ13\n'):source.index('/datum/core_hooks/civ13/world_id()')]]
    for name in names:
        match = re.search(r'^/datum/core_hooks/civ13/' + re.escape(name) + r'\([^\n]*\n(?:\t[^\n]*\n|\n)*', source, re.M)
        if not match:
            raise RuntimeError('Missing core hook: ' + name)
        parts.append(match[0])
    return '\n'.join(parts)
