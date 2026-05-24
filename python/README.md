# Durak (подкидной) — Engine + Self-Play RL

Python-side training stack for a strong Durak (подкидной, 1v1, 36 cards) AI.
The trained model is exported to ONNX and consumed by the Godot game.

## Layout
- `src/durak/cards.py` — card primitives
- `src/durak/game.py` — game state machine, legal actions, step()
- `tests/` — pytest unit tests

## Run tests
```
uv run pytest -q
```
