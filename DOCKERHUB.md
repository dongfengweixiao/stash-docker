# Stash (Intel / NVIDIA Hardware Acceleration)

[![GitHub Repo](https://img.shields.io/badge/GitHub-stash--docker-181717?logo=github)](https://github.com/dongfengweixiao/stash-docker)
[![Upstream](https://img.shields.io/badge/Upstream-stashapp%2Fstash-blue?logo=github)](https://github.com/stashapp/stash)

[English](#english) | [中文](#中文)

---

## English

Automated Docker images (`linux/amd64`) built from the official precompiled binaries of [`stashapp/stash`](https://github.com/stashapp/stash), providing dedicated **Intel (VA-API / oneVPL QSV)** and **NVIDIA (NVENC / CUDA)** hardware-accelerated variants along with a preconfigured Python `venv` for plugins and scrapers.

> **Auto-Synced**: GitHub Actions polls upstream every 6 hours for new stable releases and [`latest_develop`](https://github.com/stashapp/stash/releases/tag/latest_develop), verifies `CHECKSUMS_SHA1`, runs smoke tests, and publishes automatically.

### Features

- **Official Precompiled Binary**: Downloads upstream `stash-linux` (static binary with embedded Web UI) and verifies integrity against `CHECKSUMS_SHA1`.
- **Preconfigured Python `venv` (`/opt/venv`)**: Sets `VIRTUAL_ENV=/opt/venv` and prepends `/opt/venv/bin` to `PATH`, preventing PEP 668 (`externally-managed-environment`) errors when Stash plugins install dependencies. Preinstalled with `requests`, `requests-toolbelt`, `lxml`, `mechanicalsoup`, `cloudscraper`, and `stashapp-tools`.
- **Intel Variant (`*-intel`)**:
  - Based on `alpine:latest` for a small footprint and modern FFmpeg.
  - Includes `intel-media-driver`, `libva-intel-driver`, `libvpl`, `onevpl-intel-gpu`, and `libva-utils` (`vainfo`) for **VA-API** and **oneVPL/QSV**.
  - 11th Gen Intel (Tiger Lake / Gen12) and newer support both QSV and VA-API; 6th–10th Gen iGPUs automatically fall back to VA-API.
- **NVIDIA Variant (`*-nvidia`)**:
  - Based on `nvidia/cuda:12.8.0-base-ubuntu24.04`.
  - Ships `jellyfin-ffmpeg7` for modern FFmpeg with full NVENC / NVDEC / CUDA filter support.
  - Integrates [`keylase/nvidia-patch`](https://github.com/keylase/nvidia-patch) to dynamically lift consumer GPU NVENC concurrent session limits at container startup.

### Tags

| Channel | Intel Variant | NVIDIA Variant | Notes |
| :--- | :--- | :--- | :--- |
| Latest Stable | `latest-intel` | `latest-nvidia` | Tracks the latest stable release |
| Pinned Stable | `vX.Y.Z-intel` | `vX.Y.Z-nvidia` | Pinned release (e.g. `v0.30.1-intel`) |
| Latest Develop | `develop-intel` | `develop-nvidia` | Tracks upstream `latest_develop` |
| Pinned Develop | `<git-describe>-intel` | `<git-describe>-nvidia` | Immutable `latest_develop` build tag for rollback |

### Quick Start (Docker Compose)

#### 1. Intel iGPU / Arc

```yaml
services:
  stash:
    image: <dockerhub-user>/stash:latest-intel
    # Or track latest_develop:
    # image: <dockerhub-user>/stash:develop-intel
    container_name: stash
    restart: unless-stopped
    ports:
      - "9999:9999"
    devices:
      - /dev/dri:/dev/dri
    environment:
      - TZ=UTC
      - STASH_STASH=/data/
      - STASH_GENERATED=/generated/
      - STASH_METADATA=/metadata/
      - STASH_CACHE=/cache/
      # Optional: force the modern Intel iHD VA-API driver
      # - LIBVA_DRIVER_NAME=iHD
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - ./config:/root/.stash
      - ./data:/data
      - ./metadata:/metadata
      - ./cache:/cache
      - ./generated:/generated
```

#### 2. NVIDIA GPU

Requires NVIDIA drivers and [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) on the host.

```yaml
services:
  stash:
    image: <dockerhub-user>/stash:latest-nvidia
    # Or track latest_develop:
    # image: <dockerhub-user>/stash:develop-nvidia
    container_name: stash
    restart: unless-stopped
    ports:
      - "9999:9999"
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
    environment:
      - TZ=UTC
      - STASH_STASH=/data/
      - STASH_GENERATED=/generated/
      - STASH_METADATA=/metadata/
      - STASH_CACHE=/cache/
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - ./config:/root/.stash
      - ./data:/data
      - ./metadata:/metadata
      - ./cache:/cache
      - ./generated:/generated
```

### Ports & Volumes

| Port / Path | Description |
| :--- | :--- |
| `9999` | Stash Web UI port |
| `/root/.stash` | Stash config and database directory (`STASH_CONFIG_FILE=/root/.stash/config.yml`) |
| `/data` | Media library directory |
| `/metadata` | Metadata directory |
| `/cache` | Cache directory |
| `/generated` | Generated thumbnails, previews, and sprites |

### Verify Hardware Acceleration & Python Venv

```bash
# Intel: verify VA-API driver and FFmpeg encoders
docker exec -it stash vainfo
docker exec -it stash ffmpeg -hide_banner -encoders | grep -E 'vaapi|qsv'

# NVIDIA: verify GPU access and NVENC encoders
docker exec -it stash nvidia-smi
docker exec -it stash ffmpeg -hide_banner -encoders | grep nvenc

# Verify Python venv (should output /opt/venv/bin/python3)
docker exec -it stash which python3
```

---

## 中文

基于 [`stashapp/stash`](https://github.com/stashapp/stash) 官方预编译二进制自动构建的 Docker 镜像（`linux/amd64`），分别提供 **Intel 核显/独显（VA-API / oneVPL QSV）** 与 **NVIDIA 显卡（NVENC / CUDA）** 硬件加速版本，并内置独立 Python `venv` 环境以便插件与 Scraper 无阻碍安装依赖。

> **自动同步**：GitHub Actions 每 6 小时自动检测上游最新正式版与 [`latest_develop`](https://github.com/stashapp/stash/releases/tag/latest_develop)，校验 `CHECKSUMS_SHA1` 并通过烟雾测试后自动发布。

### 镜像特性

- **官方预编译二进制**：直接拉取上游 `stash-linux` 静态二进制（内嵌官方 Web UI）并校验 SHA1，与上游功能完全一致。
- **开箱即用的 Python `venv`（`/opt/venv`）**：已配置 `VIRTUAL_ENV=/opt/venv` 且置于 `PATH` 首位，彻底避免 PEP 668（`externally-managed-environment`）导致的插件安装依赖报错；默认预装 `requests`、`requests-toolbelt`、`lxml`、`mechanicalsoup`、`cloudscraper`、`stashapp-tools`。
- **Intel 硬件加速版（`*-intel`）**：
  - 基于 `alpine:latest`，体积小且自带新版 FFmpeg。
  - 内置 `intel-media-driver`、`libva-intel-driver`、`libvpl`、`onevpl-intel-gpu`、`libva-utils`（`vainfo`），支持 **VA-API** 与 **oneVPL/QSV**。
  - 11 代酷睿（Tiger Lake / Gen12）及更新平台支持 QSV + VA-API；6～10 代核显自动使用 VA-API。
- **NVIDIA 硬件加速版（`*-nvidia`）**：
  - 基于 `nvidia/cuda:12.8.0-base-ubuntu24.04`。
  - 集成 `jellyfin-ffmpeg7`（新版 FFmpeg，完整支持 NVENC / NVDEC / CUDA 滤镜）。
  - 集成 [`keylase/nvidia-patch`](https://github.com/keylase/nvidia-patch)，容器启动时动态解除消费级显卡 NVENC 并发会话数限制。

### 标签说明

| 通道 | Intel 变体 | NVIDIA 变体 | 说明 |
| :--- | :--- | :--- | :--- |
| 最新正式版 | `latest-intel` | `latest-nvidia` | 跟随上游最新 Stable Release |
| 指定正式版 | `vX.Y.Z-intel` | `vX.Y.Z-nvidia` | 固定版本（如 `v0.30.1-intel`） |
| 最新开发版 | `develop-intel` | `develop-nvidia` | 跟随上游 `latest_develop` |
| 指定开发版 | `<git-describe>-intel` | `<git-describe>-nvidia` | 可精确回滚的 `latest_develop` 构建版本 |

### 快速开始（Docker Compose）

#### 1. Intel 核显 / Arc 独显

```yaml
services:
  stash:
    image: <dockerhub-user>/stash:latest-intel
    # 如需使用开发版，替换为:
    # image: <dockerhub-user>/stash:develop-intel
    container_name: stash
    restart: unless-stopped
    ports:
      - "9999:9999"
    devices:
      - /dev/dri:/dev/dri
    environment:
      - TZ=Asia/Shanghai
      - STASH_STASH=/data/
      - STASH_GENERATED=/generated/
      - STASH_METADATA=/metadata/
      - STASH_CACHE=/cache/
      # 可选：强制指定现代 Intel iHD 驱动
      # - LIBVA_DRIVER_NAME=iHD
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - ./config:/root/.stash
      - ./data:/data
      - ./metadata:/metadata
      - ./cache:/cache
      - ./generated:/generated
```

#### 2. NVIDIA 显卡

宿主机需预先安装 NVIDIA 驱动与 [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html)。

```yaml
services:
  stash:
    image: <dockerhub-user>/stash:latest-nvidia
    # 如需使用开发版，替换为:
    # image: <dockerhub-user>/stash:develop-nvidia
    container_name: stash
    restart: unless-stopped
    ports:
      - "9999:9999"
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
    environment:
      - TZ=Asia/Shanghai
      - STASH_STASH=/data/
      - STASH_GENERATED=/generated/
      - STASH_METADATA=/metadata/
      - STASH_CACHE=/cache/
    volumes:
      - /etc/localtime:/etc/localtime:ro
      - ./config:/root/.stash
      - ./data:/data
      - ./metadata:/metadata
      - ./cache:/cache
      - ./generated:/generated
```

### 目录与端口说明

| 路径 / 端口 | 用途 |
| :--- | :--- |
| `9999` | Stash Web UI 端口 |
| `/root/.stash` | Stash 配置文件与数据库目录（`STASH_CONFIG_FILE=/root/.stash/config.yml`） |
| `/data` | 媒体库目录 |
| `/metadata` | 元数据目录 |
| `/cache` | 缓存目录 |
| `/generated` | 缩略图、预览视频、Sprites 等生成文件目录 |

### 验证硬件加速与 Python 环境

```bash
# Intel 版：检查 VA-API 驱动与 FFmpeg 编码器
docker exec -it stash vainfo
docker exec -it stash ffmpeg -hide_banner -encoders | grep -E 'vaapi|qsv'

# NVIDIA 版：检查 GPU 与 NVENC 编码器
docker exec -it stash nvidia-smi
docker exec -it stash ffmpeg -hide_banner -encoders | grep nvenc

# 检查 Python venv（应输出 /opt/venv/bin/python3）
docker exec -it stash which python3
```

---

## Source & License / 源码与许可证

- Build Repository / 构建仓库: [dongfengweixiao/stash-docker](https://github.com/dongfengweixiao/stash-docker)
- Upstream Project / 上游项目: [stashapp/stash](https://github.com/stashapp/stash) (AGPL-3.0)
