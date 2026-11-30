"""Exercise the helper over real loopback HTTP with deterministic fake voices."""
from contextlib import contextmanager
import http.client
import importlib.util
import json
from pathlib import Path
import threading
import unittest

source = Path(__file__).resolve().parents[2] / "scripts/local-voice/worker.py"
spec = importlib.util.spec_from_file_location("civ13_local_voice", source)
worker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(worker)
TOKEN = "A" * 43
PCM = bytes([1, 0, 255, 255])


@contextmanager
def server(voices):
    with worker.LocalServer(0, TOKEN.encode(), worker.SpeechWorker(voices)) as httpd:
        thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        thread.start()
        try:
            yield httpd.server_port
        finally:
            httpd.shutdown()
            thread.join(3)


def request(port, text="Wait! Stop.", method="POST", **changes):
    headers = {"Content-Type": "application/json", "Origin": "null",
               "X-Civ13-Voice-Token": TOKEN}
    headers.update(changes)
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=3)
    connection.request(method, "/speech", json.dumps({"text": text}), headers)
    return connection, connection.getresponse()


def speak(text, emit):
    emit(24000, PCM)


class VoiceWorkerTest(unittest.TestCase):
    def test_first_sentence_is_flushed_before_the_second_is_generated(self):
        released = threading.Event()
        loads = []

        def load():
            loads.append(True)

            def generate(text, emit):
                self.assertTrue(emit(24000, PCM))
                self.assertTrue(released.wait(4))
                self.assertTrue(emit(24000, PCM))
            return generate

        with server([("Kokoro", load)]) as port:
            connection, response = request(port)
            try:
                self.assertEqual(response.status, 200)
                self.assertEqual(response.getheader("Access-Control-Allow-Origin"), "null")
                self.assertEqual(json.loads(response.readline()), {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="})
                self.assertFalse(released.is_set())
                second, busy = request(port)
                self.assertEqual(busy.status, 503)
                busy.read()
                second.close()
            finally:
                released.set()
            self.assertEqual(json.loads(response.readline())["engine"], "Kokoro")
            self.assertEqual(json.loads(response.readline()), {"done": True})
            connection.close()
            connection, response = request(port)
            self.assertEqual(len(response.read().splitlines()), 3)
            connection.close()
        self.assertEqual(loads, [True])

    def test_untrusted_requests_never_start_inference(self):
        calls = []

        def tracked(text, emit):
            calls.append(text)
            speak(text, emit)

        with server([("Kokoro", lambda: tracked)]) as port:
            for text, headers, expected in (
                ("Secret", {"Origin": "https://example.org"}, 403),
                ("Secret", {"Host": "example.org"}, 403),
                ("Secret", {"X-Civ13-Voice-Token": "wrong"}, 403),
                ("Secret", {"Content-Type": "text/plain"}, 415),
                ("A" * 301, {}, 400),
                ("A" * 4097, {}, 400),
            ):
                connection, response = request(port, text, **headers)
                self.assertEqual(response.status, expected)
                response.read()
                connection.close()
            conn, response = request(port, method="OPTIONS", **{"Access-Control-Request-Private-Network": "true"})
            self.assertEqual(response.status, 204)
            self.assertEqual(response.getheader("Access-Control-Allow-Origin"), "null")
            self.assertEqual(response.getheader("Access-Control-Allow-Private-Network"), "true")
            conn.close()
        self.assertEqual(calls, [])

    def test_kitten_fallback_does_not_repeat_a_partly_emitted_line(self):
        def fail(*args):
            raise ValueError("test model failure")

        def fails_late(text, emit):
            emit(24000, PCM)
            fail()

        for preferred, engine, done in ((fail, "KittenTTS", True), (fails_late, "Kokoro", False)):
            with server([("Kokoro", lambda: preferred), ("KittenTTS", lambda: speak)]) as port:
                conn, response = request(port)
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
            self.assertEqual([record.get("engine") for record in records[:-1]], [engine])
            self.assertEqual(records[-1], {"done": done})


if __name__ == "__main__":
    unittest.main()
