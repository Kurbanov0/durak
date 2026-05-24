"""
PPO update step. Standard clipped surrogate + value loss + entropy bonus.
Action masking is handled inside the network's forward.
"""
from __future__ import annotations
from dataclasses import dataclass
import torch
import torch.nn as nn
import torch.nn.functional as F

from durak.net import PolicyValueNet
from durak.train.rollout import Batch


@dataclass
class PPOConfig:
    clip_eps: float = 0.2
    value_coef: float = 0.5
    entropy_coef: float = 0.01
    epochs: int = 4
    minibatch_size: int = 512
    max_grad_norm: float = 0.5


@dataclass
class PPOStats:
    policy_loss: float
    value_loss: float
    entropy: float
    approx_kl: float
    clip_frac: float


def ppo_update(
    net: PolicyValueNet,
    optim: torch.optim.Optimizer,
    batch: Batch,
    cfg: PPOConfig,
) -> PPOStats:
    # Normalize advantages once per update.
    adv = batch.advantages
    adv = (adv - adv.mean()) / (adv.std() + 1e-8)

    n = batch.obs.size(0)
    idx_all = torch.randperm(n)

    last = PPOStats(0, 0, 0, 0, 0)
    n_minibatches = 0

    for _ in range(cfg.epochs):
        for start in range(0, n, cfg.minibatch_size):
            mb = idx_all[start : start + cfg.minibatch_size]
            obs = batch.obs[mb]
            masks = batch.masks[mb]
            actions = batch.actions[mb]
            old_logp = batch.old_log_probs[mb]
            mb_adv = adv[mb]
            mb_ret = batch.returns[mb]

            logits, values = net(obs, masks)
            log_probs = F.log_softmax(logits, dim=-1)
            new_logp = log_probs.gather(-1, actions.unsqueeze(-1)).squeeze(-1)
            entropy = -(log_probs.exp() * log_probs).sum(-1).mean()

            ratio = torch.exp(new_logp - old_logp)
            clipped = torch.clamp(ratio, 1.0 - cfg.clip_eps, 1.0 + cfg.clip_eps)
            policy_loss = -torch.min(ratio * mb_adv, clipped * mb_adv).mean()
            value_loss = F.mse_loss(values, mb_ret)

            loss = policy_loss + cfg.value_coef * value_loss - cfg.entropy_coef * entropy
            optim.zero_grad()
            loss.backward()
            nn.utils.clip_grad_norm_(net.parameters(), cfg.max_grad_norm)
            optim.step()

            with torch.no_grad():
                approx_kl = (old_logp - new_logp).mean().item()
                clip_frac = ((ratio - 1.0).abs() > cfg.clip_eps).float().mean().item()
                last = PPOStats(
                    policy_loss=policy_loss.item(),
                    value_loss=value_loss.item(),
                    entropy=entropy.item(),
                    approx_kl=approx_kl,
                    clip_frac=clip_frac,
                )
                n_minibatches += 1
    return last
