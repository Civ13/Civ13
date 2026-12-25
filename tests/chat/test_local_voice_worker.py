"""Exercise the helper over real loopback HTTP with deterministic fake voices."""
from contextlib import contextmanager, redirect_stderr, redirect_stdout
import http.client
import importlib.util
import io
import json
from pathlib import Path
import socket
import struct
import tempfile
import threading
import time
import unittest
from unittest import mock

source = Path(__file__).resolve().parents[2] / "scripts/local-voice/worker.py"
spec = importlib.util.spec_from_file_location("civ13_local_voice", source)
worker = importlib.util.module_from_spec(spec)
spec.loader.exec_module(worker)
TOKEN = "A" * 43
MESH_TOKEN = "a" * 64
PCM = bytes([1, 0, 255, 255])
PCM_ALT = bytes([2, 0, 254, 255])


def encode_rm01(header, payload=b""):
    head = json.dumps(header, separators=(",", ":")).encode("utf-8")
    return b"RM01" + struct.pack(">II", len(head), len(payload)) + head + payload


def recv_exact(sock, count):
    chunks = []
    remaining = count
    while remaining > 0:
        piece = sock.recv(remaining)
        if not piece:
            return None
        chunks.append(piece)
        remaining -= len(piece)
    return b"".join(chunks)


def read_rm01(sock):
    prefix = recv_exact(sock, 12)
    if prefix is None or prefix[:4] != b"RM01":
        return None, None
    head_len, payload_len = struct.unpack(">II", prefix[4:12])
    head = recv_exact(sock, head_len)
    payload = recv_exact(sock, payload_len) if payload_len else b""
    return json.loads(head.decode("utf-8")), payload


def write_ipc_files(state_dir, port, host="127.0.0.1", token=MESH_TOKEN, schema="rigmesh.ipc.v1", token_file="ipc-token"):
    path = Path(state_dir)
    (path / "ipc.json").write_text(json.dumps({
        "schema": schema,
        "host": host,
        "port": port,
        "token_file": token_file,
    }), encoding="utf-8")
    (path / "ipc-token").write_text(token, encoding="utf-8")
    return path


@contextmanager
def mock_rm01_server(handler):
    received = []
    stop = threading.Event()
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    listener.bind(("127.0.0.1", 0))
    listener.listen(8)
    listener.settimeout(0.1)
    port = listener.getsockname()[1]

    def serve():
        while not stop.is_set():
            try:
                conn, _ = listener.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with conn:
                conn.settimeout(3.0)
                try:
                    header, payload = read_rm01(conn)
                    if header is None:
                        continue
                    received.append((header, payload))
                    response = handler(header, payload)
                    if response is None:
                        continue
                    if isinstance(response, bytes):
                        conn.sendall(response)
                    elif isinstance(response, list):
                        for frame in response:
                            conn.sendall(frame)
                except OSError:
                    pass

    thread = threading.Thread(target=serve, daemon=True)
    thread.start()
    try:
        yield port, received
    finally:
        stop.set()
        listener.close()
        thread.join(3)


@contextmanager
def server(voices, mesh_state=None, mesh_timeout=worker.MESH_DEFAULT_TIMEOUT_S):
    speech = worker.SpeechWorker(voices, mesh_state=mesh_state, mesh_timeout=mesh_timeout)
    with worker.LocalServer(0, TOKEN.encode(), speech) as httpd:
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
    connection = http.client.HTTPConnection("127.0.0.1", port, timeout=4)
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
            self.assertEqual(response.getheader("Access-Control-Max-Age"), "600")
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

    def test_long_sentences_are_cut_into_clauses_without_losing_text(self):
        split = worker.split_clauses
        self.assertEqual(split("Hello there."), ["Hello there."])
        self.assertEqual(split("Wait! Stop. Who goes there?"), ["Wait! Stop. Who goes there?"])
        self.assertEqual(split("It cost 1,000 coins at 3:15, more or less."), ["It cost 1,000 coins at 3:15, more or less."])
        line = ("We should move the camp closer to the river, build a palisade around it, "
                "and post two guards at the gate before the raiders come back tonight.")
        self.assertEqual(split(line), [
            "We should move the camp closer to the river,", "build a palisade around it,",
            "and post two guards at the gate before the raiders come back tonight."])
        for text in (line, "word " * 59 + "end", "A" * 300, "a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p",
                     "Go. " * 70):
            chunks = split(text)
            self.assertEqual(" ".join(chunks).split(), text.split())
            self.assertTrue(all(chunks))
            if " " in text:
                self.assertLessEqual(max(map(len, chunks)), worker.CLAUSE_MAX + worker.CLAUSE_MIN)
                self.assertTrue(all(len(chunk) >= worker.CLAUSE_MIN for chunk in chunks) or len(chunks) == 1)

    def test_mesh_delegation_happy_path_single_and_multi_chunk(self):
        local_loads = []

        def fail_if_loaded():
            local_loads.append(True)
            return speak

        def single_handler(header, payload):
            return encode_rm01(
                {"ok": True, "sample_rate": 24000, "format": "pcm_s16le", "engine": "Kokoro", "done": True},
                PCM,
            )

        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(single_handler) as (mesh_port, received):
            write_ipc_files(tmp, mesh_port)
            with server([("Kokoro", fail_if_loaded)], mesh_state=tmp) as port:
                conn, response = request(port, "Move out.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
        self.assertEqual(records, [
            {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
            {"done": True},
        ])
        self.assertEqual(local_loads, [])
        self.assertEqual(len(received), 1)
        req = received[0][0]
        self.assertEqual(req["op"], "audio.tts_synthesize")
        self.assertEqual(req["token"], MESH_TOKEN)
        self.assertEqual(req["text"], "Move out.")
        self.assertEqual(req["format"], "pcm_s16le")
        self.assertEqual(req["timeout_ms"], 1500)

        def multi_handler(header, payload):
            return [
                encode_rm01({"ok": True, "rate": 16000, "done": False}, PCM),
                encode_rm01({"ok": True, "rate": 16000, "done": True}, PCM_ALT),
            ]

        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(multi_handler) as (mesh_port, _):
            write_ipc_files(tmp, mesh_port)
            with server([("KittenTTS", fail_if_loaded)], mesh_state=tmp) as port:
                conn, response = request(port, "Hold fire.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
        self.assertEqual(records, [
            {"engine": "KittenTTS", "rate": 16000, "pcm": "AQD//w=="},
            {"engine": "KittenTTS", "rate": 16000, "pcm": "AgD+/w=="},
            {"done": True},
        ])
        self.assertEqual(local_loads, [])

    def test_mesh_timeout_clamped_to_1_5s_and_falls_back_to_local_voice(self):
        self.assertEqual(worker.clamp_mesh_timeout(5.0), 1.5)
        self.assertEqual(worker.clamp_mesh_timeout(0.4), 0.4)
        for bad in (0, -1, True, float("nan"), float("inf")):
            with self.assertRaises(ValueError):
                worker.clamp_mesh_timeout(bad)

        def slow_handler(header, payload):
            time.sleep(2.3)
            return encode_rm01({"ok": True, "sample_rate": 24000, "engine": "Kokoro"}, PCM_ALT)

        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(slow_handler) as (mesh_port, _):
            write_ipc_files(tmp, mesh_port)
            with server([("Kokoro", lambda: speak)], mesh_state=tmp, mesh_timeout=5.0) as port:
                started = time.monotonic()
                conn, response = request(port, "Timeout test.")
                records = list(map(json.loads, response.read().splitlines()))
                elapsed = time.monotonic() - started
                conn.close()
        self.assertEqual(records, [
            {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
            {"done": True},
        ])
        self.assertGreaterEqual(elapsed, 1.4)
        self.assertLess(elapsed, 2.15)

    def test_mesh_offline_error_and_non_loopback_fallback_to_local(self):
        with tempfile.TemporaryDirectory() as missing_dir:
            with server([("Kokoro", lambda: speak)], mesh_state=missing_dir) as port:
                conn, response = request(port, "Offline test.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
            self.assertEqual(records[-1], {"done": True})
            self.assertEqual(records[0]["engine"], "Kokoro")

        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(
            lambda h, p: encode_rm01({"ok": False, "error": "mesh down"})
        ) as (mesh_port, received):
            # Non-loopback ipc.json must be refused before connecting.
            write_ipc_files(tmp, mesh_port, host="0.0.0.0")
            with server([("Kokoro", lambda: speak)], mesh_state=tmp) as port:
                conn, response = request(port, "Refused host.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
            self.assertEqual(records[-1], {"done": True})
            self.assertEqual(received, [])

            # Error reply falls back cleanly to local voice.
            write_ipc_files(tmp, mesh_port, host="127.0.0.1")
            with server([("Kokoro", lambda: speak)], mesh_state=tmp) as port:
                conn, response = request(port, "Error fallback.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
            self.assertEqual(records, [
                {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
                {"done": True},
            ])
            self.assertEqual(len(received), 1)

    def test_mesh_malformed_payload_refusal_and_partial_stream_no_repeat(self):
        bad_replies = [
            encode_rm01({"ok": True, "sample_rate": 24000, "engine": "Kokoro"}, b""),
            encode_rm01({"ok": True, "sample_rate": 24000, "engine": "Kokoro"}, b"\x01\x02\x03"),
            encode_rm01({"ok": True, "sample_rate": 4000, "engine": "Kokoro"}, PCM),
            encode_rm01({"ok": True, "sample_rate": True, "engine": "Kokoro"}, PCM),
            encode_rm01({"ok": True, "sample_rate": 24000, "format": "mp3"}, PCM),
            encode_rm01({"ok": True, "sample_rate": 24000, "engine": "Other"}, PCM),
            encode_rm01({"ok": True, "sample_rate": 24000, "rate": 16000}, PCM),
            b"NOPE\x00\x00\x00\x02\x00\x00\x00\x00{}",
            b"RM01" + struct.pack(">II", 2, 0) + b"{x",
        ]
        for bad in bad_replies:
            with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(lambda h, p, frame=bad: frame) as (mesh_port, _):
                write_ipc_files(tmp, mesh_port)
                with server([("Kokoro", lambda: speak)], mesh_state=tmp) as port:
                    conn, response = request(port, "Fallback check.")
                    records = list(map(json.loads, response.read().splitlines()))
                    conn.close()
                self.assertEqual(records, [
                    {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
                    {"done": True},
                ])

        # Mid-stream failure after chunk 1 must not fall back and repeat the line.
        local_loads = []

        def track_local():
            local_loads.append(True)
            return speak

        partial_frames = [
            encode_rm01({"ok": True, "sample_rate": 24000, "engine": "Kokoro", "done": False}, PCM),
            encode_rm01({"ok": True, "sample_rate": 24000, "engine": "KittenTTS", "done": True}, PCM_ALT),
        ]
        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(lambda h, p: partial_frames) as (mesh_port, _):
            write_ipc_files(tmp, mesh_port)
            with server([("Kokoro", track_local)], mesh_state=tmp) as port:
                conn, response = request(port, "Partial stream.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
        self.assertEqual(records, [
            {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
            {"done": False},
        ])
        self.assertEqual(local_loads, [])

    def test_mesh_invalid_text_refused_and_never_logs_speech_text(self):
        secret = "PRIVACY_SENTINEL_92817"
        out_buf = io.StringIO()
        err_buf = io.StringIO()

        def echo_error(header, payload):
            return encode_rm01({"ok": False, "error": f"failed on {header.get('text')}"})

        with tempfile.TemporaryDirectory() as tmp, mock_rm01_server(echo_error) as (mesh_port, received):
            write_ipc_files(tmp, mesh_port)
            for bad_text in ("", "   ", "x" * 301, "hi\x00there"):
                with self.assertRaises(ValueError):
                    worker.mesh_tts_synthesize(tmp, bad_text, lambda *_: True)
            self.assertEqual(received, [])

            with redirect_stdout(out_buf), redirect_stderr(err_buf):
                with server([("Kokoro", lambda: speak)], mesh_state=tmp) as port:
                    conn, response = request(port, secret)
                    records = list(map(json.loads, response.read().splitlines()))
                    conn.close()
        self.assertEqual(records[-1], {"done": True})
        self.assertNotIn(secret, out_buf.getvalue())
        self.assertNotIn(secret, err_buf.getvalue())

    def test_default_without_mesh_state_never_calls_mesh(self):
        with mock.patch.object(worker, "mesh_tts_synthesize", side_effect=AssertionError("mesh should not be called")):
            with server([("Kokoro", lambda: speak)]) as port:
                conn, response = request(port, "Local only.")
                records = list(map(json.loads, response.read().splitlines()))
                conn.close()
        self.assertEqual(records, [
            {"engine": "Kokoro", "rate": 24000, "pcm": "AQD//w=="},
            {"done": True},
        ])


if __name__ == "__main__":
    unittest.main()
