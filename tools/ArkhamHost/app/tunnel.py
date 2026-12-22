"""Email-protected, ephemeral Quick Tunnel. No public or unauthenticated fallback."""
from __future__ import annotations
import ctypes
import http.client
import os
from pathlib import Path
import queue
import re
import socket
import subprocess
import threading
import time
import urllib.request
from urllib.parse import urlsplit

from stack import Problem, atomic, clean_env, sha256

VERSION = "2026.12.2"
BINARIES = {
    "nt":("cloudflared-windows-amd64.exe","6957105acaf646bd45a85f651057bde93738a7124dc41d6324f8abfe530a7264"),
    "posix":("cloudflared-linux-amd64","758796d8fdea3c095a6899865e50a7a80b99d12d63a6e0e881ac14dcb1da51c2"),
}
EMAIL = re.compile(r"[a-z0-9_%'+\-]+(?:\.[a-z0-9_%'+\-]+)*@(?:[a-z0-9](?:[a-z0-9\-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}")
TUNNEL = re.compile(r"https://([a-z0-9][a-z0-9\-]{0,61}[a-z0-9])\.trycloudflare\.com\b")
CREATION_FLAGS = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def recipients(raw):
    if not isinstance(raw,str) or len(raw) > 1400:
        raise Problem("請輸入完整的電子郵件地址。")
    addresses = list(dict.fromkeys(item.lower() for item in re.split(r"[\s,;，；、]+", raw.strip()) if item))
    if not 1 <= len(addresses) <= 4 or not all(
            len(a)<=254 and len(a.partition("@")[0])<=64 and not a.startswith("-") and EMAIL.fullmatch(a)
            for a in addresses):
        raise Problem("請填一至四個完整的電子郵件地址，以逗號或換行分隔。請勿使用萬用字元。")
    return addresses


def get_binary(root, note):
    name, digest = BINARIES[os.name]
    folder = Path(root) / "bin" / VERSION
    folder.mkdir(parents=True,exist_ok=True)
    path = folder / name
    if not path.is_file() or sha256(path) != digest:
        note("正在從 Cloudflare 的 GitHub 發行頁下載連線工具並核對 SHA-256。")
        url = f"https://github.com/cloudflare/cloudflared/releases/download/{VERSION}/{name}"
        part = path.with_suffix(".partial")
        try:
            with urllib.request.urlopen(url,timeout=65) as r, part.open("wb") as f:
                if urlsplit(r.url).scheme != "https":
                    raise Problem("連線工具下載網址有誤。")
                while chunk := r.read(1024 * 512):
                    f.write(chunk)
                    if f.tell() > 128*1024**2:
                        raise Problem("下載檔案大小異常，已停止。")
            if sha256(part) != digest:
                raise Problem("連線工具的檔案雜湊不符，已停止，未開放外部連線。")
            part.chmod(0o700)
            part.replace(path)
        except OSError as e:
            raise Problem("下載連線工具失敗。請確認 GitHub Releases 可正常存取，再按「開放邀請」。") from e
        finally:
            part.unlink(missing_ok=True)
    return path


# Do not leave a background public route on Windows if the host closes the console.
def bind_to_windows_job(proc):
    if os.name != "nt":
        return None
    from ctypes import wintypes as w
    class Limits(ctypes.Structure):
        _fields_ = [("process",ctypes.c_int64),("job",ctypes.c_int64),("flags",w.DWORD),
                    ("min",ctypes.c_size_t),("max",ctypes.c_size_t),("active",w.DWORD),
                    ("affinity",ctypes.c_size_t),("priority",w.DWORD),("scheduling",w.DWORD)]
    class Extended(ctypes.Structure):
        _fields_ = [("basic",Limits),("io",ctypes.c_uint64*6),("sizes",ctypes.c_size_t*4)]
    kernel = ctypes.WinDLL("kernel32",use_last_error=True)
    kernel.CreateJobObjectW.argtypes = [w.LPVOID,w.LPCWSTR]
    kernel.CreateJobObjectW.restype = w.HANDLE
    kernel.SetInformationJobObject.argtypes = [w.HANDLE,ctypes.c_int,w.LPVOID,w.DWORD]
    kernel.AssignProcessToJobObject.argtypes = [w.HANDLE,w.HANDLE]
    kernel.CloseHandle.argtypes = [w.HANDLE]
    job = kernel.CreateJobObjectW(None,None)
    if not job:
        raise ctypes.WinError(ctypes.get_last_error())
    info = Extended()
    info.basic.flags = 0x2000  # JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE
    if not (kernel.SetInformationJobObject(job,9,ctypes.byref(info),ctypes.sizeof(info))
            and kernel.AssignProcessToJobObject(job,int(proc._handle))):
        error = ctypes.get_last_error()
        kernel.CloseHandle(job)
        raise ctypes.WinError(error)
    return lambda: kernel.CloseHandle(job)


def check_gate(public):
    if not TUNNEL.fullmatch(public):
        raise Problem("暫時網址有誤。")
    conn = http.client.HTTPSConnection(urlsplit(public).hostname,timeout=6)
    try:
        conn.request("GET", "/api/v1/capabilities", headers={"Cache-Control":"no-store"})
        result = conn.getresponse()
        if result.status == 200:
            raise Problem("未登入就能讀取遊戲資料，已立即停止分享。")
        location = urlsplit(result.getheader("Location",""))
        return (result.status == 302 and location.scheme=="https" and
                location.netloc=="login.trycloudflare.com" and location.path=="/authorize")
    except (OSError,http.client.HTTPException):
        return False
    finally:
        conn.close()


class Tunnel:
    def __init__(self):
        self.proc = self.release = None
        self.public = ""
        self.count = 0
        self.lock = threading.RLock()

    def close(self):
        with self.lock:
            self.public = ""
            self.count = 0
            if self.proc:
                if self.proc.poll() is None:
                    self.proc.terminate()
                    try:
                        self.proc.wait(4)
                    except subprocess.TimeoutExpired:
                        self.proc.kill()
                        self.proc.wait(5)
                if self.release:
                    self.release()
                    self.release = None
                self.proc = None

    def current(self):
        with self.lock:
            if self.public and self.proc and self.proc.poll() is not None:
                self.close()
                return None
            return self.public

    def start(self,stack,addresses):
        self.close()
        if not addresses or recipients(",".join(addresses)) != addresses:
            raise Problem("請填寫邀請名單。")
        if not stack.online():
            raise Problem("本機服務未就緒，沒有開放外部連線。")
        binary = get_binary(stack.root,stack.note)
        cfg = stack.cdir / "quick.yml"
        atomic(cfg,"{}\n")
        stack.note("正在建立限指定信箱的臨時連線。")
        args = [str(binary),"tunnel","--config",str(cfg),"--no-autoupdate","--metrics","127.0.0.1:0",
                "--url",stack.url]
        for a in addresses:
            args += ["--allowed-mail",a]
        records = queue.Queue(maxsize=512)
        try:
            with self.lock:
                p = self.proc = subprocess.Popen(args, cwd=stack.root, env=clean_env(),
                    stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    creationflags=CREATION_FLAGS, text=True, encoding="utf-8", errors="replace")
                self.release = bind_to_windows_job(p)
            def reader():
                with p.stdout:
                    for line in p.stdout:
                        try:
                            records.put_nowait(line.strip())
                        except queue.Full:
                            pass
            threading.Thread(target=reader,daemon=True).start()
            public = ""
            flags = set()
            deadline = time.monotonic() + 80
            while time.monotonic() < deadline and p.poll() is None:
                try:
                    line = records.get(timeout=.4)
                except queue.Empty:
                    continue
                if "Your quick Tunnel has been created!" in line:
                    raise Problem("連線工具沒有啟用信箱驗證，已立即關閉。")
                if "Your protected quick Tunnel has been created!" in line:
                    flags.add("protected")
                if "Authentication: One-Time PIN" in line:
                    flags.add("otp")
                if re.search(r"Allowed recipients:\s*"+str(len(addresses))+r" address(?:es)?\s*(?:\||$)",line):
                    flags.add("recipients")
                if "Local origin: " + stack.url in line:
                    flags.add("origin")
                if "Registered tunnel connection" in line:
                    flags.add("connected")
                found = TUNNEL.search(line)
                if found and found[1] not in ("api","login","www"):
                    public = found.group()
                if public and len(flags)==5:
                    break
            if not public or len(flags)!=5 or p.poll() is not None:
                raise Problem("沒有建立已驗證的連線。請檢查 Cloudflare 連線與網路限制，稍後重試。")
            stack.note("正在從外部網址確認，未驗證的訪客只會看到 Cloudflare 登入頁。")
            for _ in range(15):
                if p.poll() is not None:
                    break
                if check_gate(public):
                    with self.lock:
                        if self.proc is p and p.poll() is None:
                            self.public = public
                            self.count = len(addresses)
                            return
                    break
                time.sleep(1.5)
            raise Problem("無法確認外部網址的登入保護，已關閉分享。本機遊戲可繼續使用。")
        except Exception:
            self.close()
            raise
