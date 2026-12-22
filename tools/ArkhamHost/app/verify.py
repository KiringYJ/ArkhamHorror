"""Exercise registration, join, room reads and real WebSocket upgrades on a throwaway stack."""
from __future__ import annotations
from contextlib import ExitStack, contextmanager
import base64
import json
from pathlib import Path
import time
import hashlib
from http.client import HTTPResponse
import os
import re
import secrets
import socket
from urllib.parse import quote
from uuid import UUID

from stack import Problem, rpc

WS_MAGIC = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


def core_code(value, stage):
    """Only the three bundled Core decks. Preserve leading zeroes.

    contracts/fixtures/decks.json accepts 01001 and serializes c01001.
    The same CardCode convention applies to the keys of slots.
    """
    if not isinstance(value, str) or re.fullmatch(r"c?[0-9]{5}", value) is None:
        raise Problem(f"{stage}的核心牌組缺少卡號或格式有誤。")
    return value.removeprefix("c")


def core_slots(slots, stage):
    if not isinstance(slots, dict) or not slots:
        raise Problem(f"{stage}未讀到牌組清單。")
    result = {}
    for key, count in slots.items():
        code = core_code(key, stage)
        if code in result or type(count) is not int or count < 1:
            raise Problem(f"{stage}的卡號 {code} 重複或張數有誤。")
        result[code] = count
    return result


def check_deck(item, deck, stage, saved_id=None):
    """Compare API data without changing it or the JSON submitted to the game."""
    if not isinstance(item, dict) or not isinstance(item.get("list"), dict):
        raise Problem(f"{stage}未讀到已儲存的牌組。")
    expected = core_code(deck.get("investigator_code"), "試玩檔案")
    actual = core_code(item["list"].get("investigator_code"), stage)
    if actual != expected:
        raise Problem(f"{stage}調查員代碼不符。預期 {expected}，實際 {actual}。")
    if core_slots(item["list"].get("slots"),stage) != core_slots(deck.get("slots"),"試玩檔案"):
        raise Problem(f"{stage}調查員 {expected} 的牌組卡號或張數不符。")
    try:
        deck_id = str(UUID(item["id"]))
    except (KeyError, TypeError, ValueError, AttributeError) as e:
        raise Problem(f"{stage}無法辨識調查員 {expected} 的牌組識別碼。") from e
    if saved_id is not None and deck_id != saved_id:
        raise Problem(f"{stage}調查員 {expected} 的牌組識別碼已改變。")
    return deck_id


@contextmanager
def handshake(port, game_id, token):
    key = base64.b64encode(os.urandom(16)).decode("ascii")
    resource = "/api/v1/arkham/games/" + str(UUID(game_id)) + "?token=" + quote(token, safe="")
    host = f"127.0.0.1:{port}"
    request = (f"GET {resource} HTTP/1.1\r\nHost: {host}\r\nOrigin: http://{host}\r\n"
               "Upgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\n"
               f"Sec-WebSocket-Key: {key}\r\n\r\n")
    with socket.create_connection(("127.0.0.1",port), timeout=12) as sock:
        sock.sendall(request.encode("ascii"))
        res = HTTPResponse(sock)
        try:
            res.begin()
            expected = base64.b64encode(hashlib.sha1((key + WS_MAGIC).encode(),usedforsecurity=False).digest()).decode()
            if (res.status != 101 or res.getheader("Upgrade","").lower() != "websocket"
                    or res.getheader("Sec-WebSocket-Accept") != expected):
                raise Problem(f"WebSocket 交握失敗（HTTP {res.status}）。")
            yield sock
        finally:
            res.close()


def exercise(temp):
    if not temp.test or not temp.project.startswith("ahtest"):
        raise Problem("限用獨立測試服務。")
    def call(path, method="GET", data=None, token=None):
        return rpc(temp.port, "/api/v1/"+path, method, data, token, timeout=45)
    temp.note("測試 1／6　建立三組臨時帳號。")
    tokens = []
    for _ in range(3):
        user = "trial" + secrets.token_hex(5)
        reg = {"username":user, "email":user+"@example.com", "password":secrets.token_hex(16)}
        token = call("register","POST",reg)["token"]
        call("whoami",token=token)
        tokens.append(token)
    temp.note("測試 2／6　建立三人房間，讓兩位玩家分別加入。")
    game = call("arkham/games","POST",{
        "deckIds":[None]*4, "playerCount":3, "campaignId":"01", "scenarioId":None,
        "difficulty":"Standard", "campaignName":"Room check", "multiplayerVariant":"WithFriends",
        "includeTarotReadings":False, "options":[], "ultimatumsAndBoons":[],
        "achievementsEnabled":False, "allowSpectators":False
    }, tokens[0])
    gid = str(UUID(game["id"]))
    path = "arkham/games/" + gid
    if game["gameState"]["tag"] != "IsPending":
        raise Problem("測試房間沒有進入等待狀態。")
    for token in tokens[1:]:
        if call(path+"/join",token=token)["id"] != gid or call(path+"/join","PUT",token=token)["id"] != gid:
            raise Problem("測試玩家未能加入同一桌。")
    def read_seats():
        players = []
        for token in tokens:
            data = call(path,token=token)
            if (data["game"]["id"] != gid or not data.get("playerId")
                or data["game"]["gameState"]["tag"] == "IsPending"):
                raise Problem("三人房的座位或等待狀態有誤。")
            players.append(data["playerId"])
        if len(set(players)) != 3:
            raise Problem("三位測試玩家沒有各自的座位。")
        return players
    seats = read_seats()
    temp.note("測試 3／6　同時檢查三個玩家的 WebSocket 交握。")
    with ExitStack() as resources:
        for token in tokens:
            resources.enter_context(handshake(temp.port,gid,token))
        if seats != read_seats():
            raise Problem("連線後玩家座位改變。")
    temp.note("測試 4／6　各自驗證並儲存一副核心試玩牌組。")
    identifiers = []
    for token, name in zip(tokens, ("roland", "daisy", "wendy")):
        deck = json.loads((Path(__file__).parent/"native"/"try-decks"/(name+".json")).read_text("utf-8"))
        call("arkham/decks/validate","POST",deck,token)
        item = call("arkham/decks","POST",{"deckId":deck["id"], "deckName":deck["name"],
            "deckList":deck, "deckUrl":None,"deckOverlay":None},token)
        deckid = check_deck(item, deck, "匯入後")
        identifiers.append((deckid,deck))
    if len({key for key, _ in identifiers}) != 3:
        raise Problem("三位玩家取得重複的牌組識別碼。")
    temp.note("測試 5／6　三人選取牌組，檢查核心戰役是否開始。")
    def step():
        return call(path+"/step",token=tokens[0])["step"]
    initial_step = step()
    for token,seat,(deckid,_) in zip(tokens,seats,identifiers):
        call(path,"PUT",{"tag":"DeckAnswer","playerId":seat,"deckId":deckid,"overlay":None},token)
    def active():
        g = call(path,token=tokens[0])["game"]
        return g["gameState"]["tag"] == "IsActive"
    for _ in range(20):
        if step() > initial_step and active():
            break
        time.sleep(.5)
    else:
        raise Problem("座位和牌組已建立，但沒有確認核心戰役開始。請查看遊戲服務紀錄。")
    saved_step = step()
    temp.note("測試 6／6　備份並還原，核對三副牌組、座位與戰役進度。")
    dump = temp.backup()
    initial = temp.db
    temp.restore(dump)
    if temp.db == initial or read_seats() != seats:
        raise Problem("切換到還原備份後，三位玩家的座位不符。")
    if not active() or step() != saved_step:
        raise Problem("還原後的戰役狀態或進度有異。")
    for token,(deckid,deck) in zip(tokens,identifiers):
        item = call("arkham/decks/"+deckid,token=token)
        check_deck(item, deck, "還原後", saved_id=deckid)
    return "本機三人自測通過。已檢查入座、WebSocket、匯入牌組與開始核心戰役。還原後三個座位、調查員、牌組內容及進度相符。"
