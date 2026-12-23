"""Local Docker Desktop support for released and working-tree builds."""
from __future__ import annotations

import datetime as dt
from dataclasses import asdict, dataclass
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
REV = "2dac6776766981d36a9a51d6f8276726aee227fc"
SOURCE = f"https://github.com/KiringYJ/ArkhamHorror.git#{REV}"
SCHEMA = "0.1.66"
USER = "arkham_pg_user"
BASE = "arkham-horror-backend"
PG = "postgres@sha256:e7642ac3e515e24afb33f63eb6a21f3326e4c0ae6110129f5ef206ee48502c93"
IMAGES = {
    "web": "ghcr.io/kiringyj/arkham-horror@sha256:98b8433b8593c0e2b618fc5847f8cd752623e6b0fb9ee55a7dced969a194e704",
    "migrate": "ghcr.io/kiringyj/arkham-horror@sha256:9de6447148d1df52d3ec35b5ee0565fbcfdb0e207cc5bc3039f53842a9e0b5f3",
}
CHECKOUT = APP.parent.parent.parent
BUILD_INPUTS = (
    ".dockerignore", "Dockerfile", "backend", "contracts", "frontend", "mcp",
    "infra/migrate.Dockerfile", "migrations", "migrate.sh", "prod.nginxconf",
    "setup.sql", "start.sh", "web-entrypoint.sh",
)
SCHEMA_SOURCE = "backend/arkham-api/library/Base/Api/Types/Capabilities.hs"
# Earlier Windows releases recorded this migration before the LCG branch
# dropped Third Edition support. Keep its data and tracking record intact.
RETIRED_MIGRATIONS = {"arkham_third_edition_tables"}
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


@dataclass(frozen=True)
class Build:
    revision: str
    schema: str
    source_key: str = ""

    def __post_init__(self):
        if (not re.fullmatch(r"[0-9a-f]{40}", self.revision)
                or not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", self.schema)
                or not re.fullmatch(r"(?:[0-9a-f]{64})?", self.source_key)):
            raise ValueError("Invalid image metadata")

    def images(self):
        tag = "worktree-" + self.source_key if self.source_key else "sha-" + self.revision
        return {role:f"arkham-room-{role}:{tag}" for role in IMAGES}


def release_build():
    return Build(REV, SCHEMA)


def checkout_available(folder):
    return (folder/".git").exists() and all(
        (folder/name).is_file() for name in ("Dockerfile", SCHEMA_SOURCE))


def snapshot(folder, destination):
    """Stage the actual source bytes once for all three Docker builds."""
    try:
        def git(*args):
            return subprocess.run(["git","-C",str(folder),*args], capture_output=True,
                                  check=True, timeout=60).stdout

        revision = git("rev-parse","HEAD").decode("ascii").strip()
        names = git("ls-files","-z","--cached","--others","--exclude-standard","--",*BUILD_INPUTS)
        digest = hashlib.sha256(revision.encode("ascii"))
        for filename in sorted(set(names.split(b"\0")) - {b""}):
            path = Path(os.fsdecode(filename))
            source = folder/path
            if source.is_symlink() or not source.resolve().is_relative_to(folder):
                raise Problem("本機建置的原始碼不可連到其他檔案或資料夾。")
            if not source.is_file():
                continue
            target = destination/path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, target)
            digest.update(filename + b"\0")
            digest.update((target.stat().st_mode & 0o111).to_bytes(1))
            digest.update(bytes.fromhex(sha256(target)))
        schema = re.search(r'schemaRevision = "([0-9.]+)"', (destination/SCHEMA_SOURCE).read_text("utf-8"))
        if schema is None:
            raise ValueError("Missing schemaRevision")
        return Build(revision, schema[1], digest.hexdigest())
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        raise Problem("無法讀取本機遊戲原始碼。請確認已安裝 Git，並保留完整的專案。") from e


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


def ready(port, schema=None):
    try:
        rpc(port, "/health", timeout=2)
        data = rpc(port, "/api/v1/capabilities", timeout=3)
        actual = data.get("schemaRevision") if isinstance(data, dict) else None
        if schema is None:
            return isinstance(actual, str) and bool(actual)
        return actual == schema
    except Problem:
        return False


def language_report(port):
    report = rpc(port, "/zh-tw-status.json", timeout=6)
    primary = report.get("primary") if isinstance(report, dict) else None
    if (not isinstance(primary, dict) or report.get("edition") != "native-zh-tw-1"
            or type(primary.get("cards")) is not int or type(report.get("total")) is not int
            or not 0 < primary["cards"] <= report["total"]
            or primary.get("names") != primary["cards"] or primary.get("absent") != 0):
        raise Problem("遊戲仍是舊版，或繁中資料不符。請先關房，再由新版啟動。")
    return report


def frontend_identity(base, build=None):
    context = APP / "native"
    build = build or release_build()
    digest = hashlib.sha256((build.revision + "\n" + build.source_key + "\n" + base).encode())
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
        self.build = release_build()
        self.images = dict(IMAGES)
        self.built = self.cdir / ("built-" + REV)
        self.worktree_build = self.cdir / "worktree-build.json"
        if self.built.exists():
            self.images = self.build.images()
        worktree = self.saved_worktree()
        if worktree:
            self.build, self.images = worktree, worktree.images()

    def saved_worktree(self):
        try:
            build = Build(**json.loads(self.worktree_build.read_text("utf-8")))
            if not build.source_key:
                raise ValueError("Missing worktree identity")
            return build
        except FileNotFoundError:
            return None
        except (OSError, TypeError, ValueError) as e:
            raise Problem("本機原始碼建置的設定無法讀取。") from e

    def save(self):
        atomic(self.cfg, json.dumps(dict(project=self.project, port=self.port, jwt=self.jwt, db=self.db)))

    @property
    def url(self):
        return "http://127.0.0.1:" + str(self.port)

    @property
    def local_art(self):
        return not self.test and (self.img / "arkham" / "cards").is_dir()

    @property
    def assets_offline(self):
        return not self.test and (self.local_art or (self.cdir / "offline-assets").is_file())

    def env(self):
        return dict(clean_env(), AH_PORT=str(self.port), AH_DB_FILE=self.password.resolve().as_posix(),
                    AH_IMAGES=self.img.resolve().as_posix(),
                    AH_ASSET_MODE="offline" if self.assets_offline else "online",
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
        expected = f"{self.build.revision}|{self.build.schema}"
        if self.build.source_key:
            fields += '|{{index .Config.Labels "io.arkhamhost.source"}}'
            expected += "|" + self.build.source_key
        data = self.run("image","inspect","--format",fields,image,what="核對版本").stdout.decode().strip()
        if data != expected:
            raise Problem("映像版本與指定的 Git 提交或資料格式不符，沒有啟動。")

    def pull(self, image, title):
        if not self.present(image):
            self.note("正在下載" + title + "，下載進度可看啟動視窗。")
            self.run("pull","--platform","linux/amd64",image,what="下載"+title,timeout=2700,stdout=sys.stdout)

    def prepare(self, build=False, *, release=False):
        self.note("正在檢查 Docker Desktop 和版本設定。")
        self.engine()
        self.pull(PG,"資料庫")
        worktree = None if release else self.saved_worktree()
        if worktree and not build:
            self.build, self.images = worktree, worktree.images()
            translated = self.frontend_image()[0]
            if all(self.present(image) for image in (*self.images.values(), translated)):
                for image in self.images.values():
                    self.verify(image)
                self.build_frontend(None)
                return
        if checkout_available(CHECKOUT) and (build or worktree):
            self.note("正在讀取本機工作樹。")
            with tempfile.TemporaryDirectory(prefix="arkham-source-") as folder:
                source = Path(folder)
                self.build = snapshot(CHECKOUT, source)
                self.build_images(str(source))
                self.build_frontend(str(source))
            atomic(self.worktree_build, json.dumps(asdict(self.build)))
            return
        self.build = release_build()
        self.images = self.build.images() if self.built.exists() else dict(IMAGES)
        if build:
            self.build_images(SOURCE)
            atomic(self.built,REV)
        else:
            for role, title in [("migrate","資料庫工具"),("web","遊戲映像")]:
                image = self.images[role]
                if image == self.build.images()[role] and not self.present(image):
                    self.images = dict(IMAGES)
                    self.built.unlink(missing_ok=True)
                    return self.prepare(release=release)
                try:
                    self.pull(image,title)
                except Problem as e:
                    raise NeedBuild(str(e)+" 可先重試，或改用下方的原始碼建置。") from e
                self.verify(image)
        self.note("兩個映像的版本與資料格式均已核對。")
        self.build_frontend()

    def image_labels(self):
        labels = ["--label", "org.opencontainers.image.revision="+self.build.revision,
                  "--label", "io.arkhamhorror.schemaRevision="+self.build.schema]
        if self.build.source_key:
            labels.extend(["--label", "io.arkhamhost.source="+self.build.source_key])
        return labels

    def build_images(self, source):
        images = self.build.images()
        for role, file in [("migrate","infra/migrate.Dockerfile"),("web","Dockerfile")]:
            if not self.present(images[role]):
                self.note("正在從原始碼建置" + ("遊戲" if role=="web" else "資料庫工具") + "，進度可看啟動視窗。")
                dockerfile = str(Path(source)/file) if self.build.source_key else file
                self.run("buildx","build","--platform","linux/amd64","--load","--progress","plain",
                         "--file",dockerfile,*self.image_labels(),
                         "--tag",images[role],source,show=True,timeout=8*3600,what="從原始碼建置")
            self.verify(images[role])
        self.images = images

    def frontend_image(self):
        key = frontend_identity(self.images["web"], self.build)
        return "arkham-room-tw:" + key[:24], key

    def build_frontend(self, source=SOURCE):
        base = self.images["web"]
        localized, key = self.frontend_image()
        if not self.present(localized):
            if source is None:
                raise NeedBuild("本機繁中網頁映像已移除，請重新建置。")
            self.note("第一次要編譯繁中遊戲網頁，可能需要幾分鐘。進度顯示在啟動視窗。")
            self.run("buildx","build","--platform","linux/amd64","--progress","plain","--load",
                     "--build-context","game-source="+source,
                     "--build-arg","GAME="+base,
                     "--label","io.arkhamhost.translation="+key,
                     *self.image_labels(),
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

    def migration_plan(self):
        result = self.run("run","--rm","--network","none","--pull","never","--entrypoint","cat",
                          self.images["migrate"],"/migrations/sqitch.plan",what="讀取資料庫更新清單")
        lines = (line.strip() for line in result.stdout.decode("utf-8").splitlines())
        names = [line.split()[0] for line in lines if line and not line.startswith(("%","#"))]
        if not names or len(set(names)) != len(names):
            raise Problem("映像中的資料庫更新清單有誤。")
        return set(names)

    def applied_migrations(self):
        def query(sql):
            return self.dbexec("psql","-v","ON_ERROR_STOP=1","-U",USER,"-d",self.db,"-Atqc",sql,
                               what="確認資料表更新").stdout.strip()
        tracked = query("SELECT to_regclass('public.arkham_schema_migrations') IS NOT NULL")
        if tracked == b"f":
            return set()
        if tracked != b"t":
            raise Problem("無法辨識資料庫更新紀錄。")
        return set(query("SELECT name FROM public.arkham_schema_migrations").decode("utf-8").splitlines())

    def start(self):
        self.translation = None
        self.note("正在啟動資料庫與繁中遊戲服務。")
        expected = self.migration_plan()
        retired = RETIRED_MIGRATIONS - expected
        self.compose("up","-d","--pull","never","--wait","db",timeout=300,what="啟動資料庫")
        if self.applied_migrations() - retired - expected:
            raise Problem("存檔含有這個遊戲版本無法使用的資料庫更新。請選用相符或更新的原始碼。")
        # If nginx outlived an unhealthy back end, restart only the web
        # container. Never recreate the database as part of this recovery.
        running = self.compose("ps","--status","running","-q","web",what="檢查現有遊戲服務")
        if running.stdout.strip() and not self.ready():
            self.compose("stop","web",what="停止未回應的網頁服務")
        self.compose("up","-d","--pull","never","web",timeout=300,what="啟動遊戲與資料庫")
        self.note("正在檢查網頁、繁中卡表、遊戲 API 與資料庫。")
        for _ in range(80):
            try:
                if self.ready():
                    home = rpc(self.port, "/", timeout=6)
                    if b"<html" in home.lower():
                        break
            except Problem:
                pass
            time.sleep(1.5)
        else:
            raise Problem("網頁或規則引擎未能就緒。請在 Docker Desktop 裡查看 web 和 migrate 記錄。")
        if self.applied_migrations() - retired != expected:
            raise Problem("資料庫更新與映像的清單不符，請查看 migrate 記錄。")
        self.translation = language_report(self.port)
        if not self.build.source_key:
            self.worktree_build.unlink(missing_ok=True)
        self.note("已核對繁中遊戲版本和核心至第四循環的卡號。")

    def stop(self):
        if self.test:
            if not re.fullmatch(r"ahtest[0-9a-f]{12}", self.project):
                raise Problem("測試服務名稱不符，已停止清理。")
            self.compose("down","--timeout","15",what="關閉獨立測試環境",timeout=90)
        else:
            self.compose("stop","--timeout","45",what="停止本機遊戲服務",timeout=140)

    def ready(self, *, any_schema=False):
        return ready(self.port, None if any_schema else self.build.schema)

    def online(self, *, any_schema=False):
        return self.ready(any_schema=any_schema) and bool(
            self.compose("ps","--status","running","-q","web",timeout=15).stdout.strip())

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
        tmp.build = live.build
        tmp.images = live.images.copy()
        tmp.engine()
        try:
            tmp.start()
            return check(tmp)
        finally:
            tmp.stop()
