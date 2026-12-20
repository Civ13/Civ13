"""Re-runs walk_client_check.py's analysis on the lossless clips of an earlier
run: python walk_reanalyse.py <run folder> [clip name prefix]."""
import json
from pathlib import Path
import sys

sys.argv, args = sys.argv[:1] + ['--byond-bin', '.'], sys.argv[1:]
sys.path.insert(0, str(Path(__file__).resolve().parent))
import walk_client_check as w  # noqa: E402

run = Path(args[0])
prefix = args[1] if len(args) > 1 else ''
rows = []
for mkv in sorted((run / 'clips').glob(prefix + '*.mkv')):
    rec = w.Recorder.__new__(w.Recorder)
    rec.path = mkv
    full, times = rec.load()
    cropped, box = w.crop_frames(full, mkv.stem)
    del full
    row = w.analyse(mkv.stem, list(cropped), times)[0]
    rows.append(row)
    print(json.dumps(row), flush=True)
(run / 'reanalysis.json').write_text(json.dumps({'clips': rows, 'series': w.SERIES}), encoding='utf-8')
