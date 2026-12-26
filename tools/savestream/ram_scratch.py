"""Thin wrapper delegating rigmesh-ram scratch discovery to core/tools/savestream/ram_scratch.py."""
from __future__ import annotations

import importlib.util
from pathlib import Path
import sys

_CORE_MODULE = Path(__file__).resolve().parents[2] / 'core' / 'tools' / 'savestream' / 'ram_scratch.py'
_SPEC = importlib.util.spec_from_file_location(__name__, _CORE_MODULE)
if _SPEC is None or _SPEC.loader is None:
    raise ImportError(f'Cannot load {_CORE_MODULE}')
_SPEC.loader.exec_module(sys.modules[__name__])

if __name__ == '__main__':
    sys.exit(main())  # noqa: F821
