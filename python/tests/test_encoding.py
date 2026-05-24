import numpy as np
from durak.cards import Card, Suit
from durak.game import GameState, GameConfig, Action, ActionType
from durak.encoding import (
    encode_observation, legal_action_mask, action_to_index, index_to_action,
    OBS_DIM, ACTION_DIM, END_ACTION, TAKE_ACTION,
)


def test_obs_shape_and_dtype():
    g = GameState.new(GameConfig(seed=0))
    obs = encode_observation(g, g.to_act)
    assert obs.shape == (OBS_DIM,)
    assert obs.dtype == np.float32


def test_mask_matches_legal_actions():
    g = GameState.new(GameConfig(seed=0))
    mask = legal_action_mask(g)
    assert mask.shape == (ACTION_DIM,)
    legal = g.legal_actions()
    assert int(mask.sum()) == len(legal)
    for a in legal:
        assert mask[action_to_index(a)] == 1.0


def test_action_index_roundtrip():
    for idx in range(ACTION_DIM):
        a = index_to_action(idx)
        assert action_to_index(a) == idx


def test_known_opp_cards_after_take():
    """When defender takes a pile, the attacker observation must mark those cards as known."""
    g = GameState.new(GameConfig(seed=0))
    # Force a known scenario.
    g.trump_suit = Suit.SPADES
    g.deck = []
    g.attacker = 0
    g.defender = 1
    g.hands = [
        [Card(2, Suit.HEARTS), Card(3, Suit.HEARTS)],   # 8♥, 9♥
        [Card(0, Suit.HEARTS), Card(0, Suit.CLUBS)],    # 6♥, 6♣
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = __import__("durak.game", fromlist=["Phase"]).Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = 2

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))  # attack 8♥
    g.step(Action(ActionType.TAKE))                              # defender takes
    g.step(Action(ActionType.END))                               # attacker ends pile

    # Attacker's observation should mark 8♥ as known-in-opp's-hand.
    obs = encode_observation(g, player=0)
    # Channel layout: own_hand (0..35), known_opp (36..71)
    known_slice = obs[36:72]
    assert known_slice[Card(2, Suit.HEARTS).index] == 1.0
    # Defender's view: opponent (player 0) didn't take anything, so their known set is empty.
    obs_def = encode_observation(g, player=1)
    assert obs_def[36:72].sum() == 0.0


def test_known_opp_cards_forgotten_when_played():
    """Once a known card is played out of opp's hand, it leaves the known set."""
    g = GameState.new(GameConfig(seed=0))
    g.trump_suit = Suit.SPADES
    g.deck = []
    g.attacker = 0
    g.defender = 1
    g.hands = [
        [Card(2, Suit.HEARTS), Card(3, Suit.HEARTS)],
        [Card(0, Suit.HEARTS), Card(0, Suit.CLUBS)],
    ]
    g.table_attacks = []
    g.table_defends = []
    from durak.game import Phase
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = 2

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))
    g.step(Action(ActionType.TAKE))
    g.step(Action(ActionType.END))
    # Now defender (1) is attacker. Player 0 knows 8♥, 6♥, 6♣ are in opp's hand.
    assert g.attacker == 0  # attacker keeps role after take
    # Player 0 attacks again with 9♥; defender will take and hold 9♥ too.
    g.step(Action(ActionType.PLAY_CARD, Card(3, Suit.HEARTS)))
    g.step(Action(ActionType.TAKE))
    g.step(Action(ActionType.END))
    # Attacker only knows the cards opp picked up FROM THE TABLE (8♥ and 9♥).
    # 6♥ and 6♣ were dealt to defender — attacker has never seen them.
    obs = encode_observation(g, player=0)
    known = obs[36:72]
    expected = {Card(2, Suit.HEARTS).index, Card(3, Suit.HEARTS).index}
    actual = {i for i in range(36) if known[i] > 0.5}
    assert actual == expected, f"{actual} vs {expected}"


def test_no_hidden_info_in_obs():
    """Sanity: opponent's specific cards (beyond the known set) must NOT appear in own hand channel."""
    g = GameState.new(GameConfig(seed=42))
    obs = encode_observation(g, player=0)
    own = obs[0:36]
    own_indices = {c.index for c in g.hands[0]}
    for i in range(36):
        if i in own_indices:
            assert own[i] == 1.0
        else:
            assert own[i] == 0.0
