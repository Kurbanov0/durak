"""
Self-play rollout collection.

A single self-play game produces transitions for two seats. For each seat we
record (obs, mask, action, log_prob, value, terminal_reward). Because Durak
has only a terminal reward, advantages and returns are computed per-seat using
GAE on the reduced trajectory of that seat's decision points.
"""
from __future__ import annotations
from dataclasses import dataclass, field
import numpy as np
import torch

from durak.encoding import encode_observation, legal_action_mask, index_to_action, OBS_DIM, ACTION_DIM
from durak.game import GameState, GameConfig
from durak.net import PolicyValueNet


@dataclass
class SeatTrajectory:
    obs: list[np.ndarray] = field(default_factory=list)
    masks: list[np.ndarray] = field(default_factory=list)
    actions: list[int] = field(default_factory=list)
    log_probs: list[float] = field(default_factory=list)
    values: list[float] = field(default_factory=list)
    final_reward: float = 0.0


def collect_game(
    learner: PolicyValueNet,
    opponent: PolicyValueNet,
    learner_seat: int,
    seed: int,
) -> SeatTrajectory:
    """Play one game: `learner` in seat `learner_seat`, `opponent` in the other.
    Return the learner's trajectory. (Opponent transitions are discarded.)"""
    state = GameState.new(GameConfig(seed=seed))
    nets = [None, None]
    nets[learner_seat] = learner
    nets[1 - learner_seat] = opponent
    traj = SeatTrajectory()

    while not state.is_terminal():
        actor_seat = state.to_act
        net = nets[actor_seat]
        obs_np = encode_observation(state, actor_seat)
        mask_np = legal_action_mask(state)
        obs_t = torch.from_numpy(obs_np).unsqueeze(0)
        mask_t = torch.from_numpy(mask_np).unsqueeze(0)
        action_t, logp_t, value_t = net.act(obs_t, mask_t, deterministic=False)
        action_idx = int(action_t.item())

        if actor_seat == learner_seat:
            traj.obs.append(obs_np)
            traj.masks.append(mask_np)
            traj.actions.append(action_idx)
            traj.log_probs.append(float(logp_t.item()))
            traj.values.append(float(value_t.item()))

        state.step(index_to_action(action_idx))

    traj.final_reward = state.reward(learner_seat)
    return traj


@dataclass
class Batch:
    obs: torch.Tensor       # (N, OBS_DIM)
    masks: torch.Tensor     # (N, ACTION_DIM)
    actions: torch.Tensor   # (N,)
    old_log_probs: torch.Tensor  # (N,)
    advantages: torch.Tensor     # (N,)
    returns: torch.Tensor        # (N,)


def trajectories_to_batch(
    trajs: list[SeatTrajectory], gamma: float = 0.99, gae_lambda: float = 0.95
) -> Batch:
    """Compute GAE advantages + returns per seat trajectory and concatenate."""
    all_obs, all_masks, all_actions, all_logp, all_adv, all_ret = [], [], [], [], [], []
    for t in trajs:
        T = len(t.actions)
        if T == 0:
            continue
        values = np.array(t.values + [0.0], dtype=np.float32)  # bootstrap with 0 (terminal)
        rewards = np.zeros(T, dtype=np.float32)
        rewards[-1] = t.final_reward
        # GAE
        adv = np.zeros(T, dtype=np.float32)
        gae = 0.0
        for k in reversed(range(T)):
            delta = rewards[k] + gamma * values[k + 1] - values[k]
            gae = delta + gamma * gae_lambda * gae
            adv[k] = gae
        ret = adv + np.array(t.values, dtype=np.float32)

        all_obs.append(np.stack(t.obs))
        all_masks.append(np.stack(t.masks))
        all_actions.append(np.array(t.actions, dtype=np.int64))
        all_logp.append(np.array(t.log_probs, dtype=np.float32))
        all_adv.append(adv)
        all_ret.append(ret)

    return Batch(
        obs=torch.from_numpy(np.concatenate(all_obs)),
        masks=torch.from_numpy(np.concatenate(all_masks)),
        actions=torch.from_numpy(np.concatenate(all_actions)),
        old_log_probs=torch.from_numpy(np.concatenate(all_logp)),
        advantages=torch.from_numpy(np.concatenate(all_adv)),
        returns=torch.from_numpy(np.concatenate(all_ret)),
    )
