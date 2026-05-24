"""
Policy + value network for Durak. Small MLP — Durak's observation is sparse
(36-bin card channels), so a wide-ish 3-layer net is plenty to start.

Action masking is applied to logits *inside* the network: illegal actions get
their logits set to a large negative value before softmax / log-softmax.
"""
from __future__ import annotations
import torch
import torch.nn as nn
import torch.nn.functional as F

from durak.encoding import OBS_DIM, ACTION_DIM


_MASK_FILL = -1e9


class PolicyValueNet(nn.Module):
    def __init__(self, hidden: int = 256, n_layers: int = 3) -> None:
        super().__init__()
        layers: list[nn.Module] = []
        in_dim = OBS_DIM
        for _ in range(n_layers):
            layers += [nn.Linear(in_dim, hidden), nn.LayerNorm(hidden), nn.ReLU()]
            in_dim = hidden
        self.trunk = nn.Sequential(*layers)
        self.policy_head = nn.Linear(hidden, ACTION_DIM)
        self.value_head = nn.Linear(hidden, 1)

    def forward(self, obs: torch.Tensor, mask: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
        """obs: (B, OBS_DIM); mask: (B, ACTION_DIM) with 1 for legal, 0 for illegal.

        Returns (logits, value) where logits already have illegal entries masked
        to a large negative number.
        """
        h = self.trunk(obs)
        raw_logits = self.policy_head(h)
        logits = raw_logits.masked_fill(mask < 0.5, _MASK_FILL)
        value = self.value_head(h).squeeze(-1)
        return logits, value

    @torch.no_grad()
    def act(self, obs: torch.Tensor, mask: torch.Tensor, deterministic: bool = False) -> tuple[torch.Tensor, torch.Tensor, torch.Tensor]:
        """Sample (or argmax) one action per row. Returns (action, log_prob, value)."""
        logits, value = self.forward(obs, mask)
        if deterministic:
            action = logits.argmax(dim=-1)
        else:
            probs = F.softmax(logits, dim=-1)
            action = torch.multinomial(probs, num_samples=1).squeeze(-1)
        log_prob = F.log_softmax(logits, dim=-1).gather(-1, action.unsqueeze(-1)).squeeze(-1)
        return action, log_prob, value
