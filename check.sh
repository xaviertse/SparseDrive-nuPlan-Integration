#!/usr/bin/env bash
set -euo pipefail
nvidia-smi
nvcc --version
test -f projects/mmdet3d_plugin/ops/setup.py || { echo 'Missing SparseDrive CUDA operator source'; exit 1; }
python - "$1" <<'PY'
from pathlib import Path
import sys
import torch, mmcv
from mmcv.ops import nms
print("Python", sys.version.split()[0], "PyTorch", torch.__version__,
      "CUDA build", torch.version.cuda, "MMCV", mmcv.__version__)
if not torch.cuda.is_available():
    sys.exit("No CUDA device available to PyTorch")
print("GPU", torch.cuda.get_device_name(0))
boxes = torch.tensor([[0., 0., 1., 1.]], device="cuda")
nms(boxes, torch.ones(1, device="cuda"), 0.5)
torch.cuda.synchronize()
for name in ["nuscenes"] + (["nuplan"] if sys.argv[1] == "nuplan" else []):
    root = Path("/workspace/data") / name
    if not root.is_dir() or not any(root.iterdir()):
        sys.exit("Missing or empty dataset: " + str(root))
    print("Readable:", root)
if not any(Path("/workspace/ckpt").iterdir()):
    print("Checkpoint directory empty. Add weights before inference.")
print("Basic checks passed. Verify the custom operator and model separately.")
PY
