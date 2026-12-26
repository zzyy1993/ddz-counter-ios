# -*- coding: utf-8 -*-
"""
不洗牌 AI 出牌建议引擎。

底层使用开源项目 HitlightHU/doudizhu-ai（MIT）的 AnalysisSession + 不洗牌专家
checkpoint。这个文件只做“把手机/电脑端的状态映射成模型状态并返回前三个建议”。

模型是参谋：只给建议，不保证每局/每手都比人强，也不自动点击游戏。
"""
from __future__ import annotations

import os
import sys
import time
from pathlib import Path
from typing import Any

import numpy as np

SERVER_DIR = Path(__file__).resolve().parent
DEFAULT_VENDOR_DIR = SERVER_DIR / "vendor" / "doudizhu-ai"

# doudizhu-ai 的 rank 顺序：3 4 5 6 7 8 9 10 J Q K A 2 小王 大王
AI_RANK_LABELS = ["3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A", "2", "小王", "大王"]
AI_RANK_INDEX = {label: i for i, label in enumerate(AI_RANK_LABELS)}
LABEL_ALIASES = {
    "3": "3", "4": "4", "5": "5", "6": "6", "7": "7", "8": "8", "9": "9",
    "10": "10", "T": "10", "J": "J", "Q": "Q", "K": "K", "A": "A", "2": "2",
    "小王": "小王", "大王": "大王", "JOKER": "小王", "joker": "小王",
}


def _ensure_import_path(ai_dir: str | None = None) -> Path:
    candidates = []
    if ai_dir:
        candidates.append(Path(ai_dir))
    env_dir = os.environ.get("DDZ_AI_DIR")
    if env_dir:
        candidates.append(Path(env_dir))
    candidates.append(DEFAULT_VENDOR_DIR)
    # 开发机/本会话的临时源码路径（没有该目录时会自动跳过）
    candidates.append(Path(__file__).resolve().parents[2] / ".tools" / "doudizhu-ai-src" / "doudizhu-ai-main")
    for path in candidates:
        if (path / "doudizhu" / "analysis.py").exists():
            if str(path) not in sys.path:
                sys.path.insert(0, str(path))
            return path
    raise RuntimeError(
        "没有找到 doudizhu-ai 源码。请把 HitlightHU/doudizhu-ai 放到 "
        "server/vendor/doudizhu-ai，或设置环境变量 DDZ_AI_DIR。"
    )


class NoShuffleAI:
    def __init__(self, ai_dir: str | None = None, device: str = "cpu", checkpoint: str | None = None):
        self.ai_dir = _ensure_import_path(ai_dir)

        import torch
        from doudizhu.actions import counts_to_mask
        from doudizhu.reference import get_action_space
        from doudizhu.analysis import AnalysisSession
        from doudizhu.model import load_checkpoint
        from doudizhu.train import make_action_features

        self.torch = torch
        self.counts_to_mask = counts_to_mask
        self.AnalysisSession = AnalysisSession
        self.device = device
        self.asp = get_action_space()
        self.action_feat = torch.as_tensor(make_action_features(self.asp), dtype=torch.float32).to(device)
        ckpt = checkpoint or str(self.ai_dir / "checkpoints" / "best_model_noshuffle.pt")
        if not Path(ckpt).exists():
            raise FileNotFoundError(
                f"缺少不洗牌模型权重：{ckpt}。请从 doudizhu-ai 的 Release v1.0.0 下载 best_model_noshuffle.pt。"
            )
        self.model, _ = load_checkpoint(ckpt, map_location=device)
        self.model.to(device).eval()
        self.mask_to_action = {int(m): i for i, m in enumerate(self.asp.mask)}

    # ---------- card helpers ----------

    @staticmethod
    def _parse_cards(cards: Any) -> np.ndarray:
        """把字符串 / 字符串列表 / {点数:张数} 转成 15 维计数。

        为了兼容“王”合并计数：遇到占位的 '王' / 'JOKER' 时先补小王再补大王。
        正式协议应当明确使用 '小王'、'大王'。
        """
        counts = np.zeros(15, dtype=np.int8)
        if cards is None:
            return counts
        if isinstance(cards, dict):
            for key, value in cards.items():
                label = LABEL_ALIASES.get(str(key), str(key))
                if label == "王":
                    label = "小王"
                if label in AI_RANK_INDEX:
                    counts[AI_RANK_INDEX[label]] += int(value)
            return counts
        if isinstance(cards, str):
            tokens = cards.replace(",", " ").replace("，", " ").split()
        else:
            tokens = []
            for item in cards:
                if isinstance(item, str):
                    tokens.extend(item.replace(",", " ").replace("，", " ").split())
                else:
                    tokens.append(str(item))
        generic_jokers = 0
        for token in tokens:
            if token in ("王", "王牌", "王炸"):
                generic_jokers += 1
                continue
            label = LABEL_ALIASES.get(token, token)
            if label in AI_RANK_INDEX:
                counts[AI_RANK_INDEX[label]] += 1
        for _ in range(generic_jokers):
            # 先小后大；不足以表达时就当作小王，后续协议会显式给出大小王
            if counts[13] == 0:
                counts[13] += 1
            elif counts[14] == 0:
                counts[14] += 1
        return counts

    def _mask(self, cards: Any) -> int:
        return int(self.counts_to_mask(self._parse_cards(cards)))

    def _action_for_cards(self, cards: Any) -> int:
        if cards is None:
            return -1
        counts = self._parse_cards(cards)
        if int(counts.sum()) == 0:
            return -1
        mask = int(self.counts_to_mask(counts))
        action = self.mask_to_action.get(mask, -1)
        if action < 0:
            raise ValueError("无法把上一手牌转换成模型动作（可能不是合法斗地主牌型）")
        return action

    def _format_action(self, action: int) -> tuple[str, list[str]]:
        if action == self.asp.n:
            return "过", []
        counts = self.asp.counts[action]
        # 主牌（张数多的）在前；同张数按牌力从大到小。这样三带一显示成 3336。
        order = sorted(range(15), key=lambda r: (-int(counts[r]), -r))
        cards: list[str] = []
        for r in order:
            if counts[r] > 0:
                cards.extend([AI_RANK_LABELS[r]] * int(counts[r]))
        label = " ".join(cards) if any(len(c) > 1 for c in cards) else "".join(cards)
        return label, cards

    # ---------- state -> model session ----------

    def _played_array(self, played: Any) -> np.ndarray:
        arr = np.zeros((3, 15), dtype=np.int8)
        if isinstance(played, dict):
            for seat_key, cards in played.items():
                try:
                    seat = int(seat_key)
                except (TypeError, ValueError):
                    continue
                if 0 <= seat < 3:
                    arr[seat] = self._parse_cards(cards)
        elif isinstance(played, list):
            for seat in range(min(3, len(played))):
                arr[seat] = self._parse_cards(played[seat])
        return arr

    def _make_session(self, state: dict[str, Any]):
        hand_mask = self._mask(state.get("hand"))
        landlord = int(state.get("landlordSeat", 0))
        if landlord not in (0, 1, 2):
            raise ValueError("landlordSeat 必须是 0、1 或 2（0=我，1=下家/右，2=上家/左）")
        bottom_mask = self._mask(state.get("bottom") or [])
        played = self._played_array(state.get("played") or {})
        hand_sizes_in = state.get("handSizes")
        if isinstance(hand_sizes_in, list) and len(hand_sizes_in) == 3:
            hand_sizes = [int(x) for x in hand_sizes_in]
        else:
            hand_sizes = [20 if p == landlord else 17 for p in range(3)]
            for p in range(3):
                hand_sizes[p] -= int(played[p].sum())
                hand_sizes[p] = max(0, hand_sizes[p])

        last_cards = state.get("lastCards")
        last_player = int(state.get("lastPlayer", -1))
        passes = int(state.get("passes", 0))
        last_act = self._action_for_cards(last_cards)
        history = []
        for item in (state.get("history") or [])[-15:]:
            if not isinstance(item, dict):
                continue
            player = int(item.get("player", -1))
            action_cards = item.get("cards")
            if item.get("pass") or action_cards in (None, "PASS", "pass", "过", "不出"):
                history.append((player, self.asp.n))
            else:
                try:
                    history.append((player, self._action_for_cards(action_cards)))
                except Exception:
                    continue

        s = self.AnalysisSession()
        s.human_seat = 0
        s.landlord = landlord
        s.bottom = bottom_mask
        s.human_hand = hand_mask
        s.hand_sizes = hand_sizes
        s.played = played
        s.turn = int(state.get("turn", 0))
        s.last_act = last_act
        s.last_player = last_player if last_player in (0, 1, 2) else -1
        s.passes = passes
        s.history = history
        s.winner = -1
        return s

    # ---------- public API ----------

    def suggest(self, state: dict[str, Any], topk: int = 3, samples: int = 8,
                time_budget_ms: float = 2500.0) -> dict[str, Any]:
        started = time.time()
        session = self._make_session(state)
        if session.turn != 0:
            return {
                "ok": True,
                "ready": False,
                "message": "现在不是你的回合，先等别人出牌。",
                "suggestions": [],
                "elapsedMs": round((time.time() - started) * 1000),
            }
        if session.winner >= 0:
            return {
                "ok": True,
                "ready": False,
                "message": "本局已结束。",
                "suggestions": [],
                "elapsedMs": round((time.time() - started) * 1000),
            }

        best, policy = session.candidates(
            self.model, self.device, self.action_feat,
            topk=topk, samples=samples, max_samples=samples,
            time_budget_ms=time_budget_ms,
        )
        suggestions = []
        for index, (action, value) in enumerate(best or []):
            label, cards = self._format_action(int(action))
            suggestions.append({
                "action": int(action),
                "label": label,
                "cards": cards,
                "winRate": round(float(value), 4),
                "note": "首选" if index == 0 else "备选",
            })
        role = "地主" if session.landlord == 0 else "农民"
        my_win = float(policy or 0.0)
        landlord_win = my_win if session.landlord == 0 else 1.0 - my_win
        last_search = getattr(session, "last_search", {}) or {}
        return {
            "ok": True,
            "ready": bool(suggestions),
            "mode": "noshuffle",
            "role": role,
            "myWinRate": round(my_win, 4),
            "landlordWin": round(landlord_win, 4),
            "peasantWin": round(1.0 - landlord_win, 4),
            "suggestions": suggestions,
            "usedSamples": int(last_search.get("samples", 0)),
            "elapsedMs": round((time.time() - started) * 1000),
            "note": "不洗牌专家 · 仅作参考 · 自己手动出牌",
        }


if __name__ == "__main__":
    # 快速自测（不会连接游戏）：使用一组完全已知的牌做演示
    demo = {
        "hand": "王 2 2 2 J 10 10 10 10 7 7 7 7 K Q Q 9",
        "landlordSeat": 0,
        "bottom": ["3", "4", "5"],
        "played": {},
    }
    engine = NoShuffleAI()
    result = engine.suggest(demo, samples=int(os.environ.get("DDZ_SAMPLES", "4")))
    import json
    print(json.dumps(result, ensure_ascii=False, indent=2))
