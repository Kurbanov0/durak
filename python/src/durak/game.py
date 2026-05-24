"""
Подкидной дурак (Throw-in Durak), 1v1, 36-card deck.

State machine
-------------
Phases (one player to act per state):

  ATTACK  : attacker plays a card to start/continue attack, or ENDs the bout
            if at least one pair is on the table and all attacks are defended.
  DEFEND  : defender must beat the earliest undefended attack card with one of
            their own, or call TAKE.
  THROW_IN: after a successful defence on at least one card, attacker may add
            another card whose rank already appears on the table, or END.
  THROW_AT_TAKER: defender called TAKE; attacker may pile more cards (rank
            already on table) up to the limit, or END. Defender does not act
            until the bout resolves.

End of bout
-----------
- If defender beat every attack and attacker ENDs: all table cards go to
  discard; bout was successful; defender becomes new attacker.
- If defender called TAKE and attacker ENDs: defender takes every card on the
  table into hand; attacker remains attacker for the next bout.

After each bout: refill phase. Attacker draws first up to 6, then defender,
from the deck. Trump card (visible at bottom) is the last card drawn.

Game end
--------
Once the deck is empty and a player has no cards, the bout is played out and
the game ends. The player still holding cards is the дурак (loser). If both
empty their hands on the same bout, it is a draw.
"""
from __future__ import annotations
from dataclasses import dataclass, field
from enum import IntEnum
import random

from durak.cards import Card, Suit, NUM_RANKS, NUM_SUITS, DECK_SIZE, full_deck


MAX_ATTACKS_PER_BOUT = 6
HAND_TARGET = 6


class Phase(IntEnum):
    ATTACK = 0          # attacker chooses an attack card or END (if table non-empty & all defended)
    DEFEND = 1          # defender chooses a card to beat earliest undefended, or TAKE
    THROW_IN = 2        # attacker throws extra rank-matching card, or END
    THROW_AT_TAKER = 3  # defender called TAKE; attacker piles more, or END
    GAME_OVER = 4


class ActionType(IntEnum):
    PLAY_CARD = 0
    END = 1   # "Бито" / "хватит подкидывать"
    TAKE = 2  # "Беру"


@dataclass(frozen=True)
class Action:
    type: ActionType
    card: Card | None = None  # set iff type == PLAY_CARD

    def __str__(self) -> str:
        if self.type == ActionType.PLAY_CARD:
            return f"PLAY {self.card}"
        return self.type.name


@dataclass
class GameConfig:
    seed: int | None = None
    max_attacks_per_bout: int = MAX_ATTACKS_PER_BOUT
    hand_target: int = HAND_TARGET


@dataclass
class GameState:
    """Mutable Durak game state. Use `GameState.new(config)` to start."""
    config: GameConfig
    rng: random.Random
    deck: list[Card]                  # cards still in stock; deck[-1] is the trump card (drawn last)
    trump_suit: Suit
    hands: list[list[Card]]           # hands[0], hands[1]
    discard: list[Card]
    attacker: int                     # 0 or 1
    defender: int                     # 1 - attacker
    table_attacks: list[Card]         # attack cards in order played
    table_defends: list[Card | None]  # parallel to table_attacks; None if undefended
    phase: Phase
    to_act: int                       # whose turn it is to act
    bout_defender_start_hand: int = 6 # defender's hand size at the moment this bout opened
    # known_opp_cards[p] = set of card indices that player p KNOWS are currently
    # in opponent (1-p)'s hand. Updated when opp picks up a take pile (we see what
    # they took) and when opp plays a known card (removed from the known set).
    known_opp_cards: list[set[int]] = field(default_factory=lambda: [set(), set()])
    winner: int | None = None         # set on GAME_OVER; None for draw, 0/1 for winner; loser is дурак
    is_draw: bool = False

    # ------------------------------------------------------------------ #
    # Construction
    # ------------------------------------------------------------------ #
    @classmethod
    def new(cls, config: GameConfig | None = None) -> "GameState":
        cfg = config or GameConfig()
        rng = random.Random(cfg.seed)
        deck = full_deck()
        rng.shuffle(deck)
        # Trump card = bottom of stock = drawn last = deck[0] in our pop-from-end model.
        # We store deck so that deck.pop() takes from the top; the trump is at index 0.
        trump_card = deck[0]
        trump_suit = trump_card.suit

        # Deal 6 to each (from the top of the stock, i.e. from the end).
        hands: list[list[Card]] = [[], []]
        for _ in range(cfg.hand_target):
            for p in (0, 1):
                hands[p].append(deck.pop())
        for h in hands:
            h.sort(key=lambda c: (c.suit, c.rank))

        attacker = _choose_first_attacker(hands, trump_suit)
        defender = 1 - attacker

        return cls(
            config=cfg,
            rng=rng,
            deck=deck,
            trump_suit=trump_suit,
            hands=hands,
            discard=[],
            attacker=attacker,
            defender=defender,
            table_attacks=[],
            table_defends=[],
            phase=Phase.ATTACK,
            to_act=attacker,
            bout_defender_start_hand=len(hands[1 - attacker]),
        )

    # ------------------------------------------------------------------ #
    # Helpers
    # ------------------------------------------------------------------ #
    def _ranks_on_table(self) -> set[int]:
        ranks: set[int] = set()
        for c in self.table_attacks:
            ranks.add(c.rank)
        for c in self.table_defends:
            if c is not None:
                ranks.add(c.rank)
        return ranks

    def _undefended_idx(self) -> int | None:
        """Index of earliest undefended attack, or None."""
        for i, d in enumerate(self.table_defends):
            if d is None:
                return i
        return None

    def _defender_hand_size(self) -> int:
        return len(self.hands[self.defender])

    def _max_table_attacks(self) -> int:
        """How many total attack cards may sit on the table this bout.

        Three caps apply simultaneously:
          - the hard ceiling (`max_attacks_per_bout`, normally 6),
          - the defender's hand size at the start of this bout (so they always
            had a chance to cover everything),
          - the number of cards the defender could still beat right now —
            already-defended attacks plus their current hand. Without this
            last cap, after a successful defence with their last card the
            attacker could still pile one more card that the defender has
            nothing to answer with, forcing a take.
        """
        already_defended = sum(1 for d in self.table_defends if d is not None)
        defender_capacity = already_defended + len(self.hands[self.defender])
        return min(
            self.config.max_attacks_per_bout,
            self.bout_defender_start_hand,
            defender_capacity,
        )

    # ------------------------------------------------------------------ #
    # Legal actions
    # ------------------------------------------------------------------ #
    def legal_actions(self) -> list[Action]:
        if self.phase == Phase.GAME_OVER:
            return []
        actor_hand = self.hands[self.to_act]

        if self.phase == Phase.ATTACK:
            # Opening attack: must play any card.
            actions = [Action(ActionType.PLAY_CARD, c) for c in actor_hand]
            return actions

        if self.phase == Phase.THROW_IN:
            actions: list[Action] = [Action(ActionType.END)]
            if len(self.table_attacks) >= self._max_table_attacks():
                return actions
            ranks = self._ranks_on_table()
            for c in actor_hand:
                if c.rank in ranks:
                    actions.append(Action(ActionType.PLAY_CARD, c))
            return actions

        if self.phase == Phase.THROW_AT_TAKER:
            actions: list[Action] = [Action(ActionType.END)]
            if len(self.table_attacks) >= self._max_table_attacks():
                return actions
            ranks = self._ranks_on_table()
            for c in actor_hand:
                if c.rank in ranks:
                    actions.append(Action(ActionType.PLAY_CARD, c))
            return actions

        if self.phase == Phase.DEFEND:
            actions: list[Action] = [Action(ActionType.TAKE)]
            i = self._undefended_idx()
            assert i is not None
            target = self.table_attacks[i]
            for c in actor_hand:
                if c.beats(target, self.trump_suit):
                    actions.append(Action(ActionType.PLAY_CARD, c))
            return actions

        return []

    # ------------------------------------------------------------------ #
    # Step
    # ------------------------------------------------------------------ #
    def step(self, action: Action) -> None:
        if self.phase == Phase.GAME_OVER:
            raise RuntimeError("Game is already over")
        legal = self.legal_actions()
        if action not in legal:
            raise ValueError(f"Illegal action {action}; legal={legal}; phase={self.phase.name}")

        if self.phase == Phase.ATTACK:
            assert action.type == ActionType.PLAY_CARD
            self._play_attack(action.card)  # type: ignore[arg-type]
            self.phase = Phase.DEFEND
            self.to_act = self.defender
            return

        if self.phase == Phase.THROW_IN:
            if action.type == ActionType.END:
                self._end_bout_successful()
                return
            assert action.type == ActionType.PLAY_CARD
            self._play_attack(action.card)  # type: ignore[arg-type]
            self.phase = Phase.DEFEND
            self.to_act = self.defender
            return

        if self.phase == Phase.THROW_AT_TAKER:
            if action.type == ActionType.END:
                self._end_bout_taken()
                return
            assert action.type == ActionType.PLAY_CARD
            # Add an undefended card; defender will take all at END.
            c = action.card
            assert c is not None
            self.hands[self.attacker].remove(c)
            self.table_attacks.append(c)
            self.table_defends.append(None)
            self.known_opp_cards[self.defender].discard(c.index)
            return

        if self.phase == Phase.DEFEND:
            if action.type == ActionType.TAKE:
                # Defender will take. Attacker may pile more rank-matching cards.
                self.phase = Phase.THROW_AT_TAKER
                self.to_act = self.attacker
                return
            assert action.type == ActionType.PLAY_CARD
            c = action.card
            assert c is not None
            i = self._undefended_idx()
            assert i is not None
            self.hands[self.defender].remove(c)
            self.table_defends[i] = c
            self.known_opp_cards[self.attacker].discard(c.index)
            # If everything is defended, attacker may throw in or end.
            if self._undefended_idx() is None:
                # If defender now has no cards AND deck cannot refill them past target,
                # we still let attacker decide; the end-of-bout step handles game-over.
                self.phase = Phase.THROW_IN
                self.to_act = self.attacker
            else:
                # More undefended attacks remain (only possible if attacker piled
                # multiple before; but in normal flow we go ATTACK->DEFEND->THROW_IN).
                self.to_act = self.defender
            return

    # ------------------------------------------------------------------ #
    # Bout resolution
    # ------------------------------------------------------------------ #
    def _play_attack(self, card: Card) -> None:
        self.hands[self.attacker].remove(card)
        self.table_attacks.append(card)
        self.table_defends.append(None)
        # If defender previously knew this card was in attacker's hand, forget it.
        self.known_opp_cards[self.defender].discard(card.index)

    def _end_bout_successful(self) -> None:
        # All table cards to discard; defender becomes attacker.
        for c in self.table_attacks:
            self.discard.append(c)
        for c in self.table_defends:
            if c is not None:
                self.discard.append(c)
        self.table_attacks.clear()
        self.table_defends.clear()
        new_attacker = self.defender
        self._refill_hands()
        self.attacker = new_attacker
        self.defender = 1 - new_attacker
        self._start_next_bout_or_end()

    def _end_bout_taken(self) -> None:
        # Defender takes all table cards.
        taken: list[Card] = []
        for c in self.table_attacks:
            taken.append(c)
        for c in self.table_defends:
            if c is not None:
                taken.append(c)
        self.hands[self.defender].extend(taken)
        self.hands[self.defender].sort(key=lambda c: (c.suit, c.rank))
        # Attacker now knows every card defender just picked up.
        for c in taken:
            self.known_opp_cards[self.attacker].add(c.index)
        self.table_attacks.clear()
        self.table_defends.clear()
        # Attacker stays attacker; defender stays defender.
        self._refill_hands()
        self._start_next_bout_or_end()

    def _refill_hands(self) -> None:
        """Refill in order: attacker first, then defender, up to hand_target."""
        for p in (self.attacker, self.defender):
            while len(self.hands[p]) < self.config.hand_target and self.deck:
                self.hands[p].append(self.deck.pop())
            self.hands[p].sort(key=lambda c: (c.suit, c.rank))

    def _start_next_bout_or_end(self) -> None:
        empty0 = len(self.hands[0]) == 0
        empty1 = len(self.hands[1]) == 0
        if not self.deck and (empty0 or empty1):
            if empty0 and empty1:
                self.is_draw = True
                self.winner = None
            else:
                # The one with cards is the loser. winner is the empty-handed one.
                self.winner = 0 if empty0 else 1
            self.phase = Phase.GAME_OVER
            return
        # If somehow current attacker is empty but defender isn't, the empty one
        # has effectively won; but per rules, game ends only when deck is empty.
        # Here deck is non-empty so refill should have prevented an empty hand...
        # except if the deck ran out mid-bout. After refill above, if attacker is
        # empty and deck is empty, defender becomes the дурак.
        self.phase = Phase.ATTACK
        self.to_act = self.attacker
        self.bout_defender_start_hand = len(self.hands[self.defender])

    # ------------------------------------------------------------------ #
    # Misc
    # ------------------------------------------------------------------ #
    def is_terminal(self) -> bool:
        return self.phase == Phase.GAME_OVER

    def reward(self, player: int) -> float:
        """+1 win, -1 loss, 0 draw or non-terminal."""
        if not self.is_terminal():
            return 0.0
        if self.is_draw:
            return 0.0
        return 1.0 if self.winner == player else -1.0


def _choose_first_attacker(hands: list[list[Card]], trump: Suit) -> int:
    """Player with the lowest trump goes first. If neither has a trump, player 0."""
    best: tuple[int, int] | None = None  # (rank, player)
    for p in (0, 1):
        for c in hands[p]:
            if c.suit == trump:
                if best is None or c.rank < best[0]:
                    best = (c.rank, p)
    return best[1] if best is not None else 0
