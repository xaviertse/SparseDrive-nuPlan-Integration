#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo "$*" >&2; exit 2; }
mode=${1:-}
action=${2:-shell}
case "$mode" in nuscenes|nuplan) ;; *) fail "Usage: bash launch.sh nuscenes|nuplan [preview|check|shell]" ;; esac
case "$action" in preview|check|shell) ;; *) fail "Unknown action: $action" ;; esac
[[ -f setup.local.sh ]] || fail 'Copy setup.example.sh to setup.local.sh and edit the paths.'
source ./setup.local.sh
code=$BASE_CODE
image=$BASE_IMAGE
if [[ $mode == nuplan ]]; then code=$V2_CODE; image=$V2_IMAGE; fi
args=(docker run --rm --gpus "$GPUS" --shm-size=8g --workdir /workspace)
if [[ $action != check ]]; then args+=(-it); fi
mount_dir() {
  local src=$1 dst=$2 flags=${3:-}
  [[ $src == /* && $src != *,* ]] || fail "Use an absolute path without commas for $dst"
  if [[ $action != preview && ! -d $src ]]; then fail "Missing directory: $src"; fi
  args+=(--mount "type=bind,src=$src,dst=$dst$flags")
}
mount_dir "$code" /workspace
mount_dir "$NUSCENES" /workspace/data/nuscenes ,readonly
if [[ $mode == nuplan ]]; then mount_dir "$NUPLAN" /workspace/data/nuplan ,readonly; fi
mount_dir "$CKPT" /workspace/ckpt
if [[ -n $SHARED_CKPT ]]; then mount_dir "$SHARED_CKPT" /shared/ckpt ,readonly; fi
if [[ -n $CUDA_DIR ]]; then mount_dir "$CUDA_DIR" /usr/local/cuda ,readonly; fi
if [[ $action == check ]]; then
  args+=(-i "$image" bash -s -- "$mode")
else
  args+=("$image" bash)
fi
if [[ $action == preview ]]; then printf '%q ' "${args[@]}"; echo; exit 0; fi
for rel in data data/nuscenes ckpt; do
  [[ ! -L "$code/$rel" ]] || fail "Symlink at $code/$rel. Use a separate checkout with plain mount points."
done
if [[ $mode == nuplan && -L $code/data/nuplan ]]; then fail "Use a plain data/nuplan mount point."; fi
command -v docker >/dev/null || fail 'Docker CLI unavailable.'
docker image inspect "$image" >/dev/null || fail "Load the local Docker image first: $image"
if [[ $action == check ]]; then exec "${args[@]}" < check.sh; fi
exec "${args[@]}"
