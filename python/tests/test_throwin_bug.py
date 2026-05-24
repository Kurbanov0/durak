"""Regression: attacker must NOT be allowed to throw in a card when the
defender, having beaten every attack so far, currently holds no cards."""
from durak.cards import Card, Suit
from durak.game import GameState, GameConfig, Phase, Action, ActionType


def test_no_throw_in_when_defender_empty():
    g = GameState.new(GameConfig(seed=0))
    trump = Suit.SPADES
    g.trump_suit = trump
    g.deck = []
    g.attacker = 0
    g.defender = 1
    # Construct: defender has exactly one card, can beat the attack. Attacker
    # holds a rank-matching second card. After successful defence, the
    # defender's hand is empty — throwing in would be unfair.
    g.hands = [
        [Card(2, Suit.HEARTS), Card(2, Suit.DIAMONDS)],  # 8♥, 8♦
        [Card(5, Suit.HEARTS)],                          # J♥ — beats 8♥
    ]
    g.table_attacks = []
    g.table_defends = []
    g.phase = Phase.ATTACK
    g.to_act = 0
    g.bout_defender_start_hand = 1  # defender started this bout with 1 card

    g.step(Action(ActionType.PLAY_CARD, Card(2, Suit.HEARTS)))   # attack 8♥
    g.step(Action(ActionType.PLAY_CARD, Card(5, Suit.HEARTS)))   # defend J♥
    # Defender now has zero cards; attacker is in THROW_IN. Only END is legal.
    legal = g.legal_actions()
    assert legal == [Action(ActionType.END)], (
        f"defender has 0 cards but extra throws are still offered: {legal}"
    )
