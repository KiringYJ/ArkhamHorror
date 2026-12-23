"""Loopback-only room manager. The public tunnel targets the separate game port."""
from __future__ import annotations
import contextlib
import datetime
import http.server
import json
import os
from pathlib import Path
import secrets
import sys
import threading
import time
import webbrowser

# The Windows embeddable interpreter ignores PYTHONPATH and the script directory.
sys.path.insert(0,str(Path(__file__).resolve().parent))
from stack import APP, ROOT, CHECKOUT, Stack, Problem, NeedBuild, checkout_available, rehearsal, atomic
from verify import exercise
from tunnel import Tunnel, recipients

ACTIONS = {"start","build","release","test","share","private","backup","stop","restore","files","exit"}
STATIC = {"/":("index.html","text/html"),"/panel.css":("panel.css","text/css"),
          "/panel.js":("panel.js","text/javascript"),"/mark.svg":("mark.svg","image/svg+xml")}


class Room:
    def __init__(self, root):
        self.lock = threading.RLock()
        self.tunnel = Tunnel()
        self.stack = Stack(root,self.note)
        self.up = False
        self.needs_build = False
        self.events = []
        self.busy = ""
        self.status = "請先開啟 Docker Desktop，再啟動遊戲。"
        self.error = ""
        self.tested = ""
        self.exiting = False
        self.missed = 0

    def note(self,msg):
        with self.lock:
            self.status = msg
            stamp = datetime.datetime.now().strftime("%H:%M:%S")
            self.events = ([dict(time=stamp, text=msg)] + self.events)[:18]
            print(stamp,msg,flush=True)

    def state(self):
        with self.lock:
            public = self.tunnel.current()
            if public is None:
                self.error = "對外連線已中斷，請重新開放邀請，再分享新網址。"
            s = self.stack
            local_source = checkout_available(CHECKOUT)
            version = s.build.revision[:10]
            if s.build.source_key:
                version += "（本機 " + s.build.source_key[:8] + "）"
            return dict(local=s.url, up=self.up, public=public or "", count=self.tunnel.count,
                        busy=self.busy, status=self.status, error=self.error, tested=self.tested,
                        build=self.needs_build or local_source, localSource=local_source,
                        release=s.worktree_build.exists(),
                        latest=s.list_dumps()[:100],
                        version=version, schema=s.build.schema, log=self.events[:],
                        project=s.project, art=s.assets_offline, translation=s.translation, exiting=self.exiting)

    def submit(self, action, value):
        with self.lock:
            if action not in ACTIONS or self.exiting:
                raise Problem("找不到此操作。")
            if self.busy:
                raise Problem("請等目前操作完成。")
            if action in {"backup","share","restore","test"} and not self.up:
                raise Problem("請先啟動遊戲。")
            if self.up and action in {"test","restore"} and not self.stack.translation:
                raise Problem("請先備份並關房，再用這個版本啟動遊戲。")
            if action in {"start","build","release","exit"} and self.up:
                raise Problem("請先按「備份並關房」。")
            if action in {"start","build","release","test","share","restore","exit"} and self.tunnel.current():
                raise Problem("請先停止分享。")
            if action == "build" and not (self.needs_build or checkout_available(CHECKOUT)):
                raise Problem("請先嘗試下載已發佈的版本。")
            if action == "share":
                value = recipients(value)
            if action == "restore" and value not in self.stack.list_dumps():
                raise Problem("找不到所選備份。")
            self.busy = action
            self.error = ""
            threading.Thread(target=self.work,args=(action,value),daemon=True).start()

    def work(self,action,value):
        s = self.stack
        try:
            if action in ("start","build","release"):
                self.tested = ""
                s.prepare(build=(action=="build"), release=(action=="release"))
                self.needs_build = False
                s.start()
                self.missed = 0
                self.up = True
                self.note("遊戲已就緒。請開啟遊戲，登入後建立多人房間或繼續戰役。")
            elif action == "test":
                self.tested = "running"
                result = rehearsal(s,exercise)
                self.tested = "ok"
                self.note(result)
            elif action == "share":
                self.tunnel.start(s,value)
                self.note("已確認信箱驗證生效。請只把邀請網址傳給這次的玩家。")
            elif action == "private":
                self.tunnel.close()
                self.note("外部連線已關閉。本機遊戲繼續執行。")
            elif action == "backup":
                s.backup()
                self.note("已建立並檢查資料庫備份，可繼續遊戲。")
            elif action == "restore":
                s.restore(value)
                self.note("已切換到還原的資料庫。請重新整理遊戲網頁。")
            elif action == "stop":
                self.tunnel.close()
                self.note("已停止外部連線，正在暫停遊戲。")
                s.compose("stop","web",what="暫停網頁服務")
                try:
                    s.backup()
                except Exception:
                    s.compose("start","web",what="重新啟動原有的遊戲")
                    raise
                s.stop()
                self.up = False
                self.note("已備份並關房。下次從這台電腦開啟，登入原帳號就能續玩。")
            elif action == "files":
                if os.name == "nt":
                    os.startfile(str(s.dumps))
                else:
                    print(s.dumps)
            elif action == "exit":
                self.tunnel.close()
                self.exiting = True
        except Exception as exc:
            if action == "test":
                self.tested = "failed"
            if isinstance(exc, NeedBuild):
                self.needs_build = True
            msg = str(exc) if isinstance(exc,Problem) else f"操作中斷（{type(exc).__name__}）。請檢查 Docker Desktop 與網路。"
            if action in ("start","build","release","stop","restore"):
                try:
                    self.up = s.online(any_schema=True)
                except Exception:
                    self.up = False
            with self.lock:
                self.error = msg
                self.note(msg)
        finally:
            with self.lock:
                self.busy = ""

    def watch(self):
        while not self.exiting:
            time.sleep(8)
            if self.busy or not self.up:
                continue
            ok = self.stack.ready(any_schema=self.stack.translation is None)
            with self.lock:
                if self.busy or not self.up:
                    continue
                self.missed = 0 if ok else self.missed + 1
                if self.missed >= 2:
                    self.tunnel.close()
                    self.up = False
                    self.missed = 0
                    self.error = "本機遊戲連續兩次未回應，已停止分享。請確認 Docker 後重新啟動。"


class Controller(http.server.ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = False
    def __init__(self,room):
        super().__init__(("127.0.0.1",0),Handler)
        self.host = "127.0.0.1:%d" % self.server_port
        self.origin = "http://"+self.host
        self.key = secrets.token_urlsafe(32)
        self.entry = self.origin + "/#" + self.key
        self.room = room

    def get_request(self):
        conn, address = super().get_request()
        conn.settimeout(10)
        return conn,address


class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass

    def send(self, data, code=200, typ="application/json"):
        b = data if isinstance(data,bytes) else json.dumps(data,ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type",typ+"; charset=utf-8")
        self.send_header("Content-Length",str(len(b)))
        self.send_header("Cache-Control","no-store")
        self.send_header("X-Content-Type-Options","nosniff")
        self.send_header("Referrer-Policy","no-referrer")
        self.send_header("X-Frame-Options","DENY")
        self.send_header("Content-Security-Policy","default-src 'self'; base-uri 'none'; form-action 'none'; object-src 'none'; frame-ancestors 'none'")
        self.end_headers()
        try:
            self.wfile.write(b)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def valid(self, post=False):
        if self.headers.get("Host") != self.server.host:
            return False
        if self.headers.get("Origin", "" if post else self.server.origin) != self.server.origin:
            return False
        return secrets.compare_digest(self.headers.get("X-Host-Key","").encode(),self.server.key.encode())

    def do_GET(self):
        if self.headers.get("Host") != self.server.host:
            return self.send({},403)
        if self.path in STATIC:
            name,typ = STATIC[self.path]
            return self.send((APP/name).read_bytes(),typ=typ)
        if self.path == "/state":
            if not self.valid():
                return self.send({},403)
            return self.send(self.server.room.state())
        return self.send({},404)

    def do_POST(self):
        if self.path != "/action" or not self.valid(True) or self.headers.get_content_type()!="application/json":
            return self.send({},403)
        try:
            n = int(self.headers.get("Content-Length","0"))
            if not 0<n<=4096:
                raise ValueError()
            body = json.loads(self.rfile.read(n))
            if not isinstance(body,dict) or not isinstance(body.get("action"),str) or not isinstance(body.get("value",""),str):
                raise ValueError()
            self.server.room.submit(body["action"],body.get("value",""))
        except (ValueError,TypeError,RecursionError):
            return self.send({},400)
        except Problem as e:
            return self.send({"message":str(e)},409)
        self.send({"ok":True},202)
        if body["action"]=="exit":
            self.server.shutdown()


@contextlib.contextmanager
def one_instance(root):
    root.mkdir(mode=0o700,parents=True,exist_ok=True)
    f = (root/"instance.lock").open("a+b")
    try:
        try:
            if os.name=="nt":
                import msvcrt
                if f.tell()==0:
                    f.write(b"0")
                    f.flush()
                f.seek(0)
                msvcrt.locking(f.fileno(),msvcrt.LK_NBLCK,1)
            else:
                import fcntl
                fcntl.flock(f,fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            yield False
            return
        yield True
    finally:
        f.close()


def open_page(url):
    if os.name=="nt":
        os.startfile(url)
    else:
        webbrowser.open(url)


def main():
    os.umask(0o077)
    try:
        sys.stdout.reconfigure(encoding="utf-8",errors="replace")
    except Exception:
        pass
    entry = ROOT/"control.url.txt"
    with one_instance(ROOT) as primary:
        if not primary:
            import re
            if entry.is_file():
                url = entry.read_text("utf-8")
                if re.fullmatch(r"http://127\.0\.0\.1:\d{1,5}/#[\w-]{43}",url):
                    open_page(url)
                    return
            print("控制台正在啟動，請稍候再雙擊 Start.cmd。")
            return
        room = Room(ROOT)
        with Controller(room) as controller:
            atomic(entry,controller.entry)
            print("阿卡姆房主控制台　｜　請保留此視窗，結束時按控制台的「備份並關房」。")
            print("下方是私人管理網址，請勿傳給朋友。瀏覽器未開啟時可自己貼上。")
            print(controller.entry,flush=True)
            try:
                if room.stack.online(any_schema=True):
                    room.up = True
                    try:
                        room.stack.reconnect_frontend()
                        room.note("已重新連上這台電腦的遊戲服務，繁中卡表已就緒。")
                    except Problem:
                        room.note("已連上原有遊戲。若要使用繁中版，請先備份並關房，再重新啟動遊戲。")
            except Problem:
                pass
            threading.Thread(target=room.watch,daemon=True).start()
            try:
                try:
                    open_page(controller.entry)
                except OSError:
                    pass
                controller.serve_forever(poll_interval=.25)
            except KeyboardInterrupt:
                pass
            finally:
                room.exiting = True
                room.tunnel.close()
                entry.unlink(missing_ok=True)


if __name__ == "__main__":
    try:
        main()
    except Problem as e:
        print(e)
        sys.exit(1)
