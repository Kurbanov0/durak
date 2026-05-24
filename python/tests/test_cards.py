from durak.cards import Card, Suit, RANKS, full_deck, DECK_SIZE


def test_deck_size_and_uniqueness():
    deck = full_deck()
    assert len(deck) == DECK_SIZE == 36
    assert len({c.index for c in deck}) == 36


def test_index_roundtrip():
    for i in range(DECK_SIZE):
        c = Card.from_index(i)
        assert c.index == i


def test_beats_same_suit():
    six_h = Card(0, Suit.HEARTS)
    seven_h = Card(1, Suit.HEARTS)
    trump = Suit.SPADES
    assert seven_h.beats(six_h, trump)
    assert not six_h.beats(seven_h, trump)


def test_trump_beats_nontrump():
    six_s = Card(0, Suit.SPADES)        # trump
    ace_h = Card(8, Suit.HEARTS)        # non-trump high
    trump = Suit.SPADES
    assert six_s.beats(ace_h, trump)
    assert not ace_h.beats(six_s, trump)


def test_nontrump_diff_suits_no_beat():
    ace_h = Card(8, Suit.HEARTS)
    six_d = Card(0, Suit.DIAMONDS)
    trump = Suit.SPADES
    # Different non-trump suits: neither beats the other (defender must use own suit or trump).
    assert not ace_h.beats(six_d, trump)
    assert not six_d.beats(ace_h, trump)


def test_higher_trump_beats_lower_trump():
    six_s = Card(0, Suit.SPADES)
    ace_s = Card(8, Suit.SPADES)
    trump = Suit.SPADES
    assert ace_s.beats(six_s, trump)
    assert not six_s.beats(ace_s, trump)
