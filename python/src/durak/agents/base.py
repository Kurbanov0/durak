from __future__ import annotations
from typing import Protocol
from durak.game import GameState, Action


class Agent(Protocol):
    name: str

    def act(self, state: GameState, player: int) -> Action:
        """Return one of `state.legal_actions()` for the given seat."""
        ...
