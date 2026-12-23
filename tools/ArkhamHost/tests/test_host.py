"""Offline contract tests. No network outside loopback, no Docker or game files required."""
from __future__ import annotations

import base64
from copy import deepcopy
from contextlib import contextmanager
import hashlib
import http.client
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import StringIO
import json
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import threading
import time
import unittest
from unittest.mock import Mock, patch
from uuid import uuid4

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"app"))
import host
import stack
import tunnel
import verify
from stack import Stack, Problem


class Setup(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.notes = []
        self.s = Stack(self.root, self.notes.append)

    def test_persistence_no_plain_keys_in_ui(self):
        t = Stack(self.root,self.notes.append)
        self.assertEqual((t.port,t.project,t.jwt),(self.s.port,self.s.project,self.s.jwt))
        for secret in (t.jwt,t.password.read_text()):
            self.assertNotIn(secret,json.dumps(host.Room(self.root).state()))
        self.assertEqual(len(t.jwt),96)
        self.assertRegex(t.password.read_text(),r"^[a-f0-9]{64}$")
        t.password.unlink()
        with self.assertRaises(Problem): Stack(self.root,self.notes.append)
        self.assertFalse(t.password.exists())

    def test_separate_trial(self):
        s=self.s
        t=Stack(self.root/"test",self.notes.append,test=True)
        self.assertTrue(t.project.startswith("ahtest"))
        for key in ("jwt","password","project","img","dumps"):
            self.assertNotEqual(getattr(s,key),getattr(t,key))
        with self.assertRaises(Problem):verify.exercise(s)
        with patch.object(t,"compose") as run:
            t.stop()
            self.assertEqual(run.call_args.args[0],"down")
            t.project=s.project
            with self.assertRaises(Problem): t.stop()
            self.assertEqual(run.call_count,1)
        with patch.object(s,"compose") as run:
            s.stop()
            self.assertEqual(run.call_args.args[0],"stop")
            self.assertNotIn("-v",run.call_args.args)

    def test_docker_contract(self):
        s=self.s
        calls=[]
        def run(args,**kw):
            calls.append(args)
            if "context" in args:
                data=b"npipe:////./pipe/dockerDesktopLinuxEngine"
            elif "info" in args: data=b"linux/x86_64"
            elif "io.arkhamhost.translation" in " ".join(args):data=stack.frontend_identity(stack.IMAGES["web"]).encode()
            elif "image" in args and "index" in " ".join(args):data=(stack.REV+"|"+stack.SCHEMA+"\n").encode()
            else:data=b"id"
            return subprocess.CompletedProcess(args,0,data,b"")
        with patch("stack.docker_path",return_value="docker"),patch("stack.subprocess.run",side_effect=run):
            with patch.dict("os.environ",{"DOCKER_HOST":"","DOCKER_CONTEXT":""}):
                s.prepare()
            with patch.dict("os.environ",{"DOCKER_HOST":"ssh://remote","DOCKER_CONTEXT":""}):
                with self.assertRaises(Problem):s.engine()
        self.assertFalse(any("pull" in cmd for cmd in calls))
        self.assertIn("live.yaml"," ".join(" ".join(a) for a in calls))
        self.assertNotEqual(stack.IMAGES["web"], stack.IMAGES["migrate"])
        for image in stack.IMAGES.values():
            self.assertRegex(image,r"^ghcr\.io/kiringyj/arkham-horror@sha256:[0-9a-f]{64}$")
        self.assertIn("KiringYJ/ArkhamHorror.git#"+stack.REV,stack.SOURCE)
        self.assertNotIn(s.jwt,str(calls))
        self.assertNotIn(s.password.read_text(),str(calls))

    def test_reconnect_keeps_active_translation(self):
        tag="arkham-room-tw:"+"a"*24
        result=Mock(stdout=(tag+"\n").encode())
        with patch.object(self.s,"compose",return_value=Mock(stdout=b"abcdef012345")), \
             patch.object(self.s,"run",return_value=result),patch.object(self.s,"verify") as verify_image, \
             patch.object(stack,"language_report",return_value={"total":5929}):
            self.s.reconnect_frontend()
            verify_image.assert_called_once_with(tag)
            self.assertEqual(self.s.env()["AH_WEB"],tag)
            self.assertEqual(self.s.translation["total"],5929)
            result.stdout=b"old-image"
            with self.assertRaises(Problem):self.s.reconnect_frontend()

    def test_localized_build_is_bound_to_own_inputs(self):
        s=self.s
        base=stack.IMAGES["web"]
        key=stack.frontend_identity(base)
        self.assertNotEqual(key,stack.frontend_identity("other"))
        with patch.object(s,"present",return_value=False),patch.object(s,"verify"), \
             patch.object(s,"run",return_value=Mock(stdout=key.encode())) as docker:
            s.build_frontend()
            cmd=docker.call_args_list[0].args
            self.assertIn("game-source="+stack.SOURCE,cmd)
            self.assertIn("GAME="+base,cmd)
            self.assertEqual(cmd[-1],str(stack.APP/"native"))
            self.assertEqual(s.images["web"],"arkham-room-tw:"+key[:24])
            self.assertNotIn("git apply",(stack.APP/"native"/"Dockerfile").read_text())

    def test_missing_and_mismatch(self):
        s=self.s
        with patch.object(s,"run",return_value=subprocess.CompletedProcess([],0,b"wrong|0.1.65",b"")):
            with self.assertRaises(Problem):s.verify("test")
        with patch.object(s,"engine"),patch.object(s,"pull",side_effect=[None,Problem("denied")]):
            with self.assertRaises(stack.NeedBuild):s.prepare()

    def test_email_list(self):
        self.assertEqual(tunnel.recipients("A+b@example.com， C@EXAMPLE.net\na+b@EXAMPLE.com"),
                         ["a+b@example.com","c@example.net"])
        for item in ["", " ", "*@domain.test", "a@domain.test --config", "b@@example.org",
                     "1@a.io 2@a.io 3@a.io 4@a.io 5@a.io", "a@x", "a.@example.com","-x@a.io"]:
            with self.subTest(item=item),self.assertRaises(Problem):
                tunnel.recipients(item)

    def test_private_gate(self):
        target="https://room-sample.trycloudflare.com"
        with patch("tunnel.http.client.HTTPSConnection") as https:
            response=https.return_value.getresponse.return_value
            response.status=302
            response.getheader.return_value="https://login.trycloudflare.com/authorize?state=example"
            self.assertTrue(tunnel.check_gate(target))
            response.getheader.return_value="https://login.trycloudflare.com.not-valid.test/authorize"
            self.assertFalse(tunnel.check_gate(target))
            response.status=200
            with self.assertRaises(Problem):tunnel.check_gate(target)
            with self.assertRaises(Problem):tunnel.check_gate("https://example.org")
            self.assertEqual(https.call_count,3)

    def test_tunnel_handshake(self):
        t=tunnel.Tunnel()
        p=Mock()
        p.poll.return_value=None
        p.stdout=StringIO("\n".join([
          "INF | Your protected quick Tunnel has been created! Visit it at (it may take some time to be reachable): |",
          "INF | https://private-test.trycloudflare.com  |","INF | Authentication: One-Time PIN (using Cloudflare Access) |",
          "INF | Allowed recipients: 2 addresses       |",f"INF | Local origin: {self.s.url}    |",
          "INF Registered tunnel connection connIndex=0"]))
        with patch.object(self.s,"online",return_value=True),patch("tunnel.get_binary",return_value="cloudflared"),\
          patch("tunnel.subprocess.Popen",return_value=p) as invoke,patch("tunnel.check_gate",return_value=True),\
          patch("tunnel.bind_to_windows_job",return_value=None):
            t.start(self.s,["a@example.test","b@example.test"])
            self.assertEqual(t.current(),"https://private-test.trycloudflare.com")
            self.assertEqual(invoke.call_args.args[0].count("--allowed-mail"),2)
            self.assertIn(self.s.url,invoke.call_args.args[0])
            self.assertNotIn("a@example.test",str(self.notes))
            t.close()
            p.terminate.assert_called_once()
            self.assertFalse(t.current())
            p.stdout=StringIO("INF | Your quick Tunnel has been created! Visit it at  |\n")
            with self.assertRaises(Problem):
                t.start(self.s,["a@example.test"])
            self.assertFalse(t.current())
            self.assertEqual(p.terminate.call_count,2)

    def test_backup_rollback(self):
        s=self.s
        def dbexec(*args,**kw):
            if args[0]=="pg_dump":
                kw["stdout"].write(b"PGDMP\x00\xfa\x1a\r\n\xff")
            elif args[0]=="pg_restore":
                self.assertEqual(kw["stdin"].read(),b"PGDMP\x00\xfa\x1a\r\n\xff")
            return subprocess.CompletedProcess([],0,b"arkham_games arkham_players arkham_schema_migrations",b"")
        with patch.object(s,"dbexec",side_effect=dbexec),patch.object(s,"compose"),patch.object(s,"start") as start:
            name=s.backup()
            self.assertIn(name,s.list_dumps())
            with self.assertRaises(Problem):s.restore("../"+name)
            start.side_effect=[Problem("restart"),None]
            with self.assertRaises(Problem):s.restore(name)
            self.assertEqual(s.db,stack.BASE)
            self.assertEqual(Stack(self.root,None).db,stack.BASE)
            start.side_effect=None
            s.restore(name)
            self.assertTrue(s.db.startswith("restore_"))
            self.assertEqual(Stack(self.root,None).db,s.db)
            (s.dumps/name).write_bytes(b"changed")
            with self.assertRaises(Problem):s.restore(name)
            self.assertEqual(len(s.list_dumps()),3)

    def test_backup_rejects_missing_tables(self):
        s=self.s
        def fake(*args,**options):
            if "stdout" in options:options["stdout"].write(b"PGDMP")
            return subprocess.CompletedProcess([],0,b"wrong",b"")
        with patch.object(s,"dbexec",side_effect=fake),self.assertRaises(Problem):s.backup()
        self.assertEqual(list(s.dumps.iterdir()),[])

    def test_actual_controller_http(self):
        room=host.Room(self.root)
        with host.Controller(room) as ctrl:
            threading.Thread(target=ctrl.serve_forever,daemon=True).start()
            def req(path,method="GET",key=None,origin=None,body=None,otherhost=None):
                conn=http.client.HTTPConnection("127.0.0.1",ctrl.server_port,timeout=3)
                hdr={"Content-Type":"application/json"}
                if origin: hdr["Origin"]=origin
                if key:hdr["X-Host-Key"]=key
                if otherhost:hdr["Host"]=otherhost
                conn.request(method,path,json.dumps(body) if body else None,hdr)
                res=conn.getresponse()
                data=res.read()
                conn.close()
                return res.status,data
            try:
                for path in host.STATIC:
                    code,raw=req(path)
                    self.assertEqual(code,200)
                    self.assertNotIn(ctrl.key.encode(),raw)
                self.assertEqual(req("/state")[0],403)
                self.assertEqual(req("/state",key="bad")[0],403)
                self.assertEqual(req("/state",key=ctrl.key,otherhost="host.example")[0],403)
                self.assertEqual(req("/state",key=ctrl.key)[0],200)
                self.assertEqual(req("/../config/db.txt")[0],404)
                self.assertEqual(req("/action","POST",ctrl.key,"https://example.net",{"action":"start"})[0],403)
                self.assertEqual(req("/action","POST",ctrl.key,ctrl.origin,{"action":"share"})[0],409)
                with patch.object(room.stack,"prepare",side_effect=Problem("mock status")):
                    self.assertEqual(req("/action","POST",ctrl.key,ctrl.origin,{"action":"start"})[0],202)
                    for i in range(100):
                        if not room.busy:break
                        time.sleep(.02)
                    self.assertIn("mock status",room.state()["error"])
            finally:
                ctrl.shutdown()


class CoreDeckCheck(unittest.TestCase):
    def setUp(self):
        self.original={"investigator_code":"01001","slots":{"01016":2,"c01018":1}}
        self.key=str(uuid4())
        self.saved={"id":self.key,"list":{"investigator_code":"c01001","slots":{"c01016":2,"c01018":1}}}

    def test_prefixed_api_codes_and_plain_file_codes(self):
        before=deepcopy((self.saved,self.original))
        self.assertEqual(verify.check_deck(self.saved,self.original,"after import"),self.key)
        self.assertEqual(verify.check_deck(self.saved,self.original,"after restore",self.key),self.key)
        self.assertEqual((self.saved,self.original),before)
        self.saved["list"]=self.original
        self.assertEqual(verify.check_deck(self.saved,self.original,"after import"),self.key)

    def test_detect_wrong_investigator_during_import_and_restore(self):
        for stage in ("after import","after restore"):
            self.saved["list"]["investigator_code"]="c01002"
            with self.assertRaisesRegex(Problem,stage+".*01001.*01002"):
                verify.check_deck(self.saved,self.original,stage,self.key)

    def test_reject_broken_or_ambiguous_codes(self):
        for code in (None,1001,"0101","c1001","cc01001","01001b","01001 ","C01001","０１００１"):
            with self.subTest(code=code),self.assertRaises(Problem):
                self.saved["list"]["investigator_code"]=code
                verify.check_deck(self.saved,self.original,"after import")

    def test_reject_incomplete_or_changed_card_list(self):
        for slots in (None,{},{"01016":2},{"c01016":1,"c01018":1},
                      {"01016":2,"01018":True},{"c01016":2,"01016":2,"01018":1},
                      {"c01016":2,"01019":1}):
            with self.subTest(slots=slots),self.assertRaises(Problem):
                self.saved["list"]["slots"]=slots
                verify.check_deck(self.saved,self.original,"after restore",self.key)

    def test_reject_changed_deck_reference(self):
        with self.assertRaisesRegex(Problem,"識別碼"):
            verify.check_deck(self.saved,self.original,"after restore",str(uuid4()))
        for missing in (None,{},{"list":None},{"list":{}},{"list":self.original}):
            with self.subTest(missing=missing),self.assertRaises(Problem):
                verify.check_deck(missing,self.original,"after import")


class Fixture(BaseHTTPRequestHandler):
    """Only mimics the wire contract needed by the preflight, never a game engine."""
    def log_message(self,*a):pass

    def reply(self,obj):
        raw=json.dumps(obj).encode()
        self.send_response(200)
        self.send_header("Content-Length",str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_POST(self):
        data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.path=="/api/v1/register":return self.reply({"token":str(uuid4())})
        if self.path.endswith("/decks/validate"):
            assert sum(data["slots"].values())==33 and len(data["slots"])==18
            return self.reply([])
        if self.path.endswith("/decks"):
            key=str(uuid4())
            # Match the fork's contracts/fixtures/decks.json and CardCode.hs.
            deck=data["deckList"]
            result={**deck, "investigator_code":"c"+deck["investigator_code"],
                    "slots":{"c"+code:count for code,count in deck["slots"].items()},
                    "sideSlots":{}}
            self.server.decks[key]={"id":key,"list":result}
            return self.reply(self.server.decks[key])
        assert data["playerCount"]==3 and data["multiplayerVariant"]=="WithFriends"
        return self.reply({"id":self.server.gid,"gameState":{"tag":"IsPending"}})

    def do_PUT(self):
        if not self.path.endswith("/join"):
            data=json.loads(self.rfile.read(int(self.headers['Content-Length'])))
            assert data["tag"]=="DeckAnswer" and data["deckId"] in self.server.decks
            assert data["playerId"]==self.headers["Authorization"][6:]
            self.server.chosen.add(data["playerId"])
            return self.reply([])
        self.reply({"id":self.server.gid})

    def do_GET(self):
        if self.headers.get('Upgrade')=='websocket':
            value=self.headers['Sec-WebSocket-Key']+verify.WS_MAGIC
            self.send_response_only(101)
            self.send_header("Upgrade","websocket")
            self.send_header("Connection","Upgrade")
            self.send_header("Sec-WebSocket-Accept",base64.b64encode(hashlib.sha1(value.encode()).digest()).decode())
            self.end_headers()
            self.server.count+=1
            self.connection.settimeout(2)
            try:self.connection.recv(1)
            except OSError:pass
        elif self.path.endswith("/step"):self.reply({"step":len(self.server.chosen)})
        elif "/decks/" in self.path:
            key=self.path.rsplit("/",1)[-1]
            self.server.reloaded.add(key)
            self.reply(self.server.decks[key])
        elif self.path.endswith("join"):self.reply({"id":self.server.gid})
        elif self.path.endswith("whoami"):self.reply({})
        else:self.reply({"game":{"id":self.server.gid,"gameState":{"tag":"IsActive" if len(self.server.chosen)==3 else "IsChooseDecks"}},
                         "playerId": self.headers["Authorization"][6:]})


class Protocol(unittest.TestCase):
    def test_three_client_checker(self):
        with ThreadingHTTPServer(("127.0.0.1",0),Fixture) as server:
            server.gid=str(uuid4())
            server.decks={}
            server.chosen=set()
            server.reloaded=set()
            server.count=0
            threading.Thread(target=server.serve_forever,daemon=True).start()
            try:
                tmp=Mock(test=True,project="ahtest0123456789ab",port=server.server_port,db="test")
                def restore(name):
                    self.assertEqual(name,"trial.dump")
                    server.decks=deepcopy(server.snapshot)
                    tmp.db="test2"
                def backup():
                    server.snapshot=deepcopy(server.decks)
                    server.decks.clear()
                    return "trial.dump"
                tmp.backup.side_effect=backup
                tmp.restore.side_effect=restore
                self.assertIn("通過",verify.exercise(tmp))
                self.assertEqual(server.count,3)
                self.assertEqual(len(server.chosen),3)
                self.assertEqual({x["list"]["investigator_code"] for x in server.decks.values()},{"c01001","c01002","c01005"})
                self.assertEqual(server.reloaded,set(server.decks))
                tmp.backup.assert_called_once_with()
                tmp.restore.assert_called_once_with("trial.dump")
            finally:server.shutdown()


if __name__=="__main__":unittest.main()
