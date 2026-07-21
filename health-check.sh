#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# Script: health-check.sh
# Purpose: Inspect web01 host health metrics and send a single aggregated email
#          alert if any threshold is breached or service is down.
# Requirements: Task 1 - Bash Scripting & Ops Automation
# ==============================================================================

# --- Function: send_alert ---
# Sends the collected alerts via email (mail/msmtp) or appends to a log file fallback.
send_alert() {
    local subject="$1"
    local body="$2"
    local recipient="$3"

    echo "=== ALERT TRIGGERED at $(date '+%Y-%m-%d %H:%M:%S') ==="
    echo "Subject: ${subject}"
    echo "Recipient: ${recipient}"
    echo "Body:"
    echo "${body}"
    echo "======================================================="

    # If recipient looks like a file path, log directly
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

    # Attempt sending via mail / msmtp / sendmail
    if command -v mail >/dev/null 2>&1; then
        echo "${body}" | mail -s "${subject}" "${recipient}" || true
    elif command -v msmtp >/dev/null 2>&1; then
        printf "Subject: %s\nTo: %s\n\n%s\n" "${subject}" "${recipient}" "${body}" | msmtp "${recipient}" || true
    else
        # Fallback to local log if no mail command exists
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

# --- Source Configuration ---
CONFIG_FILE="/etc/monitoring.env"
if [[ ! -f "${CONFIG_FILE}" ]]; then
    # Fallback to script directory or local config for standalone testing
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -f "${SCRIPT_DIR}/monitoring.env" ]]; then
        CONFIG_FILE="${SCRIPT_DIR}/monitoring.env"
    elif [[ -f "${SCRIPT_DIR}/examples/monitoring.env.example" ]]; then
        CONFIG_FILE="${SCRIPT_DIR}/examples/monitoring.env.example"
    else
        echo "ERROR: Configuration file /etc/monitoring.env not found!" >&2
        exit 1
    fi
fi

# shellcheck source=/dev/null
source "${CONFIG_FILE}"

# Guard required variables
: "${ALERT_TO:?ALERT_TO required in config}"
: "${DISK_THRESHOLD:?DISK_THRESHOLD required in config}"
: "${RAM_MIN_FREE:?RAM_MIN_FREE required in config}"
: "${SERVICES:?SERVICES required in config}"
: "${HEALTH_URL:?HEALTH_URL required in config}"

HOSTNAME="$(hostname)"
ALERTS=()

# --- Check 1: Root Filesystem Disk Usage (%) ---
check_disk() {
    local disk_usage
    disk_usage="$(df -P / | awk 'NR==2 {gsub(/%/, ""); print $5}')"
    if [[ "${disk_usage}" -gt "${DISK_THRESHOLD}" ]]; then
        ALERTS+=("CRITICAL: Disk usage on / is ${disk_usage}% (Threshold: >${DISK_THRESHOLD}%)")
    fi
}
check_disk || true

# --- Check 2: Free RAM Percentage (%) ---
check_ram() {
    local free_ram_pct
    free_ram_pct="$(free -m | awk 'NR==2 {if ($2 > 0) printf "%d", ($7/$2)*100; else print 0}')"
    if [[ "${free_ram_pct}" -lt "${RAM_MIN_FREE}" ]]; then
        ALERTS+=("WARNING: Free RAM is ${free_ram_pct}% (Threshold: <${RAM_MIN_FREE}%)")
    fi
}
check_ram || true

# --- Check 3: Systemd Services Status ---
check_services() {
    # shellcheck disable=SC2086
    for service in ${SERVICES}; do
        if ! systemctl is-active --quiet "${service}"; then
            ALERTS+=("CRITICAL: Service '${service}' is DOWN")
        fi
    done
}
check_services || true

# --- Check 4: Web Endpoint Liveness ---
check_web() {
    if ! curl -sf --max-time 5 "${HEALTH_URL}" >/dev/null 2>&1; then
        ALERTS+=("CRITICAL: Web endpoint '${HEALTH_URL}' is UNREACHABLE or timed out")
    fi
}
check_web || true

# --- Decide Once at the End ---
if [[ ${#ALERTS[@]} -eq 0 ]]; then
    # Healthy host: print nothing and exit 0
    exit 0
else
    # Host has issues: aggregate findings into single email
    SUBJECT="[ALERT] Health check issues on ${HOSTNAME}"
    BODY=$(cat <<EOF
System Health Alert Report for Host: ${HOSTNAME}
Date: $(date '+%Y-%m-%d %H:%M:%S %Z')

The following ${#ALERTS[@]} issue(s) were detected:
EOF
)
    for alert in "${ALERTS[@]}"; do
        BODY+=$'\n - '"${alert}"
    done
    BODY+=$'\n\nPlease inspect the host immediately.'

    send_alert "${SUBJECT}" "${BODY}" "${ALERT_TO}"
    exit 0
fi
