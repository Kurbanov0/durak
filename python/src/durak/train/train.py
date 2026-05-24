"""
Self-play PPO training entry point.

Usage:
    uv run python -m durak.train.train --iters 200 --games-per-iter 64

The learner network is the only thing being optimized. Each iteration:
  1. Roll out `games_per_iter` self-play games. Opponent is sampled from the
     league (current self with high probability, else a frozen past snapshot).
  2. Convert trajectories into a PPO batch and run several epochs of updates.
  3. Periodically: snapshot the learner into the league and evaluate against
     baseline agents (random, heuristic).

Checkpoints are saved to `checkpoints/` at every `--snapshot-every` iteration.
"""
from __future__ import annotations
import argparse
import os
import random
import time
from pathlib import Path

import numpy as np
import torch
from tqdm import tqdm

from durak.agents.heuristic_agent import HeuristicAgent
from durak.agents.net_agent import NetAgent
from durak.agents.random_agent import RandomAgent
from durak.arena import match
from durak.net import PolicyValueNet
from durak.train.league import League
from durak.train.ppo import PPOConfig, ppo_update
from durak.train.rollout import collect_game, trajectories_to_batch
from durak.train.vec_rollout import collect_games_vectorized


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--iters", type=int, default=300)
    ap.add_argument("--games-per-iter", type=int, default=64)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--gamma", type=float, default=0.99)
    ap.add_argument("--gae-lambda", type=float, default=0.95)
    ap.add_argument("--ppo-epochs", type=int, default=4)
    ap.add_argument("--minibatch-size", type=int, default=512)
    ap.add_argument("--entropy-coef", type=float, default=0.02)
    ap.add_argument("--hidden", type=int, default=256)
    ap.add_argument("--n-layers", type=int, default=3)
    ap.add_argument("--league-capacity", type=int, default=6)
    ap.add_argument("--league-prob", type=float, default=0.5)
    ap.add_argument("--snapshot-every", type=int, default=10)
    ap.add_argument("--eval-every", type=int, default=5)
    ap.add_argument("--eval-games", type=int, default=80)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--ckpt-dir", type=str, default="checkpoints")
    ap.add_argument("--resume", type=str, default=None, help="path to a .pt to resume from")
    ap.add_argument("--device", type=str, default="auto",
                    help='"auto" (cuda if available), "cpu", or "cuda"')
    ap.add_argument("--vectorized", action="store_true",
                    help="batch all games per iter through one forward pass per tick (recommended on GPU)")
    return ap.parse_args()


def evaluate(net: PolicyValueNet, n_games: int, seed: int) -> dict[str, float]:
    """Score the (deterministic) net against baseline opponents.
    NetAgent does single-sample inference; evaluation runs on the net's current device."""
    net.eval()
    agent = NetAgent(net, deterministic=True, name="learner")
    out = {}
    for opp_name, opp in (("random", RandomAgent(seed=seed)), ("heuristic", HeuristicAgent())):
        res = match(agent, opp, n_games=n_games, seed=seed)
        out[f"vs_{opp_name}_winrate"] = res.winrate_a
    return out


def main() -> None:
    args = parse_args()
    random.seed(args.seed)
    np.random.seed(args.seed)
    torch.manual_seed(args.seed)

    ckpt_dir = Path(args.ckpt_dir)
    ckpt_dir.mkdir(parents=True, exist_ok=True)

    if args.device == "auto":
        device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    else:
        device = torch.device(args.device)
    print(f"Using device: {device}"
          + (f" ({torch.cuda.get_device_name(0)})" if device.type == "cuda" else ""))

    net = PolicyValueNet(hidden=args.hidden, n_layers=args.n_layers).to(device)
    if args.resume:
        net.load_state_dict(torch.load(args.resume, map_location=device))
        print(f"Resumed from {args.resume}")
    optim = torch.optim.Adam(net.parameters(), lr=args.lr)

    league = League(capacity=args.league_capacity, opponent_prob=args.league_prob, seed=args.seed)
    league.snapshot(net)  # seed pool with the freshly initialized net

    ppo_cfg = PPOConfig(
        epochs=args.ppo_epochs,
        minibatch_size=args.minibatch_size,
        entropy_coef=args.entropy_coef,
    )

    rng = random.Random(args.seed + 1)
    log_path = ckpt_dir / "train.log"
    with log_path.open("a", encoding="utf-8") as logf:
        logf.write(f"\n=== run started {time.strftime('%Y-%m-%d %H:%M:%S')} args={vars(args)} ===\n")

    for it in range(1, args.iters + 1):
        t0 = time.time()
        net.eval()  # rollouts use eval-mode (no dropout etc., though we have none)
        if args.vectorized:
            # One opponent per iter (batched). Most iters this will be the
            # learner itself (true self-play); some will be a frozen snapshot.
            opp = league.sample_opponent(net)
            trajs = collect_games_vectorized(
                net, opp, n_games=args.games_per_iter,
                base_seed=rng.randrange(1 << 31), device=device,
            )
        else:
            trajs = []
            for g in tqdm(range(args.games_per_iter), desc=f"iter {it} rollout", leave=False):
                opp = league.sample_opponent(net)
                seat = g % 2
                traj = collect_game(net, opp, learner_seat=seat, seed=rng.randrange(1 << 31))
                trajs.append(traj)
        batch = trajectories_to_batch(trajs, gamma=args.gamma, gae_lambda=args.gae_lambda)

        # Move batch tensors to training device.
        batch.obs = batch.obs.to(device)
        batch.masks = batch.masks.to(device)
        batch.actions = batch.actions.to(device)
        batch.old_log_probs = batch.old_log_probs.to(device)
        batch.advantages = batch.advantages.to(device)
        batch.returns = batch.returns.to(device)

        net.train()
        stats = ppo_update(net, optim, batch, ppo_cfg)

        rollout_time = time.time() - t0
        n_transitions = batch.obs.size(0)
        mean_return = float(batch.returns.mean().item())
        msg = (
            f"iter {it:4d} | games={args.games_per_iter} steps={n_transitions:5d} "
            f"| ret={mean_return:+.3f} | "
            f"pi_loss={stats.policy_loss:+.4f} v_loss={stats.value_loss:.4f} "
            f"H={stats.entropy:.3f} kl={stats.approx_kl:+.4f} clip={stats.clip_frac:.2f} "
            f"| {rollout_time:.1f}s"
        )
        print(msg)
        with log_path.open("a", encoding="utf-8") as logf:
            logf.write(msg + "\n")

        if it % args.eval_every == 0 or it == 1:
            eval_stats = evaluate(net, n_games=args.eval_games, seed=args.seed + it)
            eval_msg = "  eval | " + " ".join(f"{k}={v:.3f}" for k, v in eval_stats.items())
            print(eval_msg)
            with log_path.open("a", encoding="utf-8") as logf:
                logf.write(eval_msg + "\n")

        if it % args.snapshot_every == 0:
            league.snapshot(net)
            ckpt_path = ckpt_dir / f"net_iter{it:05d}.pt"
            torch.save(net.state_dict(), ckpt_path)
            print(f"  snapshot -> league (size={len(league)}); saved {ckpt_path.name}")

    final_path = ckpt_dir / "net_final.pt"
    torch.save(net.state_dict(), final_path)
    print(f"Done. Final checkpoint: {final_path}")


if __name__ == "__main__":
    main()
