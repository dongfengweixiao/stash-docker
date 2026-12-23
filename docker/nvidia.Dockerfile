# syntax=docker/dockerfile:1

ARG CUDA_VERSION=12.8.0
ARG JELLYFIN_FFMPEG_PKG=jellyfin-ffmpeg7

FROM alpine:latest AS downloader
ARG STASH_RELEASE_TAG
ARG STASH_VERSION=""
ARG STASH_SHA1=""

RUN apk add --no-cache curl ca-certificates
COPY scripts/download-stash.sh /usr/local/bin/download-stash.sh
RUN chmod +x /usr/local/bin/download-stash.sh \
    && echo "Downloading Stash version=${STASH_VERSION:-$STASH_RELEASE_TAG} tag=${STASH_RELEASE_TAG} sha1=${STASH_SHA1}" \
    && /usr/local/bin/download-stash.sh "${STASH_RELEASE_TAG}" /tmp/stash "${STASH_SHA1}"

FROM nvidia/cuda:${CUDA_VERSION}-base-ubuntu24.04
ARG JELLYFIN_FFMPEG_PKG=jellyfin-ffmpeg7
ARG STASH_RELEASE_TAG=""
ARG STASH_VERSION=""
ARG STASH_SHA1=""

ENV DEBIAN_FRONTEND=noninteractive

# Install base tools, libvips, Python, and add Jellyfin APT repo for modern FFmpeg with full NVENC/CUDA support
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
        tzdata \
        libvips-tools \
        git \
        python3 \
        python3-venv \
        python3-pip \
        python3-lxml \
        python3-requests \
        python3-requests-toolbelt \
    && install -m 0755 -d /etc/apt/keyrings \
    && curl -fsSL https://repo.jellyfin.org/jellyfin_team.gpg.key \
        | gpg --dearmor -o /etc/apt/keyrings/jellyfin.gpg \
    && chmod a+r /etc/apt/keyrings/jellyfin.gpg \
    && printf 'Types: deb\nURIs: https://repo.jellyfin.org/ubuntu\nSuites: noble\nComponents: main\nArchitectures: %s\nSigned-By: /etc/apt/keyrings/jellyfin.gpg\n' \
        "$(dpkg --print-architecture)" > /etc/apt/sources.list.d/jellyfin.sources \
    && apt-get update && apt-get install -y --no-install-recommends \
        "${JELLYFIN_FFMPEG_PKG}" \
    && ln -sf /usr/lib/jellyfin-ffmpeg/ffmpeg /usr/local/bin/ffmpeg \
    && ln -sf /usr/lib/jellyfin-ffmpeg/ffprobe /usr/local/bin/ffprobe \
    && apt-get autoremove -y && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Pre-create Python venv so Stash plugins/scrapers can install packages without PEP 668 restrictions
ENV VIRTUAL_ENV=/opt/venv
RUN python3 -m venv --system-site-packages "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/pip" install --no-cache-dir --upgrade pip setuptools wheel \
    && "${VIRTUAL_ENV}/bin/pip" install --no-cache-dir \
        mechanicalsoup \
        cloudscraper \
        stashapp-tools

# NVENC session limit patch (applied dynamically on container start)
RUN mkdir -p /usr/local/bin /patched-lib
ADD --chmod=555 https://raw.githubusercontent.com/keylase/nvidia-patch/master/patch.sh /usr/local/bin/patch.sh
ADD --chmod=555 https://raw.githubusercontent.com/keylase/nvidia-patch/master/docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

COPY --from=downloader --chmod=555 /tmp/stash /usr/bin/stash

ENV PATH="${VIRTUAL_ENV}/bin:${PATH}"
ENV LANG=C.UTF-8
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=video,utility,compute
ENV STASH_CONFIG_FILE=/root/.stash/config.yml

LABEL org.opencontainers.image.title="Stash (NVIDIA CUDA/NVENC HWAccel)" \
      org.opencontainers.image.description="Stash server using prebuilt upstream binary, jellyfin-ffmpeg with NVIDIA NVENC/CUDA, keylase nvidia-patch, and preconfigured Python venv." \
      org.opencontainers.image.version="${STASH_VERSION}" \
      org.opencontainers.image.revision="${STASH_SHA1}" \
      org.opencontainers.image.source="https://github.com/stashapp/stash" \
      org.opencontainers.image.licenses="AGPL-3.0"

EXPOSE 9999
ENTRYPOINT ["docker-entrypoint.sh", "stash"]
