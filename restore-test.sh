#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Script: restore-test.sh
# Purpose: Extract the latest backup archive to a throwaway directory and
#          verify file integrity against the archived manifest.txt.
# Requirements: Task 2 Requirement 7 - Verifiable Restore Test
# ==============================================================================

# --- Source Configuration ---
CONFIG_FILE="/etc/backup.env"
if [[ ! -f "${CONFIG_FILE}" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -f "${SCRIPT_DIR}/backup.env" ]]; then
        CONFIG_FILE="${SCRIPT_DIR}/backup.env"
    elif [[ -f "${SCRIPT_DIR}/examples/backup.env.example" ]]; then
        CONFIG_FILE="${SCRIPT_DIR}/examples/backup.env.example"
    else
        echo "ERROR: Configuration file /etc/backup.env not found!" >&2
        exit 1
    fi
fi

# shellcheck source=/dev/null
source "${CONFIG_FILE}"

: "${DEST:?DEST required in config}"

# Create throwaway temporary restore directory
RESTORE_TMP_DIR="$(mktemp -d /tmp/web01-restore-XXXXXX)"

# shellcheck disable=SC2317
cleanup() {
    if [[ -d "${RESTORE_TMP_DIR}" ]]; then
        rm -rf "${RESTORE_TMP_DIR}"
    fi
}
trap cleanup EXIT

echo "=== RESTORE INTEGRITY VERIFICATION TEST ==="
echo "Date: $(date '+%Y-%m-%d %H:%M:%S %Z')"
echo "Target Destination: ${DEST}"
echo "Throwaway Directory: ${RESTORE_TMP_DIR}"

# Locate latest backup archive
LATEST_ARCHIVE=""
if [[ "${DEST}" != *:* ]] && [[ -d "${DEST}" ]]; then
    LATEST_ARCHIVE="$(find "${DEST}" -name "backup_*.tar.gz" -type f | sort -r | head -n 1)"
fi

if [[ -z "${LATEST_ARCHIVE}" || ! -f "${LATEST_ARCHIVE}" ]]; then
    echo "ERROR: No backup archives found in destination '${DEST}'!" >&2
    exit 1
fi

echo "Latest Archive Found: ${LATEST_ARCHIVE}"

# Extract archive to throwaway directory
echo "Extracting archive to ${RESTORE_TMP_DIR}..."
tar -xzf "${LATEST_ARCHIVE}" -C "${RESTORE_TMP_DIR}"

# Verify manifest exists
MANIFEST_FILE="${RESTORE_TMP_DIR}/manifest.txt"
if [[ ! -f "${MANIFEST_FILE}" ]]; then
    echo "ERROR: manifest.txt not found inside extracted archive!" >&2
    exit 1
fi

# Re-verify checksums against manifest
echo "Verifying file checksums against manifest.txt..."
TOTAL_FILES="$(wc -l < "${MANIFEST_FILE}")"

(
    cd "${RESTORE_TMP_DIR}"
    md5sum -c manifest.txt
)

echo "--------------------------------------------------------"
echo "RESTORE VERIFICATION SUCCESSFUL!"
echo "Total files checked: ${TOTAL_FILES}"
echo "All ${TOTAL_FILES} files matched the manifest checksums perfectly."
echo "--------------------------------------------------------"

exit 0
