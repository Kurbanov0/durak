extends RefCounted
class_name DurakCards

## Card index helpers, mirroring src/durak/cards.py
##   index = rank * 4 + suit
##   suits: 0 SPADES, 1 HEARTS, 2 DIAMONDS, 3 CLUBS
##   ranks: 0..8  -> 6,7,8,9,10,J,Q,K,A

const RANKS := ["6", "7", "8", "9", "10", "J", "Q", "K", "A"]
const SUIT_GLYPHS := ["♠", "♥", "♦", "♣"]
const SUIT_NAMES := ["spades", "hearts", "diamonds", "clubs"]

static func rank_of(card_index: int) -> int:
    return card_index / 4

static func suit_of(card_index: int) -> int:
    return card_index % 4

static func display(card_index: int) -> String:
    return "%s%s" % [RANKS[rank_of(card_index)], SUIT_GLYPHS[suit_of(card_index)]]

static func is_trump(card_index: int, trump_suit: int) -> bool:
    return suit_of(card_index) == trump_suit
