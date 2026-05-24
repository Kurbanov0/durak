"""
A simple but sensible Durak heuristic. It is *not* meant to be optimal, only
a reasonable yardstick for the learner: any policy worth keeping should beat
this comfortably.

Rules of thumb:
  ATTACK / THROW_IN  : prefer the lowest non-trump card; never lead a trump
                       unless that is all we hold or the opponent is nearly
                       out of cards.
  DEFEND             : beat with the lowest card that works, preferring
                       non-trumps over trumps.
  TAKE               : take when the only defence is an expensive trump and
                       the deck is mostly drained (cards in hand are
                       precious late-game).
  THROW_AT_TAKER     : pile any low rank-matching card we have.
  END                : after a successful defence with nothing matching, end.
"""
from __future__ import annotations
from durak.game import GameState, Phase, Action, ActionType
from durak.cards import Card, Suit


class HeuristicAgent:
    name = "heuristic"

    def act(self, state: GameState, player: int) -> Action:
        legal = state.legal_actions()
        trump = state.trump_suit

        if state.phase == Phase.ATTACK:
            return Action(ActionType.PLAY_CARD, _cheapest_attack_card(legal, trump))

        if state.phase == Phase.THROW_IN:
            non_end = [a for a in legal if a.type == ActionType.PLAY_CARD]
            if not non_end:
                return Action(ActionType.END)
            # Throw the cheapest matching card; if the only option is trump,
            # prefer to end and bank the trump.
            best = _cheapest_attack_card(non_end, trump)
            if best.suit == trump:
                return Action(ActionType.END)
            return Action(ActionType.PLAY_CARD, best)

        if state.phase == Phase.THROW_AT_TAKER:
            non_end = [a for a in legal if a.type == ActionType.PLAY_CARD]
            if not non_end:
                return Action(ActionType.END)
            # Always pile the cheapest non-trump; never give away trumps to a taker.
            non_trump = [a for a in non_end if a.card.suit != trump]  # type: ignore[union-attr]
            if non_trump:
                best_action = min(non_trump, key=lambda a: a.card.rank)  # type: ignore[union-attr]
                return best_action
            return Action(ActionType.END)

        if state.phase == Phase.DEFEND:
            plays = [a for a in legal if a.type == ActionType.PLAY_CARD]
            if not plays:
                return Action(ActionType.TAKE)
            # Cheapest defending card; non-trump preferred.
            non_trump = [a for a in plays if a.card.suit != trump]  # type: ignore[union-attr]
            pool = non_trump if non_trump else plays
            cheapest = min(pool, key=lambda a: (a.card.suit == trump, a.card.rank))  # type: ignore[union-attr]
            # If the only beat is an expensive trump (J or higher) AND the deck is mostly empty,
            # take instead — expensive trumps are too valuable late-game.
            if cheapest.card.suit == trump and cheapest.card.rank >= 5 and len(state.deck) <= 4:  # type: ignore[union-attr]
                return Action(ActionType.TAKE)
            return cheapest

        # GAME_OVER (shouldn't be queried)
        return legal[0]


def _cheapest_attack_card(legal_actions, trump: Suit) -> Card:
    plays = [a for a in legal_actions if a.type == ActionType.PLAY_CARD]
    # Sort by (is_trump, rank) — non-trumps first, then by rank ascending.
    plays.sort(key=lambda a: (a.card.suit == trump, a.card.rank))  # type: ignore[union-attr]
    return plays[0].card  # type: ignore[return-value]
