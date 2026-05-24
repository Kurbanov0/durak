"""
Console human-vs-AI Durak. Useful for sanity-checking a checkpoint without Godot.

Usage:
    uv run python -m durak.play_cli --ckpt checkpoints/net_final.pt
"""
from __future__ import annotations
import argparse

import torch

from durak.agents.net_agent import NetAgent
from durak.cards import Card, RANKS, Suit
from durak.game import GameState, GameConfig, Phase, ActionType, Action
from durak.net import PolicyValueNet


SUIT_CHARS = {Suit.SPADES: "S", Suit.HEARTS: "H", Suit.DIAMONDS: "D", Suit.CLUBS: "C"}


def card_str(c: Card) -> str:
    return f"{RANKS[c.rank]}{SUIT_CHARS[c.suit]}"


def render(state: GameState, human_seat: int) -> None:
    opp = 1 - human_seat
    print()
    print("=" * 70)
    print(f"trump: {SUIT_CHARS[state.trump_suit]}  trump_card: "
          f"{card_str(state.deck[0]) if state.deck else '-'}  "
          f"deck: {len(state.deck)}  opp_hand: {len(state.hands[opp])}  "
          f"phase: {state.phase.name}  attacker: {'me' if state.attacker == human_seat else 'opp'}")
    table = []
    for atk, dfd in zip(state.table_attacks, state.table_defends):
        if dfd is None:
            table.append(f"{card_str(atk)}/_")
        else:
            table.append(f"{card_str(atk)}/{card_str(dfd)}")
    print(f"table: [{', '.join(table) if table else '(empty)'}]")
    if state.known_opp_cards[human_seat]:
        known = sorted(state.known_opp_cards[human_seat])
        known_strs = [card_str(Card.from_index(i)) for i in known]
        print(f"known in opp hand: {known_strs}")
    hand = sorted(state.hands[human_seat], key=lambda c: (c.suit, c.rank))
    print(f"my hand: {[card_str(c) for c in hand]}")


def prompt_action(state: GameState) -> Action:
    legal = state.legal_actions()
    print("\nLegal:")
    for i, a in enumerate(legal):
        if a.type == ActionType.PLAY_CARD:
            print(f"  [{i}] PLAY {card_str(a.card)}")
        else:
            print(f"  [{i}] {a.type.name}")
    while True:
        s = input("> ").strip()
        if not s:
            continue
        try:
            return legal[int(s)]
        except (ValueError, IndexError):
            print("invalid")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", required=True)
    ap.add_argument("--seed", type=int, default=None)
    ap.add_argument("--seat", type=int, default=0, choices=[0, 1])
    ap.add_argument("--hidden", type=int, default=256)
    ap.add_argument("--n-layers", type=int, default=3)
    ap.add_argument("--ai-stochastic", action="store_true",
                    help="have the AI sample actions (default: argmax)")
    args = ap.parse_args()

    net = PolicyValueNet(hidden=args.hidden, n_layers=args.n_layers)
    net.load_state_dict(torch.load(args.ckpt, map_location="cpu"))
    net.eval()
    ai = NetAgent(net, deterministic=not args.ai_stochastic)

    state = GameState.new(GameConfig(seed=args.seed))
    while not state.is_terminal():
        if state.to_act == args.seat:
            render(state, args.seat)
            action = prompt_action(state)
        else:
            action = ai.act(state, state.to_act)
            print(f"\nAI plays: {action}")
        state.step(action)

    render(state, args.seat)
    if state.is_draw:
        print("\nDRAW")
    elif state.winner == args.seat:
        print("\nYou WIN — opponent is the дурак.")
    else:
        print("\nYou LOSE — you are the дурак.")


if __name__ == "__main__":
    main()
