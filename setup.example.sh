# Copy to setup.local.sh. Edit on the Docker host. Use absolute paths.
BASE_CODE="$HOME/src/SparseDrive"
V2_CODE="$HOME/src/SparseDrive_V2"
NUSCENES=/srv/datasets/nuscenes
NUPLAN=/srv/datasets/nuplan
CKPT="$HOME/ckpt"
SHARED_CKPT=""  # Optional read-only directory
CUDA_DIR=""     # Optional CUDA 11.6 toolkit, if absent from image
BASE_IMAGE=sparsedrive:cuda11.6-fixed
V2_IMAGE=sparsedrive_v2:latest
GPUS=all        # For one assigned GPU use GPUS=device=0
