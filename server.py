#!/usr/bin/env python3
"""
Phone Controller — turn a phone (iPhone or Android) into a tilt-steering game
controller for a Mac or Windows computer.

The phone opens a web page served by this script (over HTTPS, because phones
only give tilt data to secure pages). Tilt and button presses are sent back here
and turned into real keyboard presses, so any Steam game that works with a
keyboard will respond.

Mac: only Python's standard library plus macOS's own CoreGraphics (ctypes).
Windows: Python's standard library plus Windows' own SendInput (ctypes). If the
`openssl` command isn't installed, the `cryptography` package makes the
certificate instead (start-windows.bat installs it).

    python3 server.py              # normal use
    python3 server.py --dry-run    # log key presses instead of pressing them
    python3 server.py --port 9443
"""

import argparse
import asyncio
import base64
import ctypes
import ctypes.util
import hashlib
import json
import logging
import os
import secrets
import shutil
import socket
import ssl
import struct
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import urlsplit, parse_qs

IS_WINDOWS = sys.platform == "win32"
IS_MAC = sys.platform == "darwin"
HOST_OS = "win" if IS_WINDOWS else "mac" if IS_MAC else "other"
HERE = Path(__file__).resolve().parent
CERT_DIR = HERE / ".certs"
PAGE = HERE / "controller.html"
ICON = HERE / "icon.png"

# --- Steering feel (tweak these if steering feels off in a particular game) ---
PWM_PERIOD = 0.09     # seconds per pulse cycle for partial steering
PWM_MIN_ON = 0.022    # shortest key press in a pulse, so the game notices it
FULL_LOCK = 0.95      # above this tilt amount the key is simply held down
HOLD_THRESHOLD = 0.35 # "simple" steering mode: hold the key past this amount
CLIENT_TIMEOUT = 0.6  # release everything if the phone goes quiet this long
TICK = 0.004          # how often key states are updated (seconds)

# macOS virtual key codes (US layout positions)
KEYCODES = {
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
    "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
    "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26,
    "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38,
    "k": 40, "n": 45, "m": 46,
    "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39, ",": 43, ".": 47,
    "/": 44, "`": 50, "\\": 42,
    "return": 36, "tab": 48, "space": 49, "backspace": 51, "escape": 53,
    "left": 123, "right": 124, "down": 125, "up": 126,
    "shift": 56, "control": 59, "option": 58, "command": 55,
    "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
    "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
}
# Windows keyboard scan codes (set 1, US layout positions). Games read scan codes,
# so these work even in games that ignore ordinary "virtual key" presses.
# 0xE0xx marks an extended key. Option = Alt, Command = the Windows key.
WIN_SCANCODES = {
    "a": 0x1E, "b": 0x30, "c": 0x2E, "d": 0x20, "e": 0x12, "f": 0x21, "g": 0x22,
    "h": 0x23, "i": 0x17, "j": 0x24, "k": 0x25, "l": 0x26, "m": 0x32, "n": 0x31,
    "o": 0x18, "p": 0x19, "q": 0x10, "r": 0x13, "s": 0x1F, "t": 0x14, "u": 0x16,
    "v": 0x2F, "w": 0x11, "x": 0x2D, "y": 0x15, "z": 0x2C,
    "1": 0x02, "2": 0x03, "3": 0x04, "4": 0x05, "5": 0x06, "6": 0x07, "7": 0x08,
    "8": 0x09, "9": 0x0A, "0": 0x0B,
    "-": 0x0C, "=": 0x0D, "[": 0x1A, "]": 0x1B, ";": 0x27, "'": 0x28, "`": 0x29,
    "\\": 0x2B, ",": 0x33, ".": 0x34, "/": 0x35,
    "return": 0x1C, "tab": 0x0F, "space": 0x39, "backspace": 0x0E, "escape": 0x01,
    "left": 0xE04B, "right": 0xE04D, "up": 0xE048, "down": 0xE050,
    "shift": 0x2A, "control": 0x1D, "option": 0x38, "command": 0xE05B,
    "f1": 0x3B, "f2": 0x3C, "f3": 0x3D, "f4": 0x3E, "f5": 0x3F, "f6": 0x40,
    "f7": 0x41, "f8": 0x42, "f9": 0x43, "f10": 0x44, "f11": 0x57, "f12": 0x58,
}
MODIFIER_FLAGS = {
    "shift": 0x00020000, "control": 0x00040000,
    "option": 0x00080000, "command": 0x00100000,
}

log = logging.getLogger("controller")


# ----------------------------------------------------------------------------
# Keyboard output: CoreGraphics on Mac, SendInput on Windows (both via ctypes)
# ----------------------------------------------------------------------------

class DryRunKeyboard:
    def has_permission(self) -> bool:
        return True

    def press(self, name: str, down: bool):
        log.info("key %-9s %s", name, "DOWN" if down else "up")


def make_keyboard(dry_run: bool):
    if dry_run:
        return DryRunKeyboard()
    if IS_WINDOWS:
        return WindowsKeyboard()
    if IS_MAC:
        return Keyboard(False)
    sys.exit("This helper presses keys on macOS and Windows only. "
             "Use --dry-run to try it here anyway.")


class Keyboard:
    """macOS."""
    def __init__(self, dry_run: bool = False):
        self.dry_run = dry_run
        self.flags = 0
        if dry_run:
            return
        cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics")
                         or "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
        cf = ctypes.CDLL(ctypes.util.find_library("CoreFoundation")
                         or "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        cg.CGEventSourceCreate.restype = ctypes.c_void_p
        cg.CGEventSourceCreate.argtypes = [ctypes.c_int32]
        cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
        cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint16, ctypes.c_bool]
        cg.CGEventSetFlags.argtypes = [ctypes.c_void_p, ctypes.c_uint64]
        cg.CGEventSetType.argtypes = [ctypes.c_void_p, ctypes.c_uint32]
        cg.CGEventPost.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
        cf.CFRelease.argtypes = [ctypes.c_void_p]
        self.cg, self.cf = cg, cf
        self.source = cg.CGEventSourceCreate(1)  # kCGEventSourceStateHIDSystemState

    def has_permission(self) -> bool:
        if self.dry_run:
            return True
        try:
            self.cg.CGPreflightPostEventAccess.restype = ctypes.c_bool
            if self.cg.CGPreflightPostEventAccess():
                return True
            self.cg.CGRequestPostEventAccess.restype = ctypes.c_bool
            return bool(self.cg.CGRequestPostEventAccess())  # shows the macOS prompt
        except AttributeError:
            return True

    def press(self, name: str, down: bool):
        if self.dry_run:
            log.info("key %-9s %s", name, "DOWN" if down else "up")
            return
        code = KEYCODES[name]
        ev = self.cg.CGEventCreateKeyboardEvent(self.source, code, down)
        if not ev:
            return
        if name in MODIFIER_FLAGS:
            mask = MODIFIER_FLAGS[name]
            self.flags = (self.flags | mask) if down else (self.flags & ~mask)
            self.cg.CGEventSetType(ev, 12)  # kCGEventFlagsChanged
        self.cg.CGEventSetFlags(ev, self.flags)
        self.cg.CGEventPost(0, ev)  # kCGHIDEventTap
        self.cf.CFRelease(ev)


# Windows INPUT structures. Sizes are spelled out (not c_long etc.) so they match
# Windows exactly: sizeof(INPUT) is 40 on 64-bit Python, 28 on 32-bit.
class _KEYBDINPUT(ctypes.Structure):
    _fields_ = [("wVk", ctypes.c_uint16), ("wScan", ctypes.c_uint16),
                ("dwFlags", ctypes.c_uint32), ("time", ctypes.c_uint32),
                ("dwExtraInfo", ctypes.c_size_t)]


class _MOUSEINPUT(ctypes.Structure):
    _fields_ = [("dx", ctypes.c_int32), ("dy", ctypes.c_int32),
                ("mouseData", ctypes.c_uint32), ("dwFlags", ctypes.c_uint32),
                ("time", ctypes.c_uint32), ("dwExtraInfo", ctypes.c_size_t)]


class _HARDWAREINPUT(ctypes.Structure):
    _fields_ = [("uMsg", ctypes.c_uint32), ("wParamL", ctypes.c_uint16),
                ("wParamH", ctypes.c_uint16)]


class _INPUTUNION(ctypes.Union):
    _fields_ = [("ki", _KEYBDINPUT), ("mi", _MOUSEINPUT), ("hi", _HARDWAREINPUT)]


class _INPUT(ctypes.Structure):
    _fields_ = [("type", ctypes.c_uint32), ("u", _INPUTUNION)]


INPUT_KEYBOARD = 1
KEYEVENTF_EXTENDEDKEY = 0x0001
KEYEVENTF_KEYUP = 0x0002
KEYEVENTF_SCANCODE = 0x0008


def win_key_input(name: str, down: bool) -> _INPUT:
    code = WIN_SCANCODES[name]
    flags = KEYEVENTF_SCANCODE | (0 if down else KEYEVENTF_KEYUP)
    if code > 0xFF:
        flags |= KEYEVENTF_EXTENDEDKEY
    inp = _INPUT(type=INPUT_KEYBOARD)
    inp.u.ki = _KEYBDINPUT(wVk=0, wScan=code & 0xFF, dwFlags=flags, time=0, dwExtraInfo=0)
    return inp


class WindowsKeyboard:
    """Windows: SendInput with hardware scan codes, which games (DirectInput and
    Raw Input alike) treat like a real keyboard."""
    def __init__(self, user32=None):
        if user32 is None:
            user32 = ctypes.WinDLL("user32", use_last_error=True)
            user32.SendInput.argtypes = [ctypes.c_uint, ctypes.POINTER(_INPUT), ctypes.c_int]
            user32.SendInput.restype = ctypes.c_uint
            try:
                # Windows timers tick every ~15 ms by default; 1 ms keeps the
                # steering pulses as smooth as on a Mac.
                ctypes.WinDLL("winmm").timeBeginPeriod(1)
            except (OSError, AttributeError):
                pass
        self.user32 = user32
        self.warned = False

    def has_permission(self) -> bool:
        return True

    def press(self, name: str, down: bool):
        inp = win_key_input(name, down)
        sent = self.user32.SendInput(1, ctypes.byref(inp), ctypes.sizeof(_INPUT))
        if sent != 1 and not self.warned:
            self.warned = True
            log.warning("Windows blocked a key press. If the game runs as administrator, "
                        "run this helper as administrator too.")


# ----------------------------------------------------------------------------
# Controller state: every connected phone reports its full state; each tick we
# work out which keys should be held and press/release the difference.
# ----------------------------------------------------------------------------

class Controller:
    def __init__(self, keyboard: Keyboard):
        self.kb = keyboard
        self.clients = {}   # client id -> state dict
        self.held = set()

    def update(self, cid: str, msg: dict):
        seq = msg.get("n", 0)
        st = self.clients.get(cid)
        if st and seq and seq < st["n"]:
            return  # out-of-order (HTTP fallback); newer state already applied
        keys = {k for k in msg.get("k", []) if k in KEYCODES}
        L, R = msg.get("L"), msg.get("R")
        try:
            v = max(-1.0, min(1.0, float(msg.get("v", 0))))
        except (TypeError, ValueError):
            v = 0.0
        if st is None:
            log.info("phone connected (%s)", cid[:6])
        self.clients[cid] = {
            "n": seq, "keys": keys, "v": v,
            "L": L if L in KEYCODES else None,
            "R": R if R in KEYCODES else None,
            "m": msg.get("m", "pwm"), "seen": time.monotonic(),
        }

    def drop(self, cid: str):
        if self.clients.pop(cid, None) is not None:
            log.info("phone disconnected (%s)", cid[:6])

    def desired(self, now: float) -> set:
        want = set()
        for cid, st in list(self.clients.items()):
            if now - st["seen"] > CLIENT_TIMEOUT:
                log.info("phone went quiet (%s) — releasing its keys", cid[:6])
                del self.clients[cid]
                continue
            want |= st["keys"]
            v = st["v"]
            key = st["R"] if v > 0 else st["L"]
            a = abs(v)
            if not key or a == 0:
                continue
            if st["m"] == "hold":
                on = a >= HOLD_THRESHOLD
            elif a >= FULL_LOCK:
                on = True
            else:
                duty = max(a, PWM_MIN_ON / PWM_PERIOD)
                on = (now % PWM_PERIOD) / PWM_PERIOD < duty
            if on:
                want.add(key)
        return want

    async def run(self):
        while True:
            want = self.desired(time.monotonic())
            # Combos like Ctrl+Shift+A: modifiers go down first and come up last,
            # exactly like fingers on a real keyboard.
            for k in sorted(self.held - want, key=lambda k: k in MODIFIER_FLAGS):
                self.kb.press(k, False)
            for k in sorted(want - self.held, key=lambda k: k not in MODIFIER_FLAGS):
                self.kb.press(k, True)
            self.held = want
            await asyncio.sleep(TICK)

    def release_all(self):
        for k in sorted(self.held, key=lambda k: k in MODIFIER_FLAGS):
            self.kb.press(k, False)
        self.held = set()


# ----------------------------------------------------------------------------
# Tiny HTTPS + WebSocket server (stdlib only)
# ----------------------------------------------------------------------------

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
MANIFEST = json.dumps({
    "name": "Controller", "short_name": "Controller", "start_url": "/", "scope": "/",
    "display": "fullscreen", "orientation": "landscape",
    "background_color": "#10131a", "theme_color": "#10131a",
    "icons": [{"src": "/icon.png", "sizes": "512x512", "type": "image/png", "purpose": "any"}],
}).encode()


def http_response(status: str, body: bytes = b"", ctype="text/plain; charset=utf-8",
                  extra: str = "") -> bytes:
    head = (f"HTTP/1.1 {status}\r\nContent-Type: {ctype}\r\n"
            f"Content-Length: {len(body)}\r\nCache-Control: no-store\r\n"
            f"Connection: keep-alive\r\n{extra}\r\n")
    return head.encode() + body


def ws_frame(payload: bytes, opcode=1) -> bytes:
    n = len(payload)
    if n < 126:
        head = struct.pack("!BB", 0x80 | opcode, n)
    elif n < 65536:
        head = struct.pack("!BBH", 0x80 | opcode, 126, n)
    else:
        head = struct.pack("!BBQ", 0x80 | opcode, 127, n)
    return head + payload


class Server:
    def __init__(self, controller: Controller, token: str, ctx: ssl.SSLContext, port: int):
        self.ctl = controller
        self.token = token
        self.ctx = ctx
        self.port = port
        self.seen_ips = set()

    async def serve(self, lsock: socket.socket):
        loop = asyncio.get_running_loop()
        while True:
            conn, addr = await loop.sock_accept(lsock)
            asyncio.create_task(self.route(conn, addr))

    async def route(self, conn: socket.socket, addr):
        """Accept both https:// and plain http:// on the same port; plain gets redirected."""
        loop = asyncio.get_running_loop()
        if addr[0] not in self.seen_ips:
            self.seen_ips.add(addr[0])
            log.info("device %s is connecting", addr[0])
        try:
            ready = loop.create_future()
            loop.add_reader(conn.fileno(), lambda: ready.done() or ready.set_result(None))
            try:
                await asyncio.wait_for(ready, 15)
            finally:
                loop.remove_reader(conn.fileno())
            first = conn.recv(1, socket.MSG_PEEK)
            is_tls = first == b"\x16"
            reader = asyncio.StreamReader(limit=65536)
            proto = asyncio.StreamReaderProtocol(reader)
            transport, _ = await loop.connect_accepted_socket(
                lambda: proto, conn, ssl=self.ctx if is_tls else None)
            writer = asyncio.StreamWriter(transport, proto, reader, loop)
        except (OSError, ssl.SSLError, asyncio.TimeoutError) as e:
            if isinstance(e, ssl.SSLError):
                log.info("device %s didn't accept the certificate yet (iPhone: Show Details → "
                         "visit this website; Android: Advanced → Proceed)", addr[0])
            conn.close()
            return
        try:
            if is_tls:
                await self.handle(reader, writer)
            else:
                await self.redirect(reader, writer)
        except (OSError, ssl.SSLError, asyncio.IncompleteReadError):
            pass   # phone locked or left Wi-Fi mid-connection; its keys are released by the timeout
        finally:
            writer.close()

    async def redirect(self, reader, writer):
        try:
            raw = await reader.readuntil(b"\r\n\r\n")
            target = raw.split(b" ", 2)[1].decode("latin-1")
            if urlsplit(target).path in ("/ca", "/ca.crt"):
                # One-time setup: the phone downloads and trusts this certificate.
                writer.write(http_response(
                    "200 OK", CA_CERT.read_bytes(), "application/x-x509-ca-cert",
                    extra='Content-Disposition: attachment; filename="PhoneController.crt"\r\n'))
                await writer.drain()
                log.info("certificate downloaded by %s", writer.get_extra_info("peername")[0])
                return
            host = writer.get_extra_info("sockname")[0]
            loc = f"https://{host}:{self.port}{target}"
            writer.write(http_response("301 Moved Permanently", b"", extra=f"Location: {loc}\r\n"))
            await writer.drain()
        except Exception:
            pass
        finally:
            writer.close()

    async def handle(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter):
        try:
            while True:
                try:
                    raw = await reader.readuntil(b"\r\n\r\n")
                except (asyncio.IncompleteReadError, asyncio.LimitOverrunError):
                    return
                lines = raw.decode("latin-1").split("\r\n")
                try:
                    method, target, _ = lines[0].split(" ", 2)
                except ValueError:
                    return
                headers = {}
                for line in lines[1:]:
                    if ":" in line:
                        k, v = line.split(":", 1)
                        headers[k.strip().lower()] = v.strip()
                url = urlsplit(target)
                q = parse_qs(url.query)
                authed = secrets.compare_digest(q.get("k", [""])[0], self.token)
                body = b""
                if "content-length" in headers:
                    n = int(headers["content-length"])
                    if n > 65536:
                        return
                    body = await reader.readexactly(n)

                if url.path in ("/", "/index.html") and method == "GET":
                    # The page holds nothing private; it asks for the pairing code
                    # itself, and every key press is checked against that code.
                    page = PAGE.read_bytes().replace(b'data-os="mac"', f'data-os="{HOST_OS}"'.encode(), 1)
                    writer.write(http_response("200 OK", page, "text/html; charset=utf-8"))
                elif url.path in ("/icon.png", "/apple-touch-icon.png") and ICON.exists():
                    writer.write(http_response("200 OK", ICON.read_bytes(), "image/png"))
                elif url.path == "/manifest.webmanifest":
                    # Lets Android's "Add to Home screen" open it fullscreen and sideways.
                    writer.write(http_response("200 OK", MANIFEST, "application/manifest+json"))
                elif url.path == "/ws" and headers.get("upgrade", "").lower() == "websocket":
                    if not authed:
                        writer.write(http_response("403 Forbidden"))
                        await writer.drain()
                        return
                    await self.websocket(reader, writer, headers)
                    return
                elif url.path == "/in" and method == "POST":
                    if not authed:
                        writer.write(http_response("403 Forbidden"))
                    else:
                        self.on_message(body, None)
                        writer.write(http_response("204 No Content"))
                elif url.path == "/favicon.ico":
                    writer.write(http_response("404 Not Found"))
                else:
                    writer.write(http_response("404 Not Found", b"Not found"))
                await writer.drain()
                if headers.get("connection", "").lower() == "close":
                    return
        except (ConnectionError, ssl.SSLError, asyncio.IncompleteReadError):
            pass
        finally:
            try:
                writer.close()
            except Exception:
                pass

    def on_message(self, data: bytes, ws_writer):
        try:
            msg = json.loads(data)
        except ValueError:
            return None
        if not isinstance(msg, dict):
            return None
        if msg.get("t") == "p" and ws_writer is not None:   # latency ping
            ws_writer.write(ws_frame(json.dumps({"t": "p", "id": msg.get("id")}).encode()))
            return None
        if msg.get("t") == "st":
            cid = str(msg.get("c", "anon"))[:32]
            self.ctl.update(cid, msg)
            return cid
        return None

    async def websocket(self, reader, writer, headers):
        key = headers.get("sec-websocket-key", "")
        accept = base64.b64encode(hashlib.sha1((key + WS_GUID).encode()).digest()).decode()
        writer.write(("HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                      "Connection: Upgrade\r\n"
                      f"Sec-WebSocket-Accept: {accept}\r\n\r\n").encode())
        writer.write(ws_frame(json.dumps({"t": "hello", "keys": list(KEYCODES)}).encode()))
        await writer.drain()
        cid = None
        try:
            while True:
                b1, b2 = await reader.readexactly(2)
                opcode = b1 & 0x0F
                n = b2 & 0x7F
                if n == 126:
                    (n,) = struct.unpack("!H", await reader.readexactly(2))
                elif n == 127:
                    (n,) = struct.unpack("!Q", await reader.readexactly(8))
                if n > 65536:
                    return
                mask = await reader.readexactly(4) if b2 & 0x80 else b"\0\0\0\0"
                data = bytearray(await reader.readexactly(n))
                for i in range(n):
                    data[i] ^= mask[i % 4]
                if opcode == 8:  # close
                    writer.write(ws_frame(b"", 8))
                    return
                if opcode == 9:  # ping
                    writer.write(ws_frame(bytes(data), 10))
                elif opcode == 1:
                    cid = self.on_message(bytes(data), writer) or cid
                await writer.drain()
        except (asyncio.IncompleteReadError, ConnectionError, ssl.SSLError):
            pass
        finally:
            if cid:
                self.ctl.drop(cid)


# ----------------------------------------------------------------------------
# iPhone app connection: small JSON messages over UDP on the same port number.
# Every message carries the pairing code. Lost packets don't matter because
# each one holds the phone's complete state.
# ----------------------------------------------------------------------------

class AppLink(asyncio.DatagramProtocol):
    def __init__(self, controller: Controller, token: str, mac_name: str):
        self.ctl = controller
        self.token = token.encode()
        self.mac_name = mac_name
        self.transport = None
        self.seen = set()
        self.warned = set()

    def connection_made(self, transport):
        self.transport = transport

    def reply(self, obj, addr):
        self.transport.sendto(json.dumps(obj).encode(), addr)

    def datagram_received(self, data, addr):
        try:
            msg = json.loads(data)
        except ValueError:
            return
        if not isinstance(msg, dict):
            return
        if not secrets.compare_digest(str(msg.get("code", "")).encode(), self.token):
            if addr[0] not in self.warned:
                self.warned.add(addr[0])
                log.info("app on %s used the wrong pairing code", addr[0])
            self.reply({"t": "bad"}, addr)
            return
        if addr[0] not in self.seen:
            self.seen.add(addr[0])
            log.info("app on %s paired", addr[0])
        t = msg.get("t")
        if t == "p":
            self.reply({"t": "p", "id": msg.get("id"), "name": self.mac_name, "os": HOST_OS}, addr)
        elif t == "st":
            self.ctl.update("app:" + str(msg.get("c", "x"))[:32], msg)


# ----------------------------------------------------------------------------
# Network announcement (Bonjour / mDNS) so the iPhone app finds this computer.
# Macs use the built-in dns-sd tool; Windows has none, so this small responder
# answers the app's "who runs _phonectl._udp?" question itself.
# ----------------------------------------------------------------------------

MDNS_GROUP, MDNS_PORT = "224.0.0.251", 5353
T_A, T_PTR, T_TXT, T_SRV, T_ANY = 1, 12, 16, 33, 255


def dns_name(labels) -> bytes:
    out = b""
    for label in labels:
        raw = label.encode("utf-8")[:63] if isinstance(label, str) else label
        out += bytes([len(raw)]) + raw
    return out + b"\0"


def read_dns_name(buf: bytes, off: int):
    labels, end, hops = [], None, 0
    while True:
        n = buf[off]
        if n & 0xC0 == 0xC0:                      # compression pointer
            if end is None:
                end = off + 2
            off = ((n & 0x3F) << 8) | buf[off + 1]
            hops += 1
            if hops > 20:
                raise ValueError("pointer loop")
            continue
        if n == 0:
            off += 1
            break
        labels.append(bytes(buf[off + 1:off + 1 + n]).lower())
        off += 1 + n
    return labels, (end if end is not None else off)


class MdnsResponder(asyncio.DatagramProtocol):
    def __init__(self, name: str, ip: str, port: int):
        safe = "".join(c if c.isalnum() else "-" for c in name).strip("-") or "pc"
        self.instance = [name, "_phonectl", "_udp", "local"]
        self.service = ["_phonectl", "_udp", "local"]
        self.host = ["phonectl-" + safe[:40], "local"]
        self.ip, self.port = ip, port
        self.transport = None
        low = lambda labels: [l.encode("utf-8")[:63].lower() for l in labels]
        self.k_instance, self.k_service, self.k_host = low(self.instance), low(self.service), low(self.host)

    def record(self, labels, rtype, ttl, rdata, flush=True) -> bytes:
        return dns_name(labels) + struct.pack("!HHIH", rtype, 0x8001 if flush else 1, ttl, len(rdata)) + rdata

    def records(self, ttl=120):
        return {
            T_PTR: self.record(self.service, T_PTR, ttl, dns_name(self.instance), flush=False),
            T_SRV: self.record(self.instance, T_SRV, ttl, struct.pack("!HHH", 0, 0, self.port) + dns_name(self.host)),
            T_TXT: self.record(self.instance, T_TXT, ttl, b"\0"),
            T_A: self.record(self.host, T_A, ttl, socket.inet_aton(self.ip)),
        }

    def packet(self, answers, additional, qid=0, question=b"") -> bytes:
        head = struct.pack("!HHHHHH", qid, 0x8400, 1 if question else 0, len(answers), 0, len(additional))
        return head + question + b"".join(answers) + b"".join(additional)

    def connection_made(self, transport):
        self.transport = transport
        self.announce()
        asyncio.get_running_loop().call_later(1.0, self.announce)

    def announce(self, ttl=120):
        if self.transport is None:
            return
        r = self.records(ttl)
        try:
            self.transport.sendto(self.packet([r[T_PTR], r[T_SRV], r[T_TXT], r[T_A]], []),
                                  (MDNS_GROUP, MDNS_PORT))
        except OSError:
            pass

    def goodbye(self):
        self.announce(ttl=0)

    def datagram_received(self, data, addr):
        try:
            self.answer(data, addr)
        except (IndexError, ValueError, struct.error):
            pass   # not a well-formed question; ignore it

    def answer(self, data, addr):
        qid, flags, qd = struct.unpack("!HHH", data[:6])
        if flags & 0x8000:            # a response from someone else, not a question
            return
        off, r = 12, self.records()
        answers, extra = [], []
        first_q = b""
        for _ in range(qd):
            start = off
            labels, off = read_dns_name(data, off)
            qtype, _qclass = struct.unpack("!HH", data[off:off + 4])
            off += 4
            if not first_q:
                first_q = dns_name(labels) + data[off - 4:off]
            if labels == self.k_service and qtype in (T_PTR, T_ANY):
                answers.append(r[T_PTR]); extra += [r[T_SRV], r[T_TXT], r[T_A]]
            elif labels == self.k_instance and qtype in (T_SRV, T_TXT, T_ANY):
                if qtype in (T_SRV, T_ANY): answers.append(r[T_SRV])
                if qtype in (T_TXT, T_ANY): answers.append(r[T_TXT])
                extra.append(r[T_A])
            elif labels == self.k_host and qtype in (T_A, T_ANY):
                answers.append(r[T_A])
        if not answers:
            return
        extra = [x for i, x in enumerate(extra) if x not in answers and x not in extra[:i]]
        if addr[1] != MDNS_PORT:      # one-shot ("legacy") query: answer it directly
            self.transport.sendto(self.packet(answers, extra, qid, first_q), addr)
        else:
            self.transport.sendto(self.packet(answers, extra), (MDNS_GROUP, MDNS_PORT))


async def start_mdns(name: str, ip: str, port: int):
    """Returns the responder, or None if the mDNS port can't be shared here."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    try:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        if hasattr(socket, "SO_REUSEPORT"):
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
        sock.bind(("", MDNS_PORT))
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP,
                        socket.inet_aton(MDNS_GROUP) + socket.inet_aton(ip))
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton(ip))
        sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 255)
        sock.setblocking(False)
        loop = asyncio.get_running_loop()
        _, proto = await loop.create_datagram_endpoint(
            lambda: MdnsResponder(name, ip, port), sock=sock)
        return proto
    except OSError as e:
        sock.close()
        log.info("couldn't announce on the network (%s); in the iPhone app, type %s instead", e, ip)
        return None


def mac_name() -> str:
    if IS_WINDOWS:
        return os.environ.get("COMPUTERNAME") or socket.gethostname()
    try:
        out = subprocess.run(["scutil", "--get", "ComputerName"], capture_output=True,
                             text=True, timeout=3).stdout.strip()
        if out:
            return out
    except Exception:
        pass
    host = socket.gethostname()
    return host[:-6] if host.endswith(".local") else host


# ----------------------------------------------------------------------------
# Setup helpers
# ----------------------------------------------------------------------------

def lan_ip() -> str:
    # Asks the OS which interface would route to the internet; no packet is sent.
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.0.2.1", 9))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


CA_CERT = CERT_DIR / "ca.pem"
CA_KEY = CERT_DIR / "ca.key"
# The phone is asked to trust this CA once. It is limited (name constraints) to
# private network addresses, so it can't be used to vouch for any real website.
CA_CONSTRAINTS = ("nameConstraints=critical,"
                  "permitted;IP:10.0.0.0/255.0.0.0,"
                  "permitted;IP:172.16.0.0/255.240.0.0,"
                  "permitted;IP:192.168.0.0/255.255.0.0,"
                  "permitted;IP:127.0.0.0/255.0.0.0,"
                  "permitted;DNS:localhost")


def openssl(*args):
    subprocess.run(["openssl", *map(str, args)], check=True, capture_output=True)


def ensure_cert(ip: str):
    CERT_DIR.mkdir(exist_ok=True)
    if not shutil.which("openssl"):
        return ensure_cert_py(ip)
    if not (CA_CERT.exists() and CA_KEY.exists()):
        openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", "3650",
                "-keyout", CA_KEY, "-out", CA_CERT,
                "-subj", "/CN=Phone Controller (this Mac only)",
                "-addext", "basicConstraints=critical,CA:TRUE,pathlen:0",
                "-addext", "keyUsage=critical,keyCertSign,cRLSign",
                "-addext", CA_CONSTRAINTS)
        for f in ("cert.pem", "key.pem", "ip.txt"):
            (CERT_DIR / f).unlink(missing_ok=True)
        os.chmod(CA_KEY, 0o600)
    cert, key, ipfile = CERT_DIR / "cert.pem", CERT_DIR / "key.pem", CERT_DIR / "ip.txt"
    if cert.exists() and key.exists() and ipfile.exists() and ipfile.read_text() == ip:
        return cert, key
    csr, ext = CERT_DIR / "leaf.csr", CERT_DIR / "leaf.ext"
    ext.write_text("basicConstraints=critical,CA:FALSE\n"
                   "keyUsage=critical,digitalSignature,keyEncipherment\n"
                   "extendedKeyUsage=serverAuth\n"
                   f"subjectAltName=IP:{ip},IP:127.0.0.1,DNS:localhost\n")
    openssl("req", "-newkey", "rsa:2048", "-nodes", "-keyout", key, "-out", csr,
            "-subj", "/CN=Phone Controller")
    openssl("x509", "-req", "-in", csr, "-CA", CA_CERT, "-CAkey", CA_KEY,
            "-CAcreateserial", "-days", "397", "-sha256", "-extfile", ext, "-out", cert)
    csr.unlink(missing_ok=True)
    ipfile.write_text(ip)
    return cert, key


def ensure_cert_py(ip: str):
    """Same certificates as ensure_cert, made with the `cryptography` package for
    computers without the openssl command (most Windows PCs)."""
    try:
        import datetime
        import ipaddress
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        from cryptography.x509.oid import NameOID, ExtendedKeyUsageOID
    except ImportError:
        sys.exit("\nThis computer needs one extra Python package to make the HTTPS certificate.\n"
                 "Run this once, then start the helper again:\n\n"
                 f"    \"{sys.executable}\" -m pip install cryptography\n")

    now = datetime.datetime.now(datetime.timezone.utc)
    start = now - datetime.timedelta(days=1)
    pem = serialization.Encoding.PEM

    def write_key(key, path):
        path.write_bytes(key.private_bytes(pem, serialization.PrivateFormat.TraditionalOpenSSL,
                                           serialization.NoEncryption()))
        os.chmod(path, 0o600)

    if not (CA_CERT.exists() and CA_KEY.exists()):
        ca_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME,
                                             "Phone Controller (this computer only)")])
        nets = ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "127.0.0.0/8"]
        constraints = x509.NameConstraints(
            permitted_subtrees=[x509.IPAddress(ipaddress.ip_network(n)) for n in nets]
                               + [x509.DNSName("localhost")],
            excluded_subtrees=None)
        ca = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
              .public_key(ca_key.public_key()).serial_number(x509.random_serial_number())
              .not_valid_before(start).not_valid_after(now + datetime.timedelta(days=3650))
              .add_extension(x509.BasicConstraints(ca=True, path_length=0), critical=True)
              .add_extension(x509.KeyUsage(digital_signature=False, content_commitment=False,
                                           key_encipherment=False, data_encipherment=False,
                                           key_agreement=False, key_cert_sign=True, crl_sign=True,
                                           encipher_only=False, decipher_only=False), critical=True)
              .add_extension(constraints, critical=True)
              .add_extension(x509.SubjectKeyIdentifier.from_public_key(ca_key.public_key()),
                             critical=False)
              .sign(ca_key, hashes.SHA256()))
        write_key(ca_key, CA_KEY)
        CA_CERT.write_bytes(ca.public_bytes(pem))
        for f in ("cert.pem", "key.pem", "ip.txt"):
            (CERT_DIR / f).unlink(missing_ok=True)

    cert, key, ipfile = CERT_DIR / "cert.pem", CERT_DIR / "key.pem", CERT_DIR / "ip.txt"
    if cert.exists() and key.exists() and ipfile.exists() and ipfile.read_text() == ip:
        return cert, key
    ca = x509.load_pem_x509_certificate(CA_CERT.read_bytes())
    ca_key = serialization.load_pem_private_key(CA_KEY.read_bytes(), password=None)
    leaf_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    sans = [x509.IPAddress(ipaddress.ip_address(ip)), x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
            x509.DNSName("localhost")]
    if ip == "127.0.0.1":
        sans = sans[1:]
    leaf = (x509.CertificateBuilder()
            .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Phone Controller")]))
            .issuer_name(ca.subject).public_key(leaf_key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(start).not_valid_after(now + datetime.timedelta(days=397))
            .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
            .add_extension(x509.KeyUsage(digital_signature=True, content_commitment=False,
                                         key_encipherment=True, data_encipherment=False,
                                         key_agreement=False, key_cert_sign=False, crl_sign=False,
                                         encipher_only=False, decipher_only=False), critical=True)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.SERVER_AUTH]), critical=False)
            .add_extension(x509.SubjectAlternativeName(sans), critical=False)
            .add_extension(x509.AuthorityKeyIdentifier.from_issuer_public_key(ca_key.public_key()),
                           critical=False)
            .sign(ca_key, hashes.SHA256()))
    write_key(leaf_key, key)
    cert.write_bytes(leaf.public_bytes(pem))
    ipfile.write_text(ip)
    return cert, key


def load_token() -> str:
    CERT_DIR.mkdir(exist_ok=True)
    f = CERT_DIR / "token.txt"
    if f.exists():
        return f.read_text().strip()
    tok = secrets.token_hex(3)
    f.write_text(tok)
    return tok


def quiet_ssl_errors(loop, context):
    exc = context.get("exception")
    if isinstance(exc, (ssl.SSLError, ConnectionError)):
        return  # phone refusing the self-signed cert before you accept it, etc.
    loop.default_exception_handler(context)


async def main():
    ap = argparse.ArgumentParser(description="Phone tilt controller for Mac and Windows games")
    ap.add_argument("--port", type=int, default=8443)
    ap.add_argument("--name", help="name shown in the iPhone app (default: this computer's name)")
    ap.add_argument("--dry-run", action="store_true",
                    help="print key presses instead of sending them")
    args = ap.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s  %(message)s",
                        datefmt="%H:%M:%S")

    kb = make_keyboard(args.dry_run)
    if not kb.has_permission():
        print("\n⚠️  macOS hasn't allowed this app to press keys yet.\n"
              "   System Settings → Privacy & Security → Accessibility → turn on the app\n"
              "   you're running this from (Terminal, iTerm, VS Code…), then restart it.\n")

    ip = lan_ip()
    cert, key = ensure_cert(ip)
    token = load_token()
    ctx = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH)
    ctx.load_cert_chain(cert, key)

    ctl = Controller(kb)
    srv = Server(ctl, token, ctx, args.port)
    loop = asyncio.get_running_loop()
    loop.set_exception_handler(quiet_ssl_errors)
    lsock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    if IS_WINDOWS:
        # On Windows SO_REUSEADDR would let a second copy share the port silently;
        # exclusive use makes it fail loudly instead.
        lsock.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
    else:
        lsock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        lsock.bind(("0.0.0.0", args.port))
    except OSError:
        sys.exit(f"\nPort {args.port} is already in use. Is the helper already running in "
                 "another window? Close it, or start this one with --port 9443.\n")
    lsock.listen(64)
    lsock.setblocking(False)

    name = args.name or mac_name()
    udp, _ = await loop.create_datagram_endpoint(
        lambda: AppLink(ctl, token, name), local_addr=("0.0.0.0", args.port))
    # Advertise on the local network so the iPhone app finds this computer by
    # itself: Apple's dns-sd where it exists (every Mac), else our own responder.
    bonjour = mdns = None
    if shutil.which("dns-sd"):
        bonjour = subprocess.Popen(
            ["dns-sd", "-R", name, "_phonectl._udp", "local", str(args.port)],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        mdns = await start_mdns(name, ip, args.port)

    # Closing the Terminal tab or `kill` should clean up just like Ctrl+C does,
    # so the network announcement never outlives the server.
    import signal
    me = asyncio.current_task()
    for sig in (getattr(signal, "SIGTERM", None), getattr(signal, "SIGHUP", None)):
        if sig is None:
            continue
        try:
            loop.add_signal_handler(sig, me.cancel)
        except (NotImplementedError, RuntimeError):
            pass   # Windows: Ctrl+C still stops it cleanly

    url = f"https://{ip}:{args.port}/?k={token}"
    computer = "Mac" if IS_MAC else "PC" if IS_WINDOWS else "computer"
    print(f"\n  🌐 Phone browser (iPhone Safari or Android Chrome), pairing code {token}:\n"
          f"     {url}\n"
          f"     First time on an iPhone: install the certificate from http://{ip}:{args.port}/ca\n"
          f"     First time on Android: tap Advanced → Proceed on the warning page.\n"
          f"\n  📱 iPhone app: pick “{name}” (or type {ip}), pairing code {token}\n"
          f"\n  {'DRY RUN: keys are only logged, not pressed.' if args.dry_run else f'Click into your game window on the {computer}, then play!'}\n"
          f"  Ctrl+C to stop.\n")
    try:
        await asyncio.gather(srv.serve(lsock), ctl.run())
    finally:
        ctl.release_all()
        lsock.close()
        udp.close()
        if bonjour:
            bonjour.terminate()
        if mdns:
            mdns.goodbye()


def run():
    if IS_WINDOWS:
        # The default Windows event loop can't watch sockets the way route() does,
        # so use the selector loop (fine for a handful of phones).
        with asyncio.Runner(loop_factory=asyncio.SelectorEventLoop) as runner:
            runner.run(main())
    else:
        asyncio.run(main())


if __name__ == "__main__":
    try:
        run()
    except (KeyboardInterrupt, asyncio.CancelledError):
        print("\nStopped.")
