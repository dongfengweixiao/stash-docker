#!/usr/bin/env sh
set -eu

RELEASE_TAG="${1:?Usage: $0 <release_tag> [output_path] [expected_sha1]}"
OUT_PATH="${2:-/tmp/stash}"
EXPECTED_SHA1="${3:-}"

BASE_URL="https://github.com/stashapp/stash/releases/download/${RELEASE_TAG}"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "Fetching CHECKSUMS_SHA1 for ${RELEASE_TAG}..."
curl -fsSL --retry 3 --retry-delay 5 "${BASE_URL}/CHECKSUMS_SHA1" -o "${TMP_DIR}/CHECKSUMS_SHA1"

CHECKSUM_LINE="$(grep -E '[[:space:]]stash-linux$' "${TMP_DIR}/CHECKSUMS_SHA1" | head -n 1 || true)"
if [ -z "${CHECKSUM_LINE}" ]; then
  echo "ERROR: Could not find stash-linux entry in CHECKSUMS_SHA1" >&2
  cat "${TMP_DIR}/CHECKSUMS_SHA1" >&2
  exit 1
fi

REMOTE_SHA1="$(printf '%s\n' "${CHECKSUM_LINE}" | awk '{print $1}')"
if [ -n "${EXPECTED_SHA1}" ] && [ "${REMOTE_SHA1}" != "${EXPECTED_SHA1}" ]; then
  echo "ERROR: SHA1 mismatch with expected value! expected=${EXPECTED_SHA1} remote=${REMOTE_SHA1}" >&2
  exit 1
fi

echo "Downloading stash-linux (${REMOTE_SHA1})..."
curl -fsSL --retry 3 --retry-delay 5 "${BASE_URL}/stash-linux" -o "${TMP_DIR}/stash-linux"

echo "Verifying SHA1 checksum..."
(cd "${TMP_DIR}" && printf '%s  stash-linux\n' "${REMOTE_SHA1}" | sha1sum -c -)

if [ ! -s "${TMP_DIR}/stash-linux" ]; then
  echo "ERROR: Downloaded stash-linux binary is empty" >&2
  exit 1
fi

mkdir -p "$(dirname "${OUT_PATH}")"
mv "${TMP_DIR}/stash-linux" "${OUT_PATH}"
chmod 555 "${OUT_PATH}"
echo "Successfully installed stash binary to ${OUT_PATH}"
