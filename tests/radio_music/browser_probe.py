"""Exercise the actual radio HTML and JavaScript in two isolated Chromium contexts."""
import collections
import http.server
import json
import re
import ssl
import subprocess
import tempfile
import threading
import time
from contextlib import contextmanager
from pathlib import Path

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
DURATION = 180
ORIGIN = "https://radio.example.com"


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
    for track, hz in (("one", 440), ("two", 550), ("three", 660)):
        output = directory / f"{track}.mp3"
        # Synthetic sine waves generated for this fixture and dedicated to CC0.
        subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-f", "lavfi",
                        "-i", f"sine=frequency={hz}:duration={DURATION}", "-b:a", "64k", str(output)],
                       check=True, timeout=30)
        clips[f"/civ13-radio/{track}.mp3"] = output.read_bytes()
    cert, key = directory / "localhost.pem", directory / "localhost.key"
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                    "-subj", "/CN=radio.example.com", "-days", "1", "-keyout", str(key),
                    "-out", str(cert)], check=True, capture_output=True, timeout=30)
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    tls.minimum_version = ssl.TLSVersion.TLSv1_2
    tls.load_cert_chain(cert, key)
    with http.server.ThreadingHTTPServer(("127.0.0.1", 0), MediaFixture) as server:
        server.socket = tls.wrap_socket(server.socket, server_side=True)
        server.clips = clips
        server.transfers = []
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            yield server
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


def send(page, session, revision, track, gain=100):
    packet = {"session": session, "revision": revision, "now": server_time(), "track": track, "gain": gain}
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
        with media_server(Path(folder)) as server, sync_playwright() as playwright:
            browser = playwright.chromium.launch(executable_path="/usr/bin/chromium", args=[
                "--no-proxy-server", "--disable-background-networking",
                f"--host-resolver-rules=MAP radio.example.com 127.0.0.1:{server.server_port}, MAP * ~NOTFOUND",
            ])
            # Serve the two copies of the in-game page without a public listener.
            # The calls into receiveRadioMusic model the BYOND browser output.
            def client(session, context=None, media_origin=ORIGIN, ready=True):
                context = context or browser.new_context(ignore_https_errors=True)
                page = context.new_page()
                page.add_init_script("window.radioTopics = [];")
                page.route(ORIGIN + "/receiver", lambda route: route.fulfill(
                    status=200, content_type="text/html", body=player_html(media_origin, session)))
                page.goto(ORIGIN + "/receiver")
                assert page.evaluate("window.radioTopics.length") == int(ready)
                return page

            first = client("first")
            second = client("second")
            track = {"id": "one", "title": "<b>Fixture One</b>", "start": server_time() + 20,
                     "duration": DURATION * 10, "sequence": 11}
            invalid_origin = client("invalid", context=first.context, media_origin="http://radio.example.com", ready=False)
            assert invalid_origin.get_by_role("button", name="Enable playback").is_disabled()
            invalid_origin.close()
            send(first, "first", 1, track)
            send(second, "second", 1, track)
            assert "<b>Fixture One</b>" in first.get_by_role("status").inner_text()
            assert first.get_by_role("status").locator("b").count() == 0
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
            second_context = second.context
            second.close()
            second = client("second-retuned", context=second_context)
            send(second, "second-retuned", 1, follow)
            assert unloaded(second) and not any(row["track"].endswith("/two.mp3") for row in server.transfers)
            second.get_by_role("button", name="Enable playback").click()
            retune = hear(second, follow)
            send(second, "second", 99, None)
            assert not unloaded(second)
            assert first.locator("audio").evaluate("audio => audio.src.endsWith('/one.mp3')")
            send(second, "second-retuned", 2, None)
            assert unloaded(second)
            second.close()

            # A local descriptor uses the same media window, with a new opt-in
            # at the jukebox and distance gain arriving on the existing packet.
            second = client("second-jukebox", context=second_context)
            local = dict(follow, id="three", sequence=13)
            send(second, "second-jukebox", 1, local, gain=88)
            assert unloaded(second) and not any(row["track"].endswith("/three.mp3") for row in server.transfers)
            second.get_by_role("button", name="Enable playback").click()
            jukebox = hear(second, local)
            near_volume = second.locator("audio").evaluate("audio => audio.volume")
            send(second, "second-jukebox", 2, local, gain=16)
            far_volume = second.locator("audio").evaluate("audio => audio.volume")
            assert abs(near_volume - .35 * .88) < .001
            assert abs(far_volume - .35 * .16) < .001 and not unloaded(second)

            second.locator("#radio-volume").evaluate("""input => {
                input.value = 0; input.dispatchEvent(new Event('change'));
            }""")
            assert unloaded(second)
            send(second, "second-jukebox", 3, local, gain=100)
            assert unloaded(second)
            second.locator("#radio-volume").evaluate("""input => {
                input.value = 35; input.dispatchEvent(new Event('change'));
            }""")
            hear(second, local)
            # Server revokes the local lease outside hearing range. A later,
            # unapproved/far panel never receives a playable source.
            send(second, "second-jukebox", 4, None)
            assert unloaded(second)
            far = client("out-of-range", context=second.context)
            far.get_by_role("button", name="Enable playback").click()
            assert unloaded(far)
            far.close()
            send(first, "first", 2, None)
            assert unloaded(first)
            second.get_by_role("button", name="Stop listening").click()
            assert second.evaluate("window.radioTopics[1].endsWith('&close=1')")
            send(second, "second-jukebox", 5, track)
            assert unloaded(second)
            browser.close()

            counts = collections.Counter()
            for transfer in server.transfers:
                counts[transfer["status"]] += 1
            assert counts[206] > 0
            print(json.dumps({"tls_minimum": server.socket.context.minimum_version.name,
                              "initial": initial, "late_join": late, "retune": retune,
                              "jukebox_late_join": jukebox,
                              "jukebox_volume_near": round(near_volume, 3),
                              "jukebox_volume_at_seven_tiles": round(far_volume, 3),
                              "clip_bytes": len(next(iter(server.clips.values()))),
                              "http_response_counts": dict(counts),
                              "media_body_bytes_written": sum(row["bytes_written"] for row in server.transfers),
                              "nonzero_range_starts": [row["range"] for row in server.transfers
                                                       if row["range"] and not row["range"].startswith("bytes=0-")],
                              "browser_clients_using_mock_game_transport": 2}, indent=2))


if __name__ == "__main__":
    main()
