"""Stage an operator-approved local MP3 for one player's jukebox."""

import argparse
import json
import math
import re
import shutil
import subprocess
import tempfile
from pathlib import Path


MAX_BYTES = 16 * 1024 * 1024


def track_seconds(path):
    result = subprocess.run(
        ["ffprobe", "-v", "error", "-protocol_whitelist", "file",
         "-show_entries", "format=format_name,duration:stream=codec_type,codec_name",
         "-of", "json", "-i", str(path)],
        check=True, capture_output=True, text=True, timeout=15,
    )
    report = json.loads(result.stdout)
    audio = report.get("streams")
    media = report.get("format", {})
    if audio != [{"codec_name": "mp3", "codec_type": "audio"}] or media.get("format_name") != "mp3":
        raise ValueError("The submission must be a single MP3 audio stream without cover art.")
    duration = float(media["duration"])
    if not math.isfinite(duration) or not 3 <= duration <= 900:
        raise ValueError("The MP3 must be 3 to 900 seconds long.")
    return math.ceil(duration)


def stage_track(source, staging_dir, track_id, owner, title, rights, approval):
    if not re.fullmatch(r"[a-z0-9][a-z0-9_-]{0,31}", track_id):
        raise ValueError("Use a lowercase track ID of 1 to 32 letters, digits, underscores or hyphens.")
    if not re.fullmatch(r"[a-z0-9]{1,32}", owner):
        raise ValueError("Use the owner's canonical BYOND ckey.")
    for label, value, limit in (("Title", title, 80), ("Rights", rights, 180), ("Approval", approval, 120)):
        if not value.strip() or len(value) > limit:
            raise ValueError(f"{label} must contain 1 to {limit} characters.")
    if not source.is_file():
        raise ValueError("Provide a locally received regular file.")
    with source.open("rb") as handle:
        data = handle.read(MAX_BYTES + 1)
    if len(data) > MAX_BYTES:
        raise ValueError("The MP3 exceeds the 16 MiB submission limit.")
    with tempfile.TemporaryDirectory(prefix="civ13-stage-mp3-") as folder:
        media = Path(folder) / "submission.mp3"
        media.write_bytes(data)
        seconds = track_seconds(media)

    destination = staging_dir / track_id
    destination.mkdir(mode=0o700)
    try:
        (destination / f"{track_id}.mp3").write_bytes(data)
        entry = {"title": title, "seconds": seconds, "rights": rights,
                 "jukebox_owner": owner, "approval": approval}
        (destination / "catalogue-entry.json").write_text(
            json.dumps({track_id: entry}, indent=2) + "\n", encoding="utf-8",
        )
    except OSError:
        shutil.rmtree(destination)
        raise
    return destination


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("--staging-dir", type=Path, required=True)
    parser.add_argument("--id", required=True)
    parser.add_argument("--owner", required=True, help="Submitter's canonical BYOND ckey")
    parser.add_argument("--title", required=True)
    parser.add_argument("--rights", required=True, help="Rights and permission for this recording")
    parser.add_argument("--approval", required=True, help="Operator review record or ticket ID")
    args = parser.parse_args()
    try:
        destination = stage_track(args.source, args.staging_dir, args.id, args.owner,
                                  args.title, args.rights, args.approval)
    except (ValueError, OSError, KeyError, subprocess.SubprocessError) as exc:
        parser.exit(1, f"Staging failed: {exc}\n")
    print(f"Staged locally in {destination}. Review the pair before adding it to the host catalogue.")


if __name__ == "__main__":
    main()
