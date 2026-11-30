"""Optional, on-device Civ13 speech worker. Never run this on a game server."""
import argparse
import base64
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import hmac
import json
from pathlib import Path
import re
import secrets
import socket
import threading

ADDRESS = "127.0.0.1"
PORT = 62138
MAX_TEXT = 300
MAX_BODY = 4096
MAX_SAMPLES = 480_000
# Synthesis time grows with the text handed to the model, so a long sentence
# is cut into clauses: the first one is audible while the rest is generated.
CLAUSE_MIN = 24
CLAUSE_MAX = 120
CLAUSE_SPLIT = 80
LEAD_SILENCE_KEPT = 0.02


def split_clauses(text):
    """Cut text after clause punctuation into pieces that are worth a model call."""
    pieces = []
    for piece in re.split(r"(?<=[,;:.!?])\s+", text.strip()):
        # An unpunctuated run still has to start playing in time.
        while len(piece) > CLAUSE_MAX:
            aim = min(len(piece) // 2, CLAUSE_SPLIT)
            cut = piece.rfind(" ", CLAUSE_MIN, aim + 1)
            if cut == -1:
                cut = piece.find(" ", aim)
            if cut == -1:
                break
            pieces.append(piece[:cut])
            piece = piece[cut + 1:]
        if piece:
            pieces.append(piece)
    chunks = []
    for piece in pieces:
        if chunks and len(chunks[-1]) < CLAUSE_MIN:
            chunks[-1] += " " + piece
        else:
            chunks.append(piece)
    if len(chunks) > 1 and len(chunks[-1]) < CLAUSE_MIN:
        last = chunks.pop()
        chunks[-1] += " " + last
    return chunks


def load_voice(kind, directory, threads, speaker, clauses=True):
    import numpy as np
    import sherpa_onnx as sherpa

    def asset(name):
        path = directory / name
        if not path.exists():
            raise FileNotFoundError(name)
        return str(path)

    common = dict(voices=asset("voices.bin"), tokens=asset("tokens.txt"),
                  data_dir=asset("espeak-ng-data"))
    if kind == "Kokoro":
        config = sherpa.OfflineTtsKokoroModelConfig(
            model=asset("model.onnx"), lexicon=asset("lexicon-us-en.txt"),
            lang="en-us", **common)
        model = sherpa.OfflineTtsModelConfig(kokoro=config, num_threads=threads)
    else:
        config = sherpa.OfflineTtsKittenModelConfig(model=asset("model.int8.onnx"), **common)
        model = sherpa.OfflineTtsModelConfig(kitten=config, num_threads=min(threads, 2))
    settings = sherpa.OfflineTtsConfig(model=model, max_num_sentences=1)
    if not settings.validate():
        raise ValueError("Invalid local pack")
    tts = sherpa.OfflineTts(settings)
    if not 0 <= speaker < tts.num_speakers:
        raise ValueError("Invalid speaker ID")

    def synthesize(text, emit):
        for chunk in split_clauses(text) if clauses else [text]:
            sent = False
            more = True

            def on_audio(samples, _):
                nonlocal sent, more
                samples = np.asarray(samples)
                if not len(samples) or len(samples) > MAX_SAMPLES or not np.isfinite(samples).all():
                    raise ValueError("Invalid generated audio")
                # The models pad each piece with silence; drop most of the lead-in.
                loud = np.flatnonzero(np.abs(samples) > 0.005)
                if len(loud):
                    samples = samples[max(0, int(loud[0]) - int(LEAD_SILENCE_KEPT * tts.sample_rate)):]
                pcm = (np.clip(samples, -1, 1) * 32767).astype("<i2").tobytes()
                sent = True
                more = bool(emit(tts.sample_rate, pcm))
                return int(more)

            audio = tts.generate(chunk, sid=speaker, speed=1.0, callback=on_audio)
            if not sent:
                on_audio(audio.samples, 1.0)
            if not more:
                break

    return synthesize


class SpeechWorker:
    def __init__(self, voices):
        self.voices = tuple(voices)
        self.engines = {}
        self.lock = threading.Lock()

    def warm(self):
        # Load the preferred usable model before any chat is received.
        with self.lock:
            for name, loader in self.voices:
                engine = self._engine(name, loader)
                if engine is None:
                    continue
                try:
                    engine("Local voice ready.", lambda rate, pcm: True)
                    print(f"{name} warmed up.", flush=True)
                    break
                except Exception:
                    self.engines[name] = None
                    print(f"{name} could not warm up.", flush=True)

    def _engine(self, name, loader):
        if name not in self.engines:
            try:
                self.engines[name] = loader()
                print(f"{name} loaded.", flush=True)
            except Exception:
                self.engines[name] = None
                print(f"{name} could not load. Check the local model pack.", flush=True)
        return self.engines[name]

    def generate(self, text, emit):
        with self.lock:
            sent = False
            for name, loader in self.voices:
                engine = self._engine(name, loader)
                if engine is None:
                    continue

                def audio(rate, pcm):
                    nonlocal sent
                    sent = True
                    return emit(name, rate, pcm)

                try:
                    engine(text, audio)
                    if sent:
                        return True
                except OSError:
                    # The browser went away. Do not synthesize the line again.
                    raise
                except Exception:
                    if sent:
                        return False
            return False


class LocalServer(ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, port, token, speech):
        self.token = token
        self.speech = speech
        self.connections = threading.BoundedSemaphore(6)
        self.synthesis = threading.BoundedSemaphore(1)
        super().__init__((ADDRESS, port), Handler)

    def get_request(self):
        connection, address = super().get_request()
        connection.settimeout(5)
        return connection, address

    def process_request(self, request, address):
        if not self.connections.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, address)
        except Exception:
            self.connections.release()
            raise

    def process_request_thread(self, request, address):
        try:
            super().process_request_thread(request, address)
        finally:
            self.connections.release()

    def handle_error(self, request, client_address):
        # Do not log request data or chat, even on error.
        pass


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def _local_request(self):
        host = f"{ADDRESS}:{self.server.server_port}"
        return (self.headers.get("Host") == host and self.path == "/speech"
                and self.headers.get("Origin") in (None, "null"))

    def _reply(self, status, stream=False):
        self.send_response(status)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.send_header("X-Content-Type-Options", "nosniff")
        if self._local_request():
            self.send_header("Access-Control-Allow-Origin", "null")
        if stream:
            self.send_header("Content-Type", "application/x-ndjson")
            self.send_header("Transfer-Encoding", "chunked")
        else:
            self.send_header("Content-Length", "0")
        self.close_connection = True

    def do_OPTIONS(self):
        if not self._local_request():
            self._reply(403)
        else:
            self._reply(204)
            self.send_header("Access-Control-Allow-Methods", "POST")
            self.send_header("Access-Control-Allow-Headers", "Content-Type, X-Civ13-Voice-Token")
            # Let the browser skip this round trip for the following lines.
            self.send_header("Access-Control-Max-Age", "600")
            if self.headers.get("Access-Control-Request-Private-Network") == "true":
                self.send_header("Access-Control-Allow-Private-Network", "true")
        self.end_headers()

    def do_POST(self):
        def empty(status):
            self._reply(status)
            self.end_headers()

        token = self.headers.get("X-Civ13-Voice-Token", "").encode("latin-1")
        if not self._local_request() or not hmac.compare_digest(token, self.server.token):
            return empty(403)
        if self.headers.get("Transfer-Encoding") or self.headers.get_content_type() != "application/json":
            return empty(415)
        lengths = self.headers.get_all("Content-Length", [])
        try:
            size = int(lengths[0]) if len(lengths) == 1 and len(lengths[0]) <= 4 else -1
        except ValueError:
            size = -1
        if not 0 < size <= MAX_BODY:
            return empty(400)
        try:
            data = json.loads(self.rfile.read(size))
            text = data["text"].strip() if isinstance(data, dict) and isinstance(data.get("text"), str) else ""
            if not 0 < len(text) <= MAX_TEXT or any(ord(c) < 32 or 0xD800 <= ord(c) <= 0xDFFF for c in text):
                return empty(400)
        except (ValueError, socket.timeout):
            return empty(400)
        if not self.server.synthesis.acquire(blocking=False):
            return empty(503)

        try:
            self._reply(200, stream=True)
            self.end_headers()
            samples_left = MAX_SAMPLES

            def record(data):
                line = json.dumps(data, separators=(",", ":")).encode("ascii") + b"\n"
                self.wfile.write(f"{len(line):x}\r\n".encode("ascii") + line + b"\r\n")
                self.wfile.flush()

            def emit(engine, rate, pcm):
                nonlocal samples_left
                if len(pcm) % 2 or not 0 < len(pcm) // 2 <= samples_left or not 8000 <= rate <= 48000:
                    raise ValueError("Audio exceeds the stream bounds")
                samples_left -= len(pcm) // 2
                record(dict(engine=engine, rate=rate, pcm=base64.b64encode(pcm).decode("ascii")))
                return samples_left > 0

            record({"done": self.server.speech.generate(text, emit)})
            self.wfile.write(b"0\r\n\r\n")
            self.wfile.flush()
        except OSError:
            pass
        finally:
            self.server.synthesis.release()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--kokoro", type=Path, help="Unpacked full-precision Kokoro v1.0 pack")
    parser.add_argument("--kitten", type=Path, help="Unpacked KittenTTS INT8 pack")
    parser.add_argument("--kokoro-speaker", type=int, default=2)
    parser.add_argument("--kitten-speaker", type=int, default=0)
    parser.add_argument("--threads", type=int, choices=range(1, 5), default=4)
    parser.add_argument("--whole-sentences", action="store_true",
                        help="Do not cut long sentences into clauses (slower first audio)")
    args = parser.parse_args()
    voices = []
    for name, path, speaker in (("Kokoro", args.kokoro, args.kokoro_speaker),
                                ("KittenTTS", args.kitten, args.kitten_speaker)):
        if path is not None:
            voices.append((name, lambda n=name, p=path.resolve(), s=speaker: load_voice(n, p, args.threads, s, not args.whole_sentences)))
    if not voices:
        parser.error("Supply at least one local model pack")
    token = secrets.token_urlsafe(32)
    speech = SpeechWorker(voices)
    with LocalServer(PORT, token.encode("ascii"), speech) as server:
        print(f"Civ13 local speech on {ADDRESS}:{PORT}. Pairing code (keep private): {token}", flush=True)
        # Hold admission during prewarm: chat can use system speech until ready.
        server.synthesis.acquire()

        def warm():
            try:
                speech.warm()
            finally:
                server.synthesis.release()

        threading.Thread(target=warm, daemon=True).start()
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
