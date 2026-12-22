"""Local Docker Desktop support for one pinned revision. No daemon socket in the app."""
from __future__ import annotations

import datetime as dt
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import time

APP = Path(__file__).resolve().parent
ROOT = (Path(os.environ["LOCALAPPDATA"]) / "ArkhamHost" if os.name == "nt"
        else Path.home() / ".local" / "share" / "arkham-host")
REV = "0a42eb823c174c6189c035f82673fb1f80b369c3"
SOURCE = f"https://github.com/KiringYJ/ArkhamHorror.git#{REV}"
SCHEMA = "0.1.65"
USER = "arkham_pg_user"
BASE = "arkham-horror-backend"
CDN = "https://assets.arkhamhorror.app"
PG = "postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93"
IMAGES = {
    "web": "ghcr.io/djensenius/arkham-horror@sha256:c9ebdb5fcd5d45676dfbff64448403d581f2eb022fdf78de29be86024187120d",
    "migrate": "ghcr.io/djensenius/arkham-horror-migrate@sha256:310e2b97ee6de94bbbfe4e0422a8c49be68b4d72ed0fe2fa31e7b27b81b4c2a4",
}
LOCAL = {role:f"arkham-room-{role}:sha-{REV}" for role in IMAGES}
DB_RE = re.compile(r"(?:arkham-horror-backend|restore_[0-9a-f]{16})")
DUMP_RE = re.compile(r"arkham_[0-9]{8}_[0-9]{6}_[0-9a-f]{6}\.dump")


class Problem(Exception):
    """Messages safe to display in the private dashboard."""


class NeedBuild(Problem):
    pass


def atomic(path: Path, content: str):
    temp = path.with_name(path.name + "." + secrets.token_hex(4) + ".tmp")
    try:
        with temp.open("x", encoding="utf-8", newline="\n") as f:
            f.write(content)
            f.flush()
            os.fsync(f.fileno())
        temp.replace(path)
    finally:
        temp.unlink(missing_ok=True)


def sha256(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def available(port=0):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", port))
        return sock.getsockname()[1]


def rpc(port, path, method="GET", body=None, token=None, timeout=12):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=timeout)
    try:
        headers = {"Accept": "application/json", "Cache-Control":"no-cache"}
        if token:
            headers["Authorization"] = f"Token {token}"
        raw = None
        if body is not None:
            headers["Content-Type"] = "application/json"
            raw = json.dumps(body).encode()
        conn.request(method, path, raw, headers)
        res = conn.getresponse()
        if not (200 <= res.status < 300):
            raise Problem(f"遊戲服務在 {path.split('?')[0]} 回傳 HTTP {res.status}。")
        data = res.read()
        if path in ("/health", "/"):
            return data
        return json.loads(data) if data else None
    except (OSError, http.client.HTTPException, ValueError) as e:
        raise Problem("遊戲服務暫時無法回應，請檢查 Docker Desktop。") from e
    finally:
        conn.close()


def ready(port):
    try:
        rpc(port, "/health", timeout=2)
        data = rpc(port, "/api/v1/capabilities", timeout=3)
        return isinstance(data, dict) and data.get("schemaRevision") == SCHEMA
    except Problem:
        return False


def language_report(port):
    report = rpc(port, "/zh-tw-status.json", timeout=6)
    if (not isinstance(report, dict) or report.get("edition") != "native-zh-tw-1"
            or report.get("total") != 5929 or not isinstance(report.get("primary"),dict)
            or report["primary"].get("cards") != 1754 or report["primary"].get("names") != 1754):
        raise Problem("遊戲仍是舊版，或繁中資料不符。請先關房，再由新版啟動。")
    return report


def frontend_identity(base):
    context = APP / "native"
    digest = hashlib.sha256((REV + "\n" + base).encode())
    for item in sorted(context.rglob("*")):
        if item.is_symlink():
            raise Problem("請勿在繁中建置資料夾放入符號連結。")
        if item.is_file():
            digest.update(item.relative_to(context).as_posix().encode("utf-8") + b"\0")
            digest.update(bytes.fromhex(sha256(item)))
    return digest.hexdigest()


def docker_path():
    if os.name == "nt":
        for home in (os.environ.get("ProgramFiles"), os.environ.get("LOCALAPPDATA")):
            if home:
                p = Path(home)/"Docker"/"Docker"/"resources"/"bin"/"docker.exe"
                if p.is_file():
                    return str(p)
        if os.environ.get("LOCALAPPDATA"):
            p = Path(os.environ["LOCALAPPDATA"])/"Programs"/"DockerDesktop"/"resources"/"bin"/"docker.exe"
            if p.is_file():
                return str(p)
    docker = shutil.which("docker")
    if not docker:
        raise Problem("找不到 Docker。請安裝並開啟 Docker Desktop，再按一次「啟動遊戲」。")
    return docker


def clean_env():
    return {k:v for k,v in os.environ.items()
            if not k.upper().startswith(("AH_", "COMPOSE_", "TUNNEL_", "CLOUDFLARED_"))}


def explain(error):
    s = error.lower()
    for patterns, msg in (
        (("denied", "unauthorized", "forbidden", "403"), "存取遭拒，請檢查映像權限或 Docker 登入狀態。"),
        (("no space left", "disk full"), "Docker 可用磁碟空間不足。"),
        (("port is already", "address already", "ports are not available"), "遊戲連接埠已被其他程式占用。"),
        (("too many requests", "toomanyrequests", "429"), "映像網站暫時限制下載，請稍後重試。"),
        (("x509:", "tls handshake", "no such host", "i/o timeout", "network is unreachable",
          "connection reset", "failed to resolve"), "網路或憑證連線失敗，請確認可連到 Docker Hub、GitHub 和 GHCR。"),
        (("not shared", "mounts denied", "bind source path"), "Docker 無法掛載資料夾，請在本機磁碟解壓縮並允許 Docker 讀取。"),
        (("killed", "out of memory", "exit code: 137"), "可能是 Docker 記憶體不足。"),
        (("cannot connect", "dockerdesktoplinuxengine", "error during connect"), "請開啟 Docker Desktop 並等引擎啟動。"),
    ):
        if any(p in s for p in patterns):
            return msg
    return "可到 Docker Desktop 查看此專案的容器記錄。"


class Stack:
    def __init__(self, root, note, test=False):
        self.root = Path(root)
        self.note = note
        self.translation = None
        self.test = test
        self.cdir = self.root / "config"
        self.cdir.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.cfg = self.cdir / "room.json"
        self.password = self.cdir / "db.txt"
        self.empty = self.cdir / "empty.env"
        self.empty.write_bytes(b"")
        self.img = self.root / "img"
        self.dumps = self.root / "backups"
        self.img.mkdir(exist_ok=True)
        self.dumps.mkdir(exist_ok=True)
        if self.cfg.exists():
            try:
                cfg = json.loads(self.cfg.read_text("utf-8"))
                self.project, self.port = cfg["project"], cfg["port"]
                self.jwt, self.db = cfg["jwt"], cfg["db"]
                if (test or not re.fullmatch(r"ahroom[0-9a-f]{12}", self.project)
                        or not (1024 <= self.port <= 65535)
                        or not DB_RE.fullmatch(self.db)
                        or not re.fullmatch("[0-9a-f]{96}", self.jwt)
                        or not re.fullmatch("[0-9a-f]{64}", self.password.read_text("ascii"))):
                    raise ValueError()
            except (OSError, KeyError, TypeError, ValueError) as e:
                raise Problem("本機設定或金鑰不完整，已停下來保留舊存檔。請從備份復原 config 資料夾。") from e
        else:
            if self.password.exists():
                raise Problem("偵測到先前的資料庫金鑰但缺少 room.json，為保留存檔已停止。")
            self.project = ("ahtest" if test else "ahroom") + secrets.token_hex(6)
            self.jwt = secrets.token_hex(48)
            self.db = BASE
            try:
                self.port = available(0 if test else 3000)
            except OSError:
                self.port = available()
            atomic(self.password, secrets.token_hex(32))
            # Only the user can traverse config/. The separate non-root web
            # process must also be able to read the mounted Docker secret.
            if os.name != "nt":
                self.password.chmod(0o644)
            self.save()
        self.docker = None
        self.images = dict(IMAGES)
        self.built = self.cdir / ("built-" + REV)
        if self.built.exists():
            self.images = dict(LOCAL)

    def save(self):
        atomic(self.cfg, json.dumps(dict(project=self.project, port=self.port, jwt=self.jwt, db=self.db)))

    @property
    def url(self):
        return "http://127.0.0.1:" + str(self.port)

    @property
    def local_art(self):
        return not self.test and (self.img / "arkham" / "cards").is_dir()

    def env(self):
        return dict(clean_env(), AH_PORT=str(self.port), AH_DB_FILE=self.password.resolve().as_posix(),
                    AH_IMAGES=self.img.resolve().as_posix(), AH_ASSETS="" if self.local_art else CDN,
                    AH_WEB=self.images["web"], AH_MIGRATE=self.images["migrate"], AH_JWT=self.jwt,
                    AH_DATABASE=self.db, COMPOSE_ANSI="never", COMPOSE_MENU="false")

    def run(self, *args, what="Docker 指令", timeout=120, check=True, stdin=None, stdout=None,
            compose=False, show=False):
        engine = self.docker or docker_path()
        prefix = [engine]
        if compose:
            prefix += ["compose", "--env-file", str(self.empty), "-p", self.project, "-f", str(APP/"compose.yaml"),
                       "-f", str(APP/("rehearsal.yaml" if self.test else "live.yaml"))]
        try:
            res = subprocess.run(prefix + list(args), env=self.env() if compose else clean_env(), cwd=APP,
                                 stdin=stdin if stdin is not None else subprocess.DEVNULL,
                                 stdout=(stdout if stdout is not None else (None if show else subprocess.PIPE)),
                                 stderr=None if show else subprocess.PIPE, timeout=timeout, check=False)
        except subprocess.TimeoutExpired as e:
            raise Problem(what + "逾時，請先確認 Docker Desktop 和網路狀態，再重試。") from e
        except OSError as e:
            raise Problem(what + "無法執行，請確認 Docker Desktop 已安裝。") from e
        if res.returncode and check:
            raise Problem(f"{what}失敗（代碼 {res.returncode}）。" + explain((res.stderr or b"").decode(errors="replace")))
        return res

    def compose(self, *args, **opts):
        return self.run(*args, compose=True, **opts)

    def engine(self):
        self.docker = docker_path()
        host = os.environ.get("DOCKER_HOST") if not os.environ.get("DOCKER_CONTEXT") else ""
        host = host or self.run("context", "inspect", "--format", "{{.Endpoints.docker.Host}}",
                                what="檢查 Docker 環境", timeout=15).stdout.decode().strip()
        if not host.startswith(("npipe://", "unix://")):
            raise Problem("請把 Docker 切回本機 Docker Desktop。遠端 Docker 無法使用這個房主工具。")
        res = self.run("info", "--format", "{{.OSType}}/{{.Architecture}}", timeout=25, check=False)
        if res.returncode:
            raise Problem("Docker 引擎沒有回應。請開啟 Docker Desktop，等顯示 Running 再重試。")
        if res.stdout.decode().strip() not in ("linux/x86_64","linux/amd64"):
            raise Problem("此版本需要 x64 電腦，請在 Docker Desktop 使用 Linux containers。")
        self.run("compose", "version", what="檢查 Docker Compose", timeout=20)
        self.compose("config","--quiet",what="檢查開房設定",timeout=20)

    def present(self, image):
        return self.run("image", "inspect", image, check=False, timeout=30).returncode == 0

    def verify(self, image):
        fields = '{{index .Config.Labels "org.opencontainers.image.revision"}}|{{index .Config.Labels "io.arkhamhorror.schemaRevision"}}'
        data = self.run("image","inspect","--format",fields,image,what="核對版本").stdout.decode().strip()
        if data != f"{REV}|{SCHEMA}":
            raise Problem("映像版本與指定的 Git 提交或資料格式不符，沒有啟動。")

    def pull(self, image, title):
        if not self.present(image):
            self.note("正在下載" + title + "，下載進度可看啟動視窗。")
            self.run("pull","--platform","linux/amd64",image,what="下載"+title,timeout=2700,stdout=sys.stdout)

    def prepare(self, build=False):
        self.note("正在檢查 Docker Desktop 和版本設定。")
        self.images = dict(LOCAL if self.built.exists() else IMAGES)
        self.engine()
        self.pull(PG,"資料庫")
        if build:
            for role, file in [("migrate","infra/migrate.Dockerfile"),("web","Dockerfile")]:
                if not self.present(LOCAL[role]):
                    self.note("正在從 KiringYJ 的指定版本建置" + ("遊戲" if role=="web" else "資料庫工具") + "，進度可看啟動視窗。")
                    self.run("buildx","build","--platform","linux/amd64","--load","--progress","plain",
                             "--file",file,"--label",f"org.opencontainers.image.revision={REV}",
                             "--label",f"io.arkhamhorror.schemaRevision={SCHEMA}",
                             "--tag",LOCAL[role],SOURCE,show=True,timeout=8*3600,what="從原始碼建置")
                self.verify(LOCAL[role])
            self.images = dict(LOCAL)
            atomic(self.built,REV)
        else:
            for role, title in [("migrate","資料庫工具"),("web","遊戲映像")]:
                image = self.images[role]
                if image == LOCAL[role] and not self.present(image):
                    self.images = dict(IMAGES)
                    self.built.unlink(missing_ok=True)
                    return self.prepare()
                try:
                    self.pull(image,title)
                except Problem as e:
                    raise NeedBuild(str(e)+" 可先重試，或改用下方的原始碼建置。") from e
                self.verify(image)
        self.note("兩個映像的版本與資料格式均已核對。")
        self.build_frontend()

    def build_frontend(self):
        base = self.images["web"]
        key = frontend_identity(base)
        localized = "arkham-room-tw:" + key[:24]
        if not self.present(localized):
            self.note("第一次要編譯繁中遊戲網頁，可能需要幾分鐘。進度顯示在啟動視窗。")
            self.run("buildx","build","--platform","linux/amd64","--progress","plain","--load",
                     "--build-context","upstream="+SOURCE,
                     "--build-arg","GAME="+base,
                     "--label","io.arkhamhost.translation="+key,
                     "--label","org.opencontainers.image.revision="+REV,
                     "--label","io.arkhamhorror.schemaRevision="+SCHEMA,
                     "--tag",localized,str(APP/"native"),show=True,timeout=5400,
                     what="編譯繁中網頁，請確認 Docker Desktop、GitHub 與 npm 可用")
        self.verify(localized)
        info = self.run("image","inspect","--format",'{{index .Config.Labels "io.arkhamhost.translation"}}',
                        localized,what="核對繁中網頁版本").stdout.strip()
        if info != key.encode():
            raise Problem("繁中映像版本與本機檔案不符，未啟動。")
        self.images["web"] = localized
        self.note("繁中網頁已就緒。")

    def reconnect_frontend(self):
        # On controller restart, keep using the localized image already
        # serving this project, including for a rehearsal or a restore.
        cid = self.compose("ps","--status","running","-q","web",what="確認已啟動的遊戲").stdout.decode().strip()
        if not re.fullmatch(r"[0-9a-f]{12,64}",cid):
            raise Problem("無法辨識目前遊戲，請先備份並關房。")
        image = self.run("container","inspect","--format","{{.Config.Image}}",cid,
                         what="辨識已啟動的遊戲映像").stdout.decode().strip()
        if not re.fullmatch(r"arkham-room-tw:[0-9a-f]{24}", image):
            raise Problem("目前執行的是其他版本，請先備份並關房。")
        self.verify(image)
        self.images["web"] = image
        self.translation = language_report(self.port)

    def dbexec(self,*args,**opts):
        return self.compose("exec","-T","db",*args,**opts)

    def start(self):
        self.translation = None
        self.note("正在啟動資料庫與繁中遊戲服務。")
        # If nginx outlived an unhealthy back end, restart only the web
        # container. Never recreate the database as part of this recovery.
        running = self.compose("ps","--status","running","-q","web",what="檢查現有遊戲服務")
        if running.stdout.strip() and not ready(self.port):
            self.compose("stop","web",what="停止未回應的網頁服務")
        self.compose("up","-d","--pull","never","web",timeout=300,what="啟動遊戲與資料庫")
        self.note("正在檢查網頁、繁中卡表、遊戲 API 與資料庫。")
        for _ in range(80):
            try:
                if ready(self.port):
                    home = rpc(self.port, "/", timeout=6)
                    if b"<html" in home.lower():
                        break
            except Problem:
                pass
            time.sleep(1.5)
        else:
            raise Problem("網頁或規則引擎未能就緒。請在 Docker Desktop 裡查看 web 和 migrate 記錄。")
        self.translation = language_report(self.port)
        self.note("已核對繁中遊戲版本和核心至第四循環的 1,754 個卡號。")
        query = ("SELECT count(*) FROM arkham_schema_migrations WHERE EXISTS "
                 "(SELECT 1 FROM arkham_schema_migrations WHERE name='arkham_players_game_index');")
        n = self.dbexec("psql","-U",USER,"-d",self.db,"-Atqc",query,what="確認資料表更新").stdout.strip()
        if n != b"52":
            raise Problem("資料庫更新筆數不符合指定版本，請查看 migrate 記錄。")

    def stop(self):
        if self.test:
            if not re.fullmatch(r"ahtest[0-9a-f]{12}", self.project):
                raise Problem("測試服務名稱不符，已停止清理。")
            self.compose("down","--timeout","15",what="關閉獨立測試環境",timeout=90)
        else:
            self.compose("stop","--timeout","45",what="停止本機遊戲服務",timeout=140)

    def online(self):
        return ready(self.port) and bool(self.compose("ps","--status","running","-q","web",timeout=15).stdout.strip())

    def list_dumps(self):
        return [p.name for p in sorted(self.dumps.glob("*.dump"), reverse=True)
                if DUMP_RE.fullmatch(p.name) and not p.is_symlink() and p.with_suffix(".sha256").is_file()]

    def restore_input(self, dump, *args):
        with dump.open("rb") as f:
            return self.dbexec("pg_restore",*args,stdin=f,timeout=1800,what="讀取備份")

    def backup(self):
        self.note("正在建立備份並檢查檔案內容。")
        tag = dt.datetime.now().strftime("%Y%m%d_%H%M%S_") + secrets.token_hex(3)
        dump = self.dumps / ("arkham_" + tag + ".dump")
        part = dump.with_suffix(".part")
        try:
            with part.open("xb") as f:
                self.dbexec("pg_dump","-U",USER,"-d",self.db,"-Fc","--no-owner","--no-acl",
                            stdout=f,timeout=1800,what="建立備份")
                f.flush()
                os.fsync(f.fileno())
            with part.open("rb") as f:
                if f.read(5) != b"PGDMP":
                    raise Problem("備份的格式有誤。")
            toc = self.restore_input(part, "--list").stdout
            if not all(x in toc for x in [b"arkham_games", b"arkham_players", b"arkham_schema_migrations"]):
                raise Problem("備份缺少必要的資料表，已保留先前備份。")
            atomic(dump.with_suffix(".sha256"),sha256(part) + "\n")
            part.replace(dump)
            return dump.name
        finally:
            part.unlink(missing_ok=True)

    def restore(self, name):
        if name not in self.list_dumps():
            raise Problem("請選擇本工具產生的備份。")
        dump = self.dumps / name
        if sha256(dump) != dump.with_suffix(".sha256").read_text("ascii").strip():
            raise Problem("檔案檢查失敗，原本的遊戲保持不變。")
        # Quiesce writes, then save the old DB too. Import into a brand-new DB.
        self.compose("stop","web",what="暫停遊戲")
        old = self.db
        new = "restore_" + secrets.token_hex(8)
        try:
            self.backup()
            self.note("正在將備份還原到新的資料庫，會保留原資料庫。")
            self.dbexec("createdb","-U",USER,"-T","template0",new,what="建立新資料庫")
            self.restore_input(dump,"--exit-on-error","--single-transaction","--no-owner","--no-acl","-U",USER,"-d",new)
            self.db = new
            self.start()
            self.save()
        except Exception:
            self.db = old
            self.start()
            raise


def rehearsal(live, check):
    live.note("準備獨立測試環境，測試帳號只存在記憶體資料庫。")
    with tempfile.TemporaryDirectory(prefix="trial-",dir=live.root) as folder:
        tmp = Stack(folder,live.note,test=True)
        tmp.docker = live.docker
        tmp.images = live.images.copy()
        tmp.engine()
        try:
            tmp.start()
            return check(tmp)
        finally:
            tmp.stop()
