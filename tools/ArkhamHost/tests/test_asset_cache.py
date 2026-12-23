"""Exercise the Windows host's artwork modes and nginx cache."""

from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
from tempfile import TemporaryDirectory
import threading
import time
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen

APP = Path(__file__).resolve().parents[1] / "app"
sys.path.insert(0, str(APP))
from stack import Stack

NGINX = shutil.which("nginx")


class AssetModeTests(unittest.TestCase):
    def test_offline_controls_and_rehearsal_isolation(self):
        with TemporaryDirectory() as directory:
            room = Stack(directory, lambda _: None)
            self.assertEqual(room.env()["AH_ASSET_MODE"], "online")
            marker = room.cdir / "offline-assets"
            marker.touch()
            self.assertEqual(room.env()["AH_ASSET_MODE"], "offline")
            marker.unlink()
            (room.img / "arkham" / "cards").mkdir(parents=True)
            self.assertEqual(room.env()["AH_ASSET_MODE"], "offline")

            rehearsal = Stack(Path(directory) / "test", lambda _: None, test=True)
            (rehearsal.cdir / "offline-assets").touch()
            self.assertEqual(rehearsal.env()["AH_ASSET_MODE"], "online")


@unittest.skipUnless(NGINX and os.name == "posix", "requires nginx on Linux")
class AssetCacheTests(unittest.TestCase):
    def test_local_cdn_and_offline_sources(self):
        requests = []

        class Origin(BaseHTTPRequestHandler):
            def do_GET(self):
                requests.append((self.path, self.headers.get("Authorization"), self.headers.get("Cookie")))
                if self.path not in {"/img/card.jpg", "/audio/sound.mp3"}:
                    self.send_response(404)
                    self.send_header("Cache-Control", "max-age=3600")
                    self.end_headers()
                    return
                self.send_response(200)
                self.end_headers()
                self.wfile.write(b"upstream")

            def log_message(self, *args):
                pass

        origin = ThreadingHTTPServer(("127.0.0.1", 0), Origin)
        thread = threading.Thread(target=origin.serve_forever, daemon=True)
        thread.start()
        self.addCleanup(origin.server_close)
        self.addCleanup(origin.shutdown)

        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "img").mkdir()
            (root / "img" / "local.jpg").write_bytes(b"local")
            self.exercise(root, origin.server_port, requests)

    def exercise(self, root, origin_port, requests):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        origin_include = root / "origin.conf"
        http = (APP / "assets-http.conf").read_text(encoding="utf-8")
        server = (APP / "assets-server.conf").read_text(encoding="utf-8")
        http = http.replace("/var/cache/nginx/arkham", str(root / "cache"))
        server = server.replace("/tmp/room-asset-origin.conf", str(origin_include))
        server = server.replace("proxy_cache_valid 200 30d;", "proxy_cache_valid 200 1s;")
        (root / "nginx.conf").write_text(
            f"""
daemon off;
error_log {root}/error.log info;
pid {root}/nginx.pid;
events {{}}
http {{
    access_log off;
    client_body_temp_path {root}/body;
    proxy_temp_path {root}/proxy;
    fastcgi_temp_path {root}/fastcgi;
    uwsgi_temp_path {root}/uwsgi;
    scgi_temp_path {root}/scgi;
    {http}
    server {{
        listen 127.0.0.1:{port};
        root {root};
        location = /ready {{ return 200; }}
        {server}
    }}
}}
""",
            encoding="utf-8",
        )

        def get(path):
            request = Request(f"http://127.0.0.1:{port}{path}",
                              headers={"Authorization": "test", "Cookie": "test=1"})
            try:
                response = urlopen(request, timeout=3)
            except HTTPError as error:
                response = error
            with response:
                return response.status, response.headers, response.read()

        @contextmanager
        def nginx(origin):
            origin_include.write_text(f"set $room_asset_origin {origin};\n", encoding="utf-8")
            process = subprocess.Popen([NGINX, "-p", str(root), "-c", "nginx.conf"],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
            try:
                deadline = time.monotonic() + 5
                while process.poll() is None and time.monotonic() < deadline:
                    try:
                        if get("/ready")[0] == 200:
                            break
                    except OSError:
                        time.sleep(0.05)
                else:
                    error = process.stderr.read() if process.poll() is not None else b"ready endpoint timed out"
                    self.fail(error.decode())
                yield
            finally:
                process.terminate()
                process.wait(timeout=5)
                process.stderr.close()

        with nginx(f"http://127.0.0.1:{origin_port}"):
            self.assertEqual(get("/img/local.jpg")[2], b"local")
            self.assertEqual(get("/img/custom/missing.jpg")[0], 404)
            status, headers, body = get("/img/card.jpg?ignored=1")
            self.assertEqual((status, headers.get("X-Asset-Cache"), body), (200, "MISS", b"upstream"))
            self.assertEqual(get("/img/card.jpg?ignored=2")[1].get("X-Asset-Cache"), "HIT")
            self.assertEqual(get("/audio/sound.mp3")[2], b"upstream")
            for _ in range(2):
                status, headers, _ = get("/img/missing.jpg")
                self.assertEqual((status, headers.get("Cache-Control")), (404, "no-store"))
            self.assertEqual(requests, [
                ("/img/card.jpg", None, None),
                ("/audio/sound.mp3", None, None),
                ("/img/missing.jpg", None, None),
                ("/img/missing.jpg", None, None),
            ])

        time.sleep(2)
        with nginx(f"http://unix:{root / 'offline.sock'}:"):
            status, headers, body = get("/img/card.jpg")
            self.assertEqual((status, headers.get("X-Asset-Cache"), body), (200, "STALE", b"upstream"))
            self.assertEqual(get("/img/local.jpg")[2], b"local")
            self.assertEqual(get("/img/never-cached.jpg")[0], 404)
            self.assertEqual(len(requests), 4)
