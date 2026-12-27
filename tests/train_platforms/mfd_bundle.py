"""Shared helper for MFD offline tests to assemble the split interface/mfd/* bundles."""
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
MFD_DIR = ROOT / 'interface' / 'mfd'
MFD_JS_FILES = (
    'mfd-core.js',
    'mfd-trains.js',
    'mfd-naval.js',
    'mfd-aircraft.js',
    'mfd-vehicles.js',
    'mfd-personal.js',
    'mfd-building.js',
    'mfd-context.js',
    'mfd-space.js',
)


def mfd_shell_html():
    text = (ROOT / 'code/modules/mfd/mfd_page.dm').read_text(encoding='utf-8')
    start = text.index('{"<!DOCTYPE html>') + 2
    end = text.rindex('"}')
    return text[start:end]


def mfd_assembled_html():
    css = (MFD_DIR / 'mfd-core.css').read_text(encoding='utf-8')
    js_parts = []
    html_parts = []
    for name in MFD_JS_FILES:
        src = (MFD_DIR / name).read_text(encoding='utf-8')
        def _strip_mount(m):
            raw = m.group(0)[len('mfdMountHtml('):-2]
            html_parts.append(json.loads(raw))
            return ''
        js_parts.append(re.sub(r'mfdMountHtml\("(?:\\.|[^"\\])*"\);', _strip_mount, src))
    html_parts.append("<div class='pg' id='p_GEN'><div id='gen'></div></div>")
    html_parts.append("<div class='pg' id='p_NONE'><div id='none'>NO PAGE TO SHOW</div></div>")
    return (
        "<!DOCTYPE html><html><head><style>\n"
        + css
        + "\n</style></head><body>\n"
        + '\n'.join(html_parts)
        + "\n<script>\n"
        + '\n\n'.join(js_parts)
        + "\n</script></body></html>"
    )
