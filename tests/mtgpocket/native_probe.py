"""Plays Magic: The Gathering at a card table in a real world against a running mtgpocket server
(developer evidence, not CI: the server is the DiscordPHP-MTGPocket repository's and needs PHP 8.6).

    php bin/mtgpocket-server.php --db /tmp/arena.sqlite --data /tmp/arena --token-file /tmp/token.txt    # in that repository
    python3 tests/mtgpocket/native_probe.py --token-file /tmp/token.txt --rust-g librust_g.so

Two people without a client, as from the Discord page, open the table's window, start and join a game,
move, are refused, see each other's moves and play a practice game to its end. Then one of them takes a
starter deck, opens a pack and plays a solo battle. Start the server with an empty --db and --data. Linux needs the i686
librust_g.so of the version in tools/rust_g/version.json. Never point it at a live server.
"""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--url", default="http://127.0.0.1:45304")
    parser.add_argument("--token-file", type=Path, required=True)
    parser.add_argument("--rust-g", type=Path, required=True)
    args = parser.parse_args()
    pin = json.loads((ROOT / "tools/byond/version.json").read_text())["version"]
    byond = Path.home() / f"byond-{pin}" / "byond"
    with tempfile.TemporaryDirectory(prefix="civ13-mtgpocket-") as folder:
        run = Path(folder, "run")
        run.mkdir()
        subprocess.run([sys.executable, "tests/ecology_spawning/run_linux.py", ".", "tests/mtgpocket/probe.dm", "--build-only", str(run)],
                       cwd=ROOT, check=True)
        shutil.copy2(args.rust_g, run / "librust_g.so")
        env = dict(os.environ, BYOND_SYSTEM=str(byond), LD_LIBRARY_PATH=f"{byond / 'bin'}:{run}",
                   MTGPOCKET_SIDECAR_URL=args.url, MTGPOCKET_SIDECAR_TOKEN_FILE=str(args.token_file.resolve()))
        subprocess.run([str(byond / "bin" / "DreamDaemon"), "probe.dmb", "0", "-invisible", "-close", "-trusted", "-log", "runtime.log"],
                       cwd=run, env=env, timeout=180, check=True)
        print((run / "runtime.log").read_text())
        result = json.loads((run / "result.json").read_text())
    print(json.dumps(result, indent=1))
    return 1 if result["failures"] else 0


if __name__ == "__main__":
    raise SystemExit(main())
