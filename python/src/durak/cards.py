"""Card primitives for 36-card Durak deck (6..A x 4 suits)."""
from __future__ import annotations
from dataclasses import dataclass
from enum import IntEnum

# Ranks: 6=0, 7=1, 8=2, 9=3, 10=4, J=5, Q=6, K=7, A=8
RANKS = ["6", "7", "8", "9", "10", "J", "Q", "K", "A"]
NUM_RANKS = len(RANKS)


class Suit(IntEnum):
    SPADES = 0
    HEARTS = 1
    DIAMONDS = 2
    CLUBS = 3


SUITS = list(Suit)
NUM_SUITS = len(SUITS)
DECK_SIZE = NUM_RANKS * NUM_SUITS  # 36


@dataclass(frozen=True, order=True)
class Card:
    """A card encoded as (rank_idx, suit). Ordering is by (rank, suit) for determinism."""
    rank: int  # 0..8
    suit: Suit

    @property
    def index(self) -> int:
        """Stable [0, 36) index: rank * 4 + suit."""
        return self.rank * NUM_SUITS + int(self.suit)

    @classmethod
    def from_index(cls, idx: int) -> "Card":
        if not 0 <= idx < DECK_SIZE:
            raise ValueError(f"Card index out of range: {idx}")
        return cls(rank=idx // NUM_SUITS, suit=Suit(idx % NUM_SUITS))

    def beats(self, other: "Card", trump: Suit) -> bool:
        """True if this card beats `other` given the trump suit (Durak rules)."""
        if self.suit == other.suit:
            return self.rank > other.rank
        if self.suit == trump and other.suit != trump:
            return True
        return False

    def __str__(self) -> str:
        suit_chars = {Suit.SPADES: "♠", Suit.HEARTS: "♥",
                      Suit.DIAMONDS: "♦", Suit.CLUBS: "♣"}
        return f"{RANKS[self.rank]}{suit_chars[self.suit]}"

    __repr__ = __str__


def full_deck() -> list[Card]:
    return [Card(rank=r, suit=s) for r in range(NUM_RANKS) for s in SUITS]
