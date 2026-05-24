"""
A simple league of past frozen checkpoints. The current learner plays mostly
against itself, but with some probability against an older snapshot — this
prevents cycle-style collapse in self-play.
"""
from __future__ import annotations
import copy
import random
from collections import deque

from durak.net import PolicyValueNet


class League:
    def __init__(self, capacity: int = 8, opponent_prob: float = 0.5, seed: int = 0) -> None:
        self.capacity = capacity
        self.opponent_prob = opponent_prob
        self._pool: deque[PolicyValueNet] = deque(maxlen=capacity)
        self._rng = random.Random(seed)

    def snapshot(self, net: PolicyValueNet) -> None:
        """Store a frozen copy of the current learner."""
        clone = copy.deepcopy(net)
        clone.eval()
        for p in clone.parameters():
            p.requires_grad_(False)
        self._pool.append(clone)

    def sample_opponent(self, current: PolicyValueNet) -> PolicyValueNet:
        if not self._pool or self._rng.random() > self.opponent_prob:
            return current
        return self._rng.choice(list(self._pool))

    def __len__(self) -> int:
        return len(self._pool)
