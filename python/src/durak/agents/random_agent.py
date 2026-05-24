from __future__ import annotations
import random
from durak.game import GameState, Action


class RandomAgent:
    name = "random"

    def __init__(self, seed: int | None = None) -> None:
        self._rng = random.Random(seed)

    def act(self, state: GameState, player: int) -> Action:
        return self._rng.choice(state.legal_actions())
