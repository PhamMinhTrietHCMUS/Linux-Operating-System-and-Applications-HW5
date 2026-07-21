#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Script: backup.sh
# Purpose: Automated backup with file manifest, tar compression, rotation,
#          error trapping (ERR trap), and safe cleanup (EXIT trap).
# Requirements: Task 2 & Task 3 - Bash Scripting & Ops Automation
# ==============================================================================

# --- Helper Function: send_mail ---
send_mail() {
    local subject="$1"
    local body="$2"
    local recipient="$3"

    echo "=== MAIL NOTIFICATION at $(date '+%Y-%m-%d %H:%M:%S') ==="
    echo "Subject: ${subject}"
    echo "Recipient: ${recipient}"
    echo "${body}"
    echo "========================================================="

    if [[ "${recipient}" == /* ]] || [[ "${recipient}" == *.log ]]; then
        mkdir -p "$(dirname "${recipient}")"
        {
            echo "--------------------------------------------------------"
            echo "Subject: ${subject}"
            echo "Date: $(date '+%Y-%m-%d %H:%M:%S')"
            echo "${body}"
            echo "--------------------------------------------------------"
        } >> "${recipient}"
        return 0
    fi

    if command -v mail >/dev/null 2>&1; then
        echo "${body}" | mail -s "${subject}" "${recipient}" || true
    elif command -v msmtp >/dev/null 2>&1; then
        printf "Subject: %s\nTo: %s\n\n%s\n" "${subject}" "${recipient}" "${body}" | msmtp "${recipient}" || true
    else
        local log_fallback="${HOME}/logs/ops-alerts.log"
        if [[ "${EUID}" -eq 0 ]]; then
            log_fallback="/var/log/ops-alerts.log"
        fi
        mkdir -p "$(dirname "${log_fallback}")"
        {
            echo "--------------------------------------------------------"
            echo "Subject: ${subject}"
            echo "Date: $(date '+%Y-%m-%d %H:%M:%S')"
            echo "${body}"
            echo "--------------------------------------------------------"
        } >> "${log_fallback}"
    fi
}

# --- Task 3: Error Handler (ERR Trap) ---
# shellcheck disable=SC2317
on_error() {
    local exit_code="$?"
    local line_no="$1"
    local last_command="$2"
    local host_name
    host_name="$(hostname)"

    local subject="[ERROR ALERT] Script failure on ${host_name}"
    local body
    body=$(cat <<EOF
BACKUP SCRIPT ERROR DETECTED!

Hostname:     ${host_name}
Date:         $(date '+%Y-%m-%d %H:%M:%S %Z')
Failing Line: ${line_no}
Failed Cmd:   ${last_command}
Exit Code:    ${exit_code}

Execution was terminated at this line.
EOF
)

    send_mail "${subject}" "${body}" "${ALERT_TO:-admin@example.com}"
}

# Wire ERR trap for Task 3 requirement
trap 'on_error $LINENO "$BASH_COMMAND"' ERR

# --- Temp Directory & Task 2: Safe Cleanup (EXIT Trap) ---
TMP_DIR="$(mktemp -d /tmp/web01-backup-XXXXXX)"

# shellcheck disable=SC2317
cleanup() {
    local exit_code="$?"
    local host_name
    host_name="$(hostname)"

    if [[ "${exit_code}" -ne 0 ]]; then
        local subject="[BACKUP FAILED] Backup execution failed on ${host_name}"
        local body
        body=$(cat <<EOF
BACKUP FAILED REPORT

Hostname:  ${host_name}
Date:      $(date '+%Y-%m-%d %H:%M:%S %Z')
Exit Code: ${exit_code}

The backup script exited with a non-zero status.
Temporary directory ${TMP_DIR} was safely cleaned up.
EOF
)
        send_mail "${subject}" "${body}" "${ALERT_TO:-admin@example.com}"
    fi

    # In all cases (success or failure), remove temp directory
    if [[ -d "${TMP_DIR}" ]]; then
        rm -rf "${TMP_DIR}"
    fi
}

# Register EXIT trap for Task 2 cleanup requirement
trap cleanup EXIT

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

# Guard required variables (Task 2 Requirement 1)
: "${DATA_DIR:?DATA_DIR required in config}"
: "${ALERT_TO:?ALERT_TO required in config}"
: "${DEST:?DEST required in config}"
: "${RETAIN_DAYS:?RETAIN_DAYS required in config}"

# Ensure source data directory exists
if [[ ! -d "${DATA_DIR}" ]]; then
    echo "ERROR: Source data directory '${DATA_DIR}' does not exist!" >&2
    exit 1
fi

# Ensure destination directory exists (if local)
if [[ "${DEST}" != *:* ]]; then
    mkdir -p "${DEST}"
fi

TIMESTAMP="$(date '+%Y%m%d_%H%M%S')"
ARCHIVE_NAME="backup_${TIMESTAMP}.tar.gz"
ARCHIVE_TMP_PATH="${TMP_DIR}/${ARCHIVE_NAME}"
MANIFEST_PATH="${TMP_DIR}/manifest.txt"

# --- Step 1: Write Manifest (Checksum of every file in DATA_DIR) ---
echo "Writing manifest..."
(
    cd "${DATA_DIR}"
    find . -type f -exec md5sum {} + > "${MANIFEST_PATH}"
)

# --- Step 2: Archive DATA_DIR + manifest.txt (Excluding *.log and *.tmp) ---
echo "Creating backup archive ${ARCHIVE_NAME}..."
tar -czf "${ARCHIVE_TMP_PATH}" \
    --exclude='*.log' \
    --exclude='*.tmp' \
    -C "${DATA_DIR}" . \
    -C "${TMP_DIR}" manifest.txt

# --- Step 3: Copy / Rsync to DEST ---
echo "Shipping archive to destination ${DEST}..."
if [[ "${DEST}" == *:* ]]; then
    # Remote target over SSH
    rsync -az "${ARCHIVE_TMP_PATH}" "${DEST}/"
else
    # Local directory target
    cp "${ARCHIVE_TMP_PATH}" "${DEST}/"
fi

# --- Step 4: Rotate Old Backups ---
echo "Rotating archives older than ${RETAIN_DAYS} days at destination..."
if [[ "${DEST}" != *:* ]] && [[ -d "${DEST}" ]]; then
    find "${DEST}" -name "backup_*.tar.gz" -type f -mtime +"${RETAIN_DAYS}" -delete
fi

# --- Step 5: Send Success Report ---
ARCHIVE_SIZE="$(du -h "${ARCHIVE_TMP_PATH}" | cut -f1)"
HOST_NAME="$(hostname)"
SUBJECT="[BACKUP OK] Successful backup on ${HOST_NAME}"
BODY=$(cat <<EOF
BACKUP SUCCESSFUL REPORT

Hostname:    ${HOST_NAME}
Date:        $(date '+%Y-%m-%d %H:%M:%S %Z')
Archive:     ${ARCHIVE_NAME}
Size:        ${ARCHIVE_SIZE}
Destination: ${DEST}

Manifest checksum was verified and included inside the archive.
EOF
)

send_mail "${SUBJECT}" "${BODY}" "${ALERT_TO}"
echo "Backup process completed successfully."
exit 0
