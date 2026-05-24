"""
Vectorized self-play rollout.

Plays N games in parallel and batches their observations through the network
in a single forward pass per "tick". On a GPU this is ~10x faster than the
per-game loop in `rollout.py`; on CPU it still helps by amortizing Python
overhead.

Each game has a learner seat (0 or 1, alternated across the batch). At every
tick, we look at every still-alive game, group decisions by which network
(learner vs opponent) is to act, batch each group, and dispatch the chosen
actions back to the games.

For each game, only learner-side transitions are recorded.
"""
from __future__ import annotations
import numpy as np
import torch

from durak.encoding import encode_observation, legal_action_mask, index_to_action, OBS_DIM, ACTION_DIM
from durak.game import GameState, GameConfig
from durak.net import PolicyValueNet
from durak.train.rollout import SeatTrajectory


def _act_batched(
    net: PolicyValueNet,
    obs_np: np.ndarray,
    mask_np: np.ndarray,
    device: torch.device,
) -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    """Single batched forward pass. Returns (actions, log_probs, values) as numpy."""
    if obs_np.shape[0] == 0:
        return (
            np.zeros(0, dtype=np.int64),
            np.zeros(0, dtype=np.float32),
            np.zeros(0, dtype=np.float32),
        )
    obs_t = torch.from_numpy(obs_np).to(device, non_blocking=True)
    mask_t = torch.from_numpy(mask_np).to(device, non_blocking=True)
    action_t, logp_t, value_t = net.act(obs_t, mask_t, deterministic=False)
    return (
        action_t.detach().cpu().numpy().astype(np.int64),
        logp_t.detach().cpu().numpy().astype(np.float32),
        value_t.detach().cpu().numpy().astype(np.float32),
    )


def collect_games_vectorized(
    learner: PolicyValueNet,
    opponent: PolicyValueNet,
    n_games: int,
    base_seed: int,
    device: torch.device | str = "cpu",
) -> list[SeatTrajectory]:
    """Play `n_games` self-play games in lockstep. Return one SeatTrajectory per
    game (learner's perspective)."""
    device = torch.device(device)
    states: list[GameState] = [
        GameState.new(GameConfig(seed=base_seed + i)) for i in range(n_games)
    ]
    learner_seats = [i % 2 for i in range(n_games)]
    trajs: list[SeatTrajectory] = [SeatTrajectory() for _ in range(n_games)]

    learner.eval()
    opponent.eval()

    while True:
        # Gather alive games and split by which net acts now.
        learner_idx: list[int] = []
        opp_idx: list[int] = []
        for i, s in enumerate(states):
            if s.is_terminal():
                continue
            (learner_idx if s.to_act == learner_seats[i] else opp_idx).append(i)

        if not learner_idx and not opp_idx:
            break  # all games finished

        # Build batched obs/mask for each side.
        def _build(idx_list):
            if not idx_list:
                return (
                    np.zeros((0, OBS_DIM), dtype=np.float32),
                    np.zeros((0, ACTION_DIM), dtype=np.float32),
                )
            obs = np.stack([encode_observation(states[i], states[i].to_act) for i in idx_list])
            mask = np.stack([legal_action_mask(states[i]) for i in idx_list])
            return obs, mask

        l_obs, l_mask = _build(learner_idx)
        o_obs, o_mask = _build(opp_idx)

        l_act, l_logp, l_val = _act_batched(learner, l_obs, l_mask, device)
        o_act, _, _ = _act_batched(opponent, o_obs, o_mask, device)

        # Record learner transitions and step.
        for k, gi in enumerate(learner_idx):
            trajs[gi].obs.append(l_obs[k])
            trajs[gi].masks.append(l_mask[k])
            trajs[gi].actions.append(int(l_act[k]))
            trajs[gi].log_probs.append(float(l_logp[k]))
            trajs[gi].values.append(float(l_val[k]))
            states[gi].step(index_to_action(int(l_act[k])))

        for k, gi in enumerate(opp_idx):
            states[gi].step(index_to_action(int(o_act[k])))

    # Set terminal rewards.
    for i, s in enumerate(states):
        trajs[i].final_reward = s.reward(learner_seats[i])

    return trajs
