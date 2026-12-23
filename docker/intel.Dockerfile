# syntax=docker/dockerfile:1

ARG ALPINE_VERSION=latest

FROM alpine:${ALPINE_VERSION} AS downloader
ARG STASH_RELEASE_TAG
ARG STASH_VERSION=""
ARG STASH_SHA1=""

RUN apk add --no-cache curl ca-certificates
COPY scripts/download-stash.sh /usr/local/bin/download-stash.sh
RUN chmod +x /usr/local/bin/download-stash.sh \
    && echo "Downloading Stash version=${STASH_VERSION:-$STASH_RELEASE_TAG} tag=${STASH_RELEASE_TAG} sha1=${STASH_SHA1}" \
    && /usr/local/bin/download-stash.sh "${STASH_RELEASE_TAG}" /tmp/stash "${STASH_SHA1}"

FROM alpine:${ALPINE_VERSION}
ARG STASH_RELEASE_TAG=""
ARG STASH_VERSION=""
ARG STASH_SHA1=""

RUN apk add --no-cache \
    # Stash runtime dependencies
    ca-certificates \
    tzdata \
    vips \
    vips-tools \
    vips-heif \
    ffmpeg \
    # Intel GPU dependencies (VA-API + oneVPL/QSV)
    intel-media-driver \
    libva-intel-driver \
    libvpl \
    onevpl-intel-gpu \
    libva-utils \
    # Plugin / scraper dependencies
    git \
    python3 \
    py3-pip \
    py3-requests \
    py3-requests-toolbelt \
    py3-lxml

# Pre-create Python venv so Stash plugins/scrapers can install packages without PEP 668 restrictions
ENV VIRTUAL_ENV=/opt/venv
RUN python3 -m venv --system-site-packages "${VIRTUAL_ENV}" \
    && "${VIRTUAL_ENV}/bin/pip" install --no-cache-dir --upgrade pip setuptools wheel \
    && "${VIRTUAL_ENV}/bin/pip" install --no-cache-dir \
        mechanicalsoup \
        cloudscraper \
        stashapp-tools

COPY --from=downloader --chmod=555 /tmp/stash /usr/bin/stash

ENV PATH="${VIRTUAL_ENV}/bin:${PATH}"
ENV LANG=C.UTF-8
ENV STASH_CONFIG_FILE=/root/.stash/config.yml

LABEL org.opencontainers.image.title="Stash (Intel HWAccel)" \
      org.opencontainers.image.description="Stash server using prebuilt upstream binary, Alpine FFmpeg with Intel VA-API/oneVPL(QSV), and preconfigured Python venv." \
      org.opencontainers.image.version="${STASH_VERSION}" \
      org.opencontainers.image.revision="${STASH_SHA1}" \
      org.opencontainers.image.source="https://github.com/stashapp/stash" \
      org.opencontainers.image.licenses="AGPL-3.0"

EXPOSE 9999
ENTRYPOINT ["stash"]
