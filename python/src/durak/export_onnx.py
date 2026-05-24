"""
Export a trained PolicyValueNet checkpoint to ONNX so the Godot game can run
inference without Python.

Usage:
    uv run python -m durak.export_onnx --ckpt checkpoints/net_final.pt --out model.onnx
"""
from __future__ import annotations
import argparse
from pathlib import Path

import torch

from durak.encoding import OBS_DIM, ACTION_DIM
from durak.net import PolicyValueNet


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ckpt", required=True, type=str)
    ap.add_argument("--out", required=True, type=str)
    ap.add_argument("--hidden", type=int, default=256)
    ap.add_argument("--n-layers", type=int, default=3)
    ap.add_argument("--opset", type=int, default=17)
    args = ap.parse_args()

    net = PolicyValueNet(hidden=args.hidden, n_layers=args.n_layers)
    state_dict = torch.load(args.ckpt, map_location="cpu")
    net.load_state_dict(state_dict)
    net.eval()

    dummy_obs = torch.zeros(1, OBS_DIM, dtype=torch.float32)
    dummy_mask = torch.ones(1, ACTION_DIM, dtype=torch.float32)

    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)

    torch.onnx.export(
        net,
        (dummy_obs, dummy_mask),
        str(out_path),
        input_names=["obs", "mask"],
        output_names=["logits", "value"],
        dynamic_axes={
            "obs": {0: "batch"},
            "mask": {0: "batch"},
            "logits": {0: "batch"},
            "value": {0: "batch"},
        },
        opset_version=args.opset,
    )
    print(f"Exported ONNX to {out_path} (opset {args.opset})")

    # Round-trip sanity check.
    import onnxruntime as ort
    sess = ort.InferenceSession(str(out_path), providers=["CPUExecutionProvider"])
    logits, value = sess.run(None, {"obs": dummy_obs.numpy(), "mask": dummy_mask.numpy()})
    print(f"  logits shape={logits.shape}  value shape={value.shape}  value={float(value.squeeze()):.4f}")


if __name__ == "__main__":
    main()
