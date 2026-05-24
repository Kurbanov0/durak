"""Tests for the Durak game state machine."""
import random
import pytest
from durak.cards import Card, Suit
from durak.game import (
    GameState, GameConfig, Phase, ActionType, Action,
)


def _new(seed: int = 0) -> GameState:
    return GameState.new(GameConfig(seed=seed))


def test_initial_state_invariants():
    g = _new(seed=42)
    assert len(g.hands[0]) == 6
    assert len(g.hands[1]) == 6
    # 36 - 12 dealt = 24 remain in stock (including trump card at bottom).
    assert len(g.deck) == 24
    assert g.phase == Phase.ATTACK
    assert g.attacker in (0, 1)
    assert g.defender == 1 - g.attacker
    assert g.to_act == g.attacker
    # Trump card is at deck[0] (the very bottom).
    assert g.deck[0].suit == g.trump_suit
    # No duplicates anywhere.
    all_cards = list(g.deck) + list(g.hands[0]) + list(g.hands[1])
    assert len({c.index for c in all_cards}) == 36


def test_first_attacker_has_lowest_trump():
    # Try many seeds; verify first attacker really holds the lowest trump
    # (or, if no one has any trump, attacker is player 0).
    for s in range(50):
        g = _new(seed=s)
        trumps_per_player = [
            [c for c in g.hands[p] if c.suit == g.trump_suit]
            for p in (0, 1)
        ]
        all_trumps = trumps_per_player[0] + trumps_per_player[1]
        if not all_trumps:
            assert g.attacker == 0
            continue
        lowest = min(all_trumps, key=lambda c: c.rank)
        owner = 0 if lowest in trumps_per_player[0] else 1
        assert g.attacker == owner, f"seed={s}"


def test_legal_actions_attack_phase():
    g = _new(seed=1)
    actions = g.legal_actions()
    # All hand cards are legal as opening attack; no END/TAKE here.
    assert all(a.type == ActionType.PLAY_CARD for a in actions)
    assert len(actions) == len(g.hands[g.attacker])


def test_defend_with_higher_same_suit():
    """Manually craft a defend scenario."""
    g = _new(seed=3)
    # Force a deterministic situation: clear hands and hand-craft.
    trump = Suit.SPADES
    g.trump_suit = trump
    g.deck = []  # no refill
    # Attacker = 0
    g.attacker = 0
    g.defender = 1
    g.hands = [
        [Card(2, Suit.HEARTS)],  # 8♥
        [Card(5, Suit.HEARTS), Card(0, Suit.SPADES)],  # J♥, 6♠ (trump)
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = len(g.hands[g.defender])
    # Attacker plays 8♥
    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))
    assert g.phase == Phase.DEFEND
    assert g.to_act == 1
    legal = g.legal_actions()
    types = {a.type for a in legal}
    assert ActionType.TAKE in types
    cards = {a.card for a in legal if a.type == ActionType.PLAY_CARD}
    # J♥ beats 8♥ (same suit, higher); 6♠ beats it (trump).
    assert Card(5, Suit.HEARTS) in cards
    assert Card(0, Suit.SPADES) in cards
    assert len(cards) == 2


def test_defend_take_then_throw_in_then_end():
    g = _new(seed=4)
    trump = Suit.SPADES
    g.trump_suit = trump
    g.deck = []
    g.attacker = 0
    g.defender = 1
    g.hands = [
        [Card(2, Suit.HEARTS), Card(2, Suit.DIAMONDS)],   # 8♥, 8♦
        [Card(0, Suit.HEARTS), Card(0, Suit.CLUBS)],      # 6♥, 6♣ — can't beat 8♥
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = len(g.hands[g.defender])

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))  # attack 8♥
    g.step(Action(ActionType.TAKE))                              # defender takes
    assert g.phase == Phase.THROW_AT_TAKER
    assert g.to_act == 0
    # Attacker can pile 8♦ (rank match) or END.
    legal = g.legal_actions()
    assert Action(ActionType.END) in legal
    assert Action(ActionType.PLAY_CARD, Card(2, Suit.DIAMONDS)) in legal

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.DIAMONDS)))
    g.step(Action(ActionType.END))
    # Defender takes both 8s; deck empty, attacker is empty -> game over, attacker wins.
    assert g.phase == Phase.GAME_OVER
    assert g.winner == 0
    assert sorted(c.index for c in g.hands[1]) == sorted(
        c.index for c in [
            Card(0, Suit.HEARTS), Card(0, Suit.CLUBS),
            Card(2, Suit.HEARTS), Card(2, Suit.DIAMONDS),
        ]
    )


def test_successful_defence_swaps_roles():
    g = _new(seed=5)
    trump = Suit.SPADES
    g.trump_suit = trump
    g.deck = []
    g.attacker = 0
    g.defender = 1
    g.hands = [
        [Card(2, Suit.HEARTS), Card(0, Suit.DIAMONDS)],  # 8♥, 6♦
        [Card(5, Suit.HEARTS), Card(1, Suit.DIAMONDS)],  # J♥, 7♦
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = len(g.hands[g.defender])

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))           # attack 8♥
    g.step(Action(ActionType.PLAY_CARD, Card(5, Suit.HEARTS)))           # defend J♥
    assert g.phase == Phase.THROW_IN
    g.step(Action(ActionType.END))                                        # бито
    # Now attacker should be old defender (1).
    assert g.attacker == 1
    assert g.defender == 0
    assert g.phase == Phase.ATTACK
    # Discard contains both played cards.
    assert len(g.discard) == 2


def test_max_attacks_per_bout_capped_by_defender_hand_size():
    g = _new(seed=6)
    g.trump_suit = Suit.SPADES
    g.deck = []
    g.attacker = 0
    g.defender = 1
    # Attacker has many 6s, defender has only 1 card to defend with.
    g.hands = [
        [Card(0, s) for s in Suit],  # four 6s
        [Card(0, Suit.SPADES)],      # 6♠ trump (we'll let attacker open with non-trump 6 instead — re-craft)
    ]
    # Re-craft so the attacker does NOT hold the trump 6, otherwise defender's 6♠ doesn't beat it cleanly.
    g.hands = [
        [Card(0, Suit.HEARTS), Card(0, Suit.DIAMONDS), Card(0, Suit.CLUBS)],
        [Card(0, Suit.SPADES)],  # one trump 6, can beat any non-trump 6
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = len(g.hands[g.defender])

    g.step(Action(ActionType.PLAY_CARD, Card(0, Suit.HEARTS)))
    # Defender can take or beat with 6♠.
    g.step(Action(ActionType.TAKE))
    # Now attacker may pile more 6s, but defender only has 1 card -> max table attacks
    # is min(6, 1 + already_defended(0)) = 1. So no more piling allowed.
    legal = g.legal_actions()
    assert legal == [Action(ActionType.END)]


def test_full_random_game_terminates_and_has_valid_outcome():
    """Run many random rollouts; verify the engine always terminates with a valid outcome."""
    rng = random.Random(123)
    for trial in range(50):
        g = GameState.new(GameConfig(seed=trial))
        steps = 0
        while not g.is_terminal():
            legal = g.legal_actions()
            assert legal, f"no legal actions at phase={g.phase} trial={trial}"
            g.step(rng.choice(legal))
            steps += 1
            assert steps < 5000, f"trial {trial} did not terminate"
        # Outcome consistency
        if g.is_draw:
            assert g.winner is None
            assert len(g.hands[0]) == 0 and len(g.hands[1]) == 0
        else:
            assert g.winner in (0, 1)
            loser = 1 - g.winner
            assert len(g.hands[loser]) > 0
            assert len(g.hands[g.winner]) == 0
        # Conservation of cards: hand0 + hand1 + deck + discard + table = 36
        total = (
            len(g.hands[0]) + len(g.hands[1]) +
            len(g.deck) + len(g.discard) +
            len(g.table_attacks) + sum(1 for d in g.table_defends if d is not None)
        )
        assert total == 36, f"trial {trial}: {total} cards accounted for"


def test_illegal_action_raises():
    g = _new(seed=7)
    with pytest.raises(ValueError):
        # END is not legal in opening ATTACK phase.
        g.step(Action(ActionType.END))


def test_reward_terminal():
    g = _new(seed=8)
    # Force a draw-ish terminal manually
    g.phase = Phase.GAME_OVER
    g.is_draw = True
    g.winner = None
    assert g.reward(0) == 0.0
    assert g.reward(1) == 0.0

    g.is_draw = False
    g.winner = 0
    assert g.reward(0) == 1.0
    assert g.reward(1) == -1.0
