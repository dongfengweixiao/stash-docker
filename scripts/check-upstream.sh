#!/usr/bin/env bash
set -euo pipefail

# Checks upstream stashapp/stash releases (stable and/or latest_develop) and compares
# against existing Docker Hub tags to emit a GitHub Actions build matrix.
#
# Required env:
#   DOCKERHUB_IMAGE  - e.g. "myuser/stash"
# Optional env:
#   GITHUB_TOKEN     - GitHub API token (avoids anonymous rate limits)
#   MODE             - "auto" (default), "stable", "develop", or "custom"
#   CUSTOM_TAG       - Specific release tag when MODE="custom" (e.g. "v0.30.1")
#   VARIANTS         - Comma-separated variants: "intel,nvidia" (default)
#   FORCE_REBUILD    - "true" to ignore existing Docker Hub tags (default "false")

DOCKERHUB_IMAGE="${DOCKERHUB_IMAGE:?DOCKERHUB_IMAGE is required}"
MODE="${MODE:-auto}"
CUSTOM_TAG="${CUSTOM_TAG:-}"
VARIANTS="${VARIANTS:-intel,nvidia}"
FORCE_REBUILD="${FORCE_REBUILD:-false}"
UPSTREAM_REPO="stashapp/stash"

gh_api() {
  local url="$1"
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    curl -fsSL --retry 3 --retry-delay 5 \
      -H "Accept: application/vnd.github+json" \
      -H "Authorization: Bearer ${GITHUB_TOKEN}" \
      "${url}"
  else
    curl -fsSL --retry 3 --retry-delay 5 \
      -H "Accept: application/vnd.github+json" \
      "${url}"
  fi
}

# Fetch CHECKSUMS_SHA1 for a release tag. Sets CHECKSUM_VERSION and CHECKSUM_SHA1.
# Returns non-zero if assets are not yet published.
fetch_release_checksums() {
  local tag="$1"
  local url="https://github.com/${UPSTREAM_REPO}/releases/download/${tag}/CHECKSUMS_SHA1"
  local body
  if ! body="$(curl -fsSL --retry 2 --retry-delay 3 "${url}" 2>/dev/null)"; then
    echo "::notice::CHECKSUMS_SHA1 not yet available for ${tag}; skipping for now." >&2
    return 1
  fi

  local line
  line="$(printf '%s\n' "${body}" | grep -E '[[:space:]]stash-linux$' | head -n 1 || true)"
  if [ -z "${line}" ]; then
    echo "::notice::stash-linux entry not found in CHECKSUMS_SHA1 for ${tag}; skipping." >&2
    return 1
  fi

  CHECKSUM_SHA1="$(printf '%s\n' "${line}" | awk '{print $1}')"
  local raw_ver
  raw_ver="$(printf '%s\n' "${body}" | head -n 1 | tr -d '\r' | xargs)"
  # Sanitize into a valid Docker tag component
  if [[ "${raw_ver}" =~ ^[A-Za-z0-9_][A-Za-z0-9._-]{0,100}$ ]]; then
    CHECKSUM_VERSION="${raw_ver}"
  else
    CHECKSUM_VERSION="${tag}-${CHECKSUM_SHA1:0:12}"
  fi
  return 0
}

image_tag_exists() {
  local full_ref="$1"
  docker manifest inspect "${full_ref}" >/dev/null 2>&1
}

MATRIX_JSON="[]"

append_matrix_item() {
  local channel="$1"
  local release_tag="$2"
  local version="$3"
  local sha1="$4"
  local variant="$5"
  local dockerfile="$6"
  local tag_version="$7"
  local tag_rolling="$8"

  MATRIX_JSON="$(jq -c \
    --arg channel "${channel}" \
    --arg release_tag "${release_tag}" \
    --arg version "${version}" \
    --arg sha1 "${sha1}" \
    --arg variant "${variant}" \
    --arg dockerfile "${dockerfile}" \
    --arg tag_version "${tag_version}" \
    --arg tag_rolling "${tag_rolling}" \
    '. + [{
      channel: $channel,
      release_tag: $release_tag,
      version: $version,
      sha1: $sha1,
      variant: $variant,
      dockerfile: $dockerfile,
      tag_version: $tag_version,
      tag_rolling: $tag_rolling
    }]' <<< "${MATRIX_JSON}")"
}

enqueue_release() {
  local channel="$1"       # stable | develop | custom
  local release_tag="$2"   # e.g. v0.30.1 or latest_develop
  local version="$3"       # e.g. v0.30.1 or v0.30.1-42-gabcdef1
  local sha1="$4"
  local rolling_tag="$5"   # e.g. latest | develop | "" (empty for custom)

  IFS=',' read -r -a variant_list <<< "${VARIANTS}"
  for variant in "${variant_list[@]}"; do
    variant="$(printf '%s' "${variant}" | xargs)"
    [ -z "${variant}" ] && continue

    local dockerfile="docker/${variant}.Dockerfile"
    if [ ! -f "${dockerfile}" ]; then
      echo "ERROR: Unknown variant '${variant}' (missing ${dockerfile})" >&2
      exit 1
    fi

    local tag_version="${version}-${variant}"
    local tag_rolling=""
    if [ -n "${rolling_tag}" ]; then
      tag_rolling="${rolling_tag}-${variant}"
    fi

    local immutable_ref="${DOCKERHUB_IMAGE}:${tag_version}"
    if [ "${FORCE_REBUILD}" != "true" ] && image_tag_exists "${immutable_ref}"; then
      echo "Tag ${tag_version} already exists on Docker Hub; skipping." >&2
      continue
    fi

    echo "Queueing build: channel=${channel} variant=${variant} version=${version} tags=${tag_version}${tag_rolling:+,${tag_rolling}}" >&2
    append_matrix_item "${channel}" "${release_tag}" "${version}" "${sha1}" "${variant}" "${dockerfile}" "${tag_version}" "${tag_rolling}"
  done
}

# 1. Stable or Custom release
if [ "${MODE}" = "auto" ] || [ "${MODE}" = "stable" ]; then
  echo "Checking latest stable release of ${UPSTREAM_REPO}..." >&2
  LATEST_TAG="$(gh_api "https://api.github.com/repos/${UPSTREAM_REPO}/releases/latest" | jq -r '.tag_name // empty')"
  if [ -n "${LATEST_TAG}" ] && fetch_release_checksums "${LATEST_TAG}"; then
    enqueue_release "stable" "${LATEST_TAG}" "${LATEST_TAG}" "${CHECKSUM_SHA1}" "latest"
  fi
elif [ "${MODE}" = "custom" ]; then
  if [ -z "${CUSTOM_TAG}" ]; then
    echo "ERROR: CUSTOM_TAG is required when MODE=custom" >&2
    exit 1
  fi
  echo "Checking custom release tag ${CUSTOM_TAG} of ${UPSTREAM_REPO}..." >&2
  if fetch_release_checksums "${CUSTOM_TAG}"; then
    if [ "${CUSTOM_TAG}" = "latest_develop" ]; then
      enqueue_release "develop" "${CUSTOM_TAG}" "${CHECKSUM_VERSION}" "${CHECKSUM_SHA1}" "develop"
    else
      enqueue_release "custom" "${CUSTOM_TAG}" "${CUSTOM_TAG}" "${CHECKSUM_SHA1}" ""
    fi
  else
    echo "ERROR: Failed to fetch release assets for custom tag ${CUSTOM_TAG}" >&2
    exit 1
  fi
fi

# 2. Develop release (latest_develop)
if [ "${MODE}" = "auto" ] || [ "${MODE}" = "develop" ]; then
  echo "Checking latest_develop release of ${UPSTREAM_REPO}..." >&2
  if fetch_release_checksums "latest_develop"; then
    enqueue_release "develop" "latest_develop" "${CHECKSUM_VERSION}" "${CHECKSUM_SHA1}" "develop"
  fi
fi

COUNT="$(jq 'length' <<< "${MATRIX_JSON}")"
echo "Total images queued for build: ${COUNT}" >&2

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "has_updates=$([ "${COUNT}" -gt 0 ] && echo true || echo false)"
    echo "matrix={\"include\":${MATRIX_JSON}}"
  } >> "${GITHUB_OUTPUT}"
else
  jq -n --argjson items "${MATRIX_JSON}" '{include: $items}'
fi
