"""Wrap a PolicyValueNet checkpoint as an Agent for arena play."""
from __future__ import annotations
import torch
from durak.encoding import encode_observation, legal_action_mask, index_to_action
from durak.game import GameState, Action
from durak.net import PolicyValueNet


class NetAgent:
    def __init__(self, net: PolicyValueNet, deterministic: bool = True, name: str = "net") -> None:
        self.net = net
        self.net.eval()
        self.deterministic = deterministic
        self.name = name

    def act(self, state: GameState, player: int) -> Action:
        device = next(self.net.parameters()).device
        obs = torch.from_numpy(encode_observation(state, player)).unsqueeze(0).to(device)
        mask = torch.from_numpy(legal_action_mask(state)).unsqueeze(0).to(device)
        action_idx, _, _ = self.net.act(obs, mask, deterministic=self.deterministic)
        return index_to_action(int(action_idx.item()))
