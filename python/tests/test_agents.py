"""Sanity: heuristic should comfortably beat random."""
from durak.agents import RandomAgent, HeuristicAgent
from durak.arena import match


def test_heuristic_beats_random():
    res = match(HeuristicAgent(), RandomAgent(seed=1), n_games=200, seed=42)
    # We expect a clear advantage — anything above 0.7 is convincing, but allow margin.
    assert res.winrate_a > 0.65, f"heuristic only scored {res.winrate_a:.3f} vs random; {res}"
