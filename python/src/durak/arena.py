"""
Arena: play games between two agents, alternating seats, return aggregate stats.
"""
from __future__ import annotations
from dataclasses import dataclass
import math
import random
from typing import Iterable

from durak.game import GameState, GameConfig
from durak.agents.base import Agent


@dataclass
class MatchResult:
    games: int
    wins_a: int
    wins_b: int
    draws: int

    @property
    def winrate_a(self) -> float:
        if self.games == 0:
            return 0.0
        return (self.wins_a + 0.5 * self.draws) / self.games

    def __str__(self) -> str:
        return (
            f"games={self.games}  A wins={self.wins_a}  B wins={self.wins_b}  "
            f"draws={self.draws}  A score={self.winrate_a:.3f}  "
            f"elo_diff={elo_diff(self.winrate_a):+.0f}"
        )


def play_one_game(agent_a: Agent, agent_b: Agent, seed: int, agent_a_seat: int) -> int | None:
    """Play one game; agent_a sits in seat `agent_a_seat`. Return winner (0/1) or None for draw."""
    state = GameState.new(GameConfig(seed=seed))
    agents = [None, None]
    agents[agent_a_seat] = agent_a
    agents[1 - agent_a_seat] = agent_b
    while not state.is_terminal():
        actor = agents[state.to_act]
        action = actor.act(state, state.to_act)
        state.step(action)
    if state.is_draw:
        return None
    return state.winner


def match(agent_a: Agent, agent_b: Agent, n_games: int, seed: int = 0) -> MatchResult:
    """Play n_games; alternate seats so each side plays first ~half the time."""
    rng = random.Random(seed)
    wins_a = wins_b = draws = 0
    for i in range(n_games):
        a_seat = i % 2
        game_seed = rng.randrange(1 << 31)
        winner = play_one_game(agent_a, agent_b, game_seed, agent_a_seat=a_seat)
        if winner is None:
            draws += 1
        elif winner == a_seat:
            wins_a += 1
        else:
            wins_b += 1
    return MatchResult(games=n_games, wins_a=wins_a, wins_b=wins_b, draws=draws)


def elo_diff(winrate: float) -> float:
    """Convert a win-rate (with draws as 0.5) into an ELO rating difference."""
    p = max(min(winrate, 0.999), 0.001)
    return -400.0 * math.log10(1.0 / p - 1.0)
