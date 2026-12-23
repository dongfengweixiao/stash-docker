# stash-docker

自动跟踪上游 [`stashapp/stash`](https://github.com/stashapp/stash) 的预编译发布版本（包括正式 Release 与 `latest_develop`），构建支持 **Intel 核显/独显（VA-API + oneVPL/QSV）** 与 **NVIDIA 显卡（NVENC/CUDA + keylase nvidia-patch）** 硬件加速的 Docker 镜像，并自动推送到 Docker Hub。

## 特性

1. **直接复用上游预编译静态二进制**：不再从源码编译 Go 后端与前端 UI，直接拉取 `stashapp/stash` Release 中的 `stash-linux`（已内嵌 Web UI 且静态链接），并通过上游 `CHECKSUMS_SHA1` 严格校验完整性。
2. **预置独立 Python `venv`（`/opt/venv`）**：通过 `ENV VIRTUAL_ENV=/opt/venv` 与 `PATH="/opt/venv/bin:$PATH"` 优先暴露虚拟环境，Stash 插件/Scraper 调用 `python3` 或 `pip install` 时自动命中 `/opt/venv`，避免 PEP 668（`externally-managed-environment`）受限报错，并预装常用 scraper 依赖（`requests`、`requests-toolbelt`、`lxml`、`mechanicalsoup`、`cloudscraper`、`stashapp-tools`）。
3. **双硬件加速变体**：
   - **Intel (`docker/intel.Dockerfile`)**：基于 `alpine:latest`，内置新版 FFmpeg、`intel-media-driver`、`libva-intel-driver`、`libvpl`、`onevpl-intel-gpu`、`libva-utils`（`vainfo`）。
   - **NVIDIA (`docker/nvidia.Dockerfile`)**：基于 `nvidia/cuda:12.8.0-base-ubuntu24.04`，集成 `jellyfin-ffmpeg7`（新版 FFmpeg + 完整 NVENC/CUDA 支持）与 `keylase/nvidia-patch`（容器启动时动态解除消费级显卡并发会话数限制）。
4. **自动追踪正式版与 `latest_develop`**：GitHub Actions 每 6 小时轮询一次上游，基于 Docker Hub 上不可变版本 Tag 的存在性自动去重，仅在上游确有新构建时触发构建与推送，并在推送前自动执行烟雾测试。

---

## 镜像标签规范（单仓库按后缀区分）

假设 Docker Hub 仓库为 `<DOCKERHUB_USERNAME>/stash`（仓库名可通过 Repository Variable `DOCKERHUB_REPO` 自定义）：

| 通道 | 变体 | 推送的标签 |
| :--- | :--- | :--- |
| 最新正式版（如 `v0.30.1`） | Intel | `latest-intel`、`v0.30.1-intel` |
| 最新正式版（如 `v0.30.1`） | NVIDIA | `latest-nvidia`、`v0.30.1-nvidia` |
| 开发版（`latest_develop`） | Intel | `develop-intel`、`<git-describe>-intel`（如 `v0.30.1-42-gabcdef1-intel`） |
| 开发版（`latest_develop`） | NVIDIA | `develop-nvidia`、`<git-describe>-nvidia` |

> 说明：`<git-describe>` 取自上游 `CHECKSUMS_SHA1` 首行，既可用于精准回滚到某个 `latest_develop` 构建，也作为零提交的构建去重标识。

---

## GitHub Actions 配置指南

在你的 GitHub 仓库中进入 **Settings → Secrets and variables → Actions**：

### 必填 Secrets
- `DOCKERHUB_USERNAME`：Docker Hub 用户名
- `DOCKERHUB_TOKEN`：Docker Hub Access Token（需具备 Read & Write 权限）

### 可选 Variables（不配置则使用默认值）
- `DOCKERHUB_REPO`：Docker Hub 仓库名（默认 `stash`）
- `ALPINE_VERSION`：Intel 镜像 Alpine 基础版本（默认 `latest`）
- `CUDA_VERSION`：NVIDIA 镜像 CUDA 版本（默认 `12.8.0`，对应 `nvidia/cuda:12.8.0-base-ubuntu24.04`）
- `JELLYFIN_FFMPEG_PKG`：NVIDIA 镜像使用的 Jellyfin FFmpeg 包名（默认 `jellyfin-ffmpeg7`）

### 手动触发
可在 GitHub Actions 页面点击 **Run workflow** 手动触发：
- **Build and Publish Stash Docker Images**（`.github/workflows/release.yml`）支持参数：
  - `mode`：`auto`（同时检查正式版与 develop）/ `stable` / `develop` / `custom`
  - `custom_tag`：当 `mode=custom` 时指定历史版本（如 `v0.29.0`，不会覆盖 `latest-*`）
  - `variants`：`intel,nvidia` / `intel` / `nvidia`
  - `force_rebuild`：设为 `true` 可强制重建已存在的标签（例如升级基础镜像或 Dockerfile 后）
- **Sync Docker Hub Overview**（`.github/workflows/dockerhub-overview.yml`）：推送对 `DOCKERHUB.md` 的修改到 `main` 时自动同步更新 Docker Hub Overview 页面（自动将模板中的 `<dockerhub-user>/stash` 替换为实际镜像名），也支持手动触发。

---

## 本地构建与验证

```bash
# 本地构建 Intel 镜像（正式版或 latest_develop）
docker build -f docker/intel.Dockerfile \
  --build-arg STASH_RELEASE_TAG=latest_develop \
  -t stash-local:intel .

# 本地构建 NVIDIA 镜像
docker build -f docker/nvidia.Dockerfile \
  --build-arg STASH_RELEASE_TAG=latest_develop \
  -t stash-local:nvidia .
```

容器运行示例参见 [docker-compose.example.yml](./docker-compose.example.yml)。
