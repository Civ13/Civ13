"""List the source files an environment (.dme) compiles, in order."""
from pathlib import Path
import re

INCLUDE = re.compile(r'^\s*#include\s+"([^"]+\.dme?)"', re.I | re.M)


def included_files(dme):
    """Every .dm file the .dme includes, in compile order.

    A nested .dme, such as a framework submodule's, is followed where it stands;
    its includes are relative to its own folder.
    """
    for name in INCLUDE.findall(Path(dme).read_text(encoding='utf-8-sig', errors='replace')):
        path = Path(dme).parent / name.replace('\\', '/')
        if not path.is_file():
            raise FileNotFoundError(f'{path} is included by {dme} but missing; '
                                    'if a submodule holds it, run "git submodule update --init"')
        if path.suffix.lower() == '.dme':
            yield from included_files(path)
        else:
            yield path
