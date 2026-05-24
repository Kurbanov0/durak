# Durak (подкидной) — Godot game with self-play RL AI

A Russian "Дурак" card game built in **Godot 4.6**, with an AI opponent
trained via **self-play PPO** in PyTorch. The Python side owns all game
rules and the trained policy; Godot is a thin client that talks to a local
Python server over TCP.

## Layout

```
durak/
├── project.godot                # Godot project
├── scenes/ai_demo.tscn|gd       # minimal AI-vs-human demo scene
├── addons/durak_ai/             # GDScript AI bridge + card helpers
└── python/                      # all training & inference (uv-managed)
    ├── pyproject.toml
    ├── src/durak/
    │   ├── cards.py             # 36-card deck primitives
    │   ├── game.py              # game state machine, legal actions
    │   ├── encoding.py          # observation tensor + action mask
    │   ├── net.py               # policy + value MLP
    │   ├── arena.py             # match two agents, compute ELO diff
    │   ├── agents/              # random / heuristic / NetAgent
    │   ├── train/               # PPO + self-play + league
    │   ├── serve.py             # TCP server consumed by Godot
    │   ├── play_cli.py          # console human-vs-AI for quick checks
    │   └── export_onnx.py       # checkpoint → ONNX
    ├── tests/                   # pytest suite
    └── checkpoints/             # training output (created on first run)
```

## Setup (Windows)

```powershell
# uv installs Python 3.12 and all deps automatically
cd python
uv sync
```

## Run tests

```powershell
cd python
uv run pytest -q
```

## Train an AI

### CPU (laptop) — quick warm-up run

~30 min, gets to "decent novice" level (≈ on par with the heuristic):

```powershell
cd python
uv run python -m durak.train.train --iters 500 --games-per-iter 64 `
    --eval-every 20 --snapshot-every 25
```

### GPU (RTX-class) — serious training

First, install the CUDA build of PyTorch (one-time):

```powershell
cd python
uv add torch --index-url https://download.pytorch.org/whl/cu124 --reinstall-package torch
```

Then train with batched rollouts and a bigger network. ~3-4 hours on an
RTX 4070 Ti — produces a strong (clearly better than the heuristic) player:

```powershell
uv run python -m durak.train.train `
    --resume checkpoints/net_final.pt `
    --iters 5000 --games-per-iter 256 `
    --hidden 512 --n-layers 4 `
    --vectorized --device cuda `
    --eval-every 50 --snapshot-every 100
```

Key flags:
- `--vectorized` — batches every parallel game through one forward pass per
  tick. Critical on GPU (10× speed-up); also helps a bit on CPU.
- `--device cuda` — picks the GPU; `auto` (default) chooses CUDA if available.
- `--resume <path>` — continue from a saved checkpoint instead of from scratch.

The training log lives at `python/checkpoints/train.log`.

## Play in the console

```powershell
cd python
uv run python -m durak.play_cli --ckpt checkpoints/net_final.pt
```

## Run the AI server (used by Godot)

```powershell
cd python
uv run python -m durak.serve --ckpt checkpoints/net_final.pt
# listens on 127.0.0.1:5555
```

Then open the project in Godot 4.6 and run `scenes/ai_demo.tscn`. The demo
scene connects to the server and lets you play a hand. Replace it with a
real card-rendering UI later — the bridge in `addons/durak_ai/ai_bridge.gd`
stays the same.

## Export ONNX (optional)

Useful for embedding the model directly inside Godot via a future ONNX
GDExtension. Until then, the TCP server is the simpler path.

```powershell
cd python
uv run python -m durak.export_onnx --ckpt checkpoints/net_final.pt --out model.onnx
```

## Design notes

- **Game variant**: подкидной 1v1, 36 cards, max 6 attacks per bout.
- **Imperfect information** — the observation only contains what a human
  in that seat can see: own hand, trump, table, discard, opponent hand
  size, deck size, and cards the opponent visibly picked up from the table.
  Hidden cards (deck order, opponent's dealt hand) are never leaked.
- **Algorithm** — PPO with action masking + self-play against a league of
  past frozen checkpoints to avoid policy cycling.
- **Network** — small MLP (3×256, LayerNorm). Sufficient for 1v1 Durak; the
  state is sparse (binary card channels). Larger nets only help if you
  scale to 3+ players.
