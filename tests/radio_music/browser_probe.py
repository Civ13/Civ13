"""Exercise the actual radio HTML and JavaScript in two isolated Chromium contexts."""
import collections
import http.server
import json
import re
import subprocess
import tempfile
import threading
import time
from contextlib import contextmanager
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
DURATION = 180


class MediaFixture(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        clip = self.server.clips.get(self.path)
        if clip is None:
            self.send_error(404)
            return
        first, last = 0, len(clip) - 1
        code = 200
        header = self.headers.get("Range")
        if header:
            match = re.fullmatch(r"bytes=(\d+)-(\d*)", header)
            if not match or int(match[1]) > last:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{len(clip)}")
                self.end_headers()
                return
            first = int(match[1])
            if match[2]:
                last = min(last, int(match[2]))
            code = 206
        self.send_response(code)
        self.send_header("Content-Type", "audio/mpeg")
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Content-Length", str(last - first + 1))
        self.send_header("Cache-Control", "no-store")
        if code == 206:
            self.send_header("Content-Range", f"bytes {first}-{last}/{len(clip)}")
        self.end_headers()
        request = {"track": self.path, "range": header, "status": code, "bytes_written": 0}
        self.server.transfers.append(request)
        try:
            for offset in range(first, last + 1, 8192):
                chunk = clip[offset:min(last + 1, offset + 8192)]
                self.wfile.write(chunk)
                request["bytes_written"] += len(chunk)
                time.sleep(0.015)
        except (ConnectionResetError, BrokenPipeError):
            pass


@contextmanager
def media_server(directory):
    clips = {}
    for track, hz in (("one", 440), ("two", 550)):
        output = directory / f"{track}.mp3"
        # Synthetic sine waves generated for this fixture and dedicated to CC0.
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi",
                        "-i", f"sine=frequency={hz}:duration={DURATION}", "-b:a", "64k", str(output)],
                       check=True, timeout=30)
        clips[f"/civ13-radio/{track}.mp3"] = output.read_bytes()
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), MediaFixture) as server:
        server.clips = clips
        server.transfers = []
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            yield server, "http://127.0.0.1:" + str(server.server_port)
        finally:
            server.shutdown()
            worker.join()


def player_html(origin, session):
    dm = (ROOT / "code/modules/1713/radio_music.dm").read_text()
    template = dm[dm.index("<!doctype html>"):dm.index("</body></html>") + len("</body></html>")]
    script = (ROOT / "code/js/radio_music.js").read_text()
    script, count = re.subn(r"window\.location\.href = ([^;]+);", r"window.radioTopics.push(\1);", script)
    assert count == 1
    return template.replace("[safe_origin]", origin).replace(r"\ref[src]", session).replace("[script]", script)


def server_time():
    return int(time.monotonic() * 10)


def send(page, session, revision, track):
    packet = {"session": session, "revision": revision, "now": server_time(), "track": track}
    page.evaluate("packet => window.receiveRadioMusic(JSON.stringify(packet))", packet)


def hear(page, track):
    page.wait_for_function(
        "id => { const audio = document.querySelector('audio');"
        "return audio.currentSrc.endsWith('/' + id + '.mp3') && !audio.paused &&"
        " !audio.seeking && audio.currentTime > 0.04; }", arg=track["id"], timeout=12000)
    played = page.locator("audio").evaluate("audio => audio.currentTime")
    expected = (server_time() - track["start"]) / 10
    error = round(abs(played - expected), 3)
    assert error < 0.8, (played, expected)
    return {"position_seconds": round(played, 3), "absolute_sync_error_seconds": error}


def unloaded(page):
    return page.locator("audio").evaluate("audio => audio.paused && !audio.hasAttribute('src')")


def main():
    with tempfile.TemporaryDirectory(prefix="civ13-radio-browser-") as folder:
        with media_server(Path(folder)) as (server, origin), sync_playwright() as playwright:
            browser = playwright.chromium.launch(executable_path="/usr/bin/chromium", args=[
                "--no-proxy-server", "--disable-background-networking",
                "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
            ])
            # Serve the two copies of the in-game page without a public listener.
            # The calls into receiveRadioMusic model the BYOND browser output.
            def client(session):
                context = browser.new_context()
                page = context.new_page()
                page.add_init_script("window.radioTopics = [];")
                page.route(origin + "/receiver", lambda route: route.fulfill(
                    status=200, content_type="text/html", body=player_html(origin, session)))
                page.goto(origin + "/receiver")
                assert page.evaluate("window.radioTopics.length") == 1
                return page

            first = client("first")
            second = client("second")
            track = {"id": "one", "title": "Fixture One", "start": server_time() + 20,
                     "duration": DURATION * 10, "sequence": 11}
            send(first, "first", 1, track)
            send(second, "second", 1, track)
            assert unloaded(first) and unloaded(second) and not server.transfers
            first.get_by_role("button", name="Enable playback").click()
            initial = hear(first, track)
            first.wait_for_function("() => document.querySelector('audio').currentTime > 3")
            send(second, "second", 2, track)
            assert unloaded(second)
            second.get_by_role("button", name="Enable playback").click()
            late = hear(second, track)

            invalid = dict(track, id="https://example.org/file")
            send(second, "second", 3, invalid)
            assert second.locator("audio").evaluate("audio => audio.src.endsWith('/one.mp3')")
            send(second, "old-window", 99, None)
            assert not unloaded(second)
            follow = {"id": "two", "title": "Fixture Two", "start": server_time() - 750,
                      "duration": DURATION * 10, "sequence": 12}
            send(second, "second", 4, None)
            assert unloaded(second)
            send(second, "second", 5, follow)
            retune = hear(second, follow)
            send(second, "second", 4, None)
            assert not unloaded(second)
            assert first.locator("audio").evaluate("audio => audio.src.endsWith('/one.mp3')")

            second.locator("#radio-volume").evaluate("""input => {
                input.value = 0; input.dispatchEvent(new Event('change'));
            }""")
            assert unloaded(second)
            send(first, "first", 2, None)
            assert unloaded(first)
            second.get_by_role("button", name="Stop listening").click()
            assert second.evaluate("window.radioTopics[1].endsWith('&close=1')")
            send(second, "second", 6, track)
            assert unloaded(second)
            browser.close()

            counts = collections.Counter()
            for transfer in server.transfers:
                counts[transfer["status"]] += 1
            assert counts[206] > 0
            print(json.dumps({"initial": initial, "late_join": late, "retune": retune,
                              "clip_bytes": len(next(iter(server.clips.values()))),
                              "http_response_counts": dict(counts),
                              "media_body_bytes_written": sum(row["bytes_written"] for row in server.transfers),
                              "nonzero_range_starts": [row["range"] for row in server.transfers
                                                       if row["range"] and not row["range"].startswith("bytes=0-")],
                              "browser_clients_using_mock_game_transport": 2}, indent=2))


if __name__ == "__main__":
    main()
