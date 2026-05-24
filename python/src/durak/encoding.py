"""
Observation encoding for the RL agent.

Each observation is built from the perspective of a single player ("me"), and
contains ONLY information a human in that seat could see:

  - my hand (36)
  - cards I know are in opponent's hand (36)  — cards opp picked up from a take
  - discard pile (36)
  - attacks currently on table (36)
  - successful defends currently on table (36)
  - undefended attacks on table (36)         — derived, but useful as own channel
  - trump suit one-hot (4)
  - trump card identity (36)                  — visible at bottom of stock; zeros if drawn
  - opponent hand size (1, /6.0)
  - deck size remaining (1, /24.0)
  - phase one-hot over {ATTACK, DEFEND, THROW_IN, THROW_AT_TAKER} (4)
  - am-I-attacker (1)
  - am-I-to-act (1)
  - num attack cards on table (1, /6.0)
  - max attacks left this bout (1, /6.0)

Total = 36*6 + 4 + 36 + 1 + 1 + 4 + 1 + 1 + 1 + 1 = 266 floats.

Action space (38):
  0..35  : PLAY_CARD with that card index
  36     : END  (бито / хватит подкидывать)
  37     : TAKE (беру)
"""
from __future__ import annotations
import numpy as np

from durak.cards import DECK_SIZE, NUM_SUITS
from durak.game import GameState, Phase, Action, ActionType


OBS_DIM = 266
ACTION_DIM = 38
END_ACTION = 36
TAKE_ACTION = 37


def encode_observation(state: GameState, player: int) -> np.ndarray:
    """Build the float32 observation vector from `player`'s perspective."""
    obs = np.zeros(OBS_DIM, dtype=np.float32)
    opp = 1 - player
    cur = 0

    def write_card_set(card_indices) -> None:
        nonlocal cur
        for idx in card_indices:
            obs[cur + idx] = 1.0
        cur_advance(DECK_SIZE)

    def cur_advance(n: int) -> None:
        nonlocal cur
        cur += n

    # 1) my hand
    for c in state.hands[player]:
        obs[cur + c.index] = 1.0
    cur += DECK_SIZE

    # 2) cards I know are in opp's hand
    for idx in state.known_opp_cards[player]:
        obs[cur + idx] = 1.0
    cur += DECK_SIZE

    # 3) discard pile
    for c in state.discard:
        obs[cur + c.index] = 1.0
    cur += DECK_SIZE

    # 4) attacks on table (all of them)
    for c in state.table_attacks:
        obs[cur + c.index] = 1.0
    cur += DECK_SIZE

    # 5) defends on table
    for c in state.table_defends:
        if c is not None:
            obs[cur + c.index] = 1.0
    cur += DECK_SIZE

    # 6) undefended attacks (subset of #4 — explicit channel helps the net)
    for atk, dfd in zip(state.table_attacks, state.table_defends):
        if dfd is None:
            obs[cur + atk.index] = 1.0
    cur += DECK_SIZE

    # 7) trump suit one-hot
    obs[cur + int(state.trump_suit)] = 1.0
    cur += NUM_SUITS

    # 8) trump card identity (only while the trump card is still at bottom of stock)
    if state.deck:
        trump_card = state.deck[0]
        obs[cur + trump_card.index] = 1.0
    cur += DECK_SIZE

    # 9) opponent hand size, normalized
    obs[cur] = len(state.hands[opp]) / 6.0
    cur += 1

    # 10) deck size, normalized (max stock after deal is 24)
    obs[cur] = len(state.deck) / 24.0
    cur += 1

    # 11) phase one-hot
    phase_idx = {
        Phase.ATTACK: 0,
        Phase.DEFEND: 1,
        Phase.THROW_IN: 2,
        Phase.THROW_AT_TAKER: 3,
    }.get(state.phase, None)
    if phase_idx is not None:
        obs[cur + phase_idx] = 1.0
    cur += 4

    # 12) am-I-attacker
    obs[cur] = 1.0 if state.attacker == player else 0.0
    cur += 1

    # 13) am-I-to-act
    obs[cur] = 1.0 if state.to_act == player else 0.0
    cur += 1

    # 14) number of attack cards on table, normalized
    obs[cur] = len(state.table_attacks) / 6.0
    cur += 1

    # 15) max additional attacks possible this bout, normalized
    cap = min(state.config.max_attacks_per_bout, state.bout_defender_start_hand)
    remaining = max(0, cap - len(state.table_attacks))
    obs[cur] = remaining / 6.0
    cur += 1

    assert cur == OBS_DIM, f"obs builder produced {cur} floats, expected {OBS_DIM}"
    return obs


def legal_action_mask(state: GameState) -> np.ndarray:
    """Return a 0/1 float32 mask of size ACTION_DIM for the player to act."""
    mask = np.zeros(ACTION_DIM, dtype=np.float32)
    for a in state.legal_actions():
        mask[action_to_index(a)] = 1.0
    return mask


def action_to_index(action: Action) -> int:
    if action.type == ActionType.END:
        return END_ACTION
    if action.type == ActionType.TAKE:
        return TAKE_ACTION
    assert action.card is not None
    return action.card.index


def index_to_action(idx: int) -> Action:
    if idx == END_ACTION:
        return Action(ActionType.END)
    if idx == TAKE_ACTION:
        return Action(ActionType.TAKE)
    from durak.cards import Card  # local to avoid cycles in type-checkers
    return Action(ActionType.PLAY_CARD, Card.from_index(idx))
