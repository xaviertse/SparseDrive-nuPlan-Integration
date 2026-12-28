# SparseDrive with nuScenes and nuPlan-mini

Setup companion for *Extending SparseDrive Beyond nuScenes: Multi-Dataset Integration for Interaction-Aware End-to-End Autonomous Driving*.

This guide covers local development, GPU containers and dataset access. Use the **nuScenes** profile for the baseline and the **nuPlan** profile for the modified workspace with both datasets mounted.

> **Release scope** — The scripts launch existing environments. Supply your own SparseDrive checkout, Docker images, licensed data and weights. The project's V2 source, nuPlan converter, image build files and experimental outputs are outside this release. Mounting both datasets alone does not perform conversion or joint training.

## Choose a workflow

| Workflow | Code and data | Intended use |
|---|---|---|
| [Local](#local-installation) | Upstream SparseDrive and nuScenes | Development, inference, visualization and checkpoint checks |
| [Docker baseline](#docker-quick-start) | SparseDrive and nuScenes | Isolated baseline experiments |
| [Docker V2](#docker-quick-start) | Project V2, nuScenes and nuPlan-mini | Testing converted samples and cross-dataset integration |

The study used a shared Continental-sponsored server for the NUS research team with two NVIDIA GeForce RTX 3090 GPUs, CUDA 11.6 and PyTorch 1.13. The appendix also describes a larger training configuration of up to eight RTX 4090 GPUs with 24 GB each. Size the workload for your available memory and adjust distributed settings before training.

## Dataset preparation

1. Obtain [nuScenes](https://www.nuscenes.org/nuscenes) and its CAN bus expansion. Extract the metadata, samples, sweeps, maps and CAN bus files under one dataset root. Match the split to your configuration.
2. For V2, obtain [nuPlan-mini](https://www.nuscenes.org/nuplan) log databases, corresponding maps and camera files. The study omitted raw LiDAR point clouds to reduce storage and I/O. Keep the database records that link sensor timestamps, poses and annotations.
3. Store each dataset once. Use direct host directories for Docker and symbolic links for local development. Keep generated annotations and model outputs in writable directories outside the raw data.

The project used a six-view camera layout. Confirm the V2 channel mapping against the calibration for each log before comparing projections. The appendix does not specify the exact eight-to-six channel selection.

## Docker quick start

Run the commands on the Linux GPU host. For remote access, the team initially used ZeroTier and later Tailscale. Join the team's approved network and use your assigned SSH account, for example `ssh USER@HOST`. Neither VPN is needed on a directly accessible host.

Install Docker and configure the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html). Verify the host with `nvidia-smi` and `docker info`. Obtain compatible images from the project team or build equivalent environments from your own sources. The image names below are local tags. For a trusted exported image, use `docker load -i /path/to/image.tar`.

| Profile | Original image tag | Workspace variable | Required datasets |
|---|---|---|---|
| nuscenes | `sparsedrive:cuda11.6-fixed` | `BASE_CODE` | nuScenes |
| nuplan | `sparsedrive_v2:latest` | `V2_CODE` | nuScenes and nuPlan-mini |

From the directory containing this README, create a private configuration and edit it before running a container. Use a separate Docker checkout with ordinary directories at mount points. The launcher rejects symlinks there to avoid ambiguity.

```bash
cp setup.example.sh setup.local.sh
mkdir -p "$HOME/ckpt"
# Edit setup.local.sh with your absolute host paths and assigned GPU.
bash launch.sh nuscenes preview
bash launch.sh nuscenes check
bash launch.sh nuscenes shell
```

For V2, configure the additional code and data paths, then run the following commands.

```bash
bash launch.sh nuplan preview
bash launch.sh nuplan check
bash launch.sh nuplan shell
```

**Preview** prints the shell command without needing Docker. **Check** starts a temporary container and runs check.sh. **Shell** opens Bash in the workspace. Both runtime modes use 8 GB of shared memory and remove the container on exit. Set `GPUS=device=0` for GPU 0 or use the assigned device. The study default of `all` exposes every GPU.

| Host variable | Container destination | Access |
|---|---|---|
| BASE_CODE or V2_CODE | /workspace | Read/write |
| NUSCENES | /workspace/data/nuscenes | Read-only |
| NUPLAN | /workspace/data/nuplan | Read-only, V2 only |
| CKPT | /workspace/ckpt | Read/write |
| SHARED_CKPT | /shared/ckpt | Optional, read-only |
| CUDA_DIR | /usr/local/cuda | Optional, read-only |

The launcher replaces server-specific paths with configurable mounts. Update any hard-coded shared checkpoint references to `/shared/ckpt`. Leave CUDA_DIR empty if the image already contains the matching development toolkit. A bind mount hides existing files at its destination. Save outputs under a writable mount before exiting.

## Local installation

Use a Linux workstation with a compatible NVIDIA driver, CUDA 11.6 development toolkit, C++ compiler and Conda. Follow the [upstream Quick Start](https://github.com/swc-17/SparseDrive/blob/main/docs/quick_start.md) for the revision you use. The commands below reflect its Python 3.8 environment. Record your commit because upstream dependencies may change.

```bash
git clone https://github.com/swc-17/SparseDrive.git
cd SparseDrive
git rev-parse HEAD
conda create -n sparsedrive python=3.8 -y
conda activate sparsedrive
nvcc --version
python -m pip install torch==1.13.0+cu116 torchvision==0.14.0+cu116 torchaudio==0.13.0 \
  --extra-index-url https://download.pytorch.org/whl/cu116
python -m pip install -r requirement.txt
(cd projects/mmdet3d_plugin/ops && python setup.py develop)
mkdir -p data
# Substitute the actual dataset root. Only create the link if the target is absent.
ln -s /srv/datasets/nuscenes data/nuscenes
```

For a local V2 checkout, repeat the dataset linking step there and add `ln -s /srv/datasets/nuplan data/nuplan`. Use the V2 project's own dependency list and converter.

### Prepare the baseline and verify inference

From the upstream SparseDrive root, run the following once for the configured nuScenes split. Check available disk space first.

```bash
sh scripts/create_data.sh
sh scripts/kmeans.sh
```

Inspect the generated files in `data/infos` and `data/kmeans`. Obtain the matching [released checkpoint and configuration](https://github.com/swc-17/SparseDrive#results-of-released-checkpoint). Inspect `scripts/test.sh` and set the configuration, weight path and GPU count for the host before running `sh scripts/test.sh`. This can start an evaluation over the configured split. Use a small evaluation subset for a first pass.

## nuPlan conversion and validation

The initial [nuPlan devkit](https://github.com/motional/nuplan-devkit) approach streamed scenes into the pipeline. Per-scene corrections left some boxes rotated or displaced. Differences in calibration across logs and variable camera timing require explicit checks. Repeated scenario loading also increased bulk processing time.

| Step | Relevant interfaces | What to check |
|---|---|---|
| Select logs | NuPlanScenarioBuilder, ScenarioFilter, ScenarioMapping | Split, log identity and scenario coverage |
| Align samples | get_sensors_at_iteration, get_ego_state_at_iteration, get_tracked_objects_at_iteration | Image timestamps, ego poses and track continuity |
| Transform geometry | get_lidar_to_ego_transform, view_points, Box3D | Frame direction, intrinsics and per-log extrinsics |
| Extract maps and trajectories | SemanticMapLayer, convert_absolute_to_relative_poses | Map alignment, heading and relative coordinates |
| Inspect converted records | V2 data loader | Required fields, six image paths, category mapping and temporal links |

Before scaling up, load one converted record, project the boxes into all six camera views and compare overlapping views. Inspect a bird's-eye view of the ego trajectory, surrounding agents and lane geometry. Repeat across log boundaries. Save the log IDs and timestamps for any discrepancies. A successful container check alone cannot establish geometric accuracy or training performance.

## Troubleshooting

| Symptom | Next check |
|---|---|
| Image unavailable | Compare the configured tag with `docker image ls`. Load the correct image on the Docker host. |
| GPU unavailable | Compare host and container `nvidia-smi`, inspect the GPU assignment and verify the NVIDIA runtime. |
| CUDA operator fails to build | Compare `nvcc --version` with `python -c "import torch; print(torch.version.cuda)"`. Check MMCV, CUDA headers, glibc and the compiler. Rebuild the operator in the target environment using the local installation command. |
| Check passes but inference fails | The check exercises MMCV CUDA NMS and checks for nonempty dataset directories. Verify the custom aggregation operator, split, generated metadata and weights separately. |
| Data missing inside Docker | Inspect the preview and use real absolute paths on the Docker host. Check nested symlinks and permissions. |

For a reproducible run, record the source commit, image ID, package versions, dataset split, camera mapping, checkpoint and GPU count. Keep local configuration, credentials, datasets and model weights out of version control.
