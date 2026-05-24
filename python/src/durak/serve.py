"""
Python game+AI server for the Godot frontend.

The Python side owns the game state (so we don't have to re-implement Durak
rules in GDScript). Godot is a thin view: it sends commands, Godot receives a
JSON view of the game state along with the list of legal actions.

Protocol: line-delimited JSON over a TCP socket on 127.0.0.1.
Each request is one JSON object on its own line, response is one JSON object.

Commands
--------
{"cmd": "new_game", "human_seat": 0, "seed": 42, "ai_deterministic": true}
    -> {"ok": true, "view": <view>}

{"cmd": "step", "action": {"type": "PLAY_CARD", "card_index": 9}}
    -> {"ok": true, "view": <view>}    # AI moves played until human's turn / game over

{"cmd": "view"}
    -> {"ok": true, "view": <view>}

View object
-----------
{
  "phase": "ATTACK" | "DEFEND" | "THROW_IN" | "THROW_AT_TAKER" | "GAME_OVER",
  "trump_suit": 0..3,
  "trump_card": int|null,            # bottom-of-stock trump card index, null if drawn
  "deck_size": int,
  "discard": [int, ...],
  "table_attacks": [int, ...],
  "table_defends": [int|null, ...],  # null where attack is undefended
  "my_hand": [int, ...],
  "known_opp_cards": [int, ...],
  "opp_hand_size": int,
  "attacker_is_me": bool,
  "to_act_is_me": bool,
  "legal_actions": [{"type": "PLAY_CARD", "card_index": int} | {"type": "END"} | {"type": "TAKE"}],
  "winner": null | "me" | "opp" | "draw",   # only meaningful if phase == GAME_OVER
}
"""
from __future__ import annotations
import argparse
import json
import socket
import threading
from pathlib import Path

import numpy as np
import torch

from durak.encoding import encode_observation, legal_action_mask, index_to_action
from durak.game import GameState, GameConfig, Phase, Action, ActionType
from durak.net import PolicyValueNet


def view_for(state: GameState, human_seat: int) -> dict:
    opp = 1 - human_seat
    phase_name = state.phase.name
    legal_for_me = []
    if state.to_act == human_seat and not state.is_terminal():
        for a in state.legal_actions():
            if a.type == ActionType.PLAY_CARD:
                legal_for_me.append({"type": "PLAY_CARD", "card_index": a.card.index})
            elif a.type == ActionType.END:
                legal_for_me.append({"type": "END"})
            elif a.type == ActionType.TAKE:
                legal_for_me.append({"type": "TAKE"})
    winner = None
    if state.is_terminal():
        if state.is_draw:
            winner = "draw"
        elif state.winner == human_seat:
            winner = "me"
        else:
            winner = "opp"
    return {
        "phase": phase_name,
        "trump_suit": int(state.trump_suit),
        "trump_card": state.deck[0].index if state.deck else None,
        "deck_size": len(state.deck),
        "discard": [c.index for c in state.discard],
        "table_attacks": [c.index for c in state.table_attacks],
        "table_defends": [c.index if c is not None else None for c in state.table_defends],
        "my_hand": [c.index for c in state.hands[human_seat]],
        "known_opp_cards": sorted(state.known_opp_cards[human_seat]),
        "opp_hand_size": len(state.hands[opp]),
        "attacker_is_me": state.attacker == human_seat,
        "to_act_is_me": state.to_act == human_seat,
        "legal_actions": legal_for_me,
        "winner": winner,
    }


def parse_action(d: dict) -> Action:
    t = d["type"]
    if t == "END":
        return Action(ActionType.END)
    if t == "TAKE":
        return Action(ActionType.TAKE)
    if t == "PLAY_CARD":
        from durak.cards import Card
        return Action(ActionType.PLAY_CARD, Card.from_index(int(d["card_index"])))
    raise ValueError(f"Unknown action type: {t}")


class Session:
    def __init__(self, net: PolicyValueNet, ai_deterministic: bool = True) -> None:
        self.net = net
        self.ai_deterministic = ai_deterministic
        self.state: GameState | None = None
        self.human_seat: int = 0

    def new_game(self, human_seat: int, seed: int | None) -> dict:
        self.human_seat = human_seat
        self.state = GameState.new(GameConfig(seed=seed))
        # If AI moves first, run it.
        self._let_ai_play()
        return view_for(self.state, human_seat)

    def step(self, action_dict: dict) -> dict:
        if self.state is None:
            raise RuntimeError("No game in progress")
        if self.state.is_terminal():
            return view_for(self.state, self.human_seat)
        if self.state.to_act != self.human_seat:
            raise RuntimeError("Not your turn")
        action = parse_action(action_dict)
        self.state.step(action)
        self._let_ai_play()
        return view_for(self.state, self.human_seat)

    def _let_ai_play(self) -> None:
        ai_seat = 1 - self.human_seat
        while not self.state.is_terminal() and self.state.to_act == ai_seat:
            obs = torch.from_numpy(encode_observation(self.state, ai_seat)).unsqueeze(0)
            mask = torch.from_numpy(legal_action_mask(self.state)).unsqueeze(0)
            action_idx, _, _ = self.net.act(obs, mask, deterministic=self.ai_deterministic)
            self.state.step(index_to_action(int(action_idx.item())))


def handle_client(conn: socket.socket, net: PolicyValueNet) -> None:
    session = Session(net)
    f = conn.makefile("rwb", buffering=0)
    try:
        for raw in f:
            line = raw.decode("utf-8").strip()
            if not line:
                continue
            try:
                req = json.loads(line)
                cmd = req.get("cmd")
                if cmd == "new_game":
                    view = session.new_game(
                        human_seat=int(req.get("human_seat", 0)),
                        seed=req.get("seed"),
                    )
                    resp = {"ok": True, "view": view}
                elif cmd == "step":
                    view = session.step(req["action"])
                    resp = {"ok": True, "view": view}
                elif cmd == "view":
                    if session.state is None:
                        resp = {"ok": False, "error": "no game"}
                    else:
                        resp = {"ok": True, "view": view_for(session.state, session.human_seat)}
                else:
                    resp = {"ok": False, "error": f"unknown cmd {cmd}"}
            except Exception as e:
                resp = {"ok": False, "error": f"{type(e).__name__}: {e}"}
            f.write((json.dumps(resp) + "\n").encode("utf-8"))
    finally:
        try:
            conn.close()
        except Exception:
            pass


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", required=True, type=str)
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=5555)
    ap.add_argument("--hidden", type=int, default=256)
    ap.add_argument("--n-layers", type=int, default=3)
    args = ap.parse_args()

    net = PolicyValueNet(hidden=args.hidden, n_layers=args.n_layers)
    net.load_state_dict(torch.load(args.ckpt, map_location="cpu"))
    net.eval()

    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((args.host, args.port))
    srv.listen(4)
    print(f"Durak AI server listening on {args.host}:{args.port}  (ckpt={args.ckpt})")
    try:
        while True:
            conn, addr = srv.accept()
            print(f"  client {addr}")
            t = threading.Thread(target=handle_client, args=(conn, net), daemon=True)
            t.start()
    except KeyboardInterrupt:
        print("shutting down")
    finally:
        srv.close()


if __name__ == "__main__":
    main()
