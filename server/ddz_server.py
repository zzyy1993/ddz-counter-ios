#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
地主参谋 · 电脑端服务（第一阶段最小版）

它做两件事：
  * 接收 iPhone 屏幕广播扩展上报的心跳（/api/broadcast）
  * 给 iPhone 主 App 返回画中画要显示的快照（/api/snapshot）

第一阶段还没有接 OCR 和真正的 AI；--demo 会返回一组演示用记牌/建议，
用来验证“云编译 → Sideloadly 安装 → 屏幕广播 → 画中画”整条链路。
"""
from __future__ import annotations

import argparse
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse

VERSION = "0.1.0-demo"
RANKS = ["王", "2", "A", "K", "Q", "J", "10", "9", "8", "7", "6", "5", "4", "3"]
MAX_COUNTS = {r: (2 if r == "王" else 4) for r in RANKS}
LOCK = threading.Lock()
DEMO = False
STATE = {
    "broadcast": {
        "frames": 0,
        "width": 0,
        "height": 0,
        "orientation": 1,
        "status": "idle",
        "lastSeen": 0.0,
    },
    "ocr": None,
    "ocrUpdatedAt": 0.0,
}

DEMO_LEFT = {
    "王": 1, "2": 1, "A": 0, "K": 2, "Q": 2, "J": 0, "10": 0,
    "9": 3, "8": 4, "7": 0, "6": 3, "5": 1, "4": 4, "3": 0,
}


def demo_game():
    rows = []
    for rank in RANKS:
        left = DEMO_LEFT[rank]
        rows.append({
            "rank": rank,
            "left": left,
            "max": MAX_COUNTS[rank],
            "hot": left == MAX_COUNTS[rank],
        })
    return {
        "active": True,
        "mode": "demo",
        "role": "地主",
        "hand": "王 2 2 2 J 10 10 10 10 7 7 7 7 K Q Q 9",
        "rows": rows,
        "up": {"total": 8, "groups": ["5553", "AAAK"]},
        "down": {"total": 8, "groups": ["3336", "JJJA"]},
        "landlordWin": 0.64,
        "peasantWin": 0.36,
        "suggestions": [
            {"label": "9994", "winRate": 0.58, "score": 0.58, "note": "先走三带一", "cards": ["9", "9", "9", "4"]},
            {"label": "8883", "winRate": 0.55, "score": 0.55, "note": "保留 9994 的变化", "cards": ["8", "8", "8", "3"]},
            {"label": "单 9", "winRate": 0.52, "score": 0.52, "note": "想拆牌也可以", "cards": ["9"]},
        ],
        "suggestionNote": "演示数据，不是真实 AI 推荐",
        "message": "演示数据：用于验证画中画布局与手机→电脑链路",
    }


def snapshot():
    now = time.time()
    with LOCK:
        b = dict(STATE["broadcast"])
    last = float(b.get("lastSeen") or 0)
    elapsed = (now - last) if last else None
    connected = b.get("status") == "running" and elapsed is not None and elapsed < 4.5
    broadcast = {
        "connected": connected,
        "frames": int(b.get("frames") or 0),
        "width": int(b.get("width") or 0),
        "height": int(b.get("height") or 0),
        "orientation": int(b.get("orientation") or 1),
        "status": b.get("status") or "idle",
        "secondsSinceUpdate": round(elapsed, 2) if elapsed is not None else None,
    }
    result = {
        "ok": True,
        "serverVersion": VERSION,
        "broadcast": broadcast,
        "message": "电脑端 AI 服务运行中，等待手机连接。",
    }
    if DEMO:
        result["game"] = demo_game()
    else:
        result["game"] = None
        result["message"] = "第一阶段电脑端已连接；下一步接入 OCR 与不洗牌 AI。"
    return result


class Handler(BaseHTTPRequestHandler):
    server_version = "DDZCounter/0.1"

    def log_message(self, fmt, *args):
        return

    def _send(self, code, obj):
        data = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.end_headers()
        self.wfile.write(data)

    def do_OPTIONS(self):
        self._send(200, {"ok": True})

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/api/ping", "/api/health"):
            self._send(200, {
                "ok": True,
                "app": "ddz-counter-server",
                "version": VERSION,
                "demo": DEMO,
                "snapshot": "/api/snapshot",
                "broadcast": "/api/broadcast",
            })
            return
        if path == "/api/snapshot":
            self._send(200, snapshot())
            return
        if path == "/api/ocr":
            with LOCK:
                ocr = STATE.get("ocr")
                updated = STATE.get("ocrUpdatedAt") or 0.0
            self._send(200, {"ok": True, "ocr": ocr, "updatedAt": updated})
            return
        self._send(404, {"ok": False, "error": "not found"})

    def do_POST(self):
        path = urlparse(self.path).path
        if path != "/api/broadcast":
            self._send(404, {"ok": False, "error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            length = 0
        if length <= 0 or length > 512 * 1024:
            self._send(400, {"ok": False, "error": "bad length"})
            return
        try:
            data = json.loads(self.rfile.read(length).decode("utf-8"))
            if not isinstance(data, dict):
                raise ValueError("body is not an object")
        except Exception as exc:
            self._send(400, {"ok": False, "error": str(exc)})
            return

        with LOCK:
            b = STATE["broadcast"]
            old_status = b["status"]
            b["status"] = str(data.get("state") or "running")[:24]
            for key in ("frames", "width", "height", "orientation"):
                try:
                    if key in data:
                        b[key] = int(data[key])
                except (TypeError, ValueError):
                    pass
            b["lastSeen"] = time.time()
            new_status = b["status"]
            if isinstance(data.get("ocr"), dict):
                STATE["ocr"] = data["ocr"]
                STATE["ocrUpdatedAt"] = time.time()
        if old_status != new_status:
            print(f"[broadcast] {old_status} -> {new_status}", flush=True)
        self._send(200, {"ok": True, "serverVersion": VERSION})


def main():
    global DEMO
    parser = argparse.ArgumentParser(description="地主参谋电脑端服务（第一阶段）")
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--demo", action="store_true", help="返回演示记牌与建议，用来验证画中画")
    args = parser.parse_args()
    DEMO = args.demo

    server = ThreadingHTTPServer((args.host, args.port), Handler)
    server.daemon_threads = True
    print("=" * 54)
    print("  地主参谋 · 电脑端服务 " + VERSION)
    print(f"  监听 http://{args.host}:{args.port}  （演示模式: {'ON' if DEMO else 'OFF'}）")
    print("  让 Windows 连接 iPhone 的个人热点；iPhone 第一次访问时会询问本地网络权限。")
    print("  iPhone App 会自动扫描 172.20.10.2 ~ 172.20.10.6:8765。")
    print("  按 Ctrl+C 停止。")
    print("=" * 54, flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n已停止。")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
